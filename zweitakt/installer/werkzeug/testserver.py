#!/usr/bin/env python3
"""Kleiner Webserver zum Ausprobieren des Launchers, benimmt sich wie die Ablage bei GitHub: leitet jede Datei auf eine Adresse weiter, die nur kurz gilt, kann Teilstuecke (Range).
Aufruf: python3 installer/werkzeug/testserver.py <ablage-ordner> <port> [--mbs=9] [--abriss=14] [--weg=20:8] [--gilt=60]      dann: ZWEITAKT-Launcher.exe /test /quelle=http://127.0.0.1:<port>
  --mbs=N       Tempo aller Verbindungen zusammen in MB/s          --abriss=N    nach N MB alle offenen Verbindungen einmal kappen
  --weg=A:D     A Sekunden nach der ersten grossen Datei D Sekunden lang nicht erreichbar (WLAN weg)          --gilt=N   weitergeleitete Adressen gelten N Sekunden, danach 403
Fehlerfaelle fuer die feste Adresse (manifest.json, Launcher). FALL gilt fuer die ersten N Anfragen (--fallzahl=N), ohne Zahl immer:
  --fall=404 | 407 | 403 | 503       antwortet mit diesem Fehler                  --fall=haengt     nimmt die Anfrage an und schweigt
  --fall=webseite                    schickt eine Sperrseite statt der Liste      --fall=kappt      legt sofort auf
  --fall=alt --altmanifest=DATEI     gibt eine aeltere manifest.json aus, wie ein Zwischenspeicher
Sagt an, wie viele Downloads gleichzeitig laufen ("--- gleichzeitig: 6"). Nach einer Pause im Launcher kann die Zahl kurz zu hoch sein.
<ablage-ordner> kommt aus tools/ablage.py und hat die Ordner fest/ und version/"""
import http.server, os, re, sys, threading, time, urllib.parse
frei = [a for a in sys.argv[1:] if not a.startswith("--")]; opt = dict(a[2:].partition("=")[::2] for a in sys.argv[1:] if a.startswith("--"))
if len(frei) != 2: sys.exit(__doc__)
ORDNER, PORT = os.path.abspath(frei[0]), int(frei[1]); TEMPO = float(opt.get("mbs", 0)) * 1e6; ABRISS = float(opt.get("abriss", 0)) * 1e6; GILT = float(opt.get("gilt", 0)); AB, DAUER = [float(x) for x in opt.get("weg", "0:0").split(":")]
FALL = opt.get("fall", ""); FALLZAHL = int(opt.get("fallzahl", 1 << 30)); fall_nr = [0]
schloss = threading.Lock(); druck = threading.Lock(); stand = {"weg": 0, "kappen": 0, "frei_ab": 0.0, "erste": 0.0, "jetzt": 0, "hoechstens": 0}

def sag(text):          # eine Zeile am Stueck, sonst mischen sich die Zeilen mehrerer Leitungen
    with druck: sys.stdout.write(text + "\n"); sys.stdout.flush()

def ort(marke, name):
    o = "fest" if marke in ("zweitakt", "fest") else "version" if marke == "version" or marke.startswith("zweitakt-v") else None; p = os.path.join(ORDNER, o or "", os.path.basename(name)); return p if o and os.path.isfile(p) else None

class Anfrage(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def leer(self, code, ziel=None):
        self.send_response(code); self.send_header("Content-Length", "0")
        if ziel: self.send_header("Location", ziel)
        self.end_headers()
    def fall(self):
        sag("--- Fehlerfall " + FALL)
        if FALL.isdigit(): self.leer(int(FALL))
        elif FALL == "haengt": time.sleep(60); self.close_connection = True
        elif FALL == "kappt": self.close_connection = True; self.connection.close()
        else:
            b = b"<!DOCTYPE html><html><body>Diese Seite ist gesperrt</body></html>" if FALL == "webseite" else open(opt["altmanifest"], "rb").read()
            self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        w = [urllib.parse.unquote(x) for x in self.path.split("?")[0].strip("/").split("/")]; jetzt = time.time()
        if stand["erste"] and AB and AB <= jetzt - stand["erste"] < AB + DAUER: self.connection.close(); self.close_connection = True; return
        if FALL and w[0] in ("fest", "zweitakt") and w[-1] == "manifest.json":
            with schloss: fall_nr[0] += 1; dran = fall_nr[0] <= FALLZAHL
            if dran: self.fall(); return
        if w[0] == "a" and len(w) == 4:
            if GILT and jetzt - float(w[1]) > GILT: self.leer(403); return
            w = w[2:]
        elif len(w) == 2 and ort(*w): self.leer(302, "http://%s/a/%.2f/%s" % (self.headers["Host"], jetzt, "/".join(urllib.parse.quote(x) for x in w))); return
        p = ort(*w) if len(w) == 2 else None
        if not p: self.leer(404); return
        n = os.path.getsize(p); ab, bis = 0, n - 1; m = re.match(r"bytes=(\d+)-(\d*)$", self.headers.get("Range", ""))
        if m: ab = int(m[1]); bis = min(int(m[2] or bis), n - 1)
        if ab > bis and n: self.leer(416); return
        self.send_response(206 if m else 200); self.send_header("Accept-Ranges", "bytes"); self.send_header("Content-Length", str(bis - ab + 1))
        if m: self.send_header("Content-Range", "bytes %d-%d/%d" % (ab, bis, n))
        self.end_headers(); runde = stand["kappen"]; zaehlt = p.endswith(".bin") and ab <= bis
        if p.endswith(".bin") and not stand["erste"]: stand["erste"] = jetzt
        if zaehlt:
            with schloss:
                stand["jetzt"] += 1
                if stand["jetzt"] > stand["hoechstens"]: stand["hoechstens"] = stand["jetzt"]; sag("--- gleichzeitig: %d" % stand["hoechstens"])
        try: self.schicken(p, ab, bis, runde, zaehlt)
        finally:
            if self.gezaehlt:
                with schloss: stand["jetzt"] -= 1
    def schicken(self, p, ab, bis, runde, zaehlt):
        self.gezaehlt = zaehlt
        with open(p, "rb") as f:
            f.seek(ab)
            while ab <= bis:
                b = f.read(min(1 << 16, bis - ab + 1)); warte = 0
                with schloss:
                    stand["weg"] += len(b)
                    if ABRISS and not stand["kappen"] and stand["weg"] > ABRISS: stand["kappen"] = 1; sag("--- alle Verbindungen gekappt")
                    if TEMPO: stand["frei_ab"] = max(stand["frei_ab"], time.time()) + len(b) / TEMPO; warte = stand["frei_ab"] - time.time()
                if runde != stand["kappen"] or (AB and AB <= time.time() - stand["erste"] < AB + DAUER): self.close_connection = True; self.connection.close(); return
                if warte > 0: time.sleep(warte)
                if self.gezaehlt and ab + len(b) > bis:          # vor dem letzten Byte: danach darf der Launcher schon das naechste Stueck holen
                    with schloss: stand["jetzt"] -= 1; self.gezaehlt = False
                self.wfile.write(b); ab += len(b)
    def log_message(self, fmt, *a): sag("%s %s %s" % (time.strftime("%H:%M:%S"), fmt % a, self.headers.get("Range", "") if getattr(self, "headers", None) else ""))
    def handle_one_request(self):
        try: super().handle_one_request()
        except (ConnectionError, OSError, ValueError): self.close_connection = True

if __name__ == "__main__": http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Anfrage).serve_forever()
