"""ESSEN fuer den McDonald's: alles eigene Formen, keine Vorlage vom Hersteller, kein Firmenzeichen.
Aufruf:  python3 blender/mcd_essen.py bauen            Netze -> game/assets/models/mcd/essen.bin + essen.json (scripts/shop/mcd_tablett.gd liest beides)
         python3 blender/mcd_essen.py texturen         Koernung (krume, kruste, fleisch ...) -> game/assets/models/mcd/*.png
         python3 blender/mcd_essen.py bilder [nr ...]  kleine Bilder fuer den Bestellbildschirm (Cycles) -> game/assets/ui/mcd/<nr>.webp
         python3 blender/mcd_essen.py schau nr,nr ordner [stufe]   schnelle Ansicht
Masse in Metern, z nach oben, vorne (zum Esser, dort wird abgebissen) = -y. Im Spiel: x -> x, z -> y, -y -> +z.
Farben stehen als sRGB in den Eckpunkten, die Texturen liefern nur die Koernung dazu (grau, 1 = unveraendert).
Ein Ding = Liste von Teilen {m Netz, p Ort, d Drehung Grad, von, bis}: sichtbar, solange von <= Bissen < bis. '#' im Netznamen = Zahl der Bissen."""
import bpy, bmesh, json, math, os, sys
import numpy as np
from mathutils import Matrix, Euler
HIER = os.path.dirname(os.path.abspath(__file__)); SPIEL = os.path.join(HIER, '..', 'game')
AUS = os.path.join(SPIEL, 'assets/models/mcd'); BILD = os.path.join(SPIEL, 'assets/ui/mcd')
KARTE = json.load(open(os.path.join(SPIEL, 'data/mcd_karte.json')))
def sachen_nr(nr): return next(s for s in KARTE['sachen'] if s['nr'] == nr)
UV = 1 / .04                       # Koernung wiederholt sich alle 4 cm
STUFEN = 5

# ------------------------------------------------------------------ Rechnen
def hexf(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)])
def mix(a, b, k): k = np.asarray(k)[..., None]; return a * (1 - k) + b * k
def glatt(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
_perm = np.random.default_rng(5).permutation(256).astype(np.int64); _perm = np.concatenate([_perm] * 3)
_grad = np.random.default_rng(6).normal(size=(256, 3)); _grad /= np.linalg.norm(_grad, axis=1)[:, None]
def rausch(p, f=1.0, s=0):
    """Gradientenrauschen -1..1, p (n,3) in Metern, f = Wellen je Meter"""
    q = np.asarray(p) * f + np.array([s * 17.13, s * 7.7, s * 3.31]); i = np.floor(q).astype(np.int64); u = q - i; w = u * u * u * (u * (u * 6 - 15) + 10); i &= 255; o = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                g = _grad[_perm[_perm[_perm[i[:, 0] + a] + i[:, 1] + b] + i[:, 2] + c]]; d = u - np.array([a, b, c])
                o = o + (g * d).sum(1) * (w[:, 0] if a else 1 - w[:, 0]) * (w[:, 1] if b else 1 - w[:, 1]) * (w[:, 2] if c else 1 - w[:, 2])
    return o * 1.6
def wolke(p, f, n=3, s=0): return sum(rausch(p, f * 2 ** k, s + k * 5) * .5 ** k for k in range(n)) / (2 - .5 ** (n - 1))
def zufall(s): return np.random.default_rng(s)

# ------------------------------------------------------------------ Netze
def netz(name, V, F, mats=('a',), M=None):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in V], [], [tuple(int(i) for i in f) for f in F]); ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    for m in mats: me.materials.append(mat(m))
    if M is not None: me.polygons.foreach_set('material_index', np.asarray(M, np.int32))
    return ob
def mat(n): return bpy.data.materials.get(n) or bpy.data.materials.new(n)
def punkte(ob): a = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get('co', a); return a.reshape(-1, 3)
def setze(ob, V): ob.data.vertices.foreach_set('co', V.ravel()); ob.data.update()
def normalen(ob): a = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get('normal', a); return a.reshape(-1, 3)
def profil(h, rund=.45, bauch=1.0, n=5, innen=5):
    """Umriss einer Scheibe: [(Anteil Radius, z)] von oben Mitte ueber den Rand nach unten Mitte. rund = Rundung der Kante in Anteilen der Hoehe"""
    r = h * rund; k = r / .05; o = []
    for i in range(innen): o.append((i / innen * (1 - k), h))
    for i in range(n + 1): a = i / n * math.pi / 2; o.append((1 - k + k * math.sin(a), h - r + r * math.cos(a)))
    for i in range(n + 1): a = i / n * math.pi / 2; o.append((1 - k + k * math.cos(a), r - r * math.sin(a)))
    for i in range(innen - 1, -1, -1): o.append((i / innen * (1 - k), 0))
    return o
def scheibe(name, prof, R, seg=72, mats=('a',)):
    """geschlossener Koerper aus einem Umriss; R = Zahl oder Funktion(Winkel)"""
    th = np.arange(seg) / seg * 2 * math.pi; r = R(th) if callable(R) else np.full(seg, R); V = [(0, 0, prof[0][1])]; F = []
    for (q, z) in prof[1:-1]: V += list(zip(r * q * np.cos(th), r * q * np.sin(th), np.full(seg, z)))
    V.append((0, 0, prof[-1][1])); m = len(prof) - 2; e = len(V) - 1
    for i in range(seg):
        j = (i + 1) % seg; F.append((0, 1 + i, 1 + j)); F.append((e, 1 + (m - 1) * seg + j, 1 + (m - 1) * seg + i))
        for k in range(m - 1): a = 1 + k * seg; F.append((a + i, a + seg + i, a + seg + j, a + j))
    return netz(name, V, F, mats)
def beule(ob, *w):
    """Rauschen entlang der Normalen: (Hoehe, Wellen je m, Art, Startzahl)"""
    V = punkte(ob); N = normalen(ob); d = 0
    for h, f, art, s in w:
        x = wolke(V, f, 3, s)
        if art == 'schuppe': x = np.abs(x) * 2 - .5
        elif art == 'grat': x = .5 - np.abs(x) * 2
        elif art == 'koern': x = np.clip(rausch(V, f, s) * 1.5, -.3, 1)
        d = d + h * x
    setze(ob, V + N * np.asarray(d)[:, None]); return ob
def verein(*obs):
    """mehrere Koerper zu einem, ohne Schnitt"""
    V = []; F = []; M = []; n = 0; mats = []
    for o in obs:
        for m in o.data.materials:
            if m.name not in mats: mats.append(m.name)
        v = punkte(o); V.append(v); F += [[i + n for i in p.vertices] for p in o.data.polygons]; M += [mats.index(o.data.materials[p.material_index].name) for p in o.data.polygons]; n += len(v)
    r = netz(obs[0].name, np.concatenate(V), F, mats, M)
    for o in obs: weg(o)
    return r
def weg(o): me = o.data; bpy.data.objects.remove(o); bpy.data.meshes.remove(me)

# ------------------------------------------------------------------ Bisse. Ein Biss = Kreis (x, y, r), die Zaehne machen kleine Boegen
BISSE = [[], [(.002, -.052, .026)], [(-.030, -.036, .025)], [(.031, -.034, .025), (.001, -.027, .025)], [(-.036, -.006, .024), (.004, -.001, .026), (.040, -.004, .024)]]
def bisse_bis(s): return [b for k in range(1, s + 1) for b in BISSE[k]]
def drin(V, s, plus=0.0):
    x = np.zeros(len(V), bool)
    for i, (a, b, r) in enumerate(bisse_bis(s)):
        d = V[:, :2] - np.array([a, b]); th = np.arctan2(d[:, 1], d[:, 0]); x |= np.hypot(d[:, 0], d[:, 1]) < r + .0013 * np.abs(np.sin(th * 7 + i)) + plus
    return x
def messer(b, i, z0, z1, seed):
    a, y, r = b; n = 64; m = max(4, int((z1 - z0) / .0028)); th = np.arange(n) / n * 2 * math.pi; rr = r + .0013 * np.abs(np.sin(th * 7 + i)); V = []; F = []
    for k in range(m + 1): z = z0 + (z1 - z0) * k / m; V += list(zip(a + rr * np.cos(th), y + rr * np.sin(th), np.full(n, z)))
    V = np.array(V); w = np.stack([np.cos(np.tile(th, m + 1)), np.sin(np.tile(th, m + 1)), np.zeros(len(V))], 1); V += w * (wolke(V, 220, 3, seed) * .0014)[:, None]
    for k in range(m):
        for q in range(n): j = (q + 1) % n; F.append((k * n + q, k * n + j, k * n + n + j, k * n + n + q))
    F.append(tuple(range(n - 1, -1, -1))); F.append(tuple(m * n + q for q in range(n))); return netz('messer', V, F, ('innen',))
def kopie(ob): o = ob.copy(); o.data = ob.data.copy(); bpy.context.scene.collection.objects.link(o); return o
def beisse(ob, s, seed=0, bis=None):
    """fester Koerper: Bisse herausschneiden, die Schnittflaeche bekommt das Material innen"""
    if s == 0: return kopie(ob)
    o = kopie(ob); V = punkte(o); z0, z1 = V[:, 2].min() - .004, V[:, 2].max() + .004
    for i, b in enumerate(bis or bisse_bis(s)):
        c = messer(b, i, z0, z1, seed + i); md = o.modifiers.new('b', 'BOOLEAN'); md.object = c; md.operation = 'DIFFERENCE'; md.solver = 'MANIFOLD'; md.material_mode = 'TRANSFER'
        dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); alt = o.data; o.data = me; bpy.data.meshes.remove(alt); weg(c)
    return o
def inseln(o, s, R=.050):
    """lose Stuecke, die nach dem Biss in der Luft haengen wuerden, fallen weg"""
    if s == 0: return o
    bm = bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table(); neu = set(bm.verts); tot = []
    while neu:
        v = neu.pop(); L = [v]; st = [v]
        while st:
            for e in st.pop().link_edges:
                for w in e.verts:
                    if w in neu: neu.discard(w); L.append(w); st.append(w)
        P = np.array([w.co for w in L]); m = P.mean(0); 
        if math.hypot(m[0], m[1]) > R or drin(np.array([m]), s, -.002)[0]: tot += L
    bmesh.ops.delete(bm, geom=tot, context='VERTS'); bm.to_mesh(o.data); bm.free(); return o
def zupfe(ob, s):
    """duenne Blaetter und Streifen: was im Biss liegt, faellt weg"""
    o = kopie(ob)
    if s == 0: return o
    x = drin(punkte(o), s, .0006); bm = bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table(); bmesh.ops.delete(bm, geom=[v for v in bm.verts if x[v.index]], context='VERTS'); bm.to_mesh(o.data); bm.free(); return o

# ------------------------------------------------------------------ Farben je Netz: f(V, N, innen) -> sRGB
def rand(V, h, stark=.30, breit=.0022):
    """Schatten in den Fugen zwischen den Schichten"""
    z = V[:, 2]; return 1 - stark * (1 - glatt(0, breit, np.minimum(np.abs(z), np.abs(h - z))))
def f_brot(h, oben, hell=1.0, ton='#b06a26', kuppel=True):
    T, M, U, K = hexf(ton), hexf('#cf9246'), hexf('#eccb93'), hexf('#f7e8c6')
    def f(V, N, innen):
        z = V[:, 2]; k = wolke(V, 90, 3, 3); r = np.hypot(V[:, 0], V[:, 1])
        if oben: a = np.clip(z / h + k * .10, 0, 1); c = mix(mix(U, M, glatt(.05, .34, a)), T, glatt(.30, .85, a)); c = mix(c, hexf('#8c4d18'), .35 * glatt(.1, .9, wolke(V, 260, 2, 9)) * glatt(.5, 1, a)); u = N[:, 2] < -.6
        else: c = mix(mix(U, M, .55 + .4 * k), hexf('#b87b35'), glatt(.35, -.4, N[:, 2]) * .8); u = N[:, 2] > .6
        c = mix(c, mix(hexf('#f0d6a2'), hexf('#b77b3c'), glatt(-.1, .5, wolke(V, 150, 3, 4))), u * 1.0)
        kr = mix(K, hexf('#e2c48e'), glatt(.0, .7, wolke(V, 420, 2, 6))); c = np.where(innen[:, None], kr, c); s = rand(V, h if not oben else 9, .34); return np.clip(c * hell * s[:, None], 0, 1)
    return f
def f_fleisch(h):
    def f(V, N, innen):
        k = wolke(V, 260, 3, 2); c = mix(hexf('#6b3d22'), hexf('#3b1e11'), glatt(-.35, .45, k)); c = mix(c, hexf('#8a5430'), .55 * glatt(.25, .6, rausch(V, 700, 8))); i = mix(hexf('#8b5a3c'), hexf('#6b3f28'), glatt(-.3, .4, wolke(V, 480, 2, 7)))
        return np.where(innen[:, None], i, c) * rand(V, h, .36)[:, None]
    return f
def f_panade(h, a='#d3943f', b='#a9621d', c_='#edc67a', in1='#f5ead2', in2='#e2cfa8', punkte_=None):
    def f(V, N, innen):
        k = wolke(V, 330, 3, 3); c = mix(hexf(a), hexf(b), glatt(-.05, .55, k)); c = mix(c, hexf(c_), .8 * glatt(.15, .6, wolke(V, 520, 2, 11))); st = wolke(V * np.array([1, 1, 2.2]), 210, 3, 5); i = mix(hexf(in1), hexf(in2), glatt(-.2, .5, st))
        if punkte_:
            for q, (fa, s) in enumerate(punkte_): i = mix(i, hexf(fa), glatt(.42, .5, rausch(V, 330, s)) * .9)
        d = np.minimum(np.abs(V[:, 2]), np.abs(h - V[:, 2])); i = mix(hexf(a), i, glatt(.0008, .0022, d)); return np.where(innen[:, None], i, c) * rand(V, h, .3)[:, None]
    return f
def f_einfarbig(a, b=None, f_=150, st=.5):
    def f(V, N, innen): return mix(hexf(a), hexf(b or a), glatt(-st, st, wolke(V, f_, 2, 4)))
    return f
def f_kaese(a='#f7a81b', b='#ffc244'):
    def f(V, N, innen): r = np.hypot(V[:, 0], V[:, 1]); return mix(hexf(a), hexf(b), glatt(.3, 1, N[:, 2]) * .5) * (1 - .22 * glatt(.047, .040, r))[:, None]
    return f

NETZE = {}; HOCH = {}
def _merke(name, ob, farbe, winkel=38, uv=UV):
    NETZE[name] = aufnehmen(ob, farbe, winkel, uv); weg(ob)
def aufnehmen(ob, farbe, winkel, uv):
    """fertige Ecken je Material: Ort, Normale, UV (Kasten-Abbildung), Farbe, Dreiecke"""
    me = ob.data; me.shade_smooth(); me.set_sharp_from_angle(angle=math.radians(winkel)); me.calc_loop_triangles(); nl = len(me.loops); vi = np.empty(nl, np.int32); me.loops.foreach_get('vertex_index', vi); P = punkte(ob); cn = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get('vector', cn); cn = cn.reshape(-1, 3)
    nt = len(me.loop_triangles); T = np.empty(nt * 3, np.int32); me.loop_triangles.foreach_get('loops', T); T = T.reshape(-1, 3); mi = np.empty(nt, np.int32); me.loop_triangles.foreach_get('material_index', mi); names = [m.name for m in me.materials]; o = {}
    for k, n in enumerate(names):
        t = T[mi == k]
        if not len(t): continue
        l = np.unique(t); V = P[vi[l]]; N = cn[l]; N = N / np.maximum(np.linalg.norm(N, axis=1), 1e-9)[:, None]; innen = np.full(len(l), n == 'innen'); C = np.clip(farbe(V, N, innen) if callable(farbe) else farbe[n](V, N, innen), 0, 1)
        fn = np.zeros((nl, 3)); pt = P[vi[t]]; g = np.cross(pt[:, 1] - pt[:, 0], pt[:, 2] - pt[:, 0])
        for c in range(3): np.add.at(fn, t[:, c], g)
        ax = np.abs(fn[l]).argmax(1); U = np.where((ax == 0)[:, None], V[:, [1, 2]], np.where((ax == 1)[:, None], V[:, [0, 2]], V[:, [0, 1]])) * uv
        mn = MATNAME.get((ob.name.split('.')[0], n), n)
        K = np.concatenate([np.round(V * 2e5), np.round(N * 60), np.round(U * 500), np.round(C * 255)], 1).astype(np.int64); _, erst, inv = np.unique(K, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); um = np.empty(nl, np.int64); um[l] = inv
        o[mn] = dict(V=V[erst], N=N[erst], U=U[erst], C=C[erst], I=um[t])
    return o
MATNAME = {}

# ------------------------------------------------------------------ BURGER: Schichten. Name -> (Hoehe, Netz, Farbe, Materialien, fest?)
def welle(s, a=.03, n=4):
    q = zufall(s); ph = q.uniform(0, 6.28, n); am = q.uniform(.3, 1, n) * a / np.arange(1, n + 1); return lambda th: 1 + sum(am[i] * np.sin((i + 2) * th + ph[i]) for i in range(n))
def deckel(R, h, sesam=0, seed=1, unruhe=.0006):
    p = [(0, h), (.16, h * .992), (.32, h * .955), (.48, h * .89), (.62, h * .795), (.74, h * .675), (.84, h * .54), (.92, h * .40), (.975, h * .26), (1, h * .14), (.985, h * .06), (.95, h * .012), (.88, 0), (.7, 0), (.45, 0), (.2, 0), (0, 0)]
    w = welle(seed, .018); o = scheibe('deckel', p, lambda th: R * w(th), 80); beule(o, (unruhe, 70, '', seed), (.00016, 420, '', seed + 1)); return o
