#!/usr/bin/env python3
"""AUFSTEHEN AUS ECHTEN AUFNAHMEN: vom Ruecken, vom Bauch (liest scripts/bike/zufuss_gang.gd nach einem Sturz)
   python3 -I tools/aufsteh_daten.py <ordner mit 140_09.bvh 139_16.bvh 140_03.bvh>  [bild.png]     ->  game/assets/models/figuren/aufstehen.bin
Aufnahmen: CMU Graphics Lab Motion Capture Database, http://mocap.cs.cmu.edu (frei verwendbar, auch in Spielen), BVH-Fassung von B. Hahne. "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217."
Dieselben 19 Kanaele wie gang.bin (Umrechnung in gang_daten.py). Bild 0 jeder CMU-Datei ist die T-Haltung: daraus kommen die Grundstellungen.
Ort: am Ende stehen die Fuesse links und rechts von 0, Blick -z. Der Kopf 'start' sagt, wo das Becken am Anfang liegt und wohin (Gier) der Oberkoerper zeigt.
"""
import sys, os, json, struct, functools
import numpy as np
from scipy.spatial.transform import Rotation as Rot
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gang_daten as gd
gd.bvh = functools.partial(gd.bvh, mass=.056444); rh = gd.rh; SO = gd.SO; ein = gd.ein; yaw = gd.yaw; K = gd.K; QU = gd.QU
S2 = (('Left', 'l'), ('Right', 'r'))


class Cmu(gd.Mann):
    """T-Haltung aus Bild 0, Sohlen aus dem Stand am Ende der Aufnahme"""
    def __init__(s, ordner, datei, steht):
        s.nr = 140; s.o = ordner; ix, R, P, fps = gd.bvh(ordner + datei); s.ix = ix; x = P[0, ix['RightUpLeg']] - P[0, ix['LeftUpLeg']]; s.stand_yaw = -np.arctan2(-x[2], x[0]); s.d0 = yaw(s.stand_yaw)
        s.R0 = {n: s.d0 * Rot.from_quat(R[0, i]) for n, i in ix.items() if not n.endswith('_ende')}; s.P0 = {n: s.d0.apply(P[0, i]) for n, i in ix.items()}
        m = slice(int(steht[0] * fps), int(steht[1] * fps)); yt = np.mean([np.percentile(P[m, ix[a + 'ToeBase'], 1], 20) for a, _ in S2]); h = yt - np.mean([s.P0[a + 'ToeBase'][1] for a, _ in S2])
        for n in s.P0: s.P0[n] = s.P0[n] + [0, h, 0]
        s.bein = np.linalg.norm(s.P0['LeftLeg'] - s.P0['LeftUpLeg']) + np.linalg.norm(s.P0['LeftFoot'] - s.P0['LeftLeg']); s.f = gd.BEIN / s.bein; s.fussgier = {}
        for S, _ in S2: e = s.P0[S + 'ToeBase'] - s.P0[S + 'Foot']; s.fussgier[S] = np.arctan2(-e[0], -e[2])
        s.achse = {}
        for S, _ in S2:
            for A, B, C in ((S + 'Arm', S + 'ForeArm', S + 'Hand'), (S + 'UpLeg', S + 'Leg', S + 'Foot')):
                for J in (A, B):
                    a, b, c = P[1:, ix[A]], P[1:, ix[B]], P[1:, ix[C]]; d = ein(c - a); k = b - a; k = k - d * (k * d).sum(1, keepdims=True); n = np.cross(d, k); l = Rot.from_quat(R[1:, ix[J]]).inv().apply(n); s.achse[J] = ein(l[np.linalg.norm(k, axis=1) > .07].sum(0))
        s.flach = {'l': Rot.identity(), 'r': Rot.identity()}; X, fps = s.rechne(datei, gier=0.0)
        for i, t in enumerate('lr'): q = Rot.from_quat(X[m, 15 + i]).mean(); vo = q.apply([0, 0, -1.0]); s.flach[t] = q.inv() * yaw(np.arctan2(-vo[0], -vo[2])); print('Sohle', t, 'berichtigt um', np.degrees(s.flach[t].as_rotvec()).round(1))


