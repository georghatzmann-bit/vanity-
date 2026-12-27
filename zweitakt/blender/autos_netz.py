"""Fahrzeug-Baukasten: glatte Karosseriehaut aus Kontrollgitter (Catmull-Clark), Fugen/Scheiben/Leuchten als echte Schnitte,
Vereinfachung (meshoptimizer), Umgebungsverdeckung (embree), GLB-Schreiber.
Koordinaten von Anfang an wie in Godot: x = rechts, y = hoch, z = nach hinten (Bug bei z = 0, wird beim Schreiben auf Radstandmitte gesetzt)."""
import numpy as np, json, struct, sys, os, math
import shapely, shapely.geometry as sg
sys.path[:0] = [p for p in (os.environ.get('ZT_MESHOPT', ''), '/tmp/claude-0/s/774785565310/scratchpad/leben_whl/mo') if p]
import meshoptimizer as mo, ctypes as ct
_f, _u, _z = ct.POINTER(ct.c_float), ct.POINTER(ct.c_uint), ct.c_size_t; mo.simplifier.lib.meshopt_simplifyWithAttributes.argtypes = [_u, _u, _z, _f, _z, _z, _f, _z, _f, _z, ct.POINTER(ct.c_ubyte), _z, ct.c_float, ct.c_uint, _f]; mo.simplifier.lib.meshopt_simplifyWithAttributes.restype = _z
import bpy

# ---------------------------------------------------------------- Materialkennungen (gleiche Nummern in shaders/auto_basis.gdshaderinc)
MAT = dict(lack=0, schwarz=1, kunststoff=2, gummi=3, chrom=4, felge=5, felge2=6, scheibe=7, stoff=8, innen=9, unten=10, gehaeuse=11, tfl=12, abblend=13,
           rueck=14, brems=15, blink=16, rueckw=17, kennz=18, folie=19, fuge=20, reflektor=21, blau=22, plane=23, haut=24, kleid=25, dunkelglas=26, alu=27, sattel=28,
           lack2=29, rost=30, klar=31, anzeige=32, gelb=33, stroh=34, haar=35, folieS=119, folieO=219, folieH=319, folieD=419)
GLAS = 40; KLAR = 41; ROTGLAS = 42; SCHATTEN = 43                                       # durchsichtige Flaeche
def unit(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)
def pch(t, x, y):
    from scipy.interpolate import PchipInterpolator
    return PchipInterpolator(x, y, axis=0)(np.clip(t, x[0], x[-1]))

def subdiv(V, Q, stufe=3, kante=None, ausgleich=.85):
    """Catmull-Clark-Grenzflaeche; ausgleich holt die Flaeche zurueck an die Kontrollpunkte"""
    def bau(V, st, lim=True):
        me = bpy.data.meshes.new('k'); me.from_pydata([tuple(p) for p in V], [], [tuple(int(i) for i in q) for q in Q]); me.validate(); me.update()
        if kante:
            at = me.attributes.new('crease_edge', 'FLOAT', 'EDGE'); d = {tuple(sorted(k)): v for k, v in kante.items()}
            for e in me.edges: at.data[e.index].value = d.get(tuple(sorted(e.vertices)), 0.)
        ob = bpy.data.objects.new('k', me); bpy.context.scene.collection.objects.link(ob); m = ob.modifiers.new('s', 'SUBSURF'); m.levels = m.render_levels = st; m.use_limit_surface = lim; m.quality = 4; m.boundary_smooth = 'PRESERVE_CORNERS'
        dg = bpy.context.evaluated_depsgraph_get(); e = ob.evaluated_get(dg); r = e.to_mesh(); n = len(r.vertices); P = np.empty(n * 3); r.vertices.foreach_get('co', P); P = P.reshape(-1, 3)
        F = np.empty(len(r.polygons) * 4, np.int64); r.polygons.foreach_get('vertices', F); e.to_mesh_clear(); bpy.data.objects.remove(ob); bpy.data.meshes.remove(me); return P, F.reshape(-1, 4)
    V = np.asarray(V, float); W = V.copy()
    for _ in range(3):                                                        # Grenzlage der Kontrollpunkte = erste n Punkte bei Stufe 1
        P, _q = bau(W, 1); W += ausgleich * (V - P[:len(V)])
    P, F = bau(W, stufe); return P, np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]])

def normals(V, F, n=None):
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]; fn = np.cross(b - a, c - a); N = np.zeros((n or len(V), 3))
    for k in range(3):
        p, q, r = V[F[:, k]], V[F[:, (k + 1) % 3]], V[F[:, (k + 2) % 3]]; w = np.arccos(np.clip((unit(q - p) * unit(r - p)).sum(1), -1, 1)); np.add.at(N, F[:, k], unit(fn) * w[:, None])
    return unit(N)

