#!/usr/bin/env python3
"""Klaenge des Launchers, alle aus echten Aufnahmen (kunst/aufnahmen/, Urheber und Lizenzen in kunst/aufnahmen/QUELLEN.txt und docs/QUELLEN.md).
Der Motor ist eine wirkliche Simson Schwalbe: Tritte, Anspringen, Gasstoss, Leerlauf und die Schleifen fuer den Drehzahlmesser. Geschnitten und in der Lautheit angeglichen, nichts gerechnet, kein Hall.
  python3 kunst/klang.py            ->  assets/klang/*.wav und assets/klang.bin
  python3 kunst/klang.py packen     ->  nur assets/klang.bin (das steckt im Launcher, ein Zehntel der WAV-Dateien)"""
import os, subprocess, sys, wave
import numpy as np
HIER = os.path.dirname(os.path.abspath(__file__)); INST = os.path.dirname(HIER); sys.path.insert(0, HIER)
from klein import packe
ROH = HIER + "/aufnahmen/"; ZIEL = INST + "/assets/klang/"; SR = 44100

def lies(p):
    w = wave.open(p); x = np.frombuffer(w.readframes(w.getnframes()), np.int16).reshape(-1, w.getnchannels()) / 32768.; return x
def hol(name, sr=SR): return np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-i", ROH + name, "-ac", "1", "-ar", str(sr), "-f", "f32le", "-"], capture_output=True, check=True).stdout, np.float32).astype(float)
def schreib(name, x, fs=SR):
    os.makedirs(ZIEL, exist_ok=True); x = np.asarray(x); x = x[:, None] if x.ndim == 1 else x; w = wave.open(ZIEL + name + ".neu", "wb"); w.setnchannels(x.shape[1]); w.setsampwidth(2); w.setframerate(int(fs))
    w.writeframes((np.clip(x + np.random.default_rng(1).uniform(-.5, .5, x.shape) / 32768, -1, 1) * 32767).astype("<i2").tobytes()); w.close(); os.replace(ZIEL + name + ".neu", ZIEL + name + ".wav"); print("%-12s %.2f s  Spitze %.2f  %d KB" % (name, len(x) / fs, np.abs(x).max(), len(x) * x.shape[1] * 2 // 1024))
def rand(x, ein=.004, aus=.03): n, m = int(ein * SR), int(aus * SR); x = x.copy(); x[:n] *= .5 - .5 * np.cos(np.pi * np.arange(n) / n); x[-m:] *= .5 + .5 * np.cos(np.pi * np.arange(m) / m); return x
def hoch(x, f, sr=SR): X = np.fft.rfft(x); g = np.fft.rfftfreq(len(x), 1 / sr); return np.fft.irfft(X / np.sqrt(1 + (f / np.maximum(g, 1e-3)) ** 4), len(x))
def zart(x, grenze): return np.where(np.abs(x) > grenze * .7, np.sign(x) * (grenze * .7 + grenze * .3 * np.tanh((np.abs(x) - grenze * .7) / (grenze * .3))), x)       # fasst nur einzelne Spitzen an

def naht(a, b, spiel=.05, blende=.05):
    """haengt b an a: sucht in den ersten spiel Sekunden von b die Stelle, an der die Zuendungen zueinander passen, und blendet dort kurz ueber"""
    n, m = int(blende * SR), int(spiel * SR); e = a[-n:]; k = [np.dot(e, b[i:i + n]) / (np.linalg.norm(b[i:i + n]) + 1e-9) for i in range(0, m, 4)]; i = int(np.argmax(k)) * 4; r = np.linspace(0, np.pi / 2, n); c = max(k) / (np.linalg.norm(e) + 1e-9); w = np.cos(r) ** (2 if c > .5 else 1), np.sin(r) ** (2 if c > .5 else 1)
    print("   Naht: Versatz %4.1f ms, Aehnlichkeit %.2f" % (i / SR * 1000, c)); return np.concatenate([a[:-n], e * w[0] + b[i:i + n] * w[1], b[i + n:]])

# Zeiten, nach denen sich Startfilm (Auftakt.cs), Nadel (Drehzahlmesser.cs) und Spielstart (Fenster.xaml.cs) richten:
# Tritt 0,10  |  Tritt 0,92  |  laeuft ab 1,88, hoechste Drehzahl 2,08  |  Gasstoss, Spitze bei 3,75  |  Leerlauf ab 4,5, blendet ab 5,6 aus
def anspringen():
    """Eine Schwalbe wird angetreten: der erste Tritt reicht nicht, beim zweiten kommt sie, dreht hoch, ein Gasstoss, faellt in den Leerlauf"""
    x = hoch(hol("schwalbe_antreten.ogg"), 38); s = lambda a, b: x[int(a * SR):int(b * SR)]
    e, z = rand(s(2.32, 3.16), .01, .34), rand(s(15.06, 17.62), .16, .001); i = int((.92 - (15.44 - 15.06)) * SR); y = np.zeros(i + len(z)); y[:len(e)] += e; y[i:] += z; y = naht(y, s(6.70, 8.16)); y = naht(y, s(17.98, 21.10) * 1.12)
    t = np.arange(len(y)) / SR; y = y * np.interp(t, [0, 1.6, 1.9, 5.4, t[-1]], [1.45, 1.45, 1, 1, 0]) ** 1; y = zart(y * 1.42, .80); schreib("anspringen", rand(y, .01, .1))

def auftakt():
    """Der Schriftzug schlaegt ein: der Staender der Schwalbe klappt gegen den Rahmen. Schlag bei 0,62"""
    x = hoch(hol("schwalbe_antreten.ogg"), 45); y = np.zeros(int(1.15 * SR)); a = x[int(.90 * SR):int(1.36 * SR)]; i = int((.62 - (.985 - .90)) * SR); y[i:i + len(a)] = rand(a, .02, .16); schreib("auftakt", zart(y / np.abs(y).max() * .75, .45))

def umdrehungen(x, sr, f0):
    """Zuendzeitpunkte: folgt Umdrehung fuer Umdrehung der Welle, erste Schaetzung f0 (Hz). Vergleicht mit dem Mittel der letzten Umdrehungen, so bleibt die Spur auch bei Aussetzern stehen"""
    k = np.hanning(int(.0016 * sr)); e = np.convolve(np.abs(x), k / k.sum(), "same"); e -= np.convolve(e, np.ones(int(.05 * sr)) / int(.05 * sr), "same"); p = sr / f0; j = int(p) + int(np.argmax(e[int(p):int(2 * p)])); m = [j]; muster = None
    while m[-1] + 2.2 * p < len(x):
        w = int(p); a = m[-1] - w // 2; stueck = e[a:a + w]; muster = stueck if muster is None or len(muster) != w else muster * .75 + stueck * .25; l = np.arange(int(p * .90), int(p * 1.11)); c = np.array([np.dot(muster, e[a + q:a + q + w]) / (np.linalg.norm(e[a + q:a + q + w]) + 1e-9) for q in l]); c -= np.abs(l - p) / p * .8 * abs(c).max(); q = l[int(np.argmax(c))]; m.append(m[-1] + int(q)); p = p * .8 + q * .2
        if len(muster) != int(p): muster = np.interp(np.linspace(0, 1, int(p)), np.linspace(0, 1, len(muster)), muster)
    return np.array(m)
def schleife(x, sr, ab, bis, f0, spr, umd, u=6):
    """umd Umdrehungen zu je spr Werten, nahtlos: die Stelle wird so gewaehlt, dass Ende und Anfang am besten passen, dort u Umdrehungen lang ueberblendet. Jede Umdrehung bleibt, wie sie aufgenommen wurde"""
    s = x[int(ab * sr):int(bis * sr)]; m = umdrehungen(s, sr, f0); rpm = 60 * sr / np.diff(m).mean(); streu = np.diff(m).std() / np.diff(m).mean(); v = np.convolve(np.pad(np.diff(m).astype(float), 6, "edge"), np.hanning(15)[1:-1] / np.hanning(15).sum(), "valid"); m2 = m[0] + np.concatenate([[0], np.cumsum(v)])          # nur der langsame Gang der Drehzahl wird geglaettet, das Zittern von Zuendung zu Zuendung bleibt
    w = int(.5 * sr); c = np.concatenate([[0], np.cumsum(np.pad(s * s, (w // 2, w - w // 2), "reflect"))]); s = s / np.sqrt((c[w:] - c[:-w])[:len(s)] / w); i = np.arange((len(m) - 1) * spr) / spr; y = np.interp(np.interp(i, np.arange(len(m)), m2), np.arange(len(s)), s)
    frei = len(m) - 1 - umd - u; assert frei >= 0, (len(m), umd); g = [np.corrcoef(y[k * spr:(k + u) * spr], y[(k + umd) * spr:(k + umd + u) * spr])[0, 1] for k in range(frei + 1)]; k = int(np.argmax(g)); a = y[k * spr:(k + umd) * spr].copy(); r = np.linspace(0, np.pi / 2, u * spr); c = max(g); w = 2 if c > .5 else 1
    a[:u * spr] = a[:u * spr] * np.sin(r) ** w + y[(k + umd) * spr:(k + umd + u) * spr] * np.cos(r) ** w; print("   Schleife %5.0f U/min (Streuung je Umdrehung %.1f %%), %d Umdrehungen = %.1f s, Aehnlichkeit an der Naht %.2f" % (rpm, streu * 100, umd, umd * 60 / rpm, c)); return rpm, a / a.std()
def leerlauf():
    """drei nahtlose Schleifen hintereinander: Leerlauf, halbes Gas, hohe Drehzahl. Lage und Drehzahl stehen in Klang.cs"""
    sr = 48000; a, b = hoch(hol("schwalbe_antreten.ogg", sr), 40, sr), hoch(hol("schwalbe_laeuft.ogg", sr), 40, sr); t = []; ab = 0
    for q, von, bis, f0, spr, umd in ((a, 18.85, 21.1, 47., 512, 80), (b, 50.6, 55.4, 60.3, 512, 240), (b, 5.2, 8.6, 104., 320, 240)):
        rpm, y = schleife(q, sr, von, bis, f0, spr, umd); y = zart(y / 3.6, .95); t.append(y); print("   new Schleife { Rpm = %.0f, JeUmdrehung = %d, Umdrehungen = %d, Ab = %d }" % (rpm, spr, umd, ab)); ab += len(y)
    schreib("leerlauf", np.concatenate(t), 32000)

def bedienung():
    """Schalter und Tasten (Kenney), ein Schluessel im Schloss (rubberduck), Zuendschloss und Staender der Schwalbe. Kurz und leise"""
    x = hoch(hol("schwalbe_antreten.ogg"), 60)
    def kurz(name, y, spitze, vor=.006, lang=.12):
        i = max(0, int(np.argmax(np.abs(y) > np.abs(y).max() * .25)) - int(vor * SR)); y = rand(y[i:i + int(lang * SR)], .002, lang * .5); schreib(name, zart(y / np.abs(y).max() * spitze * 1.15, spitze))
    kurz("klick", hol("schalter_1.wav"), .42, lang=.13); kurz("hover", hol("taste.wav"), .13, lang=.05); kurz("zurueck", hol("schalter_2.wav"), .34, lang=.15); kurz("schritt", hol("schluessel.ogg"), .30, lang=.20); kurz("fehler", x[int(12.84 * SR):int(13.22 * SR)], .50, lang=.36)

# ---------------------------------------------------------------- klein packen
BLOCK = dict(anspringen=512, auftakt=256, leerlauf=1024, klick=128, hover=128, schritt=256, zurueck=128, fehler=256)          # Laenge eines Blocks: kurz fuer Klicks, damit nichts vorausklingt
GUT = dict(anspringen=5, auftakt=4, klick=4, hover=4, schritt=4, zurueck=4, fehler=4, leerlauf=2)                                  # so viel dB feiner als noetig: Aufnahmen rauschen von selbst, da hoert man Fehler eher
def baender(n, rate):
    f, g = 0., [0]
    while g[-1] < n: f = max(f * 1.17, f + 90); g.append(min(n, max(g[-1] + 4, int(f / (rate / 2) * n))))
    return g
def packen():
    """MDCT (Sinusfenster), je Band eine Schrittweite in 1,5-dB-Stufen, Werte als Byte, alles zusammen durch LZMA. Gegenstueck: setup/Klangdatei.cs"""
    import struct
    kopf, strom = b"", b""
    for name, n in BLOCK.items():
        w = wave.open(ZIEL + name + ".wav"); rate = 32000 if name == "leerlauf" else 44100; x = lies(ZIEL + name + ".wav"); kan = x.shape[1]; x = np.stack([(x[:, 0] + x[:, 1]) / 2, (x[:, 0] - x[:, 1]) / 2], 1) if kan == 2 else x
        lang = len(x); fr = lang // n + 2; y = np.zeros(((fr + 1) * n, kan)); y[n:n + lang] = x; fen = np.sin(np.pi * (np.arange(2 * n) + .5) / (2 * n)); C = np.cos(np.pi / n * np.outer(np.arange(2 * n) + .5 + n / 2, np.arange(n) + .5)); b = baender(n, rate); roh = b""; zurueck = np.zeros_like(y)
        for k in range(kan):
            X = np.stack([(y[i * n:(i + 2) * n, k] * fen) @ C for i in range(fr)]) * np.sqrt(2. / n); q = np.zeros((fr, n), np.int8); s = np.zeros((fr, len(b) - 1), np.uint8)
            for j, (a, e) in enumerate(zip(b, b[1:])):
                mitte = (a + e) / 2 / n * rate / 2; abstand = np.interp(mitte, [0, 400, 2500, 8000, 14000], [21, 20, 16, 11, 8]) + GUT.get(name, 0); r = np.sqrt((X[:, a:e] ** 2).mean(1)); still = 10 ** (np.interp(mitte, [0, 60, 200, 1000, 4000, 9000, 14000, 17000], [-60, -66, -80, -88, -94, -84, -66, -40]) / 20)
                st = np.maximum(np.maximum(r * 10 ** (-abstand / 20), still) * 3.46, np.abs(X[:, a:e]).max(1) / 126.4); g = np.clip(np.ceil(4 * np.log2(st) + 100), 1, 255); v = np.round(X[:, a:e] / 2 ** ((g[:, None] - 100) / 4)); leer = ~v.any(1); g[leer] = 0; q[:, a:e] = v; s[:, j] = g
            for i in range(1, fr): s[i][s[i] == 0] = s[i - 1][s[i] == 0]          # leere Baender behalten die Stufe des Vorgaengers, das packt besser
            X = q * np.repeat(2 ** ((s.astype(float) - 100) / 4), np.diff(b), 1); z = (X * np.sqrt(2. / n)) @ C.T * fen
            for i in range(fr): zurueck[i * n:(i + 2) * n, k] += z[i]
            d = np.diff(s.astype(np.int16), axis=0, prepend=0).astype(np.int8); zz = lambda v: ((v.astype(np.int16) << 1) ^ (v.astype(np.int16) >> 15)).astype(np.uint8)
            roh += zz(d).T.tobytes() + zz(q).T.tobytes()
        f = zurueck[n:n + lang] - x; print("%-11s %6.2f s  Abstand %.1f dB  allein %d KB" % (name, lang / rate, 10 * np.log10((x ** 2).sum() / (f ** 2).sum()), len(packe(roh, 0, 0, 0)) // 1000))
        kopf += struct.pack("<12s5i", name.encode(), kan, lang, n, fr, rate); strom += roh
        if "hoeren" in sys.argv: z = zurueck[n:n + lang]; z = np.stack([z[:, 0] + z[:, 1], z[:, 0] - z[:, 1]], 1) if kan == 2 else z; np.save(sys.argv[-1] + "/" + name + ".npy", z)
    d = min((packe(struct.pack("<i", len(BLOCK)) + kopf + strom, lc, 0, 0) for lc in (0, 1, 2, 3)), key=len); open(ZIEL[:-1] + ".bin", "wb").write(d); print("klang.bin", len(d) // 1000, "KB")
if __name__ == "__main__":
    if "packen" not in sys.argv: anspringen(); auftakt(); leerlauf(); bedienung()
    packen()
