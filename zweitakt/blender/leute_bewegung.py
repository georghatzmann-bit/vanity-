#!/usr/bin/env python3
"""BEWEGUNG DER LEUTE IM ORT AUS ECHTEN AUFNAHMEN (wird von passanten.py benutzt)
   python3 blender/leute_bewegung.py [bild.png]     rechnet die Aufnahmen um und legt sie als bewegung.npz in den Zwischenspeicher (ZT_LEUTE), Bild = Strichfiguren
Aufnahmen: Open Motion Project, ACCAD / The Ohio State University (Male 1 und 2, CC BY 3.0) und CMU Graphics Lab Motion Capture Database, http://mocap.cs.cmu.edu
(frei verwendbar, auch in Spielen; BVH-Fassung von B. Hahne; "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.")
Ordner der Aufnahmen: ZT_ACCAD (accad1/, accad2/) und ZT_CMU (*.bvh). Umrechnung mit tools/gang_daten.py und tools/aufsteh_daten.py (19 Kanaele der Spielfigur),
hier dann auf die Knochen jeder einzelnen Person: Beine auf den Boden gerechnet (Fuss steht, wo er steht), Arme am Koerper vorbei, Handy wirklich am Ohr und vor dem Gesicht.
"""
import math
import os, sys, json
import numpy as np
from scipy.spatial.transform import Rotation as Rot
HIER = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HIER, '../tools'))
import gang_daten as gd, aufsteh_daten as au
S = '/tmp/claude-0/s/774785565310/scratchpad'
CA = os.environ.get('ZT_LEUTE', S + '/leute_fig'); ACC = os.environ.get('ZT_ACCAD', S + '/moc') + '/'; CMU = os.environ.get('ZT_CMU', CA + '/cmu') + '/'
bvh_c = au.gd.bvh                             # aufsteh_daten stellt den Massstab auf CMU um
import functools
bvh_a = functools.partial(bvh_c.func, mass=.01)
FPS = 15.0; NG = 40                           # Bilder je Sekunde im Stehen, Bilder je Doppelschritt
sm = lambda t: t * t * (3 - 2 * t)


class Cmu(au.Cmu):
    """wie in aufsteh_daten; fenster = nur dieses Stueck, Beugeachsen notfalls von einer anderen Aufnahme (wer die Arme nie beugt, hat keine)"""
    fenster = None; ersatz = {}
    def rechne(s, datei, d=None, gier=None):
        for J, a in s.achse.items():
            if not np.isfinite(a).all() or np.linalg.norm(a) < .5: s.achse[J] = Cmu.ersatz[J]
            else: Cmu.ersatz.setdefault(J, a)
        X, fps = super().rechne(datei, d, gier); return (X, fps) if not s.fenster else (X[int(s.fenster[0] * fps):int(s.fenster[1] * fps)], fps)


def cmu(datei, steht, fenster=None):
    gd.bvh = bvh_c
    if not Cmu.ersatz: Cmu.ersatz = {}; Cmu(CMU, '18_10.bvh', (2, 7))
    m = Cmu(CMU, datei + '.bvh', steht); m.fenster = fenster; return m


def fuss_fest(Y, fps, v=.16):
    """Wo ein Fuss steht, steht er ganz still und flach; dazwischen weich"""
    n = len(Y); t = np.arange(n)
    for i in (0, 1):
        b = Y[:, 13 + i, :3]; h = gd.ferse(Y, i); w = np.linalg.norm(np.gradient(b, axis=0), axis=1) * fps; w = au.glatt(w, .12 * fps); fest = w < v; d = np.diff(np.r_[0, fest.astype(int), 0]); A = np.where(d > 0)[0]; E = np.where(d < 0)[0]; st = [(a, e) for a, e in zip(A, E) if e - a > .3 * fps]
        if not st: st = [(0, n)]
        ort = np.array([b[a:e].mean(0) for a, e in st]); q = [Rot.from_quat(Y[a:e, 15 + i]).mean() for a, e in st]; flach = []
        for r in q: vo = r.apply([0, 0, -1.0]); flach.append(gd.yaw(np.arctan2(-vo[0], -vo[2])))
        ort[:, 1] = 0; zp, zq = b.copy(), Rot.from_quat(Y[:, 15 + i]).as_quat(); dp = np.zeros((n, 3)); wq = np.zeros(n)
        for k, (a, e) in enumerate(st): dp[a:e] = ort[k] - b[a:e]; zq[a:e] = flach[k].as_quat(); wq[a:e] = 1
        frei = wq < .5
        for c in range(3):
            if frei.any() and not frei.all(): dp[frei, c] = np.interp(t[frei], t[~frei], dp[~frei, c])
        Y[:, 13 + i, :3] = b + dp; Y[:, 15 + i] = zq; Y[:, 13 + i, 3] = 0
    return Y


