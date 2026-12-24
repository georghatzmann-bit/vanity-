"""FIGUREN Teil 3: Spielnetze, UV, Texturen, Haare -> GLB. Wird von figuren.py aufgerufen."""
import os, json, glob
import numpy as np, cv2
from scipy import sparse
from scipy.spatial import cKDTree
from scipy.ndimage import distance_transform_edt, gaussian_filter
from PIL import Image, ImageDraw, ImageFont
from figuren_koerper import *
from figuren_stoff import *
from figuren_kleidung import *
import figuren_teile as T_
from figuren_teile import raster, fuellen, dreiecke, vereine, spiegel, glatt, gitter, schlauch, kreis
from figuren import ZIEL, CA, TEX, koerpergewichte, vier, HANDK
HAENDE = HANDK + ["hand_l", "hand_r"]
ARME = HAENDE + ["lowerarm_l", "lowerarm_r"]
SRGB = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.clip(x, 0, 1) ** (1 / 2.4) - .055)
hexf = lambda h: np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255.
FONT = [f for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", *glob.glob("/usr/share/fonts/**/*Bold*.ttf", recursive=True)) if os.path.exists(f)]


def rausch(shape, s, seed=0, okt=1):
    r = np.random.default_rng(seed); o = np.zeros(shape, np.float32); a = 1.
    for i in range(okt):
        k = max(1, int(round(s / 2 ** i))); n = r.random((shape[0] // k + 3, shape[1] // k + 3)).astype(np.float32); o += a * cv2.resize(n, (shape[1], shape[0]), interpolation=cv2.INTER_CUBIC); a *= .5
    return (o - o.mean()) / o.std()

def bild(pfad, a, q=93):
    a = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8); os.makedirs(os.path.dirname(pfad), exist_ok=True)
    if pfad.endswith(".jpg"): Image.fromarray(a).save(pfad, quality=q, subsampling=0)
    else: Image.fromarray(a).save(pfad, optimize=True)
    importdatei(pfad)

def importdatei(pfad):
    """Import-Vorgabe fuer Godot: VRAM-komprimiert, Mipmaps, Normalmaps als RG"""
    n = os.path.basename(pfad).rsplit(".", 1)[0]; nor = n.endswith(("_n", "_ns")); res = "res://" + os.path.relpath(pfad, os.path.join(ZIEL, "../../..")); f = pfad + ".import"
    if os.path.exists(f): return
    open(f, "w").write(f'''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="{res}"

[params]

compress/mode=2
compress/high_quality={"false" if nor or n.endswith("_a") else "true"}
compress/normal_map={1 if nor else 2}
mipmaps/generate=true
mipmaps/limit=-1
detect_3d/compress_to=0
''')


# ================================================================ Kleidungsblatt
class Blatt:
    """Ein Kleidungsstueck: feines Simulationsnetz + Spielnetz (jede 2. Reihe) + Texturraum in Metern"""
    def __init__(s, m, w, name, plan, M, res, gew, ohne, stufe=2):
        z = np.load(f"{CA}/{w}_{name}.npz"); s.m, s.w, s.name, s.M, s.res = m, w, name, M, res; s.X0 = z["X0"]; s.X1 = z["X1"] if "X1" in z else None; s.UV = z["UV"]; s.wz = z["wurzel"]; s.info = json.loads(str(z["info"])); s.P = {}
        for k, (o, a, b) in json.loads(str(z["teile"])).items(): s.P[k] = o + np.arange(a * b).reshape(a, b)
        s.px = M / res; n = len(s.X0); s.AT = np.zeros((n, 2)); s.pid = np.zeros(n, int); hq, lq = [], []; T = cKDTree(m.V[:m.nb]); KN = normalen(m.V[:m.nb], np.array(m.bf))
        for i, (k, g) in enumerate(s.P.items()):
            q = np.stack([g[:-1, :-1], g[:-1, 1:], g[1:, 1:], g[1:, :-1]], -1).reshape(-1, 4); nn = np.cross(s.X0[q[:, 2]] - s.X0[q[:, 0]], s.X0[q[:, 3]] - s.X0[q[:, 1]]); c = s.X0[q].mean(1)
            if name == "kapuze": r = c - (m.bones["neck_01"]["head"] + [0, .01, 0]); r[:, 2] = 0; r[len(r) // 8:] = 0
            else: r = KN[T.query(c)[1]]
            inv = (nn * r).sum() < 0; f2 = g[::stufe, ::stufe]; q2 = np.stack([f2[:-1, :-1], f2[:-1, 1:], f2[1:, 1:], f2[1:, :-1]], -1).reshape(-1, 4)
            if inv: q = q[:, ::-1]; q2 = q2[:, ::-1]
            hq.append(q); lq.append(q2); ox, oy, dreh = plan[k]; uv = s.UV[g]; u, v = uv[..., 0], uv[..., 1]
            du = s.X0[g[:, 1:]] - s.X0[g[:, :-1]]; dv = s.X0[g[1:]] - s.X0[g[:-1]]; fl = (np.cross(du[:-1], dv[:, :-1]) * nn.reshape(*[x - 1 for x in g.shape], 3)).sum() * (-1 if inv else 1) < 0
            u = (u.max() - u) if fl else (u - u.min()); s.AT[g] = np.stack([ox + u, oy + v - v.min()], -1); s.pid[g] = i
        s.HQ, s.LQ = np.concatenate(hq), np.concatenate(lq); s.names = list(s.P)
        # verschweisstes Spielnetz
        ro = s.wz[s.LQ]; ids, inv = np.unique(ro, return_inverse=True); s.f = inv.reshape(-1, 4); s.low = ids; s.uvc = s.AT[s.LQ] / M; s.v0 = s.X0[ids]; s.v1 = s.X1[ids] if s.X1 is not None else None; s.W = vier(s.glatt_w(gew(s.v0, ohne=ohne), s.f, 6 if name != "kapuze" else 10))
        # Nachbarschaft fein (verschweisst) fuer AO/Kruemmung
        e = np.concatenate([s.HQ[:, [0, 1]], s.HQ[:, [1, 2]], s.HQ[:, [2, 3]], s.HQ[:, [3, 0]]]); e = s.wz[e]; A = sparse.coo_matrix((np.ones(2 * len(e)), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr(); A.data[:] = 1; d = np.asarray(A.sum(1)).ravel(); s.L = sparse.diags(1 / np.maximum(d, 1)) @ A
        s.entknuellen()
        # Texturraum
        at = np.concatenate([s.UV, s.pid[:, None]], 1); t = np.concatenate([s.HQ[:, [0, 1, 2]], s.HQ[:, [0, 2, 3]]]); s.ht = t; im, s.mask = raster(s.AT[t] / M, at[t], res); s.U, s.Vv, s.PI = im[..., 0], im[..., 1], np.where(s.mask, np.round(im[..., 2]), -1).astype(int); s.h = np.zeros((res, res), np.float32); s.alb = np.ones((res, res, 3), np.float32); s.rau = np.full((res, res), .8, np.float32); s.det = np.ones((res, res), np.float32); s.met = np.zeros((res, res), np.float32)
    def entknuellen(s, grenz=.0021, n=14):
        """Verknuellte Stellen der Simulation (Schulteransatz, Achsel) oertlich glaetten, Falten bleiben"""
        for nm in ("X0", "X1"):
            X = getattr(s, nm)
            if X is None: continue
            X = X[s.wz].copy(); d = np.linalg.norm(s.L @ X - X, axis=1)[s.wz]; k = (d > grenz).astype(float)
            for _ in range(3): k = np.maximum(k, (s.L @ k > .12)[s.wz] * 1.0)
            for _ in range(4): k = (.5 * k + .5 * (s.L @ k))[s.wz]
            for _ in range(n): X = (X + (.65 * k)[:, None] * (s.L @ X - X))[s.wz]
            setattr(s, nm, X); print("   ", s.name, nm, "geglaettet", f"{100 * (k > .3).mean():.1f} %")
        s.v0 = s.X0[s.low]; s.v1 = s.X1[s.low] if s.X1 is not None else None
    @staticmethod
    def glatt_w(W, f, n):
        k = len(W); f = np.asarray(f); e = np.concatenate([f[:, [i, (i + 1) % f.shape[1]]] for i in range(f.shape[1])]); A = sparse.coo_matrix((np.ones(2 * len(e)), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (k, k)).tocsr(); A.data[:] = 1; L = sparse.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
        for _ in range(n): W = .5 * W + .5 * (L @ W)
        return W
    def hn(s, X):
        N = np.zeros_like(X); q = s.HQ; n = np.cross(X[q[:, 2]] - X[q[:, 0]], X[q[:, 3]] - X[q[:, 1]])
        for k in range(4): np.add.at(N, s.wz[q[:, k]], n)
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12); return N[s.wz]
    def hohl(s, X, N):
        """> 0 in Faltentaelern, < 0 auf Graten; mehrere Groessen"""
        Y = X[s.wz].copy(); o, k = np.zeros(len(X)), 0
        for n, r, g in ((3, .006, .5), (10, .012, .8), (40, .024, 1.0)):
            while k < n: Y = s.L @ Y; Y = Y[s.wz]; k += 1
            o += g * np.clip(((Y - X) * N).sum(1) / r, -1, 1)
        return o
    def tex(s, a):
        a = np.asarray(a, float).reshape(len(s.X0), -1); im, _ = raster(s.AT[s.ht] / s.M, a[s.ht], s.res); return im
    def normal(s, X, v):
        """Falten aus dem feinen Netz + Detailhoehe -> Tangentenraum-Normalen relativ zum Spielnetz v"""
        f = np.concatenate([s.f[:, [0, 1, 2]], s.f[:, [0, 2, 3]]]); uv = np.concatenate([s.uvc[:, [0, 1, 2]], s.uvc[:, [0, 2, 3]]]); N = normalen(v, s.f); e1, e2 = v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]; d1, d2 = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]; de = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]; de = np.where(np.abs(de) < 1e-14, 1e-14, de)
        T = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / de[:, None]; ar = np.abs(de)[:, None]; lo = s.low[f]; key = np.concatenate([s.LQ[:, [0, 1, 2]], s.LQ[:, [0, 2, 3]]]); TT = np.zeros((len(s.X0), 3))
        for k in range(3): np.add.at(TT, key[:, k], T * ar)
        TT = TT[key]; TT /= np.maximum(np.linalg.norm(TT, axis=2, keepdims=True), 1e-12); at = np.concatenate([N[f], TT], 2); im, _ = raster(uv, at, s.res); n, t = im[..., :3], im[..., 3:]; n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9); t -= (t * n).sum(2, keepdims=True) * n; t /= np.maximum(np.linalg.norm(t, axis=2, keepdims=True), 1e-9); sg = np.sign(np.median(de)); b = np.cross(n, t) * sg
        H = s.tex(s.hn(X)); H /= np.maximum(np.linalg.norm(H, axis=2, keepdims=True), 1e-9); r = np.stack([(t * H).sum(2), (b * H).sum(2), np.clip((n * H).sum(2), .15, 1)], 2); hf = fuellen(s.h, s.mask); gy, gx = np.gradient(hf, s.px); r[..., 0] -= gx * r[..., 2]; r[..., 1] += gy * r[..., 2]
        r /= np.linalg.norm(r, axis=2, keepdims=True); r = fuellen(r, s.mask); return r * .5 + .5
    # --- Zeichenhilfen (Abstand in Metern)
    def linie(s, *pl):
        """Abstandsfeld zu Linienzuegen (Listen von Punktnummern des feinen Netzes)"""
        im = np.zeros((s.res, s.res), np.uint8)
        for g in pl: p = s.AT[np.asarray(g)] / s.px; p[:, 1] = s.res - p[:, 1]; cv2.polylines(im, [np.round(p * 16).astype(np.int32)], False, 255, 1, cv2.LINE_8, 4)
        return distance_transform_edt(im == 0) * s.px
    def teil(s, *n): return np.isin(s.PI, [s.names.index(k) for k in n])
    def naht(s, d, faltig=.0009, tief=.0014, wo=1.0):
        """Eingezogene Naht mit Kraeuselung"""
        s.h -= wo * tief * np.exp(-(d / .0016) ** 2) + wo * .0006 * np.exp(-(d / .006) ** 2); s.h += wo * faltig * np.exp(-(d / .013) ** 1.5) * rausch(s.h.shape, .006 / s.px, 5, 2) * .5; s.alb *= (1 - .35 * wo * np.exp(-(d / .0014) ** 2))[..., None]
    def stich(s, d, ab, farbe, lauf, l=.0034, gap=.0012, b=.00045, wo=1.0):
        m = (np.abs(d - ab) < b) & (np.mod(lauf, l + gap) < l) & (np.asarray(wo) > .5); mw = gaussian_filter(m.astype(np.float32), .6); s.h += .00055 * mw; s.h -= .0005 * np.exp(-((d - ab) / .0012) ** 2) * wo; s.alb = s.alb * (1 - mw[..., None]) + np.asarray(farbe) * mw[..., None]
    def text(s, t, x, y, b, farbe, alpha=1.0, fontb=None, bild_=None, hoehe=0.0):
        """Aufdruck: Mitte (x, y) in Atlas-Metern, Breite b"""
        W = int(b / s.px * 2)
        if bild_ is None:
            f = ImageFont.truetype(fontb or FONT[0], 200); bb = f.getbbox(t); im = Image.new("L", (bb[2] - bb[0] + 20, bb[3] - bb[1] + 20)); ImageDraw.Draw(im).text((10 - bb[0], 10 - bb[1]), t, 255, font=f)
        else: im = bild_
        im = im.resize((W, int(W * im.height / im.width)), Image.LANCZOS); a = np.asarray(im, np.float32) / 255; a = cv2.resize(a, (a.shape[1] // 2, a.shape[0] // 2), interpolation=cv2.INTER_AREA); X = int(x / s.px - a.shape[1] / 2); Y = int(s.res - y / s.px - a.shape[0] / 2); sl = (slice(Y, Y + a.shape[0]), slice(X, X + a.shape[1])); br = np.clip(.88 + .10 * rausch(a.shape, 5, 3, 2), .3, 1) * (rausch(a.shape, 3, 9) > -1.9); a = a * br * alpha; c = s.alb[sl]; s.alb[sl] = c * (1 - a[..., None]) + np.asarray(farbe) * a[..., None]; s.h[sl] += a * hoehe
    def sichern(s, rmin=.0):
        n = f"{TEX}/{s.w}_{s.name}"; N0 = s.hn(s.X0); c0 = s.hohl(s.X0, N0); c1 = s.hohl(s.X1, s.hn(s.X1)) if s.X1 is not None else c0; hd = fuellen(s.h, s.mask); det = np.clip((gaussian_filter(hd, .0022 / s.px) - hd) / .0009, -.5, 1)
        ao = [np.clip(1 - .42 * np.clip(s.tex(c)[..., 0], 0, 1.6) - .30 * np.clip(det, 0, 1), .15, 1) for c in (c0, c1)]; dw = np.where(s.met > .5, .5 - .5 * s.met, .5 + .5 * s.det)
        bild(n + "_a.jpg", fuellen(s.alb, s.mask)); bild(n + "_n.jpg", s.normal(s.X0, s.v0), 92)
        if s.X1 is not None: bild(n + "_ns.jpg", s.normal(s.X1, s.v1), 92)
        o = np.stack([ao[0], ao[1], s.rau, dw], 2).astype(np.float32); o = fuellen(o, s.mask); bild(n + "_m.png", cv2.resize(o, (s.res // 2, s.res // 2), interpolation=cv2.INTER_AREA))


def aufdruck_kreis():
    """Rueckenaufnaeher: Kolben im Kreis mit umlaufendem Text"""
    R = 600; im = Image.new("L", (2 * R, 2 * R)); d = ImageDraw.Draw(im); d.ellipse((8, 8, 2 * R - 8, 2 * R - 8), outline=255, width=22); d.ellipse((205, 205, 2 * R - 205, 2 * R - 205), outline=255, width=12); f = ImageFont.truetype(FONT[0], 118)
    def bogen(t, mitte, r, innen=False):
        b = [f.getlength(c) + 9 for c in t]; ges = sum(b); a = -ges / 2
        for c, w in zip(t, b):
            th = (a + w / 2) / r; a += w; g = Image.new("L", (180, 180)); ImageDraw.Draw(g).text((90, 90), c, 255, font=f, anchor="mm"); ang = mitte + (th if not innen else -th); x, y = R + r * np.sin(ang), R - r * np.cos(ang); g = g.rotate(-np.degrees(ang) + (180 if innen else 0), Image.BICUBIC); im.paste(255, (int(x - 90), int(y - 90)), g)
    bogen("ZWEITAKT CREW", 0, 497); bogen("HEIMSHEIM", np.pi, 497, True)
    c = R; d.rounded_rectangle((c - 150, c - 215, c + 150, c + 15), 26, fill=255)
    for y in (-175, -140, -105): d.rectangle((c - 150, c + y, c + 150, c + y + 13), fill=0)
    d.ellipse((c - 34, c - 62, c + 34, c + 6), fill=0); d.polygon([(c - 24, c - 28), (c + 24, c - 28), (c + 42, c + 170), (c - 42, c + 170)], fill=255); d.ellipse((c - 78, c + 120, c + 78, c + 276), fill=255); d.ellipse((c - 38, c + 160, c + 38, c + 236), fill=0); d.ellipse((c - 15, c - 43, c + 15, c - 13), fill=255)
    return im


# ================================================================ Fahrerjacke: Leder, Cafe-Racer
def jacke_fahrer(m, gew):
    W = .552; bl = Blatt(m, "fahrer", "jacke", dict(vr=(.01, .56, 0), vl=(.01 + W / 2, .56, 0), hl=(.60, .56, 0), hr=(.60 + W / 2, .56, 0), al=(.01, .005, 0), ar=(.50, .005, 0), kr=(.01, 1.166, 0)), 1.24, 2048, gew, HAENDE + ["head", "thigh_l", "thigh_r", "calf_l", "calf_r"][:len(HAENDE) + 1]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv
    leder = np.array([.060, .040, .030]); bl.alb[:] = leder; r = rausch(U.shape, 90, 1, 4); bl.alb *= (1 + .10 * r)[..., None]; bl.rau[:] = .55 + .05 * rausch(U.shape, 40, 2, 3)
    rumpf, arm = bl.teil("vl", "vr", "hl", "hr"), bl.teil("al", "ar"); L = i["aermel"]; creme = np.array([.72, .66, .54]); rot_ = np.array([.42, .030, .022])
    # Streifen am Oberarm (2x creme, 1x rot)
    for a, b, c in ((.115, .137, creme), (.143, .163, rot_), (.169, .191, creme)): k = gaussian_filter((arm & (Vv > a) & (Vv < b)).astype(np.float32), 1); bl.alb = bl.alb * (1 - k[..., None]) + c * k[..., None] * (1 + .06 * r[..., None]); bl.h += .0006 * k; 
    for a in (.115, .191): bl.stich(np.abs(Vv - a), .0022, (.35, .3, .22), U, wo=arm)
    # Naehte
    side = [P[k][:, 0] for k in ("vl", "vr", "hl", "hr")]; bl.naht(bl.linie(*side)); sh = [P[k][-1, :i["nS"]] for k in ("vl", "vr", "hl", "hr")]; ds = bl.linie(*sh); bl.naht(ds); da = bl.linie(P["al"][0], P["ar"][0]); bl.naht(da); bl.stich(da, .005, (.13, .09, .06), U, wo=arm)
    dA = bl.linie(*[P[k][i["jA"]:, 0] for k in ("vl", "vr", "hl", "hr")]); bl.stich(dA, .005, (.13, .09, .06), Vv, wo=rumpf); bl.naht(bl.linie(P["al"][:, 0], P["al"][:, -1], P["ar"][:, 0], P["ar"][:, -1]))
    # Saum, Aermelbund, Sattel (Schulterpasse)
    lang = i["lang"]; top = lang - .05
    for y, wo in ((.034, rumpf), (L - .030, arm)): d = np.abs(Vv - y); d = np.where(wo, d, 1); bl.naht(d, .0006); bl.stich(d, .003, (.13, .09, .06), U, wo=wo)
    hint = bl.teil("hl", "hr"); dy = np.where(hint, np.abs(Vv - (top - .135)), 1); bl.naht(dy, .0007); bl.stich(dy, .004, (.13, .09, .06), U, wo=hint)
    for u0 in (.105,): dl = np.where(rumpf & (Vv < np.where(hint, top - .135, top - .10)), np.abs(U - u0), 1); bl.naht(dl, .0009); bl.stich(dl, .0042, (.13, .09, .06), Vv, wo=rumpf)
    # Steppung (Rippen) auf Schulterpasse und Ellbogen
    y0 = top - .115; st = glatt(y0, y0 + .008, Vv) * glatt(.225, .215, U) * (bl.teil("vl", "vr")); rip = (np.abs(np.sin(np.pi * Vv / .0165)) ** .5 - .75) * .0032; bl.h += (st * rip).astype(np.float32)
    el = arm * np.exp(-((np.abs(U) / .075) ** 6)) * glatt(.255, .262, Vv) * glatt(.405, .398, Vv); bl.h += (el * (np.abs(np.sin(np.pi * Vv / .0165)) ** .5 - .75) * .0030).astype(np.float32)
    # Reissverschluss vorn
    vorn = bl.teil("vl", "vr"); dz = bl.linie(P["vl"][:, -1], P["vr"][:, -1]); z = vorn * 1.0; zahn = z * (dz < .0032) * (np.mod(Vv, .0030) < .0019); band = z * glatt(.0105, .0095, dz); bl.h -= .0016 * band; bl.h += .0014 * gaussian_filter(zahn, .7); bl.alb = np.where((band > .5)[..., None], np.array([.018, .017, .017]), bl.alb); zz = gaussian_filter(zahn, .5) > .35; bl.met[zz] = 1; bl.rau[zz] = .28; bl.alb[zz] = (.55, .52, .46); bl.det[band > .5] = .2; bl.stich(dz, .0145, (.13, .09, .06), Vv, wo=vorn)
    # Taschen: schraege Reissverschluesse
    p0, p1 = np.array([.085, .115]), np.array([.150, .235]); d = p1 - p0; ln = np.linalg.norm(d); d /= ln; q = np.stack([U - p0[0], Vv - p0[1]], -1); al = q @ d; qu = np.abs(q @ np.array([-d[1], d[0]])); drin = vorn * glatt(-.004, .0, al) * glatt(ln + .004, ln, al); ta = drin * (qu < .0062); bl.h -= (.0013 * ta).astype(np.float32); za = drin * (qu < .0024) * (np.mod(al, .0030) < .0019) > .5; bl.alb = np.where((ta > .5)[..., None], np.array([.018, .017, .017]), bl.alb); bl.met[za] = 1; bl.rau[za] = .28; bl.alb[za] = (.55, .52, .46); bl.stich(qu, .0095, (.13, .09, .06), al, wo=drin); bl.det[ta > .5] = .2
    # Rueckendruck
    bl.text("ZWEITAKT", .60 + W / 2, .56 + .255, .30, (.62, .56, .45), .92); bl.text("HEIMSHEIM · 71296", .60 + W / 2, .56 + .212, .20, (.62, .56, .45), .85)
    # Abnutzung: Grate heller, Taeler dunkler
    N1 = bl.hn(bl.X1); g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, N1)], 1)); grat = np.clip(-g.min(2) - .25, 0, 1.2) + .9 * np.exp(-(np.where(rumpf, np.abs(Vv), 1) / .006) ** 2) + .8 * np.exp(-(np.where(arm, np.abs(Vv - L), 1) / .006) ** 2); ab = gaussian_filter(np.clip(grat, 0, 1.2).astype(np.float32), 3); ab = np.clip(ab * (.75 + .22 * rausch(U.shape, 26, 11, 4)), 0, 1) * (bl.met < .5); bl.alb = bl.alb * (1 - .38 * ab[..., None]) + np.array([.165, .098, .058]) * (.38 * ab)[..., None]; bl.rau = np.clip(bl.rau + .16 * np.clip(g.max(2), 0, 1) - .10 * ab, .24, .9)
    bl.alb = SRGB(bl.alb); bl.sichern(); return bl


# ================================================================ Leonies Bomberjacke: Nylon-Satin mit Strickbund
def jacke_leonie(m, gew):
    W = .600; bl = Blatt(m, "leonie", "jacke", dict(vr=(.01, .56, 0), vl=(.01 + W / 2, .56, 0), hl=(.625, .56, 0), hr=(.625 + W / 2, .56, 0), al=(.01, .005, 0), ar=(.52, .005, 0), kr=(.01, 1.186, 0)), 1.24, 2048, gew, HAENDE + ["head"]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv; L = i["aermel"]; rh = i["ribh"]
    rumpf, arm, kr = bl.teil("vl", "vr", "hl", "hr"), bl.teil("al", "ar"), bl.teil("kr"); farbe = np.array([.030, .105, .100]); aer = np.array([.030, .105, .100]); creme = np.array([.66, .60, .48])
    bl.alb[:] = farbe; r = rausch(U.shape, 70, 4, 4); bl.alb *= (1 + .07 * r)[..., None]; bl.rau[:] = .66 + .05 * r
    rib = np.clip(rumpf * glatt(rh + .001, rh - .001, Vv) + arm * glatt(L - rh * .96 - .001, L - rh * .96 + .001, Vv) + kr * 1.0, 0, 1)
    # Strickbuendchen: Rippen + zwei Streifen
    s_ = np.where(rumpf, Vv / rh, np.where(arm, (L - Vv) / (rh * .96), Vv / .036)); rc = np.array([.020, .055, .053]) * (1 + .1 * r[..., None]); stre = (np.exp(-((s_ - .38) / .075) ** 8) + np.exp(-((s_ - .66) / .075) ** 8)); rc = rc * (1 - stre[..., None]) + creme * stre[..., None]; bl.alb = bl.alb * (1 - rib[..., None]) + rc * rib[..., None]; bl.h += (rib * .0011 * (np.abs(np.sin(np.pi * U / .0046)) ** .7 - .6)).astype(np.float32); bl.alb *= (1 - .45 * rib * (1 - np.abs(np.sin(np.pi * U / .0046)) ** .6))[..., None]; bl.rau = bl.rau * (1 - rib) + .92 * rib; bl.det = (1 - .75 * rib).astype(np.float32)
    for y, wo in ((rh, rumpf), (L - rh * .96, arm)): bl.naht(np.where(wo, np.abs(Vv - y), 1), .0016)
    f = (.055, .16, .15); side = [P[k][:, 0] for k in ("vl", "vr", "hl", "hr")]; bl.naht(bl.linie(*side)); ds = bl.linie(*[P[k][-1, :i["nS"]] for k in ("vl", "vr", "hl", "hr")]); bl.naht(ds); bl.stich(ds, .005, f, U, wo=rumpf); da = bl.linie(P["al"][0], P["ar"][0]); bl.naht(da, .0015); bl.stich(da, .005, f, U, wo=arm); bl.naht(bl.linie(*[P[k][i["jA"]:, 0] for k in ("vl", "vr", "hl", "hr")]), .0015); bl.naht(bl.linie(P["al"][:, 0], P["al"][:, -1], P["ar"][:, 0], P["ar"][:, -1]))
    # Aermeltasche links (MA-1) mit Reissverschluss, Fronttaschen, Reissverschluss
    vorn = bl.teil("vl", "vr"); dz = bl.linie(P["vl"][:, -1], P["vr"][:, -1]); z = vorn * 1.0; zahn = z * (dz < .0034) * (np.mod(Vv, .0032) < .0020); band = z * glatt(.0115, .0105, dz); bl.h -= .0014 * band; bl.h += .0014 * gaussian_filter(zahn, .7); bl.alb = np.where((band > .5)[..., None], np.array([.020, .055, .053]), bl.alb); zz = gaussian_filter(zahn, .5) > .35; bl.met[zz] = 1; bl.rau[zz] = .25; bl.alb[zz] = (.62, .58, .50); bl.stich(dz, .015, f, Vv, wo=vorn); bl.det[band > .5] = .2
    def tasche(teil, p0, p1, b=.0065):
        d = np.array(p1) - np.array(p0); ln = np.linalg.norm(d); d = d / ln; q = np.stack([U - p0[0], Vv - p0[1]], -1); al = q @ d; qu = np.abs(q @ np.array([-d[1], d[0]])); dr = teil * glatt(-.004, 0, al) * glatt(ln + .004, ln, al); t = dr * (qu < b); bl.h[:] += (.0016 * dr * np.exp(-((qu - b * 1.3) / .003) ** 2) - .0010 * t).astype(np.float32); bl.stich(qu, b * 1.9, f, al, wo=dr); return dr, qu, al, t
    tasche(vorn, (.095, .115), (.155, .235)); dr, qu, al, t = tasche(bl.teil("al"), (.045, .13), (.045, .25)); za = dr * (qu < .0024) * (np.mod(al, .003) < .0019) > .5; bl.met[za] = 1; bl.rau[za] = .25; bl.alb[za] = (.62, .58, .50)
    bl.text("", .625 + W / 2, .56 + .245, .235, creme, .95, bild_=aufdruck_kreis(), hoehe=.0007)
    g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, bl.hn(bl.X1))], 1)); bl.alb *= (1 + .10 * np.clip(-g.mean(2), 0, 1))[..., None]; bl.alb = SRGB(bl.alb); bl.sichern(); return bl


