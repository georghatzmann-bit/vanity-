"""Klangfamilie "r125": Yamaha R125, 125er Einzylinder-VIERTAKTER mit Topf unter dem Motor und verstellbarem Einlassnocken (VVA).

Eigenes Rezept, nicht die Ninja mit anderem Namen:
  1. Zuendungen aus der freigegebenen eigenen Aufnahme (ninja_offen.wav, liegt im Projekt) werden Arbeitsspiel fuer Arbeitsspiel herausgeschnitten, in ANDERER Reihenfolge neu
     gelegt (PSOLA) und dabei gedehnt: laengerer Hub und laengeres Rohr machen den einzelnen Schlag runder, die Drehzahl bleibt.
  2. Gasrechnung (synth_audio_ninja.c) einmal mit den Massen der Ninja, einmal mit denen der R125 (52,0 x 58,7 mm, 11,2 : 1, Kruemmer, Kat, langes Rohr): der Unterschied im
     Klangbild je Drehzahl und Last faerbt die echten Schlaege um.
  3. Serie: Kat und Kammertopf unter dem Motor, dumpf und weich. Sport: kurzer Topf an der Seite, kerniger, aber mit Daempfung (kein offenes Rohr).
  4. Gas weg: die Einspritzung schaltet ab, sie brummt ruhig aus statt zu brabbeln. Ab etwa 7300/min wechselt der Nocken: Ansaugen und Ton werden haerter.
Aufruf: nice python3 tools/synth_audio_r125.py      R125_ZIEL = anderer Ausgabeordner zum Probieren. Lage der Schleifen wie bei der Ninja (ninja_table.gd gilt fuer beide)."""
import os, sys, zlib
import numpy as np
from scipy.io import wavfile
import synth_audio_ninja as A
from synth_audio_dsp import *
from synth_audio_dsp import _d, _f
from synth_audio_motor import profile, norm, decim, soft, deriv
from synth_audio_ninja_echt import RPM, SPR, REV, REF, N, terzen, drehen, TZ, schreib
ZIEL = os.environ.get("R125_ZIEL", ""); MO = os.path.join(OUT, "motor"); FX = os.path.join(OUT, "fx")
DEHN = .87                                # Formanten: 13 % tiefer
fs = [s * r / 60. for s, r in zip(SPR, RPM)]

def lies(n):
    """Satz der Ninja in seine Schleifen zerlegen"""
    _, x = wavfile.read(os.path.join(MO, n + ".wav")); x = x.astype(float) / 32768.; o = 0; L = []
    reihen = {"ninja_offen": [1, 1, 1], "ninja_motor": [1, 2]}[n]
    for m in reihen:
        for i in range(N): k = SPR[i] * REV[i] // m; L.append(x[o:o + k]); o += k
    if n == "ninja_offen": L.append(x[o:o + SPR[-1] * REV[-1]])
    return L

# --- 1. Schlaege neu legen ------------------------------------------------------------------------------------------------------------------
def neu(x, i, rng, dehn=DEHN, misch=6, ruhe=.7):
    """PSOLA: Fenster von zwei Arbeitsspielen um jede Zuendung, gedehnt, in oertlich vertauschter Reihenfolge. Kreis bleibt Kreis.
    ruhe = Anteil des gemeinsamen Schlags (Mittel aus 9 aufeinander ausgerichteten Nachbarn): die Einspritzung zuendet gleichmaessiger als die Aufnahme mit offenem Rohr. Ohne das
    verwischen die Obertoene und es rauscht statt zu brummen. Die Klangfarbe wird danach wieder auf die der einzelnen Schlaege gezogen"""
    T = 2 * SPR[i]; m = len(x) // T; e = np.abs(x).reshape(m, T).mean(0); e = np.fft.irfft(np.fft.rfft(e) * np.fft.rfft(np.pad(np.hanning(T // 8), (0, T - T // 8))), T); p = (int(np.argmax(e)) - T // 16) % T
    folge = np.arange(m)
    for a in range(0, m, misch): folge[a:a + misch] = rng.permutation(folge[a:a + misch])
    X = np.concatenate([x[-3 * T:], x, x[:3 * T]]); u = np.arange(-T, T); w = .5 + .5 * np.cos(np.pi * u / T)
    G = np.array([np.interp(3 * T + folge[k] * T + p + u * dehn, np.arange(len(X)), X) for k in range(m)]); W = G * w; mu = W[: min(m, 24)].mean(0)
    for _ in range(3):                                                                              # auf den gemeinsamen Schlag ausrichten (hoechstens 1/16 Spiel)
        F = np.fft.rfft(W, axis=1) * np.conj(np.fft.rfft(mu)); c = np.fft.irfft(F, 2 * T, axis=1); g = T // 16; c = np.concatenate([c[:, -g:], c[:, :g + 1]], 1); v = np.argmax(c, 1) - g
        G = np.array([np.roll(q, -s) for q, s in zip(G, v)]); W = G * w; mu = W.mean(0)
    kern = np.hanning(11)[1:-1]; kern /= kern.sum(); M = sum(kern[j] * np.roll(W, j - 4, 0) for j in range(9)); K = ruhe * M / (M.std() + 1e-12) + (1 - ruhe) * W / (W.std() + 1e-12); y = np.zeros(len(x))
    for k in range(m): np.add.at(y, (k * T + p + u) % len(y), K[k])
    o = np.zeros(len(x))
    for k in range(m): np.add.at(o, (k * T + p + u) % len(o), W[k])
    d = terzen(o, fs[i]) - terzen(y, fs[i]); return drehen(y, fs[i], np.clip(np.convolve(np.pad(d, 1, mode="edge"), [.25, .5, .25], "valid") * np.interp(TZ, [900, 5000], [1., .55]), -40, 40))

