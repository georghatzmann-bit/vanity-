"""ZWEITER DURCHGANG (0.2.2): im Spiel gelten fuer die Motoren jetzt die Baender aus synth_audio_band.py. Von hier kommen nur noch motor_50/80.wav und zusatz_*.wav (Jetforce, Defekte) und die Quellenliste Q. auspuff_50/80/125 nicht wieder ins Spiel legen.
MOTORKLANG AUS ECHTEN AUFNAHMEN (ab 0.2.2). Loest die gerechneten Schleifen aus synth_audio_motor.py ab.
Weg: Drehzahl und Kurbelphase aus den Zuendungen (synth_audio_spur.py) -> viele aufeinanderfolgende echte Umdrehungen im passenden Drehzahlband
(Gas auf / wenig Gas / Gas zu getrennt) -> stueckweise zuendungsgenau aneinandergelegt -> Schleife mit S Werten je Umdrehung.
Keine Umdrehung ist gerechnet, keine wiederholt sich sofort. Dateinamen und Reihenfolge wie bisher, Laengen je Satz in engine_table.gd (LAEN).
Aufruf:  TONROH=<Ordner mit <Nummer>/a.wav> python3 synth_audio_echt.py [satz ...]      Quellen: docs/QUELLEN.md"""
import json, zlib
from scipy.ndimage import map_coordinates, minimum_filter1d
from synth_audio_spur import *

RPM = [1000, 1500, 2300, 3300, 4500, 5800, 7200, 8600, 10200, 11800, 13500]
SPR = [1920, 1280, 840, 584, 428, 332, 268, 224, 188, 164, 144]          # rund 32 kHz bei Nenndrehzahl, gerade Zahlen (Rate = SPR * 12,5)
REF = 12.5; TEIL = [1, 2, 3, 4, 5, 6]
# Laenge der Schleifen in Sekunden: Standgas und Dauertempo lang, was nur durchlaufen wird kurz
SEK = {"zug": [.6, .8, 1.4, 1.8, 2.1, 2.3, 2.5, 2.5, 2.4, 2.1, 1.5], "schub": [4.0, 4.0, 1.7, 1.4, 1.3, 1.2, 1.2, 1.2, 1.1, .9, .7], "teil": [4.2, 2.3, 1.8, 1.7, 1.6, 1.5]}
SEK_STOCK = {"zug": [.6, .8, 1.5, 2.1, 2.6, 2.9, 2.8, 2.0, 1.0, .4, .3], "schub": [4.4, 4.4, 1.9, 1.5, 1.4, 1.3, 1.2, 1.0, .7, .4, .3], "teil": [4.6, 2.6, 2.0, 2.0, 1.8, 1.6]}

