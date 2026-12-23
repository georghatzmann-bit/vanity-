"""Koerper, Gesicht, Skelett und Gewichte (Quelle: MakeHuman/MPFB-Grundmesh hm08 + Zielformen + CC0-Haeute).
Koordinaten hier immer Blender: +Y = vorwaerts, Z = hoch, Meter, Fuesse auf z = 0. links = -X."""
import gzip, json, os, glob
import numpy as np

S = os.environ.get("ZT_FIG", "/tmp/claude-0/s/774785565310/scratchpad/figuren")
DL = S + "/dl/x"
TG = DL + "/mpfb/data/targets"
FU = DL + "/faceunits01/targets/faceunits"
SYS = DL + "/makehuman_system_assets"
QUELLEN = {  # Zielordner -> URL (alle CC0)
    "mpfb": "https://extensions.blender.org/download/sha256:c075b3e9b94b8e5556a5f03f4653602d02ea306de08126e8f55ed6dee28a2dad/add-on-mpfb-v2.0.18.zip",
    "makehuman_system_assets": "https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip",
    "skins01": "https://files.makehumancommunity.org/asset_packs/skins01/skins01_cc0.zip",
    "skins02": "https://files.makehumancommunity.org/asset_packs/skins02/skins02_cc0.zip",
    "eyebrows01": "https://files.makehumancommunity.org/asset_packs/eyebrows01/eyebrows01_cc0.zip",
    "eyelashes01": "https://files.makehumancommunity.org/asset_packs/eyelashes01/eyelashes01_cc0.zip",
    "faceunits01": "https://files.makehumancommunity.org/functional/faceunits01.zip",
}


def laden():
    """Rohdaten holen, falls sie fehlen."""
    import subprocess, zipfile
    for k, u in QUELLEN.items():
        d = f"{DL}/{k}"
        if os.path.isdir(d): continue
        os.makedirs(d, exist_ok=True); z = f"{S}/dl/{k}.zip"
        if not os.path.exists(z): subprocess.check_call(["curl", "-sSfL", "-o", z, u])
        zipfile.ZipFile(z).extractall(d); print("geladen", k)


def obj(path):
    """OBJ -> dict(v, vt, f [Listen], ft, g Gruppenname je Flaeche)"""
    v, vt, f, ft, g, cur = [], [], [], [], [], ""
    for l in open(path, errors="ignore"):
        t = l.split()
        if not t: continue
        if t[0] == "v": v.append([float(x) for x in t[1:4]])
        elif t[0] == "vt": vt.append([float(x) for x in t[1:3]])
        elif t[0] == "g": cur = " ".join(t[1:])
        elif t[0] == "f":
            p = [x.split("/") for x in t[1:]]
            f.append([int(x[0]) - 1 for x in p]); ft.append([int(x[1]) - 1 if len(x) > 1 and x[1] else 0 for x in p]); g.append(cur)
    return dict(v=np.array(v), vt=np.array(vt) if vt else np.zeros((1, 2)), f=f, ft=ft, g=g)


def ziel(path, n):
    """Zielform lesen -> n x 3 Verschiebungen (Dezimeter, MH-Achsen)"""
    d = np.zeros((n, 3)); o = gzip.open(path, "rt") if path.endswith(".gz") else open(path)
    for l in o:
        if l[0] == "#" or not l.strip(): continue
        a = l.split(); d[int(a[0])] += [float(a[1]), float(a[2]), float(a[3])]
    return d


def bl(p):
    """MH (dm, y hoch, schaut +z) -> Blender (m, z hoch, schaut +y)"""
    p = np.asarray(p); return np.stack([-p[..., 0], p[..., 2], p[..., 1]], -1) * .1