def ruhig(m, datei, t0, t1, schnell=1.0, spiegeln=False, ueber=.9, arme=None):
    """Stueck einer Aufnahme ohne Schritte als Schleife: Fuesse fest, Ende weich in den Anfang"""
    gd.bvh = bvh_a if datei.startswith('accad') else bvh_c; X, fps = m.rechne(datei if datei.startswith('accad') else datei + '.bvh', gier=0.0 if not datei.startswith('accad') else m.stand_yaw); X = gd.gleich(X)
    for k in range(len(gd.K)):
        for c in range(4): X[:, k, c] = au.glatt(X[:, k, c], .05 * fps)
    X = gd.norm(X); t = np.arange(t0, t1, schnell / FPS); Y = gd.norm(gd.hol(X, t * fps))
    if spiegeln: Y = gd.spiegel(Y)
    Y = gd.zur_mitte(Y); mi = Y[:, :1].mean(0)
    for i in (0, 1):                                                           # ohne Schritte: Fuss an seiner mittleren Stelle
        q = Rot.from_quat(Y[:, 15 + i]).mean().apply([0, 0, -1.0]); Y[:, 15 + i] = gd.yaw(np.arctan2(-q[0], -q[2])).as_quat(); Y[:, 13 + i] = np.r_[np.median(Y[:, 13 + i, :3], 0), 0]; Y[:, 13 + i, 1] = 0
    Y = gd.rund(Y, int(ueber * FPS)); return gd.gleich(gd.reichweite(Y))


def gang(m, datei, neigen=0., hoeher=0., harm=11, sym=1.0): gd.bvh = bvh_a if datei.startswith('accad') else bvh_c; return gd.schleife(m, datei if datei.startswith('accad') else datei + '.bvh', neigen, hoeher, sym=sym, harm=harm)


def mische(A, B, w):
    """Zwei Gangarten mischen (gleiche Phase): w = Anteil B"""
    (X, a), (Y, b) = A, B; Y = Y.copy()
    for k in gd.QU: s = np.sign((X[:, k] * Y[:, k]).sum(-1, keepdims=True)); s[s == 0] = 1; Y[:, k] *= s
    M = gd.norm(X * (1 - w) + Y * w); weg = a['weg'] * (1 - w) + b['weg'] * w; st = a['stand'] * (1 - w) + b['stand'] * w; return gd.reichweite(gd.boden(M, st, weg)), dict(v=a['v'] * (1 - w) + b['v'] * w, weg=weg, stand=st)


def rechnen():
    C = {}
    a1, a2 = 'accad1/Male1_', 'accad2/Male2_'; gd.bvh = bvh_a; m1 = gd.Mann(ACC, 1, a1 + 'A1_Stand.bvh', [a1 + 'B3_Walk.bvh', a1 + 'C03_Run.bvh']); m2 = gd.Mann(ACC, 2, a2 + 'A1_Stand.bvh', [a2 + 'B3_Walk.bvh', a2 + 'C3_Run.bvh'])
    G = {}; G['m1'] = gang(m1, a1 + 'B3_Walk.bvh', 0., .006); G['m2'] = gang(m2, a2 + 'B3_Walk.bvh', .055, .012); G['lauf1'] = gang(m2, a2 + 'C3_Run.bvh', .10); G['lauf2'] = gang(m1, a1 + 'C03_Run.bvh', .06, .01)
    for n, f, st in (('c7', '07_01', (.1, 2.4)), ('c8', '08_01', (.1, 2.2)), ('c35', '35_01', (.1, 2.8)), ('n137', '137_29', (1.4, 8.1)), ('dame', '137_24', (1.9, 8.0)), ('alt', '137_33', (2, 22)), ('lang', '104_35', (2, 7.5))):
        try: G[n] = gang(cmu(f, st, st), f)
        except Exception as e: print('GANG', n, 'geht nicht:', repr(e)[:200])
    for n, (M, k) in G.items(): C['g_' + n] = (M, dict(k, fps=0))
    for n, f, a, b, s, sp in (('bus1', '40_10', .2, 6.0, .8, 0), ('bus2', '40_10', 19.9, 24.6, .7, 0), ('bus3', '40_11', .3, 5.6, .75, 0), ('warte1', '137_23', 31.0, 37.6, .85, 0), ('warte2', '137_23', 18.0, 22.4, .75, 1), ('warte3', '137_28', 18.5, 22.7, .7, 0), ('idle1', '140_06', 2.6, 8.0, .8, 0), ('idle2', '140_06', 13.9, 18.4, .75, 0), ('alt1', '137_32', .4, 11.5, .9, 0), ('alt2', '137_32', 19.2, 30.6, .9, 0), ('steh', '77_02', .3, 7.6, .8, 0), ('steh2', '82_08', .3, 7.0, .8, 0), ('tel', '80_25', .3, 9.0, .9, 0),
                              ('rede_a', '18_08', 3.0, 13.8, 1., 0), ('rede_b', '19_08', 3.0, 13.8, 1., 0), ('streit_a', '18_10', 2.0, 7.0, 1., 0), ('streit_b', '19_10', 2.0, 7.0, 1., 0)):
        Y = ruhig(cmu(f, (a, b)), f, a, b, s, bool(sp)); C['s_' + n] = (Y, dict(fps=FPS))
    os.makedirs(CA, exist_ok=True); np.savez_compressed(CA + '/bewegung.npz', kopf=json.dumps({n: k for n, (_, k) in C.items()}), **{n: Y.astype('f4') for n, (Y, _) in C.items()}); return C


