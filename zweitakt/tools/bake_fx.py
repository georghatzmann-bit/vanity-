#!/usr/bin/env python3
"""EFFEKTE: Rauch und Feuer als kleine Stroemungsrechnung (3D-Navier-Stokes, 64^3) -> Bildfolgen 8x8 mit 6 Lichtrichtungen.
Ausgabe: game/baked/fx_rauch.bin, fx_feuer.bin (je 2 Bilder 1024x1024 RGBA8, danach dev/bake_fx.gd -> .res mit BC7), fx_lampe.bin
  Bild A: Licht von rechts, links, oben, Deckkraft · Bild B: Licht von unten, hinten, vorn, Hitze
Aufruf: python3 tools/bake_fx.py   (~2 min)
"""
import os, sys, time
import numpy as np
from scipy.ndimage import map_coordinates, zoom, gaussian_filter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "baked"); os.makedirs(OUT, exist_ok=True)
N = 64; PX = 128; F = 64; rng = np.random.default_rng(51)
G = np.stack(np.meshgrid(*[np.arange(N, dtype=np.float32)] * 3, indexing="ij"))          # Achsen: 0 = y (hoch), 1 = z (zur Kamera), 2 = x
k = np.fft.fftfreq(N) * 2 * np.pi; kr = np.fft.rfftfreq(N) * 2 * np.pi; KY, KZ, KX = np.meshgrid(k, k, kr, indexing="ij"); K2 = KY ** 2 + KZ ** 2 + KX ** 2; K2[0, 0, 0] = 1
def samp(f, c): return map_coordinates(f, c, order=1, mode="constant", prefilter=False)
def project(v):
    h = [np.fft.rfftn(a) for a in v]; d = (KY * h[0] + KZ * h[1] + KX * h[2]) / K2; return np.stack([np.fft.irfftn(h[0] - KY * d, s=(N,) * 3, axes=(0, 1, 2)), np.fft.irfftn(h[1] - KZ * d, s=(N,) * 3, axes=(0, 1, 2)), np.fft.irfftn(h[2] - KX * d, s=(N,) * 3, axes=(0, 1, 2))]).astype(np.float32)
def curl(v): d = lambda f, a: (np.roll(f, -1, a) - np.roll(f, 1, a)) * .5; return np.stack([d(v[2], 1) - d(v[1], 2), d(v[0], 2) - d(v[2], 0), d(v[1], 0) - d(v[0], 1)])
def noise3(n, beta, lo, hi):
    q = np.fft.fftfreq(n) * n; a, b, c = np.meshgrid(q, q, q, indexing="ij"); r = np.sqrt(a * a + b * b + c * c); r[0, 0, 0] = 1; A = np.where((r >= lo) & (r <= hi), r ** -beta, 0); f = np.fft.ifftn(np.fft.fftn(rng.standard_normal((n,) * 3)) * A).real; return (f / f.std()).astype(np.float32)
DET = [noise3(64, 1.9, 2, 7), noise3(64, 1.7, 4, 20)]
def turb(beta, lo, hi):                              # divergenzfreies Wirbelfeld, Effektivwert 1
    w = curl(np.stack([noise3(N, beta, lo, hi) for _ in range(3)])); return (w / np.sqrt((w ** 2).mean() * 3)).astype(np.float32)
def sim(auftrieb, dehn, tau, unruhe, wirbel, r0, kuehl, sub, schwund, hoch, zaeh):
    """dehn/tau: Ausdehnung des heissen Gases (zusaetzliches, nicht divergenzfreies Feld), unruhe: Wirbelgeschwindigkeit in Zellen je Schritt"""
    c0 = np.array([N * hoch, N * .5, N * .5]); q = (G - c0[:, None, None, None]).astype(np.float32); r = np.sqrt((q ** 2).sum(0)); nz = noise3(N, 1.7, 2, 14); blob = np.clip((N * r0 - r) / (N * r0 * .45) + nz * .42, 0, 1); d = blob.astype(np.float32); T = d.copy()
    huelle = np.exp(-(r / (N * r0 * 2.0)) ** 2); v = project((turb(1.9, 2, 5) * .45 + turb(1.4, 4, 9) * .60 + turb(1.2, 8, 18) * .45) * huelle * unruhe); uv = G.copy().astype(np.float32); fr = []; t = 0
    for f in range(F):
        fr.append((d.copy(), T.copy(), (uv - G).copy()))
        for _ in range(sub):
            h = dehn * np.exp(-t / tau); t += 1; w = curl(v); m = np.sqrt((w ** 2).sum(0)); g = np.stack(np.gradient(m)); g /= np.sqrt((g ** 2).sum(0)) + 1e-4; v += wirbel * np.stack([g[1] * w[2] - g[2] * w[1], g[2] * w[0] - g[0] * w[2], g[0] * w[1] - g[1] * w[0]]) * np.clip(d * 6, 0, 1); v[0] += auftrieb * (T * .85 + d * .15); v = project(v) * zaeh; M0 = d.sum() + 1e-3; v = v - ((d[None] * v).sum((1, 2, 3)) / M0)[:, None, None, None] * .9 - (np.array([(d * q[i]).sum() for i in range(3)]) / M0)[:, None, None, None] * .03
            c = G - v - q * h; d = samp(d, c) * schwund * (1 - 1.35 * h); T = samp(T, c) * kuehl; uv = np.stack([map_coordinates(uv[i], c, order=1, mode="nearest", prefilter=False) for i in range(3)]); v = np.stack([samp(v[i], c) for i in range(3)]).astype(np.float32)
    return fr
