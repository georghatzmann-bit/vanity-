#!/usr/bin/env python3
"""Doppelt liegende Flaechen (flimmern beim Fahren) in den Netzen aus game/dev/pruef_flaechen.gd suchen. Aufruf: pruef_flaechen.py ORDNER [Abstand in mm, Standard 0,2]
Boden und Daecher: Hoehen je Rasterpunkt vergleichen. Waende: Dreiecke in derselben Ebene und mit derselben Blickrichtung auf Ueberlappung pruefen."""
import sys, json, collections
import numpy as np
o = sys.argv[1]; GAP = float(sys.argv[2]) / 1000 if len(sys.argv) > 2 else .0002
nam = json.load(open(o + '/namen.json')); T = np.fromfile(o + '/dreiecke.bin', np.float32).reshape(-1, 3, 3).astype(np.float64)
import os; FA = np.fromfile(o + '/farben.bin', np.uint32) if os.path.exists(o + '/farben.bin') else np.zeros(len(T), np.uint32)
src = np.repeat(np.arange(len(nam)), [n for _, n in nam]); NAME = [n for n, _ in nam]
n = np.cross(T[:, 2] - T[:, 0], T[:, 1] - T[:, 0]); L = np.linalg.norm(n, axis=1); ok = L > 1e-6; T, src, n, L, FA = T[ok], src[ok], n[ok], L[ok], FA[ok]; n /= L[:, None]; fl = L / 2

def raster(P, st):
    """Rasterpunkte (ungerade versetzt) in 2D-Dreieck P"""
    lo = np.ceil((P.min(0) - .0137) / st).astype(int); hi = np.floor((P.max(0) - .0137) / st).astype(int)
    if (hi < lo).any(): return None
    X, Y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1)); x = X * st + .0137; y = Y * st + .0137; a, b, c = P
    d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
    if abs(d) < 1e-12: return None
    u = ((b[1] - c[1]) * (x - c[0]) + (c[0] - b[0]) * (y - c[1])) / d; v = ((c[1] - a[1]) * (x - c[0]) + (a[0] - c[0]) * (y - c[1])) / d; w = 1 - u - v; m = (u > 1e-6) & (v > 1e-6) & (w > 1e-6)
    return X[m], Y[m], u[m], v[m], w[m]

def bericht(titel, paare, je):
    print('== ' + titel); z = collections.Counter(); wo = {}
    for a, b, p in paare: k = tuple(sorted((a.split('_S')[0] if a[:4] == 'haus' else a, b.split('_S')[0] if b[:4] == 'haus' else b))); z[k] += je; wo.setdefault(k, []).append(p)
    for k, v in z.most_common(14): q = wo[k]; print('   %8.2f m2  %s | %s   z.B. %s' % (v, k[0], k[1], ' '.join('(%.1f %.1f %.1f)' % tuple(x) for x in q[::max(1, len(q) // 3)][:3])))
    print('   zusammen %.2f m2' % sum(z.values()))

# --- liegende Flaechen
st = .25; K = []; H = []; S = []; I = []
for i in np.flatnonzero(n[:, 1] > .35):
    r = raster(T[i][:, [0, 2]], st)
    if r is None or not len(r[0]): continue
    X, Y, u, v, w = r; K.append((X + 40000) * 100000 + Y + 40000); H.append(u * T[i, 0, 1] + v * T[i, 1, 1] + w * T[i, 2, 1]); S.append(np.full(len(X), src[i])); I.append(np.full(len(X), i))
K, H, S, I = map(np.concatenate, (K, H, S, I)); q = np.lexsort((H, K)); K, H, S, I = K[q], H[q], S[q], I[q]
j = np.flatnonzero((K[1:] == K[:-1]) & (H[1:] - H[:-1] < GAP)); print('Rasterpunkte', len(K))
bericht('Boden und Daecher', [(NAME[S[t]], NAME[S[t + 1]], ((K[t] // 100000 - 40000) * st, H[t], (K[t] % 100000 - 40000) * st)) for t in j], st * st)
# --- Waende
w = np.flatnonzero((np.abs(n[:, 1]) < .02) & (fl > .01)); mitte = T.reshape(-1, 3).mean(0); an = np.round(np.degrees(np.arctan2(n[w, 2], n[w, 0])) / .2).astype(int); st = .1; paare = []; gesehen = set()
for ver in (0, .5):
    g = collections.defaultdict(list)
    for i, wi in zip(w, an): ri = np.radians(wi * .2); g[(wi, int(np.floor((np.cos(ri) * (T[i, 0, 0] - mitte[0]) + np.sin(ri) * (T[i, 0, 2] - mitte[2])) / .003 + ver)))].append(i)
    for (wi, _), l in g.items():
        if len(l) < 2: continue
        ri = np.radians(wi * .2); q = np.array([-np.sin(ri), np.cos(ri)]); da = {}
        for i in l:
            P = np.stack([(T[i][:, [0, 2]] - mitte[[0, 2]]) @ q, T[i][:, 1]], 1); r = raster(P, st)
            if r is None: continue
            for x, y in zip(r[0], r[1]):
                if (x, y) in da and da[(x, y)] != i:
                    a = da[(x, y)]; e = (min(a, i), max(a, i), x, y)
                    if FA[a] != FA[i] and abs((T[i].mean(0) - T[a].mean(0)) @ n[i]) < GAP and e not in gesehen: gesehen.add(e); p = T[i].mean(0); paare.append((NAME[src[a]], NAME[src[i]], p))
                da[(x, y)] = i
bericht('Waende (gleiche Ebene, gleiche Blickrichtung, andere Farbe oder Schicht)', paare, st * st)
