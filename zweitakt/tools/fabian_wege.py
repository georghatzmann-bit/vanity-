#!/usr/bin/env python3
"""Runde von Fabian, Laufgitter und ruhige Ecken fuer seinen Hund (scripts/life/freund_fabian.gd).
Eingabe: Raster aus game/dev/fabian_wege.gd (godot --headless --path game --script res://dev/fabian_wege.gd -- raster.bin)
Aufruf:  python3 tools/fabian_wege.py raster.bin game/data/fabian_wege.json
Ausgabe: runde [[x, z], ...] alle 1 m, geschlossen · halte [Meter auf der Runde] · ecken [[x, z], ...] · gitter {x, z, zelle, nx, nz, zeilen: je Zeile [ab, anzahl, preis, ...] freie Stuecke}
"""
import sys, json, heapq, math
import numpy as np
from scipy import ndimage as nd
NX, NZ, X0, Z0, ZE = 500, 560, -200.0, 742.0, .5
T = np.dtype([('m', 'u1'), ('h', 'u1'), ('b', 'u1'), ('s', 'u1'), ('y', '<f4')])
a = np.fromfile(sys.argv[1], T).reshape(NZ, NX)
spur = a['s'] / 20.0; spur[a['s'] == 255] = 99
gy, gx = np.gradient(a['y'], ZE); steil = np.hypot(gx, gy)
def zelle(x, z): return int((z - Z0) / ZE), int((x - X0) / ZE)
def ort(i, j): return X0 + (j + .5) * ZE, Z0 + (i + .5) * ZE
def feld(frei, start):
    l, _ = nd.label(frei, np.ones((3, 3))); return l == l[zelle(*start)]
def frei_bei(f, p):          # naechste freie Zelle
    i, j = zelle(*p); yy, xx = np.nonzero(f); k = np.argmin((yy - i) ** 2 + (xx - j) ** 2); return ort(yy[k], xx[k])
START = (-70, 853)
mensch = feld((a['m'] == 1) & (steil < .55), START); luft = nd.distance_transform_edt(mensch) * ZE
hund = feld((a['h'] == 1) & mensch & (spur > 1.95), START)          # der Hund laeuft nie auf eine Fahrbahn: das Gitter hoert davor auf
def weg(von, nach, preis):
    s, t = zelle(*frei_bei(luft > .7, von)), zelle(*frei_bei(luft > .7, nach)); q = [(0, s)]; g = {s: 0.0}; vor = {}
    while q:
        f, c = heapq.heappop(q)
        if c == t: break
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                n = (c[0] + di, c[1] + dj)
                if (di or dj) and 0 <= n[0] < NZ and 0 <= n[1] < NX and math.isfinite(preis[n]):
                    w = g[c] + math.hypot(di, dj) * preis[n]
                    if w < g.get(n, 1e18): g[n] = w; vor[n] = c; heapq.heappush(q, (w + math.hypot(n[0] - t[0], n[1] - t[1]) * .8, n))
    if t not in vor: raise SystemExit('kein Weg %s -> %s' % (von, nach))
    o = [t]
    while o[-1] != s: o.append(vor[o[-1]])
    return [ort(*c) for c in o[::-1]]