def laden():
    if not os.path.exists(CA + '/bewegung.npz'): rechnen()
    z = np.load(CA + '/bewegung.npz'); k = json.loads(str(z['kopf'])); return {n: (z[n].astype(float), k[n]) for n in k}


# ---------------------------------------------------------------- Wer bewegt sich wie: Gang = (Beine: 0 Darsteller 1 bis 1 Darsteller 2, Schrittlaenge, Arme und Oberkoerper aus, Anteil des ganz alten Gangs), Lauf, drei Arten zu stehen (- davor = gespiegelt)
GROSS = ('handwerker', 'latzhose', 'dicker', 'stepp', 'jeans', 'cargo')                                # wer Bus, Lkw und Transporter faehrt (leute.gd fahrer())
WER = dict(
    parka=((0.2, 0.96, 'm1', 0), 'lauf2', ('steh', 'bus3', '-warte1')), jeans=((0.55, 1.0, 'c35', 0), 'lauf1', ('steh2', '-bus1', 'warte1')), pulli=((0.9, 0.97, 'm2', 0), 'lauf1', ('-steh', 'bus3', 'warte3')), opa=((0.0, 0.84, 'm1', 0.16), 'lauf2', ('-steh2', 'warte3', 'bus3')),
    latzhose=((0.35, 0.97, 'n137', 0), 'lauf2', ('warte3', 'steh', '-bus3')), anzug=((0.6, 0.98, 'c7', 0), 'lauf1', ('steh2', '-warte1', 'bus3')), shirt=((0.7, 1.0, 'c8', 0), 'lauf1', ('-steh', 'warte1', '-bus1')), studentin=((0.1, 0.97, 'n137', 0), 'lauf2', ('-steh2', 'warte1', 'bus3')),
    buero=((0.0, 0.94, 'c35', 0), 'lauf2', ('steh', '-warte1', 'steh2')), oma=((0.0, 0.82, 'n137', 0.16), 'lauf2', ('steh2', '-bus3', 'steh')), laeuferin=((0.6, 1.0, 'c8', 0), 'lauf1', ('-steh', 'warte3', 'steh2')), kundin=((0.15, 0.95, 'lang', 0), 'lauf2', ('steh', 'warte1', '-bus3')),
    handwerker=((0.8, 0.95, 'm1', 0), 'lauf2', ('-warte3', 'steh2', 'bus1')), stepp=((0.45, 0.96, 'c7', 0), 'lauf2', ('-steh2', 'bus3', 'warte1')), cargo=((0.3, 1.0, 'lang', 0), 'lauf1', ('steh', '-bus1', 'warte1')), bomber=((1.0, 0.95, 'm2', 0), 'lauf1', ('steh2', 'warte1', '-steh')),
    wanderin=((0.5, 0.97, 'c7', 0), 'lauf2', ('-steh', 'steh2', 'warte3')), mutter=((0.25, 0.97, 'c35', 0), 'lauf2', ('steh2', '-warte1', '-steh')), dicker=((0.1, 0.92, 'm2', 0), 'lauf1', ('bus1', '-steh2', 'steh')))
_q = lambda Y, k: Rot.from_quat(Y[:, k])


def _kurz(a, b): return Rot.align_vectors([gd.ein(b)], [gd.ein(a)])[0]


