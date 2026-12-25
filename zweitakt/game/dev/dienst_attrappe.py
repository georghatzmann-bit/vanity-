#!/usr/bin/env python3
"""Nachgebauter Nachrichtendienst (wie ntfy) nur fuer Tests: POST /thema, GET /a,b,c/json?poll=1&since=810s.
Aufruf: python3 dev/dienst_attrappe.py PORT [--uhr=+300]   (--uhr: die Uhr des Dienstes geht anders)   GET /_zahl = Zaehler, POST /_weg = alles vergessen, POST /_aus | /_an = Dienst antwortet mit 503"""
import json, sys, time, re
from email.utils import formatdate
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
UHR = next((int(a[6:]) for a in sys.argv if a.startswith("--uhr=")), 0)
DA, Z = [], {"post": 0, "get": 0, "aus": False}
def jetzt(): return int(time.time()) + UHR
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def date_time_string(self, timestamp=None): return formatdate(jetzt(), usegmt=True)
    def gib(self, code, text):
        b = text.encode(); self.send_response(code); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_POST(self):
        b = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode("utf-8", "replace"); t = self.path.strip("/")
        if t == "_weg": DA.clear(); return self.gib(200, "ok")
        if t in ("_aus", "_an"): Z["aus"] = t == "_aus"; return self.gib(200, "ok")
        if t.startswith("_alt"): 
            for m in DA: m["time"] -= int(t[4:])
            return self.gib(200, "ok")
        Z["post"] += 1
        if Z["aus"]: return self.gib(503, "{}")
        if not re.fullmatch(r"[-_A-Za-z0-9]{1,64}", t) or len(b) > 4096: return self.gib(400, "{}")
        m = {"id": "x%d" % len(DA), "time": jetzt(), "event": "message", "topic": t, "message": b}; DA.append(m); self.gib(200, json.dumps(m))
    def do_GET(self):
        if self.path == "/_zahl": return self.gib(200, json.dumps(dict(Z, da=DA)))
        Z["get"] += 1
        if Z["aus"]: return self.gib(503, "{}")
        w = self.path.split("/")[1].split(","); s = re.search(r"since=(\d+)s", self.path); ab = jetzt() - int(s.group(1)) if s else 0
        self.gib(200, "".join(json.dumps(m) + "\n" for m in DA if m["topic"] in w and m["time"] >= ab))
ThreadingHTTPServer((next((a for a in sys.argv[2:] if a.count(".") == 3), "127.0.0.1"), int(sys.argv[1])), H).serve_forever()
