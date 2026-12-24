"""STREIFENWAGEN mit echter Beifahrertuer:  python3 blender/polizei_auto.py
Liest game/assets/models/autos/streife.glb (blender/autos.py) und schreibt
  game/assets/models/polizei/streife.glb   Knoten: koerper, tuer (Ursprung = Scharnier) mit fenster, blau_r, blau_l, anzeige
  game/assets/models/polizei/anzeige.png   Leuchtschrift der Anzeige im Balken (Zeile 0 STOP POLIZEI, Zeile 1 BITTE FOLGEN)
Danach tools/import.sh. Koordinaten wie im Spiel: x rechts, y hoch, Bug bei -z."""
import os, sys, json, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, shapely, shapely.geometry as sg, shapely.ops as so
from scipy.interpolate import LinearNDInterpolator, NearestNDInterpolator
from autos_modelle import *
from autos_netz import glb
HIER = os.path.dirname(os.path.abspath(__file__)); MOD = os.path.join(HIER, '..', 'game', 'assets', 'models'); ZIEL = os.path.join(MOD, 'polizei')

def lade(p):
    b = open(p, 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; g = json.loads(b[20:20 + n]); B = b[28 + n:]
    def acc(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; t = {5126: '<f4', 5125: '<u4', 5123: '<u2'}[a['componentType']]; k = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
        return np.frombuffer(B, t, a['count'] * k, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, k)
    return {nd['name']: [(g['materials'][q['material']]['name'], {k: acc(v) for k, v in q['attributes'].items()}, acc(q['indices']).reshape(-1, 3).astype(np.int64)) for q in g['meshes'][nd['mesh']]['primitives']] for nd in g['nodes'] if 'mesh' in nd}

def umrisse():
    """Vordertuer und Fensterflaeche in Seitenansicht (z, y), aus dem Bauplan des Wagens"""
    cap = {}; fg = STREIFE['fugen']
    class Halt(Exception): pass
    def merke(k, DLO, WS, PW, mw): cap['f'] = fg(k, DLO, WS, PW, mw); cap['d'] = DLO; raise Halt
    try: pkw({**STREIFE, 'fugen': merke}, 0)
    except Halt: pass
    po = sorted(so.polygonize(so.unary_union([q[0] for q in cap['f'][:2]])), key=lambda p: p.bounds[0]); return po[0], cap['d']

class Netz:
    """Dreiecke mit fester Stoffnummer sammeln"""
    def __init__(s): s.t = []
    def dazu(s, P, N, F, m, ao=.8, kanal=0.):
        P = np.asarray(P, float); n = len(P); C = np.ones((n, 4)); C[:, 0] = ao; s.t.append((P, np.asarray(N, float), np.asarray(F), np.zeros((n, 2)), np.tile([float(m), kanal], (n, 1)), C))
    def flaeche(s, P, F, m, ao=.8):
        P = np.asarray(P, float); F = np.asarray(F); Q = P[F].reshape(-1, 3); n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); s.dazu(Q, np.repeat(n, 3, 0), np.arange(len(Q)).reshape(-1, 3), m, ao)
    def kasten(s, lo, hi, m, r=.008, ao=.8):
        import bpy, bmesh
        lo, hi = np.array(lo, float), np.array(hi, float); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.); q = (lo + hi) / 2
        for v in bm.verts: v.co = [q[i] + v.co[i] * (hi - lo)[i] for i in range(3)]
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(r, (hi - lo).min() * .45), segments=2, affect='EDGES', profile=.6); bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.verts.ensure_lookup_table(); P = np.array([v.co[:] for v in bm.verts]); F = np.array([[v.index for v in f.verts] for f in bm.faces]); bm.normal_update(); N = np.array([v.normal[:] for v in bm.verts]); bm.free(); s.dazu(P, N, F, m, ao)
    def fertig(s):
        o = [[] for _ in range(6)]; n = 0
        for t in s.t:
            for i in range(6): o[i].append(t[i] + n if i == 2 else t[i])
            n += len(t[0])
        return [np.concatenate(x) for x in o]

def nimm(A, F, w):
    us, iv = np.unique(F[w], return_inverse=True); return [A['POSITION'][us].astype(float), A['NORMAL'][us].astype(float), iv.reshape(-1, 3), A['TEXCOORD_0'][us].astype(float), A['TEXCOORD_1'][us].astype(float), A['COLOR_0'][us].astype(float)]
