"""Klangfamilie "ninja": 125er Einzylinder-VIERTAKTER mit offenem Rohr (Endtopf fehlt). Alles gerechnet, keine Aufnahme im Projekt.

ACHTUNG, seit 0.2.2 NICHT mehr der Satz im Spiel: der kommt aus echten Aufnahmen (synth_audio_ninja_echt.py, 8 statt 7 Drehzahlen). Von hier stammen nur noch der Haeuserhall, die Antwort
der Haeuser und das Muster des Begrenzers. Ein Aufruf ohne NINJA_GERECHNET=1 schreibt darum nichts.

Weg eines Schlags: Gasrechnung (synth_audio_ninja.c: Zylinder, Ventile, Rohr mit Kat-Einsatz) -> Schalldruck an der Muendung -> Knack am Ventil und
Strahlrauschen -> Klingeln von Rohr und Verkleidung (gedaempfte Eigentoene) -> Klangfarbe. Eigentoene, Klangfarbe und Rauschanteile sind Zahlen,
die gegen das Klangbild echter Fahrten abgestimmt wurden (KL). Ein Schlag je zwei Umdrehungen: alle Schleifen haben gerade Umdrehungszahlen.

Aufruf: python3 tools/synth_audio_ninja.py [vor <von> <bis>] [motor] [knall]     Ergebnis: game/assets/audio/motor/ninja_*.wav, fx/ninja_*.wav, scripts/audio/ninja_table.gd"""
import os, sys, zlib, subprocess, tempfile, ctypes as C
import numpy as np
from scipy import signal
from synth_audio_dsp import *
from synth_audio_dsp import _d, _f
from synth_audio_motor import profile, seam, deriv, modal_loop, soft, decim, wobble, norm

RPM = [1500, 2400, 3500, 5000, 7000, 9200, 11200]         # 0 = Leerlauf, dann sechs Stufen
SPR = [1920, 1152, 768, 576, 400, 320, 256]               # Werte je Umdrehung im Spiel
REV = [96, 118, 146, 186, 230, 276, 320]                  # immer gerade (Viertakt)
REF = 12.5                                                # Umdrehungen/s bei pitch_scale 1, wie bei den Zweitaktern
LAST = ["zug", "teil", "schub"]

def _lib():
    src = os.path.join(HERE, "synth_audio_ninja.c"); cache = os.path.join(tempfile.gettempdir(), "zt_audio_ninja_%d.so" % int(max(os.path.getmtime(src), os.path.getmtime(os.path.join(HERE, "synth_audio.c")))))
    if not os.path.exists(cache):
        tmp = cache + ".%d" % os.getpid()
        subprocess.check_call([os.environ.get("CC", "gcc"), "-O3", "-march=x86-64-v3", "-ffast-math", "-fno-finite-math-only", "-shared", "-fPIC", "-w", "-o", tmp, src, "-lm"]); os.replace(tmp, cache)
    L = C.CDLL(cache); D, I = C.c_double, C.c_int
    L.zt_ninja.argtypes = [_d, I, D, _d, I, D, _d, I, D, D, I, I, I, C.c_ulonglong, _d, I, _d, I] + [_f] * 6; L.zt_ninja.restype = I; return L
NIN = _lib()

# Rohr: Stutzen, Kruemmer, Kat-Einsatz, offenes Ende (Laenge, D Anfang, D Ende in m). Laenge aus den Bildern: 0,85 m vom Ventil bis zur Muendung
ROHR = [(.053, .030, .0284), (.30, .0284, .0284), (.46, .0284, .0305), (.04, .0305, .033)]
SAUG = [(.05, .050, .034), (.07, .032, .032), (.13, .030, .029)]
MOT = dict(evo=128, evc=378, ivo=342, ivc=590, aE=4.9e-4, aI=6.4e-4, ign=30, bd=52, var=.45, TwE=600, frE=.015, misf=.42, fuel=2.65e6, patsch=0., leer=.02, kR=2000., kA=.53, kB=.62)

