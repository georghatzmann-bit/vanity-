"""Helme, Visier, Brille, Schuhe, Handschuhe, Haare - prozedural. Netz = dict(v, f, uv je Ecke, n je Punkt, mat)."""
import numpy as np
from numba import njit
from figuren_stoff import normalen, rot

glatt = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))


# ---------------------------------------------------------------- Netz-Helfer
def gitter(nu, nv, fn, zu=False, flip=False):
    """fn(s,t) -> xyz. zu = in u geschlossen (Naht hat doppelte Punkte, UV-Naht)."""
    S, T = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv)); X = fn(S.ravel(), T.ravel()); g = np.arange(nu * nv).reshape(nv, nu)
    q = np.stack([g[:-1, :-1], g[:-1, 1:], g[1:, 1:], g[1:, :-1]], -1).reshape(-1, 4); q = q[:, ::-1] if flip else q
    N = normalen(X, q)
    if zu:
        N[g[:, 0]] = N[g[:, -1]] = (N[g[:, 0]] + N[g[:, -1]])
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    return dict(v=X, f=q, uv=np.stack([S.ravel(), T.ravel()], 1), n=N)

def dreiecke(m):
    f = np.asarray(m["f"]); t = np.concatenate([f[:, [0, 1, 2]], f[:, [0, 2, 3]]]) if f.shape[1] == 4 else f
    v = m["v"]; a = np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1); return dict(m, f=t[a > 1e-12])

def schneide(m, g):
    """Netz an impliziter Funktion g (je Punkt) abschneiden, behalten wo g > 0. Attribute werden interpoliert. -> Netz, Randkanten"""
    m = dreiecke(m); F = m["f"]; keys = [k for k in m if k in ("v", "uv", "n", "col", "g2")]; A = {k: list(m[k]) for k in keys}; pos = g > 0; out, rand, cache = [], [], {}
    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in cache:
            t = g[a] / (g[a] - g[b]); cache[k] = len(A["v"])
            for q in keys: A[q].append(m[q][a] * (1 - t) + m[q][b] * t)
        return cache[k]
    for t in F:
        c = pos[t].sum()
        if c == 3: out.append(t)
        elif c == 1:
            i = int(np.argmax(pos[t])); a, b, d = t[i], t[(i + 1) % 3], t[(i + 2) % 3]; p, q = mid(a, b), mid(a, d); out.append([a, p, q]); rand.append((p, q))
        elif c == 2:
            i = int(np.argmin(pos[t])); a, b, d = t[i], t[(i + 1) % 3], t[(i + 2) % 3]; p, q = mid(a, b), mid(a, d); out += [[p, b, d], [p, d, q]]; rand.append((q, p))
    r = {k: np.array(A[k]) for k in keys}; F = np.array(out); used, inv = np.unique(F, return_inverse=True); mp = -np.ones(len(r["v"]), int); mp[used] = np.arange(len(used))
    r = {k: x[used] for k, x in r.items()}; r["f"] = inv.reshape(-1, 3); rand = [(mp[a], mp[b]) for a, b in rand if mp[a] >= 0 and mp[b] >= 0]; r["n"] = r["n"] / np.maximum(np.linalg.norm(r["n"], axis=1, keepdims=True), 1e-9)
    for k in m:
        if k not in r: r[k] = m[k]
    return r, rand

def schleifen(v, rand, tol=1e-6):
    """Randkanten zu geordneten Schleifen verbinden (Punkte mit gleicher Lage gelten als gleich)"""
    key = lambda i: tuple(np.round(v[i] / 1e-5).astype(int)); nx = {}
    for a, b in rand:
        if key(a) != key(b): nx[key(a)] = (key(b), b)
    pt = {}
    for a, b in rand: pt[key(a)] = v[a]; pt[key(b)] = v[b]
    out = []
    while nx:
        s = next(iter(nx)); l = [pt[s]]; k = s
        while k in nx:
            k2, _ = nx.pop(k); l.append(pt[k2]); k = k2
            if k == s: break
        if len(l) > 4: out.append(np.array(l))
    return out

def gleichmaessig(l, d, zu=True):
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(l, axis=0), axis=1))]; n = max(4, int(round(s[-1] / d))); t = np.linspace(0, s[-1], n + 1); q = np.stack([np.interp(t, s, l[:, k]) for k in range(3)], 1)
    for _ in range(2):  # leicht glaetten
        if zu: q[:-1] = .25 * np.roll(q[:-1], 1, 0) + .5 * q[:-1] + .25 * np.roll(q[:-1], -1, 0); q[-1] = q[0]
        else: q[1:-1] = .25 * q[:-2] + .5 * q[1:-1] + .25 * q[2:]
    return q