def sesamkerne(R, h, n, seed):
    q = zufall(seed); L = []; vers = 0
    while len(L) < n and vers < 9000:
        vers += 1; a = q.uniform(0, 6.283); r = R * .86 * math.sqrt(q.uniform(0, 1)); x, y = r * math.cos(a), r * math.sin(a)
        if r > R * .55 and q.uniform() < .45 * (r / R): continue
        if all((x - b[0]) ** 2 + (y - b[1]) ** 2 > .0040 ** 2 for b in L): L.append((x, y, q.uniform(0, 6.283), q.uniform(.85, 1.18)))
    return L
def kern(seg=6):
    V = [(-.5, 0, 0)]; F = []
    for t, b in ((-.34, .27), (.02, .45), (.34, .27)):
        for i in range(seg): a = i / seg * 6.2832; V.append((t, b * math.cos(a), max(-.10, .30 * b / .43 * math.sin(a))))
    V.append((.5, 0, 0))
    for i in range(seg):
        j = (i + 1) % seg; F.append((0, 1 + j, 1 + i)); F.append((len(V) - 1, 1 + 2 * seg + i, 1 + 2 * seg + j)); F += [(1 + k * seg + i, 1 + k * seg + j, 1 + k * seg + seg + j, 1 + k * seg + seg + i) for k in range(2)]
    return np.array(V), F
def streue(ob, L, gr, h_von, s, seed, dicke=1.0):
    """Kerne auf die Oberflaeche von ob legen (nicht im Biss)"""
    from mathutils.bvhtree import BVHTree
    bv = BVHTree.FromPolygons([v.co for v in ob.data.vertices], [p.vertices for p in ob.data.polygons]); K, KF = kern(); V = []; F = []; n = 0
    for x, y, a, g in L:
        if s and drin(np.array([[x, y, 0]]), s, .0012)[0]: continue
        t = bv.ray_cast((x, y, h_von), (0, 0, -1)); 
        if t[0] is None: continue
        z = np.array(t[1]); ax = np.array([math.cos(a), math.sin(a), 0]); ax -= z * ax.dot(z); ax /= np.linalg.norm(ax); ay = np.cross(z, ax); B = np.stack([ax, ay, z * dicke], 1); V.append((K * gr * g) @ B.T + np.array(t[0]) + z * gr * .06); F += [[i + n for i in f] for f in KF]; n += len(K)
    return netz('kerne', np.concatenate(V), F, ('kern',)) if V else None
def streifen(n, R, h, laenge, breite, seed, dreh=1.0, dicke=.0006, rmin=0.0):
    """Eisbergsalat, Roestzwiebeln, Rettich: gebogene Baender kreuz und quer"""
    q = zufall(seed); V = []; F = []; e = 0; m = 7
    for i in range(n):
        a = q.uniform(0, 6.283); r = R * max(rmin, math.sqrt(q.uniform(0, 1))) * .92; c = np.array([r * math.cos(a), r * math.sin(a), q.uniform(.1, .9) * h]); d = q.uniform(0, 6.283); L = laenge * q.uniform(.6, 1.25); b = breite * q.uniform(.6, 1.3); kr = q.uniform(-1.6, 1.6) * dreh; ro = q.uniform(-1.2, 1.2); hz = q.uniform(-.0016, .0022); W = []
        for k in range(m):
            t = k / (m - 1) - .5; w = d + kr * t; p = c + np.array([math.cos(d + kr * t * .5) * t * L, math.sin(d + kr * t * .5) * t * L, hz * math.cos(t * 5) + .0011 * math.sin(t * 9 + i)]); sn = np.array([-math.sin(w), math.cos(w), 0]); tw = ro + t * 1.5 * dreh; v = sn * math.cos(tw) + np.array([0, 0, 1]) * math.sin(tw) * .55; bb = b * (1 - .35 * abs(2 * t) ** 3); W.append((p - v * bb / 2, p + v * bb / 2))
        rr = [np.hypot(*w[0][:2]) for w in W]
        if max(rr) > R * 1.12: continue
        for u, v in W: V += [u, v]
        F += [(e + 2 * k, e + 2 * k + 1, e + 2 * k + 3, e + 2 * k + 2) for k in range(m - 1)]; e += 2 * m
    V = np.array(V); V[:, 2] = np.clip(V[:, 2], 0, h); return netz('streifen', V, F)
def blatt(R, seed, h):
    """krauses Salatblatt: Scheibe, deren Rand Wellen wirft"""
    q = zufall(seed); n = 132; m = 13; V = [(0, 0, h * .4)]; F = []; ph = q.uniform(0, 6.28, 4)
    for k in range(1, m + 1):
        t = k / m
        for i in range(n):
            a = i / n * 6.2832; wa = glatt(.55, 1, np.array(t)) * (.0042 * math.sin(a * 13 + ph[0] + 1.2 * math.sin(3 * a)) + .0024 * math.sin(a * 29 + ph[1])); r = R * t * (1 + .05 * math.sin(3 * a + ph[2]) + .03 * math.sin(7 * a + ph[3]) * t); V.append((r * math.cos(a), r * math.sin(a), h * .4 + float(wa) - .010 * max(0, t - .86) / .14 * (.6 + .4 * math.sin(2 * a + ph[2]))))
    for i in range(n):
        j = (i + 1) % n; F.append((0, 1 + i, 1 + j)); F += [(1 + k * n + i, 1 + k * n + n + i, 1 + k * n + n + j, 1 + k * n + j) for k in range(m - 1)]
    return netz('blatt', V, F)
def kaesescheibe(a=.093, d=.0026, auf=.0485, dreh=.5):
    n = 24; V = []; F = []
    for s in (1, 0):
        for i in range(n + 1):
            for j in range(n + 1):
                x, y = (i / n - .5) * a, (j / n - .5) * a; ec = max(0, abs(x) - a / 2 + .009) ** 2 + max(0, abs(y) - a / 2 + .009) ** 2
                if ec > 0 and abs(x) > a / 2 - .009 and abs(y) > a / 2 - .009: k = .009 / max(math.sqrt(ec), .009); x = math.copysign(a / 2 - .009 + (abs(x) - a / 2 + .009) * k, x); y = math.copysign(a / 2 - .009 + (abs(y) - a / 2 + .009) * k, y)
                r = math.hypot(x, y); ue = max(0, r - auf); z = -4.2 * ue ** 1.35 if ue else 0; r2 = auf + ue * .72 if ue else r; f = r2 / r if ue else 1; V.append((x * f, y * f, (d if s else 0) + z - .0005 * rausch(np.array([[x, y, 0]]), 60, 2)[0]))
    N = (n + 1) ** 2; g = lambda i, j: i * (n + 1) + j
    for i in range(n):
        for j in range(n): F.append((g(i, j), g(i + 1, j), g(i + 1, j + 1), g(i, j + 1))); F.append((N + g(i, j), N + g(i, j + 1), N + g(i + 1, j + 1), N + g(i + 1, j)))
        for p, q in (((i, 0), (i + 1, 0)), ((i + 1, n), (i, n)), ((0, i + 1), (0, i)), ((n, i), (n, i + 1))): F.append((g(*q), g(*p), N + g(*p), N + g(*q)))
    V = np.array(V); c, s = math.cos(dreh), math.sin(dreh); V[:, :2] = V[:, :2] @ np.array([[c, s], [-s, c]]); o = netz('kaese', V, F); return o
def klecks(R, h, seed, tropfen=7):
    """Sosse: flacher Fladen, am Rand laufen Nasen herunter"""
    q = zufall(seed); T = [(q.uniform(0, 6.283), q.uniform(.10, .22), q.uniform(.004, .0085)) for _ in range(tropfen)]
    def Rf(th): r = np.full(len(th), R * .97) * welle(seed + 1, .03, 5)(th); return r + sum(l * np.exp(-((((th - a + math.pi) % (2 * math.pi)) - math.pi) / b) ** 2) * .6 for a, b, l in T)
    o = scheibe('sosse', profil(h, .48, n=4, innen=4), Rf, 96); V = punkte(o); r = np.hypot(V[:, 0], V[:, 1]); V[:, 2] -= np.maximum(0, r - R * .99) ** 1.25 * 3.2; setze(o, V); return o
def tomaten(seed=3):
    L = []
    for i, (x, y, z, k) in enumerate(((-.017, -.012, 0, .05), (.019, .004, .0016, -.07), (-.004, .022, .003, .02))):
        o = scheibe('tomate', profil(.0052, .42, n=3, innen=8), lambda th: .0335 * welle(seed + i, .02)(th), 56); V = punkte(o); V[:, 2] += V[:, 0] * k; V += (x, y, z); setze(o, V); L.append(o)
    return L
def gurken():
    L = []
    for i, (x, y, z) in enumerate(((-.022, -.030, 0), (.024, -.026, .0006), (.002, .026, .0004))):
        o = scheibe('gurke', profil(.0026, .3, n=2, innen=5), lambda th: .0185 * (1 + .025 * np.abs(np.sin(th * 11)) + .02 * np.sin(2 * th + i)), 66); V = punkte(o); V[:, 2] += .0009 * np.sin(V[:, 0] * 160 + i); V += (x, y, z); setze(o, V); L.append(o)
    return L
def zwiebelringe(seed=4):
    q = zufall(seed); L = []
    for i in range(9):
        r = q.uniform(.012, .030); a = q.uniform(0, 6.283); e = .05 - r + .002; x, y = q.uniform(.3, 1) * e * math.cos(a), q.uniform(.3, 1) * e * math.sin(a); z = q.uniform(0, .0022); n = 44; V = []; F = []; w = welle(seed + i, .08)
        for k in range(n): t = k / n * 6.2832; rr = r * w(np.array([t]))[0]; V += [(x + (rr + b) * math.cos(t), y + (rr + b) * math.sin(t), z + c + .0008 * math.sin(3 * t + i)) for b, c in ((-.0011, 0), (.0011, 0), (.0008, .0026), (-.0008, .0026))]
        for k in range(n): j = (k + 1) % n; F += [(4 * k + c, 4 * j + c, 4 * j + (c + 1) % 4, 4 * k + (c + 1) % 4) for c in range(4)]
        L.append(netz('ring', V, F))
    return L
def speck(seed=6):
    L = []
    for i, (y, d) in enumerate(((-.019, .10), (.017, -.13))):
        n = 46; m = 9; V = []; F = []; q = zufall(seed + i); ph = q.uniform(0, 6)
        for s in (1, 0):
            for a in range(n + 1):
                for b in range(m + 1):
                    x = (a / n - .5) * .122; v = (b / m - .5) * (.027 + .003 * math.sin(x * 90 + ph)); z = .0021 * math.sin(x * 210 + ph + v * 40) + .0010 * math.sin(x * 420 + v * 130) + .0026; ue = max(0, abs(x) - .050); V.append((x - math.copysign(ue * .25, x), v + .0015 * math.sin(x * 70 + ph), z + (.0016 if s else 0) - ue * .85))
        N = (n + 1) * (m + 1); g = lambda a, b: a * (m + 1) + b
        for a in range(n):
            for b in range(m): F.append((g(a, b), g(a + 1, b), g(a + 1, b + 1), g(a, b + 1))); F.append((N + g(a, b), N + g(a, b + 1), N + g(a + 1, b + 1), N + g(a + 1, b)))
            F.append((g(a + 1, 0), g(a, 0), N + g(a, 0), N + g(a + 1, 0))); F.append((g(a, m), g(a + 1, m), N + g(a + 1, m), N + g(a, m)))
        for b in range(m): F.append((g(0, b), g(0, b + 1), N + g(0, b + 1), N + g(0, b))); F.append((g(n, b + 1), g(n, b), N + g(n, b), N + g(n, b + 1)))
        V = np.array(V); c, s_ = math.cos(d), math.sin(d); V[:, :2] = V[:, :2] @ np.array([[c, s_], [-s_, c]]); V[:, 1] += y; V[:, 2] += i * .0012; L.append(netz('speck', V, F))
    return L
def f_speck(V, N, innen):
    t = V[:, 1] + .0012 * np.sin(V[:, 0] * 80); s = np.sin(t * 720 + 1.6 * wolke(V, 60, 2, 3)); c = mix(hexf('#a8402a'), hexf('#7a2618'), glatt(-.3, .5, wolke(V, 160, 2, 5))); c = mix(c, hexf('#eec9a0'), .85 * glatt(.45, .8, s)); return mix(c, hexf('#5b2314'), .5 * glatt(.2, .6, wolke(V, 240, 2, 8)))
def f_tomate(V, N, innen): return mix(mix(hexf('#d93a22'), hexf('#ee6a45'), glatt(-.3, .5, wolke(V, 190, 2, 5))), hexf('#b81d12'), glatt(.5, .15, np.abs(N[:, 2])))
def f_gurke(V, N, innen): return mix(mix(hexf('#a9b04a'), hexf('#c6c76a'), glatt(-.3, .5, wolke(V, 260, 2, 5))), hexf('#4f6420'), glatt(.6, .2, np.abs(N[:, 2])))
def f_salat(V, N, innen): r = np.hypot(V[:, 0], V[:, 1]); k = wolke(V, 45, 2, 5); return mix(mix(hexf('#e9efc0'), hexf('#a9cf62'), glatt(-.35, .45, k)), hexf('#6fa336'), .7 * glatt(.1, .55, wolke(V, 85, 2, 9)))
def f_blatt(V, N, innen): r = np.hypot(V[:, 0], V[:, 1]); th = np.arctan2(V[:, 1], V[:, 0]); ad = np.abs(np.sin(th * 9 + 8 * wolke(V, 40, 2, 3))); c = mix(hexf('#d3e39a'), hexf('#86b944'), glatt(.022, .050, r)); c = mix(c, hexf('#4f8a26'), glatt(.048, .058, r) * .85); return mix(c, hexf('#dcebaa'), .45 * glatt(.12, 0, ad) * glatt(.06, .03, r))
def f_zwiebel(V, N, innen): return mix(hexf('#f6f1e6'), hexf('#e3dccb'), glatt(-.4, .4, wolke(V, 120, 2, 5)))
def f_roest(V, N, innen): return mix(hexf('#c07a2c'), hexf('#7d4214'), glatt(-.4, .4, wolke(V, 160, 2, 5)))
def f_roesti(h):
    def f(V, N, innen):
        P = V @ np.array([[.8, .6, 0], [-.6, .8, 0], [0, 0, 1]]) * np.array([1, .32, 1.6]); k = wolke(P, 420, 3, 3); c = mix(hexf('#dfa044'), hexf('#a8661d'), glatt(-.15, .5, k)); c = mix(c, hexf('#f0cb7e'), .75 * glatt(.2, .55, wolke(P, 520, 2, 12))); i = mix(hexf('#f3e2ae'), hexf('#dcbf78'), glatt(-.3, .4, k)); return np.where(innen[:, None], i, c) * rand(V, h, .3)[:, None]
    return f
def f_kaesebrot(h):
    B = f_brot(h, True, ton='#b5722c')
    def f(V, N, innen):
        c = B(V, N, innen); k = wolke(V, 75, 3, 21); oben = glatt(.2, .55, N[:, 2]); a = glatt(-.12, .1, k) * oben; ka = mix(hexf('#f0b43c'), hexf('#b4631a'), glatt(-.2, .55, wolke(V, 240, 3, 23))); sp = glatt(.33, .42, rausch(V, 170, 25)); ka = mix(ka, hexf('#8a2f1c'), sp); return np.where(innen[:, None], c, mix(c, ka, a))
    return f
def patty(R, h, seed, grob=1.0):
    w = welle(seed, .035, 6); o = scheibe('patty', profil(h, .42, n=5, innen=5), lambda th: R * w(th), 88); return beule(o, (.0011 * grob, 170, '', seed), (.0007 * grob, 420, 'koern', seed + 1))
def kruste(R, h, seed, grob=1.0, form=.05, seg=104, rundheit=.46):
    w = welle(seed, form, 6); o = scheibe('kruste', profil(h, rundheit, n=7, innen=8), lambda th: R * w(th), seg); return beule(o, (.0016 * grob, 95, 'schuppe', seed), (.0011 * grob, 260, 'schuppe', seed + 1), (.0006 * grob, 520, 'koern', seed + 2))
def quadrat(a, r):
    def R(th): c, s = np.abs(np.cos(th)), np.abs(np.sin(th)); k = 5.0; return a / (c ** k + s ** k) ** (1 / k)
    return R
def fischblock():
    o = scheibe('fisch', profil(.0145, .30, n=6, innen=8), quadrat(.0415, 0), 104); return beule(o, (.0005, 190, 'schuppe', 4), (.0006, 560, 'koern', 5))

