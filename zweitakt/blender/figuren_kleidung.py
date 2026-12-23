"""Schnittmuster: Jacke, Hoodie-Kapuze, Jeans. Alle Masse in Metern."""
import numpy as np
from figuren_stoff import *

glatt = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

def ger(x): return 2 * int(round(x / 2))  # gerade Segmentzahl

def achse(pts):
    """Polylinie -> Funktion t in [0,1] -> (Punkt, Richtung)"""
    p = np.asarray(pts); l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]; L = l[-1]
    def f(t):
        q = np.stack([np.interp(t * L, l, p[:, k]) for k in range(3)], -1); e = .06
        a = np.stack([np.interp(np.clip(t * L - e, 0, L), l, p[:, k]) for k in range(3)], -1); b = np.stack([np.interp(np.clip(t * L + e, 0, L), l, p[:, k]) for k in range(3)], -1)
        d = b - a; return q, d / np.linalg.norm(d, axis=-1, keepdims=True)
    return f, L


def jacke(m, W=.56, lang=.64, A=.235, aermel=.545, cuff=.25, kragen=.045, h=.007, rib=None, zip=.86, ribh=.055, hals=.082, hv=.085, k=(0, 0, .5, 40.), kragen_k=None, saum=1.0, hoch=.0, taille=0.0):
    """Drop-Shoulder-Jacke. rib = Laengenfaktor der Strickbuendchen (None = keine)."""
    S_ = Stoff(); nz = m.bones["neck_01"]["head"][2]; hem = nz - lang + .03; slope = .05
    nA = ger(A / h) + 1; nv = ger((lang - slope) / h) + 1; jA = nv - nA; nN = ger(hals / h) + 1; nS = ger((W / 2 - hals) / h) + 1; nh = nN + nS - 1
    xs = np.r_[np.linspace(0, W / 2 - hals, nS), np.linspace(W / 2 - hals, W / 2, nN)[1:]]  # Abstand von der Seite
    jz = nv if zip >= 1 else ger(zip * nv) + 1
    def top(x, drop):
        a = np.clip(x / (W / 2 - hals), 0, 1); b = np.clip((x - (W / 2 - hals)) / hals, 0, 1)
        return (lang - slope) + slope * a - drop * (1 - np.sqrt(np.clip(1 - (b) ** 2.2, 0, 1)) if drop > .04 else b ** .8 * 0 + glatt(0, 1, b))
    ribf = None if rib is None else (lambda s, t: np.where(t * lang < ribh, rib + (1 - rib) * glatt(ribh * .85, ribh * 1.02, t * lang), 1.0))
    if rib is None and saum != 1: ribf = lambda s, t: saum + (1 - saum) * glatt(0, .1, t * lang)
    # Vorn links/rechts: s = 0 Seite .. 1 Mitte
    zent = lambda c: np.stack([c[:, 0] * .6, 0 * c[:, 0], c[:, 2]], 1)
    for nm, sg, drop, y in (("vl", -1, hv, .25), ("vr", 1, hv, .25), ("hl", -1, .018, -.21), ("hr", 1, .018, -.21)):
        f = lambda s, t, drop=drop: (np.interp(s, np.linspace(0, 1, nh), xs), t * top(np.interp(s, np.linspace(0, 1, nh), xs), drop))
        S_.teil(nm, nh, nv, f, lambda s, t, u, v, sg=sg, y=y: np.stack([sg * (W / 2 - u), np.full_like(u, y) - np.sign(y) * .06 * (np.abs(W / 2 - u) / (W / 2)) ** 2, hem + hoch + v], 1), rib=ribf, k=k, innen=zent)
    P = S_.P
    S_.naht(P["hl"][:, -1], P["hr"][:, -1]); S_.naht(P["vl"][:jz, -1], P["vr"][:jz, -1])
    for q in "lr":
        S_.naht(P["v" + q][:jA + 1, 0], P["h" + q][:jA + 1, 0]); S_.naht(P["v" + q][-1, :nS], P["h" + q][-1, :nS])
    # Aermel
    for q, sg in (("l", -1), ("r", 1)):
        sj, el, wr = (m.bones[b + q]["head"] for b in ("upperarm_", "lowerarm_", "hand_")); d0 = (el - sj) / np.linalg.norm(el - sj)
        st = sj + d0 * .05 + np.array([0, 0, hoch * .5]); ax, L = achse([st, el, wr + (wr - el) / np.linalg.norm(wr - el) * .015]); ns = 2 * nA - 1; nl = ger(aermel / h) + 1
        bw = lambda t: 2 * A + (cuff - 2 * A) * np.clip(t / .96, 0, 1) ** .85
        rf = None if rib is None else (lambda s, t: np.where((1 - t) * aermel < ribh, rib * .93 + (1 - rib * .93) * glatt(ribh * .85, ribh * 1.02, (1 - t) * aermel), 1.0))
        def ort(s, t, u, v, sg=sg, ax=ax):
            c, d = ax(t); f = np.array([0, 1., 0]); e1 = np.cross(d, np.broadcast_to(f, d.shape)); e1 *= np.sign(e1[:, 2:3]); e1 /= np.linalg.norm(e1, axis=1, keepdims=True); e2 = np.cross(e1, d); e2 *= np.sign(e2[:, 1:2]); r = bw(t)[:, None] / 2 / np.pi
            ph = (2 * np.pi * (s * .97 + .015))[:, None]; return c + r * (-np.cos(ph) * e1 + np.sin(ph) * e2)
        S_.teil("a" + q, ns, nl, lambda s, t: ((s - .5) * bw(t), t * aermel), ort, rib=rf, k=k, innen=lambda c, ax=ax: ax(np.clip(((c - st) @ d0) / L, 0, 1))[0])
        a = P["a" + q]; S_.naht(a[:, 0], a[:, -1]); S_.naht(a[0, :nA], P["v" + q][jA:, 0]); S_.naht(a[0, nA - 1:], P["h" + q][jA:, 0][::-1])
    # Kragen: laeuft vorn-links -> hinten -> vorn-rechts
    kante = np.r_[P["vl"][-1, nS - 1:][::-1], P["hl"][-1, nS:], P["hr"][-1, nS:-1][::-1], P["vr"][-1, nS - 1:]] if kragen else None
    if kragen:
        uv = np.concatenate(S_.uv); XX = np.concatenate(S_.x); seg = np.linalg.norm(np.diff(uv[kante], axis=0), axis=1); seg[seg > .03] = h; l = np.r_[0, np.cumsum(seg)]; nk = len(kante); nr = max(4, ger(kragen / h)) + 1
        # an der Schulternaht niedriger, sonst stehen die Seiten bis ans Ohr
        s1, s2 = l[len(P["vl"][-1, nS - 1:])] / l[-1], l[nk - len(P["vr"][-1, nS - 1:])] / l[-1]; hk = lambda s: 1 - .48 * np.exp(-((s - s1) / .12) ** 2) - .48 * np.exp(-((s - s2) / .12) ** 2)
        f = lambda s, t: (np.interp(s, np.linspace(0, 1, nk), l) - l[-1] / 2, t * kragen * hk(s))
        c = np.array([0, .02, 0])
        def ort(s, t, u, v):
            p = XX[kante][np.round(s * (nk - 1)).astype(int)]; a = 2 * np.pi * (u / l[-1] * .92 + .75); r = .075; return np.stack([c[0] + r * np.cos(a) * 1.0, c[1] - r * np.sin(a), np.full_like(u, nz + hoch) + v], 1)
        S_.teil("kr", nk, nr, f, ort, k=kragen_k or k, innen=lambda c_: np.stack([0 * c_[:, 0], 0 * c_[:, 0] + .02, c_[:, 2]], 1), rib=(lambda s, t: np.full_like(s, .9)) if rib else (lambda s, t: 1 - .05 * t))
        S_.naht(P["kr"][0], kante)
    S_.fertig(); S_.info = dict(aussen=(hem, nz), jz=jz, jA=jA, nS=nS, nh=nh, nv=nv, h=h, ribh=ribh if rib else 0, W=W, lang=lang, aermel=aermel, kante=kante); return S_


