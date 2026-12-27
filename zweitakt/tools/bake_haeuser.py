#!/usr/bin/env python3
"""HAEUSER ZUM AUSSUCHEN: schreibt game/data/haeuser.json. Aufruf: cd zweitakt && python3 tools/bake_haeuser.py
Waehlbar sind Wohnhaeuser ohne Namen. Zu jedem gehoert die naechste echte Garage (hoechstens 15 m Kante zu Kante), sonst ein Stellplatz vor der Haustuer.
Eintrag: [Haus-Nr., Mitte x, Mitte z, Strasse, Garage 0/1, Tor x, Tor z, Tor-Richtung nach aussen]. Davor stehen die Mopeds.
Ein Platz zaehlt nur, wenn man von ihm frei auf eine Strasse kommt: kein Haus, kein parkendes Auto, keine Mauer im Weg, nicht zu steil. Hausnummern stehen nirgends drin."""
import json, math, os, sys
import numpy as np
D = 'game/data/'; WOHNEN = {1010, 1020, 1122, 1123, 1131}; GARAGE = 2463; FAHRBAR = {'residential', 'living_street', 'secondary', 'tertiary', 'service'}
m = json.load(open(D + 'map.json')); H = json.load(open(D + 'buildings_meta.json')); T = {int(k): v for k, v in json.load(open(D + 'tore.json')).items()}
nach = {h['i']: h for h in H}; N = np.array(m['nodes'], float)
W, L = 3072.0, 4096.0; hoehe = np.fromfile(D + 'height.r32', '<f4'); NX = int(W / 2) + 1; NZ = hoehe.size // NX; hoehe = hoehe.reshape(NZ, NX)
def y(x, z):
    fx = min(max((x + W / 2) / 2, 0), NX - 1.001); fz = min(max((z + L / 2) / 2, 0), NZ - 1.001); i, j = int(fx), int(fz); a, b = fx - i, fz - j; h = hoehe
    return (h[j, i] * (1 - a) + h[j, i + 1] * a) * (1 - b) + (h[j + 1, i] * (1 - a) + h[j + 1, i + 1] * a) * b
