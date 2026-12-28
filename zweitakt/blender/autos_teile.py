"""Anbauteile: Raeder, Leuchten, Spiegel, Sitze, Griffe, Kennzeichen ..."""
from autos_karosse import *
M_ = MAT
def rad(r=.318, br=.215, zoll=17, art='stern5', felge='felge', stufe=0, scheibe=True, aussen=1):
    """Rad um x-Achse, Aussenseite +x. Mitte = Ursprung"""
    b = Bau(); rr = zoll * .0127 + .006; h = br / 2; seg = [40, 20, 10][stufe]
    if stufe == 0: p = [(-h * .80, rr - .004), (-h * .93, rr + .006), (-h * .99, rr + (r - rr) * .30), (-h, rr + (r - rr) * .52), (-h * .955, rr + (r - rr) * .80), (-h * .86, r - .0055), (-h * .70, r - .001), (0, r), (h * .70, r - .001), (h * .86, r - .0055), (h * .955, rr + (r - rr) * .80), (h, rr + (r - rr) * .52), (h * .99, rr + (r - rr) * .30), (h * .93, rr + .006), (h * .80, rr - .004)]
    elif stufe == 1: p = [(-h * .9, rr), (-h, rr + (r - rr) * .5), (-h * .8, r), (h * .8, r), (h, rr + (r - rr) * .5), (h * .9, rr)]
    else: p = [(-h, rr * .4), (-h, r), (h, r), (h, rr * 1.02)]
    n0 = b.n; b.dreh(p, 3, seg, hart=35 if stufe < 2 else 80)
    # Profilbild: u = Umfang, v = Breite (nur Lauflaeche)
    P = b.P[-1]; lf = np.hypot(P[:, 1], P[:, 2]) > r - .006; b.U[-1] = np.stack([np.where(lf, 1 + P[:, 0] / h, 0), np.where(lf, np.arctan2(P[:, 1], P[:, 2]) * r * 4 + 20, 0)], 1); b.K[-1] = np.where(lf, 3., 0.)
    fm = M_[felge]
    if stufe == 2: b.dreh([(h * .55, .0), (h * .62, .05), (h * .55, rr * .96), (h * .93, rr * 1.03)], fm, seg, hart=50); return b
    x1 = h * .93; s0 = rr - .010
    b.dreh([(x1 - .004, rr + .007), (x1 + .001, rr + .004), (x1, rr - .004), (x1 - .012, s0), (x1 - .045, s0 - .012), (-h * .85, s0 - .010)], fm, seg, hart=30)
    if stufe == 1: b.dreh([(-h * .5, s0), (-h * .5, .0)], 10, seg)
    else: b.dreh([(-h * .84, s0), (-h * .84, .05)], 10, seg)
    if scheibe and stufe == 0:
        rs = min(.155, s0 - .03); b.dreh([(.012, .06), (.012, rs - .001), (.010, rs), (-.012, rs), (-.014, rs - .001)], 7, 36, hart=30); b.dreh([(.0125, .055), (.032, .055), (.038, .048)], 7, 20, hart=30)
        w = np.radians(np.linspace(200, 262, 5)); S = [[(x, q * math.cos(a), q * math.sin(a)) for x, q in ((-.045, rs - .06), (.040, rs - .06), (.046, rs - .045), (.046, rs - .008), (.038, rs + .010), (-.045, rs + .010))] for a in w]; b.loft(S, 28 if felge == 'felge2' else 27, glatt=35)
    sp = []
    def speiche(a, w0, w1, q0=.045, q1=None, x0=None, xm=None, x2=None, dick=.020, dreh=0., m=fm):
        q1 = q1 or s0 + .001; x0 = x1 - .022 if x0 is None else x0; x2 = x1 - .008 if x2 is None else x2; xm = (x0 + x2) / 2 - .006 if xm is None else xm; S = []
        for t in ((0, .35, .72, 1) if stufe == 0 else (0, 1)):
            q = q0 + (q1 - q0) * t; w = (w0 + (w1 - w0) * t) / 2; x = (1 - t) ** 2 * x0 + 2 * t * (1 - t) * xm + t * t * x2; an = math.radians(a + dreh * t); d = np.array([0, math.cos(an), math.sin(an)]); u = np.array([0, -math.sin(an), math.cos(an)]); X = np.array([1., 0, 0]); f = min(.006, w * .4); c = d * q
            S.append([c + u * w + X * (x - dick - .012 * (1 - t)), c + u * w + X * (x - f), c + u * (w - f) + X * x, c - u * (w - f) + X * x, c - u * w + X * (x - f), c - u * w + X * (x - dick - .012 * (1 - t))] if stufe == 0 else [c + u * w + X * (x - dick), c + u * w * .8 + X * x, c - u * w * .8 + X * x, c - u * w + X * (x - dick)])
        b.loft(S, m, deckel=False, glatt=28)
    if art == 'stern5':
        for i in range(5):
            for d in (-9.5, 9.5): speiche(i * 72 + d * .62, .034, .024, dreh=d * .75)
    elif art == 'stern10':
        for i in range(10): speiche(i * 36, .030, .026, dick=.026)
    elif art == 'y5':
        for i in range(5):
            speiche(i * 72, .062, .048, q1=.6 * s0, x2=x1 - .018); [speiche(i * 72 + d * .35, .034, .024, q0=.55 * s0, dreh=d, x0=x1 - .018) for d in (-15, 15)]
    elif art == 'turbine':
        for i in range(9): speiche(i * 40, .046, .050, dreh=22, dick=.018)
    elif art == 'viel':
        for i in range(8):
            for d in (-7, 7): speiche(i * 45 + d, .020, .017, dick=.022)
    elif art in ('kappe', 'stahl'):
        b.dreh([(x1 - .016, s0 + .001), (x1 - .010, s0 - .012), (x1 - .012, s0 * .80), (x1 - .030, s0 * .62), (x1 - .024, .07), (x1 - .012, .055), (x1 - .008, .03), (x1 - .008, 0)], fm, seg, hart=22)
        if stufe == 0:
            for i in range(14 if art == 'kappe' else 10):
                a = 2 * math.pi * i / (14 if art == 'kappe' else 10); q = s0 * .84; c = np.array([x1 - .0095, q * math.cos(a), q * math.sin(a)]); u = np.array([0, -math.sin(a), math.cos(a)]); v = np.array([0, math.cos(a), math.sin(a)]); o = sg.Point(0, 0).buffer(1, quad_segs=3); o = shapely.affinity.scale(o, .010 if art == 'kappe' else .013, .020 if art == 'kappe' else .013); b.flaeche(o, np.stack([v, u, np.array([1., 0, 0]), c + np.array([.0008, 0, 0])], 1), 10)
    if art not in ('kappe', 'stahl') and stufe < 2:
        b.dreh([(x1 - .036, .066), (x1 - .020, .060), (x1 - .017, .045), (x1 - .017, .030), (x1 - .008, .029), (x1 - .006, .024), (x1 - .005, 0)], fm, 20 if stufe == 0 else 10, hart=30)
        if stufe == 0:
            for i in range(5): a = 2 * math.pi * (i + .5) / 5; b.dreh([(x1 - .019, .0085), (x1 - .012, .008), (x1 - .010, .006), (x1 - .010, 0)], 6, 6, hart=20) if 0 else b.rohr([(x1 - .024, .043 * math.cos(a), .043 * math.sin(a)), (x1 - .012, .043 * math.cos(a), .043 * math.sin(a))], .0075, 6, 6)
    return b
