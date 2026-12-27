"""Klangfamilie "ninja" aus ECHTEN AUFNAHMEN (Kawasaki Ninja 125, Rohr ohne Endtopf; eigene Aufnahme des Auftraggebers, von ihm fuer das Spiel freigegeben).

Die Aufnahmen selbst gehoeren NICHT ins Projekt. Ordner mit v3.wav, v4.wav, v5.wav, start.wav (44,1 kHz) in NINJA_QUELLE angeben:
    NINJA_QUELLE=/pfad python3 tools/synth_audio_ninja_echt.py [bank] [motor] [knall]     NINJA_ZIEL = anderer Ausgabeordner zum Probieren
Weg: Zuendungen finden -> Abschnitte mit reinem Motor (AB, von Hand gelesen, mit Spracherkennung geprueft) -> Arbeitsspiele zuendungsgenau neu reihen, dabei auf die feste
Drehzahl der Schleife ziehen (hoechstens 20 %; was darueber hinaus fehlt, kommt aus laengerem oder kuerzerem Ausklingen, nicht aus der Tonhoehe) -> Tiefen ergaenzen, die ein
Handy nicht hoert -> gleiche Lautheit. Aufbau und Namen wie beim gerechneten Satz (synth_audio_ninja.py), aus dem hier nur noch der Haeuserhall kommt."""
import os, sys
import numpy as np
from scipy.io import wavfile
from scipy import signal
from scipy.ndimage import uniform_filter1d
from synth_audio_dsp import *
from synth_audio_motor import norm, decim, soft
Q = os.environ.get("NINJA_QUELLE", ""); ZIEL = os.environ.get("NINJA_ZIEL", ""); FQ = 44100; UP = 4

RPM = [1500, 2000, 2650, 3500, 4700, 6300, 8400, 11000]        # Stufen je rund 1,33: beim Ueberblenden hoechstens 15 % Verstimmung
SPR = [1920, 1440, 1088, 816, 608, 456, 344, 264]             # Werte je Umdrehung, durch 8 teilbar (Hall laeuft mit Viertelrate)
REV = [96, 118, 156, 188, 236, 290, 346, 412]                 # gerade, alle Schleifen verschieden lang
REF = 12.5; N = 8; LAST = ["zug", "teil", "schub"]
# Abschnitte (Aufnahme, von, bis in s). Weggelassen: Anfang und Ende jeder Aufnahme, 4: 1,97-2,11 (Spracherkennung war dort nicht ganz bei null), 5: ab 9,3 (Mensch im Bild)
AB = {
 ("zug", 0): [(4, 1.25, 1.97)], ("zug", 1): [(4, 1.25, 1.97)], ("zug", 2): [(4, 1.25, 1.97), (4, 2.30, 2.62)],
 ("zug", 3): [(4, 1.42, 1.97), (4, 2.12, 2.74), (5, .36, .74)], ("zug", 4): [(4, 2.12, 2.78), (4, 2.82, 3.33), (5, .09, .98)],
 ("zug", 5): [(5, .72, 1.22), (5, 2.015, 2.19), (4, 3.20, 3.34)], ("zug", 6): [(5, 1.09, 1.40), (5, 2.09, 2.48)], ("zug", 7): [(5, 2.20, 2.595)],
 ("teil", 0): [(3, .20, 4.45)], ("teil", 1): [(3, .20, 4.45)], ("teil", 2): [(3, .20, 4.45)],
 ("teil", 3): [(4, 1.42, 1.93), (4, 4.05, 4.55), (4, 2.75, 3.20)], ("teil", 4): [(4, 2.72, 3.20), (4, 3.40, 3.95), (5, .40, .84)],
 ("teil", 5): [(5, .95, 1.15), (5, 1.62, 1.94), (5, 1.96, 2.12)], ("teil", 6): [(5, 1.22, 1.62), (5, 2.08, 2.25)], ("teil", 7): [(5, 2.50, 2.80)],
 ("schub", 0): [(3, .20, 4.45)], ("schub", 1): [(4, 5.10, 6.30), (5, 5.60, 6.60)], ("schub", 2): [(4, 4.65, 5.75), (5, 5.00, 6.10)],
 ("schub", 3): [(4, 4.05, 5.05), (5, 4.62, 5.00)], ("schub", 4): [(4, 3.42, 4.35), (5, 4.27, 4.53)], ("schub", 5): [(5, 3.48, 4.16)],
 ("schub", 6): [(5, 2.92, 3.60)], ("schub", 7): [(5, 2.66, 3.10)]}
# Pegel ueber der Drehzahl (dB) aus der Gasrechnung: das Handy regelt selbst nach und taugt dafuer nicht
PEGEL = {"zug": [-9.8, -5.0, -.2, 4.9, 10.0, 14.0, 20.0, 21.0], "teil": [-10.4, -5.6, -.8, 4.1, 8.4, 10.1, 14.2, 15.2], "schub": [-12.2, 0., 8.2, 10.9, 11.8, 13.7, 17.0, 21.7], "begr": [21.9]}

