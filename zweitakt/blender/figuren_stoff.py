"""Schnittmuster-Stoffsimulation (XPBD, numba): Kleidung wird aus ebenen Schnittteilen genaeht, faellt am Koerper und wird
danach in die Sitzhaltung mitbewegt. UV = Schnittmuster in Metern -> Webrichtung und Naehte stimmen."""
import numpy as np
from numba import njit, prange
from scipy.spatial import cKDTree


# ---------------------------------------------------------------- Skelett / Skinning
def rot(axis, a):
    axis = np.asarray(axis, float); axis = axis / np.linalg.norm(axis); K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K


def von_nach(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); v = np.cross(a, b); c = a @ b
    if c > 1 - 1e-9: return np.eye(3)
    return rot(v, np.arctan2(np.linalg.norm(v), c)) if np.linalg.norm(v) > 1e-9 else rot([1, 0, 0], np.pi)


class Pose:
    """Globale Skinning-Matrizen (A, t) je Knochen in Ruhe-Weltkoordinaten."""
    def __init__(s, m):
        s.m = m; s.R = {b: np.eye(3) for b in m.order}; s.t = {b: np.zeros(3) for b in m.order}; s.root = np.zeros(3); s.L = {b: np.eye(3) for b in m.order}
    def fk(s):
        for b in s.m.order:
            B = s.m.bones[b]; p = B["parent"]
            if p is None: G, t = np.eye(3), s.root
            else: G, t = s.R[p], s.t[p]
            s.R[b] = G @ s.L[b]; h = B["head"]; s.t[b] = G @ h + t - s.R[b] @ h
        return s
    def pt(s, b, p): return s.R[b] @ p + s.t[b]
    def head(s, b): return s.pt(b, s.m.bones[b]["head"])
    def tail(s, b): return s.pt(b, s.m.bones[b]["tail"])
    def setG(s, b, R):
        p = s.m.bones[b]["parent"]; s.L[b] = (s.R[p].T if p else np.eye(3)) @ R; s.fk()
    def ik(s, up, lo, end, target, pole):
        """Zwei-Knochen-IK; pole = Richtung, in die Knie/Ellbogen zeigen"""
        m = s.m; A = s.head(up); a = np.linalg.norm(m.bones[lo]["head"] - m.bones[up]["head"]); b = np.linalg.norm(m.bones[end]["head"] - m.bones[lo]["head"])
        d = target - A; D = min(np.linalg.norm(d), (a + b) * .9995); d /= np.linalg.norm(d); ca = np.clip((a * a + D * D - b * b) / (2 * a * D), -1, 1)
        q = pole - (pole @ d) * d; q /= np.linalg.norm(q); K = A + a * (ca * d + np.sqrt(1 - ca * ca) * q); T = A + D * d
        n = np.cross(d, q)
        def frame(x, n): x = x / np.linalg.norm(x); y = np.cross(n, x); y /= np.linalg.norm(y); return np.stack([x, y, np.cross(x, y)], 1)
        # Ruhe-Ebene des Gelenks
        ra = m.bones[lo]["head"] - m.bones[up]["head"]; rb = m.bones[end]["head"] - m.bones[lo]["head"]; rn = s.restn[up]
        s.setG(up, frame(K - A, n) @ frame(ra, rn).T); s.setG(lo, frame(T - K, n) @ frame(rb, rn).T)
    def lerp(s, o, w):
        """Zwischenhaltung: lokale Drehungen slerpen"""
        from scipy.spatial.transform import Rotation as Ro, Slerp
        q = Pose(s.m); q.restn = s.restn; q.root = s.root * (1 - w) + o.root * w
        for b in s.m.order: q.L[b] = Slerp([0, 1], Ro.from_matrix(np.stack([s.L[b], o.L[b]])))(w).as_matrix()
        return q.fk()
    def skin(s, V, W):
        A = np.stack([s.R[b] for b in s.m.order]); t = np.stack([s.t[b] for b in s.m.order])
        return np.einsum("nij,nj->ni", np.einsum("nb,bij->nij", W, A), V) + W @ t
    def unskin(s, V, W):
        A = np.stack([s.R[b] for b in s.m.order]); t = np.stack([s.t[b] for b in s.m.order])
        M = np.einsum("nb,bij->nij", W, A); return np.linalg.solve(M, (V - W @ t)[..., None])[..., 0]


# ---------------------------------------------------------------- Loeser
@njit(cache=True, fastmath=True)
def _abstand(x, w, I, J, L, a):
    for c in range(I.size):
        i = I[c]; j = J[c]; dx = x[i, 0] - x[j, 0]; dy = x[i, 1] - x[j, 1]; dz = x[i, 2] - x[j, 2]; l = np.sqrt(dx * dx + dy * dy + dz * dz)
        ws = w[i] + w[j]
        if ws == 0. or l < 1e-9: continue
        s = (l - L[c]) / (l * (ws + a[c]))
        x[i, 0] -= w[i] * s * dx; x[i, 1] -= w[i] * s * dy; x[i, 2] -= w[i] * s * dz; x[j, 0] += w[j] * s * dx; x[j, 1] += w[j] * s * dy; x[j, 2] += w[j] * s * dz