# ================================================================ Jeans
def jeans(m, w, gew):
    bl = Blatt(m, w, "hose", dict(vr=(.01, .01, 0), vl=(.335, .01, 0), hl=(.66, .01, 0), hr=(1.03, .01, 0)), 1.40, 2048, gew, ARME + ["head", "neck_01", "upperarm_l", "upperarm_r"]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv; Lg = i["L"]; hell = w == "leonie"
    vorn, hint = bl.teil("vl", "vr"), bl.teil("hl", "hr"); blau = np.array([.060, .110, .205]) if hell else np.array([.022, .036, .072]); weiss = np.array([.34, .43, .56]) if hell else np.array([.115, .165, .26]); r = rausch(U.shape, 60, 6, 5); streif = cv2.GaussianBlur(rausch(U.shape, 3, 8), (1, 91), 0, sigmaY=18); streif /= streif.std()
    kn = i["vk"]; oben = i["vc"]; Ub = np.where(vorn, U / .24, U / .29); g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, bl.hn(bl.X1))], 1)); grat = np.clip(-g[..., 1], 0, 1.3)
    aus = vorn * (.80 * np.exp(-((Ub - .52) / .30) ** 2) * (.75 * np.exp(-((Vv - (oben - .07)) / .16) ** 2) + .85 * np.exp(-((Vv - kn - .02) / .11) ** 2) + .25)) + hint * (.55 * np.exp(-((Ub - .55) / .30) ** 2) * np.exp(-((Vv - (oben + .06)) / .12) ** 2) + .30 * np.exp(-((Ub - .5) / .3) ** 2) * np.exp(-((Vv - kn) / .10) ** 2) + .12)
    aus = np.clip(aus * (1 + .15 * r) + .30 * grat * (.4 + aus) + .05 * r + .05 * streif, 0, 1) * (1 if hell else .85)
    bl.alb[:] = blau * (1 - aus[..., None]) + weiss * aus[..., None]; bl.alb *= (1 - .30 * np.clip(g[..., 1], 0, 1))[..., None]; bl.rau[:] = .86
    gold = np.array([.42, .22, .065]); seite = bl.linie(*[P[k][:, 0] for k in P]); innen = bl.linie(*[P[k][:, -1] for k in P]); 
    for d in (seite, innen): bl.naht(d, .0011, .0012); n = np.clip(.55 + .45 * np.sin(Vv / .0065 * 2 + 2 * r), 0, 1) * np.exp(-((d - .006) / .004) ** 2); bl.alb = bl.alb * (1 - .45 * n[..., None]) + weiss * (.45 * n[..., None]); bl.h += .0007 * np.exp(-((d - .005) / .0035) ** 4).astype(np.float32)
    for ab in (.0025, .0085): bl.stich(innen, ab, gold, Vv, wo=hint)
    bl.stich(seite, .0022, gold, Vv, wo=hint * (Vv > oben + .05))
    # Bund, Guertelschlaufen, Hosenschlitz, Taschen
    yb = Lg - .040; b = glatt(yb - .001, yb + .001, Vv); bl.h += .0014 * b; d = np.abs(Vv - yb); bl.naht(d, .0006); bl.stich(d, .0022, gold, U); bl.stich(np.abs(Vv - (Lg - .004)), .001, gold, U)
    for u in (.045, .155): l = (np.abs(U - u) < .006) * (Vv > yb - .012); bl.h += .0022 * gaussian_filter(l.astype(np.float32), 1)
    d = np.hypot((U - .02) / 1.15, (Vv - (Lg + .005))) - .115; ph = vorn * (Vv < yb) * (U < .135); bl.naht(np.where(ph > .5, np.abs(d), 1), .0006); 
    for ab in (.002, .0075): bl.stich(np.where((ph > .5) & (d > 0), d, 1), ab, gold, U + Vv, wo=ph)
    vc = np.where(vorn, .24 - U, 1)
    # Gesaesstasche (Fuenfeck)
    cx, cy, bw, bh = .145, Lg - .135, .068, .078; a, c = np.abs(U - cx) - bw, -(Vv - cy) - bh + .018 * np.abs(U - cx) / bw; e = (Vv - cy) - bh; sd = np.maximum(np.maximum(a, c), e); t = hint * (sd < .012); bl.h += .0013 * (hint * glatt(.0006, -.0006, sd)).astype(np.float32); dd = np.where(t > .5, -sd, -1)
    for ab in (.0024, .0082): bl.stich(np.where(dd > 0, dd, 1), ab, gold, U + Vv, wo=hint)
    bl.stich(np.where(dd > 0, np.abs((Vv - (cy + bh - .016))), 1), .0, gold, U, wo=hint * (sd < 0)); q = np.abs(U - cx); bo = np.where((dd > .008) & (Vv < cy + .035), np.abs((Vv - cy) - .020 * np.cos(q / bw * np.pi)), 1); bl.stich(bo, .0025, gold, U, wo=hint); k = hint * np.exp(-((sd) / .003) ** 2); bl.alb = bl.alb * (1 - .35 * k[..., None]) + weiss * (.35 * k)[..., None]
    # Saum unten
    if hell:  # hochgekrempelt: Innenseite hell
        kr = glatt(.036, .034, Vv); inn = np.array([.36, .42, .50]) * (1 + .06 * r[..., None]); bl.alb = bl.alb * (1 - kr[..., None]) + inn * kr[..., None]; bl.h += .0022 * kr.astype(np.float32); bl.naht(np.abs(Vv - .035), .0008); bl.stich(np.abs(Vv - .012), .0, gold, U)
    else: bl.naht(np.abs(Vv - .015), .0014); bl.stich(np.abs(Vv - .015), .0012, gold, U); bl.alb *= (1 - .35 * glatt(.10, 0, Vv) * np.clip(.6 + .5 * r, 0, 1))[..., None]
    bl.alb = SRGB(np.clip(bl.alb, 0, 1)); bl.sichern(); return bl