def schlauch(l, profil, oben=None, zu=True, mitte=None, kappen=False):
    """Profil (k x 2: quer, normal) entlang Linie l ziehen. oben(p)->Normalenrichtung. Gibt Netz mit UV (Umfang, Laenge)."""
    l = np.asarray(l, float); n = len(l); T = np.gradient(l, axis=0)
    if zu: T[0] = T[-1] = l[1] - l[-2]
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
    if oben is None:
        U = np.zeros_like(l); u = np.cross(T[0], [0.3, .5, .8]); u /= np.linalg.norm(u)
        for i in range(n): u = u - (u @ T[i]) * T[i]; u /= np.linalg.norm(u); U[i] = u
    else: U = oben(l); U = U - (U * T).sum(1, keepdims=True) * T; U /= np.maximum(np.linalg.norm(U, axis=1, keepdims=True), 1e-9)
    B = np.cross(T, U); k = len(profil); p = np.asarray(profil); prof = p if p.ndim == 3 else np.broadcast_to(p, (n, k, 2))
    X = l[:, None] + prof[:, :, :1] * B[:, None] + prof[:, :, 1:] * U[:, None]; g = np.arange(n * k).reshape(n, k); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(l, axis=0), axis=1))]
    q = np.stack([g[:-1, :-1], g[1:, :-1], g[1:, 1:], g[:-1, 1:]], -1).reshape(-1, 4); X = X.reshape(-1, 3); c = np.repeat(l, k, 0); ctr = c + (prof.mean(1)[:, :1] * B + prof.mean(1)[:, 1:] * U).repeat(k, 0)
    N = normalen(X, q)
    if ((X - ctr) * N).sum() < 0: q = q[:, ::-1]; N = -N
    N = N.reshape(n, k, 3); same = np.allclose(prof[0, 0], prof[0, -1])
    if same: N[:, 0] = N[:, -1] = N[:, 0] + N[:, -1]
    if zu: N[0] = N[-1] = N[0] + N[-1]
    N = N.reshape(-1, 3); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9); al = np.linspace(0, 1, k)
    return dict(v=X, f=q, uv=np.stack([np.tile(al, n), np.repeat(s, k)], 1), n=N)

def kreis(r, k=8, ry=None):
    a = np.linspace(0, 2 * np.pi, k + 1); return np.stack([r * np.cos(a), (ry or r) * np.sin(a)], 1)

def vereine(*ms):
    v, f, uv, n, o = [], [], [], [], 0
    for m in ms:
        m = dreiecke(m); v.append(m["v"]); f.append(m["f"] + o); uv.append(m["uv"]); n.append(m["n"]); o += len(m["v"])
    return dict(v=np.concatenate(v), f=np.concatenate(f), uv=np.concatenate(uv), n=np.concatenate(n))

def spiegel(m):
    m = dreiecke(m); return dict(m, v=m["v"] * [-1, 1, 1], n=m["n"] * [-1, 1, 1], f=m["f"][:, ::-1])


# ---------------------------------------------------------------- Texturen: Attribute in den UV-Raum rastern
@njit(cache=True)
def _raster(uv, at, img, tief):
    H, W, C = img.shape
    for t in range(uv.shape[0]):
        x = uv[t, :, 0] * W - .5; y = (1 - uv[t, :, 1]) * H - .5; x0, x1 = max(0, int(np.floor(x.min()))), min(W - 1, int(np.ceil(x.max()))); y0, y1 = max(0, int(np.floor(y.min()))), min(H - 1, int(np.ceil(y.max())))
        D = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(D) < 1e-12: continue
        for j in range(y0, y1 + 1):
            for i in range(x0, x1 + 1):
                a = ((y[1] - y[2]) * (i - x[2]) + (x[2] - x[1]) * (j - y[2])) / D; b = ((y[2] - y[0]) * (i - x[2]) + (x[0] - x[2]) * (j - y[2])) / D; c = 1 - a - b; m = min(a, b, c)
                if m >= -.02 and m > tief[j, i]:
                    if m > 0: tief[j, i] = 1e3
                    else: tief[j, i] = m
                    for k in range(C): img[j, i, k] = a * at[t, 0, k] + b * at[t, 1, k] + c * at[t, 2, k]

def raster(uvt, att, res):
    """uvt: T x 3 x 2, att: T x 3 x C -> Bild (H, W, C), Maske"""
    W, H = (res, res) if np.isscalar(res) else res; img = np.zeros((H, W, att.shape[-1]), np.float64); d = np.full((H, W), -1e9); _raster(np.asarray(uvt, float), np.asarray(att, float), img, d); return img, d > -1

