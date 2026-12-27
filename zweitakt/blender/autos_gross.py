"""Grosse Fahrzeuge: Zugmaschine, Auflieger, Linienbus, Traktor, Anhaenger, dazu Blitzer. Grundform ist ein gerundeter, verformter Kasten (kiste),
in den Scheiben, Klappen, Leuchten und Fugen exakt eingeschnitten werden. stufe 0 nah, 1 mittel, 2 fern. Rueckgabe: (Bau, Angaben)"""
from autos_pkw import *
from autos_tex import uv_feld, FELD
M_ = MAT; LS = sg.LineString
def uvk(k): x0, y0, x1, y1 = FELD[k]; return ((x0 + 2) / 2048, (y0 + 2) / 2048, (x1 - 2) / 2048, (y1 - 2) / 2048)
def kiste(lo, hi, r, schritt=.12, form=None, n=5):
    lo, hi = np.asarray(lo, float), np.asarray(hi, float); r = np.broadcast_to(np.asarray(r, float), 3); c = (lo + hi) / 2; h = (hi - lo) / 2; ax = []
    for i in range(3):
        a = h[i] - r[i]; w = np.tan(np.linspace(0, np.pi / 4, n + 1)[1:]) * r[i]; m = max(1, int(np.ceil(2 * a / schritt))); q = np.linspace(-a, a, m + 1); ax.append(np.concatenate([-(a + w)[::-1], q, a + w]))
    P, F = [], []; o = 0
    for i in range(3):
        j, k = (i + 1) % 3, (i + 2) % 3; A, B = np.meshgrid(ax[j], ax[k], indexing='ij'); na, nb = A.shape; I = np.arange(na * nb).reshape(na, nb); q = np.stack([I[:-1, :-1], I[1:, :-1], I[1:, 1:], I[:-1, 1:]], -1).reshape(-1, 4)
        for s in (1, -1): p = np.zeros((na * nb, 3)); p[:, i] = s * h[i]; p[:, j] = A.ravel(); p[:, k] = B.ravel(); P.append(p); q2 = q if s > 0 else q[:, ::-1]; F.append(np.concatenate([q2[:, [0, 1, 2]], q2[:, [0, 2, 3]]]) + o); o += len(p)
    P = np.concatenate(P); F = np.concatenate(F); a = h - r; q = np.clip(P, -a, a); d = (P - q) / r; l = np.linalg.norm(d, axis=1, keepdims=True); P = q + d / np.maximum(l, 1e-9) * r + c
    _, i, inv = np.unique(np.round(P, 6), axis=0, return_index=True, return_inverse=True); P = P[i]; F = inv.reshape(-1)[F]; F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
    if form: P = form(P.copy())
    return Haut(P, F)
R_ = lambda V, N: N[:, 0] > .4
L_ = lambda V, N: N[:, 0] < -.4
LR = lambda V, N: np.abs(N[:, 0]) > .4
VO = lambda V, N: N[:, 2] < -.35
HI = lambda V, N: N[:, 2] > .35
OB = lambda V, N: N[:, 1] > .5
def ein(b, h, wand=None):
    if h.naehte: h.nahtwert()
    for i, (P, N, F, M, K) in enumerate(h.netz(wand)): b.netz(P, F, M, N, None if i else h.uv, K)
def paar(b, fn):
    for s in (1, -1):
        with b.an(np.diag([s, 1, 1, 1.])): fn(b, s)
def doppel(p): return so.unary_union([p, shapely.affinity.scale(p, -1, 1, origin=(0, 0))])
def loecher(h, mitten, y, r, fein=True, mask=LR):
    for z in mitten:
        if fein: q = sg.Point(z, y).buffer(r + .03, quad_segs=12); h.feld(q, PR_S, mask, M_['kunststoff'], -.006)
        h.weg(h.feld(sg.Point(z, y).buffer(r, quad_segs=12 if fein else 5), PR_S, mask))
def radkasten(b, z, y, r, x, tief=.55, seg=14):
    w = np.linspace(-.25, np.pi + .25, seg + 1)
    for s in (1, -1):
        A = np.stack([np.full(seg + 1, s * (x - .004)), y + r * np.sin(w), z + r * np.cos(w)], 1); B = A.copy(); B[:, 0] = s * (x - tief); P = np.concatenate([A, B]); i = np.arange(seg); F = np.concatenate([np.stack([i, i + 1, i + seg + 2], 1), np.stack([i, i + seg + 2, i + seg + 1], 1)]); f = np.cross(P[F[3, 1]] - P[F[3, 0]], P[F[3, 2]] - P[F[3, 0]]); F = F if f @ (np.array([0, y, z]) - P[F[3]].mean(0)) * 1. > 0 else F[:, ::-1]; b.netz(P, F, 10, glatt=60)
        C = np.concatenate([[[s * (x - tief), y, z]], B]); i = np.arange(1, seg + 1); F = np.stack([0 * i, i, i + 1], 1); f = np.cross(C[F[3, 1]] - C[F[3, 0]], C[F[3, 2]] - C[F[3, 0]]); b.netz(C, F if f[0] * s > 0 else F[:, ::-1], 10)
def lampe(b, M, u, v, br, ho, mat, kanal=0., tief=.02, glas=None, rund_=False):
    """Kleine Leuchte: Gehaeuse + Lichtflaeche + Scheibe"""
    u, v = unit(np.asarray(u, float)), unit(np.asarray(v, float)); n = np.cross(u, v); X = np.eye(4); X[:3, 0], X[:3, 1], X[:3, 2], X[:3, 3] = u, v, n, M
    with b.an(X):
        if rund_:
            q = [(-.02, br / 2 * 1.10), (tief, br / 2 * 1.12), (tief + .004, br / 2)]; c = np.eye(4); c[:3, :3] = np.array([[0, 0, 1.], [1, 0, 0], [0, 1, 0]]).T
            with b.an(np.array([[0, 1, 0, 0], [0, 0, 1, 0], [1, 0, 0, 0], [0, 0, 0, 1.]])): b.dreh(q, 11, 20, hart=30); b.dreh([(tief - .004, br / 2), (tief + .004, br / 2 * .7), (tief + .008, 0)], mat, 20, hart=60, kanal=kanal)
        else: b.kasten((-br / 2 - .008, -ho / 2 - .008, -.02), (br / 2 + .008, ho / 2 + .008, tief - .004), 11, .006); b.kasten((-br / 2, -ho / 2, .0), (br / 2, ho / 2, tief), mat, min(ho, br) * .18, kanal=kanal)