def kapuze_b(m, w, gew):
    bl = Blatt(m, w, "kapuze", dict(k=(.01, .02, 0)), .60, 1024, gew, ARME + ["head", "thigh_l", "thigh_r"]); U, Vv = bl.U, bl.Vv; P = bl.P["k"]; c = np.array([.17, .17, .18]) if w == "fahrer" else np.array([.60, .56, .49]); r = rausch(U.shape, 40, 12, 4); bl.alb[:] = c * (1 + .06 * r[..., None]); bl.rau[:] = .93; a = bl.linie(P[:, 0], P[:, -1]); s = bl.linie(P[-1]); bl.naht(s, .001); bl.stich(s, .004, c * .75, U); bl.naht(np.abs(a - .022), .0008); bl.stich(a, .0205, c * .75, Vv); bl.h += .0016 * glatt(.022, .020, a).astype(np.float32); bl.alb = SRGB(bl.alb); bl.sichern()
    # Dicke am offenen Rand: zweite Lage nach innen
    n = normalen(bl.v0, bl.f); bl.innen = bl.v0 - n * .0045; return bl


# ================================================================ Haut
def hautbilder(m, w, F, FT):
    """Kopf + Haende aus dem 2048er-MakeHuman-Bild neu anordnen (Kopf ca. 1.45x), Farbe veredeln -> neue UV je Ecke"""
    src = SYS + ("/skins/young_caucasian_female/young_lightskinned_female_diffuse.png" if w == "leonie" else "/skins/young_caucasian_male/young_lightskinned_male_diffuse.png"); A = np.asarray(Image.open(src).convert("RGB"), np.float32) / 255; vt = m.base["vt"]; R = 2048
    # Quellfelder (u0, v0, u1, v1) -> Zielfelder (Pixel x, y von oben, Breite, Hoehe)
    feld = [((.635, .145, 1.0, .830), (0, 0, 1092, 2048)), ((.355, .000, .565, .205), (1100, 0, 940, 918)), ((.565, .000, .775, .205), (1100, 926, 940, 918)), ((.755, .005, .930, .142), (1100, 1852, 240, 188)), ((.000, .540, .160, .640), (1350, 1852, 300, 188)), ((.250, .860, .515, .995), (1660, 1852, 380, 188))]
    out = np.zeros((R, R, 3), np.float32) + A[1000, 1000]; ziel = np.zeros((len(vt), 2)); ok = np.zeros(len(vt), bool)
    for (u0, v0, u1, v1), (x, y, b, h) in feld:
        q = cv2.resize(A[int((1 - v1) * R):int((1 - v0) * R), int(u0 * R):int(u1 * R)], (b, h), interpolation=cv2.INTER_CUBIC); out[y:y + h, x:x + b] = q; k = (vt[:, 0] >= u0) & (vt[:, 0] <= u1) & (vt[:, 1] >= v0) & (vt[:, 1] <= v1) & ~ok; ziel[k] = np.stack([(x + (vt[k, 0] - u0) / (u1 - u0) * b) / R, 1 - (y + (v1 - vt[k, 1]) / (v1 - v0) * h) / R], 1); ok |= k
    # 3D-Lage in den Bildraum rastern -> anatomische Masken
    f3 = [(f[0], f[a], f[a + 1]) for f in F for a in range(1, len(f) - 1)]; t3 = [(f[0], f[a], f[a + 1]) for f in FT for a in range(1, len(f) - 1)]; f3, t3 = np.array(f3), np.array(t3); im, mk = raster(ziel[t3], m.V[f3], R); im = fuellen(im, mk); out = fuellen(np.clip(out, 0, 1), cv2.dilate(mk.astype(np.uint8), np.ones((9, 9))) > 0); e = (m.joints["joint-l-eye"] + m.joints["joint-r-eye"]) / 2; x, y, z = im[..., 0], im[..., 1] - e[1], im[..., 2] - e[2]; kopf = np.zeros((R, R), bool); kopf[:, :1096] = True
    out = np.clip(out, 0, 1); lin = out ** 2.2; lum = lin.mean(2, keepdims=True)
    lin = lin * (np.array([.98, .80, .68]) if w == "leonie" else np.array([.86, .68, .56]))                         # waermer, weniger blass
    g = lambda cx, cy, cz, rx, ry, rz: np.exp(-(((np.abs(x) - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 + ((z - cz) / rz) ** 2)) * kopf
    rt = .38 * g(.042, -.005, -.042, .020, .05, .016) + .34 * g(0, .025, -.040, .013, .03, .014) + .16 * g(.0, .01, -.095, .02, .04, .012); lin *= 1 - rt[..., None] * np.array([.02, .34, .32])  # Wangen, Nase, Kinn
    li = g(0, .010, -.0745, .0235, .03, .0072); lin *= 1 - (li * (.55 if w == "leonie" else .28))[..., None] * np.array([.12, .62, .52])       # Lippen
    lid = g(.031, .0, .008, .017, .03, .006); lin *= 1 - .25 * lid[..., None] * np.array([.6, .9, .9])
    if w == "leonie":  # Sommersprossen
        rg = np.random.default_rng(5); so = np.zeros((R, R), np.float32); wo = np.clip(1.3 * g(.024, .0, -.030, .026, .05, .014) + .9 * g(0, .02, -.022, .014, .04, .014), 0, 1); p = np.argwhere(wo > .15); p = p[rg.random(len(p)) < wo[p[:, 0], p[:, 1]] * .0026]
        for (j, i) in p: cv2.circle(so, (int(i), int(j)), int(rg.integers(1, 4)), float(rg.uniform(.25, .9)), -1, cv2.LINE_AA)
        so = gaussian_filter(so, 1.1); lin *= 1 - so[..., None] * np.array([.22, .40, .50])
    else:  # Bartschatten
        ba = glatt(-.055, -.085, z) * glatt(-.10, -.02, y) * kopf * (1 - np.clip(li * 1.6, 0, 1)); st = np.clip(.5 + .25 * rausch((R, R), 2, 3), 0, 1); lin *= 1 - (.26 * ba * (.45 + .55 * st))[..., None] * np.array([1, .92, .80])
    # Kopfhaut in Haarfarbe
    hl = haarlinie(im - e); ha = gaussian_filter(np.where(kopf, glatt(-.03, .09, hl + .030 * rausch((R, R), 9, 4, 2)), 0).astype(np.float32), 2); hc = (np.array([.030, .017, .011]) if w == "leonie" else np.array([.026, .016, .011])) * (.8 + .4 * rausch((R, R), 3, 2, 5))[..., None]; lin = lin * (1 - .95 * ha[..., None]) + hc * (.95 * ha)[..., None]
    pore = rausch((R, R), 4, 21) * .5 + rausch((R, R), 9, 22) * .5; lin *= (1 + .022 * pore)[..., None]; bild(f"{TEX}/{w}_haut_a.jpg", np.clip(lin, 0, 1) ** (1 / 2.2), 94)
    # Feinrelief (Lippenfurchen, Poren, Lidfalten) aus der Bildhelligkeit
    hh = gaussian_filter(lum[..., 0] ** .5, .8) - gaussian_filter(lum[..., 0] ** .5, 9); hh = np.clip(hh, -.06, .06) * (1 - ha) * .0035 + .00005 * pore * (1 - ha); gy, gx = np.gradient(hh, .00019); no = np.stack([-gx, gy, np.ones_like(gx)], 2); no /= np.linalg.norm(no, axis=2, keepdims=True); bild(f"{TEX}/{w}_haut_n.jpg", no * .5 + .5, 92)
    # Rauheit/SSS-Maske/AO: R = AO, G = Rauheit, B = SSS, A = Porenstaerke
    zf = g(0, .02, .03, .035, .05, .03) + g(0, .03, -.03, .012, .03, .03); ro = .52 - .10 * np.clip(zf, 0, 1) - .16 * li + .30 * ha + .03 * pore; ao = np.clip(lum[..., 0] / gaussian_filter(lum[..., 0], 30), .4, 1); o = np.stack([ao, ro, 1 - ha, (1 - .75 * li) * (1 - ha)], 2); bild(f"{TEX}/{w}_haut_m.png", cv2.resize(np.clip(o, 0, 1).astype(np.float32), (1024, 1024), interpolation=cv2.INTER_AREA)); return ziel

def haarlinie(p):
    """> 0 = behaarte Kopfhaut (p relativ zur Augenmitte)"""
    x, y, z = p[..., 0], p[..., 1], p[..., 2]; c = np.stack([x, y + .088, z - .012], -1); az = np.abs(np.arctan2(c[..., 0], c[..., 1])); el = np.arctan2(c[..., 2], np.hypot(c[..., 0], c[..., 1])); gr = np.interp(az, [0, .35, .75, 1.0, 1.25, 1.55, 1.75, 2.0, 2.4, np.pi], [.60, .58, .47, .36, .12, -.02, .10, -.10, -.42, -.55]); return el - gr


# ================================================================ Haare
def wachse(wz, wn, ziel, laenge, wolke_, k, abst, zug, rg, anlegen=None):
    """Leitlinien von der Wurzel aus wachsen lassen. ziel(p, s)->Richtung; abst je Strang; wolke_ = (P, N) zum Draufliegen"""
    T = cKDTree(wolke_[0]); n = len(wz); ns = 46; ds = laenge / ns; p = wz + wn * .002; d = wn * .35 + ziel(p, 0 * laenge); d /= np.linalg.norm(d, axis=1, keepdims=True); G, NN = [wz - wn * .003], [wn]
    for i in range(ns):
        s = (i + 1) * ds; t = ziel(p, s); d = (1 - zug) * d + zug * t; d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9); p = p + d * ds[:, None]; dd, ii = T.query(p, k=5); q = 1 / (dd + .002) ** 2; q /= q.sum(1, keepdims=True); b = (wolke_[0][ii] * q[..., None]).sum(1); no = (wolke_[1][ii] * q[..., None]).sum(1); no /= np.maximum(np.linalg.norm(no, axis=1, keepdims=True), 1e-9)
        h = ((p - b) * no).sum(1); soll = abst * np.clip(s / .03, .25, 1); m = (h < soll) & (dd[:, 0] < .06); p[m] += (no * (soll - h)[:, None])[m]; di = (d * no).sum(1); m2 = m & (di < 0); d[m2] -= (no * di[:, None])[m2]
        if anlegen is not None: u = np.clip((h - soll) / .008, 0, 1) * anlegen(p); p -= no * (np.clip(h - soll, 0, .9 * ds) * .55 * u)[:, None]; d -= no * (np.maximum(di, 0) * .7 * u + .25 * u)[:, None]
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9); G.append(p.copy()); NN.append(np.where((dd[:, :1] < .10), no, NN[-1]))
    G, NN = np.stack(G, 1), np.stack(NN, 1); j = np.round(np.linspace(0, ns, k)).astype(int); NN = gaussian_filter(NN, (0, 2, 0)); return G[:, j], NN[:, j]