class Mensch:
    def __init__(s, spec):
        b = obj(DL + "/mpfb/data/3dobjs/base.obj"); s.base = b; n = len(b["v"]); s.n = n
        V = b["v"].copy(); g = spec["gender"]
        def t(p, w):
            nonlocal V
            q = p if p.startswith("/") else f"{TG}/{p}.target.gz"
            if w and os.path.exists(q): V = V + w * ziel(q, n)
            elif w and not p.startswith("breast"): print("Zielform fehlt:", p)
        t(f"macrodetails/caucasian-{g}-young", 1)
        for m, wm in (("minmuscle", max(0, 1 - 2 * spec["muscle"])), ("averagemuscle", 1 - abs(2 * spec["muscle"] - 1)), ("maxmuscle", max(0, 2 * spec["muscle"] - 1))):
            for q, wq in (("minweight", max(0, 1 - 2 * spec["weight"])), ("averageweight", 1 - abs(2 * spec["weight"] - 1)), ("maxweight", max(0, 2 * spec["weight"] - 1))):
                if wm * wq < 1e-4: continue
                t(f"macrodetails/universal-{g}-young-{m}-{q}", wm * wq)
                t(f"macrodetails/proportions/{g}-young-{m}-{q}-idealproportions", wm * wq * spec.get("ideal", .5))
                if g == "female": t(f"breast/female-young-{m}-{q}-{spec['cup']}-averagefirmness", wm * wq * spec.get("cupw", 1.0))
        for k, w in spec["details"].items(): t(k, w)
        s.Vmh = V; s.spec = spec
        # Groesse
        body = np.array([i for i, x in enumerate(b["g"]) if x == "body"]); s.bf = [b["f"][i] for i in body]; s.bft = [b["ft"][i] for i in body]
        s.nb = 1 + max(max(f) for f in s.bf); h = V[:s.nb, 1].max() - V[:s.nb, 1].min(); s.k = spec["height"] * 10 / h
        s.y0 = V[:s.nb, 1].min(); s.V = s.welt(V)
        s.rig(); s.gewichte()

    def welt(s, p):
        p = np.array(p, float); p[..., 1] -= s.y0; return bl(p * s.k)

    def dwelt(s, d): return bl(np.asarray(d) * s.k)

    def rig(s):
        r = json.load(open(DL + "/mpfb/data/rigs/standard/rig.game_engine.json")); r = r.get("bones", r); b = s.base
        cubes = {}
        for f, g in zip(b["f"], b["g"]):
            if g.startswith("joint-"): cubes.setdefault(g, set()).update(f)
        c = {k: s.V[list(v)].mean(0) for k, v in cubes.items()}; s.joints = c
        s.bones = {}
        for k, v in r.items():
            if k == "Root": continue
            p = v["parent"]; s.bones[k] = dict(head=c[v["head"]["cube_name"]], tail=c[v["tail"]["cube_name"]], parent=None if p in ("Root", "", None) else p)
        s.order = []
        def rec(p):
            for k in s.bones:
                if s.bones[k]["parent"] == p: s.order.append(k); rec(k)
        rec(None)

    def gewichte(s):
        w = json.load(open(DL + "/mpfb/data/rigs/standard/weights.game_engine.json"))["weights"]; s.bi = {k: i for i, k in enumerate(s.order)}
        W = np.zeros((s.n, len(s.order)))
        for k, l in w.items():
            if k in s.bi:
                for i, x in l: W[i, s.bi[k]] = x
        W /= np.maximum(W.sum(1, keepdims=True), 1e-9); s.W = W

    def proxy(s, mhclo):
        """Zubehoer (Augen, Brauen, Zaehne) an dieses Gesicht anpassen -> dict(v, f, ft, vt, W, ref)"""
        d = os.path.dirname(mhclo); rows, sc, o, on = [], np.ones(3), None, False
        for l in open(mhclo, errors="ignore"):
            a = l.split()
            if not a or a[0][0] == "#": continue
            if a[0] == "obj_file": o = " ".join(a[1:])
            elif a[0] in ("x_scale", "y_scale", "z_scale"):
                ax = "xyz".index(a[0][0]); sc[ax] = abs(s.Vmh[int(a[1]), ax] - s.Vmh[int(a[2]), ax]) / float(a[3])
            elif a[0] == "verts": on = True
            elif on:
                try: rows.append([float(x) for x in a])
                except ValueError: on = False
        idx, wt, of = [], [], []
        for r in rows:
            if len(r) == 1: idx.append([int(r[0])] * 3); wt.append([1, 0, 0]); of.append([0, 0, 0])
            elif len(r) >= 9: idx.append([int(x) for x in r[:3]]); wt.append(r[3:6]); of.append(r[6:9])
        idx = np.array(idx); wt = np.array(wt); of = np.array(of) * sc
        m = obj(f"{d}/{o}"); k = len(m["v"]); idx, wt, of = idx[:k], wt[:k], of[:k]
        def fit(V): return (V[idx] * wt[..., None]).sum(1) + of
        m["vmh"] = fit(s.Vmh); m["v"] = s.welt(m["vmh"]); m["W"] = (s.W[idx] * wt[..., None]).sum(1); m["W"] /= np.maximum(m["W"].sum(1, keepdims=True), 1e-9)
        m["fit"] = lambda D: (D[idx] * wt[..., None]).sum(1)  # Verschiebungen uebertragen
        return m

    def gesicht(s, mix):
        """Mischung aus ARKit-Gesichtseinheiten -> Verschiebung (MH dm) fuer alle Grundpunkte"""
        D = np.zeros((s.n, 3))
        for k, w in mix.items(): D += w * ziel(f"{FU}/{k}.target", s.n)
        return D