NAHT_R = .025          # so weit neben einer Fuge hat das Netz Kanten (halbe Reichweite der Naht)
NAHT_U = 5.            # Nahtwert mal NAHT_U steht negativ in UV.x, damit die Kantenreduktion die Linie auf 0,7 mm genau laesst
class Haut:
    """Geschlossene Aussenhaut (halb, x >= 0) mit Etikett je Dreieck. Alle Schnitte teilen Kanten, die Form bleibt erhalten."""
    def __init__(s, V, F):
        s.naehte = []; s.S = None; s.uv = None; s.V = np.asarray(V, float); s.F = np.asarray(F, np.int64); s.M = np.zeros(len(F), np.int32); s.T = np.zeros(len(F)); s.N = normals(s.V, s.F); s.G = np.zeros(len(F), np.int32)
    def normale(s):
        s.N = normals(s.V, s.F); m = s.V[:, 0] < 1e-5; s.N[m, 0] = 0; s.N = unit(s.N)
    def kanten(s):
        E = np.sort(np.concatenate([s.F[:, [0, 1]], s.F[:, [1, 2]], s.F[:, [2, 0]]]), 1); u, inv = np.unique(E[:, 0] * (len(s.V) + 1) + E[:, 1], return_inverse=True)
        return np.stack([u // (len(s.V) + 1), u % (len(s.V) + 1)], 1), inv.reshape(3, -1).T
    def teile_kanten(s, E, FE, mask, t):
        """Kanten mit mask bei Parameter t teilen"""
        if not mask.any(): return
        idx = np.full(len(E), -1, np.int64); k = np.nonzero(mask)[0]; idx[k] = len(s.V) + np.arange(len(k)); a, b = E[k, 0], E[k, 1]; tt = t[k][:, None]
        s.V = np.concatenate([s.V, s.V[a] * (1 - tt) + s.V[b] * tt]); s.N = np.concatenate([s.N, unit(s.N[a] * (1 - tt) + s.N[b] * tt)])
        m = idx[FE]; h = (m >= 0).sum(1); keep = h == 0; oF, oM, oT, oG = [s.F[keep]], [s.M[keep]], [s.T[keep]], [s.G[keep]]
        def dazu(f, src): oF.append(f); oM.append(s.M[src]); oT.append(s.T[src]); oG.append(s.G[src])
        q = np.nonzero(h == 1)[0]
        if len(q):
            r = np.argmax(m[q] >= 0, 1); F = np.stack([s.F[q, (r + i) % 3] for i in range(3)], 1); p = m[q, r]
            dazu(np.stack([F[:, 0], p, F[:, 2]], 1), q); dazu(np.stack([p, F[:, 1], F[:, 2]], 1), q)
        q = np.nonzero(h == 2)[0]
        if len(q):
            r = np.argmax(m[q] < 0, 1); F = np.stack([s.F[q, (r + i) % 3] for i in range(3)], 1); p1 = m[q, (r + 1) % 3]; p2 = m[q, (r + 2) % 3]   # ungeteilt: Kante 0-1
            d1 = np.linalg.norm(s.V[F[:, 0]] - s.V[p1], axis=1); d2 = np.linalg.norm(s.V[F[:, 1]] - s.V[p2], axis=1); dazu(np.stack([p2, p1, F[:, 2]], 1), q)
            c = d1 < d2; dazu(np.where(c[:, None], np.stack([F[:, 0], F[:, 1], p1], 1), np.stack([F[:, 0], F[:, 1], p2], 1)), q); dazu(np.where(c[:, None], np.stack([F[:, 0], p1, p2], 1), np.stack([F[:, 1], p1, p2], 1)), q)
        q = np.nonzero(h == 3)[0]
        if len(q):
            F = s.F[q]; p = m[q]; dazu(p, q)
            for i in range(3): dazu(np.stack([F[:, i], p[:, i], p[:, (i + 2) % 3]], 1), q)
        s.F = np.concatenate(oF); s.M = np.concatenate(oM); s.T = np.concatenate(oT); s.G = np.concatenate(oG)
    def schnitt(s, D, fang=.18):
        """D: Funktion (V, N) -> Abstand je Punkt; danach liegt kein Dreieck mehr auf beiden Seiten. Nahe Punkte werden auf die Linie gezogen."""
        d = D(s.V, s.N); E, FE = s.kanten(); da, db = d[E[:, 0]], d[E[:, 1]]; L = np.linalg.norm(s.V[E[:, 0]] - s.V[E[:, 1]], axis=1); kr = (da * db < 0); 
        t = np.where(kr, da / np.where(da == db, 1, da - db), .5); lmin = np.full(len(s.V), 1e9)
        ka = kr & (t < fang); kb = kr & (t > 1 - fang); best = np.full(len(s.V), 1e9); ziel = s.V.copy()
        for k, (i, tt) in enumerate(((0, t), (1, 1 - t))):
            q = np.nonzero(ka if i == 0 else kb)[0]; v = E[q, i]; w = tt[q] * L[q]; o = np.argsort(-w); v = v[o]; w = w[o]; q = q[o]; ziel[v] = s.V[E[q, i]] * (1 - tt[q])[:, None] + s.V[E[q, 1 - i]] * tt[q][:, None]; best[v] = 0
        f = best == 0; f &= ~((s.V[:, 0] < 1e-6) & (ziel[:, 0] > 1e-6)); s.V[f] = ziel[f]; d = D(s.V, s.N); d[f] = 0; da, db = d[E[:, 0]], d[E[:, 1]]; kr = da * db < -1e-16; t = np.where(kr, da / np.where(da == db, 1, da - db), .5); s.teile_kanten(E, FE, kr, t)
        d2 = D(s.V, s.N); d2[:len(d)][f] = 0; d2[len(d):] = 0; s._d = d2; return d2
    def seite(s, d): return d[s.F].sum(1) < 0
    def einschneiden(s, ln, pr, maske, fang=.0035):
        """Netzkanten exakt an der Linie ln (Projektion pr) teilen, bis keine Kante sie mehr quert"""
        shapely.prepare(ln)
        for runde in range(7):
            m = maske(s.V, s.N); E, FE = s.kanten(); U = s.V @ pr; k = np.nonzero(m[E[:, 0]] & m[E[:, 1]])[0]; seg = shapely.linestrings(np.stack([U[E[k, 0]], U[E[k, 1]]], 1)); h = shapely.intersects(seg, ln); k = k[h]
            if len(k) == 0: return runde > 0
            A, B = U[E[k, 0]], U[E[k, 1]]; ip = shapely.get_coordinates(shapely.point_on_surface(shapely.intersection(seg[h], ln))); l2 = ((B - A) ** 2).sum(1); t = np.clip(((ip - A) * (B - A)).sum(1) / np.maximum(l2, 1e-14), 0, 1); da, db = shapely.distance(ln, shapely.points(A)), shapely.distance(ln, shapely.points(B)); auf = 2e-5; L = np.sqrt(l2)
            gut = ~((da < auf) & (t < .02)) & ~((db < auf) & (t > .98)) & (L > 1e-4); gut &= (t * L > auf) & ((1 - t) * L > auf); k, t, da, db = k[gut], t[gut], da[gut], db[gut]
            if len(k) == 0: return True
            L = L[gut]; f = np.minimum((fang if runde < 2 else 3e-4) / L, .3); best = {}
            for v, q in ((0, (t < f) & (da > auf)), (1, (t > 1 - f) & (db > auf))):
                for i in np.nonzero(q)[0]:
                    w = int(E[k[i], v]); u = t[i] if v == 0 else 1 - t[i]
                    if w not in best or u < best[w][0]: best[w] = (u, int(E[k[i], 1 - v]))
            if best and runde < 5:
                w = np.array(list(best)); u = np.array([best[x][0] for x in w]); o = np.array([best[x][1] for x in w]); ok = ~((s.V[w, 0] < 1e-6) & (s.V[o, 0] > 1e-6)); w, u, o = w[ok], u[ok, None], o[ok]; neu = s.V[w] * (1 - u) + s.V[o] * u; nn = unit(s.N[w] * (1 - u) + s.N[o] * u); s.V[w] = neu; s.N[w] = nn
            mk = np.zeros(len(E), bool); tt = np.full(len(E), .5); q = (t >= f) & (t <= 1 - f); mk[k[q]] = True; tt[k[q]] = t[q]; s.teile_kanten(E, FE, mk, tt)
        return True
    def mitten(s): return s.V[s.F].mean(1), unit(s.N[s.F].mean(1))
    def feld(s, poly, pr, maske, mat=None, tief=None, gruppe=None, nur=None, fang=.0035):
        """Vieleck (shapely) in Projektion pr ausschneiden und beschriften"""
        if poly.is_empty: return np.zeros(len(s.F), bool)
        for r in ([x for p in getattr(poly, 'geoms', [poly]) for x in [p.exterior, *p.interiors]]): s.einschneiden(r, pr, maske, fang)
        shapely.prepare(poly); c, n = s.mitten(); U = c @ pr; m = maske(c, n) & shapely.contains_xy(poly, U[:, 0], U[:, 1])
        if nur is not None: m &= np.isin(s.M, nur)
        if mat is not None: s.M[m] = mat
        if tief is not None: s.T[m] = tief
        if gruppe is not None: s.G[m] = gruppe
        return m
    def feld_d(s, D, mat=None):
        d = s.schnitt(D); m = s.seite(d)
        if mat is not None: s.M[m] = mat
        return m
    def feiner(s, lang):
        """alle Kanten auf hoechstens lang teilen"""
        for _ in range(4):
            E, FE = s.kanten(); m = np.linalg.norm(s.V[E[:, 0]] - s.V[E[:, 1]], axis=1) > lang
            if not m.any(): break
            s.teile_kanten(E, FE, m, np.full(len(E), .5))
    def fuge(s, linie, pr, maske, breite=.0052, tief=.011, mat=20, nur=None):
        """Spalt entlang einer Linie"""
        ln = linie if isinstance(linie, shapely.Geometry) else sg.LineString(linie)
        if ln.geom_type == 'LinearRing': ln = sg.LineString(ln.coords)
        s.einschneiden(ln, pr, maske, .003); return s.feld(ln.buffer(breite / 2, cap_style=2, join_style=1, quad_segs=2), pr, maske, mat, tief, 0, nur, 4e-4)
    def naht(s, linie, pr, maske, breite=.0052, *_, **__):
        """Fuge als gerechnete Linie statt als Spalt im Netz: Das Netz bekommt nur Kanten auf der Linie und NAHT_R daneben, dazu je Punkt den Abstand (nahtwert). Den dunklen Spalt mit runden Kanten zeichnet auto_haut.gdshaderinc,
        aus jeder Entfernung glatt. Ein echter 5-mm-Spalt war schon ab 4 m duenner als ein Bildpunkt und flimmerte als gestrichelte Linie."""
        ln = linie if isinstance(linie, shapely.Geometry) else sg.LineString(linie)
        if ln.geom_type == 'LinearRing': ln = sg.LineString(ln.coords)
        s.einschneiden(ln, pr, maske, .003); r = ln.buffer(NAHT_R, cap_style=2, join_style=1, quad_segs=3)
        for q in ([x for p in getattr(r, 'geoms', [r]) for x in [p.exterior, *p.interiors]]): s.einschneiden(q, pr, maske, .006)
        s.naehte.append((ln, pr, maske, breite))
    def nahtwert(s):
        """0..1 je Punkt: 1 = auf der Fuge, 0 = 2 NAHT_R und mehr daneben (Abstand auf der Flaeche, nicht in der Projektion)"""
        w = np.zeros(len(s.V))
        for ln, pr, maske, br in s.naehte:
            shapely.prepare(ln); U = s.V @ pr; p = shapely.points(U); d = shapely.distance(ln, p); i = np.nonzero((d < NAHT_R * 2.2) & maske(s.V, s.N))[0]
            if not len(i): continue
            f = shapely.get_coordinates(shapely.line_interpolate_point(ln, shapely.line_locate_point(ln, p[i]))); g = unit(U[i] - f) @ pr.T; q = np.cross(pr[:, 0], pr[:, 1]); n = s.N[i]; m = np.sqrt(1 + ((g * n).sum(1) / np.maximum(np.abs(n @ q), .25)) ** 2)
            w[i] = np.maximum(w[i], np.clip(1 - d[i] * m * (.0052 / br) / (2 * NAHT_R), 0, 1))
        s.S = w; return w
    def weg(s, m):
        k = ~m; s.F = s.F[k]; s.M = s.M[k]; s.T = s.T[k]; s.G = s.G[k]
    def kopie(s):
        q = Haut.__new__(Haut); q.naehte = list(s.naehte); q.S = None if s.S is None else s.S.copy(); q.V, q.F, q.M, q.T, q.N, q.G = (x.copy() for x in (s.V, s.F, s.M, s.T, s.N, s.G)); return q
    def spiegeln(s):
        q = s.kopie(); q.V[:, 0] *= -1; q.N[:, 0] *= -1; q.F = q.F[:, ::-1]; return q
    def netz(s, wand=None):
        """Versetzte Bereiche und Wandflaechen -> Netz-Teile. wand: Material der Waende je tieferem Bereich (Standard: Fuge)"""
        lab = s.M.astype(np.int64) * 1000 + s.G * 50 + np.round(s.T * 1000).astype(np.int64) * 1000003; ul, li = np.unique(lab, return_inverse=True); n = len(s.V); key = s.F + li[:, None] * n; uk, inv = np.unique(key, return_inverse=True); F = inv.reshape(-1, 3); vi = uk % n; lb = uk // n
        lt = np.zeros(len(ul)); lt[li] = s.T; lm = np.zeros(len(ul), int); lm[li] = s.M; P = s.V[vi] - s.N[vi] * lt[lb][:, None]; N = s.N[vi].copy(); s.uv = None if s.S is None else np.stack([-s.S[vi] * NAHT_U, np.zeros(len(vi))], 1)          # negative UV.x = Naht, siehe autos.teile
        E, FE = s.kanten(); f1 = np.full(len(E), -1); f2 = np.full(len(E), -1); fl = np.repeat(np.arange(len(s.F)), 3); el = FE.reshape(-1); f1[el[::-1]] = fl[::-1]; f2[el] = fl; g = (f1 != f2) & (li[f1] != li[f2]) & (np.abs(s.T[f1] - s.T[f2]) > 1e-6); q = np.nonzero(g)[0]
        hi = np.where(s.T[f1[q]] < s.T[f2[q]], f1[q], f2[q]); lo = np.where(s.T[f1[q]] < s.T[f2[q]], f2[q], f1[q]); a, b = E[q, 0], E[q, 1]
        # Richtung der Kante im oberen Dreieck
        r = np.zeros(len(q), bool)
        for k in range(3): r |= (s.F[hi, k] == a) & (s.F[hi, (k + 1) % 3] == b)
        a, b = np.where(r, a, b), np.where(r, b, a); c = s.V[s.F[hi]].mean(1); mid = (s.V[a] + s.V[b]) / 2; ed = unit(s.V[b] - s.V[a]); nm = unit(s.N[a] + s.N[b]); out = unit(np.cross(ed, nm)); out *= np.sign(((mid - c) * out).sum(1))[:, None]
        m = len(q); wm = np.array([(wand or {}).get(int(x), 20) for x in s.M[lo]], int); kz = (li[hi] * len(ul) + li[lo]).astype(np.int64); vv = np.concatenate([a, b]); kk = np.tile(kz, 2); u_, iv = np.unique(kk * n + vv, return_inverse=True); no = np.zeros((len(u_), 3)); np.add.at(no, iv, np.tile(out, (2, 1))); no = unit(no); vx = u_ % n; kp = u_ // n; th = lt[kp // len(ul)][:, None]; tl = lt[kp % len(ul)][:, None]; k_ = len(u_); ia, ib = iv[:m], iv[m:]
        W = np.concatenate([s.V[vx] - s.N[vx] * th, s.V[vx] - s.N[vx] * tl]); WF = np.concatenate([np.stack([ia, ia + k_, ib + k_], 1), np.stack([ia, ib + k_, ib], 1)]); WM = np.tile(wm, 2)
        return [(P, N, F, s.M.copy(), np.zeros(len(P))), (W, np.tile(no, (2, 1)), WF, WM, np.repeat([9., 8.], k_))]

# ---------------------------------------------------------------- Bauteil-Sammler
class Bau:
    def __init__(s): s.P, s.N, s.F, s.M, s.U, s.K, s.n = [], [], [], [], [], [], 0; s.X = np.eye(4); s.stapel = []
    def netz(s, P, F, mat, N=None, uv=None, kanal=0., glatt=None):
        P = np.asarray(P, float).reshape(-1, 3); F = np.asarray(F, np.int64).reshape(-1, 3)
        if len(F) == 0: return s
        if N is None:
            if glatt is None or glatt <= 0: P = P[F].reshape(-1, 3); uv = None if uv is None else np.asarray(uv)[F].reshape(-1, 2); F = np.arange(len(P)).reshape(-1, 3); N = np.repeat(unit(np.cross(P[1::3] - P[::3], P[2::3] - P[::3])), 3, 0)
            else: P, F, N, uv = glaetten(P, F, glatt, uv)
        P = P @ s.X[:3, :3].T + s.X[:3, 3]; R = np.linalg.inv(s.X[:3, :3]).T; N = unit(np.asarray(N) @ R.T)
        if np.linalg.det(s.X[:3, :3]) < 0: F = F[:, ::-1]
        s.P.append(P); s.N.append(N); s.F.append(F + s.n); s.M.append(np.full(len(F), mat) if np.isscalar(mat) else np.asarray(mat)); s.U.append(np.zeros((len(P), 2)) if uv is None else np.asarray(uv, float)); s.K.append(np.full(len(P), float(kanal)) if np.isscalar(kanal) else np.asarray(kanal, float)); s.n += len(P); return s
    def an(s, X): return _An(s, X)
    def dazu(s, o, X=None):
        with s.an(np.eye(4) if X is None else X):
            for P, N, F, M, U, K, b in zip(o.P, o.N, o.F, o.M, o.U, o.K, np.cumsum([0] + [len(p) for p in o.P])): s.netz(P, F - b, M, N, U, K)
        return s
    def fertig(s):
        P, N, F, M, U, K = (np.concatenate(x) for x in (s.P, s.N, s.F, s.M, s.U, s.K)); return P, N, F, M, U, K
    # Grundformen
    def dreh(s, prof, mat, seg=32, hart=40, a0=0., a1=360., achse='x', kanal=0.):
        """Drehkoerper um x-Achse: prof = [(x, r)]"""
        p = np.asarray(prof, float); voll = abs(a1 - a0) > 359.9; w = np.radians(np.linspace(a0, a1, seg + 1)); w = w[:-1] if voll else w; m = len(w); P = np.stack([np.repeat(p[:, 0], m), np.outer(p[:, 1], np.cos(w)).ravel(), np.outer(p[:, 1], np.sin(w)).ravel()], 1); F = []
        n = len(p); i, k = np.meshgrid(np.arange(n - 1), np.arange(m if voll else m - 1), indexing='ij'); a = i * m + k; b = i * m + (k + 1) % m; F = np.concatenate([np.stack([a, b, b + m], -1).reshape(-1, 3), np.stack([a, b + m, a + m], -1).reshape(-1, 3)])
        A = np.linalg.norm(np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]), axis=1); return s.netz(P, F[A > 1e-12], mat, glatt=hart, kanal=kanal)
    def rohr(s, pts, r, mat, seg=8, deckel=True, kanal=0.):
        P = np.asarray(pts, float); n = len(P); t = unit(np.gradient(P, axis=0)); r = np.broadcast_to(r, (n,)); h = np.array([0, 1., 0]) if abs(t[0][1]) < .9 else np.array([1., 0, 0]); R = []
        for i in range(n): u = unit(np.cross(t[i], h)); v = np.cross(u, t[i]); h = v; w = np.linspace(0, 2 * np.pi, seg + 1)[:-1]; R.append(P[i] + r[i] * (np.outer(np.cos(w), u) + np.outer(np.sin(w), v)))
        return s.loft(R, mat, deckel=deckel, glatt=50, kanal=kanal)
    def loft(s, S, mat, zu=True, deckel=True, glatt=40, kanal=0.):
        S = np.asarray(S, float); m, n, _ = S.shape; P = S.reshape(-1, 3); k = np.arange(n if zu else n - 1); F = []
        for i in range(m - 1): a = i * n + k; b = i * n + (k + 1) % n; F += [np.stack([a, b, b + n], 1), np.stack([a, b + n, a + n], 1)]
        F = np.concatenate(F)
        if zu:
            c = P.mean(0); q = P[F]; fn = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]); mc = S.mean(1); mm = mc[np.minimum((F.min(1) // n), m - 1)]
            if ((q.mean(1) - mm) * fn).sum() < 0: F = F[:, ::-1]; dreh = True
            else: dreh = False
        s.netz(P, F, mat, glatt=glatt, kanal=kanal)
        if zu and deckel:
            f = np.stack([np.zeros(n - 2, int), np.arange(1, n - 1), np.arange(2, n)], 1); s.netz(S[0], f[:, ::-1] if not dreh else f, mat, kanal=kanal); s.netz(S[-1], f if not dreh else f[:, ::-1], mat, kanal=kanal)
        return s
    def kasten(s, a, b, mat, r=0., kanal=0., stufen=1, uv=None):
        """Quader mit gefasten/gerundeten Kanten"""
        a, b = np.minimum(a, b).astype(float), np.maximum(a, b).astype(float); r = min(r, *((b - a) * .49))
        if r <= 0:
            V = np.array([[x, y, z] for x in (a[0], b[0]) for y in (a[1], b[1]) for z in (a[2], b[2])]); F = [(0, 1, 3), (0, 3, 2), (4, 6, 7), (4, 7, 5), (0, 4, 5), (0, 5, 1), (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3)]; return s.netz(V, F, mat, kanal=kanal)
        g = lambda k: np.concatenate([a[k] + r * (1 - np.cos(np.linspace(0, np.pi / 2, stufen + 1)[::1])) if 0 else a[k] + r * np.linspace(0, 1, stufen + 1), b[k] - r * np.linspace(1, 0, stufen + 1)]); X = [g(k) for k in range(3)]; m = [len(x) for x in X]; id = {}; V = []; F = []
        def vid(i, j, k):
            if (i, j, k) not in id:
                p = np.array([X[0][i], X[1][j], X[2][k]]); q = np.clip(p, a + r, b - r); d = p - q; l = np.linalg.norm(d); id[(i, j, k)] = len(V); V.append(q + d / l * r if l > 1e-9 else p)
            return id[(i, j, k)]
        for ax in range(3):
            u, v = (ax + 1) % 3, (ax + 2) % 3
            for sd in (0, m[ax] - 1):
                for i in range(m[u] - 1):
                    for j in range(m[v] - 1):
                        c = []
                        for (p, q) in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)): t = [0, 0, 0]; t[ax] = sd; t[u] = p; t[v] = q; c.append(vid(*t))
                        c = c if sd else c[::-1]; F += [(c[0], c[1], c[2]), (c[0], c[2], c[3])]
        return s.netz(V, F, mat, glatt=50, kanal=kanal)
    def tafel(s, M, u, v, b, h, mat, kanal=0., uv=(0, 0, 1, 1), n=1):
        """Rechteck um M mit Achsen u (rechts im Bild), v (oben)"""
        M, u, v = np.asarray(M, float), unit(np.asarray(u, float)), unit(np.asarray(v, float)); P = [M - u * b / 2 - v * h / 2, M + u * b / 2 - v * h / 2, M + u * b / 2 + v * h / 2, M - u * b / 2 + v * h / 2]; a, c, d, e = uv
        return s.netz(P, [(0, 1, 2), (0, 2, 3)], mat, N=np.tile(np.cross(u, v), (4, 1)), uv=[(a, e), (d, e), (d, c), (a, c)], kanal=kanal)
    def flaeche(s, poly, X, mat, dicke=0., kanal=0., wand=None, glatt=30):
        """Ebene Flaeche (shapely, Koordinaten u, v) mit Abbildung X (3x4: u, v, Normale, Ursprung), optional Dicke nach hinten"""
        import mapbox_earcut as ec
        for p in (poly.geoms if hasattr(poly, 'geoms') else [poly]):
            p = sg.polygon.orient(p); rings = [np.asarray(p.exterior.coords)[:-1]] + [np.asarray(r.coords)[:-1] for r in p.interiors]; U = np.concatenate(rings); F = ec.triangulate_float64(U, np.cumsum([len(r) for r in rings]).astype(np.uint32)).reshape(-1, 3).astype(int); e = U[F]; sgn = np.cross(np.c_[e[:, 1] - e[:, 0], np.zeros(len(F))], np.c_[e[:, 2] - e[:, 0], np.zeros(len(F))])[:, 2]; F = np.where((sgn < 0)[:, None], F[:, ::-1], F)
            X = np.asarray(X, float); P = U @ X[:, :2].T + X[:, 3]
            if np.cross(X[:, 0], X[:, 1]) @ X[:, 2] < 0: F = F[:, ::-1]
            s.netz(P, F, mat, kanal=kanal)
            if dicke:
                for r in rings:
                    q = r @ X[:, :2].T + X[:, 3]; m = len(q); i = np.arange(m); j = (i + 1) % m; W = np.concatenate([q, q - X[:, 2] * dicke]); f = np.concatenate([np.stack([i, i + m, j + m], 1), np.stack([i, j + m, j], 1)]); f = f if np.cross(X[:, 0], X[:, 1]) @ X[:, 2] > 0 else f[:, ::-1]; s.netz(W, f, mat if wand is None else wand, glatt=glatt, kanal=kanal)
        return s

class _An:
    def __init__(s, b, X): s.b = b; s.Xn = np.asarray(X, float)
    def __enter__(s): s.b.stapel.append(s.b.X); s.b.X = s.b.X @ s.Xn; return s.b
    def __exit__(s, *a): s.b.X = s.b.stapel.pop()
def T(x=0, y=0, z=0, rx=0, ry=0, rz=0, sx=1, sy=None, sz=None):
    a, b, c = np.radians([rx, ry, rz]); X = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]]); Y = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]]); Z = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]]); M = np.eye(4)
    M[:3, :3] = Y @ X @ Z @ np.diag([sx, sx if sy is None else sy, sx if sz is None else sz]); M[:3, 3] = x, y, z; return M