# --- 2. Unterschied R125 gegen Ninja aus der Gasrechnung ----------------------------------------------------------------------------------------
MASS = {"ninja": ([.058, .0473, .093, 11.7], A.ROHR, {}),
        "r125": ([.052, .0587, .1115, 11.2], [(.055, .028, .0262), (.40, .0262, .0262), (.10, .0262, .044), (.09, .044, .044), (.10, .044, .0284), (.42, .0284, .0284)], dict(aE=4.3e-4, aI=5.6e-4))}
def bild(wer, i, last):
    rpm = RPM[i]; kopf, rohr, dazu = MASS[wer]; P = dict(A.MOT, **dazu)
    if wer == "r125": P.update(dict(ivo=336, ivc=612) if rpm > 7300 else dict(ivo=352, ivc=574))      # VVA: oben laenger offen
    thr = {"zug": 1. if i else .45, "teil": .20 if i else .15, "schub": .05}[last]; S = SPR[i]; m = 1; rec = 32
    if last == "schub" or i == 0: P.update(ign=8, bd=60)
    while S * m * rpm / 60 < 150000: m *= 2
    nE, dE, AE = profile(rohr, .0085); nI, dI, AI = profile(A.SAUG, .010); Q = f_(kopf + [P[n] for n in ("evo", "evc", "ivo", "ivc", "aE", "aI", "ign", "bd", "var", "TwE", "frE", "misf", "fuel", "patsch", "leer", "kR", "kA", "kB")])
    o = [np.zeros(S * m * rec, np.float32) for _ in range(5)]; info = np.zeros(8, np.float32); v = f_([1.]); kk = f_([0.])
    r = A.NIN.zt_ninja(Q, nE, dE, AE, nI, dI, AI, nI // 2, rpm, thr, S * m, 16, rec, 7, v, 1, kk, 0, *o, info)
    if r: raise RuntimeError("Kern instabil: %s %d %s" % (wer, rpm, last))
    f = S * m * rpm / 60.; return terzen(deriv(o[0].astype(float), f), f), info
def unterschied(i, last):
    a, _ = bild("r125", i, last); b, _ = bild("ninja", i, last); d = a - b; d = np.convolve(np.pad(d, 1, mode="edge"), [.25, .5, .25], "valid"); k = (TZ > 80) & (TZ < 5000); return np.clip(d - d[k].mean(), -8, 8)

# --- 3. Toepfe ---------------------------------------------------------------------------------------------------------------------------------
def serie(f): return lp(f, 760, 1) * lp(f, 2700, 2) * bell(f, 118, 4.5, .9) * bell(f, 255, 3, 1.3) * bell(f, 640, -6, 1.2) * bell(f, 1450, 2.5, 1.6) * hp(f, 42)
def sport(f): return lp(f, 2300, 1) * lp(f, 6800, 2) * bell(f, 135, 3, .9) * bell(f, 330, 2.5, 1.1) * bell(f, 820, 3, 1.4) * bell(f, 2900, -2.5, 1.) * hp(f, 40)
def nocke(f, i): return bell(f, 1250, 2.5, .8) * bell(f, 2600, 1.5, 1.) if i >= 6 else 1.                                      # VVA auf dem langen Nocken
def dreh(y, r, fun): f = np.fft.rfftfreq(len(y), 1 / r); return np.fft.irfft(np.fft.rfft(y) * fun(f), len(y))
def glatt(y, r, hz, k): f = np.fft.rfftfreq(len(y), 1 / r); e = np.sqrt(np.maximum(np.fft.irfft(np.fft.rfft(y * y) * np.exp(-(f / hz) ** 2), len(y)), 0) + .03 * np.mean(y * y)); return y * (e / e.mean()) ** -k

def eben(Y, l, von, bis):
    """Klangfarbe ueber die Drehzahl glaetten: je Terz auf eine ruhige Kurve ueber die Stufen (nur Terzen, in denen ueberall etwas liegt), hoechstens 12 dB"""
    E = np.array([terzen(Y[(l, i)], fs[i]) - 10 * np.log10(np.sum(np.abs(np.fft.rfft(Y[(l, i)])) ** 2)) for i in range(von, bis)]); x = np.log(np.array(RPM[von:bis])); x = (x - x.mean()) / x.std(); Z = E.copy()
    for t in range(len(TZ)):
        if TZ[t] < 300: continue                                                                      # unten liegen je Drehzahl andere Harmonische: das gehoert so
        Z[:, t] = np.polyval(np.polyfit(x, np.maximum(E[:, t], -60), 2), x)
    for i in range(von, bis): Y[(l, i)] = drehen(Y[(l, i)], fs[i], np.clip(np.convolve(np.pad(Z[i - von] - E[i - von], 1, mode="edge"), [.25, .5, .25], "valid"), -12, 12))
def main():
    O = lies("ninja_offen"); M = lies("ninja_motor"); D = ZIEL or MO; F = ZIEL or FX; Y = {}
    for li, l in enumerate(("zug", "teil", "schub")):
        for i in range(N):
            rng = np.random.default_rng(zlib.crc32(("r125%s%d" % (l, i)).encode())); q = O[li * N + i]
            if l == "schub" and i: q = .75 * O[N + i] / O[N + i].std() + .45 * q / q.std()                                       # Einspritzung aus: gleichmaessig, kaum Aussetzer
            Y[(l, i)] = drehen(neu(q, i, rng, ruhe=.32 if i == 0 else {"zug": .60, "teil": .55, "schub": .52}[l]), fs[i], unterschied(i, l))
        eben(Y, l, 0, N)                                                                                                     # kein dumpfes Loch zwischen zwei Stufen
        for i in range(N): Y[(l, i)] = dreh(Y[(l, i)], fs[i], lambda f: nocke(f, i))
        print(l, "fertig", flush=True)
    q = O[-1]; begr = drehen(neu(q, N - 1, np.random.default_rng(3), misch=1, ruhe=0.), fs[-1], unterschied(N - 1, "zug"))
    zu = lambda y, i, z, k, hz=170.: norm(soft(dreh(glatt(y, fs[i], hz, k), fs[i], sport), 2.6), fs[i], z)
    offen = [zu(Y[(l, i)], i, {"zug": -14.5, "teil": -15.5, "schub": -16.5}[l], .25) for l in ("zug", "teil", "schub") for i in range(N)] + [zu(begr, N - 1, -14.5, .2)]
    topf = [decim(norm(dreh(glatt(Y[(l, i)], fs[i], 130., .5), fs[i], serie), fs[i], -17.), 2) for l in ("zug", "schub") for i in range(N)]
    mech = []; saug = []
    for i in range(N):                                                                                                                      # Mechanik leiser und feiner (Rollenkipphebel), Ansaugkasten unter dem Tank
        rng = np.random.default_rng(90 + i); y = neu(M[i], i, rng, .94, ruhe=.55); mech.append(norm(dreh(y, fs[i], lambda f: bell(f, 1900, -2.5, 1.) * bell(f, 3600, 2.5, 1.2) * lp(f, 8200, 1)), fs[i], -17.5))
        r = fs[i] / 2; k = SPR[i]; e = np.interp(np.arange(len(M[N + i]) * 2) / 2., np.arange(len(M[N + i])), M[N + i], period=len(M[N + i])); y = neu(e, i, rng, .90, ruhe=.8)
        saug.append(decim(norm(dreh(y, fs[i], lambda f: bell(f, 165, 4, .9) * bell(f, 430, 3.5, 1.2) * bell(f, 980, 5. if i >= 6 else 1., 1.1) * lp(f, 2400 if i >= 6 else 1700, 2) * hp(f, 70)), fs[i], -15.5 if i >= 6 else -17.5), 2))
    hall = [norm(A.hall(offen[i], fs[i], 4), fs[i] / 4, -17.) for i in range(N)] + [norm(A.hall(offen[-1], fs[-1], 4), fs[-1] / 4, -17.)]
    for n, L in (("offen", offen), ("topf", topf), ("motor", mech + saug), ("hall", hall)):
        schreib(os.path.join(D, "r125_%s.wav" % n), np.concatenate(L), SR, 0); print(n, "%.2f MB, Spitze %.2f" % (sum(map(len, L)) * 2 / 1e6, max(np.abs(x).max() for x in L)), flush=True)
    # Anlasser und Abstellen: gleiche Bauart (E-Starter), durch den Serientopf und etwas tiefer
    for n in ("anlasser", "ab"):
        r, x = wavfile.read(os.path.join(FX, "ninja_%s.wav" % n)); x = x.astype(float) / 32768.; x = x if x.ndim == 1 else x.mean(1); z = np.interp(np.arange(0, len(x) - 1, .93), np.arange(len(x)), x); z = np.pad(z, (0, 2048))
        z = dreh(z, r, lambda f: lp(f, 3600, 1) * bell(f, 150, 3, .9) * bell(f, 700, -2.5, 1.) * hp(f, 45)); z *= np.abs(x).max() / np.abs(z).max() * .9; b = int(.05 * r); z[-b:] *= np.linspace(1, 0, b); schreib(os.path.join(F, "r125_%s.wav" % n), z, r, 0)
if __name__ == "__main__": main()