# ================================================================= Sattelzugmaschine
def zugmaschine(stufe=0):
    b = Bau(); fein = stufe == 0
    def form(P):
        x, y, z = P.T; f = np.clip(1 - z / 1.3, 0, 1); P[:, 2] += f * (.075 * (x / 1.25) ** 2 + np.clip(y - 1.75, 0, 9) * .085 + np.clip(y - 3.05, 0, 9) ** 1.5 * .30); P[:, 0] *= 1 - .035 * np.clip((y - 1.9) / 1.9, 0, 1) - .03 * f * np.clip((abs(x) - .8) / .45, 0, 1); return P
    h = kiste((-1.25, .98, 0), (1.25, 3.78, 2.26), (.16, .16, .20), .16 if fein else .45, form, 5 if fein else 2); T0 = (lambda t: t) if fein else (lambda t: 0.); GL = GLAS if fein else 26
    # Frontmaske: dunkles Feld mit Scheibe, darunter Waben-Grill und Leuchtband
    ws = rund(sg.Polygon([(-1.17, 1.98), (1.17, 1.98), (1.12, 2.98), (-1.12, 2.98)]), .07); h.feld(ws.buffer(.03), PR_V, VO, 1, T0(.003)); h.feld(ws.buffer(-.03), PR_V, VO, GL, T0(.004), 1)
    blende = rund(sg.Polygon([(-1.05, 3.05), (1.05, 3.05), (.98, 3.22), (-.98, 3.22)]), .04); h.feld(blende, PR_V, VO, 1, T0(.004)); 
    gr = rund(sg.Polygon([(-.80, 1.10), (.80, 1.10), (.92, 1.80), (-.92, 1.80)]), .06)
    if fein: h.feld(gr.buffer(.018), PR_V, VO, 27, -.004)
    h.feld(gr, PR_V, VO, 1, T0(.03), 2)
    if fein:
        for i in range(6):
            y = 1.15 + i * .108; w = .80 + (y - 1.10) / .70 * .12 - .03; X = np.linspace(-w, w, 9); zf = lambda x, yy: .075 * (x / 1.25) ** 2 + max(0, yy - 1.75) * .085; b.loft([[(x, y, zf(x, y) + .026), (x, y + .008, zf(x, y) - .004), (x, y + .040, zf(x, y) - .010), (x, y + .062, zf(x, y) + .026)] for x in X], 1 if i % 2 else 2, glatt=30)
    # Seitenfenster, Tuer, Klappen
    sf = rund(sg.Polygon([(.42, 1.98), (1.22, 1.98), (1.22, 2.88), (.52, 2.92)]), .06); h.feld(sf, PR_S, LR, 1, T0(.003)); h.feld(sf.buffer(-.025), PR_S, LR, GL, T0(.005), 9)
    loecher(h, [1.42], .50, .62, fein); h.feld(sg.box(-1.3, .9, 3, 1.13), PR_S, lambda V, N: (np.abs(N[:, 0]) > .4) & (V[:, 1] < 1.2), 2, T0(.004)) if stufe < 2 else 0
    if fein:
        h.naht(LS([(.30, 1.05), (.30, 1.9), (.44, 3.0), (1.30, 3.0), (1.30, 1.16)]), PR_S, LR, .008, .012); h.naht(rund(sg.box(1.50, 1.35, 2.12, 1.85), .03).exterior, PR_S, LR, .006, .01); h.naht(LS([(-1.2, 1.89), (1.2, 1.89)]), PR_V, VO, .007, .012); h.naht(LS([(2.0, 1.1), (2.0, 3.6)]), PR_S, LR, .006)
    ein(b, h, {GLAS: 3, 1: 1})
    # Stossfaenger
    def fs(P): f = np.clip(1 - P[:, 2] / .5, 0, 1); P[:, 2] += .09 * (P[:, 0] / 1.25) ** 2 * f - .02; return P
    s = kiste((-1.25, .28, -.02), (1.25, .97, .78), (.10, .09, .12), .16 if fein else .5, fs, 4 if fein else 2); s.feld(rund(sg.box(-.62, .36, .62, .58), .03), PR_V, VO, 1, T0(.03)); s.feld(sg.box(-2, .2, 2, .355), PR_V, VO, 2)
    li = rund(sg.Polygon([(.70, .56), (1.12, .60), (1.17, .90), (.98, .90), (.66, .74)]), .03); s.feld(li, PR_V, lambda V, N: (N[:, 2] < -.3), 11, T0(.05)); s.feld(shapely.affinity.scale(li, -1, 1, origin=(0, 0)), PR_V, lambda V, N: (N[:, 2] < -.3), 11, T0(.05))
    ein(b, s, {11: 1})
    for s_ in (1, -1):
        if stufe < 2:
            for x, y, m, kn, q in ((.92, .69, 13, 0, .115), (1.055, .74, 13, 0, .085)): lampe(b, (s_ * x, y, .025 + .06 * x * x), (-1, 0, 0), (0, 1, 0), q, q, m, kn, .012, rund_=True)
            lampe(b, (s_ * .93, .845, .045), (-1, 0, 0), (0, 1, 0), .34, .022, 12, 0., .015); lampe(b, (s_ * 1.245, 1.02, .34), (0, 0, -s_), (0, 1, 0), .16, .05, 16, 2. if s_ > 0 else 1., .012)
        if fein:
            for x, y in ((.92, .69),): pass
            b.kasten((s_ * 1.02 - .20, .42, .06), (s_ * 1.02 + .18, .50, .11), 13, .02)
        # Spiegel: grosses Gehaeuse an zwei Armen
        b.kasten((s_ * 1.43 - .13, 1.98, .16), (s_ * 1.43 + .13, 2.72, .33), 2 if fein else 1, .05)
        if stufe < 2:
            b.tafel((s_ * 1.43, 2.45, .3315), (1, 0, 0), (0, 1, 0), .20, .42, 4); b.tafel((s_ * 1.43, 2.10, .3315), (1, 0, 0), (0, 1, 0), .20, .16, 4)
            for y in (2.05, 2.66): b.rohr([(s_ * 1.15, y - .05 if y > 2.3 else y, .36), (s_ * 1.34, y, .28)], .025, 2, 6)
        b.kasten((s_ * 1.18 - .05, .30, .72), (s_ * 1.18 + .05, .44, 1.0), 2, .01) if stufe < 2 else 0
        for i, y in enumerate((.42, .70)): b.kasten((s_ * 1.10 - .13, y, .50), (s_ * 1.10 + .13, y + .03, .80), 27) if fein else 0
        if fein: b.rohr([(s_ * 1.262, 1.30, .36), (s_ * 1.30, 1.35, .36), (s_ * 1.30, 1.80, .36), (s_ * 1.262, 1.85, .36)], .014, 4, 6); b.kasten((s_ * 1.245 - .02, 1.60, 1.10), (s_ * 1.245 + .02, 1.635, 1.28), 2, .008)
    # Dachspoiler
    if stufe < 2:
        S = [[(-.95 * f, y0, z), (-.95 * f, y1, z), (-.75 * f, y1 + .03, z), (.75 * f, y1 + .03, z), (.95 * f, y1, z), (.95 * f, y0, z)] for z, y0, y1, f in ((.62, 3.70, 3.74, .85), (1.1, 3.70, 3.90, .98), (1.7, 3.72, 4.02, 1.05), (2.30, 3.72, 4.06, 1.08))]; b.loft(S, 0, glatt=40)
        for s_ in (1, -1): b.loft([[(s_ * 1.20, 1.15, 2.2), (s_ * 1.205, 3.72, 2.2), (s_ * 1.17, 3.72, 2.2), (s_ * 1.16, 1.15, 2.2)], [(s_ * 1.22, 1.15, 2.66), (s_ * 1.20, 3.80, 2.66), (s_ * 1.17, 3.80, 2.66), (s_ * 1.18, 1.15, 2.66)]], 0, glatt=30)
        for x in (-.7, -.35, 0, .35, .7): lampe(b, (x, 3.60, .20 + .0), (-1, 0, 0), (0, 1, 0), .07, .025, 16, 0., .06) if fein else 0
    # Sonnenblende
    if stufe < 2: b.loft([[(x, 3.02, .075 * (x / 1.25) ** 2 + .09), (x, 2.93, .075 * (x / 1.25) ** 2 - .15 + .05 * abs(x / 1.02) ** 6), (x, 2.90, .075 * (x / 1.25) ** 2 - .14 + .05 * abs(x / 1.02) ** 6), (x, 2.985, .075 * (x / 1.25) ** 2 + .09)] for x in (-1.03, -1.0, -.8, -.4, 0, .4, .8, 1.0, 1.03)], 26, glatt=20)
    # Rahmen, Tanks, Kotfluegel, Sattelplatte
    for s_ in (1, -1):
        b.kasten((s_ * .42 - .04, .72, .9), (s_ * .42 + .04, .98, 5.9), 2)
        if stufe < 2:
            z0, z1 = 2.42, 3.66; q = shapely.affinity.translate(rund(sg.box(-.30, -.31, .30, .31), .11), s_ * .93, .66); C = np.array(q.exterior.coords)[:-1]; b.loft([[(x, y, z) for x, y in C] for z in (z0, z1)], 27 if s_ > 0 else 2, glatt=35)
            if fein: [b.kasten((s_ * .93 - .315, .345, z - .02), (s_ * .93 + .315, .975, z + .02), 1) for z in (2.7, 3.38)]; b.rohr([(s_ * 1.10, .97, 2.62), (s_ * 1.10, 1.03, 2.62)], .055, 1, 12)
        b.kasten((s_ * .93 - .30, .28, 2.35), (s_ * .93 + .30, .36, 3.72), 0 if stufe < 2 else 2, .02)
        w = np.linspace(.15, np.pi - .15, 9 if fein else 5); S = [[(s_ * x, .5 + (.60 + d) * math.sin(a), 4.62 + (.60 + d) * math.cos(a)) for x, d in ((.62, 0), (1.24, 0), (1.24, .025), (.62, .025))] for a in w]; b.loft(S, 2, glatt=40) if stufe < 2 else 0
        lampe(b, (s_ * .92, .76, 5.90), (1, 0, 0), (0, 1, 0), .36, .11, 15, 0., .03); lampe(b, (s_ * 1.13, .76, 5.905), (1, 0, 0), (0, 1, 0), .10, .11, 16, 2. if s_ > 0 else 1., .03) if stufe < 2 else 0
        if fein: b.kasten((s_ * .93 - .30, .20, 5.28), (s_ * .93 + .30, .62, 5.29), 3)
    b.kasten((-1.2, .68, 5.84), (1.2, .84, 5.90), 2, .01); b.kasten((-.46, 1.02, 4.20), (.46, 1.13, 5.05), 2, .04); b.kasten((-.42, .98, 2.3), (.42, 1.02, 5.8), 10)
    if stufe < 2: b.kasten((-.65, 1.05, 2.45), (.65, 2.6, 2.62), 2, .03); b.dreh([(-1.0, .10), (1.0, .10)], 10, 8); b.kasten((-.9, .28, 1.2), (.9, .9, 2.4), 10)
    if fein:
        for i, x in enumerate((-.22, 0, .22)):
            w = np.linspace(0, 10 * np.pi, 60); b.rohr([(x + .035 * math.cos(a), 1.62 - .25 * math.sin(np.pi * t) + .035 * math.sin(a), 2.62 + .55 * t) for a, t in zip(w, np.linspace(0, 1, 60))], .008, (28, 3, 25)[i], 4)
        b.kasten((-1.05, 1.0, .20), (1.05, 1.06, 2.2), 9); [sitz(b, x, 1.28, 1.25, .54, .70, neig=8) for x in (-.62, .62)]; cockpit(b, 1.05, 1.92, .20, .52); lenkrad(b, -.62, 1.92, .84, .235, 52); b.kasten((-1.12, 1.55, 1.62), (1.12, 1.75, 2.18), 8, .05); wischer_grade(b, .16)
        for s_ in (1, -1): b.kasten((s_ * 1.14 - .02, 1.1, .3), (s_ * 1.14 + .02, 1.94, 2.2), 9)
    if stufe < 2: kennzeichen(b, (0, .47, -.035), (0, 0, -1), traeger=fein); kennzeichen(b, (0, .60, 5.90), (0, 0, 1), traeger=fein)
    return b, dict(L=5.95, B=2.5, H=4.05, achsen=[1.42, 4.62], rad=(.50, .30, 22.5), spur=[1.02, .92], zwilling=[1], sattel=4.62)