def fuellen(img, mask, n=24):
    """Raender ausbluten lassen (naechster gueltiger Texel)"""
    from scipy.ndimage import distance_transform_edt as edt
    if mask.all(): return img
    d, (i, j) = edt(~mask, return_indices=True); return img[i, j]


# ---------------------------------------------------------------- Helme (Ursprung = Kopfmitte)
def kugel(az, el): return np.stack([np.sin(az) * np.cos(el), np.cos(az) * np.cos(el), np.sin(el)], -1)  # az 0 = vorn (+y), + = rechts (+x)

def _form(d, a, bv, bh, c, cu, p=2.25):
    b = np.where(d[..., 1] > 0, bv, bh); cc = np.where(d[..., 2] > 0, c, cu); return (np.abs(d[..., 0] / a) ** p + np.abs(d[..., 1] / b) ** p + np.abs(d[..., 2] / cc) ** p) ** (-1 / p)

def integral_r(az, el):
    d = kugel(az, el); r = _form(d, .1295, .158, .160, .140, .165, 2.3); aa = np.abs(az)
    r = r + .030 * np.exp(-(aa / .62) ** 2.4) * glatt(-.10, -.55, el) * (1 - .45 * glatt(-.75, -1.05, el))              # Kinnteil
    r = r + .0065 * np.exp(-((el - .52 - .06 * np.cos(az)) / .10) ** 2) * glatt(1.7, .5, aa)                                 # Stirnkante
    k = el - (.12 + .10 * np.sin((aa - 1.35) * 1.3)); r = r + .0048 * glatt(1.25, 1.75, aa) * glatt(-.02, .05, k) * glatt(.50, .16, k)      # Seitenlinie
    k2 = el - (-.32 - .10 * np.sin((aa - 1.2) * 1.1)); r = r - .0038 * glatt(1.0, 1.35, aa) * np.exp(-(k2 / .07) ** 2) * glatt(2.95, 2.4, aa)
    r = r + .020 * np.exp(-((aa - np.pi) / .62) ** 2) * np.exp(-((el - .44) / .13) ** 2)                                        # Heckspoiler
    r = r - .0035 * np.exp(-(aa / .10) ** 4) * np.exp(-((el - .78) / .20) ** 4)                                                   # Lufteinlass oben
    return r

def jet_r(az, el):
    d = kugel(az, el); r = _form(d, .1285, .150, .158, .139, .165, 2.12); aa = np.abs(az); return r + .0022 * np.exp(-((el - .62) / .05) ** 2) * glatt(1.5, .7, aa) * 0

def schale(rf, off=0.0, nu=73, nv=33, el0=-1.22):
    """Kugelnetz mit analytisch geglaetteten Normalen"""
    def fn(s, t): az = (s * 2 - 1) * np.pi; el = el0 + (np.pi / 2 - el0) * t ** .96; return kugel(az, el) * (rf(az, el) + off)[:, None]
    m = gitter(nu, nv, fn, zu=True); g = np.arange(nu * nv).reshape(nv, nu); m["n"][g[-1]] = [0, 0, 1]; m["n"][g[:, 0]] = m["n"][g[:, -1]]
    s, t = m["uv"][:, 0], m["uv"][:, 1]; m["az"] = (s * 2 - 1) * np.pi; m["el"] = el0 + (np.pi / 2 - el0) * t ** .96
    if ((m["v"]) * m["n"]).sum() < 0: m["n"] *= -1; m["f"] = m["f"][:, ::-1]
    return m

def offen_integral(az, el): return 1 - (np.abs(az) / 1.32) ** 5 - (np.abs(el - .055 + .05 * (np.abs(az) / 1.3) ** 2) / .335) ** 4      # > 0 in der Sichtoeffnung
def offen_visier(az, el): return 1 - (np.abs(az) / 1.50) ** 6 - (np.abs(el - .055 + .05 * (np.abs(az) / 1.3) ** 2) / .40) ** 4
def unten(v, vorn=-.128, seite=-.118, hint=-.100):
    y = v[:, 1]; return v[:, 2] - np.where(y > 0, seite + (vorn - seite) * glatt(0, .16, y), seite + (hint - seite) * glatt(0, -.15, y))

U_RAND = np.array([[-.0045, -.004], [-.0045, .0018], [-.0025, .0036], [.0025, .0036], [.0045, .0018], [.0045, -.004], [-.0045, -.004]])