class Leib:
    """Knochen einer Person. rechne(Y) -> R (Name -> Rot), p (Name -> Orte) in der Welt; drehen und IK darauf"""
    def __init__(s, KN, ELT, J, Jt, sohle, breite):
        s.KN, s.ELT, s.sohle, s.breite = KN, ELT, sohle, breite; s.J = {k: J[i] for i, k in enumerate(KN)}; s.Jt = {k: Jt[i] for i, k in enumerate(KN)}; j = s.J; rh = gd.rh
        s.bein = np.linalg.norm(j['calf_l'] - j['thigh_l']) + np.linalg.norm(j['foot_l'] - j['calf_l']); s.sc = s.bein / gd.BEIN; s.hm = (j['thigh_l'] + j['thigh_r']) / 2; s.C = {}
        for t in 'lr':
            for a, b in (('upperarm_', 'lowerarm_'), ('lowerarm_', 'hand_')): s.C[a + t] = _kurz(j[b + t] - j[a + t], rh[b + t] - rh[a + t])
            s.C['hand_' + t] = s.C['lowerarm_' + t]
    def kind(s, R, p, c, v): p[c] = p[v] + R[v].apply(s.J[c] - s.J[v])
    def rechne(s, Y, ab=0., kopf=0., weit=0.):
        """ab = Arme abspreizen (rad), kopf = Kopf senken, weit = Fuesse je Seite weiter aussen (m)"""
        n = len(Y); R, p, j, rh = {}, {}, s.J, gd.rh; be = R['pelvis'] = _q(Y, 1); hm = Y[:, 0, :3] * s.sc; hm[:, 1] = j['foot_l'][1] + s.sohle + (Y[:, 0, 1] - rh['foot_l'][1] - gd.SO) * s.sc; p['pelvis'] = hm - be.apply(s.hm - j['pelvis']); w = _q(Y, 2)
        for a, b in (('spine_01', 'pelvis'), ('spine_02', 'spine_01'), ('spine_03', 'spine_02')): s.kind(R, p, a, b); R[a] = R[b] * w
        nick = Rot.from_euler('x', -kopf / 2); s.kind(R, p, 'neck_01', 'spine_03'); R['neck_01'] = R['spine_03'] * _q(Y, 3) * nick; s.kind(R, p, 'head', 'neck_01'); R['head'] = R['neck_01'] * _q(Y, 4) * nick
        for i, t in enumerate('lr'):
            f = (-1, 1)[i]; s.kind(R, p, 'clavicle_' + t, 'spine_03'); R['clavicle_' + t] = R['spine_03'] * _q(Y, 5 + i); s.kind(R, p, 'upperarm_' + t, 'clavicle_' + t); spr = R['spine_03'] * Rot.from_euler('z', f * (ab[i][0] if isinstance(ab, tuple) else ab)) * R['spine_03'].inv(); ob = spr * R['clavicle_' + t] * _q(Y, 7 + i); un = (R['spine_03'] * Rot.from_euler('z', f * (ab[i][1] if isinstance(ab, tuple) else 0.)) * R['spine_03'].inv()) * ob * _q(Y, 9 + i); ha = un * _q(Y, 11 + i)
            R['upperarm_' + t] = ob * s.C['upperarm_' + t]; s.kind(R, p, 'lowerarm_' + t, 'upperarm_' + t); R['lowerarm_' + t] = un * s.C['lowerarm_' + t]; s.kind(R, p, 'hand_' + t, 'lowerarm_' + t); R['hand_' + t] = ha * s.C['hand_' + t]
            F = R['foot_' + t] = _q(Y, 15 + i); b = Y[:, 13 + i, :3] * [s.sc, 1, s.sc]; b[:, 0] += f * weit; b[:, 1] += j['ball_' + t][1] + s.sohle; p['foot_' + t] = b - F.apply(j['ball_' + t] - j['foot_' + t]); R['ball_' + t] = F * Rot.from_euler('x', Y[:, 13 + i, 3][:, None])
            s.beinsetzen(R, p, t, Y[:, 17 + i, :3])
        return R, p
    def beinsetzen(s, R, p, t, pol):
        j = s.J; s.kind(R, p, 'thigh_' + t, 'pelvis'); A, Z = p['thigh_' + t], p['foot_' + t]; l1 = np.linalg.norm(j['calf_' + t] - j['thigh_' + t]); l2 = np.linalg.norm(j['foot_' + t] - j['calf_' + t]); d = Z - A; D = np.linalg.norm(d, axis=1); d = gd.ein(d); D = np.clip(D, .15, (l1 + l2) * .9995)
        ca = np.clip((l1 ** 2 + D ** 2 - l2 ** 2) / (2 * l1 * D), -1, 1); pp = gd.ein(pol - d * (pol * d).sum(1, keepdims=True)); K = A + (d * ca[:, None] + pp * np.sqrt(1 - ca ** 2)[:, None]) * l1; Z2 = A + d * D[:, None]; n = np.cross(d, pp); x = np.array([1., 0, 0])
        for k, a, b, v in (('thigh_', 'thigh_', 'calf_', K - A), ('calf_', 'calf_', 'foot_', Z2 - K)): F0 = gd.rahmen(j[b + t] - j[a + t], x); R[k + t] = Rot.from_matrix(gd.rahmen(v, n) @ F0.T)
        p['calf_' + t] = K; p['foot_' + t] = Z2; p['ball_' + t] = Z2 + R['foot_' + t].apply(j['ball_' + t] - j['foot_' + t])
    def arm(s, R, p, t, ziel, hand, pol, k=None):
        """Handgelenk ans Ziel, Hand mit der Drehung hand (Rot), Ellbogen Richtung pol; k = Anteil je Bild (0 = wie aufgenommen)"""
        j = s.J; A = p['upperarm_' + t]; l1 = np.linalg.norm(j['lowerarm_' + t] - j['upperarm_' + t]); l2 = np.linalg.norm(j['hand_' + t] - j['lowerarm_' + t]); d = ziel - A; D = np.clip(np.linalg.norm(d, axis=1), abs(l1 - l2) + .02, (l1 + l2) * .995); d = gd.ein(d); ca = np.clip((l1 ** 2 + D ** 2 - l2 ** 2) / (2 * l1 * D), -1, 1)
        pp = gd.ein(pol - d * (pol * d).sum(1, keepdims=True)); K = A + (d * ca[:, None] + pp * np.sqrt(1 - ca ** 2)[:, None]) * l1; Z = A + d * D[:, None]; n = np.cross(d, pp); n0 = gd.ein(np.cross(j['hand_' + t] - j['upperarm_' + t], j['lowerarm_' + t] - j['upperarm_' + t])); neu = {}
        for a, b, v in (('upperarm_', 'lowerarm_', K - A), ('lowerarm_', 'hand_', Z - K)): neu[a] = Rot.from_matrix(gd.rahmen(v, n) @ gd.rahmen(j[b + t] - j[a + t], n0).T)
        ach = gd.ein(j['hand_' + t] - j['lowerarm_' + t]); q = (neu['lowerarm_'].inv() * hand).as_quat(); q[q[:, 3] < 0] *= -1; dr = 2 * np.arctan2(q[:, :3] @ ach, q[:, 3]); dr = (dr + np.pi) % (2 * np.pi) - np.pi; neu['lowerarm_'] = neu['lowerarm_'] * Rot.from_rotvec(ach[None] * (dr * .6)[:, None]); neu['hand_'] = hand
        k = np.ones(len(A)) if k is None else k
        for a in neu: r = R[a + t]; R[a + t] = r * Rot.from_rotvec((r.inv() * neu[a]).as_rotvec() * k[:, None])
        s.kind(R, p, 'lowerarm_' + t, 'upperarm_' + t); s.kind(R, p, 'hand_' + t, 'lowerarm_' + t)
    def griff(s, d, n):
        """Drehung der rechten Hand: Finger nach d, Handflaeche nach n (Welt, je Bild). Das Handy liegt bei passanten.py an derselben Stelle"""
        a = s.J['hand_r'] - s.J['lowerarm_r']; a = gd.ein(a); x = gd.ein(np.cross(a, [0, 0, 1.])); z = np.cross(x, a); s.greif = a * .105 - z * .035; return Rot.from_matrix(gd.rahmen(d, np.cross(d, n)) @ gd.rahmen(a, np.cross(a, -z)).T)
    def matrizen(s, R, p, geraet=0.):
        n = len(p['pelvis']); B = np.zeros((n, len(s.KN), 3, 4))
        for i, k in enumerate(s.KN):
            q = 'hand_r' if k == 'geraet' else k; M = R[q].as_matrix(); J = s.J[q]
            if k == 'geraet': J = s.J['geraet']; o = p[q] + R[q].apply(J - s.J[q]); M = M * geraet
            else: o = p[q]
            B[:, i, :, :3] = M; B[:, i, :, 3] = o - (M @ J)
        return B
    def spreizen(s, R, p, ran=.13, haengt=.30):
        """Je Arm zwei Winkel: Oberarm so weit vom Koerper, dass der Aermel neben der Jacke liegt (hoechstens ran naeher als aufgenommen), Unterarm haengt von dort senkrecht nach unten (hoechstens haengt nach innen),
        bis die Hand knapp neben Hose oder Jacke ist. Sonst stehen alle da wie mit Rasierklingen unter den Achseln"""
        zwei = []
        for t, f in (('l', -1), ('r', 1)):
            def fehlt(o, c): o = R['pelvis'].inv().apply(o - p['pelvis']) + s.J['pelvis']; soll = s.breite(o[:, 1], o[:, 2]) + c; return np.where(soll > c + .01, soll - f * o[:, 0], -.10)
            A, E, H = (p[k + t] for k in ('upperarm_', 'lowerarm_', 'hand_')); F = H + (H - E) * .30; hoe = lambda a, b: np.maximum(a[:, 1] - b[:, 1], .12)
            ob = min(max(float(np.percentile(fehlt(E, .026) / hoe(A, E), 92)), -ran), .30); wo = max(float(np.percentile((fehlt(x, .030) - ob * hoe(A, x)) / hoe(E, x), 92)) for x in (H, F))
            if wo > .06: ob = min(ob + (wo - .06) * .5, .30); wo = .06
            zwei.append((ob, max(wo, -haengt)))
        return tuple(zwei)


