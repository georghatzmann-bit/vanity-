#!/usr/bin/env python3
"""GEHEN UND LAUFEN AUS ECHTEN AUFNAHMEN: rechnet Bewegungsaufnahmen (BVH) auf das Skelett unserer Figur um.
   python3 -I tools/gang_daten.py <ordner mit Male1_*.bvh und Male2_*.bvh>      ->  game/assets/models/figuren/gang.bin (liest scripts/bike/zufuss_gang.gd)
Aufnahmen: Open Motion Project, ACCAD / The Ohio State University, https://accad.osu.edu, CC BY 3.0 (Male 1 und Male 2, BVH). Umgerechnet, gemittelt und geglaettet.
Fuss (Kanal 13/14): der Punkt unter dem Ballengelenk, y = 0 heisst Zehen liegen flach auf; beim Aufsetzen mit der Ferse ist er etwas hoeher.
Ablauf: Gelenke der Aufnahme -> Abweichung von der ruhigen Standhaltung (Becken, Wirbel, Kopf, Fuss, Hand) bzw. Knochenrichtung + Beugeachse (Arme, Beine) -> dieselbe Abweichung an unserer Figur.
Schleifen: alle Doppelschritte der Aufnahme nach dem Aufsetzen der Fuesse uebereinandergelegt (links = 0, rechts = .5), gemittelt, dazu das Spiegelbild (kein Hinken), Fuesse auf den Boden gezogen.
Datei: 'GANG' u32 Laenge, JSON (Kopf), dann float32 je Bild KANAELE x 4. Achsen wie im Spiel: x rechts, y hoch, vorn = -z.
"""
import sys, os, json, struct
import numpy as np
from scipy.spatial.transform import Rotation as Rot
HIER = os.path.dirname(os.path.abspath(__file__)); FIG = os.path.join(HIER, '../game/assets/models/figuren/')
N = 64                                        # Bilder je Doppelschritt
K = ['becken_ort', 'becken', 'wirbel', 'hals', 'kopf', 'schl_l', 'schl_r', 'ober_l', 'ober_r', 'unter_l', 'unter_r', 'hand_l', 'hand_r', 'fuss_l', 'fuss_r', 'fdreh_l', 'fdreh_r', 'knie_l', 'knie_r']
QU = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 15, 16]                     # Kanaele, die Drehungen sind
PAAR = [(5, 6), (7, 8), (9, 10), (11, 12), (13, 14), (15, 16), (17, 18)]  # links/rechts


def bvh(f, mass=.01):
    t = open(f, errors='replace').read().split('MOTION'); nm = []; par = []; off = []; ch = []; st = []; last = -1
    for z in t[0].splitlines():
        w = z.split()
        if not w: continue
        if w[0] in ('ROOT', 'JOINT', 'End'):
            nm.append(w[1] if w[0] != 'End' else nm[st[-1]] + '_ende'); par.append(st[-1] if st else -1); off.append(None); ch.append([]); last = len(nm) - 1
        elif w[0] == '{': st.append(last)
        elif w[0] == '}': st.pop()
        elif w[0] == 'OFFSET': off[st[-1]] = [float(x) for x in w[1:4]]
        elif w[0] == 'CHANNELS': ch[st[-1]] = w[2:]
    m = [x for x in t[1].split('\n') if x.strip()]; fps = 1.0 / float(m[1].split(':')[1]); D = np.array([[float(x) for x in z.split()] for z in m[2:]])
    T = len(D); n = len(nm); off = np.array(off) * mass; R = np.zeros((T, n, 4)); P = np.zeros((T, n, 3)); k = 0
    for i in range(n):
        tr = np.tile(off[i], (T, 1)); q = Rot.identity(T); ax = ''; an = []
        for c in ch[i]:
            v = D[:, k]; k += 1
            if c.endswith('position'): tr[:, 'XYZ'.index(c[0])] = v * mass
            else: ax += c[0]; an.append(v)
        if ax: q = Rot.from_euler(ax, np.stack(an, 1), degrees=True)
        if par[i] < 0: R[:, i] = q.as_quat(); P[:, i] = tr
        else: p = Rot.from_quat(R[:, par[i]]); R[:, i] = (p * q).as_quat(); P[:, i] = P[:, par[i]] + p.apply(tr)
    return {a: i for i, a in enumerate(nm)}, R, P, fps


