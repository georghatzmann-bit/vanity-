"""Alle Effekt- und Umgebungsklaenge, rein synthetisch: Modalsynthese (Metall, Glas, Glocken), Partikel (Schotter, Regen),
Relaxationsschwinger (Hupe), Pulsfolgen (Autos), Formantrauschen (Menge, Wind). Jeder Klang: Funktion -> Mono/Stereo-Feld."""
import os, zlib
import numpy as np
from synth_audio_dsp import *
SFX = {}
def snd(name, n=1, loop=False, lu=-18., peak=.94, fs=SR, imp=2):
    def d(fn): SFX[name] = dict(fn=fn, n=n, loop=loop, lu=lu, peak=peak, fs=fs, imp=imp); return fn
    return d
def R(*k): return np.random.default_rng(zlib.crc32(repr(k).encode()))
def Z(sec): return np.zeros(int(sec * SR))
def ex(t, tau): return np.exp(-np.maximum(t, 0) / tau)
def add(y, x, at, g=1.):
    i = int(at * SR) if isinstance(at, float) else at
    if i >= len(y): return y
    n = min(len(x), len(y) - i); y[i:i + n] += x[:n] * g; return y
def burst(sec, tau, rng, lo=200, hi=8000, att=.0005): t = tt(sec); return but(rng.standard_normal(len(t)), (lo, hi), "band", 1) * ex(t, tau) * np.minimum(1, t / att)
def thump(sec, f0, f1, tau, sweep=.03, rein=.45):
    """Tiefer Schlag: fallender Sinus (rein) + schmales Rumpeln, damit es nach Masse klingt und nicht nach Trommel"""
    t = tt(sec); f = f1 + (f0 - f1) * np.exp(-t / sweep); r = R("th", int(f0 * 7 + f1 * 13 + tau * 1e4)); w = np.minimum(1, t / .001) * np.minimum(1, (sec - t) / (sec * .25))
    q = but(r.standard_normal(len(t) + 400), (f1 * .55, f0 * 2.6), "band", 1)[400:]; q /= np.abs(q[:max(200, int(tau * SR))]).max() + 1e-9
    return (np.sin(2 * np.pi * np.cumsum(f) / SR) * ex(t, tau * .62) * rein + q * ex(t, tau * .85) * (1 - rein) * 1.25) * w
def hit(modes, sec, rng, hard=1., noise_ms=1.5):
    """Schlag auf einen Koerper: kurzer Kraftstoss (Haertezeit) regt Moden an"""
    n = int(sec * SR); x = np.zeros(n); w = max(2, int(.0015 / hard * SR)); x[:w] = np.hanning(w) * (1 / w) * 30; k = int(noise_ms * SR / 1000); x[:k] += rng.standard_normal(k) * np.linspace(1, 0, k) * .25 * hard; y = modal(x, modes).astype(float); return y / (np.abs(y).max() + 1e-9)
def mset(rng, lo, hi, n, t0, t1, tilt=-.3, seed_spread=1.):
    f = np.sort(np.exp(rng.uniform(np.log(lo), np.log(hi), n))); return [(q, t0 * (t1 / t0) ** ((np.log(q) - np.log(lo)) / (np.log(hi) - np.log(lo))) * rng.uniform(.6, 1.4), (q / lo) ** tilt * rng.uniform(.3, 1.)) for q in f]
def grains(n, rate, rng, mk, amp=lambda r: r.pareto(2.6) + .1, wrap=True):
    y = np.zeros(n + (0 if wrap else 0)); k = rng.poisson(rate * n / SR); pos = rng.integers(0, n, k); bank = [mk(rng) for _ in range(36)]
    for p in pos:
        g = bank[rng.integers(36)] * min(amp(rng), 5.); e = p + len(g)
        if e <= n: y[p:e] += g
        elif wrap: y[p:] += g[:n - p]; y[:e - n] += g[n - p:]
        else: y[p:] += g[:n - p]
    return y
def lnoise(sec, rng, H): n = int(sec * SR); x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * H(np.fft.rfftfreq(n, 1 / SR)), n); return x / x.std()      # nahtlos
def lmod(sec, rng, fmax, depth):   # nahtlose langsame Schwankung um 1
    n = int(sec * SR); f = np.fft.rfftfreq(n, 1 / SR); X = (rng.standard_normal(len(f)) + 1j * rng.standard_normal(len(f))) * (f < fmax) * (f > 0); y = np.fft.irfft(X, n); return 1 + depth * y / (y.std() + 1e-12)
def cres(x, modes): y = modal(np.concatenate([x, x]), modes); return y[len(x):].astype(float)
def nz(x): return x / (np.std(x) + 1e-12)

# ------------------------------------------------------------------------------------------------ Reifen und Fahrt
@snd("reifen_quietschen", loop=True, lu=-17)
def _(i):
    r = R("quietsch"); s = 3.2; n = int(s * SR); y = np.zeros(n)
    for f0, g, sd in ((742, 1., 1), (985, .55, 2), (1310, .22, 3)):
        rr = R("q", sd); fm = lmod(s, rr, 7, .022) * lmod(s, rr, 55, .012); f = f0 * fm; ph = np.cumsum(f) / SR; k = round(ph[-1]); ph *= k / ph[-1]
        w = np.zeros(n)
        for h in range(1, 13): w += np.sin(2 * np.pi * h * ph + h * .7) / h ** 1.05 * (1.25 if h in (2, 3) else 1)
        y += g * w * np.clip(lmod(s, rr, 24, .35), .05, 2)
    x = nz(np.tanh(nz(y) * 1.3)) + .32 * lnoise(s, r, lambda f: hp(f, 900, 1) * lp(f, 5200, 2)) * np.clip(lmod(s, r, 40, .3), 0, 2); return circ(x, lambda f: bell(f, 1500, 5, .8) * bell(f, 3100, 3, 1) * hp(f, 450) * lp(f, 8500, 1))
@snd("rutschen_schotter", loop=True, lu=-18)
def _(i):
    r = R("rschotter"); s = 3.; n = int(s * SR); g = grains(n, 1500, r, lambda q: burst(.02, q.uniform(.0015, .006), q, q.uniform(700, 1800), q.uniform(3500, 9000)))
    return nz(g) + .8 * lnoise(s, r, lambda f: hp(f, 150, 1) * lp(f, 1100, 1)) * lmod(s, r, 18, .25) + .5 * lnoise(s, r, lambda f: hp(f, 1800, 1) * lp(f, 6000, 1)) * lmod(s, r, 30, .3)
@snd("rollen_asphalt", loop=True, lu=-20)
def _(i):
    r = R("rasph"); s = 4.; y = lnoise(s, r, lambda f: hp(f, 60, 1) * lp(f, 520, 1) * bell(f, 190, 6, 1) * bell(f, 850, 5, .9)) * lmod(s, r, 9, .10); t = tt(s); tread = sum(np.sin(2 * np.pi * round(f * s) / s * t + p) * g for f, p, g in ((312, 0, .22), (624, 1, .12), (936, 2, .05)))
    return y + tread * lmod(s, r, 12, .3) + .10 * lnoise(s, r, lambda f: hp(f, 2000, 1) * lp(f, 7000, 1))
@snd("rollen_schotter", loop=True, lu=-19)
def _(i):
    r = R("rs2"); s = 4.; n = int(s * SR); peb = lambda q: modal(np.r_[burst(.002, .0006, q, 800, 9000), np.zeros(1500)], [(q.uniform(1200, 5200), q.uniform(.006, .02), 1.), (q.uniform(2500, 8000), q.uniform(.004, .012), .6)]).astype(float)
    a = grains(n, 420, r, peb); b = grains(n, 60, r, lambda q: thump(.05, q.uniform(170, 320), q.uniform(90, 160), .012, .01, .7)); return nz(a) + .55 * nz(b) + .55 * lnoise(s, r, lambda f: hp(f, 90, 1) * lp(f, 700, 1)) * lmod(s, r, 14, .25)
@snd("rollen_gras", loop=True, lu=-21)
def _(i):
    r = R("gras"); s = 4.; n = int(s * SR); a = lnoise(s, r, lambda f: hp(f, 1200, 1) * lp(f, 5200, 1)) * np.clip(lmod(s, r, 16, .35), .1, 3); b = grains(n, 45, r, lambda q: thump(.07, 120, 70, .018, .02)); c = grains(n, 160, r, lambda q: burst(.015, .003, q, 2000, 7000)); return a * .7 + nz(b) * .6 + nz(c) * .35 + .7 * lnoise(s, r, lambda f: hp(f, 70, 1) * lp(f, 420, 1)) * lmod(s, r, 11, .3)