def glaetten(P, F, winkel, uv=None):
    """Harte Kanten ab winkel Grad; gemeinsame Punkte je Glaettungsgruppe"""
    r = np.round(P, 6); _, w = np.unique(r, axis=0, return_inverse=True); w = w.reshape(-1); fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); A = np.linalg.norm(fn, axis=1); fu = unit(fn); G = w[F]; o = np.argsort(G.reshape(-1), kind='stable'); fl = np.repeat(np.arange(len(F)), 3)[o]; gl = G.reshape(-1)[o]; st = np.searchsorted(gl, np.arange(w.max() + 2)); C = math.cos(math.radians(winkel)); N = np.zeros((len(F) * 3, 3))
    ang = np.empty((len(F), 3))
    for k in range(3): p, q, t = P[F[:, k]], P[F[:, (k + 1) % 3]], P[F[:, (k + 2) % 3]]; ang[:, k] = np.arccos(np.clip((unit(q - p) * unit(t - p)).sum(1), -1, 1))
    an = ang.reshape(-1)[o]; idx = o
    for g in range(w.max() + 1):
        a, b = st[g], st[g + 1]
        if a == b: continue
        f = fl[a:b]; n = fu[f]; m = (n @ n.T) > C; N[idx[a:b]] = unit((m[:, :, None] * (n * an[a:b, None])[None]).sum(1))
    Pn = P[F].reshape(-1, 3); Un = None if uv is None else np.asarray(uv)[F].reshape(-1, 2); key = np.concatenate([np.round(Pn, 6), np.round(N, 3)] + ([np.round(Un, 5)] if Un is not None else []), 1); _, i, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return Pn[i], inv.reshape(-1, 3), N[i], None if Un is None else Un[i]

