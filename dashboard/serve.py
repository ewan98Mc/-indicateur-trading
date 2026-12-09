#!/usr/bin/env python3
"""Mini serveur local du tableau de bord SMCT.

Lance :  python3 serve.py
Ouvre :  http://localhost:8765

- /            -> le tableau de bord (index.html, dans ce dossier)
- /state.json  -> l'etat reel ecrit par l'EA SMCT_Export dans MT5
                  + les dernieres lignes du log des bots (MQL5/Logs)
N'ecoute que sur 127.0.0.1 : rien n'est visible depuis Internet.
"""
import datetime
import http.server
import json
import os
import re

PORT = 8765
HERE = os.path.dirname(os.path.abspath(__file__))
MT5 = os.path.expanduser(
    "~/Library/Application Support/net.metaquotes.wine.metatrader5/"
    "drive_c/Program Files/MetaTrader 5/MQL5"
)
STATE = os.path.join(MT5, "Files", "SMCT", "state.json")
LOGS = os.path.join(MT5, "Logs")
LINE = re.compile(r"^\S+\t\d+\t(\d\d:\d\d:\d\d)\.\d+\t([^\t]+)\t(.*)$")


def read_log(n=60):
    """Dernieres lignes des bots dans le log MT5 du jour (UTF-16)."""
    try:
        files = sorted(f for f in os.listdir(LOGS) if f.endswith(".log"))
    except OSError:
        return []
    out = []
    for name in reversed(files[-2:]):
        try:
            with open(os.path.join(LOGS, name), "rb") as fh:
                fh.seek(0, 2)
                size = fh.tell()
                fh.seek(max(0, size - 400_000))
                raw = fh.read()
            if size > 400_000 and len(raw) % 2:
                raw = raw[1:]
            text = raw.decode("utf-16-le", errors="ignore")
        except OSError:
            continue
        rows = []
        for ln in text.splitlines():
            m = LINE.match(ln.strip("\ufeff"))
            if m and m.group(2) not in ("Experts", "Terminal"):
                rows.append({"t": m.group(1), "src": m.group(2), "msg": m.group(3)})
        out = rows + out
        if len(out) >= n:
            break
    return out[-n:]


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **kw):
        super().__init__(*a, directory=HERE, **kw)

    def log_message(self, *a):
        pass

    def do_GET(self):
        if self.path.split("?")[0] != "/state.json":
            return super().do_GET()
        try:
            with open(STATE, "r", encoding="latin-1") as fh:
                data = json.load(fh)
            data["age"] = round(datetime.datetime.now().timestamp() - os.path.getmtime(STATE), 1)
            data["ok"] = True
        except (OSError, ValueError) as err:
            data = {"ok": False, "error": "state.json introuvable : attache SMCT_Export a un graphique (" + type(err).__name__ + ")"}
        data["log"] = read_log()
        body = json.dumps(data).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    print(f"Tableau SMCT : http://localhost:{PORT}  (Ctrl+C pour arreter)")
    http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