def haar_leonie(m, bl_j, bl_k, helm_unten=None):
    e = (m.joints["joint-l-eye"] + m.joints["joint-r-eye"]) / 2; c = e + [0, -.088, .012]; rg = np.random.default_rng(11); V = m.V[:m.nb]; Q = [f for f in m.bf if (m.W[f][:, [m.bi["head"], m.bi["neck_01"]]].sum(1) > .5).all()]; P, N = wolke(V, m.bf); keep = (P[:, 2] > m.bones["spine_02"]["head"][2]); arm = koerpergewichte(m)(P)[:, [m.bi[b] for b in ARME]].sum(1) > .3
    P, N = P[keep & ~arm], N[keep & ~arm]; NJ = normalen(bl_j.v0, bl_j.f); NK = N[cKDTree(P).query(bl_k.v0, k=12)[1]].mean(1) * [1, 1, .3]; NK /= np.linalg.norm(NK, axis=1, keepdims=True); W = (np.concatenate([P, bl_j.v0, bl_k.v0]), np.concatenate([N, NJ, NK]))
    qf = np.array([list(f) for f in Q if len(f) == 4]); ar = np.linalg.norm(np.cross(V[qf[:, 2]] - V[qf[:, 0]], V[qf[:, 3]] - V[qf[:, 1]]), axis=1); NV = normalen(V, np.array(m.bf)); ctr = V[qf].mean(1); hl = haarlinie(ctr - e)
    def wurzeln(n, wo):
        w = ar * wo; i = rg.choice(len(qf), n, p=w / w.sum()); a, b = rg.random((2, n)); u = np.stack([(1 - a) * (1 - b), a * (1 - b), a * b, (1 - a) * b], 1); q = qf[i]; no = (NV[q] * u[..., None]).sum(1); return (V[q] * u[..., None]).sum(1), no / np.linalg.norm(no, axis=1, keepdims=True)
    sch = -.012  # Scheitel leicht links
    def ziel(p, s):
        r = p - c; x = r[:, 0] - sch; sd = np.sign(np.where(np.abs(x) < 1e-4, 1e-4, x)); oben = glatt(.03, .10, r[:, 2]); vorn = glatt(.0, .08, r[:, 1]); t = np.stack([sd * (1.0 * oben + .30 * (1 - oben) * glatt(.07, .02, np.abs(r[:, 0])) * glatt(-.02, .05, r[:, 1])), -.55 * oben - .80 * vorn * (1 - oben) - .22 * glatt(-.14, -.02, r[:, 2]), -.35 * oben - 1.0 * (1 - oben)], 1)
        tief = glatt(-.10, -.20, r[:, 2]); t[:, 1] -= glatt(-.04, -.14, r[:, 2]) * .62 * glatt(-.13, -.07, r[:, 1]); t[:, 0] -= np.sign(r[:, 0]) * glatt(-.03, -.10, r[:, 2]) * np.clip((np.abs(r[:, 0]) - .100) / .03, 0, 1.4) * .7; return t / np.linalg.norm(t, axis=1, keepdims=True)
    H = []
    if helm_unten is None:
        r = ctr - c; sch_n = np.exp(-((r[:, 0] - sch) / .022) ** 2) * (r[:, 2] > .03); lagen = ((130, .003, .034, (hl > .02) * 1.), (120, .0075, .031, (hl > .05) * (.35 + 2.2 * sch_n + .8 * (r[:, 2] > .02))), (95, .012, .026, (hl > .08) * (.10 + 4 * sch_n + .3 * (r[:, 2] > .05))), (150, .0030, .011, np.exp(-((hl - .02) / .035) ** 2) * (ctr[:, 1] > c[1] - .06)))
        # Scheitel: Wurzeln genau auf der Linie, abwechselnd nach links und rechts
        n = 150; wk_ = rg.uniform(.60, 2.35, n); q = c + np.stack([np.full(n, sch) + np.where(np.arange(n) % 2, 1, -1) * rg.uniform(.0006, .003, n), np.cos(wk_) * .105, np.sin(wk_) * .105], 1); dd, ii = cKDTree(V[np.unique(qf)]).query(q, k=4); ii = np.unique(qf)[ii]; qq = (1 / (dd + .001) ** 2); qq /= qq.sum(1, keepdims=True); a = (V[ii] * qq[..., None]).sum(1); b = (NV[ii] * qq[..., None]).sum(1); b /= np.linalg.norm(b, axis=1, keepdims=True); a[:, 0] = q[:, 0]
        L = rg.normal(.48, .03, n); g, nn = wachse(a, b * .3, ziel, L, W, 15, .004 + rg.uniform(0, .006, n), .22, rg, lambda p: glatt(c[2] - .075, c[2] - .01, p[:, 2])); H.append((g, nn, rg.normal(.021, .004, n).clip(.012, .03)))
        for n, ab, br, wo in lagen:
            a, b = wurzeln(n, wo); L = rg.normal(.47, .035, n) - .10 * (a[:, 2] < c[2] - .02); g, nn = wachse(a, b, ziel, L, W, 15, ab + rg.uniform(0, .004, n), .22, rg, lambda p: glatt(c[2] - .075, c[2] - .01, p[:, 2])); H.append((g, nn, rg.normal(br, .004, n).clip(.012, .05)))
    else:
        n = 150; az = rg.uniform(1.72, 2 * np.pi - 1.72, n); lay = rg.random(n); rr = .078 + .016 * lay; a = c + np.stack([np.sin(az) * rr, np.cos(az) * rr * 1.10 - .012, np.full(n, helm_unten + .035)], 1); b = np.stack([np.sin(az), np.cos(az), 0 * az], 1); L = rg.normal(.37, .035, n)
        z2 = lambda p, s: (lambda t: t / np.linalg.norm(t, axis=1, keepdims=True))(np.stack([.05 * np.sin(az), -.12 + 0 * az, -1 + 0 * az], 1)); g, nn = wachse(a, b * .2 + [0, 0, -.6], z2, L, W, 13, .004 + .016 * lay, .30, rg); nn[:, :3] = b[:, None]; H.append((g, nn, rg.normal(.028, .005, n).clip(.014, .05)))
    ms = [T_.haare(g, nn, br, rg, dicht=[.2, .2, .15, .15, .12, .08, .06, .04] if j < 2 else [.05, .05, .1, .1, .2, .2, .18, .12] if j == 3 else [.25, .25, .2, .15, .1, .05, 0, 0]) for j, (g, nn, br) in enumerate(H)]; o = 0; F = []
    for q in ms: F.append(q["f"] + o); o += len(q["v"])
    r = {k: np.concatenate([q[k] for q in ms]) for k in ("v", "uv", "n", "col")}; r["f"] = np.concatenate(F); lay = np.concatenate([np.full(len(q["v"]), j / max(1, len(ms) - 1)) for j, q in enumerate(ms)]); r["col"][:, 2] = lay if helm_unten is None else 1.0
    kn = glatt(.0, 1., 1 - r["uv"][:, 1])  # 0 Wurzel .. 1 Spitze
    W_ = np.zeros((len(r["v"]), len(m.order))); zz = r["v"][:, 2] - c[2]; k = glatt(-.10, -.24, zz) * (1 if helm_unten is None else 1); W_[:, m.bi["head"]] = 1 - k; W_[:, m.bi["neck_01"]] = k * .45; W_[:, m.bi["spine_03"]] = k * .55; r["W"] = W_; return r