# ---------------------------------------------------------------- Vereinfachen
def weniger(P, N, F, M, U, K, ziel=None, fehler=.001, nw=.004, grob=False, sperre=None, glanz=1., naht=1.):
    """Kantenreduktion mit Normalentreue. Punkte je Material getrennt; Fehler in Metern.
    glanz: so viel genauer bleibt die Normale auf lackiertem Blech. Ohne das duerfen es 20 Grad Fehler sein, und der Lack spiegelt im Zickzack, als haette er Dellen.
    naht: dasselbe fuer den Abstand zur Fuge, sonst reisst die Linie der Heckklappe auf."""
    key = np.concatenate([np.round(P, 5), np.round(N, 3), np.round(U, 4), np.round(K, 2)[:, None]], 1); mk = np.zeros(len(P)); 
    fm = np.repeat(M, 3); vi = F.reshape(-1); kk = np.concatenate([key[vi], fm[:, None]], 1); _, i, inv = np.unique(kk, axis=0, return_index=True, return_inverse=True); src = vi[i]; F2 = inv.reshape(-1, 3).astype(np.uint32); M2 = fm[i].astype(int)
    F2 = F2[(F2[:, 0] != F2[:, 1]) & (F2[:, 1] != F2[:, 2]) & (F2[:, 0] != F2[:, 2])]; V = P[src].astype(np.float32).copy(); n = N[src] * np.where(np.isin(M2, (0, 29)), glanz, 1.)[:, None]; u = U[src]; A = np.ascontiguousarray(np.concatenate([n, np.where(u[:, :1] < -1e-6, naht, 1.) * u * 5, K[src][:, None] * 5], 1).astype(np.float32)); w = np.array([nw * 1.] * 3 + [nw] * 2 + [nw], np.float32); idx = np.ascontiguousarray(F2.reshape(-1)); dst = np.zeros_like(idx); err = np.zeros(1, np.float32)
    ti = int(ziel) * 3 if ziel else 0
    if grob: c = mo.simplify_sloppy(dst, idx, V, target_index_count=ti, target_error=fehler)
    else: c = mo.simplify_with_attributes(dst, idx, V, A, w, vertex_lock=(np.zeros(len(V), np.uint8) if sperre is None else sperre), target_index_count=ti, target_error=float(fehler), options=mo.SIMPLIFY_ERROR_ABSOLUTE, result_error=err)
    G = dst[:c].reshape(-1, 3).astype(np.int64); use, inv = np.unique(G, return_inverse=True); G = inv.reshape(-1, 3); s2 = src[use]; m = M2[use]; return P[s2], N[s2], G, m[G[:, 0]], U[s2], K[s2]

