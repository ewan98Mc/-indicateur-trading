# Bot copy-trading pump.fun — SIMULATION

Le bot suit les meilleurs traders pump.fun et **fait semblant** de copier leurs achats avec **1 SOL fictif**.
Aucun wallet, aucune clé privée, aucune vraie transaction. Le but : voir sur 1 à 2 semaines si la stratégie gagne avant de risquer de l'argent.

## Lancer sur le Mac

1. Installer **Node.js 22 ou plus** : https://nodejs.org (bouton « LTS »).
2. Récupérer le dossier `bot-pumpfun` (télécharger le repo en ZIP depuis GitHub, branche `claude/bold-cray-urnfib`).
3. Ouvrir le Terminal dans ce dossier puis taper :
   ```
   node bot.js
   ```
4. Ouvrir **http://localhost:8787** dans Safari ou Chrome : le tableau de bord.

Laisser le Terminal ouvert (le Mac ne doit pas se mettre en veille). `Ctrl + C` arrête le bot ; il reprend où il en était au prochain lancement. `node bot.js --reset` repart de 1 SOL.

## Comment il choisit les traders

1. Il écoute **tous** les achats/ventes sur pump.fun (flux public PumpPortal).
2. Pour chaque wallet, il note ce qu'aurait donné une copie : on achète **2 s après** lui (retard réaliste), on revend 2 s après qu'il vende, frais compris.
3. Les **10 wallets** les plus rentables sur 48 h (au moins 5 trades, au moins 50 % gagnants) deviennent les traders suivis. Le classement est refait chaque minute.

Il faut donc **30 min à quelques heures** avant le premier trade : le bot doit d'abord observer.

## Règles de la simulation (modifiables dans `config.json`)

| Réglage | Valeur | Rôle |
|---|---|---|
| `positionSizeSol` | 0,05 | mise par trade (5 % du capital) |
| `maxOpenPositions` | 5 | positions en même temps |
| `maxDailyLossSol` | 0,2 | perte max par jour, ensuite pause jusqu'au lendemain |
| `copyDelayMs` | 2000 | retard de copie simulé |
| `feePct` / `priorityFeeSol` | 1,25 % / 0,0005 | frais pump.fun + frais de priorité |
| `minLeaderBuySol` | 0,3 | on ignore les petits achats du trader |
| `takeProfitX` | 2 | vente à ×2 |
| `stopLossPct` | 35 | vente à −35 % |
| `trailingStartX` / `trailingDropPct` | 1,5 / 30 | stop suiveur dès ×1,5 |
| `maxHoldMin` | 30 | sortie forcée après 30 min |
| `manualLeaders` | [] | wallets à copier en plus (adresses) |

Pour tes réglages perso, crée `config.local.json` avec seulement les lignes à changer (il n'est pas envoyé sur GitHub).

## Fichiers produits

- `data/state.json` : l'état du portefeuille fictif.
- `data/journal.csv` : chaque trade (s'ouvre dans Numbers / Excel, séparateur `;`).

## À savoir

- Le résultat réel serait **moins bon** que la simulation : glissement, transactions ratées, bots plus rapides.
- La plupart des memecoins tombent à zéro. Ne passe en réel que si la simulation gagne sur plusieurs semaines, et seulement avec de l'argent que tu acceptes de perdre.
- Le jour où on passe en réel : wallet dédié, clé privée **uniquement sur ton Mac**, jamais dans GitHub ni dans une conversation.
