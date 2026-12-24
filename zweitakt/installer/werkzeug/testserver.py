#!/usr/bin/env python3
"""Kleiner Webserver zum Ausprobieren des Setups: kann Fortsetzen (Range), Tempo begrenzen und einmal mittendrin abreissen.
Aufruf: python3 installer/werkzeug/testserver.py <ordner> <port> [MB/s] [abriss-nach-MB]    dann: Setup.exe /quelle=http://127.0.0.1:<port>"""
import http.server, os, re, sys, time, urllib.parse
ORDNER, PORT = os.path.abspath(sys.argv[1]), int(sys.argv[2]); TEMPO = float(sys.argv[3]) if len(sys.argv) > 3 else 0; ABRISS = [float(sys.argv[4]) * 1e6 if len(sys.argv) > 4 else 0]

class Anfrage(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def do_GET(self):
        p = os.path.join(ORDNER, os.path.basename(urllib.parse.unquote(self.path.split("?")[0])))
        if not os.path.isfile(p): self.send_error(404); return
        n = os.path.getsize(p); ab = 0; m = re.match(r"bytes=(\d+)-", self.headers.get("Range", ""))
        if m: ab = min(int(m.group(1)), n)
        self.send_response(206 if m else 200); self.send_header("Accept-Ranges", "bytes"); self.send_header("Content-Length", str(n - ab))
        if m: self.send_header("Content-Range", "bytes %d-%d/%d" % (ab, n - 1, n))
        self.end_headers(); t0 = time.time(); weg = 0
        with open(p, "rb") as f:
            f.seek(ab)
            while True:
                b = f.read(1 << 16)
                if not b: break
                self.wfile.write(b); weg += len(b)
                if ABRISS[0] and weg > ABRISS[0]: ABRISS[0] = 0; self.close_connection = True; self.connection.close(); return
                if TEMPO: time.sleep(max(0, weg / (TEMPO * 1e6) - (time.time() - t0)))
    def log_message(self, fmt, *a): print(self.address_string(), fmt % a, self.headers.get("Range", "") if hasattr(self, "headers") and self.headers else "", flush=True)
    def handle_one_request(self):
        try: super().handle_one_request()
        except (ConnectionError, OSError, ValueError): self.close_connection = True

if __name__ == "__main__": http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Anfrage).serve_forever()