# --- Aufnahme lesen, Zuendungen finden ---------------------------------------------------------------------------------------------------
def bp(x, a, b, o=2, fs=FQ): return signal.sosfiltfilt(signal.butter(o, (a, b), "band", fs=fs, output="sos"), x)
def grob(x, lo=2200, hi=11800, hop=.01):
    """Drehzahlverlauf: Kamm im Spektrum mit mitlaufender Fensterlaenge, bester Weg (Viterbi)"""
    F = np.geomspace(lo, hi, 500) / 120.; T = np.arange(0, len(x) / FQ, hop); y = bp(x, 60, 3500); S = np.zeros((len(T), len(F))); M = 1 << 16; fr = np.fft.rfftfreq(M, 1 / FQ); sp = {}
    for win in (.30, .20, .13, .085):
        n = int(win * FQ); w = np.hanning(n); Z = np.zeros((len(T), 4200))
        for i, t in enumerate(T): c = int(t * FQ) - n // 2; s = np.zeros(n); a = max(0, c); b = min(len(y), c + n); s[a - c:b - c] = y[a:b]; P = np.log(np.abs(np.fft.rfft(s * w, M))[:4200] + 1e-4); Z[i] = P - uniform_filter1d(P, int(220 / fr[1]) | 1)
        sp[win] = Z
    for k, f0 in enumerate(F):
        Z = sp[.30 if f0 < 28 else .20 if f0 < 42 else .13 if f0 < 66 else .085]; h = np.arange(1, int(min(1800, 32 * f0) / f0) + 1); g = 1 / np.sqrt(h); i1 = np.minimum(np.round(h * f0 / fr[1]).astype(int), 4199); i2 = np.round((h - .5) * f0 / fr[1]).astype(int); S[:, k] = ((Z[:, i1] - Z[:, i2]) * g).sum(1) / g.sum()
    k = np.arange(len(F)); D = S[0].copy(); B = []; pen = np.abs(k[:, None] - k[None, :]) * .06
    for i in range(1, len(S)): C = D[None, :] - pen; j = C.argmax(1); B.append(j); D = C.max(1) + S[i]
    p = [D.argmax()]
    for j in B[::-1]: p.append(j[p[-1]])
    return T, F[np.array(p[::-1])] * 120
