#!/usr/bin/env node
// Bot de copy-trading pump.fun — MODE SIMULATION (paper trading).
// Aucune clé privée, aucun wallet, aucune transaction réelle.
// Données : blockchain Solana, accès public (WebSocket). Node 22+ requis, aucune dépendance.
'use strict';

const fs = require('fs');
const path = require('path');
const http = require('http');
const crypto = require('crypto');

const DIR = __dirname;
const DATA = path.join(DIR, 'data');
const STATE_FILE = path.join(DATA, 'state.json');
const JOURNAL = path.join(DATA, 'journal.csv');
const PUMP_PROGRAM = '6EF8rrecthR5Dkzon8Nwu78hRvfCKubJ14M5uBEwF6P';

if (typeof WebSocket === 'undefined') {
  console.error('Node 22 ou plus récent est nécessaire (node -v). Télécharge-le sur nodejs.org.');
  process.exit(1);
}

// ---------- Réglages ----------
const DEFAULTS = JSON.parse(fs.readFileSync(path.join(DIR, 'config.json'), 'utf8'));
let cfg = { ...DEFAULTS };
const localCfg = path.join(DIR, 'config.local.json'); // réglages perso, non versionnés
if (fs.existsSync(localCfg)) cfg = { ...cfg, ...JSON.parse(fs.readFileSync(localCfg, 'utf8')) };
if (process.env.DASH_PORT) cfg.dashboardPort = +process.env.DASH_PORT;
const WS_URL = process.env.SOLANA_WS || cfg.solanaWs;
const FEE = cfg.feePct / 100;

fs.mkdirSync(DATA, { recursive: true });

// ---------- État ----------
const now = () => Date.now();
const events = [];            // dernières actions pour le tableau de bord
const day = (t = now()) => new Date(t).toISOString().slice(0, 10);

let S = {
  startedAt: now(),
  cash: cfg.capitalSol,
  positions: {},          // mint -> position
  closed: [],             // trades terminés
  dayPnl: {},             // 'AAAA-MM-JJ' -> SOL
  wallets: {},            // wallet -> { copies:[{t,r}], last }
};
if (fs.existsSync(STATE_FILE)) {
  try { S = { ...S, ...JSON.parse(fs.readFileSync(STATE_FILE, 'utf8')) }; log('État repris depuis data/state.json'); }
  catch (e) { log('state.json illisible, nouveau départ'); }
}
if (process.argv.includes('--reset')) {
  S = { startedAt: now(), cash: cfg.capitalSol, positions: {}, closed: [], dayPnl: {}, wallets: {} };
  log('Remise à zéro : ' + cfg.capitalSol + ' SOL fictifs');
}

const tokens = new Map();     // mint -> { vS, vT, pool, name, symbol, mcap, last, seq }
const holdings = new Map();   // wallet|mint -> tokens détenus (déduits des trades vus)
const shadows = new Map();    // wallet|mint -> { t, entry, pending }
let leaders = [];             // [{ wallet, score, n, win, avg }]
let leaderSet = new Set();
// positions reprises : on les resuit au redémarrage
for (const [m, p] of Object.entries(S.positions)) {
  if (p.pending) { delete S.positions[m]; continue; }
  p.closing = false;
  tokens.set(m, { symbol: p.symbol, name: p.name, last: now() });
}
let conn = {
  status: 'déconnecté', since: now(), msgs: 0, lastMsg: 0, trades: 0, error: null, lagMs: 4000,
  drops: 0, gaps: 0, gapMs: 0, lifeMs: 0, breaks: 0, skipped: 0, badEvents: 0,
};

function log(m) {
  const line = new Date().toLocaleTimeString('fr-FR') + '  ' + m;
  console.log(line);
  events.unshift(line); if (events.length > 80) events.pop();
}

// ---------- Courbe pump.fun (produit constant sur réserves virtuelles) ----------
const price = (tk) => tk.vS / tk.vT;                                  // SOL par token
const buyOut = (tk, sol) => tk.vT - (tk.vS * tk.vT) / (tk.vS + sol * (1 - FEE));
const sellOut = (tk, tok) => (tk.vS - (tk.vS * tk.vT) / (tk.vT + tok)) * (1 - FEE);