def helm(art):
    """-> dict(lack=Netz, rand=Netz, futter=Netz, visier=Netz | None) in Kopfkoordinaten"""
    rf = integral_r if art == "integral" else jet_r; out = {}
    def mach(off, nu, nv, innen=False):
        m = schale(rf, off, nu, nv); az, el = m["az"], m["el"]
        if art == "integral": g = -offen_integral(az, el); vb = dict(vorn=-.128, seite=-.118, hint=-.100)
        else:
            aa = np.abs(az); obk = .42 - .10 * glatt(.9, 1.45, aa); g = np.maximum(el - obk, (aa - (1.30 + .12 * glatt(-.1, -.7, el))) * .8); vb = dict(vorn=-.118, seite=-.112, hint=-.100)
        m["g2"] = np.stack([g, g], 1); q, r1 = schneide({k: m[k] for k in ("v", "f", "uv", "n", "g2")}, g); q, r2 = schneide(q, unten(q["v"], **vb)); return q, r1, r2
    s, r1, r2 = mach(0, 89, 41); out["lack"] = {k: s[k] for k in ("v", "f", "uv", "n")}
    inn, _, _ = mach(-.017, 41, 19); inn["f"] = inn["f"][:, ::-1]; inn["n"] = -inn["n"]; out["futter"] = {k: inn[k] for k in ("v", "f", "uv", "n")}
    if art == "integral":
        a, _, _ = mach(0, 89, 41); L = [("o", a, None)]
    # Randschleifen aus dem fertigen Netz (Kanten, die nur einmal vorkommen)
    ls = rand_schleifen(out["lack"]); T = []
    for l in ls: T.append(schlauch(gleichmaessig(l, .009), U_RAND, oben=lambda p: p / np.linalg.norm(p, axis=1, keepdims=True)))
    out["rand"] = vereine(*T)
    if art == "integral":
        m = schale(lambda az, el: _form(kugel(az, el), .1295, .160, .160, .140, .165, 2.3) + .010 * np.exp(-(np.abs(az) / .8) ** 2.4) * glatt(.1, -.45, el), .0045, 97, 61); g = offen_visier(m["az"], m["el"])
        q, r = schneide({k: m[k] for k in ("v", "f", "uv", "n")}, g); out["visier"] = {k: q[k] for k in ("v", "f", "uv", "n")}
        vr = [schlauch(gleichmaessig(l, .012), kreis(.0016, 5), oben=lambda p: p / np.linalg.norm(p, axis=1, keepdims=True)) for l in rand_schleifen(out["visier"])]
        # Drehpunkte links/rechts, Lasche, Lueftungen
        D = []
        for sg in (-1, 1):
            for R, z0, z1 in ((.021, .000, .0062), (.013, .0062, .0085)):
                c = kugel(np.array([sg * 1.42]), np.array([.06]))[0]; p = c * (integral_r(np.array([sg * 1.42]), np.array([.06]))[0] + z0); nn = np.array([sg * .985, .12, .05]); nn /= np.linalg.norm(nn); D.append(scheibe(p, nn, R, z1 - z0))
        D.append(quader_auf(lambda az, el: integral_r(az, el) + .0035, .0, -.235, .017, .0075, .0045))
        for sg in (-1, 1): D.append(quader_auf(integral_r, sg * .16, .80, .013, .034, .0035)); D.append(quader_auf(integral_r, sg * .26, -.52, .021, .0065, .002))
        out["rand"] = vereine(out["rand"], *vr, *D)
    else:
        D = [scheibe(kugel(np.array([a]), np.array([.50]))[0] * (jet_r(np.array([a]), np.array([.50]))[0] - .001), kugel(np.array([a]), np.array([.50]))[0], .0058, .0042) for a in (-.62, 0, .62)]; out["knopf"] = vereine(*D)
    return out

def rand_schleifen(m):
    from collections import Counter
    v = m["v"]; k = [tuple(x) for x in np.round(v / 2e-5).astype(int)]; ids = {}; kid = np.array([ids.setdefault(x, len(ids)) for x in k]); c = Counter(); dr = {}
    for t in m["f"]:
        for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            e = (kid[a], kid[b])
            if e[0] == e[1]: continue
            c[tuple(sorted(e))] += 1; dr[tuple(sorted(e))] = (a, b)
    return [l for l in schleifen(v, [dr[e] for e, x in c.items() if x == 1]) if np.linalg.norm(np.diff(l, axis=0), axis=1).sum() > .05]