def glanznormalen(alt, neu, stoff=(0, 29), halt=.04):
    """Nach der Kantenreduktion: Normalen auf lackiertem Blech so setzen, dass der Verlauf zwischen den Punkten (nicht nur an ihnen) die feine Flaeche trifft (kleinste Quadrate).
    Kostet kein Dreieck. Ohne das knickt das Spiegelbild an den langen Dreiecken im Zickzack und die Heckklappe sieht verbeult aus."""
    from scipy.spatial import cKDTree; from scipy.sparse import csr_matrix, eye; from scipy.sparse.linalg import splu
    P0, N0, F0, M0 = alt[:4]; P, N, F, M = neu[:4]; G = F[np.isin(M, stoff)]; q = np.unique(F0[np.isin(M0, stoff)])
    if len(G) < 20: return N
    A, B, C = P[G[:, 0]], P[G[:, 1]], P[G[:, 2]]; fn = np.cross(B - A, C - A); fl = np.linalg.norm(fn, axis=1); ok = fl > 1e-10; G, A, B, C, fn, fl = G[ok], A[ok], B[ok], C[ok], fn[ok], fl[ok]; fn = fn / fl[:, None]
    # Suchpunkte dicht auf die groben Dreiecke streuen, dann fuer jeden feinen Punkt das beste Dreieck der naechsten Kandidaten
    st = np.array([(i / 6, j / 6) for i in range(7) for j in range(7 - i)]); X = (A[:, None] + st[None, :, :1] * (B - A)[:, None] + st[None, :, 1:] * (C - A)[:, None]).reshape(-1, 3); tr = np.repeat(np.arange(len(G)), len(st)); Q, n0 = P0[q], N0[q]
    _, k = cKDTree(X).query(Q, k=10); T_ = tr[k]; best = np.full(len(q), 1e9); wb = np.zeros((len(q), 3)); tb = np.zeros(len(q), np.int64)
    for i in range(T_.shape[1]):
        t = T_[:, i]; v = Q - A[t]; e1, e2 = B[t] - A[t], C[t] - A[t]; h = (v * fn[t]).sum(1); a, b, c = (e1 * e1).sum(1), (e1 * e2).sum(1), (e2 * e2).sum(1); d, e = (v * e1).sum(1), (v * e2).sum(1); D = np.maximum(a * c - b * b, 1e-20); u, w = (c * d - b * e) / D, (a * e - b * d) / D
        aus = np.maximum(0, -np.minimum(np.minimum(u, w), 1 - u - w)); kosten = np.abs(h) + aus * np.sqrt(np.maximum(a, c)) + .004 * (1 - (n0 * fn[t]).sum(1)); m = kosten < best; best[m] = kosten[m]; wb[m] = np.stack([1 - u - w, u, w], 1)[m]; tb[m] = t[m]
    wb = np.clip(wb, 0, 1); wb /= wb.sum(1, keepdims=True); m = (best < .004) & ((n0 * fn[tb]).sum(1) > .85); us, inv = np.unique(G, return_inverse=True); inv = inv.reshape(-1, 3); z = np.nonzero(m)[0]
    S = csr_matrix((wb[z].reshape(-1), (np.repeat(np.arange(len(z)), 3), inv[tb[z]].reshape(-1))), (len(z), len(us))); L = splu((S.T @ S + halt * eye(len(us))).tocsc()); r = N.copy(); x = unit(L.solve(S.T @ n0[z] + halt * N[us]))
    weit = (x * N[us]).sum(1) < .94; x[weit] = N[us][weit]; r[us] = x; return r          # mehr als 20 Grad weg = Kante, die bleibt