def rechne(rpm, thr, rec, spr, seed=1, zuend=(1.,), schuss=(), dx=.0085, **k):
    P = dict(MOT); P.update(k); nE, dE, AE = profile(P.get("rohr", ROHR), dx); nI, dI, AI = profile(SAUG, .010)
    Q = f_([.058, .0473, .093, 11.7] + [P[n] for n in ("evo", "evc", "ivo", "ivc", "aE", "aI", "ign", "bd", "var", "TwE", "frE", "misf", "fuel", "patsch", "leer", "kR", "kA", "kB")])
    o = [np.zeros(spr * rec, np.float32) for _ in range(5)]; info = np.zeros(8, np.float32); v = f_(zuend); kk = f_(np.array(schuss, float).ravel() if len(schuss) else [0.])
    r = NIN.zt_ninja(Q, nE, dE, AE, nI, dI, AI, nI // 2, rpm, thr, spr, 16, rec, seed, v, len(v), kk, len(schuss), *o, info)
    if r: raise RuntimeError("Kern instabil bei %d/min Gas %.2f (Spiel %d)" % (rpm, thr, r))
    return [a.astype(float) for a in o], info

# Klang ab der Muendung. toene: (Hz, Abklingen T60 s, Anteil); farbe: (Hz, dB, Breite); knack/strahl: Rauschanteile; boden: Rueckwurf (ms, Anteil)
KL = dict(toene=[(283, .030, .7), (572, .034, 1.), (1160, .018, .75), (1830, .012, .45), (2750, .009, .35), (4100, .007, .2)], knack=.20, strahl=.20, boden=(1.4, .2), dicht=3.2)
# Klangfarbe (dB je Terz) bei drei Zustaenden; dazwischen wird nach Drehzahl und Last gemischt
TERZ = [63, 100, 125, 160, 200, 250, 315, 400, 500, 630, 800, 1000, 1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000, 12000]
FARBE = {"leer": [3.5, 7.1, -1.2, 0.1, 4.5, 1.5, -4.0, -1.8, 2.6, 2.6, 0.1, -0.0, 2.7, 0.8, -1.4, -2.0, -4.0, -5.7, -6.3, -5.5, -5.5, -5.5], "mitte": [2.7, 5.3, -0.9, -1.3, -2.0, -2.2, -0.2, -0.7, 1.0, 6.1, 8.0, 3.9, 0.1, -3.1, -2.9, -1.2, -2.3, -4.7, -2.7, 2.6, 2.6, 2.6], "hoch": [2.2, 4.4, 1.9, -1.4, -2.9, -2.6, 1.5, 1.4, -5.7, -5.8, -0.2, 0.4, 3.1, 4.3, 3.0, 2.7, 4.3, 6.5, 6.9, 5.9, 5.9, 5.9]}
def farbe(f, g): return db(np.interp(np.log(np.maximum(f, 20.)), np.log(TERZ), g))

def rausch(n, f, rng, a, b, s=1): y = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * hp(f, a, s) * lp(f, b, s), n); return y / y.std()
def klang(mo, fl, fs, rng, K=KL, farb=None, gas=0., hoch=0.):
    """Massenstrom an der Muendung + Ventilstroemung (beide als geschlossene Schleife) -> Schalldruck. gas 0..1: mit Last klingelt das Rohr staerker und der Schlag wird dichter; hoch 0..1: Drehzahl"""
    n = len(mo); f = np.fft.rfftfreq(n, 1 / fs); p = deriv(mo, fs) / (4 * np.pi); r0 = p.std()
    # Strahl: Rauschen waechst mit der Ausstroemgeschwindigkeit, im Schall zischt und knattert es
    u = np.abs(mo) / 5.5e-4; e = (u / 230.) ** 2. + (.04 + .10 * hoch) * np.mean(u / 230.) ** 1.5; strahl = rausch(n, f, rng, 1400, 7500) * np.minimum(e, 6.); strahl *= 6.0 * K["strahl"]
    # Knack: Ueberdruck zischt durch den gerade oeffnenden Ventilspalt, kurz bevor der Schlag die Muendung erreicht
    v = np.maximum(fl, 0); v = np.fft.irfft(np.fft.rfft(v) * lp(f, 1500, 1), n); v = np.roll(np.maximum(v, 0), int(.0004 * fs)); v = v ** (1 + .6 * gas); v = v / (np.sqrt(np.mean(v * v)) + 1e-12); knack = rausch(n, f, rng, 1800, 5200) * np.minimum(v, 5.) * r0 * K["knack"]
    x = soft(p, K["dicht"] * (1.3 - .60 * gas)) + strahl + knack
    # Klingeln: das aufspringende Ventil schlaegt Rohr und Verkleidung an, spaetere Druckfronten etwas nach
    toene = [(a, t * (1 - .3 * hoch), g * (a / 570.) ** (.6 * hoch)) for a, t, g in K["toene"]]
    on = np.maximum(deriv(np.fft.irfft(np.fft.rfft(np.maximum(fl, 0)) * lp(f, 4500, 1), n), fs), 0); on = np.roll(on, int(.0012 * fs)); fr = np.maximum(deriv(np.fft.irfft(np.fft.rfft(p) * lp(f, 2500, 1), n), fs), 0) ** 1.3
    kl = [modal_loop(q - q.mean(), [(a, t, g / (fs * t)) for a, t, g in toene], fs) for q in (on, fr)]; kl = kl[0] / (kl[0].std() + 1e-12) + .45 * kl[1] / (kl[1].std() + 1e-12); x = soft(x + kl / kl.std() * r0 * (.85 + .75 * gas), 3.4 - .5 * gas + .5 * hoch)
    d, g = K["boden"]; X = np.fft.rfft(x); X *= 1 + g * np.exp(-2j * np.pi * f * d / 1000.) * lp(f, 3500, 1)
    return np.fft.irfft(X * (farbe(f, farb) if farb is not None else 1.), n)