@snd("rollen_pflaster", loop=True, lu=-18)
def _(i):   # Bezug 8 m/s, Steine 11 cm -> 72,7 Hz
    r = R("pfl"); s = 3.; n = int(s * SR); y = np.zeros(n); k = int(72.7 * s)
    for j in range(k):
        p = int((j + r.normal(0, .10)) * n / k) % n; a = np.exp(r.normal(0, .45)); g = (thump(.06, 190, 95, .013, .01) + .5 * burst(.06, .004, r, 300, 3500)) * a; e = p + len(g)
        if e <= n: y[p:e] += g
        else: y[p:] += g[:n - p]; y[:e - n] += g[n - p:]
    rat = cres(np.abs(y) * r.standard_normal(n), [(740, .05, .5), (1480, .05, .5), (2350, .04, .4), (3900, .03, .3)]); return nz(y) + .22 * nz(rat) + .35 * lnoise(s, r, lambda f: hp(f, 100, 1) * lp(f, 1200, 1))
@snd("fahrtwind", loop=True, lu=-19)
def _(i):
    r = R("wind"); s = 6.; g = np.clip(lmod(s, r, 3.2, .22) * lmod(s, r, 14, .16), .2, 2.5); a = lnoise(s, r, lambda f: hp(f, 45, 1) * lp(f, 260, 1)) * g ** 1.6; b = lnoise(s, r, lambda f: hp(f, 350, 1) * lp(f, 1700, 1)) * g; c = lnoise(s, r, lambda f: hp(f, 2200, 1) * lp(f, 6500, 1)) * g ** 2; return a + .55 * b + .16 * c
@snd("kette", loop=True, lu=-24)
def _(i):   # Bezug: 10 m/s -> Kettenrad 34 Zaehne * 5,4 U/s = 184 Hz
    r = R("kette"); s = 2.; n = int(s * SR); x = np.zeros(n); k = int(184 * s)
    for j in range(k): x[int((j + r.normal(0, .06)) * n / k) % n] += np.exp(r.normal(0, .5)) * (1.8 if j % 34 in (3, 20) else 1)
    y = cres(x, [(1850, .012, .6), (2900, .018, 1.), (4300, .02, .9), (6100, .015, .7), (8200, .01, .4)]); return nz(y) + .25 * nz(cres(x, [(420, .03, 1.), (690, .03, .8)])) + .12 * lnoise(s, r, lambda f: hp(f, 2500, 1) * lp(f, 9000, 1))
@snd("kratzen_metall", loop=True, lu=-15)
def _(i):
    r = R("kratz"); s = 3.; n = int(s * SR); g = grains(n, 900, r, lambda q: burst(.006, .0012, q, 500, 9000)); ex_ = nz(g) * np.clip(lmod(s, r, 9, .4), .1, 3); m = mset(R("km"), 380, 7800, 26, .16, .03, -.05); y = cres(ex_, m)
    f = 2350 * lmod(s, r, 5, .03); ph = np.cumsum(f) / SR; ph *= round(ph[-1]) / ph[-1]; scr = sum(np.sin(2 * np.pi * h * ph) / h for h in (1, 2, 3)) * np.clip(lmod(s, r, 7, .9) - .4, 0, 3); return nz(y) + .35 * nz(ex_) + .22 * nz(scr) + .4 * lnoise(s, r, lambda f: hp(f, 90, 1) * lp(f, 420, 1)) * lmod(s, r, 15, .3)

# ------------------------------------------------------------------------------------------------ Schlaege
def frame(r, k=1.): return [(q * k * r.uniform(.96, 1.04), t, g) for q, t, g in ((148, .16, .9), (263, .20, 1.), (418, .22, .9), (655, .24, .8), (930, .22, .7), (1370, .20, .55), (1960, .18, .5), (2740, .14, .4), (3820, .11, .3), (5300, .08, .2))]
@snd("aufprall_leicht", 3, lu=-20)
def _(i): r = R("al", i); y = Z(.55); add(y, thump(.2, 150, 80, .03), 0., .8); add(y, hit(frame(r, 1.3), .5, r, 1.4), 0., .5 / 1.); add(y, burst(.12, .018, r, 500, 7000), 0., .35); add(y, hit(frame(r, 1.7), .4, r, 2), .035 + r.uniform(0, .03), .22); return y
@snd("aufprall_mittel", 3, lu=-16)
def _(i):
    r = R("am", i); y = Z(1.1); add(y, thump(.35, 130, 52, .07), 0., 1.3); add(y, hit(frame(r), .9, r, 1.5), 0., .7); add(y, burst(.25, .045, r, 180, 6000), 0., .7)
    for _k in range(7): add(y, hit(frame(r, r.uniform(1.2, 2.6)), .35, r, 2.), float(.03 + r.exponential(.13)), r.uniform(.08, .28))
    return np.tanh(y * 1.4)
@snd("aufprall_schwer", 3, lu=-13)
def _(i):
    r = R("as", i); y = Z(2.); add(y, thump(.6, 115, 38, .13, .04), 0., 2.); add(y, burst(.5, .09, r, 90, 5200, .0008), 0., 1.3); add(y, hit(frame(r, .85), 1.4, r, 2.), 0., .9); add(y, hit(mset(r, 300, 6000, 18, .5, .07), 1.2, r, 2.), .012, .5)
    t = .05
    for _k in range(26): t += r.exponential(.042) * (1 + _k * .05); add(y, hit(frame(r, r.uniform(1.1, 3.4)), .5, r, 2.), float(t), r.uniform(.06, .34) * np.exp(-t * 1.3))
    add(y, grains(int(1.6 * SR), 130, r, lambda q: burst(.02, .004, q, 1500, 9000), wrap=False) * ex(tt(1.6), .45), .06, .25); return np.tanh(y * 1.5)
@snd("koerper", 3, lu=-17)
def _(i): r = R("ko", i); y = Z(.7); add(y, thump(.3, 105, 48, .055, .02), 0., 1.4); add(y, but(burst(.3, .04, r, 60, 900), 700), 0., 1.2); add(y, burst(.35, .07, r, 900, 4200, .012), .015, .12); add(y, thump(.2, 90, 50, .03), .11 + r.uniform(0, .06), .5); return np.tanh(y * 1.3)
@snd("glas", 2, lu=-18)
def _(i):
    r = R("gl", i); y = Z(1.6); add(y, burst(.08, .012, r, 1500, 14000), 0., 1.); add(y, thump(.1, 400, 200, .012), 0., .5); t = 0.
    for k in range(75):
        t = r.gamma(1.4, .13) if k else .002; f = np.exp(r.uniform(np.log(2300), np.log(12500))); q = r.uniform(.03, .22); g = np.exp(-t * 2.4) * r.uniform(.05, .5) * (3500 / f) ** .4
        add(y, hit([(f, q, 1.), (f * 1.59, q * .7, .5), (f * 2.31, q * .5, .3)], .35, r, 6., .4), float(t), g)
    return np.tanh(y * 1.5)
@snd("muelltonne", 2, lu=-16)
def _(i):
    r = R("mt", i); y = Z(1.5); m = [(78, .16, 1.4), (134, .18, 1.2), (212, .15, 1.), (318, .12, .9), (467, .09, .7), (690, .06, .5), (1050, .04, .35), (1700, .03, .2)]
    for t, g in ((0., 1.), (.21 + r.uniform(0, .05), .55), (.47, .4), (.66, .25), (.80, .16)): add(y, hit([(f * r.uniform(.97, 1.03), q, a) for f, q, a in m], .6, r, .8, 4), float(t), g); add(y, burst(.1, .015, r, 300, 4000), float(t), .3 * g)
    add(y, hit([(520, .03, 1), (1300, .03, .6), (2100, .02, .4)], .2, r, 2), .33, .5); add(y, lnoise(1., r, lambda f: hp(f, 400, 1) * lp(f, 2500, 1)) * ex(tt(1.), .22) * .03, .15); return np.tanh(y * 1.3)
@snd("bordstein", 3, lu=-17)
def _(i): r = R("bo", i); y = Z(.5); add(y, thump(.25, 170, 62, .035, .015), 0., 1.6); add(y, burst(.06, .008, r, 200, 3000), 0., .9); add(y, hit(frame(r, 1.1), .45, r, 1.1), .004, .45); add(y, hit([(2900, .05, 1), (4400, .04, .7), (6200, .03, .5)], .2, r, 3), .018, .22); return np.tanh(y * 1.5)
@snd("landung", 3, lu=-15)
def _(i):
    r = R("la", i); y = Z(.9); add(y, thump(.45, 125, 45, .08, .03), 0., 1.8); add(y, burst(.12, .02, r, 150, 2600), 0., .8); t = tt(.22); sq = but(r.standard_normal(len(t)), (700, 2600), "band", 1) * np.sin(np.pi * t / .22) ** 2
    add(y, sq, .02, .25); add(y, hit(frame(r, .95), .7, r, 1.3), .012, .6); add(y, hit([(3100, .06, 1), (4700, .05, .8), (6900, .04, .5)], .3, r, 3), .03, .25); add(y, hit(frame(r, 1.5), .4, r, 1.5), .09, .25); return np.tanh(y * 1.5)
