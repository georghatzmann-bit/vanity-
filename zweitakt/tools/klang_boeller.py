#!/usr/bin/env python3
"""KLAENGE FUER DIE BOELLER (scripts/shop/boeller.gd), aus echten Aufnahmen von freesound.org (alle CC0, siehe docs/QUELLEN.md).
  boeller_klein_1..4   heller Kracher             boeller_dick_1..3   dicker Boeller
  boeller_gross_1..3   50-g-Boeller aus der Naehe boeller_echo_1..3   nur der Nachhall zwischen den Haeusern (laeuft als eigene Ebene und traegt weit)
  lunte                Schnur brennt (Schleife)   lunte_an_1..2       Feuerzeug, Schnur faengt an       ohren_pfeifen   Pfeifen im Ohr (gerechnet, das kann man nicht aufnehmen)
Aufruf: python3 -I tools/klang_boeller.py <Ordner mit den Rohdateien als NUMMER.wav, 44,1 kHz mono> <Zielordner>     Spitzen hoechstens -1 dBFS"""
import sys, os, struct
import numpy as np, scipy.io.wavfile as wav
from scipy.signal import butter, sosfilt, sosfiltfilt, resample_poly, fftconvolve
SR = 44100; OBEN = .885
ROH, ZIEL = sys.argv[1], sys.argv[2]
def lies(nr): r, x = wav.read(os.path.join(ROH, "%d.wav" % nr)); return x.astype(float) / 32768.
def f(x, a, art, o=2): return sosfilt(butter(o, a, art, fs=SR, output="sos"), x)
def ab(x, t0, t1, ein=.0004, aus=.05):
    y = x[int(max(t0, 0) * SR):int(t1 * SR)].copy(); n = len(y); e = int(ein * SR); a = min(int(aus * SR), n // 2)
    if e: y[:e] *= np.linspace(0, 1, e)
    y[-a:] *= .5 + .5 * np.cos(np.linspace(0, np.pi, a)); return y
def norm(x, p=1.): return x / (np.abs(x).max() + 1e-9) * p
def beginn(x, ab_t=0., schw=.25):
    y = np.abs(x[int(ab_t * SR):]); return ab_t + np.argmax(y > schw * y[:int(1.5 * SR)].max()) / SR
def leg(*t):
    n = max(len(x) + int(o * SR) for x, g, o in t); y = np.zeros(n)
    for x, g, o in t: i = int(o * SR); y[i:i + len(x)] += x * g
    return y
def tempo(x, k): return resample_poly(x, 1000, int(1000 * k))                    # k < 1 = tiefer und laenger
def begrenzer(x, p=OBEN, weich=.0009, los=.09):
    """Schaut 1 ms voraus, damit der erste Schlag scharf bleibt und nichts verzerrt"""
    from scipy.ndimage import maximum_filter1d
    v = int(weich * SR); h = np.maximum(maximum_filter1d(np.abs(x), 2 * v + 1) / p, 1.); g = np.empty(len(h)); a = np.exp(-1 / (los * SR)); s = 1.
    for i, q in enumerate(h): s = q if q > s else 1. + (s - 1.) * a if s > q else q; s = max(s, q); g[i] = s
    g = np.convolve(g, np.ones(v) / v, "same"); y = x / np.maximum(g, 1.); return np.clip(y, -p, p)
VORL = '[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\nforce/8_bit=false\nforce/mono=false\nforce/max_rate=false\nforce/max_rate_hz=44100\nedit/trim=false\nedit/normalize=false\nedit/loop_mode=0\nedit/loop_begin=0\nedit/loop_end=-1\ncompress/mode=2\n'
def datei(n, x, schleife=False):
    d = (np.clip(x, -.89, .89) * 32767).astype("<i2").tobytes(); ck = b"fmt " + struct.pack("<IHHIIHH", 16, 1, 1, SR, SR * 2, 2, 16)
    if schleife: ck += b"smpl" + struct.pack("<I9I6I", 60, 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0, 0, 0, 0, len(x), 0, 0)
    ck += b"data" + struct.pack("<I", len(d)) + d; p = os.path.join(ZIEL, n + ".wav")
    with open(p + ".neu", "wb") as h: h.write(b"RIFF" + struct.pack("<I", 4 + len(ck)) + b"WAVE" + ck)
    os.replace(p + ".neu", p)
    if not os.path.exists(p + ".import"):
        with open(p + ".import", "w") as h: h.write(VORL)
def schreib(n, x):
    x = f(x, 22, "hp"); x = begrenzer(x) if np.abs(x).max() > OBEN else x; e = int(.004 * SR); x[-e:] *= np.linspace(1, 0, e)
    datei(n, x)
    w = x[:int(.4 * SR)]; print("%-18s %5.2f s  Spitze %5.1f dBFS  laut (0,4 s) %5.1f dB" % (n, len(x) / SR, 20 * np.log10(np.abs(x).max()), 20 * np.log10(np.sqrt((w ** 2).mean()) + 1e-9)))

A = {n: lies(n) for n in (414515, 784163, 613673, 140711, 263536, 462363, 490518)}
gr = A[414515]; re_ = A[784163]; dr = A[613673]; ex = A[462363]; kl = A[263536]
D = [beginn(dr, t, .3) for t in (11.8, 34.2, 42.2)]                               # drei freie Schuesse draussen mit echtem Nachhall
# ---- 50 g: Schlag (nah) + Koerper + Druck im Bauch + echter Nachhall
for i in range(3):
    schlag = norm(ab(re_, beginn(re_) - .001, 1.95, aus=.6)); k2 = norm(ab(ex, beginn(ex) - .001, 2.0, aus=.5)); weit = norm(ab(dr, D[i] - .002, D[i] + 5.2, aus=1.6)); nah = norm(ab(gr, beginn(gr) - .001, 4.6, aus=1.4))
    s = tempo(schlag, [.86, .80, .92][i]); b = tempo(k2, [.72, .78, .68][i]); tief = f(tempo(nah, [.55, .63, .49][i]), 130, "lp"); bauch = f(tempo(weit, .5), 90, "lp")
    y = leg((s, 1.5, 0), (b, 1.1, .001), (norm(tief), 1.35, 0), (norm(bauch), .8, .004), (f(weit, 3200, "lp"), .75, .02), (tempo(f(nah, 3000, "lp"), [1., 1.22, .84][i]), .34, .035))
    knack = np.zeros(len(y)); h = f(ab(kl, beginn(kl) - .0005, beginn(kl) + .05), 2500, "hp"); knack[:len(h)] = norm(h) * .8
    t = np.arange(len(y)) / SR; y = np.tanh((y + knack) * (.42 + .95 * np.exp(-t / .085)) * 1.25); y = y[:int(4.6 * SR)]; y *= np.minimum(1, (len(y) - np.arange(len(y))) / (1.4 * SR)); schreib("boeller_gross_%d" % (i + 1), y * 1.35)
# ---- Dicker Boeller
for i in range(3):
    weit = norm(ab(dr, D[i] - .002, D[i] + 2.4, aus=1.)); k2 = norm(ab(ex, beginn(ex) - .001, 1.6, aus=.6)); nah = norm(ab(gr, beginn(gr) - .001, beginn(gr) + 2.2, aus=.9))
    y = leg((tempo(k2, [.95, 1.04, .90][i]), 1., 0), (weit, .7, .001), (f(nah, 180, "lp"), 1.1, 0), (nah, .5, .001)); schreib("boeller_dick_%d" % (i + 1), np.tanh(y * 1.1) * 1.05)
# ---- Kracher: einzelne helle Schlaege
j = A[140711]; K = [(kl, beginn(kl), .5)]
h = np.abs(f(j, 700, "hp")); t = 0.
for q in (.12, .30, .62):                                                          # drei verschiedene aus der Kette
    b0 = beginn(j, q, .5); K.append((j, b0, .055))
for i, (x, t0, l) in enumerate(K):
    y = f(ab(x, t0 - .001, min(t0 + l, len(x) / SR), aus=min(l * .6, .3)), 160, "hp"); w = f(ab(dr, D[i % 3] + .015, D[i % 3] + 1.1, ein=.01, aus=.7), 500, "hp"); schreib("boeller_klein_%d" % (i + 1), leg((norm(y), .82, 0), (norm(w), .10, .012)))
# ---- Nachhall: alles nach dem direkten Schlag, der Raum draussen
for i in range(3):
    q = ab(dr, D[i] + .09, D[i] + 6.5, ein=.05, aus=2.4); g = ab(gr, beginn(gr) + .20, 5.0, ein=.02, aus=2.0)
    y = leg((norm(q), .9, .0), (norm(f(g, 1800, "lp")), .75, [.02, .10, .16][i]), (norm(tempo(f(q, 700, "lp"), .7)), .45, .22)); schreib("boeller_echo_%d" % (i + 1), norm(y, .62))
# ---- Lunte: gleichmaessiges Stueck, nahtlos uebergeblendet
L = A[490518]; q = L[int(19.4 * SR):int(22.6 * SR)]; n = int(.35 * SR); k = np.linspace(0, np.pi / 2, n); y = q[n:].copy(); y[-n:] = q[len(q) - n:] * np.cos(k) + q[:n] * np.sin(k); y = f(np.concatenate([y, y, y]), 500, "hp")[len(y):2 * len(y)]
y *= .11 / np.sqrt((y ** 2).mean()); datei("lunte", np.clip(y, -.85, .85), True); print("lunte %.2f s Spitze %.2f" % (len(y) / SR, np.abs(y).max()))
schreib("lunte_an_1", leg((norm(ab(L, 7.98, 9.3, ein=.01, aus=.5)), .5, 0))); schreib("lunte_an_2", leg((norm(ab(L, 17.05, 19.2, ein=.01, aus=.6)), .5, 0)))
t = np.arange(int(5.5 * SR)) / SR; y = (np.sin(2 * np.pi * 5230 * t) * .5 + np.sin(2 * np.pi * 5236.4 * t) * .3 + np.sin(2 * np.pi * 7410 * t) * .12) * np.minimum(1, t / .05) * np.exp(-t / 1.5); schreib("ohren_pfeifen", y * .30)
