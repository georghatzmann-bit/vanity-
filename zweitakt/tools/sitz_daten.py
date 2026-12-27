#!/usr/bin/env python3
"""HINSETZEN, SITZEN, AUFSTEHEN, ESSEN, TRINKEN AUS ECHTEN AUFNAHMEN (liest scripts/bike/zufuss_sitz.gd)
   python3 -I tools/sitz_daten.py <ordner mit 14_31 14_32 79_15 80_24 79_38 .bvh>  [bild.png]     ->  game/assets/models/figuren/sitzen.bin
Aufnahmen: CMU Graphics Lab Motion Capture Database, http://mocap.cs.cmu.edu (frei verwendbar, auch in Spielen), BVH-Fassung von B. Hahne. "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217."
Dieselben 19 Kanaele wie gang.bin (Umrechnung in gang_daten.py, T-Haltung wie in aufsteh_daten.py).
Ganzer Koerper (setzen*, auf*, ruhe*): Blick am Ende (setzen, ruhe) bzw. am Anfang (auf) nach -z, 0 liegt auf dem Boden mitten zwischen den Fussballen. Becken y im Sitzen und z sagt der Kopf ('sitz').
Nur Oberkoerper (beide*, happen*, trinken*): Fuesse und Beine stehen still, der 4. Wert von becken_ort ist die Naehe der Hand zum Mund (0 fern, 1 am Mund), gemessen in der Aufnahme. zufuss_sitz.gd fuehrt die Haende im selben Takt.
"""
import sys, os, json, struct
import numpy as np
from scipy.spatial.transform import Rotation as Rot
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import aufsteh_daten as ad
gd = ad.gd; QU = gd.QU; K = gd.K; glatt = ad.glatt

GANZ = (('setzen1', '14_31', 1.30, 3.35, (.2, 1.0), 1), ('setzen2', '14_32', 1.66, 3.60, (.2, 1.0), 1), ('auf1', '14_32', 16.20, 17.50, (.2, 1.0), 0), ('auf2', '14_31', 14.45, 15.80, (.2, 1.0), 0), ('ruhe1', '14_31', 2.9, 6.4, (.2, 1.0), 2), ('ruhe2', '14_32', 12.4, 15.7, (.2, 1.0), 2))
OBEN = (('beide1', '79_15', .88, 2.23, (.3, .7), 'LR'), ('beide2', '79_15', 2.23, 4.36, (.3, .7), 'LR'), ('beide3', '79_15', 4.36, 5.95, (.3, .7), 'LR'), ('happen1', '80_24', 7.54, 9.13, (.3, 1.0), 'R'), ('happen2', '80_24', 12.78, 14.25, (.3, 1.0), 'R'), ('trinken1', '79_38', .95, 3.95, (.2, .5), 'R'))


def holen(ordner, datei, steht):
    m = ad.Cmu(ordner, datei + '.bvh', steht); X, fps = m.rechne(datei + '.bvh', gier=0.0); X = np.where(np.isfinite(X), X, 0.0)
    for k in (17, 18): X[:, k, 2] -= 1e-3 * (np.linalg.norm(X[:, k, :3], axis=1) < 1e-6)
    X = gd.gleich(X); w = .035 * fps
    for k in range(len(K)):
        for c in range(4): X[:, k, c] = glatt(X[:, k, c], w)
    return gd.norm(X), fps


def zeit(X, fps, a, b): return gd.norm(gd.gleich(gd.hol(X, np.arange(a, b + 1e-6, 1 / 30) * fps)))


def drehe(Y, g):
    q = gd.yaw(g)
    for k in (0, 13, 14, 17, 18): Y[:, k, :3] = q.apply(Y[:, k, :3])
    for k in (1, 15, 16): Y[:, k] = (q * Rot.from_quat(Y[:, k])).as_quat()
    return Y