def wischer_grade(b, z):
    for x in (-.55, .45): b.rohr([(x - .42, 2.03, z - .10), (x, 2.045, z - .135), (x + .42, 2.06, z - .10)], .008, 2, 5); b.rohr([(x + .1, 1.93, z - .10), (x, 2.05, z - .125)], .011, 2, 5)

# ================================================================= Auflieger
def auflieger(stufe=0):
    b = Bau(); fein = stufe == 0; L = 13.62; y0, y1 = 1.18, 3.98
    # Plane links/rechts mit leichtem Bauch zwischen den Rungen, Werbung aus dem Folienbild
    for s_ in (1, -1):
        n = 40 if fein else (8 if stufe == 1 else 1); Z = np.linspace(.03, L - .03, n + 1); m = 5 if fein else 1; Y = np.linspace(y0 + .10, y1 - .05, m + 1); a = .018 * np.abs(np.sin(Z / L * np.pi * 6)) if n > 1 else 0 * Z; P = np.array([[s_ * (1.262 + (a[i] * math.sin(np.pi * (y - y0) / (y1 - y0)) if n > 1 else 0)), y, z] for i, z in enumerate(Z) for y in Y]); I = np.arange(len(P)).reshape(n + 1, m + 1); q = np.stack([I[:-1, :-1], I[1:, :-1], I[1:, 1:], I[:-1, 1:]], -1).reshape(-1, 4); F = np.concatenate([q[:, :3], q[:, [0, 2, 3]]]); u = P[:, 2] / L if s_ < 0 else 1 - P[:, 2] / L; uv = uv_feld('plane1', u, (y1 - .05 - P[:, 1]) / (y1 - y0 - .15)); f = np.cross(P[F[0, 1]] - P[F[0, 0]], P[F[0, 2]] - P[F[0, 0]]); b.netz(P, F if f[0] * s_ > 0 else F[:, ::-1], 23, uv=uv, glatt=60)
        if fein:
            for i in range(27): z = .28 + i * .50; b.kasten((s_ * 1.27 - .006, y0 + .02, z - .012), (s_ * 1.27 + .012, y0 + .30, z + .012), 1); b.kasten((s_ * 1.274 - .008, y0 + .10, z - .02), (s_ * 1.274 + .016, y0 + .15, z + .02), 27)
        b.kasten((s_ * 1.24 - .03, y0 - .06, .02), (s_ * 1.24 + .03, y0 + .08, L), 27); b.kasten((s_ * 1.235 - .03, y1 - .08, .02), (s_ * 1.235 + .03, y1, L), 27)
        # Seitenanfahrschutz, Begrenzungsleuchten
        if stufe < 2:
            for y in (.52, .80): b.kasten((s_ * 1.20 - .015, y, 3.4), (s_ * 1.20 + .015, y + .10, 8.3), 27)
            for z in (3.6, 5.8, 8.1): b.kasten((s_ * 1.17 - .02, .48, z), (s_ * 1.17 + .02, 1.15, z + .06), 2)
            for z in (1.2, 4.0, 6.8, 9.6, 12.6): lampe(b, (s_ * 1.268, y0 + .0, z), (0, 0, -s_), (0, 1, 0), .09, .035, 16, 0., .012)
            # Kotfluegel je Achse
            for z in (8.95, 10.26, 11.57):
                w = np.linspace(.35, np.pi - .35, 7); b.loft([[(s_ * x, .5 + (.57 + d) * math.sin(a), z + (.57 + d) * math.cos(a)) for x, d in ((.80, 0), (1.22, 0), (1.22, .02), (.80, .02))] for a in w], 2, glatt=40)
    b.kasten((-1.25, y0 - .05, 0), (1.25, y0 + .04, L), 2); b.kasten((-1.25, y0, -.02), (1.25, y1, .05), 0 if 0 else 27, .02); b.kasten((-1.25, y1 - .03, .02), (1.25, y1 + .015, L), 23 if 0 else 2)
    if stufe < 2:
        # Dach: Plane mit Spriegeln
        P = []; Z = np.linspace(.02, L, 12); 
        b.loft([[(-1.24, y1, z), (-.8, y1 + .03, z), (0, y1 + .045 - (.015 if i % 2 else 0), z), (.8, y1 + .03, z), (1.24, y1, z)] for i, z in enumerate(Z)], 25 if 0 else 2, zu=False, deckel=False, glatt=60)
    # Heck: Tueren, Stangenschloesser, Unterfahrschutz, Leuchten
    for s_ in (1, -1):
        b.kasten((s_ * .62 - .60, y0 + .08, L - .02), (s_ * .62 + .60, y1 - .05, L + .045), 29, .012)
        if stufe < 2:
            q = uvk('tuer1'); b.tafel((s_ * .62, 2.95, L + .047), (1, 0, 0), (0, 1, 0), .9, .9, 23, uv=q)
            for x in (.20, .40, .84, 1.04): b.rohr([(s_ * x, y0 + .04, L + .075), (s_ * x, y1 - .02, L + .075)], .016, 27, 6 if fein else 4); b.kasten((s_ * x - .03, 1.75, L + .06), (s_ * x + .03, 1.83, L + .10), 27) if fein else 0
        lampe(b, (s_ * .95, .98, L + .02), (1, 0, 0), (0, 1, 0), .38, .12, 15, 0., .035); lampe(b, (s_ * 1.20, .98, L + .02), (1, 0, 0), (0, 1, 0), .09, .12, 16, 2. if s_ > 0 else 1., .035)
        if stufe < 2: b.tafel((s_ * .90, .60, L - .078), (1, 0, 0), (0, 1, 0), .5, .10, 21); lampe(b, (s_ * 1.18, y1 - .02, L + .05), (1, 0, 0), (0, 1, 0), .08, .04, 14, 0., .012)
        b.kasten((s_ * .48 - .05, .90, 1.2), (s_ * .48 + .05, y0 - .04, L - .1), 2)
        if stufe < 2: b.kasten((s_ * .62 - .06, .42, 2.62), (s_ * .62 + .06, 1.1, 2.74), 2); b.kasten((s_ * .62 - .13, .38, 2.55), (s_ * .62 + .13, .42, 2.81), 2)
    b.kasten((-1.22, .48, L - .18), (1.22, .68, L - .08), 2); b.kasten((-1.24, .86, L - .08), (1.24, 1.12, L + .02), 2)
    if stufe < 2:
        kennzeichen(b, (0, .99, L + .035), (0, 0, 1), traeger=fein); b.kasten((-.9, .62, 5.0), (.9, 1.08, 5.05), 2); b.kasten((-1.0, .50, 6.4), (-.55, 1.05, 7.7), 2, .03); [b.dreh([(-1.0, .07), (1.0, .07)], 10, 8) for z in ()]
        for z in (8.95, 10.26, 11.57):
            with b.an(T(0, .5, z)): b.dreh([(-1.0, .07), (1.0, .07)], 10, 8)
    return b, dict(L=L, B=2.55, H=4.03, achsen=[8.95, 10.26, 11.57], rad=(.50, .37, 22.5), spur=[1.02] * 3, zapfen=1.55)