def haar_fahrer(m):
    """Kurzer, verwuschelter Schnitt"""
    e = (m.joints["joint-l-eye"] + m.joints["joint-r-eye"]) / 2; c = e + [0, -.088, .012]; rg = np.random.default_rng(4); V = m.V[:m.nb]; Q = np.array([f for f in m.bf if (m.W[f][:, m.bi["head"]] > .5).all()]); ctr = V[Q].mean(1); hl = haarlinie(ctr - e); NV = normalen(V, np.array(m.bf)); ar = np.linalg.norm(np.cross(V[Q[:, 2]] - V[Q[:, 0]], V[Q[:, 3]] - V[Q[:, 1]]), axis=1); W = wolke(V, m.bf); H = []
    for n, ab, br, L0 in ((330, .0025, .013, .026), (300, .0060, .011, .034), (190, .0100, .009, .038)):
        wo = ar * (hl > .03) * (.4 + 1.4 * (ctr[:, 2] > c[2] + .05)); i = rg.choice(len(Q), n, p=wo / wo.sum()); u = rg.dirichlet([1] * 4, n); a = (V[Q[i]] * u[..., None]).sum(1); b = (NV[Q[i]] * u[..., None]).sum(1); b /= np.linalg.norm(b, axis=1, keepdims=True); r = a - c; ob = glatt(.02, .09, r[:, 2]); L = L0 * (.45 + .75 * ob) * rg.uniform(.8, 1.2, n); wi = rg.normal(0, .24, n)
        t0 = np.stack([.5 * np.sign(r[:, 0]) * (1 - ob) * .2 + .55 * ob + .35 * wi, .75 * ob * glatt(-.05, .06, r[:, 1]) - .55 * (1 - ob) + .3 * rg.normal(0, .25, n) - .4 * ob * glatt(0, -.08, r[:, 1]), .35 * ob * glatt(.0, .09, r[:, 1]) - 1.0 * (1 - ob)], 1) + b * .14 * ob[:, None]; t0 /= np.linalg.norm(t0, axis=1, keepdims=True); g, nn = wachse(a, b, lambda p, s: t0, L, W, 5, np.full(n, ab), .22, rg, lambda p: np.full(len(p), .8)); H.append(T_.haare(g, nn, rg.normal(br, .002, n).clip(.006, .02), rg, dicht=[.05, .05, .1, .1, .2, .25, .15, .10]))
    o = 0; F = []
    for q in H: F.append(q["f"] + o); o += len(q["v"])
    r = {k: np.concatenate([q[k] for q in H]) for k in ("v", "uv", "n", "col")}; r["f"] = np.concatenate(F); r["col"][:, 2] = np.concatenate([np.full(len(q["v"]), j / 2) for j, q in enumerate(H)]); r["W"] = np.zeros((len(r["v"]), len(m.order))); r["W"][:, m.bi["head"]] = 1; return r


# ================================================================ Zusammenbau
def ecken(m, res=None):
    """Netz mit UV je Punkt -> UV je Ecke"""
    m = dreiecke(m); return m["uv"][m["f"]]

def brauen(m, w):
    """Echte Haar-Geometrie der Brauen flach in eine Alphakarte rastern, Karte liegt auf der Haut"""
    q = m.proxy(f"{DL}/eyebrows01/eyebrows/mindfront_eyebrows_{'04' if w == 'leonie' else '05'}/mindfront_eyebrows_{'04' if w == 'leonie' else '05'}.mhclo"); v = q["v"]; f = np.array([(a[0], a[i], a[i + 1]) for a in q["f"] for i in range(1, len(a) - 1)]); R = (512, 160); A = np.zeros((R[1] * 2, R[0]), np.float32); V = m.V[:m.nb]; P, N = wolke(V, m.bf); T = cKDTree(P); out = []
    for k, sg in enumerate((-1, 1)):
        fs = f[(np.sign(v[f].mean(1)[:, 0]) == sg)]; p = v[np.unique(fs)]; x0, x1 = np.abs(p[:, 0]).min() - .003, np.abs(p[:, 0]).max() + .003; z0, z1 = p[:, 2].min() - .003, p[:, 2].max() + .003; a = np.stack([(np.abs(v[:, 0]) - x0) / (x1 - x0), (v[:, 2] - z0) / (z1 - z0)], 1); im, mk = raster(a[fs], np.ones((len(fs), 3, 1)), (R[0] * 3, R[1] * 3)); A[k * R[1]:(k + 1) * R[1]] = cv2.resize(mk.astype(np.float32), R, interpolation=cv2.INTER_AREA)
        def fn(s, t):
            x = sg * (x0 + s * (x1 - x0)); z = z0 + t * (z1 - z0); g = np.stack([x, np.full_like(x, p[:, 1].mean()), z], 1)
            for _ in range(6): d, i = T.query(g, k=6); q_ = 1 / (d + 1e-3) ** 2; q_ /= q_.sum(1, keepdims=True); b = (P[i] * q_[..., None]).sum(1); n = (N[i] * q_[..., None]).sum(1); n /= np.linalg.norm(n, axis=1, keepdims=True); g[:, 1] += (((b - g) * n).sum(1) + .0009) / np.maximum(n[:, 1], .4)
            return g
        c = gitter(16, 6, fn); 
        if c["n"][:, 1].sum() < 0: c["n"] *= -1; c["f"] = c["f"][:, ::-1]
        c["uv"][:, 1] = (c["uv"][:, 1] + (1 - k)) / 2; out.append(c)
    A = np.clip(A * 1.5, 0, 1); rgb = np.full((*A.shape, 3), .5); bild(f"{TEX}/{w}_brauen.png", np.dstack([rgb, A])); return vereine(*out)

def auge(c, r=.0118):
    """Augapfel mit Hornhautwoelbung; UV planar von vorn (Mitte = Pupille)"""
    def fn(s, t):
        a = t * np.pi * .62; ph = s * 2 * np.pi; ra = r * (1 + .085 * np.exp(-(a / .40) ** 4)); return c + np.stack([np.sin(a) * np.cos(ph), np.cos(a), np.sin(a) * np.sin(ph)], 1) * ra[:, None]
    g = gitter(25, 13, fn, zu=True); g["n"] = (g["v"] - c) / np.linalg.norm(g["v"] - c, axis=1, keepdims=True); s, t = g["uv"][:, 0] * 2 * np.pi, g["uv"][:, 1] * .62 * np.pi / 2.2; g["uv"] = np.stack([.5 + t * np.cos(s) * .5 * 1.12, .5 + t * np.sin(s) * .5 * 1.12], 1)
    q = g["f"][0]; n = np.cross(g["v"][q[2]] - g["v"][q[0]], g["v"][q[3]] - g["v"][q[1]]); mid = np.cross(g["v"][g["f"][60][2]] - g["v"][g["f"][60][0]], g["v"][g["f"][60][3]] - g["v"][g["f"][60][1]])
    if (mid * (g["v"][g["f"][60][0]] - c)).sum() < 0: g["f"] = g["f"][:, ::-1]
    return g

def augenbild():
    n = 512; y, x = np.mgrid[0:n, 0:n]; dx, dy = (x + .5) / n - .5, (y + .5) / n - .5; r = np.hypot(dx, dy) / .5; a = np.arctan2(dy, dx); ri = .37; rp = .135; fa = np.zeros((n, n)); rg = np.random.default_rng(2)
    for k, w in ((38, .5), (71, .35), (113, .25)): fa += w * np.sin(a * k + rg.uniform(0, 6) + 3 * np.sin(a * 5 + r * 14) * .6)
    q = np.clip((r - rp) / (ri - rp), 0, 1); b0, b1, b2 = np.array([.115, .052, .018]), np.array([.24, .125, .045]), np.array([.045, .022, .012]); iris = b1 * (1 - q)[..., None] + b0 * q[..., None]; iris = iris * (1 + .38 * fa)[..., None]; iris = iris * (1 - glatt(.80, 1.0, q))[..., None] + b2 * glatt(.80, 1.0, q)[..., None]; iris *= (.25 + .75 * glatt(0, .10, q))[..., None]
    sk = np.array([.66, .60, .56]) * np.ones((n, n, 1)); ad = np.clip(rausch((n, n), 26, 5, 3) * .5, 0, 1) * glatt(.45, 1.0, r); sk = sk * (1 - ad[..., None] * np.array([.03, .22, .22])); sk *= (1 - .25 * glatt(.6, 1.05, r))[..., None]; k = glatt(ri + .022, ri - .018, r)[..., None]; o = sk * (1 - k) + iris * k; o *= glatt(rp - .012, rp + .012, r)[..., None] * .985 + .015; bild(TEX + "/auge_a.jpg", SRGB(np.clip(o, 0, 1)), 95)

def bib(m, dick=.0065, V=None):
    """Hoodie-Ausschnitt unter der Jacke"""
    V = m.V[:m.nb] if V is None else V; nz = m.bones["neck_01"]["head"]; N = normalen(V, np.array(m.bf)); vt = m.base["vt"]; ok = (V[:, 2] < nz[2] + .022 + .55 * np.minimum(0, -(V[:, 1] - .02)) * .55 + .0) & (V[:, 2] > nz[2] - .20) & (np.abs(V[:, 0]) < .135); X = V + N * (dick + .003 * glatt(-.02, .02, V[:, 2] - nz[2]))[:, None]; f = [a for a in m.bf if ok[a].all()]; u = np.unique(f); mp = -np.ones(m.nb, int); mp[u] = np.arange(len(u)); f = mp[np.array(f)]; return dict(v=X[u], f=f, uv=np.stack([(X[u][:, 0] + .29) / .6, (X[u][:, 2] - nz[2] + .245) / .6], 1), n=normalen(X[u], f), W=vier(m.W[u]))