def zuendungen(x):
    """Folge mit fast gleichem Abstand, die am besten auf die Einsaetze (0,6-7 kHz) faellt; Aussetzer werden ueberbrueckt"""
    T, r = grob(x); r = signal.medfilt(r, 7); H = 11; f = FQ / H; y = bp(x, 600, 7000); e = np.sqrt(uniform_filter1d(y * y, 33) + 1e-10); l = np.log(e + .15 * np.sqrt(uniform_filter1d(y * y, 4410) + 1e-10)); o = np.zeros(len(x)); o[22:-22] = l[44:] - l[:-44]; o = np.maximum(o, 0); o /= np.sqrt(uniform_filter1d(o * o, 8820)) + .05; o = o[::H][:len(x) // H]; n = len(o)
    for tol in (.16, .12, .10):
        per = np.interp(np.arange(n) / f, T, 120 / r) * f; D = np.zeros(n); B = np.full(n, -1)
        for i in range(n):
            p = per[i]; a = int(i - p * (1 + tol)); b = int(i - p * (1 - tol)); D[i] = o[i]
            if b > 0:
                j = np.arange(max(a, 0), b + 1); s = D[j] - 60. * np.log((i - j) / p) ** 2; k = s.argmax()
                if s[k] > 0: D[i] += s[k]; B[i] = j[k]
        i = int(n - per[-1] + D[int(n - per[-1]):].argmax()); P = []
        while i >= 0: P.append(i); i = B[i]
        P = np.array(P[::-1]) / f; q = signal.medfilt(120 / np.diff(P), 5); r = np.interp(T, (P[1:] + P[:-1]) / 2, np.convolve(np.pad(q, 2, "edge"), np.ones(5) / 5, "valid"))
    return P, np.interp(P, np.arange(n) / f, o)
def saeubern(x, tief):
    """Handyrauschen und Umgebung mindern: Grundrauschen je Frequenz aus den ruhigsten Zeiten zwischen den Schlaegen, Absenkung hoechstens 9 dB und zeitlich geglaettet (blubbert nicht)"""
    n = 768; h = 96; f, t, Z = signal.stft(x, FQ, "hann", n, n - h); P = np.abs(Z) ** 2; Ps = uniform_filter1d(uniform_filter1d(P, 7, 1), 3, 0); W = int(.9 * FQ / h); boden = np.array([[np.percentile(Ps[k, max(0, i - W):i + W], 8) for i in range(0, P.shape[1], W // 3)] for k in range(P.shape[0])]); b = np.array([np.interp(np.arange(P.shape[1]), np.arange(0, P.shape[1], W // 3), z) for z in boden]) * 1.5
    g = np.maximum(1 - b / np.maximum(Ps, 1e-14), 0) ** .5; g = np.maximum(g, np.interp(f, [700, 3000], [.45, .22])[:, None]); g = uniform_filter1d(g, 5, 0); g = uniform_filter1d(g, 5, 1); g = np.where((f < 350)[:, None], 1., g) * (lp(f, tief, 5))[:, None]; return signal.istft(Z * g, FQ, "hann", n, n - h)[1][:len(x)]
def fein(y, q):
    """Zuendungen auf Bruchteile einer Millisekunde nachziehen: jedes Arbeitsspiel gegen das Mittel seiner Nachbarn schieben, bis es am besten passt. Nur so bleiben beim Neureihen
    auch die oberen Toene des Motors stehen und verwischen nicht zu Rauschen"""
    z = bp(y, 180, 2600); t = np.arange(len(y)) / FQ; M = 512; ph = np.arange(M) / M; q0 = q.copy(); w = np.hanning(M + 1)[:M] ** .3; L = int(.05 * M)
    for lauf in range(6):
        d = np.append(np.diff(q), q[-1] - q[-2]); C = np.array([np.interp(a + ph * b, t, z) for a, b in zip(q, d)]); C /= np.linalg.norm(C, axis=1)[:, None] + 1e-9; F = np.fft.rfft(C); m = np.zeros(len(q))
        for j in range(len(q)):
            k = np.arange(max(0, j - 5), min(len(q), j + 6)); g = np.exp(-((k - j) / 2.5) ** 2) * (k != j); R = np.fft.irfft(np.conj((F[k] * g[:, None]).sum(0)) * F[j], M); R = np.roll(R, L)[:2 * L + 1]; i = int(R.argmax()); m[j] = (i - L) / M
        q = q + .7 * m * d; e = q - q0; q = q0 + e - uniform_filter1d(e, 41); q = np.where(np.diff(np.append(q, q[-1] + d[-1])) > .5 * d, q, q0)
    return np.maximum(q, q[0].clip(0))
class Quelle: pass
_B = {}
def bank(i):
    if i in _B: return _B[i]
    b = Quelle(); fs, x = wavfile.read(os.path.join(Q, "v%d.wav" % i)); assert fs == FQ; x = x.astype(float); x = x.mean(1) if x.ndim > 1 else x; p = os.path.join(Q, "zuend%d.npz" % i)
    if not os.path.exists(p): P, s = zuendungen(x); np.savez(p, P=P, s=s)
    b.P = np.load(p)["P"]; b.q = signal.savgol_filter(np.pad(b.P, 8, mode="reflect", reflect_type="odd"), 9, 2)[8:-8]; b.rpm = 120 / np.gradient(b.q); y = saeubern(x, 10800 if i < 5 else 15500); y = signal.sosfiltfilt(signal.butter(2, 32, "high", fs=FQ, output="sos"), y); b.q = fein(y, b.q)
    # Pegelregelung des Handys heraus: gleitender Pegel ueber 7 Arbeitsspiele auf 1, die Schwankung von Schlag zu Schlag bleibt
    e = np.array([np.mean(y[int(a * FQ):int(c * FQ) + 1] ** 2) for a, c in zip(b.q[:-1], b.q[1:])]); e = np.append(e, e[-1]); b.e = np.sqrt(e / uniform_filter1d(e, 7)); L = np.sqrt(uniform_filter1d(e, 7)); y = y / np.interp(np.arange(len(y)) / FQ, b.q, L); b.y = y; b.mitte = bp(y, 180, 2600); b.x = signal.resample_poly(y, UP, 1); b.n = len(b.q)
    z = bp(y, 900, 6000); b.hell = np.array([np.sqrt(np.mean(z[int(max(0, a - .001) * FQ):int((a + .35 * (c - a)) * FQ)] ** 2)) for a, c in zip(b.q[:-1], b.q[1:])] + [0.])        # Haerte des Schlags
    ph = np.linspace(0, 1, 96, endpoint=False); lo = bp(y, 60, 900); b.form = np.array([np.interp(a + ph * (c - a), np.arange(len(y)) / FQ, lo) for a, c in zip(b.q[:-1], b.q[1:])] + [np.zeros(96)]); _B[i] = b; return b
def farbe(v, name, g):
    """Dieselbe Aufnahme mit anderer Klangfarbe (dB je Terz)"""
    if name in _B: return name
    a = bank(v); b = Quelle(); b.__dict__.update(a.__dict__); y = drehen(a.y, FQ, g)[:len(a.y)]; b.y = y = np.pad(y, (0, len(a.y) - len(y))); b.mitte = bp(y, 180, 2600); b.x = signal.resample_poly(y, UP, 1); _B[name] = b; return name
def lies(b, t, mitte=False):
    """Werte der Aufnahme zu den Zeiten t (kubisch auf 4facher Rate). mitte: nur 180-2600 Hz, zum Vergleichen"""
    if mitte: return np.interp(t * FQ, np.arange(len(b.mitte)), b.mitte)
    u = np.clip(t * FQ * UP, 1, len(b.x) - 3); i = u.astype(int); f = u - i; y0, y1, y2, y3 = b.x[i - 1], b.x[i], b.x[i + 1], b.x[i + 2]; return y1 + .5 * f * (y2 - y0 + f * (2 * y0 - 5 * y1 + 4 * y2 - y3 + f * (3 * (y1 - y2) + y3 - y0)))

# --- Schleife aus Arbeitsspielen ------------------------------------------------------------------------------------------------------------
def auswahl(last, i):
    """Brauchbare Arbeitsspiele: [(Aufnahme, Nummer)]. Schub ohne die lauten Schuesse (die spielt das Spiel einzeln), Teillast ohne die haertesten Schlaege"""
    C = []; TE = {}
    if len(AB[(last, i)]) > 1:                                                                              # mehrere Abschnitte: jeden fest auf dieselbe Klangfarbe drehen (nahes und fernes Mikrofon), sonst flackert die Schleife
        for z, (v, a, c) in enumerate(AB[(last, i)]): y = bank(v).y[int(a * FQ):int(c * FQ)]; TE[z] = terzen(y * np.hanning(len(y)), FQ); TE[z] = TE[z] - 10 * np.log10(np.mean(10 ** (TE[z] / 10)))
        nah = [TE[z] for z, q in enumerate(AB[(last, i)]) if q[0] == 5] if last == "zug" else []; soll = np.mean(nah or list(TE.values()), 0)
    for z, (v, a, c) in enumerate(AB[(last, i)]):
        if TE: v = farbe(v, (last, i, z), uniform_filter1d(np.clip(soll - TE[z], -8, np.interp(TZ, [3000, 6000], [8., 4.])), 3))
        b = bank(v); k = np.nonzero((b.q >= a) & (np.append(b.q[1:], 9e9) <= c))[0]; h = b.hell[k]; m = np.median(h)
        if last == "schub" and i >= 3: k = k[h < 1.9 * m]
        if last == "teil" and i >= 3: k = k[h < np.percentile(h, 80)]
        if last == "zug" and i >= 3: k = k[h > np.percentile(h, 12)]
        C += [(v, int(j)) for j in k]
    return C
def reihe(C, m, rng, lang):
    """Reihenfolge fuer m Arbeitsspiele: kurze zusammenhaengende Stuecke, Anschluss dort, wo das Ausklingen zusammenpasst, nichts kurz hintereinander zweimal"""
    da = set(C); nutz = {c: 0 for c in C}; zul = {c: -999 for c in C}; form = {c: bank(c[0]).form[c[1]] for c in C}; vor = {c: bank(c[0]).form[max(0, c[1] - 1)] for c in C}; S = []; cur = C[rng.integers(len(C))]; rest = 0; ab = min(12, len(C) // 3)
    while len(S) < m:
        S.append(cur); nutz[cur] += 1; zul[cur] = len(S); nx = (cur[0], cur[1] + 1); rest -= 1
        if rest > 0 and nx in da and len(S) - zul[nx] > ab: cur = nx; continue
        end = form[cur][60:]; mu = np.mean(list(nutz.values())); best = []
        for c in C:
            if len(S) - zul[c] <= ab or c == nx and len(C) > 12: continue
            d = np.mean((end - vor[c][60:]) ** 2) / (np.mean(end ** 2) + np.mean(vor[c][60:] ** 2) + 1e-9); best.append((d + .55 * (nutz[c] - mu) + .15 * rng.random(), c))
        cur = min(best)[1] if best else C[rng.integers(len(C))]; rest = rng.integers(*lang)
    return S
def fuge(a, b, w):
    """Ueberblenden mit gleichem Pegel, egal wie aehnlich sich die beiden sind"""
    r = np.clip(np.dot(a, b) / (np.sqrt(np.dot(a, a) * np.dot(b, b)) + 1e-12), -.3, 1); g = 1 / np.sqrt(w * w + (1 - w) ** 2 + 2 * r * w * (1 - w)); return (a * (1 - w) + b * w) * g
def legen(S, i, rng, streu=.0):
    """Reihe -> geschlossene Schleife. Fuge 7 % vor der naechsten Zuendung (leiseste Stelle)"""
    T = 2 * SPR[i]; n = T * len(S); fs = SPR[i] * RPM[i] / 60.; tz = 120. / RPM[i]; pre = int(.07 * T); xf = int((.10 if i > 2 else .07) * T); ST = []; j = 0
    while j < len(S):                                                                                  # zusammenhaengende Stuecke
        k = j + 1
        while k < len(S) and S[k][0] == S[k - 1][0] and S[k][1] == S[k - 1][1] + 1: k += 1
        ST.append((j, k)); j = k
    out = np.zeros(n); teile = []; vor = None; ab = 0.; pp = np.arange(256) / 256.
    def passt(b, k0, alt):
        """Um wie viel (in Arbeitsspielen) das neue Stueck verschoben werden muss, damit seine Schwingungen an die des vorigen anschliessen"""
        def form(c, u): ix = np.arange(max(0, int(u.min()) - 2), min(c.n, int(u.max()) + 4)); return lies(c, np.interp(u, ix, c.q[ix]), True)
        if alt is None or alt[1] + 1.2 >= alt[0].n or alt[1] < 1: return 0.
        A = form(alt[0], alt[1] + pp); best = (-9., 0.)
        for d in np.arange(-.06, .0601, .004): B = form(b, np.maximum(k0 + pp + d, 0)); best = max(best, (float(np.dot(A, B) / (np.linalg.norm(A) * np.linalg.norm(B) + 1e-12)) - 2. * abs(ab + d), d))
        return best[1]
    for j, k in ST:
        b = bank(S[j][0]); q = b.q; g = db(rng.normal(0, .35)); a0 = S[j][1]; r = RPM[i] / b.rpm[a0:a0 + k - j]
        if r.min() > .80 and r.max() < 1.22:                                                            # im Rahmen: durchgehend ziehen
            ab = float(np.clip(ab + passt(b, a0, vor), -.10, .10)); vor = (b, a0 + k - j + ab); u = np.arange(-pre - xf, (k - j) * T - pre + xf) / T + ab; ix = np.arange(a0 - 1, a0 + k - j + 2); t = np.interp(u + a0, ix, q[np.clip(ix, 0, b.n - 1)]); teile.append((j * T - pre - xf, lies(b, t) * g))
        else:
            vor = None; ab = 0.
            for m in range(j, k): teile.append((m * T - pre - xf, einzeln(b, S[m][1], i, T, pre, xf, fs, rng) * g))
    # Teile aneinanderfuegen (Kreis)
    w = .5 - .5 * np.cos(np.pi * (np.arange(2 * xf) + .5) / (2 * xf))
    for z, (a, y) in enumerate(teile):
        v = teile[z - 1][1]; y = y.copy(); y[:2 * xf] = fuge(v[-2 * xf:], y[:2 * xf], w); m = len(y) - 2 * xf; ix = (a + np.arange(m)) % n; out[ix] = y[:m]
    return out
def einzeln(b, k, i, T, pre, xf, fs, rng):
    """Ein Arbeitsspiel, dessen Drehzahl weiter als 20 % weg liegt: Tonhoehe hoechstens 15 % ziehen, den Rest macht das Ausklingen. Zu kurz: Ausklingen anderer Spiele anhaengen"""
    al = np.clip(RPM[i] / b.rpm[k], .87, 1.15); L = T + 2 * xf; Ts = b.q[k + 1] - b.q[k] if k + 1 < b.n else 120 / b.rpm[k]; na = int((Ts * .93) * fs / al) + pre + xf; t = b.q[k] + (np.arange(L) - pre - xf + rng.normal(0, .004) * T) / fs * al; y = lies(b, t)
    if na >= L: return y
    y[na:] = 0; o = int(min(.006, .15 * Ts / al) * fs); w = .5 - .5 * np.cos(np.pi * np.arange(o) / o); ns = [m for m in range(max(1, k - 14), min(b.n - 2, k + 15)) if abs(b.rpm[m] / b.rpm[k] - 1) < .15]; fall = 1.
    while na < L:
        m = ns[rng.integers(len(ns))]; Tm = b.q[m + 1] - b.q[m]; s0 = b.q[m] + Tm * .50; stk = int(Tm * .42 * fs / al); best = None; ref = y[na - o:na]
        for d in range(0, int(.35 * stk), max(1, int(.0004 * fs))):
            z = lies(b, s0 + (d + np.arange(o)) / fs * al); c = np.dot(z, ref) / (np.linalg.norm(z) * np.linalg.norm(ref) + 1e-12)
            if best is None or c > best[0]: best = (c, d)
        d = best[1]; z = lies(b, s0 + (d + np.arange(stk - d)) / fs * al); g = np.clip(np.std(ref) / (np.std(z[:o]) + 1e-9), .4, 1.3) * .93; z = z * g * np.exp(-np.arange(len(z)) / fs / .045); e = min(L, na - o + len(z)); z = z[:e - na + o]; y[na - o:na] = ref * (1 - w) + z[:o] * w; y[na:e] = z[o:]; na = e
    return y

# --- Klang -------------------------------------------------------------------------------------------------------------------------
TZ = 1000 * 2 ** (np.arange(-12, 13) / 3.)
def terzen(y, fs):
    f = np.fft.rfftfreq(len(y), 1 / fs); P = np.abs(np.fft.rfft(y)) ** 2; return np.array([10 * np.log10(P[(f >= a * 2 ** (-1 / 6)) & (f < a * 2 ** (1 / 6))].sum() + 1e-9) for a in TZ])
def drehen(y, fs, g): f = np.fft.rfftfreq(len(y), 1 / fs); return np.fft.irfft(np.fft.rfft(y) * db(np.interp(np.log(np.maximum(f, 20)), np.log(TZ), g)), len(y))
def tiefen(y, i, last):
    """Unter rund 80 Hz hoert ein Handy fast nichts. Je Zuendung kommt ein weicher Druckstoss dazu, so stark wie der echte Schlag gerade war. Ziel: 35-75 Hz 4 dB unter 80-160 Hz,
    hoechstens ein Fuenftel der ganzen Kraft. Ab 8000/min liegt schon der Grundton ueber 65 Hz, da ist alles in der Aufnahme"""
    if RPM[i] > 7500: return y
    T = 2 * SPR[i]; fs = SPR[i] * RPM[i] / 60.; m = len(y) // T; f = np.fft.rfftfreq(len(y), 1 / fs); Y = np.fft.rfft(y); e = np.sqrt(np.mean(y.reshape(m, T) ** 2, 1)); k = np.zeros(len(y)); k[np.arange(m) * T + int(.004 * fs)] = e; K = np.fft.rfft(k) * (1j * f / 48.) / (1 + 1j * f / 48.) ** 2 / (1 + 1j * f / 85.) ** 2
    b = lambda X, a, c: np.sum(np.abs(X[(f >= a) & (f < c)]) ** 2) + 1e-12; ziel = b(Y, 80, 160) * 10 ** (-.4 - (.15 if last == "schub" else 0.)); g = np.sqrt(min(max(0., ziel - b(Y, 35, 75)) / b(K, 35, 75), .2 * b(Y, 20, 9e9) / b(K, 20, 9e9))); return np.fft.irfft(Y + K * g, len(y))
def dichter(y, fs, kraft, ziel):
    """Laut durch Dichte: Ausklingen zwischen den Schlaegen etwas anheben, Spitzen weich fassen. Nur wenig, das Handy hat schon verdichtet"""
    f = np.fft.rfftfreq(len(y), 1 / fs); e = np.fft.irfft(np.fft.rfft(y * y) * np.exp(-(f / 60.) ** 2), len(y)); e = np.sqrt(np.maximum(e, 0) + .02 * np.mean(y * y)); return norm(y * (e / e.mean()) ** -kraft, fs, ziel)
def fett(y, fs, abstand, kraft=.45):
    """Ohrenbetaeubend ohne Uebersteuern: vier Baender einzeln verdichten (jedes Band behaelt seine Kraft, die Hoehen bekommen etwas dazu wie nah am Rohr), dann weich saettigen,
    bis zwischen Spitze und Lautheit nur noch abstand dB liegen. Alles im Kreis gerechnet (Naht bleibt), Saettigung mit 4-facher Rate (nichts faltet zurueck)"""
    n = len(y); f = np.fft.rfftfreq(n, 1 / fs); Y = np.fft.rfft(y); m = [1 / (1 + (f / c) ** 4) for c in (170., 800., 3000.)]; M = [m[0], m[1] - m[0], m[2] - m[1], 1 - m[2]]; z = np.zeros(n)
    for H, ms, g in zip(M, (12., 7., 4., 3.), (0., 0., 1.5, 3.)):
        b = np.fft.irfft(Y * H, n); q = np.mean(b * b); e = np.maximum(np.fft.irfft(np.fft.rfft(b * b) * np.exp(-(np.pi * f * ms / 1000.) ** 2), n), 0) / q + .03; v = np.clip(e ** (-kraft / 2), .35, 2.2); b = b * v; z += b * np.sqrt(q / np.mean(b * b)) * db(g)
    z /= np.sqrt(np.mean(z * z)); Z = np.fft.rfft(z); u = np.fft.irfft(np.pad(Z, (0, 2 * n + 1 - len(Z))), 4 * n) * 4; a, c = .05, 4.
    for _ in range(14):
        k = np.sqrt(a * c); w = np.fft.irfft(np.fft.rfft(np.tanh(u * k))[:n // 2 + 1], n) / 4; d = 20 * np.log10(np.abs(w).max()) - lufs(w, fs); a, c = (k, c) if d > abstand else (a, k)
    return w / np.abs(w).max() * .89
def ohne_pfeifen(y, fs, ab=2.5):
    """Schmale Pfeiftoene (2 bis 9 kHz) weg: In der Aufnahme steht einer fest bei 4,4 kHz. Auf eine andere Drehzahl gezogen wandert er in jedem Stueck von neuem, das klingt (und im Klangbild
    sieht es) nach Baukasten aus. Was mehr als ab dB aus den Nachbartoenen ragt, kommt herunter. Fenster so kurz, dass die Zuendungen selbst nicht als Toene gelten. Im Kreis gerechnet (Naht bleibt)"""
    from scipy.signal import stft, istft
    from scipy.ndimage import median_filter, uniform_filter1d
    n = 512; h = 64; r = 16 * n; x = np.concatenate([y[-r:], y, y[:r]]) if len(y) > r else np.tile(y, 3); r = r if len(y) > r else len(y)
    f, t, Z = stft(x, fs, "hann", n, n - h); e = 10 * np.log10(uniform_filter1d(np.abs(Z) ** 2, max(3, int(.045 * fs / h)), axis=1) + 1e-14); v = e - median_filter(e, (25, 1)); g = -np.clip(v - ab, 0, 9)
    g[(f < 2000) | (f > 9000)] = 0; g = uniform_filter1d(g, 3, axis=0); _, z = istft(Z * db(g), fs, "hann", n, n - h); return z[r:r + len(y)]
def dampf(f): return lp(f, 950, 1) * lp(f, 3200, 2) * bell(f, 160, 5, .8) * bell(f, 480, -5, 1.4) * bell(f, 1100, 3, 1.5) * hp(f, 45)
LANG = [(2, 5), (3, 6), (4, 9), (5, 11), (6, 13), (7, 16), (8, 18), (9, 20)]      # Laenge der zusammenhaengenden Stuecke in Arbeitsspielen
def roh(last, i, seed=0):
    rng = np.random.default_rng(1000 * LAST.index(last) + 10 * i + seed); C = auswahl(last, i); return legen(reihe(C, REV[i] // 2, rng, LANG[i]), i, rng), len(C)
def alle_rohen():
    Y = {}
    for l in LAST:
        for i in range(N): Y[(l, i)], n = roh(l, i); print(l, RPM[i], "%d echte Arbeitsspiele -> %d" % (n, REV[i] // 2), flush=True)
    # Klangfarbe ueber die Stufen glaetten (zwei Aufnahmen, zwei Orte): je Terz zum Mittel der Nachbarn, hoechstens 4 dB
    for l in LAST:
        E = np.array([terzen(Y[(l, i)], SPR[i] * RPM[i] / 60.) for i in range(N)]); E -= np.array([np.log10(np.mean(10 ** (e / 10))) * 10 for e in E])[:, None]; Z = E.copy(); Z[1:-1] = .25 * E[:-2] + .5 * E[1:-1] + .25 * E[2:]; Z[0] = .7 * E[0] + .3 * E[1]; Z[-1] = .7 * E[-1] + .3 * E[-2]
        if l == "zug": Z[3:5] = np.array([[.75], [.65]]) * Z[3:5] + np.array([[.25], [.35]]) * E[5]                                             # 3500 und 4700 stammen aus groesserer Entfernung: Haerte vom nahen Mikrofon
        for i in range(N): Y[(l, i)] = drehen(Y[(l, i)], SPR[i] * RPM[i] / 60., np.clip(uniform_filter1d(Z[i] - E[i], 3), -5, 5) * np.interp(TZ, [2500, 5000], [1., 1. if l == "teil" and i in (4, 5) else .4]))      # Teillast 4700 (fern) gegen 6300 (nah): auch oben angleichen
    return Y
def haus():
    import synth_audio_ninja as A; return A
def motor():
    A = haus(); D = os.path.join(ZIEL or os.path.join(OUT, "motor"), ""); Y = alle_rohen(); fs = [s * r / 60. for s, r in zip(SPR, RPM)]; O = {}
    for (l, i), y in Y.items():
        y = tiefen(y, i, l); k, z = {"zug": (.20, -11.5), "teil": (.16, -12.5), "schub": (.12, -13.5)}[l]
        if i == 0 or l == "teil" and i < 3: k, z = .08, -13.5
        O[(l, i)] = dichter(y, fs[i], k, z)
    # Begrenzer: echte Zuendungen, dazwischen echte Aussetzer (Gas weg bei gleicher Drehzahl)
    i = N - 1; rng = np.random.default_rng(4); a, b = Y[("zug", i)], Y[("schub", i)] * .75; T = 2 * SPR[i]; m = REV[i] // 2; mus = A.begrenzer(m, rng); w = np.repeat(np.array(mus), T); g = np.hanning(int(.3 * T)); w = np.fft.irfft(np.fft.rfft(w) * np.fft.rfft(np.roll(np.pad(g / g.sum(), (0, len(w) - len(g))), -len(g) // 2 - int(.1 * T))), len(w)); O["begr"] = dichter(tiefen(a * w + b * (1 - w), i, "zug"), fs[i], .18, -11.5)
    # Serienanlage: dieselben echten Schlaege, durch den Topf gedaempft: Spitzen weg, dumpf, halbe Rate
    def topf(l, i):
        y = O[(l, i)]; f = np.fft.rfftfreq(len(y), 1 / fs[i]); e = np.sqrt(np.maximum(np.fft.irfft(np.fft.rfft(y * y) * np.exp(-(f / 160.) ** 2), len(y)), 0) + .03 * np.mean(y * y)); return decim(norm(np.fft.irfft(np.fft.rfft(y * (e / e.mean()) ** -.45) * dampf(f), len(y)), fs[i], -17.), 2)
    # Mechanik: was zwischen den Schlaegen klappert und surrt (Kette, Ventile, Getriebe): Aufnahme bei Gas weg, Tiefen und Auspuffschlaege heraus
    def mech(i):
        l = "teil" if i < 3 else "schub"; y = roh(l, i, 5)[0]; f = np.fft.rfftfreq(len(y), 1 / fs[i]); y = np.fft.irfft(np.fft.rfft(y) * hp(f, 700, 2) * lp(f, 9500, 1) * bell(f, 2600, 3, .8), len(y)); e = np.sqrt(np.maximum(np.fft.irfft(np.fft.rfft(y * y) * np.exp(-(f / 220.) ** 2), len(y)), 0) + .01 * np.mean(y * y)); return norm(y * (e / e.mean()) ** -.75, fs[i], -17.)
    # Ansaugen: ein Schluck je Arbeitsspiel, rund 0,6 Umdrehungen nach dem Auspuffschlag, durch den Filterkasten gefaerbt
    def saug(i):
        y = roh("zug", i, 7)[0]; f = np.fft.rfftfreq(len(y), 1 / fs[i]); y = np.fft.irfft(np.fft.rfft(y) * bell(f, 190, 6, .9) * bell(f, 520, 5, 1.2) * bell(f, 1350, 3, 1.2) * lp(f, 2600, 2) * hp(f, 90, 2), len(y)); e = np.sqrt(np.maximum(np.fft.irfft(np.fft.rfft(y * y) * np.exp(-(f / 120.) ** 2), len(y)), 0) + .02 * np.mean(y * y)); return decim(norm(np.roll(y * (e / e.mean()) ** -.4, int(.6 * SPR[i])), fs[i], -17.), 2)
    w = lambda n, L: (schreib(os.path.join(D, n + ".wav"), np.concatenate(L), SR, 0), print(n, "%.2f MB, Spitze %.2f" % (sum(map(len, L)) * 2 / 1e6, max(np.abs(x).max() for x in L)), flush=True))
    ENG = {"zug": [9.5, 8.6] + [7.8] * 6, "teil": [11.] * 3 + [9.8] * 5, "schub": [11.5] * 3 + [10.5] * 5}; w("ninja_offen", [ohne_pfeifen(fett(O[(l, i)], fs[i], ENG[l][i]), fs[i]) for l in LAST for i in range(N)] + [ohne_pfeifen(fett(O["begr"], fs[-1], 7.8), fs[-1])]); w("ninja_topf", [topf(l, i) for l in ("zug", "schub") for i in range(N)]); w("ninja_motor", [mech(i) for i in range(N)] + [saug(i) for i in range(N)])
    w("ninja_hall", [norm(A.hall(O[("zug", i)], fs[i], 4), fs[i] / 4, -17.) for i in range(N)] + [norm(A.hall(O["begr"], fs[-1], 4), fs[-1] / 4, -17.)])
    t = ["extends RefCounted", "## ERZEUGT von tools/synth_audio_ninja_echt.py - nicht von Hand aendern. Schleifen aus echten Aufnahmen einer Ninja 125 ohne Endtopf.", "## Lage der Schleifen: ninja_offen = 8x Zug, 8x Teillast, 8x Schub, Begrenzer; ninja_topf (halbe Rate) = 8x Zug, 8x Schub;",
         "## ninja_motor = 8x Mechanik, 8x Ansaugen (halbe Rate); ninja_hall (Viertelrate) = 8x Zug, Begrenzer. Umdrehungszahlen immer gerade (Viertakt).", "const REF := %.1f           ## Umdrehungen/s bei pitch_scale 1" % REF, "const RPM: Array[float] = %s" % [float(r) for r in RPM], "const SPR: Array[int] = %s" % SPR, "const REV: Array[int] = %s" % REV,
         "## Schalldruck in dB: Zug, Teillast, Schub, Begrenzer", "const LEVEL: Array[float] = %s" % (PEGEL["zug"] + PEGEL["teil"] + PEGEL["schub"] + PEGEL["begr"])]
    p = os.path.join(ZIEL, "ninja_table.gd") if ZIEL else os.path.join(ROOT, "game", "scripts", "audio", "ninja_table.gd"); open(p + ".neu", "w").write("\n".join(t) + "\n"); os.replace(p + ".neu", p)
def schreib(p, x, fs, mode):
    """Neu schreiben und umbenennen, nie an Ort und Stelle (andere Kopien haengen an derselben Datei). Vorhandene .import bleibt"""
    imp = p + ".import"; alt = os.path.exists(imp); t = p + ".neu"; write_wav(t, x, fs, import_mode=mode); os.replace(t, p); os.replace(t + ".import", imp) if not alt else os.remove(t + ".import")

# --- Einzelschlaege --------------------------------------------------------------------------------------------------------------------------
# Echte Schuesse beim Gaswegnehmen (Aufnahme, s, Laenge bis zur naechsten Zuendung danach in s)
POPS = [(5, 3.2170), (5, 1.9530), (5, 3.1175), (5, 3.2630), (5, 4.1795), (5, 3.7205), (5, 4.5765), (5, 3.8935), (4, 3.4110), (5, 4.2530), (5, 4.5495), (5, 3.7770)]
def herz(v, t, dur=.055):
    """Einen Schuss freistellen: Motorgeraeusch der Umgebung (Mittel aus 120 ms davor und danach) spektral abziehen, Ausklingen blenden"""
    b = bank(v); x = b.x[::UP]; a = int(t * FQ); s = bp(x, 700, 6000)[a - 260:a + 260]; a += int(np.argmax(np.abs(s) > .4 * np.abs(s).max())) - 260; n = 256; h = 32; V = 90; L = int(dur * FQ) + V + 40; y = x[a - V:a - V + L].copy()
    um = np.concatenate([x[a - int(.12 * FQ):a - 120], x[a + int(.07 * FQ):a + int(.17 * FQ)]]); f, _, U = signal.stft(um, FQ, "hann", n, n - h); B = np.median(np.abs(U) ** 2, 1) * 1.6; _, _, Z = signal.stft(y, FQ, "hann", n, n - h); g = np.sqrt(np.maximum(1 - B[:, None] / np.maximum(uniform_filter1d(np.abs(Z) ** 2, 3, 1), 1e-12), .02)); g = uniform_filter1d(uniform_filter1d(g, 3, 0), 5, 1); y = signal.istft(Z * g, FQ, "hann", n, n - h)[1][:L]
    w = np.ones(L); w[:V - 8] = np.linspace(0, 1, V - 8) ** 3; q = np.arange(L - V) / FQ; w[V:] = np.exp(-np.maximum(q - .010, 0) / .016); y = y * w * np.minimum(1, (L - np.arange(L)) / 300.); return y / np.abs(y).max()
def zieh(x, r): return np.interp(np.arange(0, len(x) - 1, r), np.arange(len(x)), x) if r < 1 else signal.resample(x, int(len(x) / r))
def schuss(k, stark, seed):
    """stark 0,2-0,5 = Patschen (ein echter Schlag, fast unveraendert), bis 1 = Schuss: echter Schlag tief gezogen, darauf ein zweiter echter als harter Anriss, dazu der Bauchschlag, den das Handy nicht hoert"""
    rng = np.random.default_rng(700 + seed); n = int((.10 + .34 * stark) * FQ); y = np.zeros(n); A = herz(*POPS[k]); r = 1.0 - .38 * max(0, stark - .4) / .6
    def dazu(x, g, at=0.): i = int(at * FQ); m = min(n - i, len(x)); y[i:i + m] += x[:m] * g
    dazu(zieh(A, r), 1.)
    if stark > .5:
        B = herz(*POPS[(k + 3) % len(POPS)]); C = herz(*POPS[(k + 5) % len(POPS)], .035); dazu(B, .75); dazu(zieh(C, .5), .7, .004); dazu(zieh(B, .8), .28, .021 + .006 * rng.random()); dazu(zieh(A, .62), .16, .047 + .01 * rng.random())       # Rueckwurf von Boden und Wand
        t = np.arange(n) / FQ; y += np.sin(2 * np.pi * (48 * t + 1.4 * (1 - np.exp(-t / .020)))) * (1 - np.exp(-t / .002)) * np.exp(-t / (.030 + .02 * stark)) * .8 * stark
        f = np.fft.rfftfreq(n, 1 / FQ); z = np.fft.irfft(np.fft.rfft(y) * lp(f, 2200, 1), n); h = rng.standard_normal(n) * np.exp(-np.arange(n) / FQ / .055); h[:int(.006 * FQ)] = 0; y += signal.fftconvolve(z, h)[:n] / np.sqrt(np.sum(h * h)) * .30                             # kurzer Raum, damit er nicht abreisst
    else: y += np.exp(-np.arange(n) / FQ / .022) * np.sin(2 * np.pi * 78 * np.arange(n) / FQ) * .25 * stark
    y = np.tanh(y / np.abs(y).max() * (1.1 + 1.5 * stark)); e = int(.35 * n); y[-e:] *= .5 + .5 * np.cos(np.pi * np.arange(e) / e); return y / np.abs(y).max()
def abstellen():
    """Zuendung weg: echte Leerlaufschlaege, immer weiter auseinander und dumpfer, dazu das echte Klappern des Motors, das mit der Drehzahl langsamer und leiser wird"""
    b = bank(3); fs = FQ; n = int(1.05 * fs); y = np.zeros(n); at = .004; dt = .048; A = []; aus = [1, 1800, 900, 600, 450, 380, 320, 280]
    for j in range(8):
        k = 40 + j * 3; L = int(min(dt * 1.15, 1.8 * (b.q[k + 1] - b.q[k])) * fs); z = lies(b, b.q[k] - .003 + np.arange(L) / fs * (1 + .02 * j)); w = np.exp(-np.maximum(np.arange(L) / fs - .030, 0) / .012); w[:100] *= np.linspace(0, 1, 100); z = z * w
        if j: z = signal.sosfiltfilt(signal.butter(1, aus[j], fs=fs, output="sos"), z)
        i = int(at * fs); m = min(n - i, L); y[i:i + m] += z[:m] * [1., .9, .75, .62, .5, .42, .34, .3][j]; A.append(at); at += dt; dt *= 1.19
    t = np.arange(n) / fs; v = np.interp(t, A + [at], .048 / np.append(np.diff(A + [at]), dt)); q = lies(b, 1.6 + np.cumsum(v) / fs); q = signal.sosfiltfilt(signal.butter(2, (900, 7000), "band", fs=fs, output="sos"), q); e = np.sqrt(uniform_filter1d(q * q, int(.012 * fs)) + 1e-9)
    y += q * (e / e.mean()) ** -.7 * 1.3 * v ** 1.3 * np.clip((at - t) / .12, 0, 1); y[-int(.12 * fs):] *= np.linspace(1, 0, int(.12 * fs)); y = np.tanh(y / np.abs(y).max() * 1.3); return y / np.abs(y).max()
def anlasser():
    """Elektrischer Anlasser: kommt in den Videos nicht vor. Echte Aufnahme einer Honda CB400 (freesound.org 362940, AlexanderChe, CC0, 2016), start.wav; ein Verdichtungstakt mehr, bis der erste Schlag sitzt (0,8 s)"""
    fs, x = wavfile.read(os.path.join(Q, "start.wav")); x = x.astype(float) / 32768.; g = lambda a, b, r=1.: zieh(x[int(a * fs):int(b * fs)], r); L = [g(7.186, 7.558), g(7.545, 7.655, .985), g(7.545, 7.655, 1.015), g(7.642, 7.775, .99)]; o = int(.012 * fs); w = np.linspace(0, 1, o); y = L[0]
    for z in L[1:]: z = z.copy(); y[-o:] = y[-o:] * np.sqrt(1 - w) + z[:o] * np.sqrt(w); y = np.concatenate([y, z[o:]])
    f = np.fft.rfftfreq(len(y), 1 / fs); y = np.fft.irfft(np.fft.rfft(y) * hp(f, 110, 2) * bell(f, 1400, -2, 1.) * bell(f, 380, 4, 1.), len(y)); y[-int(.03 * fs):] *= np.linspace(1, 0, int(.03 * fs)); y[:60] *= np.linspace(0, 1, 60); return y / np.abs(y).max()
def knall():
    A = haus(); D = ZIEL or os.path.join(OUT, "fx"); w = lambda n, x, fs=SR: (schreib(os.path.join(D, n + ".wav"), x, fs, 2), print(n, "%.2f s Spitze %.2f %.1f LUFS" % (len(x) / fs, np.abs(x).max(), lufs(x, fs, False)), flush=True))
    S = [schuss(k, s, k) for k, s in ((0, 1.), (1, .92), (4, .84), (2, .76))]
    for i, x in enumerate(S): w("ninja_schuss_%d" % (i + 1), x * .87)
    for i, (k, s) in enumerate(((3, .34), (5, .28), (6, .40), (7, .24), (8, .30), (9, .45))): w("ninja_patsch_%d" % (i + 1), schuss(k, s, 20 + k) * .80)
    for i in range(2): w("ninja_fern_%d" % (i + 1), A.fern(S[i], i) * .80, SR // 2)
    w("ninja_ab", abstellen() * .72); w("ninja_anlasser", np.tanh(anlasser() * 1.3) / np.tanh(1.3) * .72)

if __name__ == "__main__":
    A = sys.argv[1:] or ["motor", "knall"]
    if "motor" in A: motor()
    if "knall" in A: knall()