# ================================================================= Linienbus
def bus(stufe=0):
    b = Bau(); fein = stufe == 0; L = 12.05; T0 = (lambda t: t) if fein else (lambda t: 0.); GL = GLAS if fein else 26; Z1, Z2 = 2.72, 8.62; RR = .56
    def form(P):
        x, y, z = P.T; f = np.clip(1 - z / 1.2, 0, 1) ** 1.5; P[:, 2] += f * (.16 * (x / 1.27) ** 2 + np.clip(y - 1.1, 0, 9) * .10 + np.clip(y - 2.5, 0, 9) ** 2 * .35); g = np.clip((z - L + .8) / .8, 0, 1); P[:, 2] -= g * (.05 * (x / 1.27) ** 2 + np.clip(y - 1.6, 0, 9) * .05); P[:, 0] *= 1 - .028 * np.clip((y - 1.2) / 1.8, 0, 1); return P
    h = kiste((-1.275, .30, 0), (1.275, 3.02, L), (.15, .15, .17), .22 if fein else .7, form, 5 if fein else 2)
    # Front: eine Glasflaeche bis zur Zielanzeige
    ws = rund(sg.Polygon([(-1.19, 1.08), (1.19, 1.08), (1.17, 2.86), (-1.17, 2.86)]), .10); h.feld(ws, PR_V, VO, 1, T0(.003)); h.feld(rund(sg.box(-1.13, 1.14, 1.13, 2.44), .08), PR_V, VO, GL, T0(.005), 1)
    h.feld(rund(sg.box(-1.0, .42, 1.0, .72), .06), PR_V, VO, 1, T0(.02), 2) if stufe < 2 else 0
    hs = rund(sg.box(-1.08, 1.62, 1.08, 2.80), .08); h.feld(hs, PR_V, HI, 1, T0(.003)); h.feld(hs.buffer(-.05), PR_V, HI, GL if stufe else 26, T0(.004), 3)
    # Seitenband
    band = lambda z0, z1, y0=1.16, y1=2.66: rund(sg.box(z0, y0, z1, y1), .07)
    h.feld(band(1.75, L - .32), PR_S, R_, 1, T0(.003)); h.feld(band(.42, L - .32), PR_S, L_, 1, T0(.003))
    fz = [(.55, 1.55), (1.75, 3.25), (3.31, 4.85), (4.91, 6.45), (6.51, 8.05), (8.11, 9.65), (9.71, L - .45)]
    for i, (a, c) in enumerate(fz): h.feld(rund(sg.box(a, 1.22, c, 2.60), .05), PR_S, L_, GL, T0(.005), 4 + i)
    for i, (a, c) in enumerate([(1.86, 3.25), (3.31, 4.70), (6.35, 8.05), (8.11, 9.65), (9.71, L - .45)]): h.feld(rund(sg.box(a, 1.22, c, 2.60), .05), PR_S, R_, GL, T0(.005), 12 + i)
    for i, (a, c) in enumerate(((.46, 1.62), (4.86, 6.18))):                      # Tueren: zwei Fluegel fast ganz aus Glas
        h.feld(rund(sg.box(a, .42, c, 2.66), .05), PR_S, R_, 1, T0(.018)); m = (a + c) / 2
        for j, (u, v) in enumerate(((a + .05, m - .025), (m + .025, c - .05))): h.feld(rund(sg.box(u, .54, v, 2.56), .05), PR_S, R_, GL, T0(.022), 20 + i * 2 + j)
    loecher(h, [Z1, Z2], .48, RR, fein); h.feld(sg.box(-9, .2, 20, .40), PR_S, LR, 2) if stufe < 2 else 0
    # Lackband unten in zweiter Farbe, Klappen hinten
    if stufe < 2: h.feld(sg.box(-2, .39, 14, .60), PR_S, LR, 29, 0., nur=[0]); h.feld(sg.box(-3, .2, 3, .60), PR_V, HI, 29, 0., nur=[0])
    if fein:
        for m in (LR,):
            for q in ((8.0, 1.05, L - .3), (3.45, 1.05, 4.7), (6.35, 1.05, 7.9)): h.naht(LS([(q[0] + (1.3 if q[0] == 8. else 0), .62), (q[0] + (1.3 if q[0] == 8. else 0), q[1]), (q[2], q[1]), (q[2], .62)]), PR_S, m, .007)
        h.naht(rund(sg.box(-1.0, .70, 1.0, 1.50), .05).exterior, PR_V, HI, .008); h.naht(LS([(-1.3, .95), (1.3, .95)]), PR_V, VO, .007)
        h.feld(rund(sg.box(-.82, .76, .82, 1.32), .03), PR_V, HI, 1, .02, 30); [b.loft([[(x, y, L - .02 - .05 * (x / 1.27) ** 2), (x, y + .012, L + .004 - .05 * (x / 1.27) ** 2), (x, y + .05, L - .02 - .05 * (x / 1.27) ** 2)] for x in np.linspace(-.80, .80, 7)], 0, glatt=30) for y in np.arange(.785, 1.28, .066)]
    ein(b, h, {GLAS: 3, 1: 1})
    q = uvk('bus'); zf = lambda y, x=0: .16 * (x / 1.27) ** 2 + (y - 1.1) * .10 + max(0, y - 2.5) ** 2 * .35
    b.loft([[(x, 2.50, zf(2.5) - .012 + .0 * x), (x, 2.79, zf(2.79) - .012)] for x in (-.9, .9)], 32, zu=False, deckel=False) if 0 else b.tafel((0, 2.645, zf(2.645) - .010), (-1, 0, 0), (0, 1, .13), 1.75, .26, 32, uv=q, kanal=7.)
    if stufe < 2: b.tafel((1.262, 2.50, 2.35), (0, 0, -1), (-.028, 1, 0), .95, .18, 32, uv=q, kanal=7.); q2 = uvk('busseite'); [b.tafel((s_ * 1.2795, .84, 7.1 if s_ < 0 else 7.12), (0, 0, -s_), (0, 1, 0), 1.75, .36, 19, uv=q2) for s_ in (1, -1)]; b.tafel((0, 2.62, L - .062), (1, 0, 0), (0, 1, .05), .6, .14, 32, uv=q, kanal=7.)
    for s_ in (1, -1):
        for x, y, r, m, kn in ((.96, .82, .15, 13, 0.), (.78, .80, .11, 13, 0.)): lampe(b, (s_ * x, y, .012 + .155 * (x / 1.27) ** 2), (-1, 0, 0), (0, 1, 0), r, r, m, kn, .012, rund_=stufe < 2)
        if stufe < 2: lampe(b, (s_ * .90, .925, .10), (-1, 0, 0), (0, 1, 0), .42, .022, 12, 0., .02); lampe(b, (s_ * 1.10, .80, .115), (-1, 0, -.2 * s_), (0, 1, 0), .08, .10, 16, 2. if s_ > 0 else 1., .018)
        for y, m, kn in ((1.20, 16, 2. if s_ > 0 else 1.), (1.05, 15, 0.), (.90, 14, 0.), (.76, 17, 0.)): lampe(b, (s_ * 1.12, y, L - .045), (1, 0, 0), (0, 1, 0), .13, .125, m, kn, .02, rund_=stufe == 0)
        # Spiegelarme wie Fuehler
        if stufe < 2:
            z0 = .22; b.rohr([(s_ * 1.02, 2.86, .32), (s_ * 1.20, 2.84, .02), (s_ * 1.36, 2.66, -.16), (s_ * 1.36, 2.45, -.16)], .032, 1, 7); b.kasten((s_ * 1.36 - .12, 2.02, -.22), (s_ * 1.36 + .12, 2.48, -.08), 1, .045); b.tafel((s_ * 1.36, 2.26, -.0785), (1, 0, 0), (0, 1, 0), .18, .38, 4)
        for i in range(5 if stufe < 2 else 0): z = 1.9 + i * 2.2; lampe(b, (s_ * 1.277, .66, z), (0, 0, -s_), (0, 1, 0), .07, .03, 16, 0., .008)
    for z in (Z1, Z2):
        if stufe < 2: radkasten(b, z, .48, RR, 1.275, .62, 14 if fein else 7)
    [b.kasten((-w, .30, a), (w, .34, c), 10) for a, c, w in ((.3, Z1 - RR, 1.2), (Z1 - RR, Z1 + RR, .64), (Z1 + RR, Z2 - RR, 1.2), (Z2 - RR, Z2 + RR, .64), (Z2 + RR, L - .3, 1.2))]
    if stufe < 2: b.kasten((-.75, 3.0, 3.2), (.75, 3.20, 5.8), 0, .08); b.kasten((-.6, 3.0, 9.2), (.6, 3.12, 10.8), 2, .05); kennzeichen(b, (0, .52, -.012 if 0 else .004), (0, 0, -1), traeger=fein); kennzeichen(b, (0, .66, L + .004), (0, 0, 1), traeger=fein)
    if fein:                                                                    # Innenraum
        [b.kasten((-w, .36, a), (w, .39, c), 9) for a, c, w in ((.5, Z1 - RR, 1.2), (Z1 - RR, Z1 + RR, .64), (Z1 + RR, Z2 - RR, 1.2), (Z2 - RR, Z2 + RR, .64), (Z2 + RR, L - .35, 1.2))]; b.kasten((-1.18, 2.72, .8), (1.18, 2.76, L - .35), 9)
        q = uvk('stoff')
        for i in range(10):
            z = 2.2 + i * .92
            for x in ((-.86, -.42, .42, .86) if not (4.6 < z < 6.6) else (-.86, -.42)):
                y = .39 if z < 7.6 else .62; b.kasten((x - .21, y + .36, z), (x + .21, y + .44, z + .42), 8, .03); b.kasten((x - .21, y + .42, z + .38), (x + .21, y + 1.02, z + .46), 8, .035); b.kasten((x - .17, y, z + .15), (x + .17, y + .36, z + .25), 9)
        [b.kasten((-w, .39, a), (w, .62, c), 9) for a, c, w in ((7.5, Z2 - RR, 1.2), (Z2 - RR, Z2 + RR, .64), (Z2 + RR, L - .35, 1.2))]
        for z in (1.9, 3.9, 5.0, 6.2, 8.2, 9.9):
            for s_ in (.30, -.30): b.rohr([(s_, .39, z), (s_, 2.74, z)], .018, 33, 6)
        for s_ in (.45, -.45): b.rohr([(s_, 2.05, 1.8), (s_, 2.05, L - .8)], .016, 33, 6)
        b.kasten((-1.2, .39, .25), (-.10, 1.02, .62), 9, .05); lenkrad(b, -.66, 1.18, .80, .235, 62); sitz(b, -.66, 1.42, .78, .5, .66, neig=8); b.kasten((-1.15, .39, 1.62), (-.12, 1.35, 1.66), 9)
        for x in (-.55, .55): b.rohr([(x - .45, 1.20, .02 + .155 * ((abs(x) - .1) / 1.27) ** 2), (x, 1.21, .00), (x + .45, 1.23, .03 + .155 * ((abs(x) + .3) / 1.27) ** 2)], .009, 2, 5)
    return b, dict(L=L, B=2.55, H=3.2, achsen=[Z1, Z2], rad=(.48, .28, 22.5), spur=[1.10, 1.02], zwilling=[1])

