"""Pkw-Karosserie aus Linien (Schulter, Dachkante, Mitte) + Anbauteile. Alle Masse in Metern, z = 0 am Bug, x = rechts."""
from autos_netz import *
import shapely.ops as so
PR_S = np.array([[0, 0], [0, 1], [1, 0.]])          # Seite: (z, y)
PR_O = np.array([[1, 0], [0, 0], [0, 1.]])          # oben: (x, z)
PR_V = np.array([[1, 0], [0, 1], [0, 0.]])          # vorn/hinten: (x, y)
PR_E = np.array([[.80, 0], [0, 1], [.60, 0.]])      # Ecke vorn: um die Ecke gewickelt
PR_H = np.array([[.80, 0], [0, 1], [-.60, 0.]])     # Ecke hinten

def spl(P, n=8):
    """kubischer B-Spline durch Kontrollpolygon (wie die Unterteilungsflaeche)"""
    P = np.asarray(P, float); P = np.concatenate([[2 * P[0] - P[1]], P, [2 * P[-1] - P[-2]]]); o = []
    for i in range(len(P) - 3):
        for t in np.linspace(0, 1, n, endpoint=i == len(P) - 4): o.append(((1 - t) ** 3 * P[i] + (3 * t ** 3 - 6 * t * t + 4) * P[i + 1] + (-3 * t ** 3 + 3 * t * t + 3 * t + 1) * P[i + 2] + t ** 3 * P[i + 3]) / 6)
    return np.array(o)
def rund(p, r): return p.buffer(-r, quad_segs=5).buffer(2 * r, quad_segs=5).buffer(-r, quad_segs=5)
def innen(poly):
    """Vorzeichenabstand: innen negativ"""
    shapely.prepare(poly); b = poly.boundary; shapely.prepare(b)
    def D(U): d = shapely.distance(b, shapely.points(U)); return np.where(shapely.contains_xy(poly, U[:, 0], U[:, 1]), -d, d)
    return D