RAST = 32.0
def raster(l):
    g = {}
    for q in l:
        a, b = q[0]
        for i in range(int(min(a[0], b[0]) // RAST), int(max(a[0], b[0]) // RAST) + 1):
            for j in range(int(min(a[1], b[1]) // RAST), int(max(a[1], b[1]) // RAST) + 1): g.setdefault((i, j), []).append(q)
    return g
def nahe(g, x, z, r):
    s = []; da = set()
    for i in range(int((x - r) // RAST), int((x + r) // RAST) + 1):
        for j in range(int((z - r) // RAST), int((z + r) // RAST) + 1):
            for q in g.get((i, j), []):
                if id(q) not in da: da.add(id(q)); s.append(q)
    return s
def kanten(P): return [(tuple(P[i]), tuple(P[(i + 1) % len(P)])) for i in range(len(P)) if tuple(P[i]) != tuple(P[(i + 1) % len(P)])]
def fuss(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]; t = max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / max(dx * dx + dz * dz, 1e-9))); return (a[0] + dx * t, a[1] + dz * t)
def ab(p, q): return math.hypot(p[0] - q[0], p[1] - q[1])
def kreuzt(a, b, c, d):
    o = lambda p, q, r: (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]); return o(a, b, c) * o(a, b, d) < 0 and o(c, d, a) * o(c, d, b) < 0
def strecken(a, b, c, d): return 0.0 if kreuzt(a, b, c, d) else min(ab(a, fuss(a, c, d)), ab(b, fuss(b, c, d)), ab(c, fuss(c, a, b)), ab(d, fuss(d, a, b)))
WAND = raster([(k, h['i']) for h in H for k in kanten(h['p'])])
STR = raster([((tuple(N[r['p'][i]]), tuple(N[r['p'][i + 1]])), r) for r in m['roads'] if r['k'] in FAHRBAR and not r.get('t') for i in range(len(r['p']) - 1)])
ZAUN = raster([((tuple(l[2][i]), tuple(l[2][i + 1])), l[0]) for l in m['lines'] if l[0] not in ('kerb',) for i in range(len(l[2]) - 1)])
AUTO = raster([((( c[0] - math.sin(c[2]) * 1.3, c[1] - math.cos(c[2]) * 1.3), (c[0] + math.sin(c[2]) * 1.3, c[1] + math.cos(c[2]) * 1.3)), 0) for c in m['cars']])
def innen(p, P):
    c = False; j = len(P) - 1
    for i in range(len(P)):
        if (P[i][1] > p[1]) != (P[j][1] > p[1]) and p[0] < (P[j][0] - P[i][0]) * (p[1] - P[i][1]) / (P[j][1] - P[i][1]) + P[i][0]: c = not c
        j = i
    return c
def im_haus(p): return any(innen(p, nach[i]['p']) for i in {q[1] for q in nahe(WAND, p[0], p[1], 20)})
grund = {}
def nein(w): grund[w] = grund.get(w, 0) + 1; return None
def platz(i):
    """Tor i brauchbar? Rueckgabe: Weglaenge bis zur Strasse oder None"""
    x, z, w = T[i]; dx, dz = math.sin(w), math.cos(w); a = (x + dx * .5, z + dz * .5); p = (x + dx * 2.6, z + dz * 2.6); e = (x + dx * 4.4, z + dz * 4.4)
    if im_haus(p) or im_haus(e): return nein('im Haus')
    if any(strecken(a, e, *q[0]) < .75 and q[1] != i for q in nahe(WAND, *p, 8)): return nein('zu eng')
    if any(strecken(a, e, *q[0]) < 1.7 for q in nahe(AUTO, *p, 10)): return nein('Auto steht davor')
    if any(strecken(a, e, *q[0]) < .6 for q in nahe(ZAUN, *p, 10)): return nein('Mauer davor')
    if max(abs(y(x + dx * s, z + dz * s) - y(x + dx * (s + 2), z + dz * (s + 2))) for s in (.5, 2.5)) > .36: return nein('zu steil')
    best = None
    for q in nahe(STR, *p, 45):
        f = fuss(p, *q[0]); d = ab(p, f)
        if d > 45 or best and d >= best[0]: continue
        if d > .1 and (any(kreuzt(p, f, *k[0]) for k in nahe(WAND, (p[0] + f[0]) / 2, (p[1] + f[1]) / 2, d / 2 + 2)) or any(kreuzt(p, f, *k[0]) for k in nahe(ZAUN, (p[0] + f[0]) / 2, (p[1] + f[1]) / 2, d / 2 + 2))): continue
        if d > 1 and abs(y(*p) - y(*f)) / d > .30: continue
        best = (d, q[1])
    if any(ab(p, fuss(p, *q[0])) < q[1].get('w', 5) / 2 + .9 for q in nahe(STR, *p, 12) if q[1]['k'] != 'service'): return nein('auf der Strasse')          # ein Moped quer davor darf keinen Verkehr stoeren
    return best[0] if best else nein('kein Weg zur Strasse')
gut = {i: platz(i) for i in T if nach[i]['f'] == GARAGE}
gar = [i for i, w in gut.items() if w is not None]; aus = []; ohne = 0
def strasse(h):
    if h.get('str'): return h['str']
    b = min(((ab(h['c'], fuss(h['c'], *q[0])), q[1]['n']) for q in nahe(STR, *h['c'], 90) if q[1].get('n')), default=None); return b[1] if b else ''
for h in H:
    if h['f'] not in WOHNEN or h.get('poi'): continue
    best = None
    for i in gar:
        g = nach[i]
        if ab(g['c'], h['c']) > 45: continue
        d = min(strecken(*k, *q) for k in kanten(h['p']) for q in kanten(g['p']))
        if d <= 15 and (best is None or d < best[0]): best = (d, i)
    st = strasse(h)
    if not st: ohne += 1; continue
    if best: aus.append([h['i'], round(h['c'][0], 1), round(h['c'][1], 1), st, 1] + [round(T[best[1]][0], 2), round(T[best[1]][1], 2), round(T[best[1]][2], 3)])
    elif h['i'] in T and platz(h['i']) is not None: aus.append([h['i'], round(h['c'][0], 1), round(h['c'][1], 1), st, 0] + [round(T[h['i']][0], 2), round(T[h['i']][1], 2), round(T[h['i']][2], 3)])
    else: ohne += 1
ZU = 'tools/haeuser_zu.txt'          # in der echten Welt nachgemessen (dev/test_zuhause_welt.gd -- --alle): hier steht etwas vor dem Tor
if os.path.exists(ZU): zu = {int(z.split()[0]) for z in open(ZU, encoding='utf-8') if z[:1].isdigit()}; aus = [h for h in aus if h[0] not in zu]
aus = [h for h in aus if math.hypot(h[5] + math.sin(h[7]) * 2.6 - h[1], h[6] + math.cos(h[7]) * 2.6 - h[2]) <= 32]          # grosse Bloecke, deren Garage ganz am anderen Ende steht: nicht "gleich daneben"
json.dump(aus, open(D + 'haeuser.json.neu', 'w'), ensure_ascii=False, separators=(',', ':')); os.replace(D + 'haeuser.json.neu', D + 'haeuser.json')
print('%d Haeuser, %d mit Garage, %d ohne brauchbaren Platz, %d Garagen gut von %d, ohne Strasse %d' % (len(aus), sum(a[4] for a in aus), ohne, len(gar), len(gut), sum(a[3] == '' for a in aus))); print('Gruende', grund, 'Strassen', len({a[3] for a in aus}))