def koerperwolke(m, ohne=(), dick=0.0):
    V = m.V[:m.nb]; keep = np.ones(m.nb, bool)
    for b in ohne: keep &= m.W[:m.nb, m.bi[b]] < .5
    F = [f for f in m.bf if keep[f].all()]; P, N = wolke(V, F); return P + N * dick, N, F


def hose(m, bund=.86, huefte=1.04, schenkel=.65, knie=.46, saum=.38, stau=.035, h=.0075, k=(0, 0, .5, 30.), bundz=None, umschlag=0):
    S_ = Stoff(); V = m.V[:m.nb]; zc = m.bones["thigh_l"]["head"][2] - .105 * m.V[:m.nb, 2].max() / 1.8; zw = bundz or m.bones["spine_01"]["head"][2] - .012; zb = .045
    L = zw - zb + stau; vc = zc - zb + stau + .005; vk = m.bones["calf_l"]["head"][2] - zb + stau; nv = ger(L / h) + 1; jc = ger(vc / L * (nv - 1)); nu = ger(huefte / 4 / h) + 3
    kn = m.bones["calf_l"]["head"]; an = m.bones["foot_l"]["head"]; th = m.bones["thigh_l"]["head"]
    def breite(v, vorn):
        q = .47 if vorn else .53; ext = .04 if vorn else .085; hp = huefte / 2 * q; wa = bund / 2 * q; sc = hp + ext + (schenkel - huefte / 2 - .125) * q
        unten = np.interp(v, [0, vk, vc], [saum * q, knie * q, sc]); a = glatt(vk, vc, v); unten = np.where(v > vk, knie * q + (sc - knie * q) * a ** 1.0, unten)
        r = np.clip((v - vc) / .085, 0, 1); oben = hp + (sc - hp) * (1 - r) ** 2.2; b = glatt(vc + .10, L - .03, v); return np.where(v <= vc, unten, oben * (1 - b) + wa * b)
    legx = lambda z: np.interp(z, [0, an[2], kn[2], th[2]], [-an[0], -an[0], -kn[0], -th[0]])
    legy = lambda z: np.interp(z, [0, an[2], kn[2], th[2], th[2] + .1], [an[1], an[1], kn[1], th[1] + .01, .015])
    P = S_.P
    for q, sg in (("l", -1), ("r", 1)):
        for nm, vorn in (("v", True), ("h", False)):
            def ort(s, t, u, v, sg=sg, vorn=vorn):
                w = breite(v, vorn); z = zb - stau + v; z = np.where(z < zb, zb - .0 + 0 * z, z); a = glatt(vc - .12, vc, v); lx = legx(z); x1 = lx + w / 2 - u; x2 = w - u + .003; x = (1 - a) * x1 + a * x2
                y = legy(z) + (1 if vorn else -1) * (.10 + .05 * a); y = np.where(v < stau, y + (.004 if vorn else -.004), y); return np.stack([sg * x, y, zb - stau + v], 1)
            S_.teil(nm + q, nu, nv, lambda s, t, vorn=vorn: (s * breite(t * L, vorn), t * L), ort, k=k, innen=lambda c, sg=sg: np.stack([sg * np.where(c[:, 2] > zc, .0, legx(c[:, 2])), np.full(len(c), .02), c[:, 2]], 1),
                    rib=lambda s, t: 1 - .05 * glatt(L - .045, L - .02, t * L))
        S_.naht(P["v" + q][:, 0], P["h" + q][:, 0]); S_.naht(P["v" + q][:jc + 1, -1], P["h" + q][:jc + 1, -1])
    S_.naht(P["vl"][jc:, -1], P["vr"][jc:, -1]); S_.naht(P["hl"][jc:, -1], P["hr"][jc:, -1])
    S_.fertig(); S_.info = dict(jc=jc, nu=nu, nv=nv, h=h, L=L, vc=vc, vk=vk, zw=zw); return S_