def fase(P, N, F, M, U, K, breit=.0032, kipp=.8):
    """Schmale gerundete Kante an allen Fugen: Flaechenrand um breit einruecken, Randnormale zur Fuge kippen. Wandkanten sind mit Kanal 9 (oben) / 8 (unten) markiert."""
    w = (K[F] >= 7.5).all(1); _, wp = np.unique(np.round(P, 5), axis=0, return_inverse=True); wp = wp.reshape(-1); n = wp.max() + 1; FW = F[w]; ob = {}
    for i in range(3):
        a, b = FW[:, i], FW[:, (i + 1) % 3]; o = (K[a] > 8.5) & (K[b] > 8.5)
        for x, y in zip(wp[a[o]], wp[b[o]]): ob[(int(y), int(x))] = 1; ob[(int(x), int(y))] = 1
    pf = np.nonzero(~w)[0]; Q = F[pf]; ring = []
    for i in range(3):
        a, b = Q[:, i], Q[:, (i + 1) % 3]; k = np.array([(int(x), int(y)) in ob for x, y in zip(wp[a], wp[b])], bool) if ob else np.zeros(len(a), bool); ring.append(np.stack([a[k], b[k], pf[k]], 1))
    ring = np.concatenate(ring); K = np.where(K > 7.5, 0, K)
    if len(ring) == 0: return P, N, F, M, U, K
    a, b, f = ring.T; ed = unit(P[b] - P[a]); nm = unit(N[a] + N[b]); aus = np.cross(ed, nm); aus = unit(aus); acc = np.zeros_like(P); np.add.at(acc, a, aus); np.add.at(acc, b, aus); l = np.linalg.norm(acc, axis=1); r = np.nonzero(l > 1e-6)[0]; d = acc[r] / l[r][:, None]; cnt = np.bincount(np.concatenate([a, b]), minlength=len(P))[r]; mit = np.clip(l[r] / cnt, .45, 1)
    kl = np.full(len(P), 1e9)
    for i in range(3): x, y, z = P[Q[:, i]], P[Q[:, (i + 1) % 3]], P[Q[:, (i + 2) % 3]]; h_ = np.linalg.norm(np.cross(y - x, z - x), axis=1) / np.maximum(np.linalg.norm(z - y, axis=1), 1e-9); np.minimum.at(kl, Q[:, i], h_)
    br = np.minimum(breit / mit, kl[r] * .45); neu = np.full(len(P), -1); neu[r] = len(P) + np.arange(len(r)); P2 = np.concatenate([P, P[r] - d * br[:, None]]); N2 = np.concatenate([N, N[r]]); gl = np.zeros(len(P), bool); gl[F[np.isin(M, [GLAS, KLAR, ROTGLAS])].reshape(-1)] = True; ki = np.where(gl[r], kipp * .4, kipp); N2[r] = unit(N[r] + d * ki[:, None]); F2 = F.copy(); q = neu[F2[pf]]; F2[pf] = np.where(q >= 0, q, F2[pf])
    neu = np.where(neu >= 0, neu, np.arange(len(P)))      # Ecke ohne Fase bleibt sie selbst: Index -1 zog duenne Dreiecke zur letzten Ecke des Netzes (gepunktete Linie vom Heck auf den Boden)
    S = np.concatenate([np.stack([a, b, neu[b]], 1), np.stack([a, neu[b], neu[a]], 1)]); return P2, N2, np.concatenate([F2, S]), np.concatenate([M, M[f], M[f]]), np.concatenate([U, U[r]]), np.concatenate([K, K[r]])