def ganz(ordner, datei, a, b, steht, art):
    X, fps = holen(ordner, datei, steht); Y = zeit(X, fps, a, b); m = slice(-6, None) if art == 1 else slice(0, 6) if art == 0 else slice(None)
    v = Rot.from_quat(Y[m, 1]).mean().apply([0, 0, -1.0]); Y = drehe(Y, -np.arctan2(-v[0], -v[2])); o = (Y[m, 13, :3] + Y[m, 14, :3]).mean(0) / 2
    for k in (0, 13, 14): Y[:, k, 0] -= o[0]; Y[:, k, 2] -= o[2]
    if art == 2:                                                                        # Schleife: Anfang und Ende ueberblenden
        n = 24; w = (np.arange(n) / n)[:, None, None]; w = w * w * (3 - 2 * w); E = Y[-n:].copy()
        for k in QU: f = np.sign((E[:, k] * Y[:n, k]).sum(-1, keepdims=True)); f[f == 0] = 1; E[:, k] *= f
        Y[:n] = E * (1 - w) + Y[:n] * w; Y = Y[:-n]
    Y = gd.norm(gd.gleich(Y)); Y[:, 0, 3] = 0.0; s = Y[m, 0, :3].mean(0); return Y, dict(sitz=[round(float(x), 4) for x in s])


def oben(ordner, datei, a, b, steht, hand):
    X, fps = holen(ordner, datei, steht); ix, R, P, f2 = gd.bvh(ordner + datei + '.bvh'); d = np.mean([np.linalg.norm(P[:, ix[{'L': 'Left', 'R': 'Right'}[h] + 'Hand']] - P[:, ix['Head']], axis=1) for h in hand], 0); d = glatt(d, .05 * fps)
    n0, n1 = int(a * fps), int(b * fps); i = np.arange(n0, n1 + 1); mi = n0 + int(np.argmin(d[n0:n1 + 1])); nah = d[mi]; k = np.zeros(len(d)); vor = i[i <= mi]; na = i[i > mi]
    k[vor] = (d[n0] - d[vor]) / (d[n0] - nah); k[na] = (d[n1] - d[na]) / (d[n1] - nah); k = np.clip(k, 0, 1); Y = zeit(X, fps, a, b); t = np.arange(len(Y)) / 30 * fps + n0; k = np.interp(t, np.arange(len(k)), k); k = np.clip(glatt(k, 1.2), 0, 1); k = (k - min(k[0], k[-1])) / max(k.max() - min(k[0], k[-1]), 1e-6); k = np.minimum(1, k / .82) if hand == 'R' and b - a > 2 else k
    v = Rot.from_quat(Y[:, 1]).mean().apply([0, 0, -1.0]); Y = drehe(Y, -np.arctan2(-v[0], -v[2])); Y[:, 0, :3] = [0, gd.HIP0[1] + .005, 0]; Y[:, 0, 3] = np.clip(k, 0, 1)
    for q, s in ((13, -1), (14, 1)): Y[:, q] = [s * .1, 0, 0, 0]; Y[:, q + 2] = [0, 0, 0, 1]; Y[:, q + 4] = [0, 0, -1, 0]
    am = np.where(Y[:, 0, 3] > .93)[0]; return gd.norm(gd.gleich(Y)), dict(am=[int(am[0]), int(am[-1])], nah=round(float(nah), 3))


def main():
    o = sys.argv[1].rstrip('/') + '/'; C = []; D = []; bil = []
    for n, f, a, b, s, art in GANZ:
        Y, e = ganz(o, f, a, b, s, art); C.append(dict(name=n, ab=sum(len(x) for x in D), n=len(Y), fps=30.0, **e)); D.append(Y.astype(np.float32)); bil.append((n, Y)); print(n, len(Y), e, 'Becken y', Y[0, 0, 1].round(2), Y[-1, 0, 1].round(2), 'z', Y[0, 0, 2].round(2), Y[-1, 0, 2].round(2))
    for n, f, a, b, s, h in OBEN:
        Y, e = oben(o, f, a, b, s, h); C.append(dict(name=n, ab=sum(len(x) for x in D), n=len(Y), fps=30.0, **e)); D.append(Y.astype(np.float32)); bil.append((n, Y)); print(n, len(Y), e, 'k', Y[::6, 0, 3].round(2))
    kopf = json.dumps(dict(quelle='CMU Graphics Lab Motion Capture Database, http://mocap.cs.cmu.edu', kanaele=K, clips=C)).encode(); kopf += b' ' * (-len(kopf) % 4); ziel = gd.FIG + 'sitzen.bin'; assert all(np.isfinite(x).all() for x in D)
    with open(ziel + '.neu', 'wb') as f: f.write(b'GANG' + struct.pack('<I', len(kopf)) + kopf); [f.write(x.tobytes()) for x in D]
    os.replace(ziel + '.neu', ziel); print(ziel, os.path.getsize(ziel))
    if len(sys.argv) > 2: ad.male(sys.argv[2], bil)


if __name__ == '__main__': main()