def huelle(m, dick, n=160):
    """Rumpf mit Pulli darunter: Koerperform stark geglaettet und aufgepolstert – die Jacke soll weit und kantig fallen, nicht anliegen"""
    from scipy import sparse
    V, W = m.V[:m.nb].copy(), m.W[:m.nb]; F = np.array(m.bf); e = np.concatenate([F[:, [i, (i + 1) % 4]] for i in range(4)]); A = sparse.coo_matrix((np.ones(2 * len(e)), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (m.nb, m.nb)).tocsr(); A.data[:] = 1; L = sparse.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
    k = glatt(.55, .95, W[:, [m.bi[b] for b in ("pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r")]].sum(1)) * glatt(m.bones["neck_01"]["head"][2] + .01, m.bones["neck_01"]["head"][2] - .05, V[:, 2]) * glatt(m.bones["pelvis"]["head"][2] - .02, m.bones["pelvis"]["head"][2] + .06, V[:, 2])
    for _ in range(6): k = L @ k
    X = V.copy()
    for _ in range(n): X += (.6 * k)[:, None] * (L @ X - X)
    N = normalen(X, F); e = np.maximum(((V - X) * N).sum(1), 0) * (k > .02); M = (L > 0).astype(float)
    for _ in range(3): e = np.maximum(e, np.asarray(M.multiply(e[None, :]).max(1).todense()).ravel())   # aufweiten, damit nichts durchsticht
    for _ in range(45): e = .4 * e + .6 * (L @ e)
    return X + N * ((dick * k + e * np.minimum(1, k * 3)))[:, None]


def kapuze(m, weite=.50, basis=.34, hoch=.33, h=.0085, r0=.078, k=(0, 0, .6, 18.), steh=.03):
    """Kapuze, nach hinten abgelegt. Untere Kante liegt fest am Hals (Ring), obere Kante ist zur Naht zusammengelegt."""
    S_ = Stoff(); n0 = m.bones["neck_01"]["head"]; nu = 4 * int(weite / h / 4) + 1; nv = ger(hoch / h) + 1; P = S_.P
    def ort(s, t, u, v):
        ph = 2 * np.pi * (s * .64 + .18); w = glatt(.0, .55, t) * np.radians(125); R = .075; r = r0 + .035 * glatt(0, .5, t); fl = 1 - .45 * glatt(.5, 1, t)
        # Mittellinie: hoch, dann nach hinten umgelegt
        L = v; bog = np.minimum(L, R * w) ; cy = -R * (1 - np.cos(w)) * 1.25 - np.maximum(0, L - .16) * np.sin(w) * .6; cz = R * np.sin(w) + np.maximum(0, L - .16) * np.cos(w) * .9 + .25 * np.minimum(L, .06)
        ex = np.stack([np.ones_like(w), 0 * w, 0 * w], 1); ey = np.stack([0 * w, np.cos(w), np.sin(w)], 1)
        ring0 = np.stack([0 * w, np.full_like(w, .012), .035 - .075 * (.5 + .5 * np.cos(ph)) ], 1) * (1 - glatt(0, .35, t))[:, None]
        return n0 + [0, .0, .012 + steh] + np.stack([0 * w, cy, cz], 1) + ring0 + ex * (-np.sin(ph) * r)[:, None] + ey * (np.cos(ph) * r * fl)[:, None]
    # vorn schmal wie ein Schalkragen, hinten volle Kapuzentiefe
    hf = lambda s: .12 + .88 * glatt(.0, .24, np.minimum(s, 1 - s)); S_.teil("k", nu, nv, lambda s, t: ((s - .5) * (basis + (weite - basis) * glatt(0, .4, t)), t * hoch * hf(s)), ort, k=k, innen=lambda c: np.stack([0 * c[:, 0], np.full(len(c), .0), c[:, 2]], 1))
    g = P["k"]; i0 = int(.16 * nu); S_.naht(g[-1, i0:nu // 2], g[-1, nu // 2 + 1:nu - i0][::-1]); S_.fertig(); fest = g[:2].ravel(); S_.w[fest] = 0; S_.info = dict(fest=fest, nu=nu, nv=nv); return S_


# ---------------------------------------------------------------- Sitzhaltung
MASS = dict(sitz=[0, -.13, .79], hand=[.335, .335, 1.0], fuss=[.22, .02, .30], psitz=[0, -.45, .80], pfuss=[.22, -.34, .34])  # S51-Richtmasse (x ohne Vorzeichen)

def ruhe_normalen(m, p):
    p.restn = {}
    for q in "lr":
        a, b, c = (m.bones[k + q]["head"] for k in ("upperarm_", "lowerarm_", "hand_")); p.restn["upperarm_" + q] = np.cross(b - a, c - b) * -1 * -1
        a, b, c = (m.bones[k + q]["head"] for k in ("thigh_", "calf_", "foot_")); p.restn["thigh_" + q] = np.cross(c - a, (b - a) - ((b - a) @ (c - a)) / ((c - a) @ (c - a)) * (c - a))
        for k in ("upperarm_" + q,): 
            a, b, c = (m.bones[x + q]["head"] for x in ("upperarm_", "lowerarm_", "hand_")); p.restn[k] = np.cross(c - a, (b - a) - ((b - a) @ (c - a)) / ((c - a) @ (c - a)) * (c - a))
        for k in p.restn: p.restn[k] = p.restn[k] / np.linalg.norm(p.restn[k])

def sitzpose(m, wer):
    p = Pose(m); ruhe_normalen(m, p); X = np.array([1., 0, 0]); f = wer == "fahrer"
    sitz = np.array(MASS["sitz"] if f else MASS["psitz"]); hip = (m.bones["thigh_l"]["head"] + m.bones["thigh_r"]["head"]) / 2
    ziel = sitz + [0, .0, .095]; p.root = ziel - hip  # Hueftgelenk ueber der Sitzflaeche
    rx = lambda g: rot(X, np.radians(g))  # + = nach hinten lehnen (y -> z)
    p.L["pelvis"] = rx(10 if f else 8); p.L["spine_01"] = rx(-10 if f else -8); p.L["spine_02"] = rx(-9 if f else -7); p.L["spine_03"] = rx(-7 if f else -5); p.L["neck_01"] = rx(4); p.L["head"] = rx(6); p.fk()
    d = ziel - p.pt("pelvis", hip); p.root = p.root + d; p.fk()
    for q, sg in (("l", -1), ("r", 1)):
        if f: h = np.array(MASS["hand"]) * [sg, 1, 1] + [0, -.075, .035]; pol = np.array([sg * .9, -.5, -.55])
        else: h = np.array([sg * .10, .035 - .03, 1.03]); pol = np.array([sg * 1.0, -.25, -.5])
        p.ik("upperarm_" + q, "lowerarm_" + q, "hand_" + q, h, pol)
        fu = np.array(MASS["fuss"] if f else MASS["pfuss"]) * [sg, 1, 1] + [0, -.06, .085]
        p.ik("thigh_" + q, "calf_" + q, "foot_" + q, fu, np.array([sg * .28, 1, .25])); p.setG("foot_" + q, rx(-4))
    return p


def bund_pins(m, H, pose=None, n=1):
    """Hosenbund auf Beckenhoehe halten (gleitet rundherum frei). Liefert pins-Funktion; pose(k) -> Pose oder None = Ruhe"""
    r = np.unique(np.concatenate([H.P[k][-3:].ravel() for k in ("vl", "vr", "hl", "hr")])); zl = H.UV[r, 1] - H.info["L"] + H.info["zw"]
    def f(k, a, X):
        p = pose(k) if pose else None
        R, t = (np.eye(3), np.zeros(3)) if p is None else (p.R["pelvis"], p.t["pelvis"]); q = (X[r] - t) @ R; q[:, 2] += .35 * (zl - .02 * np.clip(q[:, 1] / .12, 0, 1) - q[:, 2]); X[r] = q @ R.T + t
    return f


def ablauf(m, S_, P0, N0, W0, pose0, pose1, n, ruhe, sitz, extra=None, bund=False, **a):
    """Von pose0 nach pose1 in n Bildern, dann 'ruhe' Bilder setzen lassen. P0/N0/W0: Kollisionswolke in Ruhe + Gewichte"""
    cache = {}
    def wolk(w):
        p = pose0.lerp(pose1, w); A = np.stack([p.R[b] for b in m.order]); Q0 = P0
        if extra is not None: Q0 = P0.copy(); Q0[extra[0]:] += w * extra[1]
        P = p.skin(Q0, W0); M = np.einsum("nb,bij->nij", W0, A); N = np.einsum("nij,nj->ni", M, N0); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        if sitz is not None:
            in_ = (np.abs(P[:, 0]) < sitz["b"]) & (P[:, 1] > sitz["y0"]) & (P[:, 1] < sitz["y1"]) & (P[:, 2] < sitz["z"] + .012); P[in_, 2] = sitz["z"] + .012; N[in_] = [0, 0, -1.]
        return P, N
    st = dict(P=wolk(0)[0]); weg = lambda k: (lambda w: w * w * (3 - 2 * w))(min(1, (k + 1) / n))
    if bund: a["pins"] = bund_pins(m, S_, lambda k: pose0.lerp(pose1, weg(k)) if k < n else pose1)
    def kol(k):
        w = weg(k); P, N = wolk(w); V = P - st["P"]; st["P"] = P; return P, N, V
    return S_.lauf(n + ruhe, kol, **a)
