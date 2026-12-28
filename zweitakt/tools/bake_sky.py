#!/usr/bin/env python3
"""HIMMEL: Streuungstabellen der Atmosphaere, Wolkenrauschen, Mond, Farb-LUTs -> game/baked/himmel_*.bin (+ himmel.json).
Reine Eigenrechnung (numpy/scipy), keine Fremddaten. Aufruf: python3 tools/bake_sky.py   (~2 min), python3 tools/bake_sky.py lut   (nur die Farben, 1 s)
Verfahren: Einfach- und Mehrfachstreuung nach Bruneton/Hillaire (Rayleigh, Mie, Ozon), Sonnenbestrahlung = 1.
"""
import json, os, sys, time
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter, distance_transform_edt
from scipy.spatial import cKDTree
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "baked"); os.makedirs(OUT, exist_ok=True)
META = {}
def save(name, a, fmt, mips=False):
    if mips:                                        # 3D-Verkleinerungen (Mittel aus 2x2x2) hintereinander anhaengen
        ziel = os.path.join(OUT, "himmel_%s.bin" % name)
        with open(ziel + ".neu", "wb") as f:                  # erst daneben, dann umbenennen: Arbeitskopien teilen sich die Dateien
            b = a.astype(np.float32)
            while True:
                f.write((b + .5).astype(np.uint8).tobytes())
                if b.shape[0] == 1: break
                b = b.reshape(b.shape[0] // 2, 2, b.shape[1] // 2, 2, b.shape[2] // 2, 2, -1).mean((1, 3, 5))
        os.replace(ziel + ".neu", ziel); print("  himmel_%s.bin" % name, a.shape, "mit Verkleinerungen"); return
    ziel = os.path.join(OUT, "himmel_%s.bin" % name); a.tofile(ziel + ".neu"); os.replace(ziel + ".neu", ziel); META[name] = dict(size=list(a.shape[:-1][::-1]), ch=int(a.shape[-1]), fmt=fmt); print("  himmel_%s.bin" % name, a.shape, a.dtype, "%.0f KB" % (a.nbytes / 1024))

# ------------------------------------------------------------------ Farb-LUTs 24^3 (Eingang/Ausgang sRGB nach AgX)
# sh = Toenung der Schatten, hi = Toenung der Lichter. Am Tag kuehler Schatten gegen warme Sonne (nur ein Hauch: grauer Asphalt darf nicht blau werden), lift 0 = Schwarz bleibt schwarz (sonst liegt ein grauer Schleier ueber allem)
def lut(sat, con, piv, sh, hi, gam=1.0, lift=0.0, vib=0.0, gruen=0.0):
    n = 24; g = np.linspace(0, 1, n); b_, g_, r_ = np.meshgrid(g, g, g, indexing="ij"); c = np.stack([r_, g_, b_], -1); L = (c * [.2126, .7152, .0722]).sum(-1, keepdims=True)
    mx = c.max(-1, keepdims=True); mn = c.min(-1, keepdims=True); s0 = (mx - mn) / (mx + 1e-4); hue_g = np.clip((c[..., 1:2] - np.maximum(c[..., 0:1], c[..., 2:3])) / (mx - mn + 1e-4), 0, 1)
    c = L + (c - L) * (sat + vib * (1 - s0)) * (1 - gruen * hue_g * s0)                                        # kuenstliches Gruen daempfen
    c = np.clip(c, 1e-5, None) ** gam; t = c / piv; c = np.where(c < piv, piv * t ** con, 1 - (1 - piv) * ((1 - c).clip(0) / (1 - piv)) ** con)
    L = (c * [.2126, .7152, .0722]).sum(-1, keepdims=True).clip(0, 1); ws = (1 - L) ** 2.2 * (L * 6).clip(0, 1); wh = L ** 1.6 * ((1 - L) * 5).clip(0, 1)
    c = c * (1 + ws * (np.array(sh) - 1) + wh * (np.array(hi) - 1)); c = lift + c * (1 - lift); return np.clip(c, 0, 1)
L_ = dict(tag=lut(1.17, 1.16, .43, (.98, .995, 1.03), (1.040, 1.005, .945), 1.0, .0, .13, .22), gold=lut(1.13, 1.11, .40, (.97, 1.005, 1.045), (1.07, 1.0, .91), 1.0, .001, .08, .22), nacht=lut(1.05, 1.08, .34, (.84, .97, 1.18), (1.04, 1.0, .95), .96, .003, .05, .10), nass=lut(.98, 1.08, .41, (.985, 1.0, 1.02), (1.0, 1.0, 1.0), 1.0, .001, .08, .24))
save("lut", (np.stack([L_[k] for k in ("tag", "gold", "nacht", "nass")]) * 255 + .5).astype(np.uint8), "rgb8")
if "lut" in sys.argv[1:]: sys.exit(0)

# ------------------------------------------------------------------ Atmosphaere (km)
RG, RT = 6371.0, 6471.0; H0 = 0.5; CLOUD_H = 2.0
BR = np.array([5.802, 13.558, 33.1]) * 1e-3; DUNST = 1.7
BMS = 3.996e-3 * DUNST; BME = 4.440e-3 * DUNST; BO = np.array([0.650, 1.881, 0.085]) * 1e-3
def dens(h):
    h = np.maximum(h, 0.0); return np.exp(-h / 8.0), np.exp(-h / 1.2), np.maximum(0.0, 1.0 - np.abs(h - 25.0) / 15.0)
def ext(h):
    r, m, o = dens(h); return r[..., None] * BR + (m * BME)[..., None] + o[..., None] * BO
def dist_top(r, mu): return -r * mu + np.sqrt(np.maximum(0.0, r * r * (mu * mu - 1.0) + RT * RT))
def dist_gnd(r, mu):
    d = r * r * (mu * mu - 1.0) + RG * RG; return np.where((d >= 0) & (mu < 0), -r * mu - np.sqrt(np.maximum(d, 0.0)), -1.0)
NMU, NR_ = 512, 96
def tl_mu(u): return np.sign(u * 2 - 1) * (u * 2 - 1) ** 2             # um den Horizont fein
def tl_u(mu): return .5 + .5 * np.sign(mu) * np.sqrt(np.abs(mu))
def tl_h(v): return (RT - RG) * v * v
def make_T():
    u = np.linspace(0, 1, NMU); v = np.linspace(0, 1, NR_); mu = tl_mu(u)[None, :]; r = RG + tl_h(v)[:, None] + 1e-3; D = dist_top(r, mu); n = 200; od = 0.0
    for i in range(n):
        t = D * (i + .5) / n; h = np.sqrt(r * r + t * t + 2 * r * t * mu) - RG; od = od + ext(h) * (D / n)[..., None]
    return np.exp(-od) * (dist_gnd(r, mu) < 0)[..., None]
T_ = make_T()
def T(h, mu):
    c = np.stack([np.sqrt(np.clip(h / (RT - RG), 0, 1)) * (NR_ - 1), tl_u(np.clip(mu, -1, 1)) * (NMU - 1)]); return np.stack([map_coordinates(T_[..., k], c, order=1, mode="nearest") for k in range(3)], -1)
# Mehrfachstreuung (Hillaire 2020)
NM = 32
def make_MS():
    mus = np.linspace(-1, 1, NM); hs = (RT - RG) * np.linspace(0, 1, NM) ** 2; out = np.zeros((NM, NM, 3)); k = np.arange(64) + .5; ct = 1 - 2 * k / 64; ph = np.pi * (1 + 5 ** .5) * k; dirs = np.stack([np.sin(np.arccos(ct)) * np.cos(ph), ct, np.sin(np.arccos(ct)) * np.sin(ph)], -1)
    for i, h in enumerate(hs):
        r = RG + h + 1e-3; muv = dirs[:, 1]; dg = dist_gnd(r, muv); D = np.where(dg > 0, dg, dist_top(np.full_like(muv, r), muv))
        for j, ms in enumerate(mus):
            sd = np.array([np.sqrt(1 - ms * ms), ms, 0]); L = np.zeros((64, 3)); F = np.zeros((64, 3)); tr = np.ones((64, 3)); n = 24
            for s in range(n):
                t = D * (s + .5) / n; dt = D / n; P = np.array([0, r, 0]) + dirs * t[:, None]; R = np.linalg.norm(P, axis=1); hh = R - RG; mu = (P @ sd) / R; e = ext(hh); a, m, _ = dens(hh); sc = a[:, None] * BR + (m * BMS)[:, None]; st = np.exp(-e * dt[:, None])
                L += tr * (sc * T(hh, mu) / (4 * np.pi)) * (1 - st) / e; F += tr * sc * (1 - st) / e; tr *= st
            G = dg > 0; L += G[:, None] * tr * .3 / np.pi * T(np.full(64, 1e-3), np.full(64, ms)) * max(ms, 0)
            out[i, j] = L.mean(0) / (1 - F.mean(0))
    return out
MS_ = make_MS()
def MS(h, mu):
    c = np.stack([np.sqrt(np.clip(h / (RT - RG), 0, 1)) * (NM - 1), (np.clip(mu, -1, 1) * .5 + .5) * (NM - 1)]); return np.stack([map_coordinates(MS_[..., k], c, order=1, mode="nearest") for k in range(3)], -1)
NP, NV, NS = 32, 80, 56; EMIN = 14.0; KS = np.sqrt(EMIN / 90.0)
def sky():
    phi = np.linspace(0, 1, NP) ** 1.6 * np.pi; el = np.linspace(0, 1, NV) ** 2 * np.pi / 2; q = np.linspace(0, 1, NS) * (1 + KS) - KS; se = np.sign(q) * q * q * np.pi / 2
    SE, EL, PH = np.meshgrid(se, el, phi, indexing="ij"); r = RG + H0; mu = np.sin(EL); D = dist_top(r, mu); cosg = np.sin(EL) * np.sin(SE) + np.cos(EL) * np.cos(SE) * np.cos(PH)
    d = np.stack([np.cos(EL) * np.cos(PH), np.sin(EL), np.cos(EL) * np.sin(PH)], -1); sd = np.stack([np.cos(SE), np.sin(SE), 0 * SE], -1); A = np.zeros(SE.shape + (3,)); B = np.zeros_like(A); tr = np.ones_like(A); pr = 3 / (16 * np.pi) * (1 + cosg ** 2); n = 56; last = 0.0
    for i in range(n):
        t1 = D * ((i + 1) / n) ** 2; t = (last + t1) * .5; dt = t1 - last; last = t1; P = d * t[..., None]; P[..., 1] += r; R = np.linalg.norm(P, axis=-1); h = R - RG; ms = (P * sd).sum(-1) / R; e = ext(h); a, m, _ = dens(h); Ts = T(h, ms); st = np.exp(-e * dt[..., None]); w = tr * (1 - st) / np.maximum(e, 1e-9)
        A += w * (a[..., None] * BR * Ts * pr[..., None] + (a[..., None] * BR + (m * BMS)[..., None]) * MS(h, ms)); B += w * (m * BMS)[..., None] * Ts; tr *= st
    return A, B
A, B = sky(); one = np.ones(A.shape[:-1] + (1,))
save("streuung", np.concatenate([A, one], -1).astype(np.float16), "rgbah"); save("mie", np.concatenate([B, one], -1).astype(np.float16), "rgbah")
q = np.linspace(0, 1, 256) * (1 + KS) - KS; se = np.sign(q) * q * q * np.pi / 2
Tg = T(np.full(256, .45), np.sin(se)); Tc = T(np.full(256, CLOUD_H), np.sin(se)); amb = np.interp(np.arange(256) / 255, np.linspace(0, 1, NS), np.zeros(NS))
el = np.linspace(0, 1, NV) ** 2 * np.pi / 2; w = np.cos(el) * np.gradient(el); wp = np.gradient(np.linspace(0, 1, NP) ** 1.6 * np.pi)
irr = ((A + B * .08) * (np.sin(el) * w)[None, :, None, None] * wp[None, None, :, None]).sum((1, 2)) * 2; avg = np.stack([np.interp(np.arange(256) / 255, np.linspace(0, 1, NS), irr[:, k]) for k in range(3)], -1) / np.pi
save("sonne", np.stack([np.concatenate([Tg, np.zeros((256, 1))], -1), np.concatenate([Tc, np.zeros((256, 1))], -1), np.concatenate([avg, np.zeros((256, 1))], -1)]).astype(np.float32), "rgbaf")
for e in (-12, -6, -3, 0, 3, 8, 20, 45, 60): i = int((np.sign(e) * np.sqrt(abs(e) / 90) + KS) / (1 + KS) * 255); print("  Sonne %4d Grad: direkt %s  Himmel %s" % (e, np.round(Tg[i], 4), np.round(avg[i] * 1000, 3)))

# ------------------------------------------------------------------ Wolkenrauschen (kachelbar)
rng = np.random.default_rng(71296)
def field(n, dim, beta, lo=1.0, hi=1e9):
    k = np.fft.fftfreq(n) * n; g = np.meshgrid(*[k] * dim, indexing="ij"); r = np.sqrt(sum(x * x for x in g)); r[(0,) * dim] = 1; a = np.where((r >= lo) & (r <= hi), r ** (-beta), 0); a[(0,) * dim] = 0
    f = np.fft.ifftn(np.fft.fftn(rng.standard_normal((n,) * dim)) * a).real; return f / f.std()
def rank(f): o = np.empty(f.size); o[np.argsort(f, axis=None)] = np.linspace(0, 1, f.size); return o.reshape(f.shape)
def worley(n, dim, pts):
    p = rng.random((pts, dim)); g = np.stack(np.meshgrid(*[(np.arange(n) + .5) / n] * dim, indexing="ij"), -1).reshape(-1, dim); d = cKDTree(p, boxsize=1.0).query(g, k=1, workers=2)[0] * pts ** (1 / dim); return np.clip(1 - d.reshape((n,) * dim) / 1.05, 0, 1)
# wolken: r grosse Koerperform, g Blumenkohl in fuenf Groessen (Kachel 5,2 km, ein Punkt 40 m). wolken_fein: kleine Knospen (Kachel 0,92 km und nochmal 0,31 km)
def breit(f, k=2.1): return np.clip(.5 + (f - f.mean()) / (2 * k * f.std()), 0, 1)
def knospen(n, erst, stufen, abfall):                # Summe runder Beulen; jede Stufe wird von einer groben Karte verstaerkt oder beruhigt, damit nicht alle Klumpen gleich gross wirken
    o = np.zeros((n,) * 3); a = 1.0; z = float(erst)
    for i in range(stufen):
        w = np.sqrt(1 - (1 - worley(n, 3, int(z ** 3))) ** 2); g = np.clip(.62 + .40 * field(n, 3, 2.0, 1, 4), .20, 1.1); o += a * (w - w.mean()) / w.std() * (g if i else 1.0); a *= abfall; z *= 1.9
    return o
n = 128; body = breit(field(n, 3, 2.2, 2, 14) * .6 + knospen(n, 4, 3, .62) * .8, 1.9); blum = breit(knospen(n, 9, 3, .72))
save("wolken", (np.stack([body, blum], -1) * 255).astype(np.uint8), "rg8", True); save("wolken_fein", (breit(knospen(64, 5, 3, .70))[..., None] * 255).astype(np.uint8), "r8", True)
rng = np.random.default_rng(71296)                      # eigener Zufall: die Karte bleibt gleich, wenn sich oben etwas aendert
# wetter: r = ab welcher Bedeckung hier eine Wolke steht (1 - r) und wie weit innen man ist, g Hoehe der Wolke, b Schleierwolken. Kachel 36 km, ein Punkt 35 m.
#   r .67..1  Schoenwetterhaufen (Halbmesser 0,12 bis 0,6 km, jeder ein Buendel aus Kuppeln, in Gruppen und Strassen, dazwischen weite Luecken)
#   r .32..  Saum dieser Haufen + groessere Haufen bis 1,2 km: kommen bei "wolkig" dazu.   r 0...3  Rest: schliesst sich bei Regen
def haufen(n, km=36.0):
    G = n / km; grp = rank(field(n, 2, 2.2, 3, 14)); wx, wy = field(n, 2, 1.9, 12, 260) * .030 * G, field(n, 2, 1.9, 12, 260) * .030 * G
    def lage(zahl, klein, gross, steil, ab, hoch):
        o = np.full((n, n), -1.0); hh = np.zeros((n, n)); gw = np.zeros((n, n))
        def kuppel(x, y, r, s, H, st, an):
            R = r * G; m = int(R * 1.5) + 3; ix = np.arange(int(x) - m, int(x) + m + 1); iy = np.arange(int(y) - m, int(y) + m + 1); k = np.ix_(iy % n, ix % n)
            X, Y = np.meshgrid(ix - x, iy - y); X = X + wx[k]; Y = Y + wy[k]; u = X * np.cos(an) + Y * np.sin(an); v = (Y * np.cos(an) - X * np.sin(an)) / st; q = (u * u + v * v) / (R * R)
            b = s * (1.0 - q); a = o[k]; d = np.clip(.5 + (b - a) / .20, 0, 1); o[k] = a * (1 - d) + b * d + .05 * d * (1 - d); g = np.exp(-2.0 * q); hh[k] += g * H; gw[k] += g      # weich vereinigt
        for _ in range(zahl):
            x, y = rng.random(2) * n
            if rng.random() > .05 + 1.2 * grp[int(y), int(x)] ** ab: continue
            R = klein + (gross - klein) * rng.random() ** steil; rel = R / gross; an = .35 + rng.normal(0, .45); st = rng.uniform(.5, .85); H = hoch(R) * rng.uniform(.75, 1.2); stark = (.62 + .38 * rel ** .5) * rng.uniform(.85, 1.0)
            kuppel(x, y, R * .90, stark * .60, H * .8, st, an)
            for _ in range(int(3 + 11 * rel)):
                a = rng.uniform(0, 2 * np.pi); l = np.sqrt(rng.random()) * .9; px, py = R * l * np.cos(a), R * l * np.sin(a) * st; kuppel(x + (px * np.cos(an) - py * np.sin(an)) * G, y + (px * np.sin(an) + py * np.cos(an)) * G, max(R * rng.uniform(.26, .50) * (1.15 - .5 * l), .06), stark * (1.0 - .45 * l) * rng.uniform(.75, 1.0), H * (1.15 - .6 * l) * rng.uniform(.8, 1.2), rng.uniform(.75, 1.0), rng.uniform(0, 3.1))
        return np.clip(o, 0, 1), hh, gw
    A, h1, g1 = lage(1900, .14, .60, 1.7, 2.0, lambda R: .13 + .50 * (R / .6) ** .85); B, h2, g2 = lage(620, .35, 1.20, 1.4, 1.0, lambda R: .45 + .45 * (R / 1.2) ** .7)
    fein = field(n, 2, 1.7, 14, 420); p = n // 4; weit = distance_transform_edt(np.pad(A <= .0, p, mode="wrap"))[p:-p, p:-p] / G; saum = .67 - weit * 1.32 + fein * .075 * np.clip(weit / .10, 0, 1)
    r = np.maximum(np.where(A > 0, .67 + .33 * A, saum), np.where(B > 0, .32 + .26 * B, 0)); rest = .30 * rank(field(n, 2, 1.7, 4, 200)); r = np.maximum(r, rest); H = (h1 * 3 + h2 + .55 * .05) / (g1 * 3 + g2 + .05)
    return np.clip(r, 0, 1), np.clip(gaussian_filter(H, 1.5, mode="wrap"), .10, 1)
WN = 1024; c, hgt = haufen(WN); sx = field(WN, 2, 2.3, 2, 28)
yy, xx = np.meshgrid(np.arange(WN), np.arange(WN), indexing="ij"); ci = rank(map_coordinates(field(WN, 2, 1.45, 3, 260), [yy + 13 * sx, xx * .28 % WN + 12 * field(WN, 2, 2.1, 2, 30)], order=1, mode="wrap")); sm = np.minimum(np.arange(WN), WN - 1 - np.arange(WN)) / 96.0; ci = ci * np.clip(sm, 0, 1)[None] + np.roll(ci, WN // 2, 1) * (1 - np.clip(sm, 0, 1)[None])   # Naht wegblenden
st = rank(field(WN, 2, 1.75, 2, 200))                # a: allgemeines Wolkenrauschen fuer Schleier, Regendecke, Milchstrasse
save("wetter", (np.stack([c, hgt, ci, st], -1) * 255).astype(np.uint8), "rgba8")

# ------------------------------------------------------------------ Mond (Maria + Krater), Scheibe 256
rng = np.random.default_rng(12); N = 256; y, x = np.mgrid[-1:1:N * 1j, -1:1:N * 1j]; rr = x * x + y * y; z = np.sqrt(np.clip(1 - rr, 0, 1)); f = field(128, 3, 2.0, 1, 30); smp = lambda s, o: map_coordinates(f, [((x * s + o) * 64) % 128, ((y * s + o * 2) * 64) % 128, ((z * s) * 64) % 128], order=1, mode="wrap")
maria = 1 / (1 + np.exp(-(smp(.55, .31) * 1.2 + smp(1.3, .7) * .35 + .5 * np.exp(-((x + .3) ** 2 + (y + .25) ** 2) * 3) - .35) * 3.2)); alb = .92 - .46 * maria + smp(3.1, .2) * .035; hm = smp(4.0, .4) * .010
for i in range(340):
    a = rng.uniform(0, 2 * np.pi); rad = np.sqrt(rng.random()) * .97; cx, cy = rad * np.cos(a), rad * np.sin(a); cz = np.sqrt(max(1 - cx * cx - cy * cy, 0)); s = .012 + .075 * rng.random() ** 5; dd = np.sqrt((x - cx) ** 2 + (y - cy) ** 2 + (z - cz) ** 2) / s; hm += s * .20 * (np.exp(-((dd - 1) / .28) ** 2) - .9 * (dd < 1) * (1 - dd ** 2)); alb += .05 * np.exp(-dd * .8) * rng.random()
for cx, cy, s in ((.08, .72, .30), (-.33, -.12, .20), (-.62, -.05, .12)): dd = np.hypot(x - cx, y - cy); an = np.arctan2(y - cy, x - cx); alb += .16 * np.exp(-dd / s) * (.6 + .4 * np.cos(an * 9 + np.sin(an * 23) * 2)).clip(0)
gx, gy = np.gradient(gaussian_filter(hm, .6), axis=1) * 90, np.gradient(gaussian_filter(hm, .6), axis=0) * 90; save("mond", (np.clip(np.stack([alb, .5 + gx * .5, .5 + gy * .5, rr < .997], -1), 0, 1) * 255).astype(np.uint8), "rgba8")

_j = os.path.join(OUT, "himmel.json"); json.dump(META, open(_j + ".neu", "w")); os.replace(_j + ".neu", _j); print("fertig")