# ---------------------------------------------------------------- Vorwaertsrechnung, um zu sehen, was den Boden beruehrt
def fk(Y):
    n = len(Y); q = lambda k: Rot.from_quat(Y[:, k]); P = {}; R = {}; be = q(1); hm = Y[:, 0, :3]; P['pelvis'] = hm - be.apply(gd.HIP0 - rh['pelvis']); R['pelvis'] = be
    def kind(c, v, l): P[c] = P[v] + R[v].apply(rh[c] - rh[v]); R[c] = R[v] * l
    kind('spine_01', 'pelvis', q(2)); kind('spine_02', 'spine_01', q(2)); kind('spine_03', 'spine_02', q(2)); kind('neck_01', 'spine_03', q(3)); kind('head', 'neck_01', q(4))
    for i, t in enumerate('lr'):
        kind('clavicle_' + t, 'spine_03', q(5 + i)); kind('upperarm_' + t, 'clavicle_' + t, q(7 + i)); kind('lowerarm_' + t, 'upperarm_' + t, q(9 + i)); kind('hand_' + t, 'lowerarm_' + t, q(11 + i)); kind('middle_01_' + t, 'hand_' + t, Rot.identity(n))
        A = P['thigh_' + t] = P['pelvis'] + be.apply(rh['thigh_' + t] - rh['pelvis']); F = P['foot_' + t] = gd.knoechel(Y, i); P['ball_' + t] = Y[:, 13 + i, :3] + gd.ZEH(t); l1 = np.linalg.norm(rh['calf_' + t] - rh['thigh_' + t]); l2 = np.linalg.norm(rh['foot_' + t] - rh['calf_' + t]); d = F - A; D = np.linalg.norm(d, axis=1); D = np.clip(D, .05, (l1 + l2) * .999); d = ein(d)
        ca = np.clip((l1 ** 2 + D ** 2 - l2 ** 2) / (2 * l1 * D), -1, 1); pol = Y[:, 17 + i, :3]; pp = ein(pol - d * (pol * d).sum(1, keepdims=True)); P['calf_' + t] = A + (d * ca[:, None] + pp * np.sqrt(1 - ca ** 2)[:, None]) * l1; P['foot_' + t] = A + d * D[:, None]
    P['kopf'] = P['head'] + R['head'].apply(np.array([0, .05, -.02])); return P


DICK = {'pelvis': .105, 'spine_02': .105, 'spine_03': .115, 'neck_01': .06, 'kopf': .13, 'upperarm_l': .055, 'upperarm_r': .055, 'lowerarm_l': .040, 'lowerarm_r': .040, 'hand_l': .030, 'hand_r': .030, 'middle_01_l': .018, 'middle_01_r': .018, 'calf_l': .055, 'calf_r': .055, 'thigh_l': .085, 'thigh_r': .085, 'foot_l': .045, 'foot_r': .045, 'ball_l': .027, 'ball_r': .027}


def glatt(v, s, art='edge'): n = int(s * 3); w = np.exp(-.5 * (np.arange(-n, n + 1) / s) ** 2); return np.convolve(np.pad(v, n, art), w / w.sum(), 'valid')


def auf_den_boden(Y, liegt):
    """Nichts steckt im Boden: ganzer Koerper so weit hoch wie noetig (weich), solange er liegt auch nicht darueber schweben. Fuesse nie unter 0"""
    for _ in range(3):
        for i in (0, 1): t = np.minimum(Y[:, 13 + i, 1], gd.ferse(Y, i)[:, 1]); Y[:, 13 + i, 1] += np.maximum(0, -t)
        P = fk(Y); rumpf = np.min([P[k][:, 1] - DICK[k] for k in ('pelvis', 'spine_02', 'spine_03', 'kopf', 'thigh_l', 'thigh_r', 'calf_l', 'calf_r', 'lowerarm_l', 'lowerarm_r', 'hand_l', 'hand_r')], 0)
        zu = np.maximum(0, -rumpf); n = 5; g = np.pad(zu, n, 'edge'); mx = np.array([g[k:k + 2 * n + 1].max() for k in range(len(zu))]); h = glatt(mx, 2.5)
        h = np.where(liegt, np.maximum(h, 0) - glatt(np.maximum(0, rumpf - .004) * liegt, 2.5), h); h = glatt(h, 1.5); Y[:, 0, 1] += h
    print('   tiefster Punkt', min((P[k][:, 1] - DICK[k]).min() for k in DICK).round(3)); return Y