// ---------- Lecture directe de la blockchain Solana ----------
// On reçoit les journaux de toutes les transactions pump.fun et on y décode les achats/ventes.
const A58 = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
function b58(buf) {
  let n = BigInt('0x' + buf.toString('hex')), s = '';
  while (n) { s = A58[Number(n % 58n)] + s; n /= 58n; }
  for (const x of buf) { if (x) break; s = '1' + s; }
  return s;
}
const disc = (name) => crypto.createHash('sha256').update('event:' + name).digest().subarray(0, 8);
const D_TRADE = disc('TradeEvent'), D_CREATE = disc('CreateEvent');
const SUPPLY = 1e9;                // 1 milliard de tokens par memecoin
const CURVE_K = 30 * 1073e6;       // courbe standard : 30 SOL × 1,073 milliard de tokens virtuels

function decodeEvent(b) {
  const d = b.subarray(0, 8);
  if (d.equals(D_TRADE) && b.length >= 129) {
    const vS = Number(b.readBigUInt64LE(97)) / 1e9, vT = Number(b.readBigUInt64LE(105)) / 1e6;
    // Tokens échangés contre autre chose que du SOL, ou courbe spéciale : prix non comparables, on écarte.
    if (!vS || !vT || Math.abs(vS * vT / CURVE_K - 1) > 0.02) { conn.skipped++; return null; }
    return {
      mint: b58(b.subarray(8, 40)), txType: b[56] === 1 ? 'buy' : 'sell',
      traderPublicKey: b58(b.subarray(57, 89)),
      solAmount: Number(b.readBigUInt64LE(40)) / 1e9, tokenAmount: Number(b.readBigUInt64LE(48)) / 1e6,
      vSolInBondingCurve: vS, vTokensInBondingCurve: vT, marketCapSol: vS / vT * SUPPLY,
      pool: b.readBigUInt64LE(121) === 0n ? 'migré' : 'pump', ts: Number(b.readBigInt64LE(89)),
    };
  }
  if (d.equals(D_CREATE)) {
    let o = 8;
    const str = () => { const n = b.readUInt32LE(o); const s = b.toString('utf8', o + 4, o + 4 + n); o += 4 + n; return s; };
    const name = str(), symbol = str(); str();
    return { mint: b58(b.subarray(o, o + 32)), txType: 'create', name, symbol, pool: 'pump' };
  }
  return null;
}

// Ne garde que les données écrites par pump.fun lui-même : un autre programme pourrait imiter ses événements.
function pumpEvents(logs) {
  const stack = [], out = [];
  for (const l of logs) {
    if (l.startsWith('Program data: ')) {
      if (stack[stack.length - 1] !== PUMP_PROGRAM) continue;
      try { const e = decodeEvent(Buffer.from(l.slice(14), 'base64')); if (e) out.push(e); } catch { conn.badEvents++; }
      continue;
    }
    const m = /^Program (\w+) (invoke \[\d+\]|success$|failed)/.exec(l);
    if (!m) continue;
    if (m[2].startsWith('invoke')) stack.push(m[1]); else stack.pop();
  }
  return out;
}

let ws = null, backoff = 1000, gapSeq = 0, retryTimer = null;
let seen = new Set(), seenOld = new Set();     // signatures déjà traitées (deux connexions se chevauchent)
const stale = () => now() - conn.lastMsg > cfg.staleFeedMs;