LR = lambda k, w: {k + "Left": w, k + "Right": w}
MORPHS = {
    "blinzeln": {**LR("eyeBlink", 1.0)},
    "laecheln": {**LR("mouthSmile", .75), **LR("cheekSquint", .55), **LR("eyeSquint", .3), **LR("mouthDimple", .3), **LR("mouthUpperUp", .22)},
    "staunen": {"jawOpen": .45, "browInnerUp": .9, **LR("browOuterUp", .8), **LR("eyeWide", .8), "mouthFunnel": .35},
    "schreien": {"jawOpen": .95, **LR("mouthUpperUp", .5), **LR("mouthLowerDown", .45), **LR("mouthSmile", .35), **LR("cheekSquint", .6), **LR("eyeSquint", .45), **LR("browOuterUp", .3)},
    "boese": {**LR("browDown", 1.0), **LR("mouthFrown", .6), **LR("noseSneer", .4), **LR("eyeSquint", .4)},
}
E = "eyes/l-eye-", "eyes/r-eye-"
def beide(p, w): return {f"eyes/l-eye-{p}": w, f"eyes/r-eye-{p}": w}
def wange(p, w): return {f"cheek/l-cheek-{p}": w, f"cheek/r-cheek-{p}": w}

SPEC = {
    "leonie": dict(gender="female", height=1.68, muscle=.5, weight=.44, ideal=.45, cup="averagecup", cupw=.5, details={
        "head/head-oval": .45, "nose/nose-scale-horiz-decr": .35, "nose/nose-point-up": .35, "nose/nose-scale-vert-decr": .2, "nose/nose-hump-decr": .35, "nose/nose-point-width-decr": .2, "nose/nose-width1-decr": .3,
        **beide("scale-incr", .16), **beide("height2-incr", .2), **beide("corner2-up", .22), **beide("bag-decr", .5),
        "mouth/mouth-lowerlip-volume-incr": .3, "mouth/mouth-upperlip-volume-incr": .28, "mouth/mouth-angles-up": .3, "mouth/mouth-cupidsbow-incr": .25,
        "chin/chin-width-decr": .22, "chin/chin-height-decr": .15, "chin/chin-triangle": .15, **wange("bones-incr", .3), **wange("volume-incr", .18), "neck/neck-scale-horiz-decr": .2}),
    "fahrer": dict(gender="male", height=1.80, muscle=.55, weight=.45, ideal=.5, details={
        "head/head-rectangular": .2, "nose/nose-scale-horiz-decr": .15, "nose/nose-hump-incr": .12, "chin/chin-jaw-drop-decr": .1, "chin/chin-width-incr": .15, **wange("bones-incr", .25), **beide("height2-incr", .12), **beide("bag-decr", .4), "mouth/mouth-angles-up": .2}),
}