def figur():
    b = open(FIG + 'fahrer.glb', 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; j = json.loads(b[20:20 + n]); o = 28 + n; sk = j['skins'][0]; a = j['accessors'][sk['inverseBindMatrices']]; v = j['bufferViews'][a['bufferView']]
    M = np.frombuffer(b, np.float32, a['count'] * 16, o + v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, 4, 4).transpose(0, 2, 1)
    return {j['nodes'][i]['name']: np.linalg.inv(M[k])[:3, 3] for k, i in enumerate(sk['joints'])}


rh = figur(); SO = json.load(open(FIG + 'fahrer.json')).get('sohle', .027)
HIP0 = (rh['thigh_l'] + rh['thigh_r']) / 2; BEIN = np.linalg.norm(rh['calf_l'] - rh['thigh_l']) + np.linalg.norm(rh['foot_l'] - rh['calf_l'])
ein = lambda v: v / np.linalg.norm(v, axis=-1, keepdims=True)
yaw = lambda a: Rot.from_euler('y', a)


def rahmen(x, n):
    x = ein(x); y = ein(np.cross(n, x)); return np.stack([x, y, np.cross(x, y)], -1)


def ruhe_n(a, b, c):
    d = ein(rh[c] - rh[a]); k = rh[b] - rh[a]; return ein(np.cross(d, k - d * (k @ d)))


class Mann:
    """Ein Darsteller: Standhaltung und Beugeachsen aus seinen Aufnahmen"""
    def __init__(s, ordner, nr, stand, arme):
        s.nr = nr; s.o = ordner; ix, R, P, fps = bvh(ordner + stand); s.ix = ix; v = np.linalg.norm(np.diff(P[:, ix['Hips']], axis=0), axis=1) * fps; w = int(fps * .7)
        a = min(range(0, len(v) - w), key=lambda i: v[i:i + w].max()); m = slice(a, a + w); x = (P[m, ix['RightUpLeg']] - P[m, ix['LeftUpLeg']]).mean(0); s.stand_yaw = -np.arctan2(-x[2], x[0])      # dreht die Standhaltung so, dass er nach -z schaut
        s.d0 = yaw(s.stand_yaw); q = lambda n: s.d0 * Rot.from_quat(R[m, ix[n]]).mean(); s.R0 = {n: q(n) for n in ix if not n.endswith('_ende')}; p = lambda n: s.d0.apply(P[m, ix[n]].mean(0)); s.P0 = {n: p(n) for n in ix}
        s.bein = np.linalg.norm(s.P0['LeftLeg'] - s.P0['LeftUpLeg']) + np.linalg.norm(s.P0['LeftFoot'] - s.P0['LeftLeg']); s.f = BEIN / s.bein; s.fussgier = {}
        for S in ('Left', 'Right'): e = s.P0[S + 'ToeBase'] - s.P0[S + 'Foot']; s.fussgier[S] = np.arctan2(-e[0], -e[2])
        s.boden = min(s.P0['LeftToeBase'][1], s.P0['RightToeBase'][1]); s.achse = {}
        L = [bvh(ordner + f) for f in arme]
        for S in ('Left', 'Right'):
            for g, (A, B, C) in {'Arm': (S + 'Arm', S + 'ForeArm', S + 'Hand'), 'Leg': (S + 'UpLeg', S + 'Leg', S + 'Foot')}.items():
                for J in (A, B):
                    su = np.zeros(3)
                    for ix, R, P, _ in L:
                        a, b, c = P[:, ix[A]], P[:, ix[B]], P[:, ix[C]]; d = ein(c - a); k = b - a; k = k - d * (k * d).sum(1, keepdims=True); n = np.cross(d, k); l = Rot.from_quat(R[:, ix[J]]).inv().apply(n); su += l[np.linalg.norm(k, axis=1) > .07].sum(0)
                    s.achse[J] = ein(su)
        # Fuss: in der Mitte des Standes liegt die Sohle flach auf. Das ist genauer als die Standaufnahme
        s.flach = {'l': Rot.identity(), 'r': Rot.identity()}; X, fps = s.rechne(arme[0]); z = X[:, 0, 2]; v = abs(z[-1] - z[0]) / len(z) * fps
        for i, t in enumerate('lr'):
            vb = np.linalg.norm(np.gradient(X[:, 13 + i, :3], axis=0), axis=1) * fps; vh = np.linalg.norm(np.gradient(ferse(X, i), axis=0), axis=1) * fps; am = np.maximum(vb, vh) < .12 * v; q = Rot.from_quat(X[am, 15 + i]).mean(); vo = q.apply([0, 0, -1.0]); g = yaw(np.arctan2(-vo[0], -vo[2])); s.flach[t] = q.inv() * g; print(f'Darsteller {s.nr} Fuss {t}: {am.sum()} Bilder flach, berichtigt um', np.degrees(s.flach[t].as_rotvec()).round(1))

    def rechne(s, datei, d=None, gier=None):
        """-> dict Kanal -> (T, 4), Weltort des Beckens, fps. Blick nach -z"""
        ix, R, P, fps = bvh(s.o + datei); T = len(P); h = P[:, ix['Hips']]
        if gier is None:
            e = h[-1] - h[0] if d is None else d; g = -np.arctan2(e[0], -e[2]) if False else np.arctan2(e[0], -e[2])
        else: g = gier
        D = yaw(g); P = D.apply(P.reshape(-1, 3)).reshape(P.shape); W = {n: D * Rot.from_quat(R[:, i]) for n, i in ix.items() if not n.endswith('_ende')}; O = lambda n: P[:, ix[n]]
        A = {n: W[n] * s.R0[n].inv() for n in ('Hips', 'Spine1', 'Neck', 'Head', 'LeftShoulder', 'RightShoulder')}; aus = {}
        def setz(n, v, w=None): x = np.zeros((T, 4)); x[:, :v.shape[1]] = v; aus[n] = x
        be, br, ko = A['Hips'], A['Spine1'], A['Head']
        hip = (O('LeftUpLeg') + O('RightUpLeg')) / 2; hip0 = (s.P0['LeftUpLeg'] + s.P0['RightUpLeg']) / 2; ort = hip * s.f; ort[:, 1] = HIP0[1] + .005 + (hip[:, 1] - hip0[1]) * s.f
        setz('becken_ort', ort); setz('becken', be.as_quat()); rel = be.inv() * br; dr = Rot.from_rotvec(rel.as_rotvec() / 3); setz('wirbel', dr.as_quat())
        hr = br.inv() * ko; ha = Rot.from_rotvec(hr.as_rotvec() * .42); setz('hals', ha.as_quat()); setz('kopf', (ha.inv() * hr).as_quat())
        for S, t in (('Left', 'l'), ('Right', 'r')):
            sc = Rot.from_rotvec((br.inv() * A[S + 'Shoulder']).as_rotvec() * .7); setz('schl_' + t, sc.as_quat()); vor = br * sc
            def glied(J, K1, a, b, c, erst):
                n = W[J].apply(s.achse[J]); F = rahmen(O(K1) - O(J), n); F0 = rahmen(rh[b] - rh[a] if erst else rh[c] - rh[b], ruhe_n(a, b, c)); return Rot.from_matrix(F @ F0.T)
            ob = glied(S + 'Arm', S + 'ForeArm', 'upperarm_' + t, 'lowerarm_' + t, 'hand_' + t, True); un = glied(S + 'ForeArm', S + 'Hand', 'upperarm_' + t, 'lowerarm_' + t, 'hand_' + t, False)
            # Hand: im Stand haengt sie mit dem Daumen nach vorn, Handflaeche zum Bein. Von dort dieselbe Drehung wie in der Aufnahme
            la = ein(rh['middle_01_' + t] - rh['hand_' + t]); qu = rh['pinky_01_' + t] - rh['index_01_' + t]; qu = ein(qu - la * (qu @ la)); H0 = np.stack([la, qu, np.cross(la, qu)], -1); sg = -1 if t == 'l' else 1
            u0 = ein(s.P0[S + 'Hand'] - s.P0[S + 'ForeArm']); z = ein(np.array([-sg * .32, 0, .95])); z = ein(z - u0 * (z @ u0)); Hs = np.stack([u0, z, np.cross(u0, z)], -1); ruhe = Rot.from_matrix(Hs @ H0.T)
            hd = W[S + 'Hand'] * s.R0[S + 'Hand'].inv() * ruhe; rl = un.inv() * hd; ach = ein(rh['hand_' + t] - rh['lowerarm_' + t]); q = rl.as_quat(); q[q[:, 3] < 0] *= -1; drall = 2 * np.arctan2(q[:, :3] @ ach, q[:, 3]); drall = np.clip((drall + np.pi) % (2 * np.pi) - np.pi, -1.9, 1.9)
            un = un * Rot.from_rotvec(ach[None] * (drall * .55)[:, None]); rest = un.inv() * hd; rv = rest.as_rotvec(); l = np.linalg.norm(rv, axis=1, keepdims=True); rv = rv * np.minimum(1, .55 / np.maximum(l, 1e-6))
            setz('ober_' + t, (vor.inv() * ob).as_quat()); setz('unter_' + t, (ob.inv() * un).as_quat()); setz('hand_' + t, Rot.from_rotvec(rv).as_quat())
            # Fuss
            fr = W[S + 'Foot'] * s.R0[S + 'Foot'].inv() * yaw(s.fussgier[S]) * s.flach[t]; fo = O(S + 'Foot') * s.f; fo[:, 1] = rh['foot_' + t][1] + SO + (O(S + 'Foot')[:, 1] - s.P0[S + 'Foot'][1]) * s.f
            setz('fuss_' + t, fo + fr.apply(rh['ball_' + t] - rh['foot_' + t]) - ZEH(t)); setz('fdreh_' + t, fr.as_quat())
            a, b, c = O(S + 'UpLeg'), O(S + 'Leg'), O(S + 'Foot'); d_ = ein(c - a); n = W[S + 'UpLeg'].apply(s.achse[S + 'UpLeg']); setz('knie_' + t, ein(np.cross(n, d_)))      # n = d x q  ->  q = n x d
        return np.stack([aus[k] for k in K], 1), fps


def gleich(X):
    """Vorzeichen der Quaternionen laengs der Zeit angleichen"""
    for k in QU:
        for i in range(1, len(X)):
            if (X[i, k] * X[i - 1, k]).sum() < 0: X[i, k] *= -1
        if X[:, k, 3].mean() < 0: X[:, k] *= -1
    return X


def norm(X):
    for k in QU: X[..., k, :] = ein(X[..., k, :])
    for k in (17, 18): X[..., k, :3] = ein(X[..., k, :3])
    return X


def spiegel(X):
    Y = X.copy()
    for a, b in PAAR: Y[:, a] = X[:, b]; Y[:, b] = X[:, a]
    for k in range(len(K)):
        if k in QU: Y[:, k, 1] *= -1; Y[:, k, 2] *= -1
        else: Y[:, k, 0] *= -1
    return Y


ZEH = lambda t: np.array([0, rh['ball_' + t][1] + SO, 0.])                   # Ballengelenk ueber dem Boden, wenn die Zehen flach liegen
FERSE = lambda t: np.array([rh['foot_' + t][0], -SO, rh['foot_' + t][2] + .062]) - rh['ball_' + t]      # hinterste Stelle der Sohle, vom Ballengelenk aus


def ferse(X, i): t = 'lr'[i]; return X[:, 13 + i, :3] + ZEH(t) + Rot.from_quat(X[:, 15 + i]).apply(FERSE(t))


def hol(X, t):
    a = np.clip(np.floor(t).astype(int), 0, len(X) - 2); f = np.clip(t - a, 0, 1)[:, None, None]; m = lambda i: X[np.clip(i, 0, len(X) - 1)]
    p0, p1, p2, p3 = m(a - 1), m(a), m(a + 1), m(a + 2); return .5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3)