@snd("gabel_schlag", 2, lu=-18)
def _(i): r = R("gs", i); y = Z(.4); add(y, thump(.2, 210, 90, .025), 0., 1.); add(y, hit([(520, .07, 1), (1150, .08, .9), (1890, .07, .7), (3300, .05, .5)], .35, r, 2), 0., .6); return y

# ------------------------------------------------------------------------------------------------ Moped-Bedienung
def breaker_horn(f0, sec, plate, seed, gap=.35):
    """Gleichstromhupe: Membran + Unterbrecherkontakt + Anschlag. fs 4x"""
    fs = SR * 4; n = int(sec * fs); w = 2 * np.pi * f0; h = 1. / fs; x = v = cur = 0.; out = np.empty(n); r = R("hu", seed); jit = r.standard_normal(n // 64 + 2) * .05; zeta = .045; on = 1.
    for k in range(n):
        lim = gap + jit[k >> 6] * .3
        if x > lim: on = 0.
        elif x < lim * .72: on = 1.
        cur += (on - cur) * h / .00042; a = -w * w * x - 2 * zeta * w * v + cur * w * w * 1.25; v += a * h; x += v * h
        if x > 1.: x = 1.; v = -.42 * v
        out[k] = v
    out = signal.resample_poly(out, 1, 4); y = out[int(.5 * SR):] / w; a = np.diff(y, prepend=y[0]) * SR / w; m = modal(a, plate).astype(float); return nz(but(y, 3000)) * .45 + nz(m)
def tonal_loop(x, sec, f0):
    """sucht die beste Schleifenlaenge (ganze Perioden) und blendet kurz ueber"""
    n = int(sec * SR); fd = int(.06 * SR); best = (9e9, n)
    a = x[:fd]
    for L in range(n - int(SR / f0 * 3), n + int(SR / f0 * 3)): e = np.mean((x[L:L + fd] - a) ** 2); best = min(best, (e, L))
    L = best[1]; w = np.linspace(0, 1, fd); y = x[:L].copy(); y[:fd] = x[:fd] * w + x[L:L + fd] * (1 - w); return y
@snd("hupe_s51", loop=True, lu=-14)
def _(i): return tonal_loop(circ(breaker_horn(355, 2.6, [(1420, .010, .8), (2150, .012, 1.), (2870, .012, 1.1), (3900, .010, .7), (5200, .008, .35)], 1), lambda f: hp(f, 260) * lp(f, 7500, 1)), 1.5, 355)
@snd("hupe_schwalbe", loop=True, lu=-14)
def _(i): return tonal_loop(circ(breaker_horn(298, 2.6, [(980, .012, .9), (1730, .012, 1.), (2380, .012, .9), (3250, .010, .5), (4500, .008, .25)], 2, .42), lambda f: hp(f, 210) * lp(f, 6200, 1)), 1.5, 298)
@snd("schalt_klack", 3, lu=-22)
def _(i): r = R("sk", i); y = Z(.22); m = [(610, .025, .8), (1240, .03, 1.), (2080, .028, .9), (3350, .022, .7), (5100, .015, .4)]; add(y, hit([(f * r.uniform(.97, 1.03), q, g) for f, q, g in m], .2, r, 2.2), 0., 1.); add(y, thump(.08, 260, 140, .012), .006, .8); add(y, hit([(f * 1.12, q, g) for f, q, g in m], .15, r, 2.6), .034 + r.uniform(0, .01), .55); return y
@snd("staender", 1, lu=-20)
def _(i):
    r = R("st"); y = Z(.9); t = tt(.22); sp = np.sin(2 * np.pi * np.cumsum(900 + 700 * t / .22) / SR) * ex(t, .08); add(y, sp, 0., .06); add(y, but(r.standard_normal(len(t)), (1500, 5000), "band", 1) * np.linspace(0, 1, len(t)) ** 2, 0., .12)
    add(y, hit([(480, .08, 1), (1130, .11, 1), (1840, .1, .8), (2950, .08, .6), (4600, .05, .4)], .5, r, 2.), .20, 1.); add(y, thump(.12, 200, 90, .02), .20, 1.); add(y, hit([(520, .06, 1), (1230, .07, .7), (3100, .05, .5)], .4, r, 2.), .29, .35); return y
@snd("kick", 3, lu=-17)
def _(i):
    """Kickstarter: Zahnsegment ratscht, zwei Verdichtungen schnaufen, Feder schlaegt zurueck"""
    r = R("kick", i); y = Z(.75); n = int(.34 * SR); x = np.zeros(n + 2000); t = 0.
    for k in range(26): p = (k / 26) ** .8 * .30; x[int(p * SR)] += .5 + .5 * r.random()
    q = modal(x, [(890, .02, .7), (1720, .022, 1.), (2650, .02, .9), (4100, .015, .6)]).astype(float); add(y, q / np.abs(q).max(), 0., .5)
    for q, g in ((.08, .7), (.185, 1.), (.27, .8)): b = tt(.09); puff = but(r.standard_normal(len(b)), (90, 1400), "band", 1) * np.sin(np.pi * b / .09) ** 2; add(y, puff, float(q), .8 * g); add(y, thump(.1, 95, 60, .03), float(q) + .02, 1.1 * g)
    add(y, hit([(430, .06, 1), (980, .08, .9), (1650, .07, .7), (2900, .05, .5)], .3, r, 1.6), .43 + r.uniform(-.02, .02), .55); add(y, thump(.1, 160, 80, .02), .44, .6); return np.tanh(y * 1.2)
@snd("abstellen", 1, lu=-22)
def _(i): r = R("ab"); y = Z(.6); add(y, hit([(1900, .015, 1), (3400, .012, .8)], .1, r, 4), 0., .5); add(y, thump(.3, 80, 38, .06, .05), .12, 1.); add(y, hit(frame(r, 1.2), .4, r, .8), .13, .3); return y
@snd("knall", 5, lu=-13)
def _(i):
    r = R("kn", i); y = Z(.8); n = int(.5 * SR); x = np.zeros(n); w = int(r.uniform(.00045, .0009) * SR); x[:w] = 1; x[w:2 * w] = -.85; k = int(.03 * SR); x[:k] += r.standard_normal(k) * ex(np.arange(k) / SR, .006) * .5
    pipe = [(f * r.uniform(.95, 1.05), q, g) for f, q, g in ((205, .045, 1.2), (395, .042, 1.1), (610, .035, 1.), (840, .032, .9), (1130, .028, .8), (1560, .024, .7), (2150, .018, .5), (3100, .012, .35))]
    q = modal(x, pipe).astype(float); add(y, q / np.abs(q).max(), 0., 1.); q = but(x, 9000); add(y, q / np.abs(q).max(), 0., .9); add(y, burst(.2, .022, r, 150, 4500), 0., .5); add(y, thump(.25, 150, 62, .045, .012), 0., 1.3)
    if i >= 3: add(y, y[:int(.3 * SR)].copy(), .055 + r.uniform(0, .03), .45)
    e = but(y, 1800); add(y, e[:-int(.1 * SR)].copy(), .085, .16); add(y, e[:-int(.2 * SR)].copy(), .17, .08); return np.tanh(y * 1.8)
@snd("nitro_start", 1, lu=-17)
def _(i): r = R("ns"); s = 1.; t = tt(s); y = svf(r.standard_normal(len(t)), 900 + 6500 * np.minimum(1, t / .10), 1.1, "bp") * (1 - np.exp(-t / .012)) * (ex(t, .5) * .7 + .3) * np.minimum(1, (s - t) / .15); z = Z(s); add(z, nz(y), 0., .5); add(z, hit([(1450, .03, 1), (2600, .03, 1), (4200, .02, .6)], .2, r, 3), 0., 1.); add(z, thump(.3, 140, 55, .07), .015, 1.6); return z
@snd("nitro_loop", loop=True, lu=-19)
def _(i): r = R("nl"); s = 2.5; return lnoise(s, r, lambda f: hp(f, 1600, 1) * lp(f, 9500, 1) * bell(f, 4200, 7, 1.2)) * lmod(s, r, 26, .12) + .35 * lnoise(s, r, lambda f: hp(f, 200, 1) * lp(f, 900, 1)) * lmod(s, r, 12, .2)
@snd("rakete_start", 1, lu=-13)
def _(i):
    r = R("rast"); s = 1.4; t = tt(s); y = Z(s); add(y, burst(.5, .06, r, 60, 7000), 0., 1.6); add(y, thump(.6, 120, 34, .16, .06), 0., 2.2); g = np.minimum(1, t / .25) * np.minimum(1, (s - t) / .3); add(y, svf(r.standard_normal(len(t)), 300 + 2600 * np.minimum(1, t / .3), .9, "lp") * g, 0., .7); return np.tanh(y * 1.4)
@snd("rakete_loop", loop=True, lu=-13)
def _(i):
    r = R("ral"); s = 4.; n = int(s * SR); low = lnoise(s, r, lambda f: hp(f, 28, 2) * lp(f, 160, 1)); cr = grains(n, 260, r, lambda q: burst(.012, .0018, q, 700, 8000), lambda q: q.pareto(1.9)); mid = lnoise(s, r, lambda f: hp(f, 200, 1) * lp(f, 1600, 1)) * np.clip(lmod(s, r, 32, .30), .1, 3)
    return np.tanh((low * lmod(s, r, 9, .2) + .75 * mid + .7 * nz(cr) + .22 * lnoise(s, r, lambda f: hp(f, 2500, 1) * lp(f, 9000, 1))) * .36)

# ------------------------------------------------------------------------------------------------ Werkstatt
@snd("ratsche", 2, lu=-20)
def _(i):
    r = R("rat", i); y = Z(1.25); m = [(2350, .016, 1), (3600, .014, .9), (5200, .010, .6), (1450, .02, .5)]
    for s0, d, k in ((0., .34, 13), (.62, .36, 14)):
        for j in range(k): u = j / k; add(y, hit([(f * r.uniform(.98, 1.02), q, g) for f, q, g in m], .08, r, 4, .5), float(s0 + d * (u ** 1.15)), r.uniform(.6, 1.))
    add(y, but(r.standard_normal(int(.2 * SR)), (300, 1800), "band", 1) * np.hanning(int(.2 * SR)), .38, .05); return y
@snd("schlagschrauber", 1, lu=-15)
def _(i):
    r = R("ss"); s = 1.55; n = int(s * SR); t = tt(s); y = np.zeros(n); up = np.clip(t / .16, 0, 1); f = 95 + 235 * up ** .7; f = np.where(t > .55, 210 + 25 * np.sin(2 * np.pi * 3 * t), f); ph = np.cumsum(f) / SR; mot = np.sin(2 * np.pi * ph * 2) + .6 * np.sin(2 * np.pi * ph * 6 + 1) + .4 * np.sin(2 * np.pi * ph * 11); air = but(r.standard_normal(n), (1400, 8500), "band", 1)
    g = np.minimum(1, t / .03) * np.where(t > 1.28, np.exp(-(t - 1.28) / .05), 1); y += (mot * .16 + air * .5) * g; k = .55
    while k < 1.28: add(y, hit([(640, .03, .8), (1480, .05, 1), (2560, .06, 1), (3920, .05, .8), (6100, .03, .5)], .16, r, 3), float(k), r.uniform(.8, 1.15)); k += .0465 * r.uniform(.97, 1.03)
    add(y, but(r.standard_normal(int(.18 * SR)), 2200, "high", 1) * ex(tt(.18), .05), 1.29, .5); return np.tanh(y)
@snd("teil_einbau", 3, lu=-18)
def _(i):
    r = R("te", i); y = Z(.85); m = [(330 * (1 + .2 * i), .06, .8), (780, .09, 1.), (1390, .1, .8), (2280, .08, .6), (3700, .06, .4)]; add(y, but(r.standard_normal(int(.14 * SR)), (900, 4200), "band", 1) * np.linspace(.2, 1, int(.14 * SR)) ** 2, 0., .16); add(y, hit(m, .6, r, 1.6), .15, 1.); add(y, thump(.15, 190, 80, .03), .15, 1.3); add(y, hit([(q * 1.31, t * .6, g) for q, t, g in m], .4, r, 3), .33, .5); add(y, hit([(2600, .02, 1), (4100, .015, .7)], .1, r, 5), .52, .5); return np.tanh(y)
@snd("spraydose", 1, lu=-20)
def _(i):
    r = R("sp"); s = 2.4; y = Z(s)
    for k in range(9): add(y, hit([(2100, .02, 1), (3350, .025, 1), (5150, .02, .6), (820, .02, .5)], .12, r, 4), .02 + k * .078 + r.uniform(-.008, .008), .55 + .3 * (k % 2))
    n = int(1.45 * SR); t = np.arange(n) / SR; h = but(r.standard_normal(n), (2600, 11000), "band", 1) * np.minimum(1, t / .018) * np.minimum(1, (1.45 - t) / .05) * (1 + .1 * np.sin(2 * np.pi * 2.1 * t)); add(y, h, .85, .75); return y
@snd("kasse", 1, lu=-19)
def _(i):
    r = R("ka"); y = Z(1.5); add(y, hit([(700, .03, 1), (1500, .03, .8), (2900, .02, .5)], .2, r, 2), 0., .5); add(y, hit([(540, .04, 1), (1180, .03, .6)], .2, r, 2), .07, .5)
    for at, g in ((.10, 1.), (.17, .8)): add(y, hit([(2637, .9, 1.), (2643, .8, .6), (5290, .5, .45), (7930, .3, .25), (10450, .15, .1)], 1.3, r, 5, .4), float(at), .5 * g)
    for k in range(6): f = r.uniform(4200, 7800); add(y, hit([(f, .09, 1), (f * 1.47, .07, .6), (f * 2.1, .04, .3)], .2, r, 6, .3), .30 + k * .055 + r.uniform(0, .02), .22)
    return y
@snd("geld_aus", 1, lu=-21)
def _(i):
    r = R("ga"); y = Z(.8)
    for k in range(5): f = r.uniform(3800, 7200); add(y, hit([(f, .08, 1), (f * 1.52, .06, .6)], .2, r, 6, .3), .02 + k * .06, .35)
    add(y, but(r.standard_normal(int(.16 * SR)), (1800, 7000), "band", 1) * np.hanning(int(.16 * SR)), .30, .25); add(y, thump(.12, 240, 130, .02), .42, .5); return y
@snd("tanken", loop=True, lu=-23)
def _(i): r = R("tank"); s = 3.; n = int(s * SR); t = tt(s); g = grains(n, 24, r, lambda q: np.sin(2 * np.pi * np.cumsum(q.uniform(260, 520) * (1 + tt(.09) * 7)) / SR) * np.hanning(int(.09 * SR))); return .7 * nz(g) + .7 * lnoise(s, r, lambda f: hp(f, 250, 1) * lp(f, 2300, 1)) * lmod(s, r, 10, .2) + .5 * sum(np.sin(2 * np.pi * 50 * h * t) / h for h in (1, 2, 4, 6))

# ------------------------------------------------------------------------------------------------ Autos
def auto(cyl, rpm, sec, seed, form, knock=0., uneven=.06, sharp=9., turbo=0., noise_=.25):
    """Viertakter: Zuendfolge gleichmaessig, jeder Zylinder etwas anders; Auspuffformanten + Ventiltrieb"""
    r = R("auto", seed); cyc = max(2, round(sec * rpm / 120)); sec = cyc * 120 / rpm; n = int(round(sec * SR)); cg = 1 + uneven * r.standard_normal(cyl); ct = .012 * r.standard_normal(cyl) / cyl; x = np.zeros(n); kn = np.zeros(n)
    for c in range(cyc):
        for z in range(cyl):
            p = (c + (z / cyl) + ct[z] + r.normal(0, .0012)) / cyc * n; a = cg[z] * (1 + .05 * r.standard_normal()); q = int(p) % n; x[q] += a * (1 - (p % 1)); x[(q + 1) % n] += a * (p % 1); kn[q] += a * r.uniform(.6, 1.3)
    f = np.fft.rfftfreq(n, 1 / SR); pulse = 1 / (1 + (f / (rpm / 60 * sharp)) ** 2); H = pulse * hp(f, 28, 1)
    for q, g, w in form: H = H * bell(f, q, g, w)
    e = np.fft.irfft(np.fft.rfft(x) * H, n); env = np.abs(np.fft.irfft(np.fft.rfft(x) * lp(f, rpm / 60 * cyl / 2 * 1.5, 1), n)); no = np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * hp(f, 300, 1) * lp(f, 3200, 1), n)
    y = nz(e) + noise_ * nz(no * (env / env.mean() + .5)); t = np.arange(n) / SR
    if knock: k = cres(kn, [(880, .012, .6), (1350, .014, .9), (1980, .014, 1.), (2870, .012, .9), (4100, .010, .6), (5600, .008, .3)]); y = y + knock * nz(k)
    v = np.zeros(n)
    for k in range(cyc * cyl * 2): v[int((k + r.normal(0, .04)) / (cyc * cyl * 2) * n) % n] += r.uniform(.5, 1)
    y = y + .10 * nz(cres(v, [(3300, .008, 1), (5200, .006, .8)]))
    if turbo: y = y + turbo * np.sin(2 * np.pi * round(2150 * sec) / sec * t) * (1 + .1 * np.sin(2 * np.pi * round(3 * sec) / sec * t))
    return y