def scheibe(p, n, r, h, k=20):
    n = n / np.linalg.norm(n); a = np.cross(n, [0, .1, 1]); a /= np.linalg.norm(a); b = np.cross(n, a); pr = [(r, 0), (r, h * .75), (r * .93, h), (r * .45, h * 1.05), (0, h * 1.05)]
    return gitter(k + 1, len(pr), lambda s, t: p + np.array([np.interp(t, np.linspace(0, 1, len(pr)), [q[0] for q in pr])]).T * (np.cos(2 * np.pi * s)[:, None] * a + np.sin(2 * np.pi * s)[:, None] * b) + np.interp(t, np.linspace(0, 1, len(pr)), [q[1] for q in pr])[:, None] * n, zu=True)

def quader_auf(rf, az0, el0, bx, by, h):
    """Kleiner Aufsatz mit runden Kanten auf der Schale"""
    def fn(s, t):
        x = (s * 2 - 1); y = (t * 2 - 1); hh = h * np.clip(1.6 * (1 - np.maximum(np.abs(x), np.abs(y)) ** 4), 0, 1) - .001; az = az0 + x * bx / .13; el = el0 + y * by / .13; return kugel(az, el) * (rf(az, el) + hh)[:, None]
    m = gitter(9, 9, fn)
    if (m["v"] * m["n"]).sum() < 0: m["n"] *= -1; m["f"] = m["f"][:, ::-1]
    return m


def brille(rf, el0=.055, auf_helm=0.0):
    """Motorradbrille: Rahmen, Glas, Band um den Helm (Kopfkoordinaten). Glas sitzt vor den Augen."""
    out = {}; # Glasflaeche: zylindrisch gewoelbt
    def fl(x, y): return np.stack([x, .128 - 1.9 * x ** 2 - .35 * (y) ** 2 - 14 * np.abs(x) ** 3, el0 * .13 + y], 1)
    def umriss(a):
        c, s = np.cos(a), np.sin(a); e = 2 / 3.4; x = .079 * np.sign(c) * np.abs(c) ** e; y = .036 * np.sign(s) * np.abs(s) ** e; y = y + .013 * np.exp(-(x / .014) ** 2) * (s < 0); return x, y
    nr = 8
    def gl(s, t): x, y = umriss(2 * np.pi * s); return fl(x * t * .92, y * t * .90)
    g = gitter(41, nr, gl, zu=True)
    if g["n"][:, 1].sum() < 0: g["n"] *= -1; g["f"] = g["f"][:, ::-1]
    out["glas"] = g; a = np.linspace(0, 2 * np.pi, 57); x, y = umriss(a); l = fl(x, y); prof = np.array([[-.007, -.010], [-.0075, .001], [-.004, .0055], [.003, .0055], [.007, .001], [.0075, -.012], [-.007, -.010]])
    out["rahmen"] = schlauch(l, prof, oben=lambda p: np.stack([p[:, 0] * 2.2, np.full(len(p), .16), 0 * p[:, 0]], 1))
    # Band: von Glasrand (x = +-.083) um den Helm hinten herum
    azb = np.linspace(np.arctan2(.084, .108), 2 * np.pi - np.arctan2(.084, .108), 61); el = el0 + .16 * np.sin((azb - azb[0]) / (azb[-1] - azb[0]) * np.pi) ** 1.2; r = rf(np.where(azb > np.pi, azb - 2 * np.pi, azb), el) + .0024
    p = kugel(azb, el) * r[:, None]; e = fl(np.array([.080, -.080]), np.zeros(2)); w = np.clip(np.arange(61) / 5, 0, 1); w2 = w[::-1]; p = p * w[:, None] + e[0] * (1 - w[:, None]); p = p * w2[:, None] + e[1] * (1 - w2[:, None])
    out["band"] = schlauch(p, np.array([[-.0165, 0], [-.0155, .0016], [.0155, .0016], [.0165, 0], [.0155, -.0014], [-.0155, -.0014], [-.0165, 0]]), oben=lambda q: q / np.linalg.norm(q, axis=1, keepdims=True), zu=False); return out


# ---------------------------------------------------------------- Schuhe (rechter Fuss: +x = aussen, Ferse y = 0, Spitze y = L, Sohle z = 0)
def _spl(x, xs, ys):
    from scipy.interpolate import PchipInterpolator
    return PchipInterpolator(xs, ys)(np.clip(x, xs[0], xs[-1]))