def aufsetzen(X, fps, v):
    """Zeitpunkte (Bilder) des Aufsetzens und Abhebens je Fuss"""
    E = []
    for i in (0, 1):
        b = X[:, 13 + i, :3]; h = ferse(X, i); f = lambda p: np.gradient(p, axis=0) * fps
        tief = np.minimum(b[:, 1], h[:, 1]); boden = np.percentile(tief, 8); wer = np.where((b[:, 1] < h[:, 1])[:, None], f(b), f(h)); am = (tief < boden + .085) & (np.abs(wer[:, 2]) < .30 * v); am = np.convolve(am, np.ones(3) / 3, 'same') > .5
        d = np.diff(am.astype(int)); auf = np.where(d > 0)[0] + 1; ab = np.where(d < 0)[0] + 1; E.append((auf.astype(float), ab.astype(float)))
    return E


def schleife(m, datei, neigen=0.0, hoeher=0.0, sym=1.0, harm=11):
    X, fps = m.rechne(datei); X = gleich(X); z = X[:, 0, 2]; v = abs(np.polyfit(np.arange(len(z)) / fps, z, 1)[0]); E = aufsetzen(X, fps, v)
    l, r = E[0][0], E[1][0]; ev = sorted([(t, 0) for t in l] + [(t, 1) for t in r]); g = [ev[0]]
    for e in ev[1:]:
        if e[1] != g[-1][1] and e[0] - g[-1][0] > .15 * fps: g.append(e)
    print(f'{datei}: {v:.2f} m/s  Aufsetzen', [('LR'[s], round(t / fps, 2)) for t, s in g])
    st = []
    for i in (0, 1):
        for t in E[i][0]:
            u = [x for x in E[i][1] if x > t]; n = [x for x, s in g if s == i and x > t + 3]
            if u and n and u[0] < n[0]: st.append((u[0] - t) / (n[0] - t))
    st = float(np.median(st)); Z = []; L = []
    for a in range(len(g) - 2):
        (t0, s0), (t1, _), (t2, _) = g[a:a + 3]; p = np.arange(N) / N; t = np.where(p < .5, t0 + (t1 - t0) * p * 2, t1 + (t2 - t1) * (p - .5) * 2); Y = hol(X, t); e = hol(X, np.array([t0, t2]))
        weg = e[1, 0, [0, 2]] - e[0, 0, [0, 2]]; s_ = np.linalg.norm(weg); dreh = yaw(np.arctan2(weg[0], -weg[1])); ruck = e[1] - e[0]; L.append((s_, (t2 - t0) / fps))
        mitte = e[0, 0, [0, 2]][None] + weg[None] * p[:, None]
        for k in range(len(K)):
            if k in (0, 13, 14): Y[:, k, 0] -= mitte[:, 0]; Y[:, k, 2] -= mitte[:, 1]; ruck[k, [0, 2]] = 0
            Y[:, k] -= ruck[k] * (p[:, None] - .5)
        for k in (0, 13, 14, 17, 18): Y[:, k, :3] = dreh.apply(Y[:, k, :3])
        for k in (1, 15, 16): Y[:, k] = (dreh * Rot.from_quat(Y[:, k])).as_quat()
        q = Y[:, 0, [0, 2]].mean(0)
        for k in (0, 13, 14): Y[:, k, 0] -= q[0]; Y[:, k, 2] -= q[1]
        if s0 == 1: Y = np.roll(Y, -N // 2, 0)
        Z.append(Y)
    for k in QU:
        for Y in Z:
            f = np.sign((Y[:, k] * Z[0][:, k]).sum(-1, keepdims=True)); f[f == 0] = 1; Y[:, k] *= f
    M = norm(np.mean(Z, 0)); S = np.roll(spiegel(M), N // 2, 0)
    for k in QU: f = np.sign((S[:, k] * M[:, k]).sum(-1, keepdims=True)); S[:, k] *= f
    M = norm(M * (1 - sym * .5) + S * sym * .5); F = np.fft.rfft(M, axis=0); w = np.ones(len(F)); w[harm:] = 0; w[harm - 3:harm] = [.75, .5, .25]; M = norm(np.fft.irfft(F * w[:, None, None], N, axis=0))
    weg = float(np.mean([a for a, _ in L])); T = float(np.mean([b for _, b in L])); M = boden(M, st, weg); M = haltung(M, neigen); M[:, 0, 1] += hoeher; M = reichweite(M)
    print(f'   {len(Z)} Doppelschritte, Weg {weg:.2f} m, {T:.2f} s, {weg / T:.2f} m/s, am Boden {st:.2f}'); return M, dict(v=round(weg / T, 4), weg=round(weg, 4), stand=round(st, 4))


def boden(M, st, weg):
    """Stehender Fuss: genau auf dem Boden, laeuft genau so schnell nach hinten, wie der Koerper vorgeht. Freier Fuss: nie im Boden"""
    p = np.arange(N) / N
    for i in (0, 1):
        q = (p - .5 * i) % 1.0; am = q < st; b = M[:, 13 + i]; tief = np.minimum(b[:, 1], ferse(M, i)[:, 1]); o = np.argsort(q); qs = q[o]; ko = -tief[o]; sa = am[o]
        k0, k1 = ko[sa][0], ko[sa][-1]; u = (qs - st) / (1 - st); weich = np.where(sa, ko, k1 + (k0 - k1) * (u * u * (3 - 2 * u))); y = b[o, 1] + weich; t2 = tief[o] + weich; luft = np.where(sa, 0, .014 * np.sin(np.pi * np.clip(u, 0, 1)) ** .7); y = y + np.maximum(0, luft - t2)
        z = b[o, 2]; x = b[o, 0]; zm = np.mean(z[sa] - weg * qs[sa]); xm = np.mean(x[sa]); soll = zm + weg * qs; dz = np.where(sa, soll - z, 0); dx = np.where(sa, xm - x, 0)
        for d in (dz, dx): a, e = d[sa][-1], d[sa][0]; d[~sa] = a + (e - a) * (u * u * (3 - 2 * u))[~sa]
        b[o, 1] = y; b[o, 2] = z + dz; b[o, 0] = x + dx
        # Zehen bleiben am Boden, waehrend die Ferse hochkommt
        fw = Rot.from_quat(M[:, 15 + i]).apply([0, 0, -1.0]); kipp = np.arcsin(np.clip(fw[:, 1], -1, 1)); b[:, 3] = np.clip(-kipp, 0, .95) * np.where(am, 1, 1 - np.clip((q - st) / (1 - st) / .35, 0, 1))
    return M


def haltung(M, neigen):
    """Oberkoerper um neigen (rad, + = aufrechter) aufrichten, Kopf bleibt, wo er war"""
    if neigen:
        q = Rot.from_quat(M[:, 2]) * Rot.from_euler('x', neigen / 3); M[:, 2] = q.as_quat(); h = Rot.from_euler('x', -neigen * .5); M[:, 3] = (h * Rot.from_quat(M[:, 3])).as_quat(); M[:, 4] = (h * Rot.from_quat(M[:, 4])).as_quat()
    return M


def huefte(M, i): t = 'lr'[i]; return M[:, 0, :3] + Rot.from_quat(M[:, 1]).apply(rh['thigh_' + t] - HIP0)
def knoechel(M, i): t = 'lr'[i]; return M[:, 13 + i, :3] + ZEH(t) - Rot.from_quat(M[:, 15 + i]).apply(rh['ball_' + t] - rh['foot_' + t])


def reichweite(M, kreis=True):
    """Beine duerfen nicht laenger sein, als sie sind: Becken so weit senken, weich"""
    for _ in range(4):
        zu = np.zeros(len(M))
        for i in (0, 1): d = huefte(M, i) - knoechel(M, i); r = BEIN * .994; hor = np.linalg.norm(d[:, [0, 2]], axis=1); zu = np.maximum(zu, d[:, 1] - np.sqrt(np.maximum(r * r - hor * hor, .01)))
        if zu.max() < 5e-4: break
        w = np.exp(-.5 * (np.arange(-9, 10) / 3.5) ** 2); w /= w.sum(); g = np.pad(zu, 9, 'wrap' if kreis else 'edge'); mx = np.array([g[k:k + 19].max() for k in range(len(zu))]); mx = np.convolve(np.pad(mx, 9, 'wrap' if kreis else 'edge'), w, 'valid'); M[:, 0, 1] -= np.maximum(mx, zu) if zu.max() < .02 else mx
    return M


def stueck(m, datei, t0, t1, fps_neu, gier=None, d=None):
    X, fps = m.rechne(datei, d=d, gier=gier); X = gleich(X); t = np.arange(t0, t1, 1 / fps_neu) * fps; return norm(hol(X, t))


def zur_mitte(Y, teil=None):
    """Ort: Mitte der Fuesse = 0, Blick -z"""
    s = Y if teil is None else Y[teil]; c = (s[:, 13, :3] + s[:, 14, :3]).mean(0) / 2; x = (s[:, 14, :3] - s[:, 13, :3]).mean(0); x = x + 2 * Rot.from_quat(s[:, 1]).apply([1, 0, 0]).mean(0); g = yaw(-np.arctan2(-x[2], x[0]))
    for k in (0, 13, 14): Y[:, k, [0, 2]] -= c[[0, 2]]
    for k in (0, 13, 14, 17, 18): Y[:, k, :3] = g.apply(Y[:, k, :3])
    for k in (1, 15, 16): Y[:, k] = (g * Rot.from_quat(Y[:, k])).as_quat()
    return Y


def daempfe(Y, mitte, a):
    """Ausschlag um die mittlere Haltung verkleinern"""
    for k in range(len(K)):
        q = mitte[k]
        if k in QU: s = np.sign((Y[:, k] * q).sum(-1, keepdims=True)); s[s == 0] = 1; Y[:, k] = ein(q + (Y[:, k] * s - q) * a)
        else: Y[:, k] = q + (Y[:, k] - q) * a
    return norm(Y)


def rund(Y, n):
    """Ende weich in den Anfang ueberblenden: n Bilder"""
    w = (np.arange(n) / n); w = (w * w * (3 - 2 * w))[:, None, None]; A = Y[:n].copy(); E = Y[-n:].copy()
    for k in QU: s = np.sign((A[:, k] * E[:, k]).sum(-1, keepdims=True)); s[s == 0] = 1; E[:, k] *= s
    Y = Y[:-n].copy(); Y[:n] = norm(E * (1 - w) + A * w); return Y


def symmetrisch(Y, a):
    S = spiegel(Y)
    for k in QU: s = np.sign((S[:, k] * Y[:, k]).sum(-1, keepdims=True)); s[s == 0] = 1; S[:, k] *= s
    return norm(Y * (1 - a * .5) + S * a * .5)


def steh_boden(Y):
    """Standaufnahme: Sohlen auf 0"""
    for i in (0, 1): Y[:, 13 + i, 1] -= np.minimum(Y[:, 13 + i, 1], ferse(Y, i)[:, 1]).mean()
    return Y


def main():
    o = sys.argv[1].rstrip('/') + '/'; a1 = 'accad1/Male1_' if os.path.isdir(o + 'accad1') else 'Male1_'; a2 = 'accad2/Male2_' if os.path.isdir(o + 'accad2') else 'Male2_'
    m1 = Mann(o, 1, a1 + 'A1_Stand.bvh', [a1 + 'B3_Walk.bvh', a1 + 'C03_Run.bvh']); m2 = Mann(o, 2, a2 + 'A1_Stand.bvh', [a2 + 'B3_Walk.bvh', a2 + 'C3_Run.bvh']); C = []; D = []
    def dazu(n, Y, **k): C.append(dict(name=n, ab=sum(len(x) for x in D), n=len(Y), **k)); D.append(Y.astype(np.float32))
    for n, m, f, ne, hh in (('gehen1', m1, a1 + 'B3_Walk.bvh', 0.0, .006), ('gehen2', m2, a2 + 'B3_Walk.bvh', .055, .012), ('laufen1', m2, a2 + 'C3_Run.bvh', .10, 0), ('laufen2', m1, a1 + 'C03_Run.bvh', .06, .01)):
        M, k = schleife(m, f, ne, hh); dazu(n, M, **k)
    # Stehen: Gewicht wandert von Bein zu Bein (Aufnahme "Sway", verkleinert und langsamer), dazu ab und zu umschauen
    Y = steh_boden(zur_mitte(gleich(stueck(m1, a1 + 'A2_Sway.bvh', .1, 9.2, 12, gier=m1.stand_yaw)))); mi = norm(symmetrisch(Y, 1.0).mean(0)[None])[0]; mi[13, 0], mi[14, 0] = -.118, .118; mi[13:15, 2] -= mi[0, 2]; Y[:, 0, 2] -= mi[0, 2]; Y[:, 0, 0] -= mi[0, 0]; mi[0, [0, 2]] = 0; mi[13:15, 3] = 0; mi[13:15, 1] -= [min(mi[13 + i, 1], ferse(mi[None], i)[0, 1]) for i in (0, 1)]; Y = daempfe(Y, mi, .42)
    for k in (13, 14, 15, 16): Y[:, k] = mi[k]
    Y = rund(Y, 14); Y[:, 0, 1] += .013; dazu('stehen', reichweite(Y), fps=7.0)
    U = steh_boden(zur_mitte(gleich(stueck(m1, a1 + 'A4_LookAround.bvh', .1, 5.6, 12, gier=m1.stand_yaw)))); U = daempfe(U, norm(U[:6].mean(0)[None])[0], .85)
    for k in (13, 14, 15, 16): U[:, k] = mi[k]
    U[:, 0, 0] += mi[0, 0] - U[0, 0, 0]; U[:, 0, 2] += mi[0, 2] - U[0, 0, 2]; U[:, 0, 1] += .013; dazu('umschauen', reichweite(U, False), fps=10.0)
    # Springen: Lauf, Absprung, Flug, Landung (Male 2). ab/auf = Zeit von Absprung und Aufsetzen im Stueck
    J, fps = m2.rechne(a2 + 'C19_RunToJumpToWalk.bvh'); e = J[int(1.05 * fps), 0] - J[int(.50 * fps), 0]; gi = np.arctan2(e[0], -e[2]); q0 = bvh(m2.o + a2 + 'C19_RunToJumpToWalk.bvh')[2][:, 0]; q0 = q0[-1] - q0[0]; J, fps = m2.rechne(a2 + 'C19_RunToJumpToWalk.bvh', gier=np.arctan2(q0[0], -q0[2]) + gi); J = gleich(J);          # nach vorn ist, wohin er FLIEGT
    t0, t1 = .36, 1.72; t = np.arange(t0, t1, 1 / 30) ; J = norm(hol(J, t * fps)); h = J[:, 0, :3].copy()
    tief = np.minimum.reduce([J[:, 13, 1], J[:, 14, 1], ferse(J, 0)[:, 1], ferse(J, 1)[:, 1]]); tief -= np.percentile(tief, 12); flug = np.where(tief > .055)[0]; flug = flug[:int(np.argmax(np.diff(flug) > 1)) + 1] if (np.diff(flug) > 1).any() else flug; print('Sprung: Flug', t[flug[0]], t[flug[-1]], 'Huefte', h[:, 1].round(2))
    ab, auf = float(t[flug[0]] - t0), float(t[flug[-1]] - t0 + 1 / 30)
    for k in (13, 14, 0): J[:, k, 0] -= h[:, 0]; J[:, k, 2] -= h[:, 2]              # Ort: unter der Huefte
    hoch = np.interp(t - t0, [ab - .03, ab], [0, 1]) * np.interp(t - t0, [auf, auf + .03], [1, 0]); boden_y = np.where(hoch > 0, 0, tief)
    # im Flug zaehlt die Hoehe ab der Huefte: die Figur hebt der Koerper im Spiel, nicht die Aufnahme
    flugkurve = np.interp(t - t0, [ab, auf], [0, 1]); ha, he = h[flug[0], 1], h[min(flug[-1] + 1, len(h) - 1), 1]; heb = np.where((t - t0 > ab) & (t - t0 < auf), 9.81 * .5 * (t - t0 - ab) * (auf - (t - t0)) + 0 * flugkurve, 0)
    for k in (0, 13, 14): J[:, k, 1] -= heb
    # seitliche Schieflage herausnehmen: Fuesse im Mittel unter der Huefte
    s = (J[:, 13, 0] + J[:, 14, 0]) / 2; w = np.exp(-.5 * (np.arange(-8, 9) / 3.5) ** 2); s = np.convolve(np.pad(s, 8, 'edge'), w / w.sum(), 'valid'); J[:, 13, 0] -= s; J[:, 14, 0] -= s; ro = Rot.from_quat(J[:, 1]) * Rot.from_rotvec(Rot.from_quat(J[:, 2]).as_rotvec() * 1.5); li = np.arcsin(np.clip(ro.apply([0, 1.0, 0])[:, 0], -1, 1)); li = np.convolve(np.pad(li, 8, 'edge'), w / w.sum(), 'valid')
    J[:, 1] = (Rot.from_rotvec(np.outer(li * .75, [0, 0, 1.0])) * Rot.from_quat(J[:, 1])).as_quat()
    dazu('sprung_lauf', J, fps=30.0, absprung=round(ab, 3), landung=round(auf, 3)); S = symmetrisch(J, 1.0); fl = np.clip(np.minimum((t - t0 - ab + .06) / .14, (auf + .02 - (t - t0)) / .14), 0, 1); fl = (fl * fl * (3 - 2 * fl))[:, None]
    # aus dem Stand zieht man die Beine nur halb an
    for i, tt in enumerate('lr'): ha = S[:, 0, :3] + np.array([rh['foot_' + tt][0] * .6, -(BEIN - .13) - rh['foot_' + tt][1] - SO + .03, -.02]); S[:, 13 + i, :3] = S[:, 13 + i, :3] * (1 - .58 * fl) + ha * .58 * fl; qa = Rot.from_quat(S[:, 15 + i]); zi = Rot.from_euler('x', -.55); S[:, 15 + i] = Rot.from_rotvec(qa.as_rotvec() * (1 - .6 * fl) + zi.as_rotvec() * .6 * fl).as_quat()
    # Fuesse unter dem Koerper: er springt auf der Stelle
    s = (S[:, 13, 2] + S[:, 14, 2]) / 2; s = np.convolve(np.pad(s, 8, 'edge'), w / w.sum(), 'valid') * .9 + .02; S[:, 13, 2] -= s; S[:, 14, 2] -= s; S = gleich(S)
    dazu('sprung_stand', S, fps=30.0, absprung=round(ab, 3), landung=round(auf, 3))
    ref = norm(np.mean([x.mean(0) for x in D[:4]], 0)[None].copy())[0]
    for x in D:                                                             # gleiche Vorzeichen ueber alle Stuecke: das Spiel darf sie einfach zusammenzaehlen
        for k in QU: x[(x[:, k] * ref[k]).sum(-1) < 0, k] *= -1
    kopf = json.dumps(dict(quelle='Open Motion Project, ACCAD / The Ohio State University, https://accad.osu.edu, CC BY 3.0', kanaele=K, clips=C)).encode(); kopf += b' ' * (-len(kopf) % 4); ziel = FIG + 'gang.bin'
    with open(ziel + '.neu', 'wb') as f: f.write(b'GANG' + struct.pack('<I', len(kopf)) + kopf); [f.write(x.tobytes()) for x in D]
    os.replace(ziel + '.neu', ziel); print(ziel, os.path.getsize(ziel)); return C, D


if __name__ == '__main__': main()