def umgebung(P, N, F, strahlen=96, weite=.9, boden=True, extra=None, bias=.004):
    """Umgebungsverdeckung je Punkt (embree), inkl. Boden y = 0"""
    from embreex import rtcore_scene as rs, rtcore as rc; from embreex.mesh_construction import TriangleMesh
    V = P; T_ = F
    if extra is not None: T_ = np.concatenate([F, extra[1] + len(P)]); V = np.concatenate([P, extra[0]])
    if boden: b = np.array([[-20, 0, -20], [20, 0, -20], [20, 0, 40], [-20, 0, 40.]]); T_ = np.concatenate([T_, np.array([[0, 2, 1], [0, 3, 2]]) + len(V)]); V = np.concatenate([V, b])
    sc = rs.EmbreeScene(); TriangleMesh(sc, V[T_].astype(np.float32)); rng = np.random.default_rng(3); u1, u2 = (np.arange(strahlen) + .5) / strahlen, (np.arange(strahlen) * .61803398875) % 1; r = np.sqrt(u1); L = np.stack([r * np.cos(2 * np.pi * u2), r * np.sin(2 * np.pi * u2), np.sqrt(1 - u1)], 1)
    h = np.where(np.abs(N[:, 1:2]) < .9, np.array([[0, 1., 0]]), np.array([[1., 0, 0]])); t = unit(np.cross(h, N)); bt = np.cross(N, t); acc = np.zeros(len(P))
    for l in L:
        d = t * l[0] + bt * l[1] + N * l[2]; x = sc.run((P + N * bias).astype(np.float32), d.astype(np.float32), query='DISTANCE'); acc += np.clip(np.where(x > 1e10, weite, x) / weite, 0, 1) ** .6
    return acc / strahlen