def B1(h, R, ses, seed, ton='#b06a26', hell=1.0): return h, lambda: deckel(R, h, seed=seed), f_brot(h, True, hell, ton), dict(a='kruste', innen='krume'), ('sesam', R, h, ses, seed) if ses else True
def B0(h, R, seed): return h, lambda: beule(scheibe('unten', profil(h, .40, n=6, innen=5), lambda th: R * welle(seed, .016)(th), 80), (.0004, 80, '', seed)), f_brot(h, False), dict(a='kruste', innen='krume'), True
SCHICHT = {
    'b_o': B1(.027, .0475, 0, 1), 'b_o_s': B1(.031, .0515, 120, 2), 'b_o_glatt': B1(.033, .0530, 0, 3, '#a85f1e'), 'b_u': B0(.0135, .0470, 4), 'b_u_s': B0(.0145, .0510, 5), 'b_u_glatt': B0(.0150, .0525, 6), 'b_u_kaese': B0(.0150, .0520, 7),
    'b_o_kaese': (.030, lambda: beule(deckel(.0525, .030, seed=8), (.0009, 90, '', 21), (.0007, 260, 'koern', 25)), f_kaesebrot(.030), dict(a='kruste', innen='krume'), True),
    'b_m': (.0125, lambda: beule(scheibe('mitte', profil(.0125, .40, n=5, innen=5), lambda th: .0500 * welle(9, .02)(th), 80), (.0005, 90, '', 9)), f_brot(.0125, False), dict(a='kruste', innen='krume'), True),
    'rind': (.0085, lambda: patty(.0500, .0085, 11), f_fleisch(.0085), dict(a='fleisch', innen='fleisch'), True), 'rind_dick': (.0135, lambda: patty(.0530, .0135, 12, 1.2), f_fleisch(.0135), dict(a='fleisch', innen='fleisch'), True),
    'huhn': (.0115, lambda: kruste(.0480, .0115, 13, .55, .02), f_panade(.0115), dict(a='panade', innen='faser'), True), 'huhn_gross': (.0135, lambda: kruste(.0530, .0135, 14, .6, .025), f_panade(.0135), dict(a='panade', innen='faser'), True),
    'kross': (.0165, lambda: kruste(.0555, .0165, 15, 1.35, .075, 120), f_panade(.0165, '#cf8a36', '#9a531a', '#eebf6c'), dict(a='panade', innen='faser'), True),
    'fisch': (.0145, fischblock, f_panade(.0145, '#d9a04a', '#b4742a', '#f0ce86', '#faf6ec', '#e6e0d2'), dict(a='panade', innen='faser'), True),
    'veggie': (.0125, lambda: kruste(.0520, .0125, 16, .6, .03), f_panade(.0125, '#c58c3a', '#93601f', '#e0ba68', '#d9c98a', '#b9a862', [('#5f8a35', 31), ('#d9772b', 32), ('#e8c64a', 33)]), dict(a='panade', innen='faser'), True),
    'roesti': (.0105, lambda: kruste(.0525, .0105, 17, .8, .045), f_roesti(.0105), dict(a='panade', innen='faser'), True),
    'kaese': (.0022, lambda: kaesescheibe(), f_kaese(), dict(a='kaese', innen='kaese'), True), 'kaese_hell': (.0024, lambda: kaesescheibe(.097, .0026, .050, .2), f_kaese('#f3d070', '#f9e19a'), dict(a='kaese', innen='kaese'), True),
    'eisberg': (.0085, lambda: streifen(150, .0520, .0095, .034, .0052, 18), f_salat, dict(a='salat'), False), 'blatt': (.0050, lambda: blatt(.0585, 19, .005), f_blatt, dict(a='salat'), False),
    'roestzwiebel': (.0070, lambda: streifen(110, .0500, .0085, .017, .0032, 20, 2.0), f_roest, dict(a='panade'), False),
    'tomate': (.0062, tomaten, f_tomate, dict(a='tomate', innen='tomate'), 'liste'), 'gurke': (.0028, gurken, f_gurke, dict(a='tomate', innen='tomate'), 'liste'), 'zwiebel': (.0032, zwiebelringe, f_zwiebel, dict(a='gemuese', innen='gemuese'), 'liste'), 'speck': (.0042, speck, f_speck, dict(a='speck', innen='speck'), 'liste'),
    's_hell': (.0024, lambda: klecks(.0470, .0030, 21), f_einfarbig('#fbf6e4', '#f3ead0'), dict(a='sosse', innen='sosse'), True), 's_rot': (.0022, lambda: klecks(.0440, .0028, 22), f_einfarbig('#b8190c', '#d02a14'), dict(a='sosse', innen='sosse'), True),
    's_mac': (.0026, lambda: klecks(.0480, .0032, 23, 9), f_einfarbig('#f0c78e', '#f6d8a8'), dict(a='sosse', innen='sosse'), True), 's_trueffel': (.0024, lambda: klecks(.0490, .0030, 24), lambda V, N, i: mix(hexf('#e6d9b8'), hexf('#3a2c20'), glatt(.40, .5, rausch(V, 420, 5)) * .8), dict(a='sosse', innen='sosse'), True),
}
def schichten(nur=None):
    for name, (h, mach, farbe, mats, art) in SCHICHT.items():
        if nur and name not in nur: continue
        ob = mach(); L = ob if art == 'liste' else [ob]
        for s in range(STUFEN):
            if art is False: r = inseln(zupfe(ob, s), s)
            else:
                T = [beisse(o, s, 7 * i + len(name)) for i, o in enumerate(L)]; T = [t for t in T if len(t.data.polygons)]
                if not T: NETZE['%s_%d' % (name, s)] = {}; continue
                r = verein(*T) if len(T) > 1 else T[0]
                if art == 'liste': r = inseln(r, s)
                if not len(r.data.polygons): NETZE['%s_%d' % (name, s)] = {}; weg(r); continue
            d = aufnehmen(r, farbe, 40, UV); d = {mats.get(k, k): v for k, v in d.items()} if len(set(mats.values())) == len(mats) or 'innen' not in d or 'a' not in d else zusammen(d, mats)
            if isinstance(art, tuple):
                k = streue(ob, sesamkerne(art[1], art[2], art[3], art[4]), .0038, .06, s, 3)
                if k is not None: d.update({'kern': aufnehmen(k, f_einfarbig('#f3deb0', '#dcb878', 600, .3), 60, UV)['kern']}); weg(k)
            NETZE['%s_%d' % (name, s)] = d; weg(r)
        for o in L: weg(o)
        HOCH[name] = h
def zusammen(d, mats):
    o = {}
    for k, v in d.items():
        n = mats.get(k, k)
        if n in o: a = o[n]; v = {q: np.concatenate([a[q], v[q] + (len(a['V']) if q == 'I' else 0)]) for q in a}
        o[n] = v
    return o

# ------------------------------------------------------------------ DRUCK: ein Bild fuer alle Packungen. Eigene Streifenmuster, kein Firmenzeichen
CREME, GELB, ROT_, GRUEN, DUNKEL, KARTON = '#f4ecd8', '#f2b41b', '#c33a22', '#2f5b3a', '#2b2723', '#c9a878'
G = 2048
FELD = {}
def _felder():
    x = y = 0
    for i, n in enumerate(('b_cola', 'b_zero', 'b_fanta', 'b_sprite', 'b_tee', 'b_shake', 'b_heiss', 'b_eis')): FELD[n] = (i % 4 * 512, i // 4 * 256, 512, 256)
    FELD['wrap'] = (0, 512, 512, 256); FELD['tasche_a'] = (512, 512, 512, 128); FELD['tasche_p'] = (512, 640, 512, 128); FELD['flasche'] = (1024, 512, 512, 128); FELD['karte'] = (1024, 640, 200, 126); FELD['gross'] = (1536, 512, 512, 256)
    for i, n in enumerate((40, 41, 42, 43, 9)): FELD['dip_%d' % n] = (1230 + i % 2 * 128 if i < 2 else 1230 + (i - 2) * 100, 640, 98, 126) if False else (i * 128, 1536, 128, 128)
    for i, s in enumerate([s for s in KARTE['sachen'] if s.get('form') in ('schachtel_burger',)]): FELD['box_%d' % s['nr']] = (i % 8 * 256, 768 + i // 8 * 256, 256, 256)
    for i, n in enumerate(('pommes', 'pommes_s', 'nuggets', 'snack', 'tuete', 'bon', 'papier')): FELD[n] = (i * 256, 1664, 256, 256)
    FELD['nummer'] = (1792, 1280, 256, 512); FELD['weiss'] = (1290, 645, 60, 60); FELD['karton'] = (1370, 645, 60, 60); FELD['griff'] = (1450, 645, 60, 60); FELD['gelb'] = (1290, 712, 60, 50); FELD['dunkel'] = (1370, 712, 60, 50)
_felder()
def rgb(h): return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))
def drucke():
    from PIL import Image, ImageDraw, ImageFont
    I = Image.new('RGB', (G, G), rgb(CREME)); D = ImageDraw.Draw(I); SCHR = os.path.join(SPIEL, 'assets/ui/fonts/'); f = lambda n, g: ImageFont.truetype(SCHR + n, g)
    def flaeche(n, fa): x, y, w, h = FELD[n]; D.rectangle((x, y, x + w - 1, y + h - 1), fill=rgb(fa))
    def boegen(n, cx, unten, r, farben, dick, luecke=.0, dehn=1.0):
        """uebereinander liegende Streifen, oben rund: ein Muster wie die Tafeln im Laden"""
        x, y, w, h = FELD[n]; L = Image.new('RGBA', (w * 2, h * 2)); d = ImageDraw.Draw(L)
        k = 0
        while r > dick: fa = farben[k % len(farben)]; a, b = (cx - r) * 2, (cx + r) * 2; t = unten * 2; o = t - r * 2 * dehn; d.pieslice((a, o - r * 2, b, o + r * 2), 180, 360, fill=rgb(fa) + (255,)); d.rectangle((a, o, b, t), fill=rgb(fa) + (255,)); r -= dick; k += 1
        L = L.resize((w, h), Image.LANCZOS); I.paste(L, (x, y), L)
    def wort(n, t, cx, cy, g, fa, breit=None, schrift='blinker_600.ttf', dreh=0):
        x, y, w, h = FELD[n]; fo = f(schrift, g)
        while breit and D.textlength(t, font=fo) > breit and g > 9: g -= 1; fo = f(schrift, g)
        if dreh: q = Image.new('L', (int(D.textlength(t, font=fo)) + 8, int(g * 1.3)), 0); ImageDraw.Draw(q).text((q.width / 2, q.height / 2), t, font=fo, fill=255, anchor='mm'); q = q.rotate(dreh, expand=True); I.paste(Image.new('RGB', q.size, rgb(fa)), (int(x + cx - q.width / 2), int(y + cy - q.height / 2)), q)
        else: D.text((x + cx, y + cy), t, font=fo, fill=rgb(fa), anchor='mm')
    for n, gr, fa in (('b_cola', CREME, ('#c1301f', CREME)), ('b_zero', CREME, ('#26221f', CREME)), ('b_fanta', CREME, ('#ef8a1c', CREME)), ('b_sprite', CREME, ('#4f9a4a', CREME)), ('b_tee', CREME, ('#d98e4a', '#f6c98a')), ('b_shake', CREME, ('#e9c46a', '#fff8e6')), ('b_heiss', GELB, ('#fbf3dc', GELB)), ('b_eis', '#24503a', ('#e8dfc4', '#24503a'))):
        flaeche(n, gr)
        for cx in (64, 192, 320, 448): boegen(n, cx, 256, 52, fa, 9, dehn=1.9 if cx in (64, 320) else 1.2)
        x, y, w, h = FELD[n]; D.rectangle((x, y + h - 12, x + w - 1, y + h - 1), fill=rgb(fa[0]))
    for n, gr, fa in (('wrap', CREME, (GRUEN, CREME, GELB, CREME)), ('tasche_a', ROT_, (CREME, ROT_)), ('tasche_p', '#5a2a4a', ('#e8c9a0', '#5a2a4a')), ('flasche', '#e6f0f4', ('#3f7fa6', '#e6f0f4')), ('gross', CREME, (ROT_, CREME, GELB, CREME)), ('pommes', ROT_, (CREME, ROT_)), ('pommes_s', CREME, (GELB, CREME)), ('nuggets', CREME, (GELB, CREME, ROT_, CREME)), ('snack', CREME, (GRUEN, CREME)), ('tuete', '#c9a273', ('#8a5a34', '#c9a273'))):
        flaeche(n, gr); x, y, w, h = FELD[n]
        for cx in ((64, 192, 320, 448) if w == 512 else (128,)): boegen(n, cx, h, 54 if w == 512 else 104, fa, 8 if w == 512 else 13, dehn=.9 if h == 128 else (1.6 if w == 512 else 1.15))
    for n, tx, gr, fa in (('flasche', 'Wasser still', '#e6f0f4', '#25516c'), ('tasche_a', 'Apfeltasche', ROT_, CREME), ('tasche_p', 'Pflaume Zimt', '#5a2a4a', CREME)): x, y, w, h = FELD[n]; D.rectangle((x + 130, y, x + 382, y + h), fill=rgb(gr)); wort(n, tx, 256, 64, 42, fa)
    grund = {1: ROT_, 2: '#3a6ea5', 3: GELB, 4: GRUEN, 5: DUNKEL, 11: '#e8a312', 16: GELB, 17: GRUEN, 18: ROT_, 19: '#d98324', 20: '#7a2418', 21: '#2f6c94', 22: '#5b8f3a'}
    for nr, fa in grund.items():
        n = 'box_%d' % nr; flaeche(n, CREME); boegen(n, 128, 256, 100, (fa, CREME), 14, dehn=.35); wort(n, sachen_nr(nr)['name'], 128, 58, 40, DUNKEL, 226)
    for nr, fa, tx in ((40, '#b8281a', 'Ketchup'), (41, '#e9dfb8', 'Mayo'), (42, '#d9571e', 'Sweet Chili'), (43, '#5a2f1c', 'Barbecue'), (9, '#4a7a3a', 'Mystery')):
        n = 'dip_%d' % nr; flaeche(n, fa); x, y, w, h = FELD[n]
        for k in range(-8, 9, 2): D.polygon([(x + 64 + k * 9, y), (x + 70 + k * 9, y), (x + 70 + k * 9, y + 24), (x + 64 + k * 9, y + 24)], fill=rgb(CREME if nr != 41 else GELB))
        wort(n, tx, 64, 74, 34, CREME if nr != 41 else DUNKEL, 112)
    flaeche('papier', '#f6efe0'); x, y, w, h = FELD['papier']
    for k in range(-20, 40): D.line((x + k * 16, y, x + k * 16 + 256, y + 256), fill=rgb(GELB if k % 2 else '#e8dcc0'), width=3)
    D.rectangle((x + w, y, x + w + 300, y + h), fill=rgb(CREME)); flaeche('bon', '#fbfaf6'); flaeche('weiss', '#f7f3ea'); flaeche('karton', KARTON); flaeche('griff', '#8d8a84'); flaeche('gelb', GELB); flaeche('dunkel', DUNKEL)
    flaeche('karte', '#27506b'); x, y, w, h = FELD['karte']; D.rounded_rectangle((x + 22, y + 44, x + 52, y + 68), 4, fill=rgb('#d8bd6a')); D.rectangle((x + 100, y, x + 199, y + 125), fill=rgb('#2f5f80')); wort('karte', 'BANK', 52, 22, 20, '#e6eef2')
    for k in range(4): D.rectangle((x + 22 + k * 40, y + 88, x + 52 + k * 40, y + 94), fill=rgb('#9db6c4'))
    # Tischaufsteller: weisse Vorderseite, gelber Rand unten. Die Zahl schreibt das Spiel
    flaeche('nummer', '#fbfaf5'); x, y, w, h = FELD['nummer']; D.rectangle((x, y + h - 26, x + w - 1, y + h - 1), fill=rgb(GELB)); fo = f('blinker_600.ttf', 23); fk = f('blinker_400.ttf', 19)
    for i, t in enumerate(('Bitte den Aufsteller', 'gut sichtbar auf', 'den Tisch stellen.')): D.text((x + 128, y + 318 + i * 27), t, font=fo, fill=rgb(DUNKEL), anchor='mm')
    for i, t in enumerate(('Please place this stand', 'on your table.')): D.text((x + 128, y + 420 + i * 23), t, font=fk, fill=rgb('#6b665c'), anchor='mm')
    os.makedirs(AUS, exist_ok=True); I.save(os.path.join(AUS, 'druck.neu.png')); os.replace(os.path.join(AUS, 'druck.neu.png'), os.path.join(AUS, 'druck.png'))
    # Tablettpapier
    P = Image.new('RGB', (1024, 768), rgb('#f5eedd')); I2, D2 = I, D; I = P; D = ImageDraw.Draw(P); FELD['_p'] = (0, 0, 1024, 768)
    for cx, r, fa, dh in ((140, 120, (ROT_, '#f5eedd'), 1.5), (400, 100, (GELB, '#f5eedd'), 3.0), (650, 120, (GRUEN, '#f5eedd'), 1.0), (895, 115, (ROT_, '#f5eedd', GELB, '#f5eedd'), 2.4)): boegen('_p', cx, 768, r, fa, 15, dehn=dh)
    x0 = 512; D.text((x0, 96), 'Guten Appetit.', font=f('blinker_600.ttf', 84), fill=rgb(DUNKEL), anchor='mm'); D.text((x0, 160), 'Und danach wieder auf den Bock.', font=f('blinker_600.ttf', 34), fill=rgb('#6b5f4c'), anchor='mm')
    P.save(os.path.join(AUS, 'papier.neu.png')); os.replace(os.path.join(AUS, 'papier.neu.png'), os.path.join(AUS, 'papier.png'))

# ------------------------------------------------------------------ Packungen: Gitter mit eigener UV
def leg(name, mt, P, U=None, feld=None, C=(1, 1, 1), um=False, nn=None):
    """P (m,n,3) Punkte, U (m,n,2) 0..1 im Feld des Druckbilds. um = Rueckseite aussen"""
    P = np.asarray(P, float); m, n = P.shape[:2]; du = np.gradient(P, axis=0) if m > 1 else 0; dv = np.gradient(P, axis=1); N = np.cross(dv, du) if nn is None else np.broadcast_to(np.asarray(nn, float), P.shape).copy()
    N = N * (-1 if um else 1); N = N / np.maximum(np.linalg.norm(N, axis=2), 1e-12)[..., None]; ge = np.linalg.norm(P[:, 0] - P[:, -1], axis=1).max() < 1e-7
    if ge and nn is None: q = N[:, 0] + N[:, -1]; q /= np.maximum(np.linalg.norm(q, axis=1), 1e-12)[:, None]; N[:, 0] = N[:, -1] = q
    if ge and nn is None:          # Rohre und Becher: Normalen nach aussen
        ra = P - P[:, :-1].mean(1)[:, None]; k = (N * ra).sum() / max(np.linalg.norm(ra, axis=2).sum(), 1e-12)
        if k * (-1 if um else 1) < -.15: N = -N
    if U is None: V, H = np.meshgrid(np.linspace(0, 1, m), np.linspace(0, 1, n), indexing='ij'); U = np.stack([H, V], 2)
    if feld is not None: x, y, w, h = FELD[feld]; e = 2; U = (np.array([x + e, y + e]) + np.asarray(U) * np.array([w - 2 * e, h - 2 * e])) / G
    else: U = np.asarray(U) * 3
    I = []
    for a in range(m - 1):
        for b in range(n - 1): i = a * n + b; q = (i, i + n, i + n + 1, i + 1); I += [(q[0], q[2], q[1]), (q[0], q[3], q[2])]
    I = np.array(I); fn = np.cross(P.reshape(-1, 3)[I[:, 1]] - P.reshape(-1, 3)[I[:, 0]], P.reshape(-1, 3)[I[:, 2]] - P.reshape(-1, 3)[I[:, 0]]); s = (fn * N.reshape(-1, 3)[I[:, 0]]).sum() < 0
    if s: I = I[:, ::-1]
    stueck(name, mt, P.reshape(-1, 3), N.reshape(-1, 3), U.reshape(-1, 2), np.broadcast_to(np.asarray(C, float), P.shape).reshape(-1, 3), I)