# ================================================================= Traktor
def traktorrad(r, br, zoll, stufe=0, farbe=29):
    b = Bau(); h = br / 2; rr = zoll * .0127; n = 20 if stufe == 0 else 12; b.dreh([(-h * .75, rr), (-h, rr + (r - rr) * .45), (-h * .92, r - .06), (-h * .5, r - .035), (h * .5, r - .035), (h * .92, r - .06), (h, rr + (r - rr) * .45), (h * .75, rr)], 3, 36 if stufe == 0 else 14, hart=35)
    if stufe == 0:                                                               # Stollen in V-Form
        for i in range(n):
            for s_ in (1, -1):
                a = 2 * math.pi * (i + (.5 if s_ > 0 else 0)) / n; S = []
                for t in np.linspace(0, 1, 4):
                    x = s_ * (.02 + (h * .99 - .02) * t); w = a + .30 * t * (2 * math.pi / n) * 1.6 + .04 * t; g = r - .045 - .045 * max(0, t - .6) / .4; k = r - .055 * max(0, t - .72) / .28; dw = .026 / r * (1 + .6 * t); S.append([(x, q * math.cos(v), q * math.sin(v)) for q, v in ((g, w - dw * 1.4), (k, w - dw), (k, w + dw), (g, w + dw * 1.4))])
                b.loft(S, 3, glatt=20)
    b.dreh([(h * .76, rr + .005), (h * .82, rr - .01), (h * .55, rr * .93), (h * .10, rr * .86), (h * .05, rr * .45), (h * .30, rr * .40), (h * .34, .0)], farbe, 28 if stufe == 0 else 12, hart=25); b.dreh([(-h * .74, rr), (-h * .74, 0)], 10, 14)
    if stufe == 0:
        for i in range(8): a = i * math.pi / 4; b.rohr([(h * .28, rr * .33 * math.cos(a), rr * .33 * math.sin(a)), (h * .40, rr * .33 * math.cos(a), rr * .33 * math.sin(a))], .018, 27, 6)
    return b