@njit(cache=True, fastmath=True)
def _kontakt(x, xp, b, n, bv, th, mu):
    for i in range(x.shape[0]):
        d = (x[i, 0] - b[i, 0]) * n[i, 0] + (x[i, 1] - b[i, 1]) * n[i, 1] + (x[i, 2] - b[i, 2]) * n[i, 2] - th[i]
        if d < 0:
            for k in range(3): x[i, k] -= d * n[i, k]
            t0 = x[i, 0] - xp[i, 0] - bv[i, 0]; t1 = x[i, 1] - xp[i, 1] - bv[i, 1]; t2 = x[i, 2] - xp[i, 2] - bv[i, 2]; tn = t0 * n[i, 0] + t1 * n[i, 1] + t2 * n[i, 2]
            t0 -= tn * n[i, 0]; t1 -= tn * n[i, 1]; t2 -= tn * n[i, 2]; tl = np.sqrt(t0 * t0 + t1 * t1 + t2 * t2) + 1e-12; f = min(1., mu * (-d + 2e-4) / tl)
            x[i, 0] -= f * t0; x[i, 1] -= f * t1; x[i, 2] -= f * t2

@njit(cache=True, fastmath=True)
def _selbst(x, xp, P, uv, r):
    for c in range(P.shape[0]):
        i = P[c, 0]; j = P[c, 1]; dx = x[i, 0] - x[j, 0]; dy = x[i, 1] - x[j, 1]; dz = x[i, 2] - x[j, 2]; l = np.sqrt(dx * dx + dy * dy + dz * dz)
        if l < r and l > 1e-9:
            s = .5 * (r - l) / l; x[i, 0] += s * dx; x[i, 1] += s * dy; x[i, 2] += s * dz; x[j, 0] -= s * dx; x[j, 1] -= s * dy; x[j, 2] -= s * dz


def normalen(X, F):
    """F: n x 4 Vierecke"""
    n = np.cross(X[F[:, 2]] - X[F[:, 0]], X[F[:, 3]] - X[F[:, 1]]); N = np.zeros_like(X)
    for k in range(4): np.add.at(N, F[:, k], n)
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


def wolke(V, F, stufen=1):
    """Kollisionswolke: Punkte + Normalen, linear verfeinert. F Liste von Vierecken/Dreiecken"""
    Q = np.array([list(f) + [f[-1]] * (4 - len(f)) for f in F]); N = normalen(V, Q); P, M = [V[np.unique(Q)]], [N[np.unique(Q)]]
    if stufen:
        for a, b in ((0, 1), (1, 2), (2, 3), (3, 0)):
            sel = Q[:, a] < Q[:, b]; P.append((V[Q[sel, a]] + V[Q[sel, b]]) / 2); M.append(N[Q[sel, a]] + N[Q[sel, b]])
        P.append(V[Q].mean(1)); M.append(N[Q].sum(1))
    P = np.concatenate(P); M = np.concatenate(M); return P, M / np.maximum(np.linalg.norm(M, axis=1, keepdims=True), 1e-9)