# ================================================================ Einzelteile mit Farben/Texturen
def farbig(m, rgb, rauh, metall=False):
    m = dreiecke(m); m["col"] = np.tile(np.r_[np.asarray(rgb, float), rauh * .5 + (0 if metall else .5)], (len(m["v"]), 1)); return m

def verein_c(*ms):
    r = vereine(*ms); r["col"] = np.concatenate([m["col"] for m in ms]); return r

def helm_bild(w, art, h):
    """Lackierung ueber die 3D-Lage malen"""
    m = h["lack"]; R = (2048, 1024); at = np.concatenate([m["v"], m["n"]], 1); im, mk = raster(m["uv"][m["f"]], at[m["f"]], R); im = fuellen(im, mk); x, y, z = im[..., 0], im[..., 1], im[..., 2]; el = np.arctan2(z, np.hypot(x, y)); az = np.abs(np.arctan2(x, y)); wk = lambda d, b: np.clip((b - np.abs(d)) / .0007 + .5, 0, 1)[..., None]
    rot_, oran, ock, creme, sw = (np.array(c) for c in ([.40, .022, .016], [.66, .17, .022], [.70, .40, .075], [.76, .71, .60], [.016, .016, .018]))
    if art == "integral":
        c = np.ones((*x.shape, 3)) * creme; k = 1.0
        for o, f in ((.0, rot_), (.0285, oran), (.0475, ock)): c = c * (1 - wk(np.abs(x) - o, .0115 if o == 0 else .0075)) + f * wk(np.abs(x) - o, .0115 if o == 0 else .0075)
        ku = z + .043 + .030 * np.sin(np.clip((az - 1.2) / 1.9, 0, 1) * np.pi) - .018 * glatt(1.2, .2, az); u = np.clip(-ku / .0007 + .5, 0, 1)[..., None]; c = c * (1 - u) + sw * u
        for o, f in ((.006, ock), (.0145, oran), (.024, rot_)): c = c * (1 - wk(ku - o, .0033)) + f * wk(ku - o, .0033)
        txt = [("ZWEITAKT", .052, -.080, .074, creme), ("71", -.055, .052, .040, sw)]
    else:
        c = np.ones((*x.shape, 3)) * creme; tk = np.array([.030, .125, .120])
        for o, b, f in ((.0, .017, tk), (.026, .0045, ock), (.036, .0025, tk)): c = c * (1 - wk(np.abs(x) - o, b)) + f * wk(np.abs(x) - o, b)
        ku = z + .072 + .02 * np.cos(az); 
        for o, f in ((.0, tk), (.010, ock)): c = c * (1 - wk(ku - o, .0035)) + f * wk(ku - o, .0035)
        txt = [("LEONIE", -.050, -.046, .046, tk)]
    for t, y0, z0, b, f in txt:
        fo = ImageFont.truetype(FONT[0], 160); bb = fo.getbbox(t); T = Image.new("L", (bb[2] - bb[0] + 8, bb[3] - bb[1] + 8)); ImageDraw.Draw(T).text((4 - bb[0], 4 - bb[1]), t, 255, font=fo); T = np.asarray(T, np.float32) / 255; hh = b * T.shape[0] / T.shape[1]
        for sg in (-1, 1): u = (sg * (y - y0)) / b + .5; v = .5 - (z - z0) / hh; s = cv2.remap(T, (u * T.shape[1]).astype(np.float32), (v * T.shape[0]).astype(np.float32), cv2.INTER_AREA if False else cv2.INTER_LINEAR, borderValue=0) * (sg * x > .05); s = gaussian_filter(s, .7)[..., None]; c = c * (1 - s) + f * s
    kr = np.zeros(x.shape, np.float32); rg = np.random.default_rng(8)
    for _ in range(170): p = rg.integers(0, [R[0], R[1]]); a = rg.uniform(0, 6.28); l = rg.uniform(6, 46); cv2.line(kr, tuple(int(v) for v in p), (int(p[0] + l * np.cos(a)), int(p[1] + l * np.sin(a))), float(rg.uniform(.1, .5)), 1, cv2.LINE_AA)
    c = c * (1 - .25 * kr[..., None]); bild(f"{TEX}/helm_{art}_a.jpg", SRGB(np.clip(c, 0, 1)), 95)

def schuh_bild(w, art):
    """Atlas: Oberteil [0,.62]x[0,.72], Sohle [0,1]x[.74,.94], Boden [.64,1]x[0,.72]"""
    R = 1024; v, u = np.mgrid[0:R, 0:R]; u = (u + .5) / R; v = 1 - (v + .5) / R; c = np.zeros((R, R, 3)); h = np.zeros((R, R)); ro = np.full((R, R), .55); O = (u < .63) & (v < .73); s, t = u / .62, v / .72; q = np.abs(s - .5) * 2; r = rausch((R, R), 40, 3, 4); st = art == "stiefel"
    if st: base, akz, na = np.array([.070, .034, .017]), np.array([.045, .022, .012]), np.array([.26, .15, .05])
    else: base, akz, na = np.array([.70, .67, .60]), np.array([.030, .125, .120]), np.array([.55, .52, .46])
    c[:] = base * (1 + .06 * r[..., None]); um, la = .26, .30  # Umfang/Laenge in m grob
    def kante(d, seite):  # aufgesetztes Lederstueck mit Naht; d in m
        nonlocal c, h; h += .0009 * glatt(-.0006, .0006, d) * seite; m = (np.abs(d - .003) < .00055) & (np.mod((s * um + t * la), .0042) < .003) & (seite > .5); m = gaussian_filter(m.astype(float), .5)[..., None]; c = c * (1 - m) + na * m; c *= (1 - .45 * np.exp(-(d / .0009) ** 2) * seite)[..., None]
    kappe = (.235 - t) * la; kante(kappe if st else (.20 - t) * la, O * 1.0)
    vor = np.minimum((q * -1 + .62) * um / 2, (t - .28) * la); kante(-vor if False else np.minimum((.70 - (1 - q) * 1.25) * um / 2, (t - .30) * la), O * 1.0)   # Oesenleder
    ferse = np.minimum((q - .66 - .22 * (1 - t)) * um / 2, (t - .52) * la); kante(ferse, O * 1.0)
    if not st:
        f = np.clip(ferse / .0006, 0, 1) * O; c = c * (1 - f[..., None]) + akz * f[..., None]; st_ = np.minimum(np.abs((q - .55) - (t - .42) * 1.2) * -1 + .055, np.minimum(t - .30, .70 - t)) * .13; f = np.clip(st_ / .0006, 0, 1) * O; c = c * (1 - f[..., None]) + akz * f[..., None]; h += .0006 * f; per = O * (t < .17) * (np.hypot(np.mod(s * um, .008) - .004, np.mod(t * la, .008) - .004) < .0011); c *= (1 - .7 * gaussian_filter(per.astype(float), .6))[..., None]; h -= .0008 * gaussian_filter(per.astype(float), .6)
    oe = O * (np.abs(np.abs(s - .5) - .102) < .012) * 1.0
    for tt in np.linspace(.40, .93 if st else .90, 7 if st else 6): d = np.hypot((np.abs(s - .5) - .102) * um, (t - tt) * la); k = np.clip((.0036 - d) / .0006, 0, 1) * O; c = c * (1 - k[..., None]) + (np.array([.45, .30, .10]) if st else np.array([.5, .5, .5])) * k[..., None]; ro = ro * (1 - k) + .3 * k; h += .0008 * k
    kn = O * np.exp(-((t - .26) / .045) ** 2) * (1 - q) ; h += kn * .0010 * np.sin(t * 160 + 1.2 * np.sin(s * 9) + .8 * r); c *= (1 - .25 * kn * np.clip(np.sin(t * 160 + 1.2 * np.sin(s * 9) + .8 * r), 0, 1))[..., None]
    if st: ab = np.clip((.30 - t) / .3, 0, 1) * O * np.clip(.35 + .5 * r, 0, 1); c = c * (1 - .5 * ab[..., None]) + np.array([.19, .105, .055]) * .5 * ab[..., None]
    S_ = (v >= .73) & (v < .95); tv = (v - .74) / .20; sc = np.array([.020, .018, .017]) if st else np.array([.68, .65, .58]); c = np.where(S_[..., None], sc * (1 + .05 * r[..., None]), c); ro = np.where(S_, .75, ro)
    if not st: k = S_ * (np.abs(tv - .62) < .035); c = np.where(k[..., None], akz, c); g = S_ * (tv < .38) * (np.mod(u * 95, 1) < .5); h += .0007 * gaussian_filter(g.astype(float), .8)
    else: k = S_ * (np.abs(tv - .78) < .02) * (np.mod(u * 110, 1) < .6); c = np.where(k[..., None], na, c); g = S_ * (tv < .42) * (np.mod(u * 40, 1) < .42); h -= .0022 * gaussian_filter(g.astype(float), .8)
    B = (u > .635) & (v < .73); c = np.where(B[..., None], np.array([.02, .018, .016]) if st else np.array([.30, .16, .065]), c); h += B * .0015 * ((np.mod(v * 34, 1) < .6) * 1.0); dr = np.clip(.5 + .5 * r, 0, 1) * ((S_ * glatt(.9, .1, tv)) * .5 + O * glatt(.35, .0, q * -1 + 1) * .30); c = c * (1 - dr[..., None]) + np.array([.12, .095, .070]) * dr[..., None]
    gy, gx = np.gradient(h, .00036); n = np.stack([-gx, gy, np.ones_like(h)], 2); n /= np.linalg.norm(n, axis=2, keepdims=True); bild(f"{TEX}/{w}_schuhe_a.jpg", SRGB(np.clip(c, 0, 1))); bild(f"{TEX}/{w}_schuhe_n.jpg", n * .5 + .5); det = (O * .5 + .5); bild(f"{TEX}/{w}_schuhe_m.png", np.stack([np.clip(1 - .25 * O * (q > .85), 0, 1), np.clip(1 - .25 * O * (q > .85), 0, 1), np.clip(ro, 0, 1), det if st else .5 + .2 * O], 2))

def schuhe(m, w):
    art = "stiefel" if w == "fahrer" else "sneaker"; teile = []; V = m.V[:m.nb]; W = m.W[:m.nb]
    for q, sg in (("l", -1), ("r", 1)):
        fi = (W[:, m.bi["foot_" + q]] + W[:, m.bi["ball_" + q]] > .5) & (V[:, 2] < .06); y0, y1 = V[fi, 1].min(), V[fi, 1].max(); L = (y1 - y0) + .026; h = T_.schuh(L, art); dreh = np.arctan2(-(m.bones["ball_" + q]["tail"] - m.bones["foot_" + q]["head"])[0] * sg, .2) * 0
        def fertig(k, uv=None, rgb=None, ra=.6):
            a = dreiecke(h[k]); a = dict(a); a["uv"] = np.stack(uv(a["uv"][:, 0], a["uv"][:, 1]), 1) if uv else np.tile([.99, .99], (len(a["v"]), 1)); 
            if sg < 0: a = spiegel(a)
            a["v"] = a["v"] + [sg * (np.abs(V[fi, 0]).min() + np.abs(V[fi, 0]).max()) / 2 - sg * .003, y0 - .012, -.027]; return farbig(a, rgb if rgb is not None else (1, 1, 1), ra)
        st = art == "stiefel"; A = [fertig("ober", lambda s, t: (s * .62, t * .72)), fertig("sohle", lambda s, t: (s, .74 + t * .20)), fertig("boden", lambda s, t: (.64 + .36 * s, .72 * t))]; B = [fertig("rand", None, (.05, .026, .014) if st else (.60, .57, .50), .8), fertig("schnuer", None, (.16, .10, .045) if st else (.72, .70, .64), .9)]
        for nm, X in (("schuhe", A), ("teile", B)):
            a = verein_c(*X); b = m.bones["ball_" + q]["head"][1]; k = glatt(b - .035, b + .03, a["v"][:, 1]); a["W"] = np.zeros((len(k), len(m.order))); a["W"][:, m.bi["ball_" + q]] = k; a["W"][:, m.bi["foot_" + q]] = 1 - k; a["mat"] = nm; teile.append(a)
    schuh_bild(w, art); return teile