def bild(d, T, off, f, feuer, sig):
    M = 96; z = lambda a: zoom(a, M / N, order=1); D = z(d); c = np.stack(np.meshgrid(*[np.arange(M, dtype=np.float32) * N / M] * 3, indexing="ij")) + np.stack([z(o) for o in off])
    n = map_coordinates(DET[0], c * 1.0 % 64, order=1, mode="wrap", prefilter=False) * .6 + map_coordinates(DET[1], c * 1.6 % 64, order=1, mode="wrap", prefilter=False) * .4
    D = np.clip(D * (1 + .75 * n) - .055 * (1 - D), 0, None) ; e = 3; ra = np.linspace(-1, 1, M); fa = np.clip((1 - np.abs(ra)) * 9, 0, 1); D *= fa[:, None, None] * fa[None, :, None] * fa[None, None, :]
    s = D * sig / M; cs = lambda ax, rev: np.exp(-(np.flip(np.cumsum(np.flip(s, ax), ax), ax) if rev else np.cumsum(s, ax)) * .62) * .80 + .20 * np.exp(-(np.flip(np.cumsum(np.flip(s, ax), ax), ax) if rev else np.cumsum(s, ax)) * .10)
    view = np.exp(-(np.cumsum(s, 1) - s)); a = view * (1 - np.exp(-s)); A = a.sum(1); out = [(a * L).sum(1) / np.maximum(A, 1e-3) for L in (cs(2, True), cs(2, False), cs(0, True), cs(0, False), cs(1, True), cs(1, False))]
    H = (a * z(T) ** 1.4).sum(1) / np.maximum(A, 1e-3) if feuer else 0 * A; im = np.stack(out + [A, H], -1); im = im[::-1]                       # oben = Zeile 0;  Licht rechts = von +x
    return np.stack([zoom(im[..., i], PX / M, order=1) for i in range(8)], -1).clip(0, 1)
def sheet(name, fr, feuer, sig):
    A = np.zeros((8 * PX, 8 * PX, 4), np.uint8); B = np.zeros_like(A)
    for i, (d, T, o) in enumerate(fr):
        m = bild(d, T, o, i, feuer, sig); y, x = i // 8 * PX, i % 8 * PX; A[y:y + PX, x:x + PX] = (np.stack([m[..., 0], m[..., 1], m[..., 2], m[..., 6]], -1) * 255 + .5); B[y:y + PX, x:x + PX] = (np.stack([m[..., 3], m[..., 4], m[..., 5], m[..., 7]], -1) * 255 + .5)
    with open(os.path.join(OUT, "fx_%s.bin" % name), "wb") as f: f.write(A.tobytes()); f.write(B.tobytes())
    print("  fx_%s.bin" % name, A.shape, "Deckkraft max %.2f" % (A[..., 3].max() / 255)); return A, B
if __name__ == "__main__":
    t = time.time(); A, B = sheet("rauch", sim(.004, .030, 26, 1.25, .10, .15, .985, 2, .9965, .46, .985), False, 34.0); print("  %.0f s" % (time.time() - t))
    A2, B2 = sheet("feuer", sim(.030, .060, 14, 1.7, .16, .13, .965, 2, .9975, .40, .985), True, 52.0); print("  %.0f s" % (time.time() - t))
    if "--schau" in sys.argv:
        import cv2; p = sys.argv[-1]
        for n, a, b in (("rauch", A, B), ("feuer", A2, B2)):
            al = a[..., 3:] / 255.; li = (a[..., 0:1] * .5 + a[..., 2:3] * .5) / 255. + .25 * b[..., 2:3] / 255.; bg = np.full_like(li, .25); h = b[..., 3:] / 255.; col = np.concatenate([li * .8] * 3, -1); 
            if n == "feuer": col = li * .12 + np.concatenate([h ** 3 * 1.2, h ** 1.8 * 1.3, h * 2.2], -1)
            cv2.imwrite(p + "/fx_%s.png" % n, (np.clip(col * al + bg * (1 - al), 0, 1) ** (1 / 2.2) * 255).astype(np.uint8))