class Stoff:
    def __init__(s): s.P = {}; s.n = 0; s.uv, s.x, s.F, s.ij = [], [], [], []; s.sewA, s.sewB = [], []; s.I, s.J, s.L, s.K = [], [], [], []
    def teil(s, name, nu, nv, muster, ort, rib=None, dehn=(1, 1), k=(0, 0, .5, 40.), innen=None):
        """muster(s,t)->(u,v) m; ort(s,t,u,v)->xyz; rib(s,t)->Laengenfaktor quer; k = Nachgiebigkeit (kette, schuss, schraeg, biegen)"""
        S_, T = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv)); S_, T = S_.ravel(), T.ravel(); u, v = muster(S_, T); uv = np.stack([u, v], 1); o = s.n
        X = np.asarray(ort(S_, T, u, v), float); X = X.T if X.shape[0] == 3 and X.ndim == 2 and X.shape[1] != 3 else X
        g = np.arange(nu * nv).reshape(nv, nu) + o; r = np.ones(nu * nv) if rib is None else rib(S_, T)
        def add(a, b, c, fu=1.0):
            a, b = a.ravel(), b.ravel(); d = uv[a - o] - uv[b - o]; rr = .5 * (r[a - o] + r[b - o]); d = d * np.stack([rr * dehn[0], np.full(len(rr), dehn[1])], 1)
            s.I.append(a); s.J.append(b); s.L.append(np.linalg.norm(d, axis=1) * fu); s.K.append(np.full(len(a), c))
        add(g[:, :-1], g[:, 1:], k[0]); add(g[:-1], g[1:], k[1]); add(g[:-1, :-1], g[1:, 1:], k[2]); add(g[1:, :-1], g[:-1, 1:], k[2])
        add(g[:, :-2], g[:, 2:], k[3]); add(g[:-2], g[2:], k[3])
        q = np.stack([g[:-1, :-1], g[:-1, 1:], g[1:, 1:], g[1:, :-1]], -1).reshape(-1, 4)
        if innen is not None:
            c = X[q - o].mean(1); n = np.cross(X[q[:, 2] - o] - X[q[:, 0] - o], X[q[:, 3] - o] - X[q[:, 1] - o])
            if ((c - innen(c)) * n).sum() < 0: q = q[:, ::-1]
        s.F.append(q); s.uv.append(uv); s.x.append(X); s.P[name] = g; s.n += nu * nv
    def naht(s, a, b):
        a, b = np.asarray(a), np.asarray(b)
        assert len(a) == len(b), (len(a), len(b)); s.sewA.append(a); s.sewB.append(b)
    def fertig(s):
        s.X = np.concatenate(s.x); s.UV = np.concatenate(s.uv); s.Q = np.concatenate(s.F); s.I_, s.J_ = np.concatenate(s.I).astype(np.int64), np.concatenate(s.J).astype(np.int64); s.L_, s.K_ = np.concatenate(s.L), np.concatenate(s.K)
        s.A = np.concatenate(s.sewA) if s.sewA else np.zeros(0, int); s.B = np.concatenate(s.sewB) if s.sewB else np.zeros(0, int); s.v = np.zeros_like(s.X); s.w = np.ones(s.n); s.d0 = np.linalg.norm(s.X[s.A] - s.X[s.B], axis=1)
        # Verschweisste Nachbarschaft (fuer Glaettung/Normalen)
        p = np.arange(s.n)
        def f(i):
            while p[i] != i: p[i] = p[p[i]]; i = p[i]
            return i
        for a, b in zip(s.A, s.B): p[f(a)] = f(b)
        s.wurzel = np.array([f(i) for i in range(s.n)])
    def verschweissen(s, X):
        c = np.bincount(s.wurzel, minlength=s.n); Y = np.stack([np.bincount(s.wurzel, X[:, k], minlength=s.n) for k in range(X.shape[1])], 1)
        return Y[s.wurzel] / c[s.wurzel, None]
    def lauf(s, bilder, kollider, naehen=0, th=.004, mu=.6, sub=16, g=9.81, daempf=.985, wind=None, selbst=True, rself=None, pins=None, aussen=None, steif=1.0):
        """kollider(k) -> (P, N, V) Punktwolke im Bild k (V = Verschiebung seit letztem Bild)"""
        dt = 1 / 30 / sub; X, v, w = s.X, s.v, s.w; fest = np.nonzero(w == 0)[0]; K = s.K_ * 1.0; th = np.full(s.n, th) if np.isscalar(th) else th
        med = np.median(s.L_[:200]); rself = rself or .8 * med; A, B = s.A.astype(np.int64), s.B.astype(np.int64); zero = np.zeros(len(A))
        for k in range(bilder):
            P, N, Vb = kollider(k); T = cKDTree(P); ziel = s.d0 * max(0., 1 - (k + 1) / naehen) if naehen else zero; pairs = np.zeros((0, 2), np.int64)
            f = np.array([0, 0, -g]) + (wind(k) if wind else 0)
            for q in range(sub):
                v += dt * f; xp = X.copy(); X += dt * v
                if q % 4 == 0:
                    dd, ii = T.query(X, k=4, workers=3); ww = 1 / (dd + 1e-3) ** 2; ww /= ww.sum(1, keepdims=True)
                    b0 = (P[ii] * ww[..., None]).sum(1); n = (N[ii] * ww[..., None]).sum(1); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6); bv0 = (Vb[ii] * ww[..., None]).sum(1) if Vb is not None else np.zeros_like(b0)
                    if selbst:
                        pr = cKDTree(X).query_pairs(rself, output_type="ndarray").astype(np.int64)
                        if len(pr):
                            wr = s.wurzel; same = wr[pr[:, 0]] == wr[pr[:, 1]]; duv = np.linalg.norm(s.UV[pr[:, 0]] - s.UV[pr[:, 1]], axis=1); pr = pr[(~same) & ((duv > 3.2 * med))]; pr = pr[~(np.isin(pr[:, 0], A) | np.isin(pr[:, 0], B) | np.isin(pr[:, 1], A) | np.isin(pr[:, 1], B))]
                        pairs = pr
                bq = b0 + bv0 * ((q + 1) / sub - 1); bv = bv0 / sub
                _abstand(X, w, s.I_, s.J_, s.L_, K * steif)
                if len(A): _abstand(X, w, A, B, ziel, np.full(len(A), 0. if (not naehen or k > naehen * .8) else .5))
                if selbst and len(pairs): _selbst(X, xp, pairs, s.UV, rself)
                _kontakt(X, xp, bq, n, bv, th, mu)
                if len(fest): X[fest] = xp[fest] - dt * v[fest]
                if pins is not None: pins(k, (q + 1) / sub, X)
                v[:] = (X - xp) / dt * daempf; vl = np.linalg.norm(v, axis=1); m = vl > 4; v[m] *= (4 / vl[m])[:, None]; v[fest] = 0
        s.X, s.v = X, v
        return X