# ---------------------------------------------------------------- GLB
def glb(pfad, knoten):
    """knoten: [{name, trans, eltern, teile: [(P, N, F, UV, UV2, C, material)]}]"""
    bin_ = bytearray(); acc = []; bv = []; meshes = []; nodes = []; mats = []; mi = {}
    def put(a, typ, ct, ziel=34962):
        while len(bin_) % 4: bin_.append(0)
        o = len(bin_); bin_.extend(a.tobytes()); bv.append(dict(buffer=0, byteOffset=o, byteLength=a.nbytes, target=ziel)); d = dict(bufferView=len(bv) - 1, componentType=ct, count=len(a) if typ != 'SCALAR' else a.size, type=typ)
        if typ == 'VEC3' and ct == 5126: d['min'] = a.min(0).tolist(); d['max'] = a.max(0).tolist()
        acc.append(d); return len(acc) - 1
    namen = {k['name']: i for i, k in enumerate(knoten)}
    for k in knoten:
        n = dict(name=k['name'])
        if k.get('trans') is not None: n['translation'] = [float(x) for x in k['trans']]
        ch = [i for i, q in enumerate(knoten) if q.get('eltern') == k['name']]
        if ch: n['children'] = ch
        if k.get('teile'):
            pr = []
            for P, N, F, U, U2, C, m in k['teile']:
                if len(F) == 0: continue
                if m not in mi: mi[m] = len(mats); mats.append(dict(name=m, pbrMetallicRoughness=dict(baseColorFactor=[.6, .6, .6, 1], metallicFactor=0, roughnessFactor=.5), doubleSided=False))
                A = dict(POSITION=put(P.astype('<f4'), 'VEC3', 5126), NORMAL=put(unit(N).astype('<f4'), 'VEC3', 5126), TEXCOORD_0=put(U.astype('<f4'), 'VEC2', 5126), TEXCOORD_1=put(U2.astype('<f4'), 'VEC2', 5126), COLOR_0=put(np.clip(C, 0, 1).astype('<f4'), 'VEC4', 5126)); pr.append(dict(attributes=A, indices=put(F.astype('<u4').reshape(-1), 'SCALAR', 5125, 34963), material=mi[m]))
            if pr: meshes.append(dict(name=k['name'], primitives=pr)); n['mesh'] = len(meshes) - 1
        nodes.append(n)
    J = dict(asset=dict(version='2.0', generator='ZWEITAKT autos.py'), scene=0, scenes=[dict(nodes=[i for i, k in enumerate(knoten) if not k.get('eltern')])], nodes=nodes, meshes=meshes, materials=mats, accessors=acc, bufferViews=bv, buffers=[dict(byteLength=len(bin_))]); j = json.dumps(J, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
    while len(bin_) % 4: bin_.append(0)
    open(pfad, 'wb').write(struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(j) + 8 + len(bin_)) + struct.pack('<I4s', len(j), b'JSON') + j + struct.pack('<I4s', len(bin_), b'BIN\0') + bytes(bin_))