@snd("auto_benzin", loop=True, lu=-20)
def _(i): return auto(4, 1800, 2.6, 1, [(75, 6, 1), (170, 5, 1), (420, 3, .9), (1100, -4, .7)], 0, .07, 7, 0, .22)
@snd("auto_diesel", loop=True, lu=-19)
def _(i): return auto(4, 1500, 2.6, 2, [(62, 6, 1), (150, 5, 1), (520, 3, .8)], .5, .10, 6, .03, .25)
@snd("auto_lkw", loop=True, lu=-17)
def _(i): return auto(6, 1100, 3.4, 3, [(48, 8, 1), (110, 7, 1), (260, 5, .9), (700, 3, .8)], .38, .08, 8, .05, .4)
@snd("auto_sport", loop=True, lu=-18)
def _(i): return auto(6, 2600, 2.4, 4, [(95, 7, 1), (230, 7, .9), (640, 5, .8), (1500, 3, .7)], 0, .05, 14, 0, .2)
@snd("auto_rollen", loop=True, lu=-20)
def _(i): r = R("aro"); s = 5.; return lnoise(s, r, lambda f: hp(f, 80, 1) * lp(f, 1400, 1) * bell(f, 820, 8, .8) * bell(f, 160, 4, 1)) * lmod(s, r, 6, .08) + .18 * lnoise(s, r, lambda f: hp(f, 2200, 1) * lp(f, 7000, 1))
def discs(fs_, sec, form):
    t = tt(sec); y = np.zeros(len(t))
    for f0 in fs_:
        f0 = round(f0 * sec) / sec
        for h in range(1, 34): f = f0 * h; y += np.sin(2 * np.pi * f * t + h * h * .37) / h ** .55 * sum(g * np.exp(-((np.log2(f / q)) / w) ** 2) for q, g, w in form)
    return y