function connect() {
  clearTimeout(retryTimer); retryTimer = null;
  if (!ws) conn.status = 'connexion…';
  const w = new WebSocket(WS_URL);
  const born = now();
  let live = false;
  const giveUp = setTimeout(() => { if (!live) w.close(); }, 15000);
  w.onopen = () => w.send(JSON.stringify({
    jsonrpc: '2.0', id: 1, method: 'logsSubscribe',
    params: [{ mentions: [PUMP_PROGRAM] }, { commitment: cfg.commitment }],
  }));
  w.onmessage = (ev) => {
    let j; try { j = JSON.parse(ev.data); } catch { return; }
    if (j.error) {
      conn.error = 'Solana refuse : ' + (j.error.message || JSON.stringify(j.error));
      log(conn.error); return w.close();
    }
    const v = j.params && j.params.result && j.params.result.value;
    if (!v) return;
    if (!live) {                                // la nouvelle connexion reçoit : on lâche l'ancienne
      live = true; clearTimeout(giveUp);
      const old = ws; ws = w;
      if (old) { old.retired = true; setTimeout(() => old.close(), 2000); }
      else {
        const hole = conn.lastMsg ? now() - conn.lastMsg : 0;
        if (hole) { conn.gaps++; conn.gapMs += hole; gapSeq++; }
        if (!conn.lastMsg || hole > 5000) log('Connecté à Solana (' + new URL(WS_URL).host + ')');
      }
      conn.status = 'connecté'; conn.since = now(); conn.error = null; backoff = 1000;
    }
    conn.lastMsg = now();
    if (v.err || seen.has(v.signature) || seenOld.has(v.signature)) return;
    seen.add(v.signature);
    if (seen.size > 20000) { seenOld = seen; seen = new Set(); }
    conn.msgs++;
    for (const e of pumpEvents(v.logs || [])) {
      if (e.txType !== 'create') { conn.trades++; conn.lagMs = conn.lagMs * 0.99 + (now() - e.ts * 1000) * 0.01; }
      try { onMsg(e); } catch (err) { log('Erreur traitement : ' + err.message); }
    }
  };
  w.onerror = (e) => { if (!live && !ws) conn.error = 'Connexion impossible : ' + (e.message || 'réseau ou limite de Solana'); };
  w.onclose = () => {
    clearTimeout(giveUp);
    if (w.retired || (ws && ws !== w)) return;  // relève normale, ou relève ratée mais l'ancienne tient
    if (ws === w) { ws = null; conn.drops++; conn.lifeMs = now() - born; }
    conn.status = 'déconnecté'; conn.since = now();
    if (retryTimer) return;
    if (backoff > 1000) log('Flux coupé, nouvel essai dans ' + Math.round(backoff / 1000) + ' s');
    retryTimer = setTimeout(connect, live ? 100 : backoff);
    if (!live) backoff = Math.min(backoff * 2, 30000);
  };
}
setInterval(() => { if (ws) connect(); }, cfg.reconnectSec * 1000);   // relève avant que le serveur ne coupe
setInterval(() => { if (ws && now() - conn.lastMsg > 10000) { log('Plus de données depuis 10 s, reconnexion'); ws.close(); } }, 5000);

// Des trades ont été ratés sur ce token pendant une coupure : ses copies fantômes ne sont plus fiables.
function forgetToken(mint) {
  for (const map of [shadows, holdings]) for (const k of map.keys()) if (k.endsWith('|' + mint)) map.delete(k);
}

function onMsg(m) {
  if (!m || !m.mint || !m.txType) return;
  const tk = tokens.get(m.mint) || {};
  if (m.vTokensInBondingCurve) {
    const vT = +m.vTokensInBondingCurve;
    if (tk.vT) {
      const want = tk.vT + (m.txType === 'buy' ? -m.tokenAmount : m.tokenAmount);
      if (Math.abs(want - vT) > 1) { conn.breaks++; if (tk.seq !== gapSeq) forgetToken(m.mint); }
    }
    tk.seq = gapSeq;
    tk.vS = +m.vSolInBondingCurve; tk.vT = vT;
  }
  if (m.marketCapSol) tk.mcap = +m.marketCapSol;
  if (m.name) tk.name = m.name;
  if (m.symbol) tk.symbol = m.symbol;
  if (m.pool) tk.pool = m.pool;
  tk.last = now();
  tokens.set(m.mint, tk);
  if (tokens.size > cfg.maxWatchedTokens) pruneTokens(true);
  if (m.txType === 'create' || !tk.vS) return;

  const w = m.traderPublicKey;
  const key = w + '|' + m.mint;
  const sol = +m.solAmount || 0;
  const amt = +m.tokenAmount || 0;
  const before = holdings.get(key) || 0;
  const after = m.txType === 'sell' ? Math.max(0, before - amt) : before + amt;
  if (after > 0) holdings.set(key, after); else holdings.delete(key);

  if (m.txType === 'buy') {
    if (w && before === 0 && after > 0) startShadow(w, m.mint);
    if (leaderSet.has(w) && sol >= cfg.minLeaderBuySol) tryCopyBuy(w, m.mint, sol, amt);
  } else if (m.txType === 'sell' && w) {
    const held = before > 0 ? before : after + amt;
    const frac = held > 0 ? amt / held : 1;
    if (frac * 100 >= cfg.exitWhenLeaderSellsPct) {
      endShadow(w, m.mint);
      const pos = S.positions[m.mint];
      if (pos && pos.leader === w && !pos.closing) {
        pos.closing = true;
        setTimeout(() => closePos(m.mint, 'le trader vend ' + Math.round(frac * 100) + '%'), cfg.copyDelayMs);
      }
    }
  }

  if (tk.pool && tk.pool !== 'pump' && S.positions[m.mint] && !S.positions[m.mint].closing) {
    closePos(m.mint, 'token migré (fin de courbe)');
  }
  if (S.positions[m.mint]) checkExit(m.mint);
}