# --- Schleifen ------------------------------------------------------------------------------------------------------------------
def mischfarbe(rpm, last):
    a = np.array(FARBE["leer"]); m = np.array(FARBE["mitte"]); h = np.array(FARBE["hoch"]); q = np.interp(np.log2(rpm), np.log2([1800, 4300, 10500]), [0, 1, 2]); g = a + (m - a) * min(q, 1) + (h - m) * max(q - 1, 0)
    if last == "schub": g = .5 * g + .5 * a
    if last == "teil": g = .75 * g + .25 * a
    g[0] = min(g[0], 3.); g[1] = min(g[1], 4.); return g                                        # ganz unten hoert das Handy nichts: dort zaehlt die Rechnung
def dampf(f):
    """Serientopf: dumpf, ohne Knack und Zischen"""
    return lp(f, 950, 1) * lp(f, 3200, 2) * bell(f, 160, 5, .8) * bell(f, 480, -5, 1.4) * bell(f, 1100, 3, 1.5) * hp(f, 45)

def begrenzer(n, rng):
    """Zuendmuster am Drehzahlbegrenzer: Gruppen aus Zuenden und Aussetzen"""
    v = []
    while len(v) < n: a, b = [(3, 2), (4, 3), (3, 3), (4, 2)][rng.integers(4)]; v += [1.] * a + [0.] * b
    return v[:n]