def drehe_x(b_, winkel): return b_

def kennzeichen(b, M, n, vorn=True, hoehe=.11, breite=.52, traeger=True, kn=None):
    """Kennzeichen mittig bei M mit Normale n; UV 0..1, Atlasfeld kommt aus der Instanz"""
    n = unit(np.asarray(n, float)); r = unit(np.cross([0, 1., 0], n)); u = np.cross(n, r); M = np.asarray(M, float); X = np.eye(4); X[:3, 0], X[:3, 1], X[:3, 2], X[:3, 3] = r, u, n, M
    with b.an(X):
        if traeger: b.kasten((-breite / 2 - .008, -hoehe / 2 - .014, -.012), (breite / 2 + .008, hoehe / 2 + .006, .001), 2, .004)
        b.tafel((0, 0, .0035), (1, 0, 0), (0, 1, 0), breite, hoehe, M_['kennz']); b.kasten((-breite / 2, -hoehe / 2, .0), (breite / 2, hoehe / 2, .0030), 27)
def spiegel(b, k, z, y, x, s=1, gross=1., farbe=0, unten=1):
    """Aussenspiegel rechts (s = 1) oder links"""
    w, h, t = .118 * gross, .078 * gross, .075 * gross
    with b.an(T(s * (x + .10), y + .02, z, ry=0, rz=0) @ np.diag([s, 1, 1, 1.])):
        S = []
        for i, (dz, f) in enumerate([(-t * 1.02, .05), (-t, .30), (-t * .90, .58), (-t * .66, .82), (-t * .2, .97), (t * .28, 1.0), (t * .40, .97)]):
            a = np.linspace(0, 2 * np.pi, 17)[:-1]; c, q = np.cos(a), np.sin(a); e = 2 / 3.4; S.append(np.stack([np.sign(c) * abs(c) ** e * w * f + (1 - f) * -.02 + (.010 if i else 0), np.sign(q) * abs(q) ** e * h * f * np.where(c < 0, 1, .88) + (1 - f) * -.012, np.full(16, dz) - np.abs(c) * 0 + (c * .020 * f)], 1))
        b.loft(np.array(S), farbe, deckel=True, glatt=55); a = np.array(S[-1]); m = a.mean(0); g = (a - m) * .93 + m + [0, 0, .0015]; f = np.stack([np.zeros(14, int), np.arange(1, 15), np.arange(2, 16)], 1); nn = np.cross(g[1] - g[0], g[2] - g[0]); b.netz(g, f if nn[2] > 0 else f[:, ::-1], M_['chrom'])
        g0 = (a - m) * .985 + m + [0, 0, .0008]; b.netz(g0, f if nn[2] > 0 else f[:, ::-1], M_['schwarz'])
        b.kasten((.03, -.006, -t * .86), (w * .98, .004, -t * .15), M_['blink'], .003, kanal=(2. if s > 0 else 1.))
        b.loft([[(-w * .75, -h * .75, -t * .55), (-w * .75, -h * .75, .01), (-w * .75, -h * .28, .012), (-w * .75, -h * .28, -t * .55)], [(-.17, -h * .75 - .028, -t * .5), (-.17, -h * .75 - .028, .02), (-.17, -h * .60, .02), (-.17, -h * .60, -t * .5)]], unten, glatt=30)