@snd("auto_hupe", loop=True, lu=-14)
def _(i): return discs((421, 512), 1., [(1700, .8, .8), (2700, 1., .6), (500, .35, .8)])
@snd("auto_hupe_tief", loop=True, lu=-14)
def _(i): return discs((338, 402), 1., [(1300, .9, .8), (2300, .8, .6), (400, .45, .8)])
@snd("lkw_hupe", loop=True, lu=-13)
def _(i): return discs((178, 224, 281), 1., [(700, 1., 1.), (1500, .6, .7), (240, .7, .8)])
@snd("sirene", loop=True, lu=-14)
def _(i):
    """Martinshorn a1-d2 (440 / 585 Hz), vier Toene in 3 Sekunden wie DIN 14610. Pressluftfanfare: Zunge + Trichterformant, zwei Hoerner je Ton leicht verstimmt."""
    s = 3.; n = int(s * SR); y = np.zeros(n); t = np.arange(n) / SR
    for k in range(4):
        f0 = (440., 585.)[k % 2]; a = k * .75; e = a + .75; g = np.clip((t - a) / .022, 0, 1) * np.clip((e - t) / .03, 0, 1); g = g ** .8; fr = f0 * (1 - .018 * np.exp(-np.maximum(t - a, 0) / .02)); w = np.zeros(n)
        for det, gg in ((1., 1.), (1.0025, .7)):
            ph = np.cumsum(fr * det) / SR
            for h in range(1, 30): f = f0 * h; w += gg * np.sin(2 * np.pi * h * ph + h * h * .21) * (1 / h ** .75) * (1 + 1.8 * np.exp(-(np.log2(f / 1500) / .7) ** 2) + 1.1 * np.exp(-(np.log2(f / 3100) / .5) ** 2)) * (1 if f < 11000 else 0)
        y += w * g
    y = np.tanh(nz(y) * .9); r = R("sir"); return y + .015 * lnoise(s, r, lambda f: hp(f, 1000, 1) * lp(f, 6000, 1))
@snd("auto_tuer", 1, lu=-19)
def _(i): r = R("at"); y = Z(.7); add(y, thump(.3, 110, 58, .06, .02), 0., 1.8); add(y, burst(.15, .02, r, 120, 1800), 0., .9); add(y, hit([(240, .06, 1), (430, .05, .8), (1150, .03, .5), (2300, .03, .3)], .4, r, 1.4), .008, .6); add(y, hit([(1900, .02, 1), (3100, .015, .7)], .1, r, 4), .035, .3); return y
@snd("auto_bremsen", 1, lu=-17)
def _(i):
    s = 1.3; r = R("abr"); t = tt(s); f = 890 * (1 - .10 * t / s) * (1 + .012 * np.interp(t, np.linspace(0, s, 50), r.standard_normal(50))); ph = np.cumsum(f) / SR; y = sum(np.sin(2 * np.pi * h * ph) / h ** 1.1 for h in range(1, 10)) + .6 * sum(np.sin(2 * np.pi * h * ph * 1.31) / h ** 1.1 for h in range(1, 8)); y = np.tanh(y) + .35 * but(r.standard_normal(len(t)), (700, 5000), "band", 1); return y * np.minimum(1, t / .04) * np.minimum(1, (s - t) / .25) * np.interp(t, np.linspace(0, s, 40), .75 + .25 * r.random(40))
@snd("vorbei", 2, lu=-19)
def _(i): r = R("vb", i); s = 1.1; t = tt(s); u = (t - .42) / .16; g = 1 / (1 + u * u); y = svf(r.standard_normal(len(t)), 420 + 1900 * g, .8, "lp"); return nz(y) * g ** 1.3 * np.minimum(1, t / .05) * np.minimum(1, (s - t) / .2)
@snd("blitzer", 1, lu=-20)
def _(i): r = R("bl"); y = Z(.6); add(y, hit([(2300, .01, 1), (4100, .012, 1), (6900, .008, .6)], .1, r, 6), 0., .9); add(y, burst(.05, .006, r, 1500, 12000), .012, .8); add(y, hit([(1500, .015, 1), (3300, .012, .8)], .1, r, 4), .075, .5); t = tt(.42); add(y, np.sin(2 * np.pi * np.cumsum(5200 + 5200 * (1 - np.exp(-t / .22))) / SR) * np.minimum(1, t / .05) * np.minimum(1, (.42 - t) / .1), .1, .035); return y
@snd("foto", 1, lu=-22)
def _(i): r = R("fo"); y = Z(.3); add(y, hit([(1800, .012, 1), (3500, .012, .9), (5600, .008, .5)], .1, r, 5), 0., 1.); add(y, burst(.04, .006, r, 900, 7000), .002, .5); add(y, hit([(1500, .012, 1), (2900, .012, .9)], .1, r, 5), .065, .7); return y

# ------------------------------------------------------------------------------------------------ Oberflaeche (edel, dezent)
def ton(f, sec, tau, h=((1, 1.), (2, .18), (3, .05)), att=.004): t = tt(sec); return sum(g * np.sin(2 * np.pi * f * k * t) * ex(t, tau / (1 + .5 * (k - 1))) for k, g in h) * np.minimum(1, t / att)
def luft(y, wet=.22, sec=.5, seed=5):
    r = R("luft", seed); ir = np.stack([but(r.standard_normal(int(sec * SR)), (500, 7000), "band", 1) * ex(tt(sec), sec / 5) for _ in (0, 1)], 1); ir /= np.sqrt((ir ** 2).sum(0)); m = np.pad(y, (0, len(ir))) if y.ndim == 1 else np.pad(y.mean(1), (0, len(ir))); w = np.stack([signal.fftconvolve(m, ir[:, c])[:len(m)] for c in (0, 1)], 1); return m[:, None] * np.ones(2) + w * wet