def handflaechen(m, L=.055):
    V, W = m.V[:m.nb], m.W[:m.nb]; ok = np.zeros(m.nb, bool)
    for q in "lr":
        wr, el = m.bones["hand_" + q]["head"], m.bones["lowerarm_" + q]["head"]; d = (el - wr) / np.linalg.norm(el - wr); s = (V - wr) @ d; ok |= (W[:, [m.bi[b] for b in HAENDE + ["lowerarm_" + q] if b.endswith("_" + q)]].sum(1) > .5) & (s < L)
    i = [k for k, f in enumerate(m.bf) if ok[f].all()]; return i

def handschuhe(m, ziel):
    V, W = m.V[:m.nb], m.W[:m.nb]; ii = handflaechen(m, .062); F = [m.bf[i] for i in ii]; FT = [m.bft[i] for i in ii]; N = normalen(V, np.array(m.bf)); u = np.unique(np.concatenate(F)); mp = -np.ones(m.nb, int); mp[u] = np.arange(len(u)); X = V[u] + N[u] * .0021; stulpe = np.zeros(len(u)); kno = np.zeros(len(u)); rue = np.zeros(len(u)); lg = np.zeros(len(u)); fin = 1 - W[u][:, [m.bi["hand_l"], m.bi["hand_r"], m.bi["lowerarm_l"], m.bi["lowerarm_r"]]].sum(1)
    for q in "lr":
        wr, el, mi, id_, pk, th = (m.bones[b + q]["head"] for b in ("hand_", "lowerarm_", "middle_01_", "index_01_", "pinky_01_", "thumb_01_")); s = np.sign(X[:, 0]) == (-1 if q == "l" else 1); d = (el - wr) / np.linalg.norm(el - wr); a = (X - wr) @ d; stulpe += s * glatt(.004, .05, a); la = (mi - wr) / np.linalg.norm(mi - wr); lg += s * ((X - wr) @ la); qa = pk - id_; nr = np.cross(la, qa); nr /= np.linalg.norm(nr); nr *= -np.sign(nr @ (th - mi)) if abs(nr @ (th - mi)) > .004 else 1
        handn = (N[u] @ nr); rue += s * handn
        for b in ("index", "middle", "ring", "pinky"): c = m.bones[f"{b}_01_{q}"]["head"] + nr * .012; kno = np.maximum(kno, s * np.exp(-(np.linalg.norm(X - c, axis=1) / .0125) ** 4) * glatt(0, .5, handn))
    X = X + N[u] * (.0042 * stulpe + .0045 * kno)[:, None]; f = mp[np.array(F)]; uvc = ziel[np.array(FT)] ; uvc = np.stack([(uvc[..., 0] * 2048 - 1100) / 940, uvc[..., 1] * 2048 / 1844 - (2048 - 1844) / 1844], -1); R = 1024
    ft = np.concatenate([f[:, [0, 1, 2]], f[:, [0, 2, 3]]]); ut = np.concatenate([uvc[:, [0, 1, 2]], uvc[:, [0, 2, 3]]]); im, mk = raster(ut, np.stack([rue, kno, stulpe, lg, fin], 1)[ft], R); im = fuellen(im, mk); ru, kn, su, lgi, fi = (im[..., i] for i in range(5)); r = rausch((R, R), 40, 3, 4); c = np.array([.022, .020, .019]) * (1 + .10 * r[..., None]); k = glatt(-.15, -.35, ru) * (1 - su) * (1 - glatt(.5, .8, fi) * .0); c = c * (1 - k[..., None]) + np.array([.055, .036, .024]) * (1 + .1 * r[..., None]) * k[..., None]; h = np.zeros((R, R)); kk = glatt(.35, .5, kn); c = c * (1 - kk[..., None]) + np.array([.010, .010, .011]) * kk[..., None]; h += .0008 * kk
    e = np.abs(ru + .25) * .012; nah = np.exp(-(e / .0011) ** 2) * (1 - su); h -= .0008 * nah; c *= (1 - .5 * nah)[..., None]; bnd = np.exp(-((su - .30) / .10) ** 6); h += .0010 * bnd; c = c * (1 - .5 * bnd[..., None]) + np.array([.012, .012, .012]) * (.5 * bnd)[..., None]; rip = (1 - kk) * glatt(.2, .6, ru) * glatt(.4, .9, fi) * np.sin(lgi * 1500); h += .0004 * rip
    gy, gx = np.gradient(h, .00028); n = np.stack([-gx, gy, np.ones_like(h)], 2); n /= np.linalg.norm(n, axis=2, keepdims=True); bild(f"{TEX}/fahrer_handschuhe_a.jpg", SRGB(np.clip(c, 0, 1))); bild(f"{TEX}/fahrer_handschuhe_n.jpg", n * .5 + .5); bild(f"{TEX}/fahrer_handschuhe_m.png", np.stack([np.clip(1 - .3 * nah, 0, 1)] * 2 + [np.clip(.62 - .22 * kk + .12 * k, 0, 1), np.clip(1 - .5 * kk, .5, 1)], 2)); return dict(v=X, f=f, uvc=uvc, W=vier(m.W[u]), mat="handschuhe")


def saumwulst(bl, linien, r, k=6):
    """Umgeschlagene Kante: duenner Wulst entlang offener Raender -> (Netz stehend, Punkte sitzend)"""
    ms, v1 = [], []; N0 = bl.hn(bl.X0); N1 = bl.hn(bl.X1) if bl.X1 is not None else None
    for g, zu in linien:
        g = np.asarray(g)[::2] if len(g) % 2 else np.asarray(g); pr = kreis(r, k); a = schlauch(bl.X0[g], pr, oben=lambda p: N0[g], zu=zu); uv = bl.AT[g] / bl.M; a["uv"] = np.repeat(uv, k + 1, 0); ms.append(a)
        if N1 is not None: v1.append(schlauch(bl.X1[g], pr, oben=lambda p: N1[g], zu=zu)["v"])
        a["v"] = a["v"] - np.repeat(N0[g], k + 1, 0) * r * .7
        if N1 is not None: v1[-1] = v1[-1] - np.repeat(N1[g], k + 1, 0) * r * .7
    q = [dict(m, f=np.asarray(m["f"])) for m in ms]; o = 0; F = []
    for m in q: F.append(m["f"] + o); o += len(m["v"])
    return dict(v=np.concatenate([m["v"] for m in q]), f=np.concatenate(F), uv=np.concatenate([m["uv"] for m in q]), n=np.concatenate([m["n"] for m in q])), (np.concatenate(v1) if v1 else None)