def stueck(name, mt, V, N, U, C, I):
    d = NETZE.setdefault(name, {}); v = dict(V=np.array(V), N=np.array(N), U=np.array(U), C=np.array(C), I=np.array(I, np.int64))
    if mt in d: a = d[mt]; v = {q: np.concatenate([a[q], v[q] + (len(a['V']) if q == 'I' else 0)]) for q in a}
    d[mt] = v
def dazu(name, ob, farbe, mats, winkel=40, M=None):
    if M is not None: setze(ob, punkte(ob) @ np.array(M.to_3x3()).T + np.array(M.translation))
    for k, d in aufnehmen(ob, farbe, winkel, UV).items(): stueck(name, mats if isinstance(mats, str) else mats.get(k, k), d['V'], d['N'], d['U'], d['C'], d['I'])
    weg(ob)
def dreh(prof, n=48):
    """Umriss [(r, z)] -> Gitter rundum"""
    t = np.linspace(0, 2 * math.pi, n + 1); return np.stack([np.stack([r * np.sin(t), -r * np.cos(t), np.full(n + 1, z)], 1) for r, z in prof])
def rohr(L, r, n=10):
    """Rohr entlang der Punkte L"""
    L = np.array(L, float); d = np.gradient(L, axis=0); d /= np.linalg.norm(d, axis=1)[:, None]; a = np.cross(d, [0, .3, 1.0]); a /= np.linalg.norm(a, axis=1)[:, None]; b = np.cross(d, a); t = np.linspace(0, 2 * math.pi, n + 1); return L[:, None] + r * (np.cos(t)[None, :, None] * a[:, None] + np.sin(t)[None, :, None] * b[:, None])
def scheibchen(name, mt, r, z, C, feld=None, n=40, um=False, wellig=0):
    P = dreh([(r * k / 5 + 1e-6, z + wellig * math.sin(k * 2.2)) for k in range(6)], n); V, H = np.meshgrid(np.linspace(0, 1, 6), np.linspace(0, 1, n + 1), indexing='ij'); leg(name, mt, P, np.stack([.5 + P[..., 0] / r * .5, .5 - P[..., 1] / r * .5], 2), feld, C, nn=(0, 0, -1 if um else 1))
def karton(name, ecken_u, ecken_o, feld, felder_u=None, innen='karton', d=.0005, seiten=None, uv_seite=(.02, .02, .98, .20)):
    """vier Waende zwischen unterem und oberem Viereck, dazu Boden. Aussen Druck, innen Pappe"""
    u, o = np.array(ecken_u, float), np.array(ecken_o, float); m = (u.mean(0) + o.mean(0)) / 2
    for i in range(4):
        j = (i + 1) % 4
        if seiten and i not in seiten: continue
        P = np.array([[o[i], o[j]], [u[i], u[j]]]); n = np.cross(P[0, 1] - P[0, 0], P[1, 0] - P[0, 0]); n /= np.linalg.norm(n); n *= np.sign(((P.mean((0, 1)) - m) * n).sum()); a, b, c, e = uv_seite; U = np.array([[[a, b], [c, b]], [[a, e], [c, e]]]); leg(name, 'druck', P, U, feld, nn=n); leg(name, 'druck', P - n * d, None, innen, (.93, .93, .93), nn=-n)
    P = np.array([[u[3], u[2]], [u[0], u[1]]]); n = np.cross(u[1] - u[0], u[3] - u[0]); n /= np.linalg.norm(n); n *= np.sign(((u.mean(0) - m) * n).sum()); leg(name, 'druck', P, None, feld, nn=n); leg(name, 'druck', P - n * d, None, innen, (.8, .8, .8), nn=-n)
def viereck(b, t, z, x=0, y=0): return [(x - b / 2, y - t / 2, z), (x + b / 2, y - t / 2, z), (x + b / 2, y + t / 2, z), (x - b / 2, y + t / 2, z)]

# ------------------------------------------------------------------ Aufbau je Ding
def stapel(bau):
    L = []; z = 0
    for i, n in enumerate(bau):
        q = zufall(100 + i * 7 + len(bau)); L.append(dict(m=n + '_#', p=[round(float(q.uniform(-.0012, .0012)), 4), 0, round(z, 4)], d=[0, 0, 0], von=0, bis=STUFEN)); z += HOCH[n] * (.93 if i < len(bau) - 1 else 1)
    return L, z

# ------------------------------------------------------------------ DINGE: Packungen, Pommes, Becher ... Jede Funktion legt Netze in NETZE und gibt die Teile-Liste zurueck
W_, KART_, PAP_ = (.97, .96, .93), (.80, .66, .48), (.98, .97, .94)
def T(m, p=(0, 0, 0), d=(0, 0, 0), von=0, bis=99, s=1, g=None):
    t = dict(m=m, p=[round(float(x), 5) for x in p], d=[round(float(x), 2) for x in d], von=von, bis=bis)
    if s != 1: t['s'] = round(float(s), 4)
    if g: t['g'] = g
    return t
def einmal(name): return name not in NETZE
def klappbox(name, b, t, h, hl, feld, schraeg=.007):
    """Schachtel mit Klappdeckel. name_u Unterteil, name_d Deckel (Ursprung = Falz hinten)"""
    if einmal(name + '_u'):
        karton(name + '_u', viereck(b - 2 * schraeg, t - 2 * schraeg, 0), viereck(b, t, h), feld, uv_seite=(.03, .66, .97, .99))
        karton(name + '_d', viereck(b - 2 * schraeg, t - 2 * schraeg, hl, 0, -t / 2), viereck(b + .001, t + .001, 0, 0, -t / 2), feld, uv_seite=(.03, .99, .97, .66))
        leg(name + '_d', 'druck', np.array([[(-.012, -t - .0006, .004), (.012, -t - .0006, .004)], [(-.010, -t - .0016, -.009), (.010, -t - .0016, -.009)]]), None, 'karton', (1, 1, 1), nn=(0, -1, 0))
    return [T(name + '_u'), T(name + '_d', (0, t / 2, h), g='zu'), T(name + '_d', (0, t / 2, h), (-108, 0, 0), g='auf')]
def papierkugel(name, R, h, ton, seed):
    p = [(1e-6, h), (R * .25, h), (R * .5, h * .985), (R * .72, h * .93), (R * .88, h * .80), (R * .97, h * .62), (R, h * .42), (R * .97, h * .22), (R * .90, h * .06), (R * .8, 0), (R * .4, 0), (1e-6, 0)]; q = []
    for (a, b), (c, d) in zip(p, p[1:]): q += [(a + (c - a) * k / 4, b + (d - b) * k / 4) for k in range(4)]
    P = dreh(q + [p[-1]], 96); V = P.reshape(-1, 3); th = np.arctan2(V[:, 1], V[:, 0]); r = np.hypot(V[:, 0], V[:, 1]); d = (.5 - np.abs(wolke(V, 38, 2, seed)) * 2.4) * .0042 + .0011 * np.abs(wolke(V, 130, 2, seed + 3)) + .0022 * np.sin(th * 4 + r * 60) * glatt(.3, 1, r / R); d *= glatt(0, .01, V[:, 2] + .004)
    n = V - np.array([0, 0, h * .45]); n /= np.linalg.norm(n, axis=1)[:, None]; V = V + n * d[:, None]; V[:, 2] = np.maximum(V[:, 2], 0); P = V.reshape(P.shape); P[:, -1] = P[:, 0]; al = np.linspace(0, 1, len(P))[:, None] * 1.35; t = np.linspace(0, 2 * math.pi, 97); U = np.stack([.5 + al * np.sin(t) * .36, .5 + al * np.cos(t) * .36], 2); leg(name, 'druck', P, np.clip(U, 0, 1), 'papier', ton)
def papierblatt(name, a, ton, seed):
    n = 34; g = np.linspace(-.5, .5, n); X, Y = np.meshgrid(g, g[::-1]); V = np.stack([X.ravel() * a, Y.ravel() * a, np.zeros(n * n)], 1); r = np.hypot(V[:, 0], V[:, 1]); m = np.maximum(np.abs(V[:, 0]), np.abs(V[:, 1])) / a * 2; k = .5 - np.abs(wolke(V, 26, 2, seed)) * 2
    V[:, 2] = .0008 + glatt(.35, 1, m) * (.010 + .010 * wolke(V, 14, 2, seed + 4)) + .0022 * k * glatt(.2, .6, m) + .0012 * np.abs(wolke(V, 90, 2, seed + 2)); V[:, :2] *= (1 - .10 * glatt(.5, 1, m))[:, None]; P = V.reshape(n, n, 3); U = np.stack([X + .5, .5 - Y], 2); leg(name, 'druck', P, None, 'weiss', PAP_, nn=None); leg(name, 'druck', P - [0, 0, .0005], U, 'papier', ton)
    d = NETZE[name]['druck']; h = n * n
    if d['N'][:h, 2].mean() < 0: d['N'][:h] *= -1; I = d['I']; w = (I < h).all(1); I[w] = I[w][:, ::-1]
    if d['N'][h:, 2].mean() > 0: d['N'][h:] *= -1; I = d['I']; w = (I >= h).all(1); I[w] = I[w][:, ::-1]
def staebchen(L, name, seg=8, dick=.0034, mt='pommes'):
    """Pommes: L = [(Fuss, Spitze, Biegung, Ton)]"""
    t = np.linspace(0, 2 * math.pi, seg + 1); c, s = np.cos(t), np.sin(t); k = 6; q = 1 / (np.abs(c) ** k + np.abs(s) ** k) ** (1 / k); ring = np.stack([c * q, s * q], 1)
    for i, (a, b, bieg, ton) in enumerate(L):
        a, b = np.array(a), np.array(b); d = b - a; l = np.linalg.norm(d); d = d / l; u = np.cross(d, [math.cos(i * 2.1), math.sin(i * 2.1), .2]); u /= np.linalg.norm(u); v = np.cross(d, u); st = np.array([0, .015, .3, .55, .8, .985, 1.0]); br = np.array([.62, .97, 1, 1.03, 1, .95, .55]); P = np.array([a + d * l * x + u * bieg * (1 - (2 * x - 1) ** 2) + dick * w * (ring[:, :1] * u + ring[:, 1:] * v) for x, w in zip(st, br)])
        ec = np.abs(np.abs(ring[:, 0]) - np.abs(ring[:, 1])) < .3; f = mix(hexf('#f3cf72'), hexf('#dd9a37'), np.clip(ton * .5 + .25 + .35 * wolke(P.reshape(-1, 3), 90, 2, i), 0, 1)); f = mix(f, hexf('#c07a26'), .55 * np.repeat(np.array([1, .6, .05, 0, .05, .6, 1]), seg + 1)); f = f * np.where(np.tile(ec, len(st)), .90, 1)[:, None]; leg(name, mt, P, None, None, f.reshape(P.shape))
        for e, z in ((0, a), (-1, b)): R = P[e]; Q = np.stack([np.repeat(z[None], seg + 1, 0) + (R - z) * .01, R]); leg(name, mt, Q, None, None, hexf('#d59a40'), nn=-d if e == 0 else d)
def schuette(name, feld, b_u, b_o, D_u, D_o, h, vorn, hinten, papier=False):
    n = 21; m = 9; t = np.linspace(-1, 1, n)
    for s, top in ((-1, h - vorn * (1 - t ** 2)), (1, h + hinten * (1 - t ** 4))):
        P = np.zeros((m, n, 3)); U = np.zeros((m, n, 2))
        for i in range(m): z = top * (1 - i / (m - 1)); k = z / h; w = b_u + (b_o - b_u) * k; D = D_u + (D_o - D_u) * k; P[i] = np.stack([t * w / 2, s * D * (1 - t ** 2), z], 1); U[i] = np.stack([.5 + t * .5 * w / b_o, 1 - z / (h + hinten)], 1)
        nn = np.stack([2 * t * D_o / b_o * 2, np.full(n, float(s)), np.zeros(n)], 1); nn = np.broadcast_to(nn / np.linalg.norm(nn, axis=1)[:, None], P.shape); leg(name, 'druck', P, U, feld, nn=nn); leg(name, 'druck', P * [.985, .97, 1], None, 'weiss', (.86, .84, .80), nn=-nn)
def fuelle_pommes(name, n, stufen, b, D, h, laenge, seed, ueber):
    q = zufall(seed); L = []
    for i in range(n):
        x = q.uniform(-1, 1) * .84; y = q.uniform(-1, 1) * .66; f = np.clip(x + q.normal(0, .22), -.8, .8); fuss = np.array([f * b * .33, y * D * .5 * (1 - f * f), .005]); oben = np.array([x * b * .5, y * D * (1 - x * x) + .001, h]); kipp = oben - fuss; kipp /= np.linalg.norm(kipp); l = q.uniform(*laenge); hub = max(0, min((h - fuss[2]) / kipp[2] - l + q.uniform(-.004, ueber), .055)); fuss = fuss + kipp * hub; sp = fuss + kipp * l
        L.append((fuss, sp, q.uniform(-.0015, .0015), q.uniform(-1, 1), sp[2]))
    L.sort(key=lambda a: -a[4]); G_ = []
    for k in range(stufen):
        w = '%s_%d' % (name, k + 1); staebchen([l[:4] for l in L[k::stufen]], w) if True else None; G_.append(T(w, bis=k + 1))
    return G_
def locke(name, seed):
    q = zufall(seed); R = q.uniform(.010, .0135); w = q.uniform(1.4, 2.6); H = q.uniform(.012, .034); t = np.linspace(0, w * 2 * math.pi, 34); L = np.stack([R * np.cos(t) * (1 + .1 * np.sin(t * .7)), R * np.sin(t), H * t / t[-1] - H / 2], 1); P = rohr(L, .0034, 8); V = P.reshape(-1, 3); c = mix(hexf('#df8f35'), hexf('#a9561b'), glatt(-.4, .5, wolke(V, 220, 3, seed))); c = mix(c, hexf('#6b2f12'), glatt(.3, .5, rausch(V, 520, seed + 1)) * .7); leg(name, 'pommes', P, None, None, c.reshape(P.shape))
    for e in (0, -1): z = P[e].mean(0); leg(name, 'pommes', np.stack([np.repeat(z[None], P.shape[1], 0) + (P[e] - z) * .01, P[e]]), None, None, hexf('#e2a550'), nn=(L[1] - L[0]) * -1 if e == 0 else L[-1] - L[-2])
PLANT = ('#c98d3c', '#96601f', '#e3bb6a')
def nugget(name, seed, farben=('#e3a74e', '#bd7629', '#f4d28a'), a=.0186, h=.0150, lang=1.18):
    o = kruste(a, h, seed, .7, .10, 60, .48); V = punkte(o); V[:, 0] *= lang; setze(o, V); dazu(name, o, f_panade(h, *farben), 'panade')
def rundling(name, prof, seed, farben, seg=44, grob=1.0, form=.06):
    """panierter Koerper aus einem Umriss laengs der x-Achse [(r, x)]"""
    w = welle(seed, form, 4); o = scheibe('r', [(r / max(p[0] for p in prof), z) for r, z in prof], lambda th: max(p[0] for p in prof) * w(th), seg); beule(o, (.0014 * grob, 110, 'schuppe', seed), (.0010 * grob, 280, 'schuppe', seed + 1), (.0005, 560, 'koern', seed + 2)); V = punkte(o); V = V[:, [2, 1, 0]] * [1, 1, -1]; V[:, 2] -= V[:, 2].min(); setze(o, V); dazu(name, o, f_panade(9, *farben), 'panade')
def ellipse(a, b, n=9): return [(b * math.sin(math.pi * i / n) + 1e-6, a * math.cos(math.pi * i / n)) for i in range(n + 1)]
def haufen(namen, plaetze, stufen, kipp=14, seed=1, je=None):
    q = zufall(seed); n = len(plaetze); o = []
    for i, (x, y, z) in enumerate(plaetze): k = int((n - 1 - i) * stufen / n) + 1; o.append(T(namen[i % len(namen)], (x, y, z), (q.uniform(-kipp, kipp), q.uniform(-kipp, kipp), q.uniform(0, 360)), bis=k))
    return o
def raster(nx, ny, dx, dy, z, lagen=1, hoehe=.015, versatz=.4):
    o = []
    for l in range(lagen):
        for j in range(ny):
            for i in range(nx - (l % 2)): o.append(((i - (nx - 1 - l % 2) / 2) * dx, (j - (ny - 1) / 2) * dy * (1 - .12 * l), z + l * hoehe))
    return o
def becher(name, feld, ru, ro, h, innen=True, rand=.0016):
    P = dreh([(ro, h), (ru, .003), (ru - .0008, 0)], 56); U = np.zeros(P.shape[:2] + (2,)); s = np.linspace(0, 1, 57)
    for i, v in enumerate((0, .985, 1)): U[i] = np.stack([s, np.full(57, v)], 1)
    leg(name, 'druck', P[:2], U[:2], feld); leg(name, 'druck', dreh([(ru, .003), (ru - .001, .0005), (ru - .004, .0008), (ru - .0045, .006), (1e-6, .006)], 56), None, 'weiss', W_, nn=(0, 0, -1))
    leg(name, 'druck', dreh([(ro + rand * (1 + math.cos(a)) * .5 - .0008, h + rand * .6 * math.sin(a) + .0004) for a in np.linspace(-1.2, 4.2, 8)], 56), None, 'weiss', W_)
    if innen: leg(name, 'druck', dreh([(ro - .0008, h), (ru - .001, .008), (1e-6, .008)], 56), None, 'weiss', (.86, .85, .82), um=False); d = NETZE[name]['druck']