@snd("ui_hover", 1, lu=-30, peak=.35)
def _(i): y = Z(.09); add(y, ton(1850, .08, .012, ((1, 1.), (2.76, .2))), 0., .5); add(y, burst(.02, .003, R("uh"), 3000, 11000), 0., .25); return luft(y, .12, .25)
@snd("ui_klick", 1, lu=-25, peak=.55)
def _(i): y = Z(.16); add(y, thump(.08, 420, 210, .014, .01), 0., .8); add(y, ton(1320, .12, .022, ((1, 1.), (2.76, .3), (5.4, .1)), .001), .001, .5); add(y, burst(.015, .002, R("uk"), 2500, 12000), 0., .5); return luft(y, .14, .3)
@snd("ui_zurueck", 1, lu=-26, peak=.5)
def _(i): y = Z(.22); add(y, ton(880, .15, .03, att=.002), 0., .7); add(y, ton(587.3, .2, .045, att=.002), .05, .8); add(y, thump(.06, 300, 160, .012), 0., .5); return luft(y, .16, .3)
@snd("ui_auf", 1, lu=-25, peak=.5)
def _(i): r = R("ua"); s = .5; t = tt(s); w = svf(r.standard_normal(len(t)), 600 * (12. ** (t / s)), 1.6, "bp") * np.sin(np.pi * np.minimum(1, t / .34)) ** 2 * (t < .34); y = nz(w) * .16; add(y, ton(587.3, .3, .07), .06, .3); add(y, ton(880, .3, .09), .12, .3); return luft(y, .28, .6)
@snd("ui_zu", 1, lu=-26, peak=.5)
def _(i): r = R("uz"); s = .42; t = tt(s); w = svf(r.standard_normal(len(t)), 6000 * (12. ** (-t / s)), 1.6, "bp") * np.sin(np.pi * np.minimum(1, t / .3)) ** 2 * (t < .3); y = nz(w) * .15; add(y, ton(880, .25, .06), .03, .25); add(y, ton(440, .3, .07), .10, .35); return luft(y, .25, .5)
@snd("ui_erfolg", 1, lu=-22, peak=.7)
def _(i):
    y = Z(1.3)
    for k, f in enumerate((587.33, 739.99, 880., 1174.66)): add(y, ton(f, 1., .22 + .06 * k, ((1, 1.), (2, .25), (3, .10), (4.2, .05))), k * .065, .55); add(y, ton(f * 2, .5, .08), k * .065, .10)
    add(y, thump(.2, 180, 73.4, .06), 0., .5); return luft(y, .35, 1.1)
@snd("ui_fehler", 1, lu=-23, peak=.6)
def _(i):
    y = Z(.45)
    for at in (0., .11): add(y, but(osc(155.6, int(.10 * SR), "saw") * .5 + osc(164.8, int(.10 * SR), "saw") * .5, 900) * np.minimum(1, tt(.10) / .003) * np.minimum(1, (.10 - tt(.10)) / .02), float(at), .8); add(y, thump(.08, 220, 110, .02), float(at), .6)
    return luft(y, .15, .3)
@snd("ui_info", 1, lu=-25, peak=.5)
def _(i): y = Z(.6); add(y, ton(987.77, .5, .10), 0., .5); add(y, ton(1318.5, .5, .13), .085, .5); return luft(y, .3, .8)
@snd("ui_warnung", 1, lu=-22, peak=.6)
def _(i): y = Z(.6); [add(y, ton(f, .3, .07, ((1, 1.), (2, .4), (3, .25), (5, .1))), a, .6) for f, a in ((698.5, 0.), (523.3, .12), (698.5, .24))]; return luft(y, .2, .5)
@snd("ui_level", 1, lu=-19, peak=.85)
def _(i):
    y = Z(2.4); r = R("ul"); seq = ((293.66, 0.), (440., .09), (587.33, .18), (739.99, .27), (880., .36), (1174.66, .45))
    for f, a in seq: add(y, ton(f, 1.4, .38, ((1, 1.), (2, .4), (3, .2), (4, .1), (5, .05))), a, .4)
    for f in (146.83, 220., 293.66, 369.99, 440.): t = tt(1.7); p = but(osc(f, len(t), "saw") + osc(f * 1.006, len(t), "saw"), 1600) * np.minimum(1, t / .05) * ex(t, .55); add(y, p, .46, .10)
    add(y, thump(.7, 120, 73.4, .22), .45, 1.2); add(y, nz(but(r.standard_normal(int(1.2 * SR)), 5000, "high", 1)) * ex(tt(1.2), .35), .45, .06); return luft(y, .4, 1.6)
@snd("stunt", 2, lu=-20, peak=.8)
def _(i): r = R("stu", i); s = .7; t = tt(s); w = svf(r.standard_normal(len(t)), 500 * (14. ** (t / .3)), 1.4, "bp") * np.clip(t / .3, 0, 1) ** 2 * (t < .3); y = nz(w) * .25; b = (587.33, 698.46)[i]; [add(y, ton(b * m, .45, .11, ((1, 1.), (2, .5), (3, .25), (4, .12))), .29 + .045 * k, .35) for k, m in enumerate((1, 1.5, 2))]; add(y, thump(.3, 200, 73, .08), .29, 1.); return luft(y, .3, .8)

# ------------------------------------------------------------------------------------------------ Menschen
VOW = {"a": ((730, 1.), (1090, .6), (2440, .25)), "o": ((500, 1.), (900, .6), (2400, .15)), "e": ((480, 1.), (1850, .5), (2500, .3)), "ae": ((660, 1.), (1700, .55), (2410, .3)), "u": ((320, 1.), (800, .35), (2300, .08))}
def voice(f, vow, sec, rng, breath=.12, k=1.):
    n = len(f); src = osc(f, n, "saw", rng.random()) ; src = but(src, 2500, "low", 1) + breath * rng.standard_normal(n); y = np.zeros(n)
    for q, g in VOW[vow]: y += svf(src, q * k, 7, "bp") * g * 2
    return y
@snd("menge", loop=True, lu=-25, imp=2)
def _(i):   # Stimmengewirr: viele Silben, keine Worte
    s = 8.; n = int(s * SR); r = R("menge"); y = np.zeros(n)
    for p in range(30):
        t = r.uniform(0, s); f0 = r.uniform(95, 150) if p % 2 else r.uniform(170, 250); k = 1. if p % 2 else 1.15; g = np.exp(r.normal(0, .5))
        for _k in range(int(r.integers(8, 20))):
            d = r.uniform(.09, .24); m = int(d * SR); f = f0 * (1 + r.uniform(-.12, .15)) * np.linspace(1, r.uniform(.85, 1.1), m); v = voice(f, list(VOW)[r.integers(5)], d, r, .2, k) * np.hanning(m) ** .6; q = int((t % s) * SR); e = q + m
            if e <= n: y[q:e] += v * g
            else: y[q:] += v[:n - q] * g; y[:e - n] += v[n - q:] * g
            t += d + r.exponential(.05) + (.35 if r.random() < .12 else 0)
    return circ(y, lambda f: hp(f, 140, 1) * lp(f, 3200, 1)) 
@snd("jubel", 2, lu=-19)
def _(i):
    s = 3.2; n = int(s * SR); r = R("jubel", i); y = np.zeros(n)
    for p in range(46):
        d = r.uniform(.6, 1.9); m = int(d * SR); a = r.uniform(0, .45) if p < 34 else r.uniform(.4, 1.3); f0 = r.uniform(210, 330) if p % 2 else r.uniform(330, 520); u = np.linspace(0, 1, m); f = f0 * (1 + .35 * np.sin(np.pi * np.minimum(1, u * 1.4)) + .015 * np.sin(2 * np.pi * r.uniform(4, 6) * u * d)); v = voice(f, ("a", "ae", "o")[r.integers(3)], d, r, .3, r.uniform(1., 1.2)); add(y, v * np.minimum(1, u / .08) * (1 - u) ** .7, float(a), np.exp(r.normal(0, .5)))
    clap = grains(n, 90, r, lambda q: burst(.03, .006, q, q.uniform(700, 1100), q.uniform(2200, 4200)), lambda q: q.uniform(.3, 1.), wrap=False); t = tt(s); y = nz(y) + .5 * nz(clap) * np.minimum(1, t / .5); w = 0
    for a in (.5, 1.15): d = .42; q = tt(d); wf = 2100 + 900 * np.sin(np.pi * q / d) ** 2; add(y, np.sin(2 * np.pi * np.cumsum(wf) / SR) * np.hanning(len(q)), float(a + .2 * i), .25)
    return luft(y * np.minimum(1, (s - t) / .9), .25, 1.2)

# ------------------------------------------------------------------------------------------------ Wetter
@snd("regen", loop=True, lu=-22)
def _(i):
    s = 6.; n = int(s * SR); ch = []
    for c in (0, 1): r = R("reg", c); d = grains(n, 700, r, lambda q: np.sin(2 * np.pi * q.uniform(1800, 7500) * tt(.006)) * ex(tt(.006), .0012), lambda q: q.pareto(2.2)); b = grains(n, 40, r, lambda q: burst(.02, .004, q, 500, 3000)); ch.append(lnoise(s, r, lambda f: hp(f, 500, 1) * lp(f, 8500, 1) * bell(f, 3000, 3, .6)) + .5 * nz(d) + .35 * nz(b) + .35 * lnoise(s, r, lambda f: hp(f, 90, 1) * lp(f, 450, 1)))
    return np.stack(ch, 1)