def traktor(stufe=0):
    b = Bau(); fein = stufe == 0; T0 = (lambda t: t) if fein else (lambda t: 0.); ZV, ZH = .98, 3.52
    def form(P): x, y, z = P.T; f = np.clip(1 - z / 1.9, 0, 1); P[:, 1] -= f ** 2 * .16 * np.clip((y - 1.0) / .6, 0, 1); P[:, 2] += .10 * (x / .4) ** 2 * np.clip(1 - z / .5, 0, 1) + np.clip(1 - z / .6, 0, 1) * np.clip(y - 1.1, 0, 1) * .22; P[:, 0] *= 1 - .13 * f; return P
    h = kiste((-.43, .92, .10), (.43, 1.74, 2.05), (.10, .12, .10), .10 if fein else .3, form, 5 if fein else 2); h.feld(rund(sg.Polygon([(-.27, .98), (.27, .98), (.30, 1.36), (-.30, 1.36)]), .04), PR_V, VO, 1, T0(.02))
    if fein:
        for i in range(8): h.feld(rund(sg.box(-.25, 1.01 + i * .042, .25, 1.025 + i * .042), .004), PR_V, VO, 2, .006, i + 1)
    h.feld(rund(sg.Polygon([(.55, 1.02), (1.75, 1.02), (1.75, 1.40), (.75, 1.34)]), .05), PR_S, LR, 1, T0(.012)); 
    if fein:
        for i in range(9): h.feld(rund(sg.box(.8, 1.06 + i * .032, 1.7, 1.074 + i * .032), .004), PR_S, LR, 2, .003, i + 1)
        h.naht(LS([(.2, .985), (2.0, .985)]), PR_S, LR, .007)
    ein(b, h, {1: 1})
    for s_ in (1, -1):
        lampe(b, (s_ * .22, 1.43, .245), (-1, 0, 0), (0, 1, .25), .17, .085, 13, 0., .02); lampe(b, (s_ * .62, 1.62, 2.02), (-1, 0, 0), (0, 1, 0), .10, .06, 16, 2. if s_ > 0 else 1., .03) if stufe < 2 else 0
    # Motorblock, Getriebe, Achsen
    b.kasten((-.28, .55, .55), (.28, 1.0, 3.6), 2, .05); b.kasten((-.24, .5, .3), (.24, .95, .75), 2, .04); b.kasten((-.75, .52, ZV - .09), (.75, .70, ZV + .09), 2, .03); b.kasten((-.70, .66, ZH - .16), (.70, 1.02, ZH + .16), 2, .05)
    if stufe < 2:
        b.kasten((-.35, .50, .02), (.35, .95, .26), 2, .04); [b.kasten((x - .02, .5, -.10), (x + .02, .95, .06), 2) for x in (-.3, -.18, -.06, .06, .18, .3)]
        b.rohr([(.50, 1.35, 1.78), (.50, 2.75, 1.78)], .045, 27, 10); b.rohr([(.50, 1.55, 1.78), (.50, 2.35, 1.78)], .075, 1, 12); b.rohr([(.50, 2.72, 1.78), (.50, 2.84, 1.85)], .045, 27, 10)
        for s_ in (1, -1): b.kasten((s_ * .55 - .22, .52, 2.02), (s_ * .55 + .22, .98, 2.75), 2, .05); [b.kasten((s_ * .92 - .16, .48 + i * .26, 2.05), (s_ * .92 + .16, .51 + i * .26, 2.42), 27) for i in range(3)]
    # Kabine: Boden, Saeulen, Glas, Dach
    y0, y1 = 1.06, 2.72; b.kasten((-.80, y0 - .06, 2.05), (.80, y0, 3.75), 2, .02); E = [(.60, 2.08), (.86, 2.72), (.86, 3.40), (.76, 3.86)]; O = [(.62, 2.26), (.80, 2.74), (.80, 3.40), (.72, 3.72)]
    for s_ in (1, -1):
        for (xu, zu), (xo, zo) in zip(E, O): b.rohr([(s_ * xu, y0, zu), (s_ * xo, y1, zo)], .035, 1, 8 if fein else 4)
        for i in range(3): A, B_, C, D_ = np.array([s_ * E[i][0], y0 + .02, E[i][1]]), np.array([s_ * E[i + 1][0], y0 + .02, E[i + 1][1]]), np.array([s_ * O[i + 1][0], y1, O[i + 1][1]]), np.array([s_ * O[i][0], y1, O[i][1]]); q = [A, B_, C, D_] if s_ < 0 else [B_, A, D_, C]; (b.netz(q, [(0, 1, 2), (0, 2, 3)], GLAS if fein else 26), b.netz(np.array(q)[::-1], [(0, 1, 2), (0, 2, 3)], GLAS) if fein else 0)
        # Kotfluegel hinten
        w = np.linspace(-.05, np.pi * .93, 13 if fein else 6); S = [[(s_ * x, .92 + (r) * math.sin(a), ZH - r * math.cos(a)) for x, r in ((.72, .98), (1.20, .98), (1.23, .965), (1.23, .93), (1.20, .95), (.72, .95))] for a in w]; b.loft(S, 0, glatt=35); b.netz([(s_ * .74, .92 + q * math.sin(a), ZH - q * math.cos(a)) for a in w for q in (.55, .96)], [f for i in range(len(w) - 1) for f in ((2 * i, 2 * i + 1, 2 * i + 3), (2 * i, 2 * i + 3, 2 * i + 2))], 2) if stufe < 2 else 0
        lampe(b, (s_ * 1.02, 1.55, 4.27), (1, 0, 0), (0, 1, -.4), .16, .09, 15, 0., .03); lampe(b, (s_ * 1.16, 1.55, 4.26), (1, 0, 0), (0, 1, -.4), .07, .09, 16, 2. if s_ > 0 else 1., .03)
        if stufe < 2:
            w = np.linspace(.2, np.pi * .8, 7); b.loft([[(s_ * x, .64 + r * math.sin(a), ZV - r * math.cos(a)) for x, r in ((.70, .73), (1.12, .73), (1.12, .705), (.70, .705))] for a in w], 2, glatt=35)
            b.rohr([(s_ * .66, 2.50, 2.16), (s_ * 1.05, 2.48, 2.0), (s_ * 1.05, 2.40, 2.0)], .015, 1, 6); b.kasten((s_ * 1.05 - .10, 2.02, 1.96), (s_ * 1.05 + .10, 2.40, 2.03), 1, .03); b.tafel((s_ * 1.05, 2.21, 2.0315), (1, 0, 0), (0, 1, 0), .16, .32, 4)
    for q in ([(.60, y0, 2.08), (-.60, y0, 2.08), (-.62, y1, 2.26), (.62, y1, 2.26)], [(-.76, y0, 3.86), (.76, y0, 3.86), (.72, y1, 3.72), (-.72, y1, 3.72)]): b.netz(q, [(0, 1, 2), (0, 2, 3)], GLAS if fein else 26); b.netz(np.array(q)[::-1], [(0, 1, 2), (0, 2, 3)], GLAS) if fein else 0
    d = kiste((-.90, 2.70, 2.0), (.90, 2.94, 3.95), (.14, .09, .14), .3, lambda P: P * 1., 4 if fein else 2); ein(b, d)
    if stufe < 2:
        for s_ in (1, -1): [lampe(b, (s_ * x, 2.80, 1.99), (-1, 0, 0), (0, 1, 0), .12, .075, 13, 0., .02) for x in (.45, .68)]; lampe(b, (s_ * .6, 2.80, 3.955), (1, 0, 0), (0, 1, 0), .12, .075, 17, 0., .02)
        with b.an(T(-.62, 2.93, 3.7, rz=90)): b.dreh([(0, .06), (.03, .06), (.035, .05), (.12, .048), (.14, .035), (.145, 0)], 16, 14, hart=30, kanal=10.)
        b.rohr([(0, .75, 3.7), (0, .62, 4.35)], .05, 2, 8); b.kasten((-.10, .55, 4.25), (.10, .72, 4.5), 2, .02); [b.rohr([(s_ * .38, .55, 3.75), (s_ * .42, .50, 4.6)], .035, 2, 6) for s_ in (1, -1)]; kennzeichen(b, (.55, 1.30, 4.40), (0, .2, 1), traeger=fein, breite=.40, hoehe=.088)
    if fein: sitz(b, 0, 3.35, 1.20, .52, .58, neig=8); lenkrad(b, 0, 1.78, 2.56, .20, 50); b.rohr([(0, 1.1, 2.3), (0, 1.75, 2.54)], .03, 9, 8); b.kasten((-.36, y0, 2.10), (.36, 1.72, 2.34), 9, .05); b.kasten((.34, 1.5, 2.9), (.50, 1.68, 3.4), 9, .04)
    return b, dict(L=4.6, B=2.45, H=3.05, achsen=[ZV, ZH], rad=(.62, .44, 28), rad_h=(.92, .56, 40), spur=[.90, .96])