def griff(b, k, z, y, mat=0, lang=.20):
    p, n = k.pkt('s', z, y); 
    for s in (1, -1):
        S = []
        for t in np.linspace(-1, 1, 8):
            q, _ = k.pkt('s', z + t * lang / 2, y + t * .004); h = .0125 * (1 - .35 * abs(t) ** 4); a = .034 * (1 - abs(t) ** 6 * .75); S.append([(q[0] + d * a - .004, q[1] + e * h, q[2]) for d, e in ((0, -1), (.75, -1), (1, -.4), (1, .4), (.75, 1), (0, 1))])
        S = np.array(S) * [s, 1, 1]; b.loft(S, mat, glatt=50)
        c, _ = k.pkt('s', z, y); o = shapely.affinity.scale(sg.Point(0, 0).buffer(1, quad_segs=5), .062, .026)
        X = np.stack([np.array([0, 0, 1.]), np.array([0, 1., 0]), np.array([s, 0, 0.]), np.array([s * (c[0] + .0012), y, z])], 1); b.flaeche(o, X, M_['fuge'])
def sitz(b, x, z, y=.30, breite=.50, lehne=.60, mat=8, kopf=True, neig=22):
    with b.an(T(x, y, z)):
        b.kasten((-breite / 2, .0, -.48), (breite / 2, .17, .04), mat, .055); 
        with b.an(T(0, .10, .02, rx=neig)):
            b.kasten((-breite / 2 * .96, 0, -.02), (breite / 2 * .96, lehne, .12), mat, .055)
            if kopf: b.kasten((-.13, lehne + .03, .01), (.13, lehne + .21, .10), mat, .04); b.rohr([(-.05, lehne - .02, .055), (-.05, lehne + .06, .055)], .006, 4, 5); b.rohr([(.05, lehne - .02, .055), (.05, lehne + .06, .055)], .006, 4, 5)
LENKER = []                                    # Mitte des zuletzt gebauten Lenkrads (autos.py schreibt sie als 'lenkrad' in autos.json, dort greift der Fahrer hin)
def lenkrad(b, x, y, z, r=.185, neig=24):
    LENKER.append((x, y, z))
    with b.an(T(x, y, z, rx=-neig)):
        w = np.linspace(0, 2 * np.pi, 21); P = np.stack([r * np.cos(w), r * np.sin(w), 0 * w], 1); a = np.linspace(0, 2 * np.pi, 7)[:-1]; S = [[p + unit(p) * math.cos(q) * .014 + np.array([0, 0, 1]) * math.sin(q) * .014 for q in a] for p in P]; b.loft(S, 9, deckel=False, glatt=60)
        b.kasten((-.075, -.06, -.02), (.075, .055, .018), 9, .018); [b.kasten(*q, 9, .006) for q in (((-r, -.018, -.008), (-.06, .018, .008)), ((.06, -.018, -.008), (r, .018, .008)), ((-.018, -r, -.008), (.018, -.05, .008)))]