// ---------- Copie « fantôme » : note chaque wallet comme si on l'avait copié ----------
function startShadow(w, mint) {
  const key = w + '|' + mint;
  if (shadows.has(key)) return;
  const sh = { t: now(), entry: 0, pending: true };
  shadows.set(key, sh);
  setTimeout(() => {
    const tk = tokens.get(mint);
    if (!tk || !tk.vS || !shadows.has(key)) return;
    sh.entry = price(tk); sh.pending = false;
    if (sh.exitAt) finishShadow(key, sh.exitAt);
  }, cfg.copyDelayMs);
}
function endShadow(w, mint) {
  const key = w + '|' + mint;
  const sh = shadows.get(key);
  if (!sh || sh.ending) return;
  sh.ending = true;
  setTimeout(() => {
    const tk = tokens.get(mint);
    if (!tk) return shadows.delete(key);
    if (sh.pending) { sh.exitAt = price(tk); return; }
    finishShadow(key, price(tk));
  }, cfg.copyDelayMs);
}
function finishShadow(key, exitPrice) {
  const sh = shadows.get(key);
  shadows.delete(key);
  if (!sh || !sh.entry) return;
  const costs = 2 * cfg.priorityFeeSol / cfg.positionSizeSol;
  const r = (exitPrice / sh.entry) * (1 - FEE) * (1 - FEE) - 1 - costs;
  const w = key.split('|')[0];
  const st = S.wallets[w] || (S.wallets[w] = { copies: [], last: 0 });
  st.copies.push({ t: now(), r: Math.max(-1, +r.toFixed(4)) });
  if (st.copies.length > 200) st.copies.shift();
  st.last = now();
}

function rankLeaders() {
  const since = now() - cfg.leaderLookbackHours * 3600e3;
  const out = [];
  for (const [w, st] of Object.entries(S.wallets)) {
    st.copies = st.copies.filter((c) => c.t >= since);
    // tout pump.fun passe ici : on oublie vite les wallets peu actifs, sinon la mémoire gonfle
    const idle = st.copies.length < cfg.leaderMinCopies && now() - st.last > cfg.forgetWalletHours * 3600e3;
    if (!st.copies.length || idle) { delete S.wallets[w]; continue; }
    const n = st.copies.length;
    if (n < cfg.leaderMinCopies) continue;
    const win = st.copies.filter((c) => c.r > 0).length / n;
    const score = st.copies.reduce((a, c) => a + c.r, 0);
    if (win * 100 < cfg.leaderMinWinRatePct || score <= 0) continue;
    out.push({ wallet: w, score: +score.toFixed(3), n, win: +(win * 100).toFixed(0), avg: +(score / n * 100).toFixed(1) });
  }
  out.sort((a, b) => b.score - a.score);
  const top = out.slice(0, cfg.leaderCount);
  for (const w of cfg.manualLeaders) if (!top.find((l) => l.wallet === w)) top.push({ wallet: w, score: null, n: 0, win: null, avg: null, manual: true });
  const prev = leaderSet;
  leaders = top;
  leaderSet = new Set(top.map((l) => l.wallet));
  for (const l of top) if (!prev.has(l.wallet)) log('Nouveau trader suivi : ' + short(l.wallet) + (l.manual ? ' (manuel)' : ' — ' + l.n + ' trades, ' + l.win + '% gagnants'));
}

// ---------- Portefeuille simulé ----------
const todayPnl = () => S.dayPnl[day()] || 0;