def schuh(L=.292, art="sneaker"):
    """-> dict(ober, sohle, schnuer) ; uv ober: (Umfang 0..1 mit 0 = unten/hinten, 0.5 = oben/vorn ; Laenge 0 = Spitze .. 1 = Schaft)"""
    st = art == "stiefel"; k = L / .292; hs = .034 if st else .030; hb = .020 if st else .021
    yk = np.array([0, .02, .10, .35, .55, .72, .86, .95, 1.0])
    aussen = lambda t: _spl(t, yk, np.array([0, .018, .0325, .0360, .0445, .0500, .0430, .0275, 0])) * k
    innen = lambda t: _spl(t, yk, np.array([0, .018, .0310, .0290, .0360, .0455, .0400, .0270, 0])) * k
    zs = lambda t: hb + (hs - hb) * glatt(.62, .28, t) + .013 * glatt(.78, 1.0, t) ** 1.5         # Oberkante Sohle
    zu = lambda t: .013 * glatt(.76, 1.0, t) ** 1.6                                                     # Unterkante (Sprengung)
    def grund(a, w=0.0):  # Sohlenumriss, a = 0 Ferse, .5 Spitze; erst aussen
        t = .5 - .5 * np.cos(2 * np.pi * a); t = np.where(a < .5, t, t); x = np.where(a <= .5, aussen(t), -innen(t)); y = t * L; cx = .004 * np.sin(t * np.pi) ; return np.stack([x + cx, y], 1), t
    na = 57
    prof = [(0, -.004), (.05, -.0012), (.18, .0022), (.5, .0030), (.82, .0030), (.93, .0018), (1.0, -.0010), (1.0, -.010)] if not st else [(0, -.004), (.04, .001), (.10, .0040), (.52, .0042), (.60, .0062), (.90, .0062), (1.0, .0040), (1.0, -.010)]
    def so(s, t):
        p, q = grund(s); d = np.stack([-(p[:, 1] - .5 * L) * 0 + p[:, 0], (p[:, 1] - .5 * L)], 1); e = 1e-3; p2, _ = grund((s + e) % 1.0); p1, _ = grund((s - e) % 1.0); tg = p2 - p1; n = np.stack([tg[:, 1], -tg[:, 0]], 1); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); n[np.abs(p[:, 0]) < 1e-5] = 0; n = np.where((np.abs(n).sum(1) == 0)[:, None], np.stack([0 * s, np.sign(p[:, 1] - .5 * L)], 1), n)
        i = np.clip((t * (len(prof) - 1)).round().astype(int), 0, len(prof) - 1); h = np.array([a for a, b in prof])[i]; w = np.array([b for a, b in prof])[i]; z = zu(q) + h * (zs(q) - zu(q)); xy = p + n * w[:, None]
        xy = np.where((t == 1)[:, None] | (t == 0)[:, None], xy, xy); return np.stack([xy[:, 0], xy[:, 1], z], 1)
    sohle = gitter(na, len(prof), so, zu=True); nb = np.arange(na * len(prof)).reshape(len(prof), na)
    # Boden + Absatz-Einschnitt
    c = np.stack([np.zeros(na // 2 + 1), np.linspace(0, L, na // 2 + 1)], 1); bo = lambda s, t: (lambda pq: np.stack([(1 - 2 * t) * 0 + np.where(t < .5, aussen(pq), -innen(pq)) * np.abs(1 - 2 * t) * .97 + .004 * np.sin(pq * np.pi), pq * L, zu(pq) + (.006 * glatt(.32, .36, pq) * glatt(.52, .46, pq) if st else 0)], 1))(.01 + s * .98)
    boden = gitter(25, 7, bo)
    if boden["n"][:, 2].sum() > 0: boden["n"] *= -1; boden["f"] = boden["f"][:, ::-1]
    if ((sohle["v"] - [0, .5 * L, .015]) * sohle["n"]).sum() < 0: sohle["n"] *= -1; sohle["f"] = sohle["f"][:, ::-1]
    # Oberteil: zwei Leitlinien (oben = Spann, unten = Sohle/Ferse), dazwischen ovale Schnitte
    hoch = .150 if st else .098; sv = np.array([0, .06, .16, .30, .45, .60, .74, .86, 1.0]); y = lambda *a: np.array(a) * L
    ob = np.stack([_spl(np.linspace(0, 1, 101), sv, y(.985, .955, .885, .77, .64, .52, .435, .395, .375 if st else .385)), _spl(np.linspace(0, 1, 101), sv, np.array([.034, .050, .0565, .060, .073, .090, .1040, .1130 if not st else .122, hoch + .004]) + (.002 if st else 0))], 1)
    un = np.stack([_spl(np.linspace(0, 1, 101), sv, y(.985, .93, .82, .63, .40, .15, .012, .004, .018 if not st else .02)), _spl(np.linspace(0, 1, 101), sv, np.array([.028, .022, .019, .018, .020, .022, .034, .062, hoch - .004]))], 1)
    bw = lambda s: _spl(s, sv, np.array([.013, .034, .0445, .0465, .0420, .0400, .0400, .0385, .0370 if not st else .0420])) * k
    def og(s, t):
        T = np.stack([np.interp(t, np.linspace(0, 1, 101), ob[:, i]) for i in (0, 1)], 1); B = np.stack([np.interp(t, np.linspace(0, 1, 101), un[:, i]) for i in (0, 1)], 1); a = 2 * np.pi * s; ex = 2 / 2.5
        co, si = -np.cos(a), np.sin(a); co_ = np.sign(co) * np.abs(co) ** np.where(co < 0, .62, .92); si_ = np.sign(si) * np.abs(si) ** np.where(co < 0, .55, .86); w = bw(t) * (1 + .06 * si) ; mid = (T + B) / 2; h = (T - B) / 2; p = mid + co_[:, None] * h
        x = si_ * w + .004 * np.sin(np.clip(p[:, 0] / L, 0, 1) * np.pi); return np.stack([x, p[:, 0], p[:, 1]], 1)
    nu, nv = 33, 30; ober = gitter(nu, nv, og, zu=True)
    if ((ober["v"] - [0, .45 * L, .06]) * ober["n"]).sum() < 0: ober["n"] *= -1; ober["f"] = ober["f"][:, ::-1]
    def f(s, t, o=0.0):
        """Punkt auf dem Oberteil, um o nach aussen versetzt"""
        s, t = np.atleast_1d(s) + 0.0, np.atleast_1d(t) + 0.0; e = 1e-3; p = og(s, t); n = np.cross(og(s + e, t) - og(s - e, t), og(s, np.minimum(t + e, 1)) - og(s, t - e)); n /= np.linalg.norm(n, axis=1, keepdims=True)
        n *= np.sign((n * (p - [0, .45 * L, .05])).sum(1, keepdims=True)); return p + np.reshape(np.broadcast_to(o, s.shape), (-1, 1)) * n
    # Schaftrand (Polster), Zunge, Schnuersenkel
    a = np.linspace(0, 1, 33); rand = schlauch(og(a, np.full(33, .985)), kreis(.0042, 7), zu=True); T = [rand]
    zg = gitter(9, 12, lambda s, t: f(.5 + (s - .5) * .20 * (1 - .15 * t), .42 + .66 * np.minimum(t, .86), .003) + np.stack([0 * s, .010 * glatt(.8, 1, t), .022 * glatt(.72, 1, t)], 1)); T.append(zg); S_ = []
    if ((zg["v"] - [0, .3 * L, .04]) * zg["n"]).sum() < 0: zg["n"] *= -1; zg["f"] = zg["f"][:, ::-1]
    n = 7 if st else 6; ts = np.linspace(.40, .93 if st else .90, n)
    for i, t in enumerate(ts):
        for sg in (1, -1):
            t2 = ts[min(i + 1, n - 1)] if i < n - 1 else t; r = np.linspace(-1, 1, 9); s = .5 + sg * r * .098; tt = t + (t2 - t) * (r + 1) / 2 * (.55 if sg > 0 else .55); l = f(s, tt, .0058 + .0022 * (1 - r ** 2) * (1.6 if sg > 0 else .7)); S_.append(schlauch(l, np.array([[-.0032, 0], [-.0022, .0013], [.0022, .0013], [.0032, 0], [.0022, -.0011], [-.0022, -.0011], [-.0032, 0]]), oben=lambda p: p - [0, .40 * L, .03], zu=False))
    pk = f(np.array([.5]), np.array([ts[-1] + .02]), .011)[0]  # Schleife
    for sg in (-1, 1):
        q = np.linspace(0, 1, 11); l = pk + np.stack([sg * (.036 * np.sin(q * np.pi) ** .8 * (1 - .15 * q)), .012 * np.sin(q * np.pi) + .010 * np.sin(q * 2 * np.pi), -.014 * np.sin(q * np.pi) - .006 * q], 1); S_.append(schlauch(l, kreis(.0019, 5), zu=False)); q = np.linspace(0, 1, 7); l = pk + np.stack([sg * .022 * q, .016 * q, -.030 * q ** 1.3 + .002], 1); S_.append(schlauch(l, kreis(.0018, 5), zu=False))
    out = dict(ober=vereine(ober), rand=vereine(*T), sohle=vereine(sohle), boden=vereine(boden), schnuer=vereine(*S_)); return out


# ---------------------------------------------------------------- Haare
def straehnen_textur(res=(1024, 1024), spalten=8, seed=3):
    """Haarkarten-Atlas: Rot = Helligkeit/Strang, Gruen = Tiefe, Alpha = Deckung"""
    import cv2
    W, H = res; rg = np.random.default_rng(seed); ss = 2; A = np.zeros((H * ss, W * ss), np.float32); C = np.full((H * ss, W * ss), .45, np.float32); w = W * ss / spalten
    for c in range(spalten):
        dicht = [150, 150, 120, 120, 90, 70, 42, 26][c % 8]; nb = 7
        bx = rg.uniform(.14, .86, nb)
        for lage in range(2):
            for i in range(int(dicht * (.7 if lage else 1))):
                b = rg.integers(nb); x0 = rg.uniform(.08, .92); x1 = .30 * x0 + .70 * bx[b] + rg.normal(0, .05); amp = rg.normal(0, .035); ph = rg.uniform(0, 6.28); fr = rg.uniform(.6, 1.6); l = min(1, rg.normal(.93, .10) if c < 5 else rg.normal(.82, .16)); y = np.linspace(-.01, l, 40)
                x = x0 + (x1 - x0) * glatt(0, 1, y) + amp * np.sin(y * fr * 6.28 + ph) * y; x = np.clip(x, .02, .98); pts = np.stack([(c + x) * w, y * H * ss], 1); hell = float(np.clip(rg.normal(.5 + .10 * lage, .17), .1, 1)); dk = rg.uniform(1.4, 2.9) * ss / 1.0
                for s in range(3):
                    a, b2 = [(0, 28), (26, 36), (34, 40)][s]; th = max(1, int(round(dk * (1, .65, .35)[s]))); q = (pts[a:b2] * 16).astype(np.int32); cv2.polylines(A, [q], False, 1.0, th, cv2.LINE_AA, 4); cv2.polylines(C, [q], False, hell, th, cv2.LINE_AA, 4)
    A = cv2.resize(A, res, interpolation=cv2.INTER_AREA); C = cv2.resize(C, res, interpolation=cv2.INTER_AREA); return np.clip(A * 1.15, 0, 1), C


def haare(guides, nrm, breite, rg, spalten=8, dicht=None, kruemm=.25):
    """guides: n x k x 3 Leitlinien, nrm: n x k x 3 Aussenrichtung, breite: n -> Netz mit uv, col (r Phase, g Laenge, b Lage)"""
    n, k, _ = guides.shape; T = np.gradient(guides, axis=1); T /= np.maximum(np.linalg.norm(T, axis=2, keepdims=True), 1e-9); B = np.cross(T, nrm); B /= np.maximum(np.linalg.norm(B, axis=2, keepdims=True), 1e-9); N = np.cross(B, T); t = np.linspace(0, 1, k); w = breite[:, None] * (.75 + .35 * np.sin(np.pi * np.clip(t * 1.1, 0, 1)) - .35 * t ** 3)
    L = np.linalg.norm(np.diff(guides, axis=1), axis=2).sum(1); V, UV, F, NO, CO = [], [], [], [], []; ph = rg.random(n); sp = rg.choice(spalten, n, p=dicht) if dicht is not None else rg.integers(0, spalten, n); fl = rg.random(n) < .5
    for j, x in enumerate((-1, 0, 1)):
        V.append(guides + B * (x * w / 2)[..., None] - N * (kruemm * w * x * x / 2)[..., None]); u = (sp[:, None] + .5 + np.where(fl, -1, 1)[:, None] * x * .48) / spalten; UV.append(np.stack([np.broadcast_to(u, (n, k)), np.broadcast_to(1 - t, (n, k))], 2)); m = N + B * x * .55; NO.append(m / np.linalg.norm(m, axis=2, keepdims=True)); CO.append(np.stack([np.broadcast_to(ph[:, None], (n, k)), np.broadcast_to(L[:, None], (n, k)), np.zeros((n, k)), np.ones((n, k))], 2))
    V, UV, NO, CO = (np.stack(a, 2) for a in (V, UV, NO, CO)); g = np.arange(n * k * 3).reshape(n, k, 3); F = np.concatenate([np.stack([g[:, :-1, i], g[:, :-1, i + 1], g[:, 1:, i + 1], g[:, 1:, i]], -1).reshape(-1, 4) for i in (0, 1)])
    return dict(v=V.reshape(-1, 3), f=F, uv=UV.reshape(-1, 2), n=NO.reshape(-1, 3), col=CO.reshape(-1, 4))