# ================================================================ Blender-Szene und Export
class Szene:
    def __init__(s, m):
        import bpy
        s.bpy, s.m = bpy, m; bpy.ops.wm.read_factory_settings(use_empty=True); a = bpy.data.armatures.new("Skelett"); s.arm = bpy.data.objects.new("Skelett", a); bpy.context.scene.collection.objects.link(s.arm); bpy.context.view_layer.objects.active = s.arm; bpy.ops.object.mode_set(mode="EDIT"); s.mats = {}
        for b in m.order:
            B = m.bones[b]; e = a.edit_bones.new(b); e.head = B["head"]; e.tail = B["tail"]; e.roll = 0
            if B["parent"]: e.parent = a.edit_bones[B["parent"]]
        bpy.ops.object.mode_set(mode="OBJECT")
    def mat(s, n):
        if n not in s.mats: k = s.bpy.data.materials.new(n); k.use_nodes = True; k.use_backface_culling = False; s.mats[n] = k
        return s.mats[n]
    def netz(s, name, teile, morphs=()):
        """teile: Liste dict(v, f, uv je Punkt | uvc je Ecke, W, mat, [n], [col], [mo {name: v}])"""
        bpy = s.bpy; V, F, UV, MI, W, C, NO, o = [], [], [], [], [], [], [], 0; M = {k: [] for k in morphs}; mats = []; hatn = []
        for t in teile:
            f = np.asarray(t["f"]); uvc = t["uvc"] if "uvc" in t else t["uv"][f]
            if t["mat"] not in mats: mats.append(t["mat"])
            for a, b in zip(f, uvc):
                k = [i for i in range(len(a)) if a[i] != a[i - 1]]
                if len(set(a[k])) < 3: continue
                F.append([int(x) + o for x in a[k]]); UV.append(b[k]); MI.append(mats.index(t["mat"]))
            n = len(t["v"]); V.append(t["v"]); W.append(t["W"]); C.append(t.get("col", np.tile([0, 0, 0, 1.], (n, 1)))); NO.append(t.get("n", np.zeros((n, 3)))); hatn.append(np.full(n, "n" in t)); o += n
            for k in morphs: M[k].append(t.get("mo", {}).get(k, t["v"]))
        V = np.concatenate(V); me = bpy.data.meshes.new(name); me.from_pydata(V.tolist(), [], F); assert len(me.polygons) == len(F), (name, len(me.polygons), len(F))
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.concatenate(UV).astype(np.float32).ravel()); me.polygons.foreach_set("material_index", np.array(MI, np.int32)); me.polygons.foreach_set("use_smooth", np.ones(len(F), bool)); c = me.color_attributes.new("Farbe", "FLOAT_COLOR", "POINT"); c.data.foreach_set("color", np.concatenate(C).astype(np.float32).ravel()); me.color_attributes.active_color = c
        for k in mats: me.materials.append(s.mat(k))
        me.update(); ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); hn = np.concatenate(hatn)
        if hn.any():
            N = np.concatenate(NO); vn = np.zeros((len(V), 3), np.float32); me.vertices.foreach_get("normal", vn.ravel()) if False else None; vn = np.array([v.normal[:] for v in me.vertices]); N = np.where(hn[:, None], N, vn); me.normals_split_custom_set_from_vertices(N.tolist())
        W = np.concatenate(W)
        for i, b in enumerate(s.m.order):
            j = np.nonzero(W[:, i] > .004)[0]
            if len(j):
                g = ob.vertex_groups.new(name=b)
                for q in j: g.add([int(q)], float(W[q, i]), "REPLACE")
        ob.parent = s.arm; ob.modifiers.new("Skelett", "ARMATURE").object = s.arm
        if morphs:
            ob.shape_key_add(name="Basis")
            for k in morphs: sk = ob.shape_key_add(name=k); sk.data.foreach_set("co", np.concatenate(M[k]).astype(np.float32).ravel())
        print(f"   {name}: {len(V)} Punkte, {sum(len(f) - 2 for f in F)} Dreiecke, {mats}"); s.tris = getattr(s, "tris", 0) + sum(len(f) - 2 for f in F); return ob
    def export(s, pfad):
        s.bpy.ops.export_scene.gltf(filepath=pfad, export_format="GLB", export_yup=True, export_apply=False, export_skins=True, export_morph=True, export_morph_normal=True, export_morph_tangent=False, export_tangents=False, export_normals=True, export_texcoords=True, export_materials="EXPORT", export_image_format="NONE", export_animations=False, export_all_influences=False, export_influence_nb=4, export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True, export_def_bones=False, export_rest_position_armature=True)
        print(pfad, os.path.getsize(pfad) // 1024, "KB,", s.tris, "Dreiecke gesamt (alle Varianten)")


def detailbilder():
    """Kachelbare Feinstruktur je Stoff: RG = Normale, B = Helligkeit relativ, A = Rauheit relativ"""
    ph = os.path.join(ZIEL, "../../textures/ph")
    def pack(n, nor, lum, ro): lum = lum / lum.mean() * .5; bild(f"{TEX}/detail_{n}.png", np.dstack([nor[..., :2], np.clip(lum, 0, 1), np.clip(ro / ro.mean() * .5, 0, 1)]))
    rd = lambda n, k: np.asarray(Image.open(f"{ph}/{n}/{k}.jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS), np.float32) / 255
    for n, q in (("denim", "denim_fabric"), ("leder", "brown_leather")):
        d = rd(q, "diff") ** 2.2; l = d.mean(2); gf = lambda a, s: gaussian_filter(a, s, mode="wrap"); l = l / gf(l, 120) ; pack(n, rd(q, "nor_gl"), l, rd(q, "arm")[..., 1])
    # Trikot (Hoodie) und Nylon-Satin prozedural, kachelbar
    n = 512; y, x = np.mgrid[0:n, 0:n]; k = 48; xx = (x * k / n) % 1; yy = (y * k / n + .35 * np.abs(xx - .5) * 2) % 1; m = np.clip(1 - ((xx - .5) / .46) ** 2, 0, 1) ** .7 * (.55 + .45 * np.sin(np.pi * yy) ** .6); rg = np.random.default_rng(1); fus = gaussian_filter(rg.normal(size=(n, n)), 1.2, mode="wrap"); fus /= fus.std(); m = m + .10 * fus; gy, gx = np.gradient(np.pad(m, 1, mode="wrap")); gx, gy = gx[1:-1, 1:-1] * 3.2, gy[1:-1, 1:-1] * 3.2; nn = np.stack([-gx, gy, np.ones_like(gx)], 2); nn /= np.linalg.norm(nn, axis=2, keepdims=True); pack("trikot", nn * .5 + .5, .75 + .35 * m, 1 + .05 * m)
    k = 96; w1 = np.sin(np.pi * x * k / n) ** 2; w2 = np.sin(np.pi * y * k / n) ** 2; ch = ((np.floor(x * k / n) + 2 * np.floor(y * k / n)) % 5 == 0); m = np.where(ch, w2, w1) + .06 * fus; gy, gx = np.gradient(np.pad(m, 1, mode="wrap")); gx, gy = gx[1:-1, 1:-1] * .55, gy[1:-1, 1:-1] * .55; nn = np.stack([-gx, gy, np.ones_like(gx)], 2); nn /= np.linalg.norm(nn, axis=2, keepdims=True); pack("nylon", nn * .5 + .5, .9 + .15 * m, 1 - .1 * m)
    # Poren
    p = np.random.default_rng(4).normal(size=(n, n)); a = gaussian_filter(p, 2.0, mode="wrap"); b = gaussian_filter(p[::-1], 5.0, mode="wrap"); h = np.clip(a / a.std(), -2, .6) * .7 + b / b.std() * .5; gy, gx = np.gradient(np.pad(h, 1, mode="wrap")); gx, gy = gx[1:-1, 1:-1] * .55, gy[1:-1, 1:-1] * .55; nn = np.stack([-gx, gy, np.ones_like(gx)], 2); nn /= np.linalg.norm(nn, axis=2, keepdims=True); pack("haut", nn * .5 + .5, 1 + .05 * h, 1 - .06 * h)
    A, C = T_.straehnen_textur(); bild(TEX + "/haar.png", np.dstack([C, C * 0 + .5, C * 0, A]))


def bau(w):
    os.makedirs(TEX, exist_ok=True)
    if not os.path.exists(TEX + "/haar.png"): detailbilder()
    if not os.path.exists(TEX + "/auge_a.jpg"): augenbild()
    m = Mensch(SPEC[w]); gew = koerpergewichte(m); V, W, NV = m.V[:m.nb], m.W[:m.nb], normalen(m.V[:m.nb], np.array(m.bf)); p0 = Pose(m); ruhe_normalen(m, p0); p1 = sitzpose(m, w); s = Szene(m); nz = m.bones["neck_01"]["head"][2]; e = (m.joints["joint-l-eye"] + m.joints["joint-r-eye"]) / 2; kc = e + [0, -.088, .012]; MO = list(MORPHS)
    # --- Kleidung
    bj = (jacke_fahrer if w == "fahrer" else jacke_leonie)(m, gew); bh = jeans(m, w, gew); bk = kapuze_b(m, w, gew); print("Kleidung fertig")
    def kleid(bl, name, mat, wulst, wind):
        d = p1.unskin(bl.v1, bl.W); mm = [dict(v=bl.v0, f=bl.f, uvc=bl.uvc, W=bl.W, mat=mat, col=wind(bl.v0), mo=dict(sitz=d))]; q, x1 = saumwulst(bl, *wulst); T = cKDTree(bl.v0); i = T.query(q["v"])[1]; ww = bl.W[i]; q.update(W=ww, mat=mat, col=wind(q["v"]), mo=dict(sitz=p1.unskin(x1, ww))); q.pop("n"); mm.append(q); s.netz(name, mm, ["sitz"])
    P = bj.P; ring = lambda a, b: np.r_[a, b[::-1]]; hem = bj.v0[:, 2].min(); wj = lambda v: np.stack([np.clip(glatt(hem + .22, hem, v[:, 2]) * .8 + .22 * (np.abs(v[:, 0]) > .27), 0, 1), 0 * v[:, 0], 0 * v[:, 0], 1 + 0 * v[:, 0]], 1)
    kleid(bj, "jacke", "jacke", ([(np.r_[P["vl"][0][::-1], P["hl"][0], P["hr"][0][::-1], P["vr"][0]], False), (P["al"][-1], True), (P["ar"][-1], True), (P["kr"][-1], False)], .0034 if w == "leonie" else .0024), wj); P = bh.P
    kleid(bh, "hose", "hose", ([(ring(P["v" + q][0], P["h" + q][0]), True) for q in "lr"], .0022), lambda v: np.stack([.30 * glatt(.45, .1, v[:, 2]), 0 * v[:, 0], 0 * v[:, 0], 1 + 0 * v[:, 0]], 1))
    P = bk.P["k"]; q, _ = saumwulst(bk, [(P[:, 0], False), (P[:, -1], False)], .0042); q["W"] = bk.W[cKDTree(bk.v0).query(q["v"])[1]]; q["mat"] = "kapuze"; q.pop("n"); wk = lambda v: np.stack([glatt(.02, .22, nz + .04 - v[:, 2]) * .9, 0 * v[:, 0], 0 * v[:, 0], 1 + 0 * v[:, 0]], 1); b = bib(m, .0065, huelle(m, .010 if w == "leonie" else .002)); b["mat"] = "kapuze"; b["col"] = wk(b["v"]) * [0, 1, 1, 1]
    # Socken
    so = [f for f in m.bf if (V[f][:, 2] > .035).all() and (V[f][:, 2] < .20).all() and (np.abs(V[f][:, 0]) > .05).all()]; u = np.unique(so); mp = -np.ones(m.nb, int); mp[u] = np.arange(len(u)); sk = dict(v=V[u] + NV[u] * .0025, f=mp[np.array(so)], uv=np.stack([V[u][:, 0] + .5, V[u][:, 2] + .3], 1), W=vier(W[u]), mat="kapuze", col=np.tile([0, 0, 0, 1.], (len(u), 1)))
    s.netz("kapuze", [dict(v=bk.v0, f=bk.f, uvc=bk.uvc, W=bk.W, mat="kapuze", col=wk(bk.v0)), dict(q, col=wk(q["v"])), b, sk])
    # --- Kopf (+ Haende bei Leonie)
    hk = W[:, m.bi["head"]] + W[:, m.bi["neck_01"]]; kf = [i for i, f in enumerate(m.bf) if (V[f][:, 2] > nz - .055).all() and (np.abs(V[f][:, 0]) < .115).all() and (hk[f] > .12).any()]; hf = handflaechen(m) if w == "leonie" else []; al = kf + hf + ([] if w == "leonie" else handflaechen(m)); ziel = hautbilder(m, w, [m.bf[i] for i in al], [m.bft[i] for i in al]); ii = kf + hf; F = np.array([m.bf[i] for i in ii]); FT = np.array([m.bft[i] for i in ii]); u = np.unique(F); mp = -np.ones(m.nb, int); mp[u] = np.arange(len(u)); D = {k: m.gesicht(MORPHS[k]) for k in MO}
    teile = [dict(v=V[u], f=mp[F], uvc=ziel[FT], W=vier(W[u]), mat="haut", mo={k: V[u] + m.dwelt(D[k][u]) for k in MO})]; kw = np.zeros((1, len(m.order))); kw[0, m.bi["head"]] = 1
    def anhang(a, mat, mo=None, **x): a = dict(a, W=np.repeat(kw, len(a["v"]), 0), mat=mat, **x); a["mo"] = mo or {}; teile.append(a)
    for j in ("joint-l-eye", "joint-r-eye"): anhang(auge(m.joints[j] + [0, .0004, 0]), "auge")
    br = brauen(m, w); TV = cKDTree(V); dd, i4 = TV.query(br["v"], k=4); qq = 1 / (dd + 1e-3); qq /= qq.sum(1, keepdims=True); anhang(br, "brauen", {k: br["v"] + (m.dwelt(D[k][i4]) * qq[..., None]).sum(1) for k in MO})
    lp = m.proxy(SYS + "/eyelashes/eyelashes01/eyelashes01.mhclo"); lf = np.array([f if len(f) == 4 else f + f[-1:] for f in lp["f"]]); lt = np.array([f if len(f) == 4 else f + f[-1:] for f in lp["ft"]]); a = dict(v=lp["v"], f=lf, uvc=lp["vt"][lt], W=np.repeat(kw, len(lp["v"]), 0), mat="wimpern", mo={k: lp["v"] + m.dwelt(lp["fit"](D[k])) for k in MO}); teile.append(a)
    im = Image.open(SYS + "/eyelashes/eyelashes01/eyelashes01.png").convert("RGBA").resize((512, 512)); bild(TEX + "/wimpern.png", np.asarray(im, np.float32) / 255)
    # Zaehne: verdichten auf wenige Dreiecke
    tp = m.proxy(SYS + "/teeth/teeth_base/teeth_base.mhclo"); zf, zv, zi = dezimiere(tp, .16); zd = {k: m.dwelt(tp["fit"](D[k]))[zi] for k in MO}; teile.append(dict(v=zv, f=zf[0], uvc=zf[1], W=np.repeat(kw, len(zv), 0), mat="zaehne", mo={k: zv + zd[k] for k in MO})); bild(TEX + "/zaehne_a.jpg", np.asarray(Image.open(SYS + "/teeth/teeth_base/teeth.png").convert("RGB").resize((512, 512), Image.LANCZOS), np.float32) / 255)
    s.netz("koerper", teile, MO)
    if w == "fahrer": g = handschuhe(m, ziel); s.netz("handschuhe", [g])
    sh = schuhe(m, w); s.netz("schuhe", sh)
    # --- Helme
    def kopfteil(a, mat): a = dreiecke(a); return dict(a, v=a["v"] + kc, W=np.repeat(kw, len(a["v"]), 0), mat=mat)
    gummi, stoff_, chrom = ((.012, .012, .013), .55), ((.020, .019, .020), .95), ((.70, .68, .64), .12, True)
    for art in (("integral", "jet") if w == "fahrer" else ("jet",)):
        h = T_.helm(art); helm_bild(w, art, h); lack = "helm_" + art; X = [farbig(h["rand"], *(gummi if art == "integral" else ((.075, .036, .018), .6))), farbig(h["futter"], *stoff_)] + ([farbig(h["knopf"], *chrom)] if "knopf" in h else []); s.netz("helm_" + art, [kopfteil(h["lack"], lack), kopfteil(verein_c(*X), "teile")] + ([kopfteil(h["visier"], "visier")] if "visier" in h else []))
        if art == "jet": b = T_.brille(T_.jet_r); s.netz("brille", [kopfteil(verein_c(farbig(b["rahmen"], (.070, .034, .018), .5), farbig(b["band"], (.028, .024, .021), .9)), "teile"), kopfteil(b["glas"], "glas")])
    # --- Haare
    if w == "leonie":
        a = haar_leonie(m, bj, bk); a["mat"] = "haar"; s.netz("haar_offen", [a]); a = haar_leonie(m, bj, bk, helm_unten=-.108); a["mat"] = "haar"; s.netz("haar_helm", [a])
    else: a = haar_fahrer(m); a["mat"] = "haar"; s.netz("haar_offen", [a])
    s.export(f"{ZIEL}/{w}.glb")
    json.dump(dict(hoehe=SPEC[w]["height"], sohle=.027, kopf=[float(x) for x in kc], auge=[float(x) for x in e], sitz_becken=float((m.bones["thigh_l"]["head"][2] - m.bones["pelvis"]["head"][2]))), open(f"{ZIEL}/{w}.json", "w"))


def dezimiere(p, r):
    import bpy
    me = bpy.data.meshes.new("d"); me.from_pydata(p["v"].tolist(), [], p["f"]); l = me.uv_layers.new(name="UVMap"); l.data.foreach_set("uv", p["vt"][[i for f in p["ft"] for i in f]].astype(np.float32).ravel()); o = bpy.data.objects.new("d", me); bpy.context.scene.collection.objects.link(o); d = o.modifiers.new("d", "DECIMATE"); d.ratio = r; d.use_collapse_triangulate = True; dg = bpy.context.evaluated_depsgraph_get(); x = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); v = np.array([q.co[:] for q in x.vertices]); f = np.array([q.vertices[:] for q in x.polygons]); uv = np.array([q.uv[:] for q in x.uv_layers[0].data])[np.array([q.loop_indices[:] for q in x.polygons])]; bpy.data.objects.remove(o); return (f, uv), v, cKDTree(p["v"]).query(v)[1]