def nachinnen(name, mt, vorher):
    """Normalen der zuletzt gelegten Punkte umdrehen (Innenseite)"""
    d = NETZE[name][mt]; d['N'][vorher:] *= -1; w = (d['I'] >= vorher).all(1); d['I'][w] = d['I'][w][:, ::-1]
def zahl_v(name, mt): return len(NETZE.get(name, {}).get(mt, {'V': []})['V'])
def dose(name, mt, prof, C, n=48, feld=None, innen=False):
    v = zahl_v(name, mt); leg(name, mt, dreh(prof, n), None, feld, C)
    d = NETZE[name][mt]; m = d['V'][v:]; r = m[:, :2]; aussen = (d['N'][v:, :2] * r).sum() + (d['N'][v:, 2] * (m[:, 2] - m[:, 2].mean())).sum()
    if (aussen < 0) != innen: nachinnen(name, mt, v)
def halm(name, x, h0, h1, kipp=.12):
    a = np.array([x, .004, h0]); b = np.array([x - kipp * .25 * (h1 - h0), -.004 - kipp * (h1 - h0), h1]); P = rohr([a + (b - a) * k / 5 for k in range(6)], .0034, 12); c = np.where((np.arange(6) % 2 == 0)[:, None, None], hexf('#f7f2e8'), hexf('#f7f2e8')); leg(name, 'karton', P, None, None, c); leg(name, 'karton', rohr([b - (b - a) * .1, b], .0026, 12), None, None, (.25, .22, .2)); return b
def deckel_papier(name, ro, h):
    dose(name, 'karton', [(1e-6, h + .0015), (ro - .008, h + .0015), (ro - .0045, h + .0018), (ro - .0038, h + .0062), (ro - .0012, h + .0068), (ro + .0012, h + .0050), (ro + .0016, h - .0035), (ro + .0004, h - .0055)], (.96, .94, .89), 56)
    for k in range(3): dose(name, 'karton', [(ro * .55 + k * .0045, h + .0016), (ro * .55 + .0008 + k * .0045, h + .0026), (ro * .55 + .0018 + k * .0045, h + .0016)], (.93, .91, .86), 48)
def spiegel(name, mt, R, f, wellig=0, dom=0, seed=1, n=64, m=14):
    """runde Oberflaeche (Kaffee, Eis, Sosse)"""
    t = np.linspace(0, 2 * math.pi, n + 1); P = np.stack([np.stack([R * k / m * np.sin(t) + 0, -R * k / m * np.cos(t), np.full(n + 1, dom * (1 - (k / m) ** 2))], 1) for k in range(m + 1)]); P[0] += 1e-6 * np.stack([np.sin(t), -np.cos(t), 0 * t], 1); V = P.reshape(-1, 3); 
    if wellig: V = V + np.array([0, 0, 1]) * (wellig * wolke(V, 90, 3, seed) * glatt(1, .9, np.hypot(V[:, 0], V[:, 1]) / R))[:, None]; P = V.reshape(P.shape); P[:, -1] = P[:, 0]
    v = zahl_v(name, mt); leg(name, mt, P, None, None, np.clip(f(V, None, None), 0, 1).reshape(P.shape))
    if NETZE[name][mt]['N'][v:, 2].mean() < 0: nachinnen(name, mt, v)
def fuellung(name, ru, ro, h, f, mt='trank', n=48, unten=.007):
    """Fluessigkeit im klaren Becher bis zur Hoehe h (Funktion f(z) -> Farbe)"""
    H = f['H']; r = lambda z: ru + (ro - ru) * z / H - .0016; z = np.linspace(h, unten, 7); q = [(1e-6, h), (r(h) * .6, h)] + [(r(a), a) for a in z] + [(1e-6, unten)]; P = dreh(q, n); c = np.array([f['c'](b) for a, b in q])[:, None] * np.ones((1, n + 1, 1)); v = zahl_v(name, mt); leg(name, mt, P, None, None, c); d = NETZE[name][mt]; V = d['V'][v:] - [0, 0, h / 2]
    if (d['N'][v:] * V).sum() < 0: nachinnen(name, mt, v)
def eiswuerfel(name, L, a=.017):
    for i, (x, y, z) in enumerate(L):
        bpy.ops.mesh.primitive_cube_add(size=a); o = bpy.context.object; o.name = 'eis'; md = o.modifiers.new('b', 'BEVEL'); md.width = .003; md.segments = 2; dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); o.data = me; me.materials.clear(); me.materials.append(mat('a')); dazu(name, o, lambda V, N, q: np.full((len(V), 3), .97), 'glas', 60, Matrix.Translation((x, y, z)) @ Euler((i * 1.1, i * .7, i * 2.0)).to_matrix().to_4x4())
def broesel(name, mt, n, R, h, gr, farben, seed, z0=0):
    q = zufall(seed)
    for i in range(n):
        o = kruste(gr * q.uniform(.6, 1.2), gr * q.uniform(.7, 1.2), seed + i, .15, .14, 10, .4); a, r = q.uniform(0, 6.283), R * math.sqrt(q.uniform(0, 1)); f = hexf(farben[i % len(farben)]); dazu(name, o, lambda V, N, k, f=f: np.broadcast_to(f, V.shape) * (.9 + .2 * glatt(-.4, .4, wolke(V, 300, 1, i)))[:, None], mt, 50, Matrix.Translation((r * math.cos(a), r * math.sin(a), z0 + q.uniform(0, h))) @ Euler(q.uniform(-1, 1, 3)).to_matrix().to_4x4())

DING = {}
def hand(p, x, y): x = np.array(x, float); x /= np.linalg.norm(x); y = np.array(y, float); y -= x * x.dot(y); y /= np.linalg.norm(y); return [[round(float(v), 5) for v in a] for a in (p, x, y)]
def ding(nr, griff, teile, b, t, h, hr=None, hl=None, mund=None, pack=None, **mehr): DING[nr] = dict(griff=griff, teile=teile, b=b, t=t, h=round(float(h), 4), pack=pack or [], **mehr); [DING[nr].update({k: v}) for k, v in (('hand_r', hr), ('hand_l', hl), ('mund', mund)) if v]
def beide(r, h, y=0): return hand((r, y, h), (-.35, .94, 0), (0, 0, -1)), hand((-r, y, h), (.35, .94, 0), (0, 0, -1))
def d_burger(nr):
    s = sachen_nr(nr); L, z = stapel(s['bau']); r = max({'b_o': .0475, 'b_o_s': .0515, 'b_o_glatt': .053, 'b_o_kaese': .0525}[s['bau'][-1]], .047)
    if s['form'] == 'schachtel_burger':
        n = 'box_%d' % nr; P = klappbox(n, .126, .126, .040, max(.040, z - .026), n); grund = .0012; b = .128
        for t in L: t['p'][2] = round(t['p'][2] + grund, 5)
    else:
        ton = {6: (1, .93, .80), 12: (1, .92, .62), 13: (1, 1, .98), 14: (.86, .95, .80), 15: (1, .80, .66)}[nr]; n = 'papier_%d' % nr; grund = .0016; b = .115
        if einmal(n): papierkugel(n, .056, z + .010, ton, nr); papierblatt(n + '_b', .235, ton, nr)
        P = [T(n + '_b', d=(0, 0, 8), g='auf')]; L.insert(0, T(n, g='zu')); 
        for t in L[1:]: t['p'][2] = round(t['p'][2] + grund, 5)
    hr, hl = beide(r, z * .5); ding(nr, 'zwei', L, b, .128 if b > .12 else .115, z, hr, hl, hand((0, -.048, z * .5), (1, 0, 0), (0, 0, -1)), P)
KISTE = {6: (.138, .098), 9: (.138, .098), 5: (.126, .104)}
def d_nuggets(nr):
    n = 9 if nr == 29 else 6; pf = nr == 31
    for i in range(4):
        if einmal('nug%s_%d' % ('p' * pf, i)): nugget('nug%s_%d' % ('p' * pf, i), 40 + i + 9 * pf, PLANT if pf else ('#e3a74e', '#bd7629', '#f4d28a'), lang=(1.2, 1.05, 1.3, .95)[i])
    b, t = KISTE[n]; P = klappbox('kiste_6', b, t, .036, .024, 'nuggets'); O = raster(3, 2, .0385, .0385, .0025) + ([(-.022, -.006, .0175), (.022, .008, .018), (.002, -.010, .0185)] if n == 9 else []); ding(nr, 'happen', haufen(['nug%s_%d' % ('p' * pf, i) for i in range(4)], O, n, 7, nr), b, t, .038, pack=P)
def d_snack(nr):
    b, t = KISTE[5]; P = klappbox('kiste_5', b, t, .036, .026, 'snack')
    if nr == 7:
        for i in range(3):
            if einmal('kugel_%d' % i): rundling('kugel_%d' % i, ellipse(.0165, .0160), 60 + i, ('#dc9a3e', '#b3701f', '#f3cd7e'))
        O = [(-.030, .018, .003), (.004, .020, .003), (.034, .010, .003), (-.018, -.016, .003), (.018, -.018, .003)]; N = ['kugel_%d' % i for i in range(3)]
    else:
        fluegel(); O = [(-.024, .020, .003), (.024, .018, .003), (-.022, -.018, .003), (.024, -.016, .003), (0, 0, .024)]; N = ['fluegel_%d' % i for i in range(3)]
    L = haufen(N, O, 5, 7, nr + 2); [t_.update(d=[t_['d'][0], t_['d'][1], (12, 170, -8, 188, 35)[i]], s=.86 if nr == 32 else 1) for i, t_ in enumerate(L)]; ding(nr, 'happen', L, b, t, .038, pack=P)
def fluegel():
    for i in range(3):
        if einmal('fluegel_%d' % i): rundling('fluegel_%d' % i, [(1e-6, .036), (.006, .0345), (.0085, .029), (.0075, .020), (.0095, .008), (.0140, -.006), (.0165, -.018), (.0150, -.029), (.0085, -.0355), (1e-6, -.037)] if i < 2 else [(1e-6, .034), (.008, .031), (.0125, .018), (.0120, 0), (.0130, -.016), (.0095, -.030), (1e-6, -.034)], 70 + i, ('#c9762b', '#95460f', '#e6a552'), 48, 1.25, .09)
def d_gross(nr):
    P = klappbox('kiste_gross', .215, .150, .040, .024, 'gross'); d_nuggets(28); N = ['nug_%d' % i for i in range(4)]
    if nr == 30: L = haufen(N, raster(5, 2, .0395, .062, .003, 1) + raster(5, 2, .038, .058, .0185, 1), 10, 8, 3)
    elif nr == 33: fluegel(); L = haufen(['fluegel_%d' % i for i in range(3)], [(-.072 + i * .036, .036 - (i % 2) * .008, .003) for i in range(3)] + [(-.055 + i * .037, .040, .021) for i in range(2)], 5, 6, 4); L2 = haufen(N, raster(5, 1, .040, .05, .003) + raster(4, 1, .040, .05, .019), 9, 8, 5); [L2[i].update(p=[L2[i]['p'][0], L2[i]['p'][1] - .036, L2[i]['p'][2]]) for i in range(9)]; [t.update(bis=t['bis'] + 1) for t in L2]; [t.update(bis=t['bis'] * 2) for t in L]; L += L2
    else:
        for i in range(2):
            if einmal('stange_%d' % i): rundling('stange_%d' % i, [(1e-6, .034), (.0075, .0325), (.0092, .026), (.0088, 0), (.0093, -.025), (.0072, -.0325), (1e-6, -.034)], 80 + i, ('#e2a13c', '#bd7a22', '#f6d488'), 36, .8)
        L = haufen(N, raster(5, 1, .040, .05, .003) + raster(4, 1, .040, .05, .019), 9, 8, 5); [t.update(p=[t['p'][0], t['p'][1] - .036, t['p'][2]], bis=t['bis'] + 1) for t in L]; K = [T('stange_%d' % (i % 2), (-.066 + i * .033, .034, .003), (0, 0, 78 + i * 7), bis=(i + 1) * 2) for i in range(5)]; L += K
    ding(nr, 'happen', L, .215, .150, .042, pack=P)