def zusammen(a, b): n = len(a[0]); return [np.concatenate([a[i], b[i] + (n if i == 2 else 0)]) for i in range(6)]

def schneide(A, F, wahl, poly):
    """Dreiecke aus wahl genau entlang des Umrisses poly (z, y) teilen, damit die Tuer eine glatte Kante bekommt"""
    P = A['POSITION'].astype(float); W = np.where(wahl)[0]; t = P[F[W]][:, :, [2, 1]]; d = shapely.polygons(np.concatenate([t, t[:, :1]], 1)); lin = poly.exterior; shapely.prepare(lin)
    tr = shapely.intersects(lin, d) & (shapely.area(d) > 1e-8); weg = np.zeros(len(F), bool); neu = {k: [v] for k, v in A.items()}; nf = []; n = len(P); zahl = 0
    for i, g in zip(W[tr], d[tr]):
        ein = g.intersection(poly); aus = g.difference(poly)
        if min(ein.area, aus.area) < 1e-8: continue
        e = P[F[i]]; a, b, c = e[:, [2, 1]]; det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1]); stueck = []
        for h in (ein, aus):
            for q in shapely.get_parts(shapely.constrained_delaunay_triangles(h)):
                v = np.array(q.exterior.coords)[:3]
                if ((v[1, 0] - v[0, 0]) * (v[2, 1] - v[0, 1]) - (v[2, 0] - v[0, 0]) * (v[1, 1] - v[0, 1])) * det < 0: v = v[::-1]
                stueck.append(v)
        if not stueck: continue
        v = np.concatenate(stueck); w1 = ((v[:, 0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (v[:, 1] - a[1])) / det; w2 = ((b[0] - a[0]) * (v[:, 1] - a[1]) - (v[:, 0] - a[0]) * (b[1] - a[1])) / det; w = np.stack([1 - w1 - w2, w1, w2], 1)
        for k in A:
            x = w @ A[k][F[i]].astype(float)
            if k == 'NORMAL': x /= np.linalg.norm(x, axis=1, keepdims=True) + 1e-9
            if k == 'TEXCOORD_1': x[:] = A[k][F[i][0]]
            neu[k].append(x.astype(A[k].dtype))
        nf.append(np.arange(n, n + len(v)).reshape(-1, 3)); n += len(v); weg[i] = True; zahl += 1
    print('Dreiecke an der Tuerfuge geteilt:', zahl); return {k: np.concatenate(v) for k, v in neu.items()}, np.concatenate([F[~weg]] + nf)

def baue():
    tuer, dlo = umrisse(); quelle = lade(os.path.join(MOD, 'autos', 'streife.glb')); info = json.load(open(os.path.join(MOD, 'autos', 'autos.json')))['streife']; bug = info['bug']
    tz = shapely.affinity.translate(tuer, -bug, 0); dz = shapely.affinity.translate(dlo, -bug, 0); teile = dict((m, (A, F)) for m, A, F in quelle['koerper_0']); A, F = teile['auto']; P = A['POSITION'].astype(float); c = P[F].mean(1); M = np.rint(A['TEXCOORD_1'][F[:, 0], 0]).astype(int); K = np.rint(A['TEXCOORD_1'][F[:, 0], 1]).astype(int)
    lang = np.linalg.norm(P[F] - P[np.roll(F, 1, 1)], axis=2).max(1); fl = np.linalg.norm(np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]), axis=1) / 2
    faden = (P[F][:, :, 1].min(1) < .05) | ((lang > .30) & (fl / lang < .0009))                                                  # Fadendreiecke zum Schatteneck
    print('Fadendreiecke entfernt:', int(faden.sum()))
    TIEF = ([.0, .88, .93, 1.1, 1.4], [.795, .795, .70, .60, .535]); F = F[~faden]; c = P[F].mean(1); spie = (c[:, 0] > .945) & (c[:, 1] > .80) & (c[:, 1] < 1.25)
    A, F = schneide(A, F, (c[:, 0] > np.interp(c[:, 1], *TIEF)) & ~spie, tz); P = A['POSITION'].astype(float); c = P[F].mean(1); M = np.rint(A['TEXCOORD_1'][F[:, 0], 0]).astype(int); K = np.rint(A['TEXCOORD_1'][F[:, 0], 1]).astype(int); faden = np.zeros(len(F), bool)
    tief = np.interp(c[:, 1], *TIEF)
    ist = shapely.contains_xy(tz.buffer(.0005), c[:, 2], c[:, 1]) & (c[:, 0] > tief) & ~faden; spie = (c[:, 0] > .945) & (c[:, 1] > .80) & (c[:, 1] < 1.25); ist |= spie & ~faden
    blau = (M == 22) & (c[:, 1] > 1.3); anz = (M == 32) & (K == 6); rest = ~ist & ~blau & ~anz & ~faden
    # Aussenhaut der Tuer als Funktion x(z, y)
    haut = np.unique(F[ist & np.isin(M, [0, 19, 1]) & (c[:, 0] < .93)]); haut = haut[A['NORMAL'][haut, 0] > .35]; hp = P[haut]; li, ne = LinearNDInterpolator(hp[:, [2, 1]], hp[:, 0]), NearestNDInterpolator(hp[:, [2, 1]], hp[:, 0])
    def x_(q): q = np.asarray(q, float); v = li(q); w = ne(q); return np.where(np.isfinite(v), v, w)
    T, B = Netz(), Netz()
    def rand(poly, tief0, tief1, n, m, nach_innen, ao, schritt=.03):
        """Band entlang des Umrisses, von der Haut nach innen"""
        r = poly.exterior; k = int(r.length / schritt); q = np.array([r.interpolate(i / k, normalized=True).coords[0] for i in range(k)]); x = x_(q); a = np.stack([x - tief0, q[:, 1], q[:, 0]], 1); b = np.stack([x - tief1, q[:, 1], q[:, 0]], 1); i = np.arange(k); j = (i + 1) % k; Q = np.concatenate([a, b]); G = np.concatenate([np.stack([i, j, j + k], 1), np.stack([i, j + k, i + k], 1)])
        t = Q[G]; nn = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); mitte = np.array([tz.centroid.y, tz.centroid.x]); aus = ((t.mean(1)[:, 1:] - mitte) * nn[:, 1:]).sum(1).sum() > 0
        if aus == nach_innen: G = G[:, ::-1]
        n.flaeche(Q, G, m, ao)
    zu = tz.buffer(-.004); rand(zu, .003, .062, T, 0, False, .75); rand(tz.buffer(.003), .004, .115, B, 0, True, .55)
    # Dichtungsgummi am Rahmen und Tuerverkleidung innen (mit Ausschnitt fuer das Fenster)
    rand(tz.buffer(-.012), .100, .112, B, 3, True, .7)
    fen = dz.buffer(-.012).intersection(tz.buffer(-.045)); innen = zu.buffer(-.012).difference(fen); gi = []
    for y in np.arange(.30, 1.42, .045):
        for z in np.arange(tz.bounds[0], tz.bounds[2], .06):
            if innen.buffer(-.012).contains(sg.Point(z, y)): gi.append((z, y))
    rp = [np.array([g.interpolate(i / max(int(g.length / .03), 3), normalized=True).coords[0] for i in range(max(int(g.length / .03), 3))]) for g in [innen.exterior] + list(innen.interiors)] if innen.geom_type == 'Polygon' else [np.array([g.exterior.interpolate(i / int(g.exterior.length / .03), normalized=True).coords[0] for i in range(int(g.exterior.length / .03))]) for g in innen.geoms]
    from scipy.spatial import Delaunay
    q = np.concatenate(rp + [np.array(gi)]); D = Delaunay(q).simplices; D = D[shapely.contains_xy(innen.buffer(.001), *q[D].mean(1).T)]; y = q[:, 1]; dick = .062 + .012 * np.exp(-((y - .60) / .10) ** 2); Q = np.stack([x_(q) - dick, y, q[:, 0]], 1); t = Q[D]; nx = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[:, 0]; D[nx > 0] = D[nx > 0][:, ::-1]
    for m, w in ((9, q[D].mean(1)[:, 1] < .92), (1, q[D].mean(1)[:, 1] >= .92)):
        T.flaeche(Q, D[w], m, .72)
    z0 = tz.bounds[0]; xi = float(x_([(z0 + .55, .70)])[0]) - .07
    T.kasten((xi - .065, .655, z0 + .30), (xi + .02, .705, z0 + .86), 9, .02); T.kasten((xi - .05, .705, z0 + .52), (xi - .015, .722, z0 + .78), 2, .006); T.kasten((xi - .055, .36, z0 + .16), (xi + .02, .47, z0 + .78), 2, .018); T.kasten((xi - .02, .80, z0 + .34), (xi + .005, .825, z0 + .46), 4, .006); T.kasten((xi - .012, .40, z0 + .11 - .02), (xi + .02, .54, z0 + .13), 11, .004)
    # Einstiegsleiste und Schloss am Rahmen
    B.kasten((.70, .275, z0 + .12), (.845, .298, z0 + 1.02), 11, .006, .7)
    G, GF = teile['auto_glas']; gc = G['POSITION'].astype(float)[GF].mean(1); G, GF = schneide(G, GF, gc[:, 0] > .5, tz); gp = G['POSITION'].astype(float); gc = gp[GF].mean(1); gt = shapely.contains_xy(tz, gc[:, 2], gc[:, 1]) & (gc[:, 0] > .5)
    s = np.array([float(x_([(z0 + .02, .60)])[0]) - .045, 0, z0 + .012]); print('Scharnier', s.round(3), 'Tuerdreiecke', int(ist.sum()), 'Glas', int(gt.sum()))
    kn = []
    def knoten(name, listen, trans=None, eltern=None):
        o = [(p[0] - (s if eltern == 'tuer' or name == 'tuer' else 0) - (np.array(trans) if trans is not None and name not in ('tuer', 'fenster') else 0), p[1], p[2], p[3], p[4], p[5], m) for m, p in listen]; kn.append(dict(name=name, teile=o, trans=trans, eltern=eltern))
    knoten('koerper', [('auto', zusammen(nimm(A, F, rest), B.fertig())), ('auto_glas', nimm(G, GF, ~gt))]); knoten('tuer', [('auto', zusammen(nimm(A, F, ist), T.fertig()))], s); knoten('fenster', [('auto_glas', nimm(G, GF, gt))], None, 'tuer')
    for n, k in (('blau_r', 1), ('blau_l', -1)):
        w = blau & (np.sign(c[:, 0]) == k); m = P[F[w]].reshape(-1, 3); knoten(n, [('blau', nimm(A, F, w))], (m.min(0) + m.max(0)) / 2)
    w = anz; m = P[F[w]].reshape(-1, 3); p = nimm(A, F, w); lo, hi = p[0].min(0), p[0].max(0); u = (p[0][:, 0] - lo[0]) / (hi[0] - lo[0]); u = np.where(p[1][:, 2] > 0, u, 1 - u); p[3] = np.stack([u, 1 - (p[0][:, 1] - lo[1]) / (hi[1] - lo[1])], 1); knoten('anzeige', [('anzeige', p)])
    os.makedirs(ZIEL, exist_ok=True); glb(os.path.join(ZIEL, 'streife.glb'), kn); print('%.2f MB' % (os.path.getsize(os.path.join(ZIEL, 'streife.glb')) / 1e6))

def anzeige():
    """Punktmatrix: 64 x 10 Leuchtpunkte je Zeile"""
    from PIL import Image, ImageDraw, ImageFont
    n = 10; o = Image.new('RGB', (96 * n, 32 * n)); d = ImageDraw.Draw(o); f = ImageFont.truetype(os.path.join(HIER, 'autos_schrift.ttf'), 15)
    for r, (t, col) in enumerate((('STOP POLIZEI', (255, 34, 14)), ('BITTE FOLGEN', (255, 40, 16)))):
        k = Image.new('L', (300, 24)); e = ImageDraw.Draw(k); e.text((4, 2), t, 255, f); bb = k.getbbox(); k = k.crop(bb).resize((90, 12), Image.LANCZOS)
        for y in range(16):
            for x in range(96):
                an = 3 <= x < 93 and 2 <= y < 14 and k.getpixel((x - 3, y - 2)) > 110; q = (x * n + 1.5, (r * 16 + y) * n + 1.5, x * n + n - 1.5, (r * 16 + y) * n + n - 1.5); d.ellipse(q, col if an else (9, 5, 5))
    o.save(os.path.join(ZIEL, 'anzeige.png'))
if __name__ == '__main__': anzeige(); baue()