# ================================================================= Anhaenger mit Stroh
def anhaenger(stufe=0):
    b = Bau(); fein = stufe == 0; L0 = 1.3; L = 6.5; y = 1.05
    b.kasten((-1.15, y - .10, L0), (1.15, y, L), 2, .01)
    for s_ in (1, -1):
        b.kasten((s_ * 1.14 - .025, y, L0), (s_ * 1.14 + .025, y + .55, L), 29, .008); b.kasten((s_ * .45 - .05, y - .26, L0), (s_ * .45 + .05, y - .10, L), 2)
        if stufe < 2:
            for z in np.linspace(L0 + .05, L - .05, 5): b.kasten((s_ * 1.17 - .03, y - .05, z - .04), (s_ * 1.17 + .03, y + .58, z + .04), 2)
            for yy in (.18, .36): b.kasten((s_ * 1.168 - .008, y + yy - .012, L0), (s_ * 1.168 + .008, y + yy + .012, L), 29)
        lampe(b, (s_ * .92, y - .18, L + .01), (1, 0, 0), (0, 1, 0), .22, .11, 15, 0., .03); lampe(b, (s_ * 1.08, y - .18, L + .01), (1, 0, 0), (0, 1, 0), .08, .11, 16, 2. if s_ > 0 else 1., .03)
        if stufe < 2: b.tafel((s_ * .62, y - .19, L + .012), (1, 0, 0), (0, 1, 0), .16, .14, 21); b.rohr([(s_ * .45, y - .22, L0 + .2), (s_ * .05, .62, .10)], .04, 2, 7)
    for z in (L0, L - .02): b.kasten((-1.15, y, z), (1.15, y + .55, z + .04), 29, .008)
    with b.an(T(0, .62, .04, ry=90)): b.dreh([(-.03, .05), (-.03, .09), (.03, .09), (.03, .05)], 2, 14)
    if stufe < 2:
        kennzeichen(b, (0, y - .20, L + .012), (0, 0, 1), traeger=fein)
        for z in (2.35, 5.35):
            with b.an(T(0, .48, z)): b.dreh([(-1.0, .05), (1.0, .05)], 2, 8)
            [b.kasten((s_ * .5 - .04, .50, z - .4), (s_ * .5 + .04, .56, z + .4), 2) for s_ in (1, -1)]; b.kasten((-.5, .55, z - .1), (.5, y - .2, z + .1), 2)
    rng = np.random.default_rng(4)                                               # Strohballen, leicht schief gestapelt
    for e in range(3):
        for i in range(4):
            for j in range(2 if e < 2 else 1):
                c = np.array([(-.54 if j == 0 else .54) if e < 2 else rng.uniform(-.1, .1), y + .27 + e * .50, L0 + .68 + i * 1.24 + (.3 if e == 2 else 0)])
                if e == 2 and i == 3: continue
                k = kiste((-.52, -.25, -.60), (.52, .25, .60), .07, .30 if fein else .9, None, 2 if fein else 1); nn = k.V.copy(); r2 = np.random.default_rng(e * 97 + i * 7 + j); w = r2.normal(0, 1, (3, 3)) * 9; k.V += k.N * (np.sin(nn @ w[0] * .5) * .015)[:, None] if fein else 0; k.normale()
                with b.an(T(*c, ry=rng.uniform(-4, 4), rx=rng.uniform(-2, 2))): b.netz(k.V, k.F, 34, k.N, uv=np.stack([nn[:, 2] + nn[:, 0] * .5, nn[:, 1] + nn[:, 0]], 1))
    return b, dict(L=L + .05, B=2.35, H=2.5, achsen=[2.35, 5.35], rad=(.48, .32, 22), spur=[.96, .96], deichsel=0.)