def d_pommes(nr):
    if nr == 34:
        if einmal('tuete_s'): schuette('tuete_s', 'pommes_s', .062, .074, .011, .018, .082, .004, .010)
        if einmal('pom_s_1'): fuelle_pommes('pom_s', 30, 4, .070, .017, .082, (.050, .076), 5, .018)
        ding(nr, 'happen', [T('pom_s_%d' % (k + 1), bis=k + 1) for k in range(4)], .076, .044, .11, pack=[T('tuete_s')]); return
    g = nr == 36; n = 'schuette_l' if g else 'schuette_m'; h = .098 if g else .088; b = .100 if g else .090
    if einmal(n): schuette(n, 'pommes', b * .74, b, .015, .024 if g else .021, h, .024, .020)
    if nr == 37:
        if einmal('locke_1'):
            q = zufall(9)
            for i in range(7): locke('l_%d' % i, 90 + i)
            for k in range(6): NETZE['locke_%d' % (k + 1)] = {}
            for i in range(34):
                x = q.uniform(-1, 1); y = q.uniform(-1, 1) * (1 - x * x); z = (.045 + .03 * q.uniform() if i < 8 else .088 + .034 * q.uniform(0, 1) * (1 - .55 * x * x)); x *= .45 if i < 8 else 1; y *= .3 if i < 8 else 1; M = Matrix.Translation((x * .031, y * .011 + .003, z)) @ Euler(q.uniform(-1.4, 1.4, 3)).to_matrix().to_4x4(); R = np.array(M.to_3x3()); d = NETZE['l_%d' % (i % 7)]['pommes']; DAZU.setdefault(i, (z, d['V'] @ R.T + np.array(M.translation), d['N'] @ R.T, d))
            for k, i in enumerate(sorted(DAZU, key=lambda i: -DAZU[i][0])): z, V, N, d = DAZU[i]; stueck('locke_%d' % (k * 6 // 34 + 1), 'pommes', V, N, d['U'], d['C'], d['I'])
            for i in range(7): del NETZE['l_%d' % i]
        L = [T('locke_%d' % (k + 1), bis=k + 1) for k in range(6)]
    else:
        w = 'pom_l' if g else 'pom_m'; s = 7 if g else 6
        if einmal(w + '_1'): fuelle_pommes(w, 58 if g else 46, s, b, .021, h, (.060, .098) if g else (.054, .090), 6 + g, .026)
        L = [T('%s_%d' % (w, k + 1), bis=k + 1) for k in range(s)]
    ding(nr, 'happen', L, b, .052, h + .03, pack=[T(n)])
DAZU = {}
def d_kalt(nr):
    feld = {44: 'b_cola', 45: 'b_zero', 46: 'b_fanta', 47: 'b_sprite', 48: 'b_tee', 50: 'b_shake'}[nr]
    for gr, (ru, ro, h) in ((0, (.0300, .0415, .132)), (1, (.0310, .0445, .162))):
        n = 'becher_%s%s' % (feld[2:], '_g' if gr else '')
        if einmal(n): becher(n, feld, ru, ro, h, False)
        k = 'deckel_%d' % gr
        if einmal(k): deckel_papier(k, ro, h); halm(k, .006, h - .02, h + .055)
        x = nr + 100 * gr; m = (ru + ro) / 2 + .001; ding(x, 'eine', [T(n), T(k)], 2 * ro + .006, 2 * ro + .006, h + .055, hand((m, 0, h * .52), (-.45, .9, 0), (0, 0, -1)), None, hand((.004, -.006 - .12 * .075, h + .054), (1, 0, 0), (0, .35, -1)))
HEISS = {51: ('kaffee', 0), 52: ('cappu', 0), 53: ('latte', 1), 54: ('gewuerz', 1)}
def f_kaffee(art, R):
    def f(V, N, k):
        r = np.hypot(V[:, 0], V[:, 1]) / R; w = wolke(V, 120, 3, 4); d = hexf('#2a1409')
        if art == 'kaffee': c = mix(np.broadcast_to(d, V.shape), hexf('#7a4a22'), glatt(.86, .97, r + w * .05)); return mix(c, hexf('#a87440'), glatt(.50, .62, w) * glatt(.4, .8, r))
        t = np.hypot(V[:, 0], V[:, 1] * .9 + .003) / R + .10 * wolke(V, 60, 2, 7); c = mix(hexf('#fbf3e4'), hexf('#b37a48'), glatt(.62, .90, t)); c = mix(c, hexf('#f4e4cb'), .5 * glatt(.2, .5, rausch(V, 340, 5)))
        if art == 'cappu': c = mix(c, hexf('#6b3a1c'), .75 * glatt(.12, .45, rausch(V, 420, 8)) * glatt(.75, .35, t))
        if art == 'gewuerz': c = mix(c, hexf('#8c4a1e'), .85 * glatt(.10, .40, rausch(V, 380, 9)) * glatt(.10, .3, np.abs(np.sin(np.arctan2(V[:, 1], V[:, 0]) * 1.5 + r * 5))))
        return c
    return f
def d_heiss(nr):
    art, g = HEISS[nr]; ru, ro, h = (.0285, .0415, .112) if g else (.0275, .0400, .092); n = 'heiss_%d' % g
    if einmal(n): becher(n, 'b_heiss', ru, ro, h, False); dose(n, 'druck', [(ro - .0012, h), (ru - .001, .008), (1e-6, .008)], (.86, .85, .82), 56, 'weiss', True)
    k = 'trinke_' + art
    if einmal(k): spiegel(k, 'kaffee', .036, f_kaffee(art, .036), .0008 if art != 'kaffee' else 0, .0028 if art != 'kaffee' else 0, 5)
    L = [T(n)]
    for s, a in enumerate((.90, .70, .48, .26, .10)): z = h * a; L.append(T(k, (0, 0, z), von=s, bis=s + 1 if s < 4 else 99, s=(ru + (ro - ru) * a - .0016) / .036))
    m = (ru + ro) / 2 + .001; ding(nr, 'eine', L, 2 * ro + .004, 2 * ro + .004, h, hand((m, 0, h * .55), (-.45, .9, 0), (0, 0, -1)), None, hand((0, -ro, h), (1, 0, 0), (0, .6, -1)))
def d_klar(nr):
    ru, ro, h = .0310, .0450, .140; n = 'klarbecher'
    if einmal(n): dose(n, 'glas', [(ro + .0012, h - .002), (ro + .0014, h), (ro, h + .0008), (ro - .0004, h - .003), (ru, .002), (ru - .003, 0), (1e-6, .001)], (1, 1, 1), 56)
    if nr == 55:
        a, m, b = hexf('#d3245f'), hexf('#a43fae'), hexf('#3a52c4'); f = dict(H=h, c=lambda z: mix(mix(a, m, np.array(glatt(.02, .065, z))), b, np.array(glatt(.06, .115, z)))); w = 'drache'; H = (.122, .100, .076, .050, .026)
    else: a, b = hexf('#2b120a'), hexf('#5a2814'); f = dict(H=h, c=lambda z: mix(a, b, np.array(glatt(.09, .125, z)))); w = 'colasahne'; H = (.118, .100, .076, .050, .026)
    if einmal(w + '_0'):
        for s in range(5): fuellung('%s_%d' % (w, s), ru, ro, H[s], f)
        eiswuerfel(w + '_eis', [(-.013, .008, 0), (.012, -.010, .004), (.010, .015, -.006), (-.010, -.014, -.008)], .018)
        if nr == 10:
            t = np.linspace(0, 1, 110); R = .036 * (1 - t) ** .75 + .001; al = t * 3.4 * 2 * math.pi; P = rohr(np.stack([R * .78 * np.cos(al), R * .78 * np.sin(al), .006 + .036 * t ** .9], 1), .0112, 14); V = P.reshape(-1, 3); leg('sahne', 'eis', P, None, None, mix(hexf('#fffdf6'), hexf('#f3e8d2'), glatt(-.4, .6, wolke(V, 80, 2, 3))).reshape(P.shape)); spiegel('sahne', 'eis', .042, f_einfarbig('#fffaf0', '#f0e4cc'), .002, .006, 6)
            broesel('sahne', 'broesel', 46, .030, .001, .0018, ('#c8261c', '#2f7a3a', '#e8b32a', '#7a3a1c'), 7); d = NETZE['sahne']['broesel']; r = np.hypot(d['V'][:, 0], d['V'][:, 1]); d['V'][:, 2] += .046 * (1 - (r / .040) ** 1.25)
    if einmal('klarhalm'): b_ = halm('klarhalm', .012, .012, h + .06, .10)
    L = [T('%s_%d' % (w, s), von=s, bis=s + 1 if s < 4 else 99) for s in range(5)] + [T(w + '_eis', (0, 0, H[s] - .008), (0, 0, s * 50), von=s, bis=s + 1 if s < 4 else 99, s=1 if s < 3 else .85) for s in range(5)] + [T('klarhalm')]
    if nr == 10: L += [T('sahne', (0, 0, H[0] + .002), bis=1), T('sahne', (0, 0, H[1] - .004), von=1, bis=2, s=.88), T('sahne', (0, 0, H[2] - .006), (0, 0, 80), von=2, bis=3, s=.78)]
    L.append(T(n)); m = (ru + ro) / 2 + .001; ding(nr, 'eine', L, 2 * ro + .004, 2 * ro + .004, h + .06, hand((m, 0, h * .5), (-.45, .9, 0), (0, 0, -1)), None, hand((.008, -.012, h + .058), (1, 0, 0), (0, .35, -1)))
def d_flasche(nr):
    p = [(.0305, 0), (.0315, .004), (.0315, .040), (.0300, .046), (.0315, .052), (.0315, .118), (.0300, .124), (.0310, .130), (.0300, .150), (.0230, .172), (.0140, .188), (.0128, .194), (.0128, .204)]
    if einmal('flasche'):
        dose('flasche', 'glas', [(1e-6, .004), (.018, .001)] + p + [(.0118, .205), (.0112, .200)], (.93, .98, 1), 56); leg('flasche', 'druck', dreh([(.0319, .112), (.0319, .060)], 56), None, 'flasche')
        r = lambda z: float(np.interp(z, [b for a, b in p], [a for a, b in p])) - .0011
        for s, h in enumerate((.176, .140, .104, .068, .034)): P = dreh([(1e-6, h), (r(h) * .5, h)] + [(r(z), z) for z in np.linspace(h, .003, 16)] + [(1e-6, .003)], 40); v = 0; leg('wasser_%d' % s, 'wasser', P, None, None, (.90, .97, 1.0)); d = NETZE['wasser_%d' % s]['wasser']; (nachinnen('wasser_%d' % s, 'wasser', 0) if (d['N'] * (d['V'] - [0, 0, h / 2])).sum() < 0 else None)
        P = dreh([(1e-6, .2085), (.0125, .2085), (.0138, .2070), (.0138, .1935)], 60); t = np.linspace(0, 2 * math.pi, 61); P[2:, :, :2] *= (1 + .025 * np.sin(t * 20))[None, :, None]; leg('flasche_zu', 'karton', P, None, None, hexf('#2d6f9c')); nachinnen('flasche_zu', 'karton', 0) if NETZE['flasche_zu']['karton']['N'][:61, 2].mean() < 0 else None
    ding(nr, 'eine', [T('wasser_%d' % s, von=s, bis=s + 1 if s < 4 else 99) for s in range(5)] + [T('flasche'), T('flasche_zu', g='zu')], .066, .066, .209, hand((.0325, 0, .085), (-.45, .9, 0), (0, 0, -1)), None, hand((0, -.012, .204), (1, 0, 0), (0, .7, -1)))
def d_eis(nr):
    ru, ro, h = .0310, .0440, .088; w = 'eis_%d' % nr
    if einmal('eisbecher'): becher('eisbecher', 'b_eis', ru, ro, h, False); dose('eisbecher', 'druck', [(ro - .0012, h), (ru - .001, .008), (1e-6, .008)], (.90, .89, .85), 56, 'weiss', True); v = np.array([[(-.004, 0, 0), (.004, 0, 0)], [(-.0035, .0, .075), (.0035, .0, .075)], [(-.0045, .001, .115), (.0045, .001, .115)]]); leg('loeffel', 'karton', v, None, None, hexf('#e9dcc0'), nn=(0, -1, 0)); leg('loeffel', 'karton', v + [0, .0012, 0], None, None, hexf('#e0d2b4'), nn=(0, 1, 0))
    if einmal(w):
        so = ('#a9672c', '#8a4a18') if nr == 57 else ('#4a2414', '#6b3418')
        def f(V, N, k): x = wolke(V, 70, 3, nr); c = mix(hexf('#fff8ea'), hexf('#f1e2c4'), glatt(-.3, .6, wolke(V, 160, 2, 5))); return mix(c, mix(hexf(so[0]), hexf(so[1]), glatt(-.2, .4, x)), glatt(.10, .20, np.abs(np.sin(6 * wolke(V, 34, 2, nr + 2)))) * -1 + 1 if False else .85 * glatt(.86, .97, np.sin(9 * wolke(V, 30, 2, nr + 2))))
        spiegel(w, 'eis', .042, f, .0085, .012, nr); broesel(w, 'broesel', 34, .032, .0, .0028, ('#c99a5a', '#a8713a', '#5a2f18', '#e0b878') if nr == 57 else ('#3a1f12', '#6b3a1e', '#c93a2a', '#e8b32a', '#3f7ab0'), nr); d = NETZE[w]['broesel']; r = np.hypot(d['V'][:, 0], d['V'][:, 1]); d['V'][:, 2] += .012 * (1 - (r / .042) ** 2) + .001
    L = [T('eisbecher')]
    for s, a in enumerate((.96, .82, .66, .50, .34, .18)): L.append(T(w, (0, 0, h * a), (0, 0, s * 63), von=s, bis=s + 1, s=(ru + (ro - ru) * a - .0016) / .042))
    L.append(T('loeffel', (.018, .012, .022), (-14, 14, 20))); ding(nr, 'happen', L, .092, .092, h + .01, hand((.038, 0, h * .5), (-.45, .9, 0), (0, 0, -1)))
def d_salat(nr):
    g = nr == 39; R, h = (.078, .052) if g else (.062, .044); n = 'schale_%d' % g
    if einmal(n):
        dose(n, 'karton', [(R - .012, 0), (R, h), (R + .0022, h + .0010), (R + .0016, h + .0022)], hexf('#c69c6a'), 64); dose(n, 'karton', [(R - .001, h), (R - .013, .003), (1e-6, .003)], hexf('#d8b48a'), 64, None, True)
        for k in range(6):
            q = zufall(nr * 10 + k); w = 'salat_%d_%d' % (nr, k + 1); z0 = .006 + (5 - k) * (h - .008) / 5.2; Rk = (R - .013) + .011 * z0 / h - .004
            o = streifen(46, Rk, .012, .040, .009, nr + k, 1.4); V = punkte(o); V[:, 2] += z0; setze(o, V); dazu(w, o, f_salat, 'salat')
            for i in range(3): a = q.uniform(0, 6.283); r = Rk * q.uniform(.15, .75); o = blatt(.018 * q.uniform(.8, 1.3), nr + k * 5 + i, .004); dazu(w, o, lambda V, N, k: mix(f_blatt(V * 3, N, k), hexf('#3f7a22'), np.full(len(V), .25)), 'salat', 40, Matrix.Translation((r * math.cos(a), r * math.sin(a), z0 + .009)) @ Euler((q.uniform(-.7, .7), q.uniform(-.7, .7), a)).to_matrix().to_4x4())
            for i in range(2): a = q.uniform(0, 6.283); r = Rk * q.uniform(.2, .7); o = scheibe('t', [(0, .011)] + [(math.sin(x), .011 * math.cos(x)) for x in np.linspace(.2, 1.5, 7)] + [(.96, -.0006), (.5, -.001), (0, -.001)], .0115, 26); dazu(w, o, lambda V, N, k: mix(np.broadcast_to(hexf('#d32a1a'), V.shape), hexf('#f08a66'), glatt(-.5, -.9, N[:, 2])), 'tomate', 50, Matrix.Translation((r * math.cos(a), r * math.sin(a), z0 + .010)) @ Euler((q.uniform(1.4, 3.4), q.uniform(-.5, .5), a)).to_matrix().to_4x4())
            for i in range(2): a = q.uniform(0, 6.283); r = Rk * q.uniform(.2, .75); o = scheibe('g', profil(.0024, .3, n=2, innen=4), .0145, 40); dazu(w, o, lambda V, N, k: mix(mix(np.broadcast_to(hexf('#dfe8b4'), V.shape), hexf('#a9c46a'), glatt(.006, .012, np.hypot(V[:, 0], V[:, 1]))), hexf('#3c6a24'), glatt(.6, .2, np.abs(N[:, 2]))), 'tomate', 50, Matrix.Translation((r * math.cos(a), r * math.sin(a), z0 + .011)) @ Euler((q.uniform(-.6, .6), q.uniform(-.6, .6), 0)).to_matrix().to_4x4())
            if g:
                for i in range(2): a = q.uniform(0, 6.283) ; r = Rk * q.uniform(.1, .6); o = kruste(.019, .009, nr + k * 3 + i, .5, .10, 44); V = punkte(o); V[:, 0] *= 1.5; V[:, 1] *= .55; setze(o, V); dazu(w, o, f_panade(.009), 'panade', 40, Matrix.Translation((r * math.cos(a), r * math.sin(a), z0 + .009)) @ Euler((q.uniform(-.4, .4), q.uniform(-.4, .4), q.uniform(0, 3))).to_matrix().to_4x4())
    ding(nr, 'happen', [T('salat_%d_%d' % (nr, k + 1), bis=k + 1) for k in range(6)], 2 * R + .005, 2 * R + .005, h + .02, pack=[T(n)])
SOSSE = {9: ('#6f8a34', '#8aa548'), 40: ('#b0170b', '#cf2a15'), 41: ('#f7efd2', '#fffbea'), 42: ('#d4561a', '#ea7a2e'), 43: ('#3d1a0d', '#5a2a14')}
def d_dip(nr):
    if einmal('dip'): karton('dip', viereck(.036, .028, 0), viereck(.046, .036, .017), 'weiss', innen='weiss'); r = .0225
    n = 'dip_%d' % nr
    if einmal(n):
        P = np.array([[(-.0245, .0195, .0175), (.0245, .0195, .0175)], [(-.0245, -.0195, .0175), (.0245, -.0195, .0175)]]); leg(n + '_zu', 'druck', P, None, n, nn=(0, 0, 1)); leg(n + '_zu', 'druck', np.array([[P[1, 0], P[1, 1]], [P[1, 0] - [-.002, -.001, .003], P[1, 1] - [.002, -.001, .003]]]), np.array([[[0, .96], [1, .96]], [[0, 1], [1, 1]]]), n, nn=(0, -1, 0))
        g = np.linspace(0, 1, 9); K = np.stack([np.stack([np.full(9, x), .0185 + .013 * np.sin(g * 2.2), .0175 + .017 * (1 - np.cos(g * 2.2))], 1) for x in (-.0245, .0245)], 1); leg(n + '_auf', 'druck', K, None, 'griff', (1.35, 1.35, 1.35), nn=None); leg(n + '_auf', 'druck', K + [0, .0004, 0], np.stack([np.tile([0., 1.], (9, 1)), np.stack([g, g], 1)], 2), n, nn=(0, 1, .2))
        o = beule(scheibe('s', [(0, .0128), (.4, .0128), (.8, .0127), (.93, .0131), (1, .0136), (1, .010), (.5, .010), (0, .010)], quadrat(1, 0), 60), (.0003, 160, '', nr)); V = punkte(o); V[:, 0] *= .0208; V[:, 1] *= .0158; setze(o, V); dazu(n + '_s', o, f_einfarbig(*SOSSE[nr]), 'sosse')
    ding(nr, 'tunken', [], .049, .039, .018, pack=[T('dip'), T(n + '_s', g='auf'), T(n + '_zu', g='zu'), T(n + '_auf', g='auf')])
WR = .0245
def d_wrap(nr):
    ART = {25: 'a', 26: 'b', 27: 'c'}[nr]; E_ = (-.0825, -.0600, -.0375, -.0150, .0075); n = 40
    if einmal('tortilla_0'):
        for s in range(5):
            y = np.concatenate([[E_[s]], np.linspace(E_[s] + .002, .078, 14 - s * 2)]); t = np.linspace(0, 2 * math.pi, n + 1); P = np.stack([np.stack([WR * np.cos(t), np.full(n + 1, b), WR * np.sin(t)], 1) for b in y]); 
            if s: P[0, :, 1] += .0022 * np.abs(np.sin(t * 4 + s)) + .003 * np.sin(t + s)
            V = P.reshape(-1, 3); r = 1 + .035 * wolke(V, 30, 2, 4) + .05 * np.sin(np.arctan2(V[:, 2], V[:, 0]) * 1 + 1.2) + .012 * wolke(V, 110, 2, 6); V[:, [0, 2]] *= r[:, None]; V[:, 2] *= .94; P = V.reshape(P.shape); P[:, -1] = P[:, 0]; V = P.reshape(-1, 3); c = mix(hexf('#f3e3c0'), hexf('#dfbf88'), glatt(-.3, .5, wolke(V, 55, 3, 5))); c = mix(c, hexf('#9a5a24'), .85 * glatt(.30, .52, wolke(V, 95, 2, 8))); w = 'tortilla_%d' % s; dose_ = leg(w, 'teig', P + [0, 0, WR], None, None, c.reshape(P.shape)); d = NETZE[w]['teig']; (nachinnen(w, 'teig', 0) if (d['N'][:, [0, 2]] * (d['V'][:, [0, 2]] - [0, WR])).sum() < 0 else None)
            t2 = np.linspace(0, 1.35 * 2 * math.pi, 60); L = np.stack([(WR - .0012 - .0032 * t2 / 6.28) * np.cos(t2), np.full(60, E_[s] + .0022), WR + (WR - .0012 - .0032 * t2 / 6.28) * .94 * np.sin(t2)], 1); leg(w, 'teig', np.stack([L + [0, -.0022, 0], L + [0, .012, 0]]) * 1, None, None, hexf('#f0dcb4')); leg(w, 'teig', rohr(L + [0, -.0012, 0], .0013, 6), None, None, hexf('#f5e6c6'))
    if einmal('wrapf_' + ART):
        q = zufall(nr); w = 'wrapf_' + ART; spiegel(w, 'sosse', WR * .86, f_einfarbig('#ecd9a0', '#c9a24a'), .003, 0, nr); 
        for i, (x, y) in enumerate(((-.008, .006), (.009, .004), (0, -.009))): o = kruste(.0098, .013, nr + i, .55, .10, 36); dazu(w, o, (lambda V, N, k: mix(f_panade(.013)(V, N, k), hexf('#f4e8cf'), glatt(.5, .9, N[:, 2]))) if ART != 'b' else (lambda V, N, k: mix(f_panade(.013, *PLANT)(V, N, k), hexf('#cdb36a'), glatt(.5, .9, N[:, 2]))), 'panade', 40, Matrix.Translation((x, y, -.0095 + i * .001)))
        o = streifen(56, WR * .86, .007, .017, .0045, nr + 3, 1.3); V = punkte(o); V[:, 2] -= .001; setze(o, V); dazu(w, o, f_salat, 'salat')
        for i in range(3): a = i * 2.1 + .6; o = scheibe('t', profil(.004, .4, n=3, innen=3), .0055, 20); dazu(w, o, f_tomate, 'tomate', 40, Matrix.Translation((.0135 * math.cos(a), .0135 * math.sin(a), 0)) @ Euler((.5, .3, a)).to_matrix().to_4x4())
        if ART == 'c':
            for i, o in enumerate(speck(nr)): V = punkte(o); V[:, :2] *= .28; V[:, 1] += (i - .5) * .006; V[:, 2] += .002; setze(o, V); dazu(w, o, f_speck, 'speck')
        for d in NETZE[w].values(): d['V'] = np.stack([d['V'][:, 0], -d['V'][:, 2], d['V'][:, 1] * .94], 1); d['N'] = np.stack([d['N'][:, 0], -d['N'][:, 2], d['N'][:, 1]], 1)
    if einmal('huelle'):
        t = np.linspace(0, 2 * math.pi, 49); k = 3.2; q = 1 / (np.abs(np.cos(t)) ** k + np.abs(np.sin(t)) ** k) ** (1 / k); P = np.stack([np.stack([(WR + .0022) * f * q * np.cos(t), np.full(49, y) + (.006 * np.cos(t) if y < .02 else 0), WR + .0008 + (WR + .0012) * f * q * np.sin(t)], 1) for y, f in ((.004, 1.03), (.045, 1.0), (.084, .93))]); leg('huelle', 'druck', P, None, 'wrap'); d = NETZE['huelle']['druck']; (nachinnen('huelle', 'druck', 0) if (d['N'][:, [0, 2]] * (d['V'][:, [0, 2]] - [0, WR])).sum() < 0 else None); v = zahl_v('huelle', 'druck'); leg('huelle', 'druck', P * [.975, 1, .985], None, 'weiss', (.9, .88, .84)); d = NETZE['huelle']['druck']; (nachinnen('huelle', 'druck', v) if (d['N'][v:, [0, 2]] * (d['V'][v:, [0, 2]] - [0, WR])).sum() > 0 else None); E = P[-1]; leg('huelle', 'druck', np.stack([np.repeat(E.mean(0)[None], 49, 0) + (E - E.mean(0)) * .01, E]), None, 'wrap', nn=(0, 1, 0))
    hr = hand((.026, .035, WR), (-.55, .1, .8), (0, 1, 0)); ding(nr, 'zwei', [T('tortilla_%d' % s, von=s, bis=s + 1) for s in range(5)] + [T('wrapf_' + ART, (0, E_[s] + .0035, WR), (0, 0, 0), von=s, bis=s + 1) for s in range(5)], .054, .168, .05, hr, hand((-.026, .055, WR), (.55, .1, .8), (0, 1, 0)), hand((0, -.082, WR), (1, 0, 0), (0, 0, -1)), [], dabei=[T('huelle')])
def d_tasche(nr):
    fa = ('#e3b45a', '#c98a2c') if nr == 59 else ('#5a1630', '#7a2440'); w = 'tasche_%d' % nr; hu = 'taschenhuelle_%d' % nr
    if einmal(w + '_0'):
        o = scheibe('tasche', profil(.020, .48, n=6, innen=8), lambda th: 1 / (np.abs(np.cos(th) / .0275) ** 5 + np.abs(np.sin(th) / .064) ** 5) ** .2, 120); V = punkte(o); V[:, 2] += np.where(V[:, 2] > .010, .0022 * np.sin(V[:, 1] * 230) * glatt(.026, .012, np.abs(V[:, 0])), 0); setze(o, V); beule(o, (.0006, 80, '', 3), (.0005, 300, 'schuppe', 4))
        def f(V, N, innen): c = mix(hexf('#e0a552'), hexf('#b56d25'), glatt(-.3, .5, wolke(V, 150, 3, 4))); c = mix(c, hexf('#f2cf8a'), .7 * glatt(.2, .55, wolke(V, 300, 2, 6))); d = np.minimum(V[:, 2], .020 - V[:, 2]); i = mix(hexf('#f1d49a'), mix(hexf(fa[0]), hexf(fa[1]), glatt(-.3, .4, wolke(V, 190, 2, 9))), glatt(.0030, .0045, np.minimum(d, .0275 - np.abs(V[:, 0])))); return np.where(innen[:, None], i, c)
        for s, ys in enumerate(((), (-.070,), (-.070, -.046), (-.070, -.046, -.022))): B_ = [(x, y, .0175) for y in ys for x in (-.019, -.001, .017)]; r = beisse(o, 1, 3, B_) if B_ else kopie(o); dazu('%s_%d' % (w, s), r, f, {'a': 'teig', 'innen': 'sosse'})
        weg(o)
    if einmal(hu): P = lambda a, y: [(-.031 * a, y, 0), (.031 * a, y, 0), (.031 * a, y, .0245), (-.031 * a, y, .0245)]; karton(hu, P(1, .068), P(1.02, .000), 'tasche_a' if nr == 59 else 'tasche_p', uv_seite=(.98, .99, .02, .02))
    ding(nr, 'zwei', [T('%s_%d' % (w, s), (0, 0, .0022), von=s, bis=s + 1) for s in range(4)], .064, .132, .026, hand((.032, .035, .013), (-.35, .2, .8), (0, 1, 0)), hand((-.032, .050, .013), (.35, .2, .8), (0, 1, 0)), hand((0, -.062, .012), (1, 0, 0), (0, 0, -1)), [], dabei=[T(hu)])
def d_kloss(nr):
    if einmal('mcpop'):
        o = beule(scheibe('k', [(r / .026, z + .021) for r, z in [(a, b) for a, b in ((0, .021), (.008, .0202), (.015, .0165), (.021, .010), (.025, .003), (.026, -.003), (.0245, -.010), (.019, -.0165), (.011, -.0205), (0, -.021))]], lambda th: .026 * welle(4, .02)(th), 56), (.0006, 90, '', 4), (.0003, 700, 'koern', 5)); dazu('mcpop', o, lambda V, N, k: mix(mix(hexf('#e2ab62'), hexf('#c07f36'), glatt(-.3, .4, wolke(V, 70, 2, 4)) * glatt(.012, .028, V[:, 2])), hexf('#fffaf0'), .85 * glatt(-.15, .35, wolke(V, 380, 3, 8)) * glatt(.004, .02, V[:, 2])), 'zucker'); papierblatt('kloss_papier', .13, (.86, .72, .56), 12); papierkugel('kloss_zu', .034, .050, (.86, .72, .56), 13)
    ding(nr, 'happen', [T('mcpop', (0, 0, .003), bis=1, g='auf')], .075, .075, .05, pack=[T('kloss_papier', g='auf'), T('kloss_zu', g='zu')])
FORM = {'schachtel_burger': d_burger, 'papier_burger': d_burger, 'schachtel_nuggets': d_nuggets, 'schachtel_snack': d_snack, 'schachtel_gross': d_gross, 'tuete_pommes_s': d_pommes, 'schuette_pommes_m': d_pommes, 'schuette_pommes_l': d_pommes, 'becher_kalt': d_kalt, 'becher_heiss': d_heiss, 'becher_klar': d_klar, 'becher_klar_sahne': d_klar, 'flasche': d_flasche, 'becher_eis': d_eis, 'schale_salat': d_salat, 'schale_dip': d_dip, 'huelle_wrap': d_wrap, 'huelle_tasche': d_tasche, 'tuete_klein': d_kloss}
def drumherum():
    """Tablett, Papier, Servietten, Tischnummer, Bon, Bankkarte, Mitnehmtuete"""
    def rund(b, t, r, z, n=9):
        o = []
        for cx, cy, a0 in ((b / 2 - r, t / 2 - r, 0), (-b / 2 + r, t / 2 - r, 90), (-b / 2 + r, -t / 2 + r, 180), (b / 2 - r, -t / 2 + r, 270)): o += [(cx + r * math.cos(math.radians(a0 + 90 * i / (n - 1))), cy + r * math.sin(math.radians(a0 + 90 * i / (n - 1))), z) for i in range(n)]
        return o + [o[0]]
    f = [(-.030, .0030), (-.020, .0030), (-.016, .0034), (-.013, .0052), (-.010, .0140), (-.0085, .0172), (-.006, .0186), (-.003, .0186), (0, .0172), (.0, .0150), (-.002, .0142), (-.007, .0130), (-.0105, .0035), (-.014, .0008), (-.018, .0002), (-.03, .0002)]
    P = np.array([rund(.42 + 2 * a, .31 + 2 * a, max(.030 + a, .004), z) for a, z in f]); n = P.shape[1]; c = P.mean((0, 1)); leg('tablett', 'tablett', np.stack([np.repeat([[0, 0, .003]], n, 0) + (P[0] - [0, 0, .003]) * .001] + list(P)), None, None, hexf('#4a4541')); d = NETZE['tablett']['tablett']; (nachinnen('tablett', 'tablett', 0) if d['N'][:n * 3, 2].mean() < 0 else None); leg('tablett', 'tablett', np.stack([np.repeat([[0, 0, .0002]], n, 0) + (P[-1] - [0, 0, .0002]) * .001, P[-1]]), None, None, hexf('#4a4541'), nn=(0, 0, -1))
    g = np.linspace(-.5, .5, 25); X, Y = np.meshgrid(g, g[::-1]); V = np.stack([X * .352, Y * .246, .0036 + 0 * X], 2); q = V.reshape(-1, 3); q[:, 2] += .0007 * (1 + wolke(q, 14, 2, 3)) + .0020 * glatt(.40, .5, np.abs(X.ravel())) * glatt(.30, .5, np.abs(Y.ravel())); U = np.stack([X + .5, .5 - Y], 2) / 3; leg('einlage', 'papier', V, U, None, (1, 1, 1)); d = NETZE['einlage']['papier']; (nachinnen('einlage', 'papier', 0) if d['N'][:, 2].mean() < 0 else None)
    for i in range(3): x = .098; P = np.array([[(-x / 2, x / 2, .0008 + i * .0011), (x / 2, x / 2, .0008 + i * .0011)], [(-x / 2, -x / 2, .0008 + i * .0011), (x / 2, -x / 2, .0008 + i * .0011)]]) + [i * .0012, -i * .0009, 0]; leg('serviette', 'druck', P, None, 'weiss', (1, .99, .97), nn=(0, 0, 1)); [leg('serviette', 'druck', np.stack([a, a - [[0, 0, .0010]] * 2]), None, 'weiss', (.86, .84, .80), nn=m) for a, m in ((P[1], (0, -1, 0)), (P[:, 1], (1, 0, 0)), (P[:, 0], (-1, 0, 0)), (P[0], (0, 1, 0)))]
    b = .088; v0, v1 = np.array([0, -.034, .004]), np.array([0, .004, .172]); L = lambda x, p: np.array([x * b / 2, 0, 0]) + p; h1 = np.array([0, .012, .172]); h0 = np.array([0, .034, .004]); fl = lambda A, B, C_, D, feld, **k: leg('nummer', 'druck', np.array([[A, B], [C_, D]]), None, feld, k.get('C', (1, 1, 1)), nn=k['nn'])
    fl(L(-1, v1), L(1, v1), L(-1, v0), L(1, v0), 'nummer', nn=(0, -.975, .22)); fl(L(-1, v1), L(1, v1), L(-1, h1), L(1, h1), 'weiss', nn=(0, 0, 1)); fl(L(-1, h1), L(1, h1), L(-1, h0), L(1, h0), 'weiss', nn=(0, .99, .13)); [fl(L(s, v1), L(s, h1), L(s, v0), L(s, h0), 'weiss', nn=(s, 0, 0), C=(.95, .95, .94)) for s in (-1, 1)]
    bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.name = 'fuss'; o.scale = (.100, .082, .006); bpy.ops.object.transform_apply(scale=True); md = o.modifiers.new('b', 'BEVEL'); md.width = .0022; md.segments = 3; me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); o.modifiers.clear(); o.data = me; me.materials.clear(); me.materials.append(mat('a')); dazu('nummer', o, f_einfarbig('#f0c23a'), 'tablett', 50, Matrix.Translation((0, 0, .003)))
    t = np.linspace(0, 1, 14); K = np.stack([np.stack([np.full(14, x), .075 - .15 * t, .0004 + .010 * (1 - np.sin(np.pi * np.clip(t * 1.1, 0, 1))) ** 3], 1) for x in (-.040, .040)], 1); U = np.stack([np.tile([0., 1.], (14, 1)), np.stack([t, t], 1)], 2); leg('bon', 'druck', K, U, 'bon', nn=(0, 0, 1)); leg('bon', 'druck', K - [0, 0, .0002], U, 'bon', (.93, .92, .90), nn=(0, 0, -1))
    P = np.array([rund(.0856, .054, .0032, z, 5) for z in (.0008, 0)]); n = P.shape[1]
    for z, s in ((.0008, 1), (0, -1)): R = P[0].copy(); R[:, 2] = z; Q = np.stack([R * [.001, .001, 1], R]); leg('karte', 'druck', Q, np.stack([.5 + s * Q[..., 0] / .0856, .5 - Q[..., 1] / .054], 2), 'karte' , nn=(0, 0, s))
    leg('karte', 'druck', P, None, 'dunkel')
    karton('tuete', viereck(.20, .115, 0), viereck(.20, .115, .26), 'tuete', uv_seite=(.02, .30, .98, .99)); leg('tuete', 'druck', np.array([[(-.1, 0, .262), (.1, 0, .262)], [(-.1, -.0575, .26), (.1, -.0575, .26)]]), None, 'karton', (1, .9, .78), nn=(0, -.1, 1)); leg('tuete', 'druck', np.array([[(-.1, .0575, .26), (.1, .0575, .26)], [(-.1, 0, .262), (.1, 0, .262)]]), None, 'karton', (1, .9, .78), nn=(0, .1, 1))
    for y in (-.03, .03): leg('tuete', 'karton', rohr([(-.05, y, .25), (-.048, y, .295), (-.036, y, .322), (0, y, .33), (.036, y, .322), (.048, y, .295), (.05, y, .25)], .0022, 8), None, None, hexf('#b98d5c'))
def griffe():
    """Was man zwischen Daumen und Zeigefinger zum Mund fuehrt. Ursprung = Fingerspitzen, vorne (-y) zum Mund"""
    q = zufall(3); staebchen([((x, .012, z), (x + q.uniform(-.004, .004), -.048 + q.uniform(-.006, .006), z + q.uniform(-.004, .004)), .0012, q.uniform(-1, 1)) for x, z in ((-.003, 0), (.0035, .001), (0, .006))], 'griff_pommes')
    locke('griff_locke', 95); d = NETZE['griff_locke']['pommes']; d['V'][:, 1] -= .012
    def loeffel(n, ton, gabel=False):
        leg(n, 'karton', np.array([[(-.0035, .085, .003), (.0035, .085, .003)], [(-.003, .0, 0), (.003, .0, 0)], [(-.0085, -.020, -.002), (.0085, -.020, -.002)], [(-.0085, -.042, -.001), (.0085, -.042, -.001)], [(-.004, -.052, .001), (.004, -.052, .001)]]), None, None, hexf(ton)); d = NETZE[n]['karton']; v = d['N'][:, 2].mean() < 0; (nachinnen(n, 'karton', 0) if v else None); V = d['V'].copy(); leg(n, 'karton', V.reshape(5, 2, 3) - [0, 0, .001], None, None, hexf(ton)); k = len(V); (nachinnen(n, 'karton', k) if NETZE[n]['karton']['N'][k:, 2].mean() > 0 else None)
    loeffel('griff_eis', '#e9dcc0'); o = kruste(.0125, .011, 6, .5, .1, 30); dazu('griff_eis', o, f_einfarbig('#fff8ea', '#eadabb', 90), 'eis', 40, Matrix.Translation((0, -.034, -.001))); broesel('griff_eis', 'broesel', 4, .007, .002, .0024, ('#7a4a28', '#c99a5a'), 5, .009); d = NETZE['griff_eis']['broesel']; d['V'][:, 1] -= .034
    loeffel('griff_salat', '#e2d3b2', True); o = streifen(16, .016, .010, .026, .007, 8, 1.4); V = punkte(o); V[:, 1] -= .036; setze(o, V); dazu('griff_salat', o, f_salat, 'salat'); o = scheibe('t', profil(.006, .45, n=3, innen=3), .0085, 22); dazu('griff_salat', o, f_tomate, 'tomate', 40, Matrix.Translation((.003, -.036, .006)))
def koernung():
    """graue Kacheln (4 cm), werden im Spiel mit der Eckenfarbe multipliziert"""
    from PIL import Image
    n = 256; f = np.fft.fftfreq(n)[:, None] ** 2 + np.fft.fftfreq(n)[None] ** 2; f = np.sqrt(f) * n
    def band(m, b, s): q = np.fft.ifft2(np.fft.fft2(zufall(s).normal(size=(n, n))) * np.exp(-((f - m) / b) ** 2)).real; return q / q.std()
    krume = -np.maximum(band(26, 9, 1), .5) * .20 - np.maximum(band(48, 14, 2), .6) * .13 + band(90, 30, 3) * .02 + 1.10; grob = 1 + band(22, 10, 4) * .055 + band(50, 16, 5) * .06 + np.maximum(band(70, 20, 6), 1) * .05 - .06; fein = 1 + band(40, 20, 7) * .018 + band(95, 30, 8) * .022
    for k, a in (('krume', krume), ('grob', grob), ('fein', fein)): I = Image.fromarray((np.clip(a, 0, 1.25) / 1.25 * 255).astype(np.uint8)); I.save(os.path.join(AUS, 'k.neu.png')); os.replace(os.path.join(AUS, 'k.neu.png'), os.path.join(AUS, 'koern_%s.png' % k))
def alles(nrs=None):
    N = nrs or [s['nr'] for s in KARTE['sachen'] if 'form' in s]; S_ = {n for k in N for n in sachen_nr(k).get('bau', [])}
    if S_: schichten(S_)
    for nr in N: FORM[sachen_nr(nr)['form']](nr)
    if not nrs: drumherum(); griffe()
def ansicht(nr, s=0, offen=True):
    """Teile eines Dings fuer Bild und Pruefung"""
    d = DING[nr]; aus = 'zu' if offen else 'auf'; return [dict(t, g=None) for t in d.get('dabei', []) + d['pack'] + d['teile'] if t.get('g') != aus]
def schreibe():
    import zlib
    os.makedirs(AUS, exist_ok=True); B = bytearray(); K = {}
    um = lambda a: np.stack([a[:, 0], a[:, 2], -a[:, 1]], 1)
    for n, d in NETZE.items():
        K[n] = []
        for m, v in d.items():
            V = um(np.round(v['V'] * 65536) / 65536); N = um(v['N']); N = np.round(N / np.maximum(np.linalg.norm(N, axis=1), 1e-9)[:, None] * 64) / 64; C = np.concatenate([np.round(np.clip(v['C'], 0, 1) * 128) / 128, np.ones((len(V), 1))], 1); roh = b''.join(np.ascontiguousarray(a, '<f4').tobytes() for a in (V, N, np.round(v['U'] * 4096) / 4096, C)) + np.ascontiguousarray(v['I'][:, [0, 2, 1]], '<i4').tobytes(); z = zlib.compress(roh, 9); K[n].append([m, len(V), v['I'].size, len(B), len(z)]); B += z
    j = lambda p: [round(p[0], 5), round(p[2], 5), round(-p[1], 5)]; tl = lambda L: [dict(t, p=j(t['p']), d=[t['d'][0], t['d'][2], -t['d'][1]]) for t in L]; D = {}
    for nr, d in DING.items():
        e = {k: v for k, v in d.items() if k not in ('teile', 'pack', 'dabei', 'hand_r', 'hand_l', 'mund')}; e.update({k: tl(d[k]) for k in ('teile', 'pack', 'dabei') if d.get(k)}); e.update({k: [j(a) for a in d[k]] for k in ('hand_r', 'hand_l', 'mund') if k in d}); D[nr] = e
    for n, x in (('essen.bin', bytes(B)), ('essen.json', json.dumps(dict(netze=K, dinge=D), separators=(',', ':')).encode())): open(os.path.join(AUS, n + '.neu'), 'wb').write(x); os.replace(os.path.join(AUS, n + '.neu'), os.path.join(AUS, n))
    print('geschrieben', len(K), 'Netze', sum(a[1] for l in K.values() for a in l), 'Punkte', len(B) // 1024, 'kB')

# ------------------------------------------------------------------ Bilder (Cycles)
WERK = {   # Name: rauh, Glanz, Streuung unter der Haut, Koernung (Textur), Staerke
    'kruste': (.42, .5, .10, 'fein', .35), 'krume': (.95, .1, .25, 'krume', .9), 'kern': (.4, .4, .2, None, 0), 'fleisch': (.42, .5, .05, 'grob', .8), 'panade': (.62, .4, .12, 'grob', .7), 'faser': (.7, .3, .3, 'faser', .7), 'kaese': (.30, .5, .30, None, 0), 'salat': (.38, .5, .30, 'fein', .3), 'tomate': (.14, .6, .3, None, 0), 'gemuese': (.2, .5, .4, None, 0), 'sosse': (.12, .6, .2, None, 0), 'speck': (.28, .6, .15, 'fein', .3), 'pommes': (.45, .4, .15, 'fein', .35), 'teig': (.75, .3, .1, 'fein', .4), 'kaffee': (.12, .5, 0, None, 0), 'eis': (.55, .3, .4, 'fein', .25), 'broesel': (.5, .4, 0, None, 0), 'karton': (.75, .3, 0, 'fein', .15), 'zucker': (.8, .3, .2, 'grob', .5), 'tablett': (.5, .4, 0, 'fein', .1), 'druck': (.55, .4, 0, None, 0), 'papier': (.8, .3, 0, None, 0), 'glas': (.03, .5, 0, None, 0), 'trank': (.02, .5, 0, None, 0), 'wasser': (.02, .5, 0, None, 0)}
def buehne(px=384, proben=48):
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = proben; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 6; sc.render.threads_mode = 'FIXED'; sc.render.threads = int(os.environ.get('ZT_KERNE', '2')); sc.render.film_transparent = True; sc.render.resolution_x = sc.render.resolution_y = px; sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'None'; sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes['Background']; bg.inputs[0].default_value = (1, .97, .92, 1); bg.inputs[1].default_value = .38
    for n, ort, gr, st, fa in (('haupt', (-.28, -.30, .42), .30, 3.0, (1, .95, .88)), ('kante', (.34, .22, .30), .20, 2.2, (1, .92, .82)), ('fuell', (.30, -.38, .16), .40, 1.0, (.94, .97, 1))):
        l = bpy.data.lights.new(n, 'AREA'); l.size = gr; l.energy = st; l.color = fa; o = bpy.data.objects.new(n, l); sc.collection.objects.link(o); o.location = ort; o.rotation_euler = (Matrix.Translation(ort).to_translation() * -1).to_track_quat('-Z', 'Y').to_euler()
    bpy.ops.mesh.primitive_plane_add(size=3); b = bpy.context.object; b.is_shadow_catcher = True; b.name = 'boden'
    k = bpy.data.cameras.new('k'); k.lens = 85; ko = bpy.data.objects.new('k', k); sc.collection.objects.link(ko); sc.camera = ko
def werkstoff(n):
    m = bpy.data.materials.get('W_' + n)
    if m: return m
    ra, gl, ss, tx, st = WERK.get(n, (.5, .5, 0, None, 0)); m = bpy.data.materials.new('W_' + n); m.use_nodes = True; t = m.node_tree; p = t.nodes['Principled BSDF']; a = t.nodes.new('ShaderNodeAttribute'); a.attribute_name = 'farbe'; g = t.nodes.new('ShaderNodeGamma'); g.inputs[1].default_value = 2.2; t.links.new(a.outputs['Color'], g.inputs[0]); aus = g.outputs[0]
    p.inputs['Roughness'].default_value = ra; p.inputs['Specular IOR Level'].default_value = gl
    if ss: p.inputs['Subsurface Weight'].default_value = ss; p.inputs['Subsurface Radius'].default_value = (.006, .0035, .002); p.inputs['Subsurface Scale'].default_value = 1
    if n == 'glas': p.inputs['Transmission Weight'].default_value = 1; p.inputs['IOR'].default_value = 1.25; ra = .03
    if n in ('trank', 'wasser'): p.inputs['Transmission Weight'].default_value = .85; p.inputs['IOR'].default_value = 1.33; p.inputs['Roughness'].default_value = .02
    if tx:
        nf = {'krume': (900, 3), 'grob': (1100, 4), 'fein': (1500, 3), 'faser': (700, 4)}[tx]; no = t.nodes.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value = nf[0]; no.inputs['Detail'].default_value = nf[1]; tc = t.nodes.new('ShaderNodeTexCoord'); t.links.new(tc.outputs['Object'], no.inputs['Vector']); bu = t.nodes.new('ShaderNodeBump'); bu.inputs['Strength'].default_value = st; bu.inputs['Distance'].default_value = .0012; t.links.new(no.outputs[0], bu.inputs['Height']); t.links.new(bu.outputs[0], p.inputs['Normal'])
        mx = t.nodes.new('ShaderNodeMixRGB'); mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = .5; r = t.nodes.new('ShaderNodeMapRange'); r.inputs[1].default_value = .3; r.inputs[2].default_value = .7; r.inputs[3].default_value = .55; r.inputs[4].default_value = 1.25; t.links.new(no.outputs[0], r.inputs[0]); t.links.new(aus, mx.inputs[1]); t.links.new(r.outputs[0], mx.inputs[2]); aus = mx.outputs[0]
    if n == 'druck': im = t.nodes.new('ShaderNodeTexImage'); im.image = bpy.data.images.load(os.path.join(AUS, 'druck.png'), check_existing=True); mx = t.nodes.new('ShaderNodeMixRGB'); mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1; t.links.new(im.outputs[0], mx.inputs[1]); t.links.new(aus, mx.inputs[2]); t.links.new(mx.outputs[0], p.inputs['Base Color']); return m
    t.links.new(aus, p.inputs['Base Color']); return m
_dat = {}
def hin(name, M):
    """ein Netz aus NETZE in die Szene stellen"""
    for mn, d in NETZE.get(name, {}).items():
        if (name, mn) not in _dat:
            me = bpy.data.meshes.new(name); me.from_pydata(d['V'].tolist(), [], d['I'].tolist()); me.validate(clean_customdata=False); me.update(); me.shade_smooth(); c = me.attributes.new('farbe', 'FLOAT_COLOR', 'POINT'); c.data.foreach_set('color', np.concatenate([d['C'], np.ones((len(d['C']), 1))], 1).ravel()); me.normals_split_custom_set_from_vertices(d['N'].tolist()); me.materials.append(werkstoff(mn))
            if mn == 'druck': uv = me.uv_layers.new(name='u'); vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', vi); uv.data.foreach_set('uv', (d['U'][vi] * [1, -1] + [0, 1]).ravel())
            _dat[(name, mn)] = me
        o = bpy.data.objects.new('D', _dat[(name, mn)]); o.matrix_world = M; bpy.context.scene.collection.objects.link(o)
def zeige(teile, s=0, ort=(0, 0, 0), dreh=0):
    A = Matrix.Translation(ort) @ Matrix.Rotation(dreh, 4, 'Z')
    for t in teile:
        if t['von'] <= s < t['bis'] and t.get('g') != 'zu': hin(t['m'].replace('#', str(s)), A @ Matrix.Translation(t['p']) @ Euler([math.radians(x) for x in t['d']], 'XYZ').to_matrix().to_4x4() @ Matrix.Scale(t.get('s', 1), 4))
def leer():
    for o in list(bpy.data.objects):
        if o.name.startswith('D'): bpy.data.objects.remove(o)
def knips(datei, mitte, weite, hoch=24, dreh=-18):
    k = bpy.context.scene.camera; h, d = math.radians(hoch), math.radians(dreh); r = weite * 85 / 36 * 1.0; v = np.array([math.sin(d) * math.cos(h), -math.cos(d) * math.cos(h), math.sin(h)]) * r; k.location = np.array(mitte) + v; k.rotation_euler = Matrix.Translation(-v).to_translation().to_track_quat('-Z', 'Y').to_euler(); k.data.clip_start = .01; bpy.context.scene.render.filepath = datei; bpy.ops.render.render(write_still=True)
def passend(teile, s, datei, hoch=20, dreh=-16, rand=.94, mitte_unten=False):
    """Kamera so stellen, dass alles genau ins quadratische Bild passt"""
    P = []
    for t in teile:
        if t['von'] <= s < t['bis']:
            M = Matrix.Translation(t['p']) @ Euler([math.radians(x) for x in t['d']], 'XYZ').to_matrix().to_4x4() @ Matrix.Scale(t.get('s', 1), 4); R = np.array(M.to_3x3())
            for v in NETZE.get(t['m'].replace('#', str(s)), {}).values(): P.append(v['V'][::3] @ R.T + np.array(M.translation))
    P = np.concatenate(P); h, d = math.radians(hoch), math.radians(dreh); v = np.array([math.sin(d) * math.cos(h), -math.cos(d) * math.cos(h), math.sin(h)]); re = np.array([math.cos(d), math.sin(d), 0]); ob = np.cross(v, re); c = np.zeros(3)
    m = (P.min(0) + P.max(0)) / 2; ab = 1.0
    for _ in range(12):
        q = P - m; z = ab - q @ v; a = q @ re / z; b = q @ ob / z; m = m + re * (a.min() + a.max()) / 2 * ab + ob * (b.min() + b.max()) / 2 * ab; ab *= max(np.ptp(a), np.ptp(b)) / (36 / 85 * rand)
    k = bpy.context.scene.camera; k.location = m + v * ab; k.rotation_euler = Matrix.Translation(-v).to_translation().to_track_quat('-Z', 'Y').to_euler(); k.data.clip_start = .01; bpy.context.scene.render.filepath = datei; bpy.ops.render.render(write_still=True)
def saum(b, tief=.13):
    """Schatten zum Bildrand hin auslaufen lassen, sonst sieht man auf Weiss die Bildkante"""
    from PIL import Image
    A = np.asarray(b.convert('RGBA')).copy(); n = A.shape[0]; x = np.minimum(np.arange(n), np.arange(n)[::-1]) / (n * tief); m = np.clip(np.minimum.outer(x, x), 0, 1); m = m * m * (3 - 2 * m); a = A[..., 3] / 255.; A[..., 3] = np.round(255 * np.where(a > .985, a, a * m)); return Image.fromarray(A)
def fuer_bild(nr):
    """Teile fuers kleine Bild: Burger ohne Schachtel, Schachteln ohne Deckel"""
    d = DING[nr]; f = sachen_nr(nr % 100)['form']; T_ = ansicht(nr) if 'burger' not in f else [t for t in d['teile'] if t.get('g') != 'zu']; return [t for t in T_ if not t['m'].endswith('_d') and not t['m'].endswith('_auf')]
def bogen(dateien, aus, spalten=4, grund=(243, 240, 232)):
    from PIL import Image
    B = [Image.open(d).convert('RGBA') for d in dateien]; w, h = B[0].size; r = -(-len(B) // spalten); I = Image.new('RGBA', (w * spalten, h * r), grund + (255,))
    for i, b in enumerate(B): I.alpha_composite(b, (i % spalten * w, i // spalten * h))
    I.convert('RGB').save(aus, quality=88)
def anfang(): bpy.ops.wm.read_factory_settings(use_empty=True)
if __name__ == '__main__':
    was = sys.argv[1] if len(sys.argv) > 1 else 'bauen'; anfang()
    if was == 'druck': drucke()
    elif was == 'bauen': drucke(); koernung(); alles(); schreibe()
    elif was == 'bilder':          # kleine Bilder fuer den Bildschirm der Saeule, 23 und 24 = Menues
        from PIL import Image
        os.makedirs(BILD, exist_ok=True); nrs = [int(x) for x in sys.argv[2].split(',')]; teile = {k: ([15, 35, 44] if k == 23 else [12, 35, 44]) if k in (23, 24) else [k] for k in nrs}; alles(sorted({a for l in teile.values() for a in l})); buehne(320, 24)
        for nr in nrs:
            leer(); L = []
            if len(teile[nr]) == 1: L = fuer_bild(nr)
            else:
                for k, (x, y) in zip(teile[nr] if nr == 23 else [12, 12, 35, 44], ((-.036, -.062), (.004, .030), (.082, .040)) if nr == 23 else ((-.075, -.055), (.032, -.066), (-.008, .040), (.076, .040))): L += [dict(t, p=[t['p'][0] + x, t['p'][1] + y, t['p'][2]]) for t in fuer_bild(k)]
            zeige(L); f = os.path.join(BILD, '%d.png' % nr); passend(L, 0, f, 62 if nr in (8, 30, 33) else (40 if nr in (28, 29, 31, 7, 32, 38, 39, 9, 40, 41, 42, 43, 51, 52, 53, 54) else 17)); saum(Image.open(f)).save(os.path.join(BILD, 'n.webp'), quality=88, method=6); os.replace(os.path.join(BILD, 'n.webp'), os.path.join(BILD, '%d.webp' % nr)); os.remove(f)
        print('bilder', len(nrs))
    elif was == 'saum':            # alte Bilder ohne auslaufenden Schatten nachziehen
        from PIL import Image
        for f in sorted(os.listdir(BILD)):
            if not f.endswith('.webp') or f == 'start.webp': continue
            b = Image.open(os.path.join(BILD, f)).convert('RGBA'); a = np.asarray(b)[..., 3]
            if max(a[0].max(), a[-1].max(), a[:, 0].max(), a[:, -1].max()) > 2: saum(b).save(os.path.join(BILD, 's.webp.neu'), 'WEBP', quality=90, method=6); os.replace(os.path.join(BILD, 's.webp.neu'), os.path.join(BILD, f)); print('saum', f)
    elif was == 'szenen':          # grosse Bilder der Saeule: held (Startbild), tablett, tuete, aufsteller
        from PIL import Image
        os.makedirs(BILD, exist_ok=True); alles([11, 35, 36, 44, 40]); drumherum(); an = lambda k, x, y, z=0., dr=0, zu=False: [dict(t, p=[t['p'][0] * math.cos(math.radians(dr)) - t['p'][1] * math.sin(math.radians(dr)) + x, t['p'][0] * math.sin(math.radians(dr)) + t['p'][1] * math.cos(math.radians(dr)) + y, t['p'][2] + z], d=[t['d'][0], t['d'][1], t['d'][2] + dr]) for t in fuer_bild(k)]; ne = lambda n, x=0., y=0., z=0., dr=0: [dict(m=n, p=[x, y, z], d=[0, 0, dr], von=0, bis=9)]
        S_ = dict(held=(720, 32, an(11, -.030, -.075) + an(36, .000, .030, 0, 8) + an(144 if 144 in DING else 44, .094, .010), 9, -12), tablett=(400, 24, ne('tablett') + ne('einlage') + an(11, -.085, -.035, .004) + an(35, .030, .045, .004) + an(44, .130, .050, .004) + ne('serviette', .11, -.07, .004, 12), 34, -20), tuete=(400, 24, ne('tuete'), 14, -28), aufsteller=(560, 24, ne('nummer'), 10, -18))
        nur = sys.argv[2].split(',') if len(sys.argv) > 2 else list(S_)
        for n in nur: px, pr, L, ho, dr = S_[n]; [bpy.data.objects.remove(o) for o in list(bpy.data.objects)]; buehne(px, pr); zeige(L); f = os.path.join(BILD, n + '.png'); passend(L, 0, f, ho, dr); saum(Image.open(f)).save(os.path.join(BILD, 'm.webp'), quality=90, method=6); os.replace(os.path.join(BILD, 'm.webp'), os.path.join(BILD, n + '.webp')); os.remove(f); print('szene', n, flush=True)
    elif was == 'schau':           # nr,nr ordner stufen [zu]
        import time; nrs = [int(x) for x in sys.argv[2].split(',')]; ordner = sys.argv[3]; st = [int(x) for x in (sys.argv[4] if len(sys.argv) > 4 else '0').split(',')]; t = time.time(); alles(nrs); print('gebaut', round(time.time() - t, 1), sum(len(m['V']) for d in NETZE.values() for m in d.values())); buehne(256, 16); D = []
        for nr in nrs:
            for s in st: leer(); d = DING[nr]; zeige(ansicht(nr, s, len(sys.argv) < 6), s); f = '%s/d_%d_%d.png' % (ordner, nr, s); knips(f, (0, .01, d['h'] * .5), max(d['b'], d['t'], d['h']) * 1.45, 30); D.append(f)
        bogen(D, ordner + '/bogen.jpg', max(len(st), 1) if len(st) > 1 else 6); print('fertig', round(time.time() - t, 1))