function tryCopyBuy(leader, mint, leaderSol, leaderTok) {
  const tk = tokens.get(mint);
  const why = (r) => log('Ignoré ' + (tk.symbol || short(mint)) + ' : ' + r);
  if (S.positions[mint]) return;
  if (Object.keys(S.positions).length >= cfg.maxOpenPositions) return why('déjà ' + cfg.maxOpenPositions + ' positions');
  if (todayPnl() <= -cfg.maxDailyLossSol) return why('perte max du jour atteinte');
  if (S.cash < cfg.positionSizeSol + cfg.priorityFeeSol) return why('plus assez de SOL');
  if (tk.mcap && (tk.mcap < cfg.minMarketCapSol || tk.mcap > cfg.maxMarketCapSol)) return why('market cap ' + tk.mcap.toFixed(0) + ' SOL hors limites');
  if (tk.pool && tk.pool !== 'pump') return why('plus sur la courbe pump.fun');
  const leaderPrice = leaderTok > 0 ? leaderSol / leaderTok : price(tk);
  S.positions[mint] = { mint, pending: true, leader, t: now() };   // réserve la place
  setTimeout(() => {
    const drop = (r) => { delete S.positions[mint]; why(r); };
    if (stale()) return drop('flux coupé au moment de copier');
    if (tk.pool !== 'pump') return drop('plus sur la courbe pump.fun');
    const p = price(tk);
    if (p > leaderPrice * cfg.maxChaseRatio) {
      delete S.positions[mint];
      return why('prix déjà ×' + (p / leaderPrice).toFixed(2) + ' depuis l\'achat du trader');
    }
    const size = cfg.positionSizeSol;
    const tok = buyOut(tk, size);
    S.cash -= size + cfg.priorityFeeSol;
    S.positions[mint] = {
      mint, leader, symbol: tk.symbol || '', name: tk.name || '',
      t: now(), cost: size + cfg.priorityFeeSol, tokens: tok,
      entry: (size + cfg.priorityFeeSol) / tok, peak: p, pxNow: p, closing: false,
    };
    log('ACHAT ' + (tk.symbol || short(mint)) + ' — ' + size + ' SOL, copie de ' + short(leader));
  }, cfg.copyDelayMs);
}

function value(pos) {
  const tk = tokens.get(pos.mint);
  if (!tk || !tk.vS) return Math.max(0, pos.tokens * (pos.pxNow || pos.entry) * (1 - FEE) - cfg.priorityFeeSol);
  return Math.max(0, sellOut(tk, pos.tokens) - cfg.priorityFeeSol);
}

function checkExit(mint) {
  const pos = S.positions[mint];
  if (!pos || pos.pending || pos.closing || stale()) return;   // pas de vente sur un prix périmé
  const tk = tokens.get(mint);
  if (!tk || !tk.vS) return;
  const p = price(tk);
  pos.pxNow = p;
  if (p > pos.peak) pos.peak = p;
  const x = p / pos.entry;
  const fromPeak = 1 - p / pos.peak;
  let reason = null;
  if (x >= cfg.takeProfitX) reason = 'objectif ×' + cfg.takeProfitX;
  else if (x <= 1 - cfg.stopLossPct / 100) reason = 'stop −' + cfg.stopLossPct + '%';
  else if (pos.peak / pos.entry >= cfg.trailingStartX && fromPeak * 100 >= cfg.trailingDropPct) reason = 'stop suiveur';
  else if (now() - pos.t >= cfg.maxHoldMin * 60e3) reason = 'durée max ' + cfg.maxHoldMin + ' min';
  if (reason) closePos(mint, reason);
}

function closePos(mint, reason) {
  const pos = S.positions[mint];
  if (!pos || pos.pending) return;
  const out = value(pos);
  S.cash += out;
  const pnl = out - pos.cost;
  S.dayPnl[day()] = (S.dayPnl[day()] || 0) + pnl;
  const tr = {
    mint, symbol: pos.symbol, leader: pos.leader, open: pos.t, close: now(),
    cost: +pos.cost.toFixed(5), out: +out.toFixed(5), pnl: +pnl.toFixed(5),
    pct: +(pnl / pos.cost * 100).toFixed(1), reason,
  };
  S.closed.unshift(tr);
  if (S.closed.length > 500) S.closed.pop();
  delete S.positions[mint];
  log((pnl >= 0 ? 'VENTE + ' : 'VENTE − ') + (pos.symbol || short(mint)) + ' ' + (pnl >= 0 ? '+' : '') + pnl.toFixed(4) + ' SOL (' + tr.pct + '%) — ' + reason);
  if (!fs.existsSync(JOURNAL)) fs.writeFileSync(JOURNAL, 'ouverture;fermeture;token;mint;trader;mise_sol;sortie_sol;pnl_sol;pnl_pct;raison\n');
  fs.appendFileSync(JOURNAL, [new Date(tr.open).toISOString(), new Date(tr.close).toISOString(), tr.symbol, mint, pos.leader, tr.cost, tr.out, tr.pnl, tr.pct, reason].join(';') + '\n');
}