@snd("donner", 3, lu=-17)
def _(i):
    s = 7.; n = int(s * SR); r = R("don", i); t = tt(s); ch = []; near = i == 0; evs = [(r.uniform(0, .25) if k < 3 else r.gamma(1.6, .9), r.uniform(.3, 1.)) for k in range(24)]
    for c in (0, 1):
        y = np.zeros(n)
        for a, g in evs: a += r.uniform(0, .015); d = r.uniform(.15, .9); b = lnoise(d, r, lambda f: hp(f, 26, 1) * lp(f, r.uniform(70, 260) if not near or a > .5 else 900, 1)) * ex(tt(d), d / 4) * np.minimum(1, tt(d) / .012); add(y, b, float(a), g * np.exp(-a * .55))
        if near: add(y, burst(.6, .07, r, 200, 7000), .01, 2.4); add(y, burst(.4, .03, r, 900, 9000), .07, 1.6)
        y += .25 * lnoise(s, r, lambda f: hp(f, 25, 1) * lp(f, 90, 1)) * np.minimum(1, t / .4) * ex(t, 1.7); ch.append(np.tanh(y * .9) * np.minimum(1, (s - t) / 1.5))
    return np.stack(ch, 1)

# ------------------------------------------------------------------------------------------------ Umgebung
def pfiff(pts, sec, harm=((1, 1.), (2, .12), (3, .03)), trill=0., ttr=28., am=0.):
    """Vogelstimme: Frequenzkurve aus Stuetzpunkten (Zeit, Hz, Pegel)"""
    t = tt(sec); p = np.array(pts, float); f = np.exp(np.interp(t, p[:, 0], np.log(p[:, 1]))); g = np.interp(t, p[:, 0], p[:, 2]); k = int(.004 * SR); g = np.convolve(g, np.hanning(k) / np.hanning(k).sum(), "same")
    f = f * (1 + trill * np.sin(2 * np.pi * ttr * t)); ph = np.cumsum(f) / SR; return sum(a * np.sin(2 * np.pi * h * ph) for h, a in harm) * g * (1 - am * (.5 + .5 * np.sin(2 * np.pi * ttr * t)))
@snd("amsel", 5, lu=-24, peak=.6)
def _(i):   # floetende, tiefe Strophe (1,8-3 kHz) mit leisem hohem Zwitscher-Ende
    r = R("amsel", i); y = Z(3.2); t = .05; base = r.choice([1750, 1900, 2050, 2200]); sc = (1, 1.125, 1.25, 1.333, 1.5, 1.667)
    for k in range(int(r.integers(4, 7))):
        d = r.uniform(.13, .34); a, b, c = (base * sc[r.integers(6)] for _ in range(3)); add(y, pfiff([(0, a, 0), (.02, a * r.uniform(.94, 1.06), .9), (d * .45, b, 1.), (d * .8, c, .8), (d, c * r.uniform(.9, 1.1), 0)], d, trill=.02 if r.random() < .3 else 0), float(t), r.uniform(.6, 1.)); t += d + r.uniform(.02, .10)
    for k in range(int(r.integers(5, 10))): d = r.uniform(.025, .06); f = r.uniform(4200, 7800); add(y, pfiff([(0, f, 0), (d * .3, f * r.uniform(.8, 1.25), 1), (d, f * r.uniform(.7, 1.3), 0)], d), float(t), .22); t += d + r.uniform(.005, .03)
    return luft(y[:int(min(3.1, t + .1) * SR)], 0.16, 1.3)
@snd("spatz", 3, lu=-25, peak=.6)
def _(i):   # tschilp
    r = R("spatz", i); y = Z(2.2); t = .03
    for k in range(int(r.integers(4, 8))): d = r.uniform(.07, .13); f = r.uniform(3300, 4300); add(y, pfiff([(0, f * .8, 0), (d * .15, f * 1.35, 1.), (d * .45, f * .88, .8), (d * .7, f * 1.12, .7), (d, f * .75, 0)], d, ((1, 1.), (2, .35), (3, .12)), .05, 95), float(t), r.uniform(.5, 1.)); t += d + r.uniform(.09, .28)
    return luft(y, 0.11, .7)
@snd("meise", 2, lu=-25, peak=.6)
def _(i): y = Z(2.); a, b = ((3950, 5150), (5000, 3800))[i]; [add(y, pfiff([(0, f, 0), (.015, f, 1), (.10, f * .985, .9), (.13, f * .98, 0)], .13), .04 + k * .30 + q, .9) for k in range(5 + i) for f, q in ((b, 0.), (a, .145))]; return luft(y, 0.14, .9)
@snd("buchfink", 2, lu=-25, peak=.6)
def _(i):
    r = R("bf", i); y = Z(2.6); t = .04; f = 5600 - 300 * i
    for k in range(11): d = .085 - .004 * k; add(y, pfiff([(0, f * 1.15, 0), (d * .2, f * 1.2, 1), (d * .8, f * .8, .9), (d, f * .75, 0)], d), float(t), .5 + .05 * k); t += d + .035 - .001 * k; f *= .935 if k > 2 else .98
    for q in ((3000, 3600, 5200), (4400, 2600, 2300)): add(y, pfiff([(0, q[0], 0), (.02, q[1], 1), (.07, q[2], 1), (.11, q[2] * .9, 0)], .11), float(t), 1.); t += .12
    return luft(y, 0.14, 1.)
@snd("taube", 1, lu=-26, peak=.6)
def _(i): y = Z(3.4); r = R("tau"); [add(y, pfiff([(0, 395, 0), (.06, 455 if k == 1 else 430, 1), (d * .8, 425, .8), (d, 400, 0)], d, ((1, 1.), (2, .10), (3, .04)), .012, 22) + .02 * but(r.standard_normal(int(d * SR)), (300, 900), "band", 1) * np.hanning(int(d * SR)), a, g) for k, (a, d, g) in enumerate(((.05, .32, .7), (.48, .62, 1.), (1.2, .55, .9), (1.9, .30, .7), (2.32, .34, .7)))]; return luft(y, 0.14, 1.)
@snd("kraehe", 2, lu=-24, peak=.6)
def _(i):
    r = R("kr", i); y = Z(1.9)
    for k in range(3): d = r.uniform(.28, .36); m = int(d * SR); u = np.linspace(0, 1, m); f = 560 * (1 + .25 * np.sin(np.pi * u)) * (1 + .06 * np.interp(u, np.linspace(0, 1, 60), r.standard_normal(60))); s = osc(f, m, "saw") + .5 * r.standard_normal(m) * .5; v = sum(svf(s, q, 5, "bp") * g for q, g in ((1150, 1.), (1750, .9), (2900, .4))); add(y, v * np.sin(np.pi * u) ** .5, .04 + k * .52, 1. - .15 * k)
    return luft(y, 0.16, 1.4)
@snd("eule", 1, lu=-26, peak=.6)
def _(i): y = Z(4.2); h = ((1, 1.), (2, .08), (3, .03)); add(y, pfiff([(0, 760, 0), (.1, 860, 1), (.5, 830, .9), (.75, 740, 0)], .75, h), .05, .9); add(y, pfiff([(0, 780, 0), (.05, 800, .6), (.15, 780, 0)], .15, h), 1.65, .6); add(y, pfiff([(0, 780, 0), (.12, 850, 1), (.7, 840, 1), (1.25, 760, 0)], 1.25, h, .012, 14, .5), 2.0, 1.); return luft(y, 0.20, 1.8)
@snd("hund", 2, lu=-24, peak=.7)
def _(i):
    r = R("hu2", i); y = Z(2.); t = .03
    for k in range(4 - i): d = .19; m = int(d * SR); u = np.linspace(0, 1, m); f = (330 - 70 * i) * (1 + .5 * np.sin(np.pi * np.minimum(1, u * 1.6)) - .2 * u); s = osc(f, m, "saw") + .6 * r.standard_normal(m); v = sum(svf(s, q * (1 - .15 * i), 4, "bp") * g for q, g in ((650, 1.), (1150, .9), (2300, .5))); add(y, np.tanh(v * 1.5) * np.minimum(1, u / .04) * (1 - u) ** 1.3, float(t), r.uniform(.7, 1.)); t += r.uniform(.30, .52)
    return luft(but(y, 3800), 0.20, 1.4)
@snd("wind_baeume", loop=True, lu=-26)
def _(i):
    s = 11.; ch = []; r0 = R("wb"); g0 = np.clip(lmod(s, r0, .5, .38), .15, 3)
    for c in (0, 1): r = R("wb", c); g = g0 * np.clip(lmod(s, r, 2., .18), .2, 2); ch.append(lnoise(s, r, lambda f: hp(f, 1100, 1) * lp(f, 5200, 1)) * g ** 1.5 * np.clip(lmod(s, r, 20, .2), .2, 2) + .8 * lnoise(s, r, lambda f: hp(f, 90, 1) * lp(f, 520, 1)) * g)
    return np.stack(ch, 1)