# Preis fuer die Runde: Abstand zur Fahrlinie (mindestens 1,9 m), zur Wand 0,9 bis 1,6 m, nicht durchs Gras, nicht steil
preis = np.where(mensch, 1.0, np.inf); preis += np.clip(2.1 - spur, 0, 2.1) ** 2 * 6 * (spur < 90); preis += np.clip(1.1 - luft, 0, 1.1) ** 2 * 9; preis += np.isin(a['b'], [3, 5, 6]) * 3.0; preis += np.clip(steil - .12, 0, 1) * 25
if __name__ == '__main__':
    PUNKTE = [tuple(map(float, p.split(','))) for p in sys.argv[3].split(';')] if len(sys.argv) > 3 else [(-72, 852), (-78, 880), (-77, 915), (-76, 938), (-80, 953), (-81, 966), (-96, 966.5), (-112, 965.5), (-118, 940), (-107, 905), (-90, 875), (-92, 860), (-118, 857), (-113, 846), (-108, 830), (-95, 799), (-77, 799), (-71, 820)]
    w = []
    for i in range(len(PUNKTE)): w += weg(PUNKTE[i], PUNKTE[(i + 1) % len(PUNKTE)], preis)[:-1]
    p = np.array(w); n = len(p); k = np.exp(-(np.arange(-9, 10) / 4.0) ** 2); k /= k.sum()          # glatt gehen
    g = np.stack([np.convolve(np.r_[p[-9:, c], p[:, c], p[:9, c]], k, 'valid') for c in (0, 1)], 1)
    ok = np.array([mensch[zelle(*q)] and luft[zelle(*q)] > .55 for q in g]); print('glatt: %d von %d Punkten brauchen den eckigen Weg' % ((~ok).sum(), n)); g[~ok] = p[~ok]
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(np.r_[g, g[:1]], axis=0).T))]; m = int(d[-1]); u = np.arange(m) * d[-1] / m; r = np.stack([np.interp(u, d, np.r_[g[:, c], g[:1, c]]) for c in (0, 1)], 1)
    st = np.array([steil[zelle(*q)] for q in r]); sp = np.array([spur[zelle(*q)] for q in r]); lu = np.array([luft[zelle(*q)] for q in r])
    print('Runde %d m, kleinster Abstand Fahrlinie %.2f, Wand %.2f, steilste Stelle %.2f' % (m, sp.min(), lu.min(), st.max()))
    for i in np.nonzero((sp < 1.7) | (lu < .6) | (st > .25))[0][::4]: print('  eng', i, r[i].round(1), 'spur %.1f luft %.1f steil %.2f %s' % (sp[i], lu[i], st[i], a['b'][zelle(*r[i])]))
    # Ruhige Ecken: weit weg von Autos, an einer Wand oder Hecke, fuer Spieler erreichbar, mindestens 22 m auseinander
    lf = nd.distance_transform_edt(hund) * ZE; wert = np.where(hund & mensch & (steil < .2), np.clip(spur, 0, 6) + 3.0 * np.exp(-((lf - 1.0) / .6) ** 2), -9); offen = nd.uniform_filter(hund.astype(float), 15); wert += 2.0 * offen
    wert -= 6.0 * (offen < .5); runde = np.zeros((NZ, NX), bool)
    for q in r: runde[zelle(*q)] = True
    dr = nd.distance_transform_edt(~runde) * ZE; wert[(dr < 12) | (dr > 62)] = -9; rand = np.zeros((NZ, NX), bool); rand[16:-16, 16:-16] = True; wert[~rand] = -9; ecken = []
    while len(ecken) < 16:
        i, j = np.unravel_index(np.argmax(wert), wert.shape)
        if wert[i, j] < 3: break
        ecken.append(ort(i, j)); yy, xx = np.ogrid[:NZ, :NX]; wert[(yy - i) ** 2 + (xx - j) ** 2 < (24 / ZE) ** 2] = -9
    print('Ecken', len(ecken), [tuple(round(v, 1) for v in e) for e in ecken])
    # Gitter fuer den Hund: nie naeher als 35 cm an die Wand, Fahrbahn teuer
    frei = feld(nd.binary_erosion(hund, iterations=1, border_value=0) | runde & hund, START); kl = np.where(spur < 2.6, 3, 1); zeilen = []
    for i in range(NZ):
        z = []; j = 0
        while j < NX:
            if not frei[i, j]: j += 1; continue
            e = j
            while e < NX and frei[i, e] and kl[i, e] == kl[i, j]: e += 1
            z += [j, e - j, int(kl[i, j])]; j = e
        zeilen.append(z)
    ecken = [e for e in ecken if frei[zelle(*e)]]; print('Ecken im Gitter', len(ecken), 'Stuecke', sum(len(z) for z in zeilen) // 3)
    json.dump({'runde': [[round(float(x), 2), round(float(z), 2)] for x, z in r], 'ecken': [[round(x, 2), round(z, 2)] for x, z in ecken], 'gitter': {'x': X0, 'z': Z0, 'zelle': ZE, 'nx': NX, 'nz': NZ, 'zeilen': zeilen}}, open(sys.argv[2] + '.neu', 'w'), separators=(',', ':'))
    import os; os.replace(sys.argv[2] + '.neu', sys.argv[2])