def hueft_hoch(Y):
    """Gang: Becken so hoch, dass das tragende Bein in der Mitte des Schrittes fast gestreckt ist (sonst geht er in den Knien)"""
    m = np.full(len(Y), 9.)
    for i, t in enumerate('lr'): d = gd.huefte(Y, i) - gd.knoechel(Y, i); hor = np.linalg.norm(d[:, [0, 2]], axis=1); m = np.minimum(m, np.sqrt(np.maximum((gd.BEIN * .994) ** 2 - hor ** 2, .01)) - d[:, 1])
    F = np.fft.rfft(m); F[5:] = 0; g = np.fft.irfft(F, len(m)); Y = Y.copy(); Y[:, 0, 1] += np.clip(np.percentile(m, 8) + .62 * (g - g.min()), 0, .05); return gd.reichweite(Y)


def gangart(Q, bw, kurz, oben, alt):
    """Beine aus den zwei besten Aufnahmen gemischt und in der Laenge angepasst, Oberkoerper und Arme aus einer anderen: jeder geht anders"""
    M, k = mische(Q['g_m1'], Q['g_m2'], bw); U = Q['g_' + oben][0]; M = M.copy(); v = lambda X: (_q(X, 1) * _q(X, 2) * _q(X, 2) * _q(X, 2)).apply([0, 1., 0]).mean(0); a = v(M); M[:, 2:13] = U[:, 2:13]; b = v(M); M = gd.haltung(M, float(np.arctan2(-b[2], b[1]) - np.arctan2(-a[2], a[1]))); k = dict(k)
    if kurz != 1: M[:, 13:15, 2] = M[:, 13:15, 2].mean() + (M[:, 13:15, 2] - M[:, 13:15, 2].mean()) * kurz; k['weg'] *= kurz; k['v'] *= kurz; M = gd.reichweite(gd.boden(M, k['stand'], k['weg']))
    return mische((M, k), Q['g_alt'], alt) if alt else (M, k)