@snd("wind_offen", loop=True, lu=-27)
def _(i):
    s = 9.; ch = []; r0 = R("wo"); g0 = np.clip(lmod(s, r0, .45, .35), .15, 3)
    for c in (0, 1): r = R("wo", c); n = int(s * SR); w = np.concatenate([r.standard_normal(n)] * 2).astype(np.float32); fc = np.tile(380 * g0 ** .8, 2); h = svf(w, fc, 2.2, "bp")[n:]; ch.append(nz(h) * g0 * .7 + lnoise(s, r, lambda f: hp(f, 40, 1) * lp(f, 300, 1)) * g0)
    return np.stack(ch, 1)
@snd("autobahn", loop=True, lu=-24)
def _(i):   # dichtes Rauschen aus vielen Vorbeifahrten, dumpf durch Entfernung
    s = 14.; n = int(s * SR); r = R("a8"); y = .8 * lnoise(s, r, lambda f: hp(f, 60, 1) * lp(f, 650, 1) * bell(f, 480, 5, .7))
    for k in range(30):
        m = int(r.uniform(2.5, 5.) * SR); u = np.linspace(-1, 1, m); g = 1 / (1 + (u * r.uniform(3, 6)) ** 2) * np.hanning(m) ** .3; lkw = r.random() < .25; v = lnoise(m / SR + 1e-6, r, (lambda f: hp(f, 60, 1) * lp(f, 320, 1)) if lkw else (lambda f: hp(f, 250, 1) * lp(f, 1100, 1)))[:m] * g * r.uniform(.4, 1.2) * (1.4 if lkw else 1); q = r.integers(0, n); m = len(v); idx = (q + np.arange(m)) % n; y[idx] += v
    return y
@snd("grillen", loop=True, lu=-29)
def _(i):
    s = 6.; n = int(s * SR); ch = [np.zeros(n), np.zeros(n)]; r = R("gr")
    for k in range(9):
        f = r.uniform(4100, 5000); rate = round(r.uniform(2.1, 3.0) * s) / s; pan = r.random(); g = np.exp(r.normal(-.3, .6)); t = np.arange(n) / SR; ph = (t * rate + r.random()) % 1; pu = np.zeros(n)
        for q in range(3): c = .10 + q * .13; pu += np.exp(-((ph - c) / .035) ** 2)
        v = np.sin(2 * np.pi * round(f * s) / s * t) * pu * g; ch[0] += v * np.cos(pan * 1.57); ch[1] += v * np.sin(pan * 1.57)
    return np.stack(ch, 1)
@snd("brunnen", loop=True, lu=-23)
def _(i):   # Blasenklang: jede Blase ein kurzer, ansteigender Sinus (Minnaert)
    s = 5.; n = int(s * SR); r = R("br"); bub = lambda q: (lambda f, d: np.sin(2 * np.pi * np.cumsum(f * (1 + tt(d) / d * q.uniform(.05, .5))) / SR) * ex(tt(d), d / 4) * np.minimum(1, tt(d) / .001))(np.exp(q.uniform(np.log(380), np.log(3600))), q.uniform(.01, .06))
    return nz(grains(n, 210, r, bub, lambda q: q.pareto(2.5) + .05)) + .28 * lnoise(s, r, lambda f: hp(f, 700, 1) * lp(f, 6000, 1)) * lmod(s, r, 9, .2)
@snd("bach", loop=True, lu=-25)
def _(i): s = 6.; n = int(s * SR); r = R("bach"); bub = lambda q: (lambda f, d: np.sin(2 * np.pi * np.cumsum(f * (1 + tt(d) / d * q.uniform(-.1, .3))) / SR) * np.hanning(int(d * SR)))(np.exp(q.uniform(np.log(260), np.log(1700))), q.uniform(.02, .09)); return nz(grains(n, 130, r, bub)) + .5 * lnoise(s, r, lambda f: hp(f, 300, 1) * lp(f, 2600, 1)) * lmod(s, r, 5, .2)
def glocke(f, sec, r, strike=1.):
    """Kirchenglocke, f = Nominal/2 (Schlagton). Unterton, Prime, Mollterz, Quinte, Oktave ... jeweils mit Schwebung"""
    P = [(.5, 1.0, 1.), (1., .62, .85), (1.19, .55, 1.), (1.5, .30, .35), (2., .42, 1.1), (2.51, .22, .5), (2.66, .20, .45), (3.01, .20, .7), (4.17, .12, .5), (5.43, .08, .35), (6.8, .05, .22), (8.3, .035, .14)]
    m = [];
    for q, t, g in P: d = r.uniform(.25, .9) / f / q * .5; m += [(f * q * (1 - d * .5), t * sec, g * .6), (f * q * (1 + d * .5), t * sec * .93, g * .4)]
    n = int(sec * SR); x = np.zeros(n); w = int(.0011 * SR); x[:w] = np.hanning(w) * .2; k = int(.02 * SR); y = modal(x, m).astype(float); c = but(r.standard_normal(k), (900, 6000), "band", 1) * ex(tt(k / SR), .004); y = nz(y) * .2; y[:k] += c * .12 * strike; return y * np.minimum(1, (sec - tt(sec)[:n]) / 1.)
@snd("glocke_stunde", 1, lu=-20)
def _(i): return luft(glocke(233.1, 8.5, R("gst")), .30, 2.2)       # b0
@snd("glocke_viertel1", 1, lu=-21)
def _(i): return luft(glocke(415.3, 5., R("gv1")), .30, 2.)        # gis1
@snd("glocke_viertel2", 1, lu=-21)
def _(i): return luft(glocke(349.2, 5.5, R("gv2")), .30, 2.)       # f1
@snd("glocke_gross", 1, lu=-18)
def _(i): return luft(glocke(174.6, 10., R("ggr"), .8), .32, 2.6)   # f0, Gelaeut

def finish(x, d):
    x = np.asarray(x, float); x = x - x.mean(0); fs = d["fs"]
    if d["loop"]: g = db(d["lu"] - lufs(np.concatenate([x] * (1 + int(1.5 * fs / len(x)))), fs)); y = x * g
    else:
        k = int(.0008 * fs); x = x.copy(); f = int(.012 * fs); w = np.linspace(1, 0, f); x[-f:] *= w if x.ndim == 1 else w[:, None]
        g = db(d["lu"] - lufs(np.concatenate([x, np.zeros((max(0, int(.4 * fs) - len(x)),) + x.shape[1:])]), fs)); y = x * g
    p = np.abs(y).max()
    if p > d["peak"]:                                            # Spitzen weich fassen statt alles leiser machen
        c = d["peak"]; y = np.where(np.abs(y) < c * .6, y, np.sign(y) * (c * .6 + c * .4 * np.tanh((np.abs(y) - c * .6) / (c * .4))))
    return y
def one(name):
    d = SFX[name]; out = []
    for i in range(d["n"]):
        y = np.asarray(d["fn"](i), float); y = finish(y.mean(1) if name in VOGEL and y.ndim == 2 else y, d); fn = name + ("_%d" % (i + 1) if d["n"] > 1 else "") + ".wav"; sub = "umgebung" if name in AMB else "fx"
        if name in OGG: fn = fn[:-3] + "ogg"; write_ogg(os.path.join(OUT, sub, fn), y if y.ndim == 2 else y[:, None], d["fs"], 4 if name != "menge" else 3, d["loop"])
        else: write_wav(os.path.join(OUT, sub, fn), y, d["fs"], d["loop"], d["imp"])
        out.append((fn, len(y) / d["fs"], float(np.abs(y).max()), lufs(y, d["fs"])))
    return name, out
AMB = {"amsel", "spatz", "meise", "buchfink", "taube", "kraehe", "eule", "hund", "wind_baeume", "wind_offen", "autobahn", "grillen", "brunnen", "bach", "glocke_stunde", "glocke_viertel1", "glocke_viertel2", "glocke_gross", "regen", "donner"}
VOGEL = {"amsel", "spatz", "meise", "buchfink", "taube", "kraehe", "eule", "hund", "glocke_stunde", "glocke_viertel1", "glocke_viertel2", "glocke_gross"}
OGG = VOGEL | {"wind_baeume", "wind_offen", "autobahn", "regen", "donner", "menge", "grillen", "jubel", "bach", "brunnen", "glocke_stunde", "glocke_viertel1", "glocke_viertel2", "glocke_gross", "eule", "taube"}
def build(only=None, procs=3):
    from multiprocessing import Pool
    names = [n for n in SFX if not only or n in only]
    if only and set(only) - set(names): print("unbekannt:", set(only) - set(names))
    with Pool(procs) as p:
        for name, o in p.imap_unordered(one, names): print("  %-18s" % name, " ".join("%.2fs/%.2f/%.0fLU" % a[1:] for a in o), flush=True)
import synth_audio_sfx2                                     # zweiter Teil: haengt seine Klaenge an SFX an