def lauf(ri, last):
    """Gasrechnung einer Schleife. Rueckgabe Rohwerte (geschlossen) + Pegel"""
    rpm, S, rev = RPM[ri], SPR[ri], REV[ri]; m = 1
    while S * m * rpm / 60 < 150000: m *= 2
    seed = zlib.crc32(("ninja%d%s" % (rpm, last)).encode()) & 0xffff; rng = np.random.default_rng(seed); z = [1.]; k = {}; thr = {"zug": 1. if ri else .45, "teil": .20 if ri else .15, "schub": 0., "begr": 1.}[last]
    if last == "schub":
        if ri == 0: thr = .05; k = dict(ign=6, bd=60, var=.62)                                   # Leerlauf: spaete Zuendung, jeder Schlag etwas anders
        else: z = list((rng.random(rev // 2) < np.interp(ri, [1, 3, 6], [.92, .72, .60])) * 1.); k = dict(ign=14, bd=60, var=.8, patsch=np.interp(ri, [1, 3, 6], [120., 260., 420.]), leer=.024)
    if last == "teil": k = dict(ign=26, var=.55)
    if last == "begr": z = begrenzer(rev // 2, rng); k = dict(patsch=900., ign=24)
    raw, info = rechne(rpm, thr, rev + 2, S * m, seed, z, **k); fs = S * m * rpm / 60.
    return [seam(a, S * m, rev) for a in raw], info, fs, m, rng

def schleife(a):
    ri, last = a; rpm, S, rev = RPM[ri], SPR[ri], REV[ri]; (mo, mi, pb, pz, fl), info, fs, m, rng = lauf(ri, last); n = len(mo); f = np.fft.rfftfreq(n, 1 / fs); out = {}
    gas = {"zug": 1., "teil": .6, "schub": .1, "begr": 1.}[last] * min(1., .5 + ri * .25); hoch = np.clip(np.log2(rpm / 4300.) / 1.3, 0, 1); lev = 10 * np.log10(np.mean(deriv(mo, fs) ** 2) / (4 * np.pi) ** 2 + 1e-12)
    ex = klang(mo, fl, fs, rng, KL, mischfarbe(rpm, "zug" if last == "begr" else last), gas, hoch); ex = np.fft.irfft(np.fft.rfft(ex) * hp(f, 28, 2) * lp(f, 16000, 2), n); out["offen"] = decim(ex, m)
    if last != "begr":
        K = dict(KL, knack=.03, strahl=.03, dicht=2.6); y = klang(mo, fl, fs, rng, K, mischfarbe(rpm, last) * .4, gas * .5, 0.); out["topf"] = decim(np.fft.irfft(np.fft.rfft(y) * dampf(f), n), m)
    if last == "zug":
        # Ansaugen durch den Luftfilterkasten: tiefer und runder als beim Zweitakter, jede zweite Umdrehung ein Schluck
        tract = bell(f, 190, 6, .9) * bell(f, 520, 5, 1.2) * bell(f, 1350, 3, 1.2) * lp(f, 3800, 1) * hp(f, 60); p = soft(deriv(mi, fs), 3.); v = np.abs(mi); v = (v / (v.std() + 1e-12)) ** 1.5; p = p + rausch(n, f, rng, 700, 3600) * v * p.std() * .35
        out["saug"] = decim(np.fft.irfft(np.fft.rfft(p) * tract, n), m)
        # Mechanik: Verbrennung am Block, Tassenstoessel + Steuerkette, Kolben, Primaertrieb 29 Zaehne, Ausgleichswelle, Wasserpumpe
        th = np.arange(n) * m / (S * m) / 1.; th = np.arange(n) / (S * m); kick = np.zeros(n)
        for r in range(0, rev, 2):
            for at, g in ((.03, 1.), (.71, .42), (.95, .38), (1.05, .5), (1.64, .46), (1.02, .3), (.52, .22), (1.5, .2)): kick[int((r + at + rng.normal(0, .003)) * S * m) % n] += g * (1 + .3 * rng.standard_normal())
        kick = np.fft.irfft(np.fft.rfft(kick) * lp(f, 9000, 1), n); kick *= np.sqrt(rpm / 3000.) / kick.std() * .5; dp = deriv(pz, fs) / 6.0e8
        fins = [(q * (1 + .01 * rng.standard_normal()), t, g) for q, t, g in ((310, .012, .9), (760, .012, .8), (1420, .014, .8), (2150, .018, .9), (2980, .020, .9), (4350, .022, .8), (6100, .020, .5), (7900, .016, .35))]; eng = modal_loop(kick + dp, fins, fs)
        w = sum(g * np.sin(2 * np.pi * z * th + q) for z, g, q in ((29, 1., 0.), (58, .45, 1.), (17, .35, 2.), (34, .2, .5), (87, .15, .7))); w *= (1 + .3 * np.cos(np.pi * th) + .2 * np.cos(2 * np.pi * th + 1.)) * (.12 + .5 * np.clip((rpm - 1500) / 9000, 0, 1) ** 1.2)
        kette = rausch(n, f, rng, 2600, 8000) * .16 * (.4 + rpm / 9000.) * (.6 + .4 * np.cos(4 * np.pi * th)); mech = eng / eng.std() + .6 * w + kette; out["mech"] = decim(np.fft.irfft(np.fft.rfft(mech) * hp(f, 150, 1) * lp(f, 9500, 1), n), m)
    if last == "schub" and ri == 0:
        am = .016; out = {k: wobble(y, S, rev, am, np.random.default_rng(5)) for k, y in out.items()}
    fsS = S * rpm / 60.; out = {k: norm(y, fsS, -15. if k in ("offen",) else -17.) for k, y in out.items()}
    if last in ("zug", "begr"): out["hall"] = norm(hall(out["offen"], fsS, 4), fsS / 4, -17.)
    return a, out, lev, info

def haus_ir(fs, rng, sek=2.2, weit=1.):
    """Strasse zwischen Haeusern: einzelne Rueckwuerfe der Fassaden, dann dichter Nachhall, oben schneller weg"""
    n = int(sek * fs); t = np.arange(n) / fs; h = np.zeros(n)
    for ms, g in ((58, .9), (83, .75), (121, .7), (176, .5), (247, .42), (318, .3), (455, .2)): i = int(ms * weit / 1000 * fs); w = max(2, int(.004 * fs)); j = rng.integers(0, w, 9); h[np.minimum(i + j, n - 1)] += g * rng.normal(0, .5, 9)
    d = rng.standard_normal(n) * np.exp(-t * 6.9 / 1.7) * np.clip((t - .05) / .12, 0, 1); d = np.fft.irfft(np.fft.rfft(d) * lp(np.fft.rfftfreq(n, 1 / fs), 2600, 1), n); return h * .55 + d / (d.std() * np.sqrt(fs)) * .9
def hall(x, fs, m):
    """Kreisfaltung mit der Strasse -> nahtlose Hallschleife (auch Fernklang), dann Rate / m"""
    h = haus_ir(fs, np.random.default_rng(77)); n = len(x); k = int(np.ceil(len(h) / n)) * n; H = np.pad(h, (0, k - len(h))).reshape(-1, n).sum(0); f = np.fft.rfftfreq(n, 1 / fs)
    return decim(np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(H) * lp(f, 2300, 1) * hp(f, 55, 2) * bell(f, 220, 3, .8), n), m)

# --- Einzelschuesse ---------------------------------------------------------------------------------------------------------------
def rand_auf(x, auf=.002, ab=.06, fs=SR): n = len(x); w = np.ones(n); a = int(auf * fs); b = int(ab * fs); w[:a] = np.linspace(0, 1, a); w[-b:] *= .5 + .5 * np.cos(np.pi * np.arange(b) / b); return x * w
def fest(x, spitze=.86, dicht=1.): x = x / np.abs(x).max(); return limit(np.stack([x * dicht] * 2, 1).astype(np.float32), ceil=spitze, rel=.05)[:, 0] * 1. if dicht > 1.01 else x * spitze
def knallrohr(J, pos, dur, seed, rpm=4500, spr=3000):
    """Unverbranntes zuendet im heissen Rohr: Druckwelle aus der Gasrechnung (der Kern traegt bis rund 130 J)"""
    fs = spr * rpm / 60.; r, _ = rechne(rpm, 0., 12, spr, seed, [0.], [(3.2, J, pos, dur)]); n = int(2.95 * spr); mo = r[0][n:]; fl = r[4][n:]; f = np.fft.rfftfreq(len(mo), 1 / fs); p = deriv(rand_auf(mo - mo[:200].mean(), .001, .02, fs), fs)
    y = signal.resample(p, int(len(p) * SR / fs)); return y / np.abs(y).max()
def huelle(n, auf, ab, fs=SR): t = np.arange(n) / fs; return (1 - np.exp(-t / auf)) * np.exp(-t / ab)
def schuss(seed, staerke):
    """staerke 1 = Kanonenschlag, .3 = Patschen. Schichten: Druckwelle, steiler Knall mit Unterdruck, Bauchschlag um 60 Hz, Funkenrauschen, Klingeln von Rohr und Blech"""
    rng = np.random.default_rng(900 + seed); n = int((.16 + .50 * staerke) * SR); t = np.arange(n) / SR; x = np.zeros(n)
    w = knallrohr(40 + 85 * staerke, .55 + .3 * rng.random(), 1.4 - .4 * staerke, seed); m = min(n, len(w)); x[:m] += w[:m] * .8
    T = .0011 + .0022 * staerke; x += (1 - t / T) * np.exp(-t / T * .9) * (t < 12 * T) * (.55 + .5 * staerke)                                        # Knall mit Sog danach
    fu = 50 + 16 * rng.random(); tief = np.sin(2 * np.pi * (fu * t + (1.5 + 1.2 * staerke) * (1 - np.exp(-t / .022)))) * huelle(n, .0015, .018 + .026 * staerke); x += tief * .75 * staerke ** .5
    g = np.fft.rfftfreq(n, 1 / SR); ra = rausch(n, g, rng, 900, 6500) * huelle(n, .0004, .009 + .016 * staerke) + .55 * rausch(n, g, rng, 180, 1500) * huelle(n, .002, .025 + .055 * staerke); x += ra * (.34 + .26 * staerke)
    mo = [(a * (1 + .02 * rng.standard_normal()), q * 2.2, h) for a, q, h in KL["toene"]]; kl = modal((x * np.exp(-t / .004)).astype(np.float32), mo, SR); x += kl / (np.abs(kl).max() + 1e-9) * (.65 - .2 * staerke)
    if staerke < .5: x = np.fft.irfft(np.fft.rfft(x) * lp(g, 5200, 1) * hp(g, 70, 1), n)
    x = np.tanh(x / np.abs(x).max() * (1.5 + 2.0 * staerke)); return rand_auf(x, .0002, .08 + .1 * staerke)
def fern(x, seed, sek=2.4):
    """Derselbe Schlag, wie ihn der Ort hoert: Rueckwuerfe und Nachhall, 22 kHz"""
    fs = SR // 2; y = signal.resample_poly(x, 1, 2); h = haus_ir(fs, np.random.default_rng(300 + seed), sek - .1, 1.15); n = int(sek * fs); z = signal.fftconvolve(y, h)[:n]; f = np.fft.rfftfreq(n, 1 / fs); z = np.fft.irfft(np.fft.rfft(z) * lp(f, 2000, 1) * hp(f, 50, 2), n); return rand_auf(z / np.abs(z).max(), .001, .5, fs)
def anlasser():
    """Elektrischer Anlasser: Magnetschalter, singendes Getriebe, das an jeder Verdichtung in die Knie geht, dumpfe Stoesse aus dem Rohr, Freilauf rastet aus"""
    rng = np.random.default_rng(41); sek = .98; n = int(sek * SR); t = np.arange(n) / SR; f = np.fft.rfftfreq(n, 1 / SR); x = np.zeros(n); hoch = np.clip(t / .10, 0, 1) ** .6 * np.clip((sek - .06 - t) / .05, 0, 1)
    ph = 4.4 * np.maximum(t - .05, 0) * 1.; v = .5 + .5 * np.cos(2 * np.pi * ph); druck = v ** 5; dreh = hoch * (1 - .34 * druck) * (1 + .10 * t); w = np.cumsum(dreh) / SR
    for z, g in ((620, .30), (1240, .55), (1862, .40), (2480, .20), (3720, .12), (207, .22)): x += g * np.sin(2 * np.pi * z * w + rng.random() * 6.3 + .25 * np.sin(2 * np.pi * 41 * w))
    x *= (.55 + .45 * druck) * hoch; x += rausch(n, f, rng, 1500, 7000) * .13 * hoch * (.5 + druck); x += rausch(n, f, rng, 60, 260) * .50 * hoch * np.roll(druck, int(.03 * SR))
    for at, g in ((.004, 1.), (.93, .8)): k = np.zeros(n); k[int(at * SR)] = 1.; x += modal(k.astype(np.float32), [(410, .03, 1.), (1250, .02, .9), (2900, .014, .8), (5200, .008, .5)], SR) * g * 3.5
    return rand_auf(np.tanh(x / np.abs(x).max() * 1.6), .001, .03)
def abstellen():
    """Zuendung weg: zwei letzte lahme Schlaege, Ventiltrieb klackert aus, ein Ruck im Block"""
    rng = np.random.default_rng(43); n = int(.95 * SR); t = np.arange(n) / SR; f = np.fft.rfftfreq(n, 1 / SR); x = np.zeros(n); at = .0; dt = .055
    for i in range(6):
        k = np.zeros(n); k[int(at * SR)] = 1.; g = .82 ** i; x += modal(k.astype(np.float32), [(980, .02, .6), (2300, .014, .7), (4300, .009, .5)], SR) * g * 1.6
        m = np.clip(t - at, 0, None); x += np.sin(2 * np.pi * (74 - 5 * i) * m) * np.exp(-m / .035) * (t >= at) * g * .8 + rausch(n, f, rng, 150, 900) * np.exp(-m / .03) * (t >= at) * g * .18; at += dt; dt *= 1.28
    m = np.clip(t - at, 0, None); x += np.sin(2 * np.pi * 46 * m) * np.exp(-m / .06) * (t >= at) * .6; return rand_auf(np.tanh(x / np.abs(x).max() * 1.4), .001, .15)

# --- Bauen --------------------------------------------------------------------------------------------------------------------------
LAGER = os.environ.get("NINJA_LAGER", os.path.join(tempfile.gettempdir(), "zt_ninja"))
def auftraege(): return [(i, l) for l in LAST for i in range(7)] + [(6, "begr")]
def holen(a, neu=False):
    """Eine Schleife rechnen oder aus dem Zwischenlager nehmen (haengt am Quelltext)"""
    os.makedirs(LAGER, exist_ok=True); h = zlib.crc32(open(os.path.join(HERE, "synth_audio_ninja.c"), "rb").read() + open(__file__, "rb").read().split(b"# --- Einzelschuesse")[0]); p = os.path.join(LAGER, "%d_%s_%08x.npz" % (a[0], a[1], h))
    if not os.path.exists(p): _, o, lev, info = schleife(a); np.savez(p, lev=lev, info=info, **{"o_" + k: v.astype(np.float32) for k, v in o.items()})
    z = np.load(p); return {k[2:]: z[k].astype(float) for k in z.files if k[:2] == "o_"}, float(z["lev"]), z["info"]
def halb(y): return decim(y, 2)
def dichter(y, i, last):
    """Laut durch Dichte statt durch Spitzen: unter 110 Hz 3,5 dB mehr als gemessen (Handys hoeren dort nichts), das Nachklingen zwischen den Schlaegen
    etwas angehoben (Huellkurve mit 4 ms, wie ein sehr schneller Kompressor), Spitzen weich gefasst"""
    fs = SPR[i] * RPM[i] / 60.; f = np.fft.rfftfreq(len(y), 1 / fs); y = np.fft.irfft(np.fft.rfft(y) * db(3.5 / (1 + (f / 110.) ** 4)), len(y))
    e = np.fft.irfft(np.fft.rfft(y * y) * np.exp(-(f / 60.) ** 2), len(y)); e = np.sqrt(np.maximum(e, 0) + .02 * np.mean(y * y)); k, ziel = {"zug": (.38, -11.5), "teil": (.34, -12.5), "schub": (.25, -13.5), "begr": (.34, -11.5)}[last]
    if last == "schub" and i == 0: k = .18
    return norm(y * (e / e.mean()) ** -k, fs, ziel)
def motor():
    D = os.path.join(OUT, "motor"); R = {a: holen(a) for a in auftraege()}; w = lambda n, L: (write_wav(os.path.join(D, n + ".wav"), np.concatenate(L), SR, import_mode=0), print(n, "%.2f MB, Spitze %.2f" % (sum(map(len, L)) * 2 / 1e6, max(np.abs(x).max() for x in L)), flush=True))
    w("ninja_offen", [dichter(R[(i, l)][0]["offen"], i, l) for l in LAST for i in range(7)] + [dichter(R[(6, "begr")][0]["offen"], 6, "begr")]); w("ninja_topf", [halb(R[(i, l)][0]["topf"]) for l in ("zug", "schub") for i in range(7)])
    w("ninja_motor", [R[(i, "zug")][0]["mech"] for i in range(7)] + [halb(R[(i, "zug")][0]["saug"]) for i in range(7)]); w("ninja_hall", [R[(i, "zug")][0]["hall"] for i in range(7)] + [R[(6, "begr")][0]["hall"]])
    L = ["extends RefCounted", "## ERZEUGT von tools/synth_audio_ninja.py - nicht von Hand aendern.", "## Lage der Schleifen: ninja_offen = 7x Zug, 7x Teillast, 7x Schub, Begrenzer; ninja_topf (halbe Rate) = 7x Zug, 7x Schub;",
         "## ninja_motor = 7x Mechanik, 7x Ansaugen (halbe Rate); ninja_hall (Viertelrate) = 7x Zug, Begrenzer. Umdrehungszahlen immer gerade (Viertakt).", "const REF := %.1f           ## Umdrehungen/s bei pitch_scale 1" % REF, "const RPM: Array[float] = %s" % [float(r) for r in RPM], "const SPR: Array[int] = %s" % SPR, "const REV: Array[int] = %s" % REV,
         "## Schalldruck aus der Rechnung in dB: Zug, Teillast, Schub, Begrenzer", "const LEVEL: Array[float] = %s" % [round(R[a][1], 1) for a in auftraege()]]
    open(os.path.join(ROOT, "game", "scripts", "audio", "ninja_table.gd"), "w").write("\n".join(L) + "\n")
def knall():
    D = os.path.join(OUT, "fx"); w = lambda n, x, fs=SR: (write_wav(os.path.join(D, n + ".wav"), x, fs, import_mode=2), print(n, "%.2f s Spitze %.2f %.1f LUFS" % (len(x) / fs, np.abs(x).max(), lufs(x, fs, False)), flush=True))
    S = [schuss(i, 1. - .07 * i) for i in range(4)]
    for i, x in enumerate(S): w("ninja_schuss_%d" % (i + 1), x / np.abs(x).max() * .87)
    for i in range(6): x = schuss(20 + i, (.22, .28, .34, .40, .46, .30)[i]); w("ninja_patsch_%d" % (i + 1), x / np.abs(x).max() * .80)
    for i in range(2): w("ninja_fern_%d" % (i + 1), fern(S[i], i) * .80, SR // 2)
    w("ninja_anlasser", anlasser() * .72); w("ninja_ab", abstellen() * .72)

if __name__ == "__main__":
    if os.environ.get("NINJA_GERECHNET") != "1": sys.exit("Der gerechnete Satz ist abgeloest, siehe synth_audio_ninja_echt.py. Trotzdem schreiben: NINJA_GERECHNET=1 (N in ninja_audio.gd wieder auf 7)")
    A = sys.argv[1:] or ["motor", "knall"]
    if A[0] == "vor":                                                                            # nur rechnen, in Haeppchen: vor <von> <bis>
        import time
        for a in auftraege()[int(A[1]):int(A[2])]: t = time.time(); o, lev, info = holen(a); print(a, "%.1f dB" % lev, "zuend %.2f frisch %.2f p %.0f imep %.1f patsch %.2f" % tuple(info[:5]), "%.1f s" % (time.time() - t), flush=True)
    if "motor" in A: motor()
    if "knall" in A: knall()