def cockpit(b, x0, y, z, tief=.42):
    """Armaturenbrett ueber die Breite; z = Vorderkante unter der Scheibe"""
    S = []
    for x, f in ((-x0, .80), (-x0 * .8, .97), (-x0 * .45, 1), (0, .97), (x0 * .45, .93), (x0 * .8, .92), (x0, .80)):
        h = .035 if x < -.1 else 0; S.append([(x, y - .02, z), (x, y + h * .4, z + tief * .55 * f), (x, y + h, z + tief * .85 * f), (x, y - .03, z + tief * f), (x, y - .16, z + tief * 1.0 * f), (x, y - .24, z + tief * .82 * f), (x, y - .50, z + tief * .7), (x, y - .50, z)])
    b.loft(S, 9, glatt=40); b.kasten((-.10, y - .055, z + tief * .90), (.14, y + .085, z + tief * .93), M_['schwarz'], .006); b.kasten((-.14, .30, z + tief * .7), (.14, .52, z + 1.35), 9, .05); b.rohr([(0, .52, z + tief + .28), (0, .62, z + tief + .24)], .018, 9, 8)
def wischer(b, k, x0, x1, u=.05, sp_=0):
    """Wischblatt von (x0) bis (x1) dicht ueber der Scheibe"""
    P = []
    for t in np.linspace(0, 1, 7):
        x = x0 + (x1 - x0) * t; p, n = k.pkt('ov', abs(x), k.y_scheibe(abs(x)) + u + t * .02); p[0] = x; n[0] *= np.sign(x) if x else 1; P.append(p + n * .012)
    P = np.array(P); b.rohr(P, .0065, 2, 5); g = np.array([x0 * .35 + x1 * .0, P[0][1] - .055, P[0][2] - .07]); m = P[3]; b.rohr([g, g * .5 + m * .5 + [0, .012, -.004], m + [0, .006, 0]], [.011, .008, .005], 2, 5)
def finne(b, p, n, mat=0):
    with b.an(T(p[0], p[1] - .004, p[2])):
        S = [[(-.030 * f, 0, z), (-.026 * f, h * .35, z + .006), (-.008 * f, h * .92, z + .02), (0, h, z + .024), (.008 * f, h * .92, z + .02), (.026 * f, h * .35, z + .006), (.030 * f, 0, z)] for z, h, f in ((-.10, .004, .2), (-.06, .018, .7), (0, .042, 1), (.04, .060, .8), (.055, .058, .4))]; b.loft(S, mat, zu=False, glatt=50); b.loft([S[-1], [(0, 0, .062)] * 7], mat, zu=False)
def reling(b, k, z0, z1, x=.03, mat=27, hoch=.034):
    for s in (1, -1):
        P = []
        for z in np.linspace(z0, z1, 11): i = np.argmin(abs(k.cs[:, 0] - z)); c = k.cs[i]; p, n = k.pkt('o', c[2] - x, z); P.append(p + [0, hoch, 0])
        P = np.array(P) * [s, 1, 1]; P[0, 1] -= hoch + .004; P[-1, 1] -= hoch + .004; P[0, 2] -= .02; P[-1, 2] += .02; S = [[p + [d * .011, e * .009, 0] for d, e in ((-1, -1), (-1, .5), (-.4, 1), (.4, 1), (1, .5), (1, -1))] for p in P]; b.loft(S, mat, glatt=50)
        for t in (0.02, .5, .98): z = z0 + (z1 - z0) * t; c = P[int(t * 10)]; b.kasten((c[0] - .010, c[1] - hoch - .002, z - .03), (c[0] + .010, c[1], z + .03), mat, .004)
def auspuff(b, x, y, z, r=.032, lang=.10, mat=4):
    with b.an(T(x, y, z, ry=-90)): b.dreh([(-lang, r * .98), (-.004, r), (0, r * .96), (-.006, r * .86), (-lang * .9, r * .85)], mat, 18, hart=30); b.dreh([(-lang * .9, r * .86), (-lang * .9, 0)], 10, 18)
def linse(b, p, r, mat=13, ring=11, kanal=0., tief=.03, richt=(0, 0, -1.), eckig=False):
    """Projektorlinse mit Blickrichtung richt"""
    d = unit(np.asarray(richt, float)); h = np.array([0, 1., 0]); u = unit(np.cross(h, d)); v = np.cross(d, u); X = np.eye(4); X[:3, 0], X[:3, 1], X[:3, 2], X[:3, 3] = d, u, np.cross(d, u), p
    with b.an(X):
        if eckig: b.kasten((-tief, -r, -r * .62), (0, r, r * .62), ring, r * .2); b.kasten((-.004, -r * .84, -r * .48), (.004, r * .84, r * .48), mat, r * .12, kanal=kanal)
        else: b.dreh([(-tief, r * 1.12), (.004, r * 1.16), (.006, r * 1.06), (-.004, r)], ring, 18, hart=30); b.dreh([(-.004, r), (.002, r * .85), (.010, r * .5), (.012, 0)], mat, 18, hart=60, kanal=kanal)