class Karosse:
    """sp: B, C, M = Linienzuege [(z, y, x)]; W, U = [(z, Halbbreite)], [(z, Unterkante)]; bug/heck = [(y, z)] Mittelprofil, pfeil = (Rueckversatz an der Ecke, Potenz)"""
    F_REIHEN = [0, .06, .18, .40, .66, .88, 1.]
    def __init__(k, sp, stufe=3):
        k.sp = sp; g = lambda n: np.asarray(sp[n], float); B, C, M = g('B'), g('C'), g('M'); n = len(B)
        if len(C) != n or len(M) != n: raise ValueError('Linien ungleich lang %d %d %d' % (n, len(C), len(M)))
        # Zwischenstationen fuer gleichmaessige Kacheln
        t0 = np.arange(n); L = np.linalg.norm(np.diff(C, axis=0), axis=1); t = [0.]
        for i in range(n - 1): m = max(1, int(round(L[i] / sp.get('schritt', .26)))); t += list(i + np.arange(1, m + 1) / m)
        t = np.array(t); k.t = t; B, C, M = (pch(t, t0, q) for q in (B, C, M)); k.B, k.C, k.Mi = B, C, M; n = len(t); W, U = g('W'), g('U'); pr = sp.get('profil', [None, .985, 1., 1., .992, .965, .90]); bz, hz = g('bug'), g('heck'); (pv, ev), (ph, eh) = sp['pfeil']
        top = np.zeros((n, 8, 3)); sei = np.zeros((n, 7, 3)); bod = np.zeros((n, 8, 3)); e = sp.get('krone', 2.4)
        for i in range(n):
            b = B[i, [2, 1, 0]]; c = C[i, [2, 1, 0]]; m = np.array([0, M[i, 1], M[i, 0]]); d = c - b; l = np.linalg.norm(d); aus = unit(np.array([d[1], -d[0], 0])); u = d / l
            top[i, 0] = b; top[i, 1] = b + u * min(float(np.interp(b[2], *np.asarray(sp.get('kante_b', [(0, .05), (.5, .03), (sp['achsen'][1], .03), (sp['achsen'][1] + .5, .07)]), float).T)), l * .25); top[i, 2] = (b + c) / 2 + aus * l * sp.get('bauch', .02); top[i, 3] = c - u * min(sp.get('kante_c', .045), l * .22); top[i, 4] = c
            f = lambda q: np.array([c[0] * q, m[1] - (m[1] - c[1]) * q ** e, m[2] + (c[2] - m[2]) * q ** 2]); top[i, 5] = f(1 - sp.get('kante_d', .06) / c[0]); top[i, 6] = f(.52); top[i, 7] = m
            w = pch(b[2], W[:, 0], W[:, 1]); y0 = pch(b[2], U[:, 0], U[:, 1])
            for r, fr in enumerate(k.F_REIHEN):
                x = b[0] if r == 0 else w * pr[r]; x = max(x, b[0]) if r == 1 else x; sei[i, r] = (x, b[1] + (y0 - b[1]) * fr, b[2])
            for j in range(8): bod[i, j] = (sei[i, 6, 0] * (1 - j / 7) , y0, b[2])
        # Bug und Heck: Raender auf die Bugflaeche legen
        def stirn(i, prof, pf, ex, sgn, richt):
            zf = lambda x, y: pch(y, prof[:, 0], prof[:, 1]) + sgn * pf * (abs(x) / xr) ** ex
            xr = sei[i, 2, 0]
            for r in range(7): sei[i, r, 2] = zf(sei[i, r, 0], sei[i, r, 1])
            for j in range(8): top[i, j, 2] = zf(top[i, j, 0], top[i, j, 1]) + sgn * .012; bod[i, j, 2] = zf(bod[i, j, 0], bod[i, j, 1]) + sgn * .02
            for q in range(1, 4):                                            # Stationen dahinter duerfen den Rand nicht ueberholen
                a = sei[i + richt * q]; d = sgn * (a[:, 2] - sei[i, :, 2]); a[:, 2] = np.where(d < .055 * q, sei[i, :, 2] + sgn * .055 * q, a[:, 2]); a = top[i + richt * q]; w = np.array([.055, .05, .03, .012, .006, .004, .003, .003]) * q; d = sgn * (a[:, 2] - top[i, :, 2]); a[:, 2] = np.where(d < w, top[i, :, 2] + sgn * w, a[:, 2]); a[0] = sei[i + richt * q, 0]
            G = np.zeros((7, 8, 3))
            for r in range(7):
                for j in range(8):
                    fx = top[i, j, 0] / top[i, 0, 0] * (1 - r / 6) + (1 - j / 7) * r / 6; x = sei[i, r, 0] * fx; yt = top[i, j, 1]; yb = bod[i, j, 1]; f_ = (sei[i, 0, 1] - sei[i, r, 1]) / (sei[i, 0, 1] - sei[i, 6, 1]); y = yt + (yb - yt) * f_; G[r, j] = (x, y, zf(x, y))
            G[0] = top[i]; G[6] = bod[i]; G[:, 0] = sei[i]; return G
        vo = stirn(0, bz, pv, ev, 1, 1); hi = stirn(n - 1, hz, ph, eh, -1, -1); k.top, k.sei = top, sei
        # Kontrollgitter zusammensetzen (beide Haelften)
        V = []; ix = {}; Q = []
        def v(p):
            q = tuple(np.round(p, 5) + 0.)
            if q not in ix: ix[q] = len(V); V.append(p)
            return ix[q]
        def gitter(G):
            a, b, _ = G.shape; mi = np.array([0, .6, sp['achsen'][0] * .5 + sp['achsen'][1] * .5])
            for sg_ in (1, -1):
                H = G * np.array([sg_, 1, 1]); q = np.stack([H[:-1, :-1], H[1:, :-1], H[1:, 1:], H[:-1, 1:]], 2).reshape(-1, 4, 3); um = (np.cross(q[:, 1] - q[:, 0], q[:, 3] - q[:, 0]) * (q.mean(1) - mi)).sum() < 0
                for p in q:
                    w = [v(x) for x in p]
                    if len(set(w)) == 4: Q.append(w[::-1] if um else w)
        for i in (0, n - 1): top[i, 0] = sei[i, 0]; bod[i, 0] = sei[i, 6]
        vo[0, 0], vo[6, 0], hi[0, 0], hi[6, 0] = sei[0, 0], sei[0, 6], sei[-1, 0], sei[-1, 6]
        for G in (top, sei, bod, vo, hi): gitter(G)
        A = np.array(V); V_, F = subdiv(A, np.array(Q), stufe, ausgleich=sp.get('ausgleich', .8))
        h = (V_[F][:, :, 0] > -1e-6).all(1); F = F[h]; us, inv = np.unique(F, return_inverse=True); V_ = V_[us]; V_[np.abs(V_[:, 0]) < 1e-6, 0] = 0; k.h = Haut(V_, inv.reshape(-1, 3)); k.h.normale(); k.bs = spl(B); k.cs = spl(C); k.ms = spl(M)
        k.zv, k.zh = sp['achsen'][0], sp['achsen'][-1]; k.boegen = sp.get('boegen', [k.zv, k.zh]); k.r = sp['rad'][0]; k.Ra = k.r + sp.get('luft', .042); k.yr = k.r + sp.get('hub', .012)
    # -------------------------------------------------- Punkte auf der Haut
    def pkt(k, art, a, b):
        """'v' (x, y) vorn, 'h' hinten, 's' (z, y) Seite, 'o' (x, z) oben -> (Punkt, Normale)"""
        V, N, F = k.h.V, k.h.N, k.h.F; pr, m = dict(v=(PR_V, -N[:, 2] > .05), h=(PR_V, N[:, 2] > .05), s=(PR_S, N[:, 0] > .2), o=(PR_O, N[:, 1] > .1), ov=(PR_V, (-N[:, 2] > .02) | (N[:, 1] > .3)))[art]; U = V @ pr; f = m[F].all(1); T_ = U[F[f]]; p = np.array([a, b]); A, B, C = T_[:, 0], T_[:, 1], T_[:, 2]; d = (B[:, 0] - A[:, 0]) * (C[:, 1] - A[:, 1]) - (B[:, 1] - A[:, 1]) * (C[:, 0] - A[:, 0]); d = np.where(np.abs(d) < 1e-14, 1e-14, d)
        u = ((p[0] - A[:, 0]) * (C[:, 1] - A[:, 1]) - (p[1] - A[:, 1]) * (C[:, 0] - A[:, 0])) / d; w = ((B[:, 0] - A[:, 0]) * (p[1] - A[:, 1]) - (B[:, 1] - A[:, 1]) * (p[0] - A[:, 0])) / d; ok = np.nonzero((u >= -1e-6) & (w >= -1e-6) & (u + w <= 1 + 1e-6))[0]
        if len(ok) == 0: i = np.argmin(((U - p) ** 2).sum(1) + (~m) * 9); return V[i].copy(), N[i].copy()
        t = F[f][ok]; q = V[t[:, 0]] * (1 - u[ok] - w[ok])[:, None] + V[t[:, 1]] * u[ok][:, None] + V[t[:, 2]] * w[ok][:, None]; tiefe = q @ dict(v=np.array([0, 0, -1.]), h=np.array([0, 0, 1.]), s=np.array([1., 0, 0]), o=np.array([0, 1., 0]), ov=np.array([0, 1, -1.]))[art]; i = np.argmax(tiefe); j = ok[i]; t = t[i]; return q[i], unit(N[t[0]] * (1 - u[j] - w[j]) + N[t[1]] * u[j] + N[t[2]] * w[j])
    def poly(k, pts, pr, r=.02):
        """Vieleck aus Hautpunkten [(art, a, b)] in Projektion pr"""
        return rund(sg.Polygon([k.pkt(*p)[0] @ pr for p in pts]).buffer(0), r) if r else sg.Polygon([k.pkt(*p)[0] @ pr for p in pts]).buffer(0)
    # -------------------------------------------------- Form-Merkmale
    def radlauf(k, aus=.013, br=.05):
        h = k.h
        for z in k.boegen:
            c = np.array([z, k.yr]); f = lambda V, N, w=0.: np.where((N[:, 0] > .1) | (V[:, 0] > .5), np.hypot(V[:, 2] - c[0], V[:, 1] - c[1]) - k.Ra - w, 9.)
            for w in (.012, br): h.schnitt(lambda V, N: f(V, N, w))
            r = np.hypot(h.V[:, 2] - z, h.V[:, 1] - k.yr) - k.Ra; m = (h.N[:, 0] > .1) & (r > -.12); t = np.clip(r / br, 0, 1); d = aus * np.where(r < 0, 1, (1 - t) ** 2 * (1 + 2 * t)) * np.clip((h.V[:, 1] - .12) / .1, 0, 1); h.V[m, 0] += d[m]
        h.normale()
    def sicke(k, linie, neig=.10, laenge=.10, weich=.008, unter=0., bereich=None):
        """Charakterlinie: ab linie nach oben um neig nach innen gekippt; unter > 0: darunter Hohlkehle"""
        L = np.asarray(linie, float); h = k.h; yl = lambda z: pch(z, L[:, 0], L[:, 1]); z0, z1 = L[0, 0], L[-1, 0]; ma = lambda V, N: (N[:, 0] > .25) & (V[:, 2] > z0 - .02) & (V[:, 2] < z1 + .02)
        for w in (0., -weich, weich): h.schnitt(lambda V, N: np.where(ma(V, N), V[:, 1] - yl(V[:, 2]) - w, 9.), .25)
        V = h.V; d = V[:, 1] - yl(V[:, 2]); m = ma(V, h.N); ein = np.clip((V[:, 2] - z0) / .35, 0, 1) * np.clip((z1 - V[:, 2]) / .35, 0, 1); ein = ein * ein * (3 - 2 * ein); s_ = weich * np.log1p(np.exp(np.clip(d / weich, -40, 40))); s_ = np.where(s_ > laenge * .5, laenge * .5 + laenge * .5 * np.tanh((s_ - laenge * .5) / (laenge * .5)), s_)
        V[m, 0] -= (neig * s_ * ein)[m]
        if unter: V[m, 0] -= (unter * np.exp(-((d + .075) / .05) ** 2) * ein)[m]
        h.normale()
    def haubensicke(k, linie, hoch=.008, weich=.012):
        L = np.asarray(linie, float); h = k.h; xl = lambda z: pch(z, L[:, 0], L[:, 1]); z0, z1 = L[0, 0], L[-1, 0]; ma = lambda V, N: (N[:, 1] > .5) & (V[:, 2] > z0) & (V[:, 2] < z1)
        for w in (0., weich * 1.5, -weich * 1.5): h.schnitt(lambda V, N: np.where(ma(V, N), V[:, 0] - xl(V[:, 2]) - w, 9.), .25)
        V = h.V; m = ma(V, h.N); d = V[:, 0] - xl(V[:, 2]); ein = np.clip((V[:, 2] - z0) / .25, 0, 1) * np.clip((z1 - V[:, 2]) / .15, 0, 1); V[m, 1] += (hoch * ein * .5 * (1 + np.tanh(d / weich)) * np.clip(1 - d / .22, 0, 1))[m]; h.normale()
    # -------------------------------------------------- Seite: Fenster, Tueren
    def seitenlinien(k):
        u = k.bs; o = k.cs; return u[:, [0, 1]], o[:, [0, 1]]
    def band(k, unten, oben, z0, z1):
        """Flaeche zwischen Schulterlinie + unten und Dachkante - oben (Seitenansicht)"""
        u, o = k.seitenlinien(); iu = u[(u[:, 0] > z0 - .3) & (u[:, 0] < z1 + .3)]; g = sg.Polygon(np.concatenate([iu + [0, unten], [[iu[-1, 0], 3], [iu[0, 0], 3]]])); a = o[(o[:, 1] > np.interp(o[:, 0], u[:, 0], u[:, 1]) - .02)]; d = sg.Polygon(np.concatenate([a, [[a[-1, 0], 0], [a[0, 0], 0]]])).buffer(0).buffer(-oben, join_style=2); return g.intersection(d).intersection(sg.box(z0, 0, z1, 3))
    def raeder_weg(k):
        h = k.h
        for z in k.boegen: m = h.feld(sg.Point(z, k.yr).buffer(k.Ra, quad_segs=14), PR_S, lambda V, N: V[:, 0] > .35); h.weg(m)
        h.feld_d(lambda V, N: np.where(np.abs(V[:, 2] - k.zv) < 0, 0, V[:, 1] - pch(V[:, 2], *np.asarray(k.sp['U'], float).T) - .022), MAT['unten'])
    def radhaus(k, b, tief=.30, seg=16, kante=0):
        """Innenkotfluegel + Kante"""
        for z in k.boegen:
            y0 = float(pch(z, *np.asarray(k.sp['U'], float).T)); a0 = math.asin(np.clip((y0 - k.yr + .01) / k.Ra, -1, .9)); w = np.linspace(a0, math.pi - a0, seg + 1); pa = []
            for wi in w:
                zz, yy = z + k.Ra * math.cos(wi), k.yr + k.Ra * math.sin(wi); p, _ = k.pkt('s', z + (k.Ra + .012) * math.cos(wi), k.yr + (k.Ra + .012) * math.sin(wi)); pa.append((p[0] - .002, yy, zz))
            pa = np.array(pa); S = [pa]; i1 = pa.copy(); i1[:, 0] -= .022; S.append(i1); R = pa.copy(); R[:, 0] -= .024; R[:, 1:] = (pa[:, 1:] - [k.yr, z]) * ((k.Ra + .02) / k.Ra) + [k.yr, z]; T0 = R.copy(); T0[:, 0] = pa[:, 0].max() - tief
            for s_ in (1, -1):
                q = np.array([s_, 1, 1])
                for A, B_, m in ((S[0], S[1], kante), (R, T0, MAT['unten'])):
                    P = np.concatenate([A, B_]) * q; n = len(A); i = np.arange(n - 1); F = np.concatenate([np.stack([i, i + 1, i + n + 1], 1), np.stack([i, i + n + 1, i + n], 1)]); c = np.array([0, k.yr, z]); f = np.cross(P[F[0, 1]] - P[F[0, 0]], P[F[0, 2]] - P[F[0, 0]]); F = F if f @ (c - P[F[0]].mean(0)) * np.array(1.) > 0 else F[:, ::-1]; b.netz(P, F, m, glatt=60)
                P = np.concatenate([[[T0[0, 0], k.yr * .6, z]], T0]) * q; n = len(T0); F = np.stack([np.zeros(n - 1, int), np.arange(1, n), np.arange(2, n + 1)], 1); f = np.cross(P[F[3, 1]] - P[F[3, 0]], P[F[3, 2]] - P[F[3, 0]]); F = F if f[0] * s_ > 0 else F[:, ::-1]; b.netz(P, F, MAT['unten'])
    def haelfte(k, F_maske):
        s = k.h.kopie(); s.weg(~F_maske); return s