def aufrecht(Y, L, grad=5.):
    """Standbilder: Knie so gestreckt wie bei der Aufnahme (die Umrechnung laesst sie zu krumm), Oberkoerper etwas aufrechter"""
    Y = Y.copy(); hoch = []
    for i, t in enumerate('lr'): d = gd.huefte(Y, i) - gd.knoechel(Y, i); hor = np.linalg.norm(d[:, [0, 2]], axis=1); hoch.append(np.sqrt(np.maximum((gd.BEIN * .9985) ** 2 - hor ** 2, .01)) - d[:, 1])
    m = np.minimum(*hoch); Y[:, 0, 1] += au.glatt(m, 6, 'wrap') * .93; Y = gd.haltung(Y, np.radians(grad)); return Y


def fuer(name, KN, ELT, J, Jt, sohle, breite):
    """-> Matrizen (Bilder x Knochen x 3 x 4), Angaben je Clip. Alle Schleifen haben am Ende das erste Bild noch einmal"""
    Q = laden(); L = Leib(KN, ELT, J, Jt, sohle, breite); (bw, kurz, oben, alt), lauf, st = WER[name]; out, info, z = [], {}, 0; dick = .012 if name == 'dicker' else 0.
    def dazu(n, R, p, geraet=0., weg=0., fps=0., rund=1):
        nonlocal z
        B = L.matrizen(R, p, geraet); B = np.concatenate([B, B[:1]]) if rund else B; out.append(B); info[n] = dict(z=z, n=len(B) - 1, rund=rund, weg=round(float(weg), 3), **(dict(fps=fps) if fps else {})); z += len(B)
    def auf(Y, n): t = np.arange(n) / n * len(Y); return gd.norm(gd.hol(np.concatenate([Y, Y[:3]]), t))
    M = gangart(Q, bw, kurz, oben, alt)
    for n, (Y, k), nn in (('gehen', M, NG), ('rennen', Q['g_' + lauf], 32)):
        Y = auf(gd.gleich(Y.copy()), nn); Y = hueft_hoch(Y) if n == 'gehen' else Y; R, p = L.rechne(Y, weit=dick); ab = L.spreizen(R, p, .05, .10); R, p = L.rechne(Y, ab, weit=dick); dazu(n, R, p, weg=k['weg'] * L.sc); info[n]['v'] = round(min(float(k['v']) * L.sc, 1.6 if n == 'gehen' else 3.4), 2)
    neig = 5. if not alt else -4.
    def stand(n, grad=neig):
        Y = Q['s_' + n.lstrip('-')][0].copy(); Y = gd.gleich(gd.spiegel(Y)) if n[0] == '-' else Y
        if 'warte' in n: Y = gd.daempfe(Y, gd.norm(np.median(gd.gleich(Y.copy()), 0)[None])[0], .75)
        return aufrecht(Y, L, grad)
    def nick(Y): v = (_q(Y, 1) * _q(Y, 2) * _q(Y, 2) * _q(Y, 2) * _q(Y, 3) * _q(Y, 4)).apply([0, 0, -1.]); return float(np.clip(np.arcsin(v[:, 1]).mean() + .06, -.12, .5))      # im Mittel ganz leicht nach unten schauen
    def ruhe(Y, k=0., frei=False): k += nick(Y); R, p = L.rechne(Y, kopf=k, weit=dick); ab = L.spreizen(R, p, *((0., 0.) if frei else ())); return L.rechne(Y, ab, k, dick), ab
    for n, s in zip(('stehen', 'stehen2', 'stehen3'), st): (R, p), ab = ruhe(stand(s)); dazu(n, R, p, fps=FPS); print(' ', n, s, 'Arme', [[round(math.degrees(x)) for x in a] for a in ab])
    # Handy: tippen (Geraet eine Unterarmlaenge vor der Brust, Blick darauf) und telefonieren (am rechten Ohr)
    auge = (L.J['head'] * 0 + [0, L.Jt['head'][1] - (L.Jt['head'][1] - L.J['head'][1]) * .55, L.J['head'][2] - .085]); w = lambda n: np.linspace(0, 2 * np.pi, n, endpoint=False)[:, None]
    for n, s in (('handy', 'steh2' if st[0].lstrip('-') != 'steh2' else 'steh'), ('telefon', st[0])):
        Y = stand(s); (R, p), ab = ruhe(Y, .52 if n == 'handy' else 0.); N = len(Y); a = w(N); o = R['spine_03']; k = R['head']; au_ = p['head'] + k.apply(auge - L.J['head'])
        if n == 'handy':
            c = p['spine_03'] + o.apply(np.array([.035, .02, -.335]) * L.sc + [0, L.J['neck_01'][1] - L.J['spine_03'][1] - .16, 0]) + np.c_[.004 * np.sin(a), .005 * np.sin(2 * a), 0 * a]; nn = gd.ein(au_ - c); d = np.tile([-.18, .62, -.76], (N, 1)); d = gd.ein(d - nn * (d * nn).sum(1, keepdims=True)); H = L.griff(d, nn); L.arm(R, p, 'r', c - H.apply(L.greif), H, o.apply(np.tile([.55, -1., .15], (N, 1))))
        else:
            ohr = p['head'] + k.apply(auge - L.J['head'] + [.088, -.030, .085]); d = k.apply(np.tile([.06, .80, .52], (N, 1))); H = L.griff(gd.ein(d), k.apply(np.tile([-1., .05, -.12], (N, 1)))); L.arm(R, p, 'r', ohr - H.apply(L.greif), H, o.apply(np.tile([.75, -.75, -.35], (N, 1))))
        dazu(n, R, p, 1., fps=FPS)
    # Unterhaltung: beide Seiten derselben Aufnahme (gleiches Bild = gleicher Augenblick), Gesten etwas kleiner
    for n, s, a in (('reden', 'rede_a', .56), ('zuhoeren', 'rede_b', .30)):
        Y = stand(s, neig); mi = gd.norm(np.median(gd.gleich((Y if n == 'reden' else stand(st[0], neig)).copy()), 0)[None])[0]          # wer zuhoert, laesst die Arme fast haengen
        Z = Y.copy(); Z = gd.daempfe(Z, mi, a); Y[:, 5:13] = Z[:, 5:13]; (R, p), ab = ruhe(Y, 0., n == 'reden'); dazu(n, R, p, fps=FPS)
    Y = stand('rede_b', 2.)[45:105]; Y = gd.rund(Y, 10); (R, p), ab = ruhe(Y, 0., True); dazu('schimpfen', R, p, fps=FPS * 1.25)
    # Auf der Bank: Oberkoerper aus den Aufnahmen, Becken auf Kniehoehe, Fuesse vorn, freie Haende auf den Oberschenkeln
    for n, s, k in (('sitzen', st[0], 0.), ('sitzen_handy', st[0], .50), ('sitzen_reden', 'rede_a', 0.)):
        Y = stand(s, 1.); Y[:, 1] = (_q(Y, 1) * Rot.from_euler('x', .10)).as_quat(); kn = (L.J['calf_l'][1] + L.sohle); N = len(Y); Y[:, 0, 0] *= .4; Y[:, 0, 0] -= Y[:, 0, 0].mean() * .6
        ziel = kn + .045; Y[:, 0, 1] = gd.rh['foot_l'][1] + gd.SO + (ziel - L.J['foot_l'][1] - L.sohle) / L.sc; Y[:, 0, 2] = .12 / L.sc + .3 * (Y[:, 0, 2] - Y[:, 0, 2].mean()); l1 = np.linalg.norm(L.J['calf_l'] - L.J['thigh_l'])
        for i, t in enumerate('lr'): f = (-1, 1)[i]; Y[:, 13 + i, :3] = [f * .135, 0, (.12 - l1 + (.02, -.10)[i]) / L.sc - .10]; Y[:, 13 + i, 3] = 0; Y[:, 15 + i] = Rot.from_euler('y', -f * .16).as_quat(); Y[:, 17 + i] = [f * .16, .5, -1, 0]
        k += nick(Y); R, p = L.rechne(Y, 0., k); o = R['spine_03']; a = w(N)
        for i, t in enumerate('lr'):
            f = (-1, 1)[i]
            if n == 'sitzen_reden' and t == 'r' or n == 'sitzen_reden' and t == 'l': continue
            if n == 'sitzen_handy' and t == 'r':
                au_ = p['head'] + R['head'].apply(auge - L.J['head']); c = p['spine_03'] + o.apply(np.array([.03, -.04, -.33]) * L.sc) + np.c_[.004 * np.sin(a), .005 * np.sin(2 * a), 0 * a]; nn = gd.ein(au_ - c); d = np.tile([-.18, .55, -.80], (N, 1)); d = gd.ein(d - nn * (d * nn).sum(1, keepdims=True)); H = L.griff(d, nn); L.arm(R, p, 'r', c - H.apply(L.greif), H, o.apply(np.tile([.55, -1., .15], (N, 1)))); continue
            ob = p['thigh_' + t] * .42 + p['calf_' + t] * .58; d = gd.ein(p['calf_' + t] - p['thigh_' + t]) + [-f * .28, 0, 0]; d = gd.ein(d - np.array([0, 1., 0]) * .10); j = L.J; a0 = gd.ein(j['hand_' + t] - j['lowerarm_' + t]); x = gd.ein(np.cross(a0, [0, 0, 1.])); zz = np.cross(x, a0); H = Rot.from_matrix(gd.rahmen(d, np.cross(d, np.tile([0, -1., 0], (N, 1)))) @ gd.rahmen(a0, np.cross(a0, -zz)).T)
            L.arm(R, p, t, ob + [f * .012, .118, .0] - d * .03, H, np.tile([f * .55, -.5, .6], (N, 1)))
        dazu(n, R, p, 1. if n == 'sitzen_handy' else 0., fps=FPS * .8)
    # Im Auto: 'fahren' = Bild 0 bis 32 ist der Lenkradwinkel von -75 bis +75 Grad (+ = rechts), Haende bei Viertel vor drei am Kranz; 'mitfahren' = Haende im Schoss.
    # info['rad'] = Mitte des Lenkrads im Raum der Figur (Kranz 18,5 cm, um 24 Grad geneigt), damit fahrzeug.gd sie passend zum Wagen hinsetzt
    def quer(t, d, n): j = L.J; a0 = gd.ein(j['hand_' + t] - j['lowerarm_' + t]); x = gd.ein(np.cross(a0, [0, 0, 1.])); zz = np.cross(x, a0); return Rot.from_matrix(gd.rahmen(d, np.cross(d, n)) @ gd.rahmen(a0, np.cross(a0, -zz)).T)
    # 'fahren_gross': Bus, Lkw, Transporter, Traktor (flacheres, groesseres Lenkrad), nur fuer die Leute in Arbeitskleidung
    for n, N, nei, kr in (('fahren', 33, 24, .185), ('mitfahren', 1, 24, .185)) + ((('fahren_gross', 33, 52, .222),) if name in GROSS else ()):
        Y = np.repeat(stand(st[0], 0.)[:1], N, 0); Y = np.concatenate([gd.gleich(Y.copy())]); hoch = .30 * L.sc; Y[:, 1] = Rot.from_euler('x', np.full((N, 1), .36)).as_quat(); Y[:, 2] = Rot.from_euler('x', np.full((N, 1), -.045)).as_quat(); Y[:, 3] = Rot.from_euler('x', np.full((N, 1), -.12)).as_quat(); Y[:, 4] = Rot.from_euler('x', np.full((N, 1), -.10)).as_quat()
        Y[:, 0, 0] = 0; Y[:, 0, 2] = 0; Y[:, 0, 1] = gd.rh['foot_l'][1] + gd.SO + (hoch - L.J['foot_l'][1]) / L.sc; vor = .90 * L.bein / L.sc
        for i, t in enumerate('lr'): f = (-1, 1)[i]; Y[:, 13 + i, :3] = [f * (.10 if n == 'mitfahren' else .12), .06, -vor - .06]; Y[:, 13 + i, 3] = 0; Y[:, 15 + i] = (Rot.from_euler('y', -f * .12) * Rot.from_euler('x', .75)).as_quat(); Y[:, 17 + i] = [f * .22, 1., -.25, 0]
        R, p = L.rechne(Y); a_ = np.array([0, math.sin(math.radians(nei)), math.cos(math.radians(nei))]); o_ = np.array([0, a_[2], -a_[1]]); hm = (p['thigh_l'][0] + p['thigh_r'][0]) / 2; C = hm + (np.array([0, .335, -.445]) if nei == 24 else np.array([0, .290, -.470])) * L.sc; w_ = -np.radians(np.linspace(-75, 75, N))
        for i, t in enumerate('lr'):
            f = (-1, 1)[i]
            if n != 'mitfahren':
                ph = w_ + (math.radians(12) if f > 0 else math.pi - math.radians(12)); rad = np.cos(ph)[:, None] * [1., 0, 0] + np.sin(ph)[:, None] * o_[None]; tan = f * (-np.sin(ph)[:, None] * [1., 0, 0] + np.cos(ph)[:, None] * o_[None]); d = gd.ein(-a_[None] * .62 + tan * .60 - rad * .12); H = quer(t, d, gd.ein(-rad * .9 - a_[None] * .25)); L.arm(R, p, t, C + rad * (kr + .030) - d * .088 + a_ * .012, H, np.tile([f * .55, -1., .10], (N, 1)))
            else:
                ob = p['thigh_' + t] * .5 + p['calf_' + t] * .5; d = gd.ein(gd.ein(p['calf_' + t] - p['thigh_' + t]) + [-f * .55, 0, 0]); L.arm(R, p, t, ob + [f * .0, .115, .0] - d * .05, quer(t, d, np.tile([0, -1., 0], (N, 1))), np.tile([f * .7, -.6, .4], (N, 1)))
        dazu(n, R, p, rund=0); info[n]['rad'] = [round(float(x), 3) for x in C]; info[n]['n'] = max(N - 1, 1) if N > 1 else 0
    return np.concatenate(out), info


if __name__ == '__main__':
    C = rechnen(); print({n: (len(Y), {a: round(float(b), 2) for a, b in k.items()}) for n, (Y, k) in C.items()})
    if len(sys.argv) > 1: au.male(sys.argv[1], [(n, Y) for n, (Y, _) in C.items() if not sys.argv[2:] or any(n.startswith(x) for x in sys.argv[2:])])