# Aufnahmen: ber = verfolgte Abschnitte (von, bis, kleinste, groesste Umdrehung/s), voll = Vollgas trotz gleicher Drehzahl, leer = Standgas, weg = auslassen, hp = Wind und Rumpeln weg (Hz)
Q = {
 "cr85":  dict(nr=704792, ber=[(13,72,18,240)], voll=[(33,37.6),(47,47.9),(52.6,60.1)], weg=[(13,15.6)], hp=45),
 "crm":   dict(nr=148855, ber=[(3.2,26,14,180)], leer=[(19.2,21.2)], hp=35),
 "px":    dict(nr=158891, ber=[(8,80,15,140),(100,250,15,140),(276,289,15,140)], leer=[(24,34)], voll=[(210,218),(224,228)], hp=48),
 "gpr":   dict(nr=127592, ber=[(13,23,14,190),(27,55,14,190)], weg=[(13,18.5),(21.4,27.2),(51.5,55)], hp=45),
 "sr50":  dict(nr=591372, ber=[(.8,11,14,170)], weg=[(8.7,11)], hp=75),
 "etz":   dict(nr=414263, ber=[(.3,15,8,130)], leer=[(1.5,7.2)], hp=28),
 "schw1": dict(nr=488696, ber=[(2.6,11,14,130),(15.6,22,14,130)], leer=[(2.7,3.3),(15.8,16.3)], hp=35),
 "schw2": dict(nr=488695, ber=[(1,30,18,160),(34,57,18,160)], voll=[(10,27.6)], hp=40),
 "sims":  dict(nr=378347, ber=[(0,9.4,14,120)], hp=70),
 "sims2": dict(nr=378349, ber=[(0,6,14,120)], weg=[(5.2,6)], hp=70),
 "end50": dict(nr=198613, ber=[(20.6,26,12,160),(30.8,52,12,160)], leer=[(33.5,42.5)], weg=[(50.5,52)], hp=40),
 "dtr":   dict(nr=175964, ber=[(4.2,33.8,14,150)], leer=[(4.4,8.6),(31.5,33.7)], hp=40),
 "cs":    dict(nr=675214, ber=[(.3,25,16,200)], weg=[(.3,6.3),(16.2,17.3),(24.4,25)], hp=60),
 "trac":  dict(nr=78651, ber=[(0,39.5,8,40)], leer=[(0,39.5)], hp=40),
}
def spruenge(y, w):
    """groesster Pegelunterschied zwischen Teilstuecken eines Fensters (dB, nur ueber 1,2 kHz)"""
    h = np.diff(y, n=2); t = max(1, w // 3); e = np.array([np.std(q) for q in np.array_split(h, 4)]) + 1e-7; return float(20 * np.log10(e.max() / e.min()))
def delle(y, w):
    """tiefster Einbruch gegen die Mitte des Fensters (dB): Zuendaussetzer im Ueberdrehen. Im Dauertempo hoerte man daran die Schleife"""
    e = 10 * np.log10(gaussian_filter1d(np.array([np.mean(q * q) for q in np.array_split(y, w)]), 1.) + 1e-12); return float(np.median(e) - e.min())
def _in(t, L): return any(a <= t <= b for a, b in L)
_Q = {}; FW = np.geomspace(120, 9000, 12)
class Quelle:
    def __init__(s, n):
        q = Q[n]; x, g, ph = spur(q["nr"], q["ber"]); s.n = n; x = but(x, q["hp"], "high", 3); s.x = signal.resample_poly(x, 2, 1).astype(np.float32); s.fenster = []; s.seg = []
        for a, b, _, _ in q["ber"]:
            i0, i1 = int(a * SR) + 200, min(len(x), int(b * SR)) - 200; s.seg.append((i0, ph[i0:i1]))
            f = g[i0:i1:441]; t = a + (200 + np.arange(len(f)) * 441) / SR; sl = np.gradient(gaussian_filter1d(np.log(np.maximum(f, 1)), 12)) * 100
            # Fenster aus je w Umdrehungen
            P = ph[i0:i1]; r = P[0] + .5
            while r < P[-1] - 4:
                j = np.searchsorted(P, r); fr = g[i0 + min(j, len(P) - 1)]; w = max(5, round(.14 * fr)); k = np.searchsorted(P, r + w)
                if k >= len(P): break
                tm = a + (200 + (j + k) / 2) / SR; m = min(len(sl) - 1, (j + k) // 882); fm = w / ((k - j) / SR); y = x[i0 + j:i0 + k]; e = 20 * np.log10(np.std(y) + 1e-6); bs = band(y * np.hanning(len(y)), SR, FW); clip = np.mean(np.abs(y) > .97)
                c = "leer" if _in(tm, q.get("leer", [])) else "zug" if _in(tm, q.get("voll", [])) or sl[m] > .16 else "schub" if sl[m] < -.12 else "teil"
                if not _in(tm, q.get("weg", [])) and abs(np.log(fm / fr)) < .25: s.fenster.append((len(s.seg) - 1, r, w, fm * 60, c, e, abs(sl[m]), clip, bs, spruenge(y, w), delle(y, w)))
                r += w
        # unruhig: Schlag oder Schaltvorgang im Fenster oder gleich daneben -> Aufschlag beim Auswaehlen
        F = s.fenster; s.unruhe = {}
        for k, f in enumerate(F):
            H = f[8][6:].mean(); d = max([abs(H - F[q][8][6:].mean()) for q in (k - 1, k + 1) if 0 <= q < len(F) and F[q][0] == f[0] and abs(F[q][1] - f[1]) < 2.5 * f[2]] or [0]); s.unruhe[id(f)] = min(.35, .03 * max(0, d - 3.5)) + min(.3, .03 * max(0, f[9] - 4)) + min(.5, .06 * max(0, f[10] - 2.5))
    def hole(s, seg, r0, n, M):
        """n Werte ab Kurbelphase r0 mit M Werten je Umdrehung"""
        i0, P = s.seg[seg]; r = np.minimum(r0 + np.arange(n) / M, P[-1]); j = np.interp(r, P[::16], np.arange(0, len(P), 16)); pos = (i0 + j) * 2; a = max(0, int(pos[0]) - 8); b = int(pos[-1]) + 9
        return map_coordinates(s.x[a:b], [pos - a], order=3, mode="nearest")
    def rand(s, seg): P = s.seg[seg][1]; return P[0] + .1, P[-1] - .1
def quelle(n):
    if n not in _Q: _Q[n] = Quelle(n)
    return _Q[n]
NEBEN = {("zug", "teil"): .16, ("zug", "schub"): .45, ("schub", "teil"): .10, ("schub", "zug"): .5, ("teil", "schub"): .07, ("teil", "zug"): .16}
def waehle(namen, rpm, cls, form, need):
    """beste Fenster: passende Drehzahl, passende Last, wenig Quellenwechsel"""
    ziel = rpm / form; idle = rpm < 1800; K = []
    for k, n in enumerate(namen):
        n, _, nur = n.partition(":"); 
        if nur == "leer" and not (idle and cls != "zug"): continue
        for f in quelle(n).fenster:
            d = abs(np.log(f[3] / ziel)); c = f[4]
            if idle and cls != "zug": p = 0. if c == "leer" else .5 if c == "schub" else .9; d *= .35 if c == "leer" else 1.
            else: p = .7 if c == "leer" else 0. if c == cls else NEBEN[(cls, c)]
            K.append((d + p + .11 * k + min(.12, f[6] * .02) + 2 * f[7] + (0. if idle and cls != "zug" else quelle(n).unruhe[id(f)]), n) + f)
    K.sort(key=lambda z: z[0])
    if not (idle and cls != "zug"):                                                # nur Fenster mit einheitlichem Klang: Schalten, Gas zu mitten im Zug und Fremdgeraeusche fallen heraus
        t = 0; V = []
        for z in K:
            V.append(z); t += z[4]
            if t > need * 2.5: break
        B = np.array([z[10] for z in V]); hell = B[:, 6:].mean(1)
        if cls == "zug" and len(V) > 5: B = B[hell >= np.percentile(hell, 45)]
        if cls == "schub" and len(V) > 5: B = B[hell <= np.percentile(hell, 70)]
        soll = np.median(B, 0); K = [(z[0] + min(.6, max(0., np.sqrt(np.mean((z[10] - soll) ** 2)) - 2.) * .035),) + z[1:] for z in K]; K.sort(key=lambda z: z[0])
    # jede Schleife kommt aus EINER Aufnahme: die mit den besten Fenstern gewinnt
    note = {}
    for n in {z[1] for z in K}:
        m = c = 0.
        for z in K:
            if z[1] == n: v = min(z[4], need - m); c += v * z[0]; m += v
            if m >= need: break
        note[n] = c / m + .5 * max(0., 1 - m / (.7 * need))
    best = min(note, key=note.get); K = [z for z in K if z[1] == best]; out = []; tot = 0
    for z in K:
        if tot >= need * 1.25 and z[0] > K[0][0] + .06 or tot >= need * 2.2: break
        if tot >= need * .35 and z[0] > K[0][0] + (.45 if idle else .22): break
        out.append(z); tot += z[4]
    # benachbarte Fenster zu Laeufen verbinden
    out.sort(key=lambda z: (z[1], z[2], z[3])); L = []
    for z in out:
        if L and L[-1][0] == z[1] and L[-1][1] == z[2] and abs(L[-1][2] + L[-1][3] - z[3]) < .01: L[-1][3] += z[4]; L[-1][4].append(z[5])
        else: L.append([z[1], z[2], z[3], z[4], [z[5]]])
    return L, note[best], np.average([z[5] for z in out], weights=[z[4] for z in out]), tot
def _passt(a, b, M):
    """Versatz (Werte), bei dem b am besten an a anschliesst; a: c Umdrehungen, b: c + 1 Umdrehungen"""
    n = len(a); sm = max(1, M // 24); k = np.hanning(2 * sm + 1); k /= k.sum(); a = np.convolve(a, k, "same"); b = np.convolve(b, k, "same"); c = signal.fftconvolve(b, a[::-1], "valid"); e = np.sqrt(np.maximum(1e-9, np.convolve(b * b, np.ones(n), "valid"))); c = c / (e * (np.linalg.norm(a) + 1e-9)); j = int(c.argmax()); return j, float(c[j])
def _blende(a, b, rho): n = len(a); w = .5 - .5 * np.cos(np.pi * (np.arange(n) + .5) / n); g = 1 / np.sqrt(np.maximum(.35, w * w + (1 - w) ** 2 + 2 * max(0., rho) * w * (1 - w))); return (a * (1 - w) + b * w) * g
def schleife(namen, ri, cls, sek, form=1., saat=0):
    rpm = RPM[ri]; S = SPR[ri]; rev = max(8, round(sek * rpm / 60)); m = 2; M = S * m; idle = ri <= 1; rng = np.random.default_rng(zlib.crc32(("%s%d%s%d" % (namen, ri, cls, saat)).encode()))
    c = 1 if idle else max(2, round(.06 * rpm / 60)); L, gut, quell, menge = waehle(namen, rpm, cls, form, rev + 2 * c); y = None
    kap = max(1., quell * form / rpm / 1.12) if idle and cls != "zug" else 1.                     # Standgas: echte Motoren zuenden da nur jede 2. bis 4. Umdrehung. Die Aufnahme laeuft fast in ihrem Tempo, statt sie auf halbe Hoehe herunterzuziehen
    if kap > 1: L, gut, quell, menge = waehle(namen, rpm, cls, form, (rev + 2 * c) * kap)
    stueck = max(6, round(.55 * rpm / 60)); vorrat = []; ziel_n = (rev + 2 * c + 2) * M; letzt = None
    while y is None or len(y) < ziel_n:
        if not vorrat:                                                            # neue Runde: Laeufe zerlegt und gemischt, Schnittstellen jedes Mal woanders
            for q, sg, r0, n, _ in L:
                r0, n = r0 / kap, n / kap; a = r0 + (rng.random() * min(n * .3, stueck) if letzt is not None else 0.)
                while a < r0 + n - 3: l = min(r0 + n - a, stueck * rng.uniform(.7, 1.6)); vorrat.append((q, sg, a, max(4, l))); a += l
            rng.shuffle(vorrat)
            if letzt is not None and len(vorrat) > 1 and vorrat[0][:2] == letzt[:2] and abs(vorrat[0][2] - letzt[2]) < 3: vorrat.append(vorrat.pop(0))
        q, sg, a, l = letzt = vorrat.pop(0); u = quelle(q); lo, hi = (v / kap for v in u.rand(sg)); n = int((l + c + 1) * M); a = min(max(a, lo), hi - (l + c + 2.1))
        if a < lo: continue
        z = u.hole(sg, a * kap, n + M, M / kap); z = z / (np.std(z) + 1e-9)
        if y is None: y = z[:n]; continue
        cc = c * M; j, rho = _passt(y[-cc:], z[:cc + M], M); z = z[j:j + n]; y = np.concatenate([y[:-cc], _blende(y[-cc:], z[:cc], rho), z[cc:]])
    n = rev * M; cc = c * M; j, rho = _passt(y[:cc], y[n - M // 2:n + M // 2 + cc], M); ende = n - M // 2 + j                       # Ende an Anfang: Rest der Phase auf die ganze Schleife verteilt (unter 1 %)
    pos = np.arange(n + cc) * (ende / n); y = map_coordinates(y, [np.minimum(pos, len(y) - 1)], order=3, mode="nearest"); y = np.concatenate([_blende(y[n:n + cc], y[:cc], rho), y[cc:n]])
    # langsame Lautstaerkeschwankung der Aufnahme glaetten, Schwankung von Zuendung zu Zuendung bleibt
    w = max(3, round((.9 if idle else .10) * rpm / 60)); e = (y.reshape(rev, M) ** 2).mean(1); k = np.hanning(2 * w + 3)[1:-1]; k = k[:rev] if len(k) > rev else k; E = np.real(np.fft.ifft(np.fft.fft(e) * np.fft.fft(np.roll(np.pad(k / k.sum(), (0, rev - len(k))), -(len(k) // 2))))); g = np.maximum(E, 1e-9) ** (-.5 * (.6 if idle else .85)); g3 = np.concatenate([g, g, g]); y = y * np.interp(np.arange(n) / M + rev, np.arange(3 * rev) + .5, g3)
    if not idle:                                                                  # was an Aussetzern bleibt, hoechstens 3 dB tief stehen lassen
        e = 10 * np.log10(gaussian_filter1d((y.reshape(rev, M) ** 2).mean(1), 1., mode="wrap") + 1e-12); a = np.clip(np.median(e) - e - 2., 0, 9) * .85; a = np.concatenate([a, a, a]); y = y * db(np.interp(np.arange(n) / M + rev, np.arange(3 * rev) + .5, a))
    X = np.fft.rfft(y); o = np.arange(len(X)) / rev
    if not idle:                                                                  # Klangfarbe laeuft ruhig durch: vier Baender einzeln, langsamer als 0,1 s
        fq = o * rpm / 60; EC = [0, 420, 1300, 3600, 1e9]; Y = 0
        for a, b in zip(EC[:-1], EC[1:]):
            W = (1 / (1 + (a / np.maximum(fq, 1e-3)) ** 6) if a else 1.) - (1 / (1 + (b / np.maximum(fq, 1e-3)) ** 6) if b < 1e8 else 0.); q = np.fft.irfft(X * W, n); e = (q.reshape(rev, M) ** 2).mean(1); E = np.real(np.fft.ifft(np.fft.fft(e) * np.fft.fft(np.roll(np.pad(k / k.sum(), (0, rev - len(k))), -(len(k) // 2))))); g = (np.maximum(E, 1e-9) / (E.mean() + 1e-9)) ** -.4; g3 = np.clip(np.concatenate([g, g, g]), .4, 2.5); Y = Y + q * np.interp(np.arange(n) / M + rev, np.arange(3 * rev) + .5, g3)
        X = np.fft.rfft(Y)
    X *= 1 / np.sqrt(1 + ((.22 if idle else .40) / np.maximum(o, 1e-3)) ** 8); X[0] = 0
    return X, rev, S, dict(aus=L[0][0], gut=round(gut, 2), quell=int(quell), menge=round(menge / rev, 1), rho=round(rho, 2))
def fertig(X, rev, S, H=None):
    """Spektrum (2 x ueberabgetastet) -> Spielschleife mit S Werten je Umdrehung"""
    n = S * rev; f = np.arange(len(X)) / rev; Y = X[:n // 2 + 1].copy(); fr = np.linspace(0, 1, len(Y)); Y *= np.clip((1 - fr) / .05, 0, 1)
    return np.fft.irfft(Y, n)
def band(x, fs, F):
    P = np.abs(np.fft.rfft(x)) ** 2; f = np.fft.rfftfreq(len(x), 1 / fs); c = np.concatenate([[0], np.cumsum(P)]); a = np.searchsorted(f, F / 2 ** .5); b = np.maximum(a + 1, np.searchsorted(f, F * 2 ** .5)); return 10 * np.log10((c[b] - c[a]) / (b - a) + 1e-12)
FB = np.geomspace(70, 14000, 30)
def leiser(y, fs, deckel=.92):
    """Spitzen im Kreis abfangen (Blick voraus 1,5 ms), damit Schlaege nicht verzerren"""
    w = max(3, int(.0015 * fs)); g = np.minimum(1, deckel / np.maximum(np.abs(y), 1e-9)); g = np.concatenate([g[-4 * w:], g, g[:4 * w]]); g = minimum_filter1d(g, 2 * w + 1); k = np.hanning(2 * w + 1); g = np.convolve(g, k / k.sum(), "same")[4 * w:-4 * w]; return y * g
def norm(y, fs, ziel=-17.):
    y = y - y.mean(); y = y * db(ziel - lufs(y, fs))
    for _ in range(4): z = leiser(y, fs); y = z * db(np.clip(ziel - lufs(z, fs), -3, 3))
    return np.tanh(leiser(y, fs) / .97) * .97 if np.abs(y).max() > .97 else y

# --- Klangbild je Auspuff: nur sanfte Regler, der Charakter kommt aus der Aufnahme -------------------------------------------------
def regler(kind, f):
    if kind == "stock": return lp(f, 5200, 1) * bell(f, 260, 2.5, .8) * bell(f, 3200, -2, 1)
    if kind == "sport": return lp(f, 8000, 1) * bell(f, 220, 2.5, .7) * bell(f, 1500, 2, .8)
    if kind == "resonanz": return lp(f, 12000, 1) * bell(f, 2600, 2.5, .7)
    if kind == "doppel": return lp(f, 9500, 1) * bell(f, 180, 4, .6) * bell(f, 2100, 1.5, .7)
    if kind == "offen": return bell(f, 160, 5, .7) * bell(f, 1250, 2, .9) * shelf(f, 3500, 2)
    if kind == "titan": return bell(f, 260, 2, .6) * bell(f, 3600, 4, .7) * shelf(f, 5000, 2.5)
    return 1.
SATZ = {
 "50_stock":     (["schw1", "schw2", "end50:leer", "sims2"], 1.0, "stock"),
 "50k_stock":    (["schw2", "schw1", "sims2", "trac:leer"], 1.07, "stock"),
 "80_stock":     (["schw1", "sims2", "schw2", "end50:leer"], .93, "stock"),
 "125_stock":    (["etz", "dtr", "px"], 1.08, "stock"),
 "50_sport":     (["end50", "sr50", "schw1"], 1.0, "sport"),
 "80_sport":     (["sr50", "end50", "dtr"], .95, "sport"),
 "125_sport":    (["px", "dtr", "etz"], 1.06, "sport"),
 "50_resonanz":  (["gpr", "cr85", "sr50", "end50:leer"], 1.06, "resonanz"),
 "80_resonanz":  (["cr85", "gpr", "sr50", "dtr:leer"], 1.0, "resonanz"),
 "125_resonanz": (["dtr", "cr85", "crm"], .93, "resonanz"),
 "50_doppel":    (["gpr", "cr85", "sr50", "end50:leer"], 1.0, "doppel"),
 "80_doppel":    (["cr85", "sr50", "gpr", "dtr:leer"], .95, "doppel"),
 "125_doppel":   (["crm", "cr85", "dtr"], 1.0, "doppel"),
 "50_offen":     (["crm", "cs", "end50", "cr85"], 1.18, "offen"),
 "80_offen":     (["crm", "cs", "cr85", "end50"], 1.08, "offen"),
 "125_offen":    (["crm", "cs", "cr85", "etz:leer"], .98, "offen"),
 "50_titan":     (["cr85", "cs", "gpr", "crm"], 1.15, "titan"),
 "80_titan":     (["cr85", "cs", "crm"], 1.08, "titan"),
 "125_titan":    (["cs", "cr85", "crm"], .98, "titan"),
}
MOTOR = {"50": (["sims", "schw2", "sims2"], ["px", "sr50", "cr85"], 1.0), "50k": (["schw2", "sims2", "sims"], ["px", "end50", "cr85"], 1.05), "80": (["sims2", "sr50", "dtr"], ["sr50", "px", "cr85"], .97), "125": (["dtr", "px", "crm"], ["cr85", "px", "crm"], .95)}
KURZ = {n: .78 for n in ("50_doppel", "125_doppel", "50_titan", "80_titan", "125_titan", "125_sport")}      # seltene Saetze etwas kuerzer: der Ordner bleibt unter 90 MB
def reihe(namen, form, sek, plan, saat=0, doppel=False):
    R = []
    for cls, ri, s in plan:
        X, rev, S, inf = schleife(namen, ri, cls, s, form, saat)
        if doppel:                                                               # zwei Rohre: zweites Rohr mit anderen Umdrehungen, 1,1 ms spaeter
            Z, _, _, _ = schleife(namen, ri, cls, rev * 60 / RPM[ri], form * 1.035, saat + 7); a = np.fft.irfft(X); b = np.fft.irfft(Z); k = np.fft.irfft(X * np.conj(Z)); v = int(k.argmax()) + int(.0011 * RPM[ri] / 60 * S * 2); X = np.fft.rfft(a / a.std() + np.roll(b, v) / b.std() * .9)
        R.append([cls, ri, X, rev, S, inf])
    return R
def baue_auspuff(n):
    namen, form, kind = SATZ[n]; sek = SEK_STOCK if kind == "stock" else SEK; sek = {k: [v * KURZ.get(n, 1.) for v in w] for k, w in sek.items()}
    plan = [("zug", i, sek["zug"][i]) for i in range(11)] + [("schub", i, sek["schub"][i]) for i in range(11)] + [("teil", i, sek["teil"][k]) for k, i in enumerate(TEIL)]
    R = reihe(namen, form, sek, plan, 0, kind == "doppel"); B = {}
    # Klangfarbe benachbarter Drehzahlen angleichen (Quellenwechsel darf man nicht hoeren): Terzpegel ueber die Baender geglaettet
    for r in R:
        fs = r[4] * RPM[r[1]] / 60; y = fertig(r[2], r[3], r[4]); y /= y.std(); r.append(y); r.append(fs); b = band(y, fs, FB); r.append(b - b.mean())
    out = []
    for r in R:
        W = np.array([np.exp(-((r[1] - q[1]) / 1.5) ** 2) * (1. if q[0] == r[0] else .35) for q in R]); soll = np.tensordot(W, np.array([q[8] for q in R]), 1) / W.sum(); d = np.clip(gaussian_filter1d(soll - r[8], 1.2) * .7, -9, 9)
        fs = r[7]; f = np.fft.rfftfreq(len(r[6]), 1 / fs); H = db(np.interp(np.log(np.maximum(f, 1)), np.log(FB), d)) * regler(kind, f); out.append(np.fft.irfft(np.fft.rfft(r[6]) * H, len(r[6])))
    # Anfang jeder Schleife auf dieselbe Kurbelstellung drehen (Kette von der Mitte aus), damit Ueberblenden wie ein Motor klingt
    def bild(k): y = out[k]; S = R[k][4]; c = y.reshape(-1, S).mean(0); return signal.resample(c, 256)
    folge = [4, 3, 2, 1, 0, 5, 6, 7, 8, 9, 10]; vor = {3: 4, 2: 3, 1: 2, 0: 1, 5: 4, 6: 5, 7: 6, 8: 7, 9: 8, 10: 9}; paare = [(i, vor.get(i)) for i in folge] + [(11 + i, i) for i in range(11)] + [(22 + k, i) for k, i in enumerate(TEIL)]
    for k, v in paare:
        if v is None: continue
        a, b = bild(v), bild(k); c = np.fft.irfft(np.fft.rfft(a) * np.conj(np.fft.rfft(b)) * (np.arange(129) < 20), 256); out[k] = np.roll(out[k], int(round(c.argmax() / 256 * R[k][4])))
    out = [norm(y, r[7]) for y, r in zip(out, R)]; return out, R
def baue_motor(n):
    me, an, form = MOTOR[n]; P = [("teil" if i > 1 else "schub", i, 1.6 if i > 1 else 3.0) for i in range(11)]; A = [("zug", i, 1.5) for i in range(11)]; out = []; RR = []
    for namen, plan, art in ((me, P, "m"), (an, A, "a")):
        for r in reihe(namen, form, None, plan, 31):
            y = fertig(r[2], r[3], r[4]); fs = r[4] * RPM[r[1]] / 60; f = np.fft.rfftfreq(len(y), 1 / fs)
            H = hp(f, 850, 2) * bell(f, 3000, 3, .7) * lp(f, 11000, 1) if art == "m" else hp(f, 95, 2) * lp(f, 1500, 2) * bell(f, 420, 5, .9) * bell(f, 900, 3, 1.1)
            out.append(norm(np.fft.irfft(np.fft.rfft(y) * H, len(y)), fs)); RR.append(r)
    return out, RR
def baue_zusatz(n):
    """krank: leck = Abgas blaest bei jeder Zuendung ins Freie, klingeln = metallisches Prasseln, lager = Mahlen; alles aus Aufnahmen gefiltert"""
    namen = {"leck": ["end50", "crm", "cr85"], "klingeln": ["sims", "sims2", "sr50", "cr85"], "lager": ["schw2", "sims", "px", "cr85"]}[n]; out = []; R = reihe(namen, {"leck": 1.05, "klingeln": 1.15, "lager": .85}[n], None, [("zug" if n != "lager" else "schub", i, 1.6) for i in range(11)], 77)
    for r in R:
        y = fertig(r[2], r[3], r[4]); fs = r[4] * RPM[r[1]] / 60; f = np.fft.rfftfreq(len(y), 1 / fs); H = {"leck": hp(f, 700, 2) * lp(f, 7500, 1) * bell(f, 1700, 4, .8), "klingeln": hp(f, 2600, 3) * lp(f, 11500, 1) * bell(f, 4600, 5, .8), "lager": hp(f, 170, 1) * lp(f, 1300, 2) * bell(f, 620, 5, .9)}[n]
        y = np.fft.irfft(np.fft.rfft(y) * H, len(y)); w = max(2, int(.0012 * fs)); e = np.sqrt(np.maximum(1e-9, np.real(np.fft.ifft(np.fft.fft(y * y) * np.fft.fft(np.pad(np.ones(w) / w, (0, len(y) - w))))))); y = y * (e / e.mean()) ** {"leck": .8, "klingeln": 1.1, "lager": .2}[n]; out.append(norm(y, fs))
    return out, R
def eins(n):
    art, _, x = n.partition("_"); out, R = {"auspuff": baue_auspuff, "motor": baue_motor, "zusatz": baue_zusatz}[art](x); ziel = os.environ["TONZIEL"]; os.makedirs(ziel, exist_ok=True)
    y = np.concatenate(out); p = os.path.join(ziel, n + ".wav"); t = p + ".neu.wav"; write_wav(t, y, 44100, import_mode=0); os.replace(t, p)
    if os.path.exists(t + ".import"): os.replace(t + ".import", p + ".import") if not os.path.exists(p + ".import") else os.remove(t + ".import")
    return n, [r[3] for r in R], [(r[0][0] + str(RPM[r[1]]), r[5]["aus"], r[5]["quell"], r[5]["gut"], r[5]["menge"]) for r in R], len(y) * 2
ALLE = ["auspuff_" + n for n in SATZ] + ["motor_" + n for n in MOTOR] + ["zusatz_" + n for n in ("leck", "klingeln", "lager")]
def tabelle():
    """Laengen (Umdrehungen je Schleife) nach engine_table.gd schreiben"""
    import re; tab = json.load(open(os.path.join(os.environ["TONZIEL"], "laengen.json"))); p = os.path.join(ROOT, "game/scripts/audio/engine_table.gd"); t = open(p).read()
    fremd = dict(re.findall(r'\t"(auspuff_jet_\w+)": (\[[0-9, ]+\]),', t))                          # die Jetforce schreibt synth_audio_jet.py tabelle, hier nur behalten
    zeilen = "const LAEN := {\n" + "".join('\t"%s": %s,\n' % (n, json.dumps(tab[n])) for n in ALLE if n in tab) + "".join('\t"%s": %s,\n' % (n, v) for n, v in fremd.items()) + "}\n"; t = re.sub(r"const LAEN := \{.*?\n\}\n", "", t, flags=re.S); open(p + ".neu", "w").write(t.rstrip("\n") + "\n" + zeilen); os.replace(p + ".neu", p)
if __name__ == "__main__":
    if sys.argv[1:] == ["tabelle"]: tabelle(); sys.exit()
    from multiprocessing import Pool
    ziel = os.environ["TONZIEL"]; os.makedirs(ziel, exist_ok=True); tf = os.path.join(ziel, "laengen.json"); tab = json.load(open(tf)) if os.path.exists(tf) else {}
    with Pool(int(os.environ.get("KERNE", "2")), maxtasksperchild=6) as p:
        for n, rev, inf, by in p.imap_unordered(eins, sys.argv[1:] or ALLE):
            tab[n] = rev; json.dump(tab, open(tf, "w")); print(n, "%.2f MB" % (by / 1e6)); print("   " + "  ".join("%s<-%s:%d(%.2f,x%.1f)" % i for i in inf), flush=True)