# ================================================================= Blitzer
def blitzkasten():
    """Fester Starenkasten auf Mast. Blick (Kamera) nach -z"""
    b = Bau(); b.dreh_y = None
    with b.an(T(0, 0, 0, rz=90)): b.dreh([(0, .16), (.012, .16), (.016, .145), (.02, .062), (1.62, .062)], 27, 24, hart=25); 
    h = kiste((-.21, 1.60, -.29), (.21, 2.36, .29), .028, .1, None, 4); h.feld(rund(sg.box(-.15, 2.06, .15, 2.28), .015), PR_V, VO, 1, .012); h.feld(rund(sg.box(-.13, 1.72, .13, 1.98), .015), PR_V, VO, 1, .012, 1); h.naht(rund(sg.box(-.24, 1.64, .24, 2.32), .02).exterior, PR_S, LR, .005)
    ein(b, h); b.kasten((-.25, 2.35, -.33), (.25, 2.385, .33), 27, .012); b.dreh
    with b.an(T(0, 1.85, -.283, ry=90)): b.dreh([(-.01, .075), (.02, .075), (.022, .06), (.004, .055)], 1, 24, hart=30); b.dreh([(.004, .055), (.012, .03), (.014, 0)], 13, 24, hart=60)
    b.tafel((0, 2.17, -.285), (-1, 0, 0), (0, 1, 0), .27, .19, 13, kanal=11.); q = uvk('blitz'); b.tafel((.2125, 2.02, .02), (0, 0, -1), (0, 1, 0), .30, .30, 19, uv=q); b.tafel((-.2125, 2.02, .02), (0, 0, 1), (0, 1, 0), .30, .30, 19, uv=q); b.kasten((.20, 1.70, .20), (.222, 1.76, .23), 1, .004)
    return b, dict(L=.6, B=.42, H=2.4, achsen=[], rad=(.1, .1, 4), mitte=0.)
def blitzstativ():
    """Mobiler Blitzer: Kasten auf Dreibein, Akku-Kiste, Blitzlampe"""
    b = Bau()
    for a in (20, 140, 260): w = math.radians(a); b.rohr([(0, .92, 0), (.42 * math.sin(w), .02, .42 * math.cos(w))], [.020, .014], 1, 8); b.rohr([(.42 * math.sin(w), .0, .42 * math.cos(w)), (.42 * math.sin(w), .04, .42 * math.cos(w))], .025, 3, 8); b.rohr([(0, .50, 0), (.22 * math.sin(w), .48, .22 * math.cos(w))], .007, 27, 6)
    b.rohr([(0, .45, 0), (0, 1.02, 0)], .022, 27, 10); h = kiste((-.16, 1.0, -.21), (.16, 1.32, .21), .022, .1, None, 4); h.feld(rund(sg.box(-.13, 1.04, .13, 1.28), .012), PR_V, VO, 1, .008); ein(b, h)
    with b.an(T(-.05, 1.16, -.206, ry=90)): b.dreh([(-.01, .06), (.03, .06), (.032, .048), (.006, .044)], 1, 24, hart=30); b.dreh([(.006, .044), (.014, 0)], 13, 24, hart=60)
    b.tafel((.085, 1.16, -.2035), (-1, 0, 0), (0, 1, 0), .06, .14, 28); b.kasten((-.20, 1.38, -.10), (.20, 1.56, .05), 1, .02); b.rohr([(0, 1.30, 0), (0, 1.40, 0)], .02, 27, 8); b.tafel((0, 1.47, -.1015), (-1, 0, 0), (0, 1, 0), .34, .13, 13, kanal=11.)
    with b.an(T(.55, 0, .15, ry=15)): b.kasten((-.20, 0, -.14), (.20, .28, .14), 2, .03); b.rohr([(-.08, .28, 0), (-.08, .33, 0), (.08, .33, 0), (.08, .28, 0)], .010, 1, 6)
    b.rohr([(.36, .10, .10), (.20, .03, .02), (.05, .08, .02), (.01, .5, .0), (0, .98, .02)], .008, 1, 5); return b, dict(L=.8, B=.8, H=1.6, achsen=[], rad=(.1, .1, 4), mitte=0.)

# ================================================================= Fahrer (Halbfigur)
def fahrer(b, x, y, z, haut=24, kleid=25, gross=1.):
    """Sitzende Halbfigur, Huefte bei (x, y, z), Haende am Lenkrad"""
    def oval(P, R, m, n=12):
        S = []; P = np.asarray(P, float)
        for i, (p, (rx, rz)) in enumerate(zip(P, R)): S.append([p + [rx * math.cos(a), 0, rz * math.sin(a)] for a in np.linspace(0, 2 * np.pi, n + 1)[:-1]])
        b.loft(S, m, glatt=70)
    with b.an(T(x, y, z, sx=gross)):
        oval([(0, 0, 0), (0, .12, .0), (0, .30, .03), (0, .44, .05), (0, .52, .055), (0, .56, .05)], [(.17, .13), (.18, .13), (.19, .125), (.21, .12), (.15, .09), (.06, .055)], kleid); oval([(0, .53, .045), (0, .62, .03)], [(.055, .055), (.055, .055)], haut, 8)
        w = np.linspace(-1, 1, 8); oval([(0, .735 + .135 * q, .015 - .012 * q) for q in w], [(.083 * math.sqrt(max(.02, 1 - q * q)) * (1 - .10 * (q < 0)), .105 * math.sqrt(max(.02, 1 - q * q))) for q in w], haut); w = np.linspace(-.1, 1, 6); oval([(0, .745 + .142 * q, .032 - .01 * q) for q in w], [(.090 * math.sqrt(max(.02, 1 - q * q)), .108 * math.sqrt(max(.02, 1 - q * q))) for q in w], 35)
        for s in (1, -1): b.rohr([(s * .20, .46, .05), (s * .27, .24, -.10), (s * .15, .32, -.36)], [.052, .045, .034], kleid, 8); b.rohr([(s * .15, .32, -.36), (s * .13, .34, -.43)], [.034, .03], haut, 8); b.rohr([(s * .09, .02, 0), (s * .13, .10, -.42), (s * .12, -.28, -.62)], [.085, .07, .055], kleid, 8)