// ---------- Entretien ----------
function pruneTokens(force) {
  const limit = now() - cfg.tokenWatchMin * 60e3;
  const busy = new Set(Object.keys(S.positions));
  for (const k of shadows.keys()) busy.add(k.split('|')[1]);
  let list = [...tokens.entries()].filter(([m, t]) => !busy.has(m));
  let drop = list.filter(([, t]) => t.last < limit);
  if (force && tokens.size - drop.length > cfg.maxWatchedTokens) {
    list.sort((a, b) => a[1].last - b[1].last);
    drop = list.slice(0, tokens.size - cfg.maxWatchedTokens + 200);
  }
  for (const [m] of drop) tokens.delete(m);
  const alive = new Set(tokens.keys());
  for (const k of holdings.keys()) if (!alive.has(k.split('|')[1])) holdings.delete(k);
  // copies fantômes trop vieilles : on clôt au dernier prix connu
  for (const [k, sh] of shadows) {
    if (now() - sh.t > cfg.maxHoldMin * 60e3 && !sh.ending) {
      const [w, m] = k.split('|');
      const tk = tokens.get(m);
      if (tk && sh.entry) finishShadow(k, price(tk)); else shadows.delete(k);
    }
  }
}

function equity() {
  let v = S.cash;
  for (const p of Object.values(S.positions)) if (!p.pending) v += value(p);
  return v;
}

function save() {
  const tmp = STATE_FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(S));
  fs.renameSync(tmp, STATE_FILE);
}

function short(a) { return a ? a.slice(0, 4) + '…' + a.slice(-4) : '?'; }

setInterval(() => { for (const m of Object.keys(S.positions)) checkExit(m); }, 1000);
setInterval(rankLeaders, 60e3);
setInterval(() => pruneTokens(false), 60e3);
setInterval(save, 30e3);

// ---------- Tableau de bord local ----------
function snapshot() {
  const closed = S.closed;
  const wins = closed.filter((c) => c.pnl > 0).length;
  return {
    mode: 'SIMULATION', capital: cfg.capitalSol, cash: S.cash, equity: equity(),
    pnlTotal: equity() - cfg.capitalSol, pnlDay: todayPnl(), maxDailyLoss: cfg.maxDailyLossSol,
    trades: closed.length, winRate: closed.length ? wins / closed.length * 100 : null,
    startedAt: S.startedAt, conn, watched: tokens.size, walletsScored: Object.keys(S.wallets).length,
    shadows: shadows.size,
    positions: Object.values(S.positions).filter((p) => !p.pending).map((p) => ({
      mint: p.mint, symbol: p.symbol, leader: p.leader, t: p.t, cost: p.cost, value: value(p),
      x: p.pxNow / p.entry,
    })),
    closed: closed.slice(0, 60), leaders, events: events.slice(0, 40),
    settings: { size: cfg.positionSizeSol, maxOpen: cfg.maxOpenPositions, tp: cfg.takeProfitX, sl: cfg.stopLossPct, delay: cfg.copyDelayMs },
  };
}

http.createServer((req, res) => {
  if (req.url.startsWith('/api/state')) {
    res.writeHead(200, { 'content-type': 'application/json', 'cache-control': 'no-store' });
    return res.end(JSON.stringify(snapshot()));
  }
  if (req.url === '/' || req.url.startsWith('/?')) {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
    return res.end(fs.readFileSync(path.join(DIR, 'dashboard.html')));
  }
  res.writeHead(404); res.end();
}).listen(cfg.dashboardPort, '127.0.0.1', () => {
  log('Tableau de bord : http://localhost:' + cfg.dashboardPort);
});

function stop() { save(); log('État sauvegardé. À plus.'); process.exit(0); }
process.on('SIGINT', stop);
process.on('SIGTERM', stop);

log('Bot copy-trading pump.fun — SIMULATION — capital ' + cfg.capitalSol + ' SOL, mise ' + cfg.positionSizeSol + ' SOL');
rankLeaders();
connect();