def aufnahme(ordner, datei, t0, t1, schnell, steht, spiegeln=False):
    m = Cmu(ordner, datei, steht); X, fps = m.rechne(datei, gier=0.0); X = gd.gleich(X); w = int(.04 * fps)
    for k in range(len(K)):
        for c in range(4): X[:, k, c] = glatt(X[:, k, c], w)                    # Zittern der Aufnahme
    X = gd.norm(X); d = (t1 - t0) / schnell; t = t0 + np.arange(0, d, 1 / 30) * schnell; Y = gd.norm(gd.hol(X, t * fps))
    if spiegeln: Y = gd.spiegel(Y)
    Y = gd.zur_mitte(Y, slice(-4, None)); P = fk(Y); liegt = np.clip((.30 - P['pelvis'][:, 1]) / .06, 0, 1); Y = auf_den_boden(Y, liegt); Y = gd.reichweite(Y, False); P = fk(Y); v = P['spine_03'][0] - P['pelvis'][0]
    s = dict(x=round(float(P['pelvis'][0, 0]), 3), z=round(float(P['pelvis'][0, 2]), 3), gier=round(float(np.arctan2(-v[0], -v[2])), 3)); print(f'   {datei}: {len(Y)} Bilder, {len(Y) / 30:.2f} s, Becken {P["pelvis"][:, 1].min():.2f} bis {P["pelvis"][-1, 1]:.2f}, Start {s}'); return Y, s


def male(datei, clips):
    from PIL import Image, ImageDraw
    seg = [('pelvis', 'spine_02'), ('spine_02', 'neck_01'), ('neck_01', 'kopf')] + [(a + t, b + t) for t in ('_l', '_r') for a, b in (('clavicle', 'upperarm'), ('upperarm', 'lowerarm'), ('lowerarm', 'hand'), ('hand', 'middle_01'), ('thigh', 'calf'), ('calf', 'foot'), ('foot', 'ball'))]; Z = 12; W = 170; H = 190; im = Image.new('RGB', (Z * W, 2 * H * len(clips)), 'white'); d = ImageDraw.Draw(im)
    for k, (n, Y) in enumerate(clips):
        P = fk(Y)
        for i in range(Z):
            t = int(i * (len(Y) - 1) / (Z - 1)); o = P['pelvis'][t]
            for row, ax in ((0, 2), (1, 0)):
                sg = -1 if ax == 2 else 1; q = lambda b: (i * W + W / 2 + (P[b][t, ax] - o[ax]) * sg * 85, (k * 2 + row + 1) * H - 15 - P[b][t, 1] * 85); d.line([(i * W, (k * 2 + row + 1) * H - 15), (i * W + W, (k * 2 + row + 1) * H - 15)], fill='#bbb')
                for a, b in seg: d.line([q(a), q(b)], fill='#c33' if a.endswith('_r') else '#36c' if a.endswith('_l') else '#333', width=max(3, int(DICK.get(a, .05) * 100)))
            d.text((i * W + 4, k * 2 * H + 3), f'{n} {t / 30:.2f}s', fill='black')
    im.save(datei)


def main():
    o = sys.argv[1].rstrip('/') + '/'; C = []; D = []; bil = []
    for n, f, a, b, s, st in (('auf_ruecken', '140_09.bvh', .95, 5.0, 1.45, (5.6, 6.7)), ('auf_bauch', '139_16.bvh', 1.15, 3.95, 1.25, (4.2, 5.0)), ('auf_seite', '140_03.bvh', 1.35, 6.25, 1.6, (7.6, 8.4))):
        Y, start = aufnahme(o, f, a, b, s, st); C.append(dict(name=n, ab=sum(len(x) for x in D), n=len(Y), fps=30.0, start=start)); D.append(gd.gleich(Y).astype(np.float32)); bil.append((n, Y))
    kopf = json.dumps(dict(quelle='CMU Graphics Lab Motion Capture Database, http://mocap.cs.cmu.edu', kanaele=K, clips=C)).encode(); kopf += b' ' * (-len(kopf) % 4); ziel = gd.FIG + 'aufstehen.bin'
    with open(ziel + '.neu', 'wb') as f: f.write(b'GANG' + struct.pack('<I', len(kopf)) + kopf); [f.write(x.tobytes()) for x in D]
    os.replace(ziel + '.neu', ziel); print(ziel, os.path.getsize(ziel))
    if len(sys.argv) > 2: male(sys.argv[2], bil)


if __name__ == '__main__': main()
