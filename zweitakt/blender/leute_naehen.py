#!/usr/bin/env python3
"""GENAEHTE KLEIDUNG fuer die Leute im Ort (passanten.py, gaeste.py). Schnittmuster aus figuren_kleidung.py, Stoff faellt in der Simulation (figuren_stoff.py) am Koerper der Person:
so entstehen echte Falten an Ellbogen, Bund und Knie. Danach malt dieses Skript Stoff, Naehte, Taschen und Knoepfe und rechnet Falten als Relief aus.
Aufruf: python3 blender/leute_naehen.py [name ...]      Stoffsimulation, je Person 1 bis 3 Minuten, Zwischenspeicher $ZT_LEUTE (sonst neben dem Figuren-Ordner)
Benutzt wird es von passanten.py: kleid(name, m) -> dict(teile=[(V, T, UV je Ecke 0..1, W ueber m.order, N)], farbe, relief, rauh, zone) alles auf einem Blatt 1024 x 1024
zone: 1 = Oberteil, .5 = Hose, 0 = Knoepfe, Reissverschluss, Aufnaeher (die faerbt das Spiel nicht um)"""
import os, sys, json, time
os.environ.setdefault("NUMBA_NUM_THREADS", "2")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, cv2
import figuren_koerper as KO, figuren as FG
from figuren_stoff import wolke, normalen
from figuren_kleidung import jacke, hose, kapuze, huelle, bund_pins, glatt
CA = os.environ.get("ZT_LEUTE", KO.S + "/../leute_fig"); H = .0100
A3 = lambda *x: np.array(x, float)

# Schnitte. W = halbe Weite in m, lang ab Halsansatz, A = halbe Armlochweite. art = Bemalung unten
from scipy.spatial import cKDTree
def J(W, lang, A=.235, aermel=.53, cuff=.25, kragen=.0, **k): return dict(dict(W=W, lang=lang, A=A, aermel=aermel, cuff=cuff, zip=1.0, kragen=kragen, kragen_k=(0, 0, .2, 1.0), hoch=.05, h=H, k=(0, 0, .35, 14.)), **k)
def B(bund, huefte, schenkel, knie, saum, stau=.02, **k): return dict(dict(bund=bund, huefte=huefte, schenkel=schenkel, knie=knie, saum=saum, stau=stau, h=H, k=(0, 0, .4, 22.)), **k)
NAHT = dict(
    jeans=dict(j=J(.585, .74, .238, .535, .235, .046, saum=1.0), b=B(.84, 1.06, .62, .45, .385), o="hemd", u="jeans"),
    pulli=dict(j=J(.600, .66, .250, .56, .235, .0, rib=.80, ribh=.06), b=B(.84, 1.06, .62, .45, .385), o="hoodie", u="jeans", kapuze=.030, th=.008),
    opa=dict(j=J(.640, .68, .250, .515, .250, .046, saum=.93), b=B(1.00, 1.16, .66, .50, .43), o="blouson", u="tuch", th=.009),
    studentin=dict(j=J(.560, .64, .240, .53, .215, .0, rib=.80, ribh=.06), b=B(.76, 1.04, .64, .52, .48, .03), o="hoodie", u="jeans", kapuze=.022, th=.008),
    oma=dict(j=J(.600, .80, .225, .475, .235, .040), b=B(.98, 1.14, .64, .48, .41), o="mantel", u="tuch", th=.009),
    laeuferin=dict(j=J(.465, .62, .190, .515, .185, .044, saum=.92, pulli=.002), b=B(.70, .93, .535, .355, .245, .0), o="sport", u="tight", th=.0045),
    kundin=dict(j=J(.545, .80, .222, .500, .225, .044), b=B(.74, .98, .56, .39, .31, .01), o="regen", u="jeans", th=.009),
    handwerker=dict(j=J(.605, .66, .245, .53, .250, .046, saum=.97), b=B(.90, 1.12, .68, .52, .45, .03), o="arbeit", u="arbeit", th=.009),
    stepp=dict(j=J(.600, .66, .245, .54, .240, .048, saum=.95), b=B(.88, 1.08, .62, .46, .39), o="stepp", u="chino", th=.016),
    cargo=dict(j=J(.610, .67, .250, .56, .235, .0, rib=.82, ribh=.055), b=B(.84, 1.10, .70, .54, .42, .05), o="pullover", u="cargo", th=.008),
    bomber=dict(j=J(.610, .63, .250, .56, .235, .036, rib=.80, ribh=.06), b=B(.80, 1.02, .59, .42, .35, .03), o="blouson", u="jeans", th=.012),
    wanderin=dict(j=J(.545, .67, .222, .50, .230, .046, saum=.96), b=B(.86, 1.06, .62, .46, .40), o="regen", u="cargo", th=.009),
    mutter=dict(j=J(.560, .76, .228, .505, .225, .050, saum=.97), b=B(.80, 1.04, .59, .41, .33, .01), o="stepp", u="jeans", th=.017),
    dicker=dict(j=J(.690, .72, .255, .250, .400, .0, pulli=.003), b=B(1.10, 1.24, .72, .53, .44, .02), o="shirt", u="jeans", th=.006),
)
def koerper(name):
    import passanten as P
    return KO.Mensch(P.LEUTE[name][0])

def naehen(name, m=None):
    """Hose und Oberteil am stehenden Koerper fallen lassen (wie figuren.stoff, aber ohne Sitzhaltung)"""
    os.makedirs(CA, exist_ok=True); m = m or koerper(name); K = NAHT[name]; V = m.V[:m.nb]; gew = FG.koerpergewichte(m); P, N = wolke(V, m.bf); WP = gew(P, k=4); t = time.time()
    fus = WP[:, [m.bi[b] for b in ("foot_l", "foot_r", "ball_l", "ball_r")]].sum(1); P = P + N * (.012 * glatt(.2, .8, fus))[:, None]; hand = WP[:, [m.bi[b] for b in FG.HANDK + ["hand_l", "hand_r"]]].sum(1); P -= N * (.004 * hand)[:, None]
    ruhe = lambda k: (P, N, None); sich = lambda n, S, X: np.savez(f"{CA}/{name}_{n}", X0=X, UV=S.UV, wurzel=S.wurzel, info=json.dumps({k: v for k, v in S.info.items() if not isinstance(v, np.ndarray)}), teile=json.dumps({k: [int(g[0, 0]), *g.shape] for k, g in S.P.items()}))
    b = hose(m, **K["b"]); b.lauf(30, ruhe, naehen=25, th=.004, g=2.0, daempf=.97, mu=.5, pins=bund_pins(m, b)); b.lauf(26, ruhe, th=.004, mu=.6, pins=bund_pins(m, b)); h0 = b.verschweissen(b.X); sich("hose", b, h0); print(name, "Hose", round(time.time() - t), "s", flush=True)
    # Linke und rechte Schnittteile sind gespiegelt: Normalen am Koerper ausrichten, sonst zieht es den Saum in die Hose (Knoten vorn)
    j = dict(K["j"]); pulli = j.pop("pulli", .006); P2, N2 = wolke(huelle(m, pulli), m.bf); P2 -= N2 * (.004 * hand)[:, None]; NH = normalen(h0, b.Q); NH *= np.where((NH * N[cKDTree(P).query(h0)[1]]).sum(1) < 0, -1., 1.)[:, None]; oben = (h0[:, 2] > b.info["zw"] - .30) & (np.arange(len(h0)) % 2 == 0)
    PP, NN = np.concatenate([P2, h0[oben]]), np.concatenate([N2, NH[oben]]); kol = lambda k: (PP, NN, None); S = jacke(m, **j); th = np.full(S.n, K.get("th", .008))
    S.lauf(32, kol, naehen=26, th=th, g=2.0, daempf=.97, mu=.35); S.lauf(24, kol, th=th, mu=.16, daempf=.97); S.lauf(18, kol, th=th); j0 = S.verschweissen(S.X); sich("jacke", S, j0); print(name, "Jacke", round(time.time() - t), "s", flush=True)
    if "kapuze" in K:
        k = kapuze(m, steh=K["kapuze"], r0=.078, h=H); kopf = WP[:, m.bi["head"]] > .4; NJ = normalen(j0, S.Q); NJ *= np.where((NJ * N[cKDTree(P).query(j0)[1]]).sum(1) < 0, -1., 1.)[:, None]; PK = np.concatenate([P[~kopf], j0]); NK = np.concatenate([N[~kopf], NJ])
        k.lauf(48, lambda i: (PK, NK, None), naehen=12, th=.007, mu=.7, daempf=.97, rself=.0085, wind=lambda i: np.array([0, -6. if i < 24 else 0, 0])); sich("kapuze", k, k.verschweissen(k.X)); print(name, "Kapuze", round(time.time() - t), "s", flush=True)

# ================================================================ Malen (Farben linear; hell und farblos, was das Spiel einfaerbt)
def fl(sd, w=.0012): return glatt(w, -w, sd)
def rechteck(x, y, bx, by, r=.0): q = np.stack([np.abs(x) - bx + r, np.abs(y) - by + r], -1); return np.hypot(*np.moveaxis(np.maximum(q, 0), -1, 0)) + np.minimum(q.max(-1), 0) - r
class Maler:
    """Kurze Befehle ueber figuren_bau.Blatt: f(Maske, Farbe) faerbt, naht(Abstand) zieht ein, x = Abstand von der Mitte, y = Hoehe ueber dem Saum"""
    def __init__(s, bl, grund, rauh):
        import figuren_bau as FB
        s.b = bl; s.r = FB.rausch; s.U, s.y = bl.U, bl.Vv; s.i = bl.info; s.P = bl.P; sh = s.U.shape; s.zo = np.full(sh, 1. if bl.name != "hose" else .5, np.float32); s.wolk = s.r(sh, 90, 4, 4); s.fein = s.r(sh, 3, 9)
        bl.alb[:] = np.asarray(grund) * (1 + .05 * s.wolk[..., None] + .05 * s.fein[..., None]); bl.rau[:] = rauh + .03 * s.wolk; bl.h += (.00012 * s.fein).astype(np.float32)
        g = bl.tex(bl.hohl(bl.X0, bl.hn(bl.X0)))[..., 0]; s.tal, s.grat = np.clip(g, 0, 1.4), np.clip(-g, 0, 1.2)
    def f(s, k, c, zone=None, h=0., rauh=None):
        k = np.asarray(k, np.float32); s.b.alb[:] = s.b.alb * (1 - k[..., None]) + np.asarray(c, float) * (1 + .04 * s.wolk[..., None]) * k[..., None]; s.b.h += (h * k).astype(np.float32)
        if zone is not None: s.zo = s.zo * (1 - k) + zone * k
        if rauh is not None: s.b.rau[:] = s.b.rau * (1 - k) + rauh * k
    def dunkel(s, k, w): s.b.alb *= (1 - w * np.asarray(k))[..., None]
    def naht(s, d, tief=.0016, wo=1.): s.b.h -= (wo * (tief * np.exp(-(d / .0024) ** 2) + .0010 * np.exp(-(d / .009) ** 2))).astype(np.float32); s.b.h += (wo * .0011 * np.exp(-(d / .016) ** 1.5) * s.r(s.U.shape, 4, 5, 2) * .5).astype(np.float32); s.dunkel(wo * np.exp(-(d / .0022) ** 2), .34)
    def steppen(s, d, ab, hell=.12, wo=1.): k = wo * np.exp(-((d - ab) / .0012) ** 2) * (.6 + .4 * np.sin((s.U + s.y) * 900)); s.b.alb *= (1 + hell * k)[..., None]; s.b.h -= (.0005 * k).astype(np.float32)
    def rippen(s, k, weite=.0065): q = np.abs(np.sin(np.pi * s.U / weite)); s.b.h += (k * .0016 * (q ** .7 - .5)).astype(np.float32); s.dunkel(k * (1 - q ** .6), .30)
    def knopf(s, k, x, y, r=.0058, c=(.05, .05, .055)): d = np.hypot(x, y); s.dunkel(k * np.exp(-((d - r) / .002) ** 2), .5); s.f(k * fl(d - r, .0009), c, 0., .0016, .3)
    def zip(s, d, wo, c=(.045, .045, .05), b=.007, zahn=(.30, .30, .31)): s.f(wo * fl(d - b), c, 0., -.0006, .6); s.f(wo * fl(d - .0022, .0008), zahn, 0., .0016, .32); s.dunkel(wo * np.exp(-((d - b) / .002) ** 2), .4)
    def fertig(s):
        """Faltentaeler dunkler, Grate etwas heller und abgewetzt"""
        s.b.alb *= np.clip(1 - .40 * s.tal + .10 * s.grat, .3, 1.2)[..., None]; s.b.zo = s.zo; return s.b

def oben(bl, art, name):
    import figuren_bau as FB
    W = NAHT[name]["j"]["W"]; NEU = A3(.52, .52, .52); rauh = dict(regen=.62, stepp=.52, sport=.60, blouson=.66).get(art, .90); q = Maler(bl, NEU, rauh); P, i, y, U = q.P, q.i, q.y, q.U; L = i["aermel"]
    T = bl.teil; rumpf, arm, vorn, hint, kr = T("vl", "vr", "hl", "hr"), T("al", "ar"), T("vl", "vr"), T("hl", "hr"), (T("kr") if "kr" in bl.names else np.zeros(U.shape, bool)); x = np.where(rumpf, W / 2 - U, 1); top = float(bl.UV[P["vl"]][..., 1].max()); mitte = bl.linie(P["vl"][:, -1], P["vr"][:, -1]); mitte = np.where(vorn, mitte, 1)
    seite = bl.linie(*[P[k][:, 0] for k in ("vl", "vr", "hl", "hr")]); schulter = bl.linie(*[P[k][-1, :i["nS"]] for k in ("vl", "vr", "hl", "hr")]); ansatz = bl.linie(P["al"][0], P["ar"][0]); loch = bl.linie(*[P[k][i["jA"]:, 0] for k in ("vl", "vr", "hl", "hr")]); halsk = np.minimum(np.where(vorn, bl.linie(*[P[k][-1, i["nS"] - 1:] for k in ("vl", "vr")]), 1), np.where(hint, bl.linie(*[P[k][-1, i["nS"] - 1:] for k in ("hl", "hr")]), 1))
    for d in (seite, schulter, ansatz, loch): q.naht(d)
    q.naht(bl.linie(P["al"][:, 0], P["al"][:, -1], P["ar"][:, 0], P["ar"][:, -1])); q.steppen(schulter, .006, wo=rumpf); q.steppen(ansatz, .006, wo=arm); rh = i["ribh"] or .0
    ae = np.where(arm, L - y, 1); sa = np.where(rumpf, y, 1)              # Abstand von Aermelende und Saum
    def bund(b=.055): k = np.clip(fl(sa - b) * rumpf + fl(ae - b) * arm, 0, 1); q.rippen(k); q.naht(np.minimum(np.abs(sa - b), np.abs(ae - b)), .0022)
    def saum(b=.022): q.naht(np.minimum(np.abs(sa - b), np.abs(ae - b)), .0008); q.steppen(np.minimum(np.abs(sa - b), np.abs(ae - b)), .002)
    def kragenrand(b=.018): k = fl(halsk - b); q.rippen(k, .006); q.naht(np.abs(halsk - b), .0012)
    def schraeg(cx, y0, y1, dx, zipper=False):
        """Eingriff der Seitentasche"""
        a = np.array([cx, y0]); d = np.array([dx, y1 - y0]); ln = np.linalg.norm(d); d = d / ln; e = np.stack([x - a[0], y - a[1]], -1); al = e @ d; qu = np.abs(e @ np.array([-d[1], d[0]])); wo = vorn * glatt(-.004, .002, al) * glatt(ln + .004, ln - .002, al)
        if zipper: q.zip(qu, wo, b=.005)
        else: q.f(wo * fl(qu - .009), bl.alb.mean((0, 1)) * .92, None, .0014); q.naht(np.where(wo > .5, np.abs(qu - .009), 1), .0010); q.dunkel(wo * np.exp(-((e @ np.array([-d[1], d[0]]) - .009) / .0028) ** 2), .45)
    if art == "hoodie":
        bund(.06); q.f(kr * 1., NEU); t = (np.abs(x) - .150) + np.clip((y - .150) * .62, 0, 1); k = vorn * fl(np.maximum(t, np.maximum(.066 - y, y - .275)), .001); q.b.h += (.0022 * k).astype(np.float32); d = np.abs(np.maximum(t, np.maximum(.066 - y, y - .275))); d = np.where(vorn, d, 1); q.naht(d, .0012); q.steppen(np.where(k > .5, d, 1), .006); q.dunkel(vorn * np.exp(-((t + .001) / .004) ** 2) * (y > .150) * (y < .275), .45)
        for sg in (-1, 1): d = np.hypot(x * sg - .034 - .006 * np.sin(y * 40), 0); lx = T("vr" if sg > 0 else "vl"); lang = top - .085 - (.17 if sg > 0 else .145); k = lx * (y > lang) * (y < top - .07); q.f(k * fl(np.abs(x - .036) - .0026, .001), (.62, .60, .56), 0., .0028, .9)
    elif art == "pullover":
        ma = np.abs(np.sin(np.pi * U / .0105)); re = np.sin(2 * np.pi * (y / .008 + .5 * ma)); bl.h += (.0010 * ma + .0004 * re).astype(np.float32); q.dunkel(1 - ma ** .5, .22); bund(.055); kragenrand(.020)
        for a, b, c in ((.245, .262, .30), (.270, .300, 1.25), (.308, .325, .30)): k = fl(np.abs(top - y - (a + b) / 2) - (b - a) / 2) * (rumpf | (arm & (y < 0))); q.b.alb *= (1 + (c - 1) * k)[..., None]
    elif art == "hemd":
        def kar(u, v, w=.092):
            a, b = np.mod(u, w) / w, np.mod(v, w) / w; s_ = lambda t: .42 * (np.abs(t - .27) < .19) + .42 * (np.abs(t - .27) < .10); z = .72 * np.clip(s_(a) + s_(b), 0, 1.3); hell = (np.abs(a - .75) < .022) | (np.abs(b - .75) < .022); return z, hell
        ux = np.where(rumpf, x * np.where(T("vl", "hl"), -1, 1), U); z, hell = kar(ux + .010, np.where(arm, y + .02, y)); bl.alb *= np.clip(1.25 - .82 * z, .15, 2)[..., None]; bl.alb[:] = np.where(hell[..., None], .60 * bl.alb + .30, bl.alb); q.zo = np.where(hell, .82, q.zo)
        saum(.014); q.naht(np.abs(np.where(arm, L - y, 1) - .058), .0012); d = mitte; q.b.h += (.0012 * vorn * fl(d - .017)).astype(np.float32); q.naht(np.where(vorn, np.abs(d - .017), 1), .0008)
        for yy in np.arange(.07, top - .05, .088): q.knopf(T("vl") * 1., d - .008, y - yy, .0056, (.55, .53, .50))
        for sg in ("vl", "vr"): r = rechteck(x - W * .235, y - (top - .215), .054, .062, .010); q.b.h += (T(sg) * .0014 * fl(r)).astype(np.float32); q.naht(np.where(T(sg), np.abs(r), 1), .0010); q.naht(np.where(T(sg) & (np.abs(x - W * .235) < .054), np.abs(y - (top - .180)), 1), .0009)
        q.naht(np.where(rumpf, np.abs(y - (top - .10)), 1), .0010)
    elif art == "blouson":
        (bund(rh or .055) if name == "bomber" else saum(.045)); q.zip(mitte, vorn * 1.); schraeg(W * .30, .115, .245, .045); q.steppen(np.where(vorn, mitte, 1), .012, wo=vorn); q.naht(np.where(rumpf, np.abs(y - (top - .13)), 1), .0009, wo=float(name != "bomber"))
        if name == "bomber": q.zip(np.where(T("al"), np.abs(U - .10), 1), T("al") * (y > .12) * (y < .24) * 1., b=.005)
    elif art == "mantel":
        w = q.r(U.shape, 5, 31, 2); bl.alb *= (1 + .07 * w)[..., None]; bl.h += (.0003 * w).astype(np.float32); saum(.030); d = np.where(vorn, mitte, 1); q.naht(np.where(T("vl"), np.abs(d - .045), 1), .0018); q.dunkel(T("vl") * np.exp(-((d - .047) / .004) ** 2), .35)
        for yy in np.arange(.20, top - .03, .125): q.knopf(T("vl") * 1., d - .022, y - yy, .0115, (.035, .030, .028))
        r = rechteck(x - W * .285, y - .265, .072, .012, .003); q.b.h += (vorn * .0020 * fl(r)).astype(np.float32); q.naht(np.where(vorn, np.abs(r), 1), .0012); q.naht(np.where(arm, np.abs(L - y - .070), 1), .0014)
    elif art == "sport":
        k = np.clip(fl(np.abs(U) - .050) * rumpf + arm * fl(.055 - np.minimum(U, U.max() - U) * 1.), 0, 1); d = np.where(rumpf, np.abs(U - .055), 1); q.f(rumpf * fl(U - .055), (.028, .029, .033), 0.); q.naht(d, .0008); q.zip(mitte, vorn * 1., b=.005); k = arm * fl(np.abs(U - NAHT[name]["j"]["A"]) - .010); q.f(k, (.030, .031, .035), 0.); q.f(rumpf * hint * fl(rechteck(x, y - (top - .13), .05, .004)), (.60, .62, .62), 0., 0, .35); saum(.018)
    elif art == "regen":
        k = np.clip(rumpf * fl((top - .115) + .020 * np.cos(U / W * 2 * np.pi) * hint - y) + arm * fl(y - .0), 0, 1); q.b.alb *= (1 - .38 * k)[..., None]; q.naht(np.where(rumpf, np.abs(y - (top - .115) - .020 * np.cos(U / W * 2 * np.pi) * hint), 1), .0014); q.zip(mitte, vorn * 1., (.035, .035, .04)); q.f(vorn * fl(np.abs(mitte - .013) - .0025), (.05, .05, .055), 0.); schraeg(W * .29, .135, .285, .030, True); saum(.028); r = np.where(arm, np.abs(L - y - .045), 1); q.naht(r, .0014)
    elif art == "arbeit":
        k = np.clip(rumpf * fl((top - .150) - y) + kr * 1. + arm * fl(np.abs(y - L * .52) - .08) * fl(np.abs(U - NAHT[name]["j"]["A"] * .5) - .07) + arm * fl(ae - .05), 0, 1); q.f(k, (.040, .042, .046), 0., .0008); q.naht(np.where(rumpf, np.abs(y - (top - .150)), 1), .0014); q.zip(mitte, vorn * 1.); q.f(rumpf * fl(np.abs(y - (top - .162)) - .005), (.50, .52, .50), 0., .0004, .3); saum(.040)
        for sg in ("vl", "vr"): r = rechteck(x - W * .25, y - (top - .255), .062, .062, .006); q.b.h += (T(sg) * .0020 * fl(r)).astype(np.float32); q.naht(np.where(T(sg), np.abs(r), 1), .0012); kl = rechteck(x - W * .25, y - (top - .203), .065, .018, .004); q.b.h += (T(sg) * .0016 * fl(kl)).astype(np.float32); q.naht(np.where(T(sg), np.abs(kl), 1), .0012)
        schraeg(W * .30, .09, .22, .035)
    elif art == "stepp":
        w = .066; ph = np.where(rumpf, y - .035, np.where(arm, L - y - .030, 0)); t = np.mod(ph, w) / w; wulst = np.where(rumpf | arm, np.sin(np.pi * t) ** .55, 0) * (ph > 0); knit = q.r(U.shape, 9, 17, 2) * (1 - wulst); kn = cv2.GaussianBlur(q.r(U.shape, 4, 18), (0, 0), sigmaX=.8, sigmaY=6.); kn /= kn.std(); na = np.exp(-(np.minimum(t, 1 - t) * w / .014) ** 2) * (rumpf | arm); bl.h += (.0075 * wulst + .0011 * na * kn).astype(np.float32); q.dunkel(np.exp(-(np.minimum(t, 1 - t) * w / .005) ** 2) * (rumpf | arm) * (ph > -.002), .42); q.b.alb *= (1 + .05 * na * kn)[..., None]; q.zip(mitte, vorn * 1.); schraeg(W * .30, .12, .26, .02, True); saum(.030)
    elif art == "shirt": saum(.020); kragenrand(.020)
    if kr.any(): q.steppen(np.where(kr, bl.linie(P["kr"][-1]), 1), .006, wo=kr); q.dunkel(kr * np.exp(-(bl.linie(P["kr"][0]) / .004) ** 2), .3)
    return q.fertig()

def unten(bl, art, name):
    NEU = A3(.50, .50, .50); jeans = art == "jeans"; q = Maler(bl, A3(.050, .085, .150) if jeans else NEU, .86 if art != "tight" else .62); P, i, y, U = q.P, q.i, q.y, q.U; T = bl.teil; Lg, vk, vc = i["L"], i["vk"], i["vc"]; vorn, hint = T("vl", "vr"), T("hl", "hr"); seite = bl.linie(*[P[k][:, 0] for k in P]); innen = bl.linie(*[P[k][:, -1] for k in P]); bw = NAHT[name]["b"]; u = U / np.where(vorn, .47 * np.interp(y, [0, vk, vc, Lg], [bw["saum"], bw["knie"], bw["schenkel"], bw["huefte"] / 2]), .53 * np.interp(y, [0, vk, vc, Lg], [bw["saum"], bw["knie"], bw["schenkel"], bw["huefte"] / 2]))
    if jeans:
        g = lambda uu, su, yy, sy: np.exp(-((u - uu) / su) ** 2) * np.exp(-((y - yy) / sy) ** 2); streif = cv2.GaussianBlur(q.r(U.shape, 2, 8), (1, 45), 0, sigmaY=9); streif /= streif.std()
        aus = vorn * (.62 * g(.50, .30, vc - .10, .17) + .55 * g(.5, .30, vk + .02, .12) + .16) + hint * (.50 * g(.5, .32, vc + .06, .13) + .22 * g(.5, .3, vk, .10) + .12); aus = np.clip(aus * (1 + .12 * q.wolk) + .28 * q.grat * (.35 + aus) + .04 * q.wolk + .06 * streif, 0, 1); bl.alb[:] = bl.alb * (1 - aus[..., None]) + A3(.34, .43, .55) * aus[..., None]
        for d in (seite, innen): n = np.clip(.5 + .5 * np.sin(y / .009 * 2 + 2 * q.wolk), 0, 1) * np.exp(-((d - .007) / .005) ** 2); q.f(.40 * n, (.34, .43, .55)); bl.h += (.0009 * np.exp(-((d - .006) / .004) ** 4)).astype(np.float32)
    q.naht(seite); q.naht(innen); gold = .5 if jeans else .10; q.steppen(innen, .0055, gold, hint); q.steppen(seite, .005, gold, hint * (y > vc)); yb = Lg - .040; q.b.h += (.0018 * glatt(yb - .001, yb + .001, y)).astype(np.float32); q.naht(np.abs(y - yb), .0010); q.naht(np.abs(y - .018), .0012); q.steppen(np.abs(y - .018), .002, gold)
    if art in ("jeans", "arbeit", "cargo"):                                    # Gesaesstaschen
        cx, cy, bx, by = .145, Lg - .140, .070, .078; sd = np.maximum(np.maximum(np.abs(U - cx) - bx, -(y - cy) - by + .02 * np.abs(U - cx) / bx), (y - cy) - by); bl.h += (hint * .0017 * fl(sd)).astype(np.float32); q.naht(np.where(hint, np.abs(sd), 1), .0010); q.steppen(np.where(hint & (sd < 0), -sd, 1), .005, gold); q.steppen(np.where(hint & (sd < 0), np.abs(y - (cy + by - .018)), 1), 0., gold)
    if art == "jeans" or art == "arbeit": d = np.hypot((U - .02) / 1.15, y - (Lg + .005)) - .115; ph = vorn * (y < yb) * (U < .135); q.naht(np.where(ph > .5, np.abs(d), 1), .0010); q.steppen(np.where((ph > .5) & (d > 0), d, 1), .005, gold)
    else: d = np.abs((U - .035) - (Lg - .04 - y) * -.22 - .035); ph = vorn * (y < yb) * (y > yb - .155); q.naht(np.where(ph > .5, d, 1), .0014); q.dunkel(ph * np.exp(-(d / .003) ** 2), .35)
    if art == "chino" or art == "tuch": k = np.exp(-((u - .52) / .010) ** 2) * (y < vc + .05); bl.h += (.0011 * k).astype(np.float32); q.b.alb *= (1 + .06 * k)[..., None]
    if art == "cargo":
        r = rechteck(U, y - (vk + .235), .088, .095, .004); bl.h += (.0042 * fl(r, .002)).astype(np.float32); q.naht(np.abs(r), .0020); kl = rechteck(U, y - (vk + .312), .091, .028, .004); bl.h += (.0026 * fl(kl)).astype(np.float32); q.naht(np.abs(kl), .0016); q.dunkel(np.exp(-((y - (vk + .283)) / .004) ** 2) * (U < .09), .4); q.knopf((U < .1) * 1., U - .058, y - (vk + .300), .0065)
    if art == "arbeit":
        k = vorn * fl(rechteck(u - .5, (y - vk) / .40, .40, .30, .05), .01); q.f(k, (.040, .042, .046), 0., .0014); q.naht(np.where(vorn, np.abs(rechteck(u - .5, (y - vk) / .40, .40, .30, .05)) * .2, 1), .0010); r = rechteck(U, y - (vk + .24), .075, .10, .004); q.f(fl(r), (.040, .042, .046), 0., .0034); q.naht(np.abs(r), .0016)
    if art == "tight": q.f(fl(U - .018) * vorn, (.30, .31, .32), 0., 0, .4)
    k = glatt(.09, 0, y) * np.clip(.55 + .5 * q.wolk, 0, 1); q.dunkel(k, .22); return q.fertig()

def innenrand(v, f, uvc, W, N, tiefe=.0045, reihen=3):
    """Stoffdicke: an offenen Kanten (Saum, Aermel, Kragen) eine zweite Lage nach innen, sonst schaut man durch die Jacke hindurch"""
    e = np.concatenate([f[:, [i, (i + 1) % 4]] for i in range(4)]); w = np.tile(np.arange(len(f)), 4); ec = np.concatenate([np.stack([uvc[:, i], uvc[:, (i + 1) % 4]], 1) for i in range(4)]); s = np.sort(e, 1); _, inv, c = np.unique(s, axis=0, return_inverse=True, return_counts=True); offen = c[inv.ravel()] == 1; offen &= e[:, 0] != e[:, 1]; nah = np.zeros(len(v), bool); nah[e[offen].ravel()] = True
    for _ in range(reihen - 1): nah[f[nah[f].any(1)].ravel()] = True
    q = nah[f].all(1); i, g = np.unique(f[q], return_inverse=True); g = g.reshape(-1, 4); V2 = v[i] - N[i] * tiefe; mp = -np.ones(len(v), int); mp[i] = np.arange(len(i)); T = [g[:, [0, 2, 1]], g[:, [0, 3, 2]]]; U = [uvc[q][:, [0, 2, 1]], uvc[q][:, [0, 3, 2]]]; a, b = e[offen].T; n = len(i); V3 = np.concatenate([V2, v[i] - N[i] * .0002]); a2, b2 = mp[a], mp[b]; T += [np.stack([a2 + n, a2, b2], 1), np.stack([a2 + n, b2, b2 + n], 1)]; ea, eb = ec[offen][:, 0], ec[offen][:, 1]; U += [np.stack([ea, ea, eb], 1), np.stack([ea, eb, eb], 1)]
    N3 = np.concatenate([-N[i], N[i]]); return V3, np.concatenate(T), np.concatenate(U), np.concatenate([W[i], W[i]]), N3

def packen(gr, rand=.012):
    """Rechtecke (Breite, Hoehe) in das kleinste Quadrat legen -> Lage, Kante"""
    o = sorted(range(len(gr)), key=lambda i: -gr[i][1]); M = max(np.sqrt(sum(a * b for a, b in gr)), max(max(g) for g in gr) + 2 * rand)
    while True:
        frei = [(rand, M - rand, rand)]; lage = {}                                 # (x0, x1, y) = Silhouette
        for i in o:
            b, h = gr[i][0] + rand, gr[i][1] + rand; best = None
            for x0 in sorted({f[0] for f in frei}):
                if x0 + b > M: continue
                y = max(f[2] for f in frei if f[0] < x0 + b - 1e-9 and f[1] > x0 + 1e-9)
                if y + h <= M and (best is None or y < best[1] - 1e-9): best = (x0, y)
            if best is None: break
            x0, y = best; lage[i] = best; neu = []
            for a, c, z in frei:
                if c <= x0 + 1e-9 or a >= x0 + b - 1e-9: neu.append((a, c, z)); continue
                if a < x0: neu.append((a, x0, z))
                if c > x0 + b: neu.append((x0 + b, c, z))
            neu.append((x0, x0 + b, y + h)); frei = sorted(neu)
        if len(lage) == len(gr): return [lage[i] for i in range(len(gr))], M
        M *= 1.02

def kleid(name, m, res=1024):
    if not os.path.exists(f"{CA}/{name}_jacke.npz"): naehen(name, m)
    import figuren_bau as FB
    FB.CA = CA; K = NAHT[name]; st = ["jacke", "hose"] + (["kapuze"] if "kapuze" in K else []); gr, wo = [], []
    for s in st:
        z = np.load(f"{CA}/{name}_{s}.npz"); T = json.loads(str(z["teile"]))
        for k, (o, a, b) in T.items(): gr.append(np.ptp(z["UV"][o:o + a * b], 0)); wo.append((s, k))
    lage, M = packen(gr); gew = FG.koerpergewichte(m); HA_ = FG.HANDK + ["hand_l", "hand_r"]; teile = []; F, R, H_, Z, MA = None, None, None, None, np.zeros((res, res), bool)
    for s in st:
        pl = {k: (*lage[i], 0) for i, (q, k) in enumerate(wo) if q == s}; ohne = dict(jacke=HA_ + ["head", "calf_l", "calf_r"], hose=HA_ + ["lowerarm_l", "lowerarm_r", "upperarm_l", "upperarm_r", "head", "neck_01"], kapuze=HA_ + ["lowerarm_l", "lowerarm_r", "head", "thigh_l", "thigh_r"])[s]
        class Blatt(FB.Blatt):                                               # groberes Netz als bei der Spielfigur: erst staerkere Knicke gelten als verknuellt
            def entknuellen(q, grenz=.0052, n=10):
                FB.Blatt.entknuellen(q, grenz, n); r = [q.P[k][:, -6:].ravel() for k in ("vl", "vr", "hl", "hr") if k in q.P and s == "jacke" and (k[0] == "h" or K["o"] in ("hoodie", "pullover", "shirt"))]      # Mitte ohne Naht: glatt
                if r:
                    k = np.zeros(len(q.X0)); k[np.concatenate(r)] = 1; k = k[q.wz]; X = q.X0[q.wz].copy()
                    for _ in range(3): k = np.maximum(k, .9 * (q.L @ k)[q.wz])
                    for _ in range(16): X = (X + (.65 * k)[:, None] * (q.L @ X - X))[q.wz]
                    q.X0 = X; q.v0 = X[q.low]
                if s == "jacke":                                              # die Naht in der Mitte zieht sich am Hals hoch: Hoehe an die Nachbarspalten angleichen, sonst haben Streifen und Steppnaehte dort eine Zacke
                    X = q.X0[q.wz].copy()
                    for k_ in ("vl", "vr", "hl", "hr"):
                        if k_ not in q.P: continue
                        p = q.P[k_]; nz = len(p); ruh = np.clip((nz - 1 - np.arange(nz)) / (nz * .16), 0, 1); ruh = ruh * ruh * (3 - 2 * ruh); m5 = min(9, p.shape[1] - 3); vv = q.UV[p][..., 1]
                        if X[p[0, -1], 2] > X[p[-1, -1], 2]: ruh = ruh[::-1]
                        for j in range(m5): w_ = (1 - j / m5) ** .7 * ruh; X[p[:, -1 - j], 2] += w_ * (X[p[:, -1 - m5], 2] + (vv[:, -1 - j] - vv[:, -1 - m5]) * (1 if vv[-1].mean() > vv[0].mean() else -1) * (1 if X[p[0, -1], 2] < X[p[-1, -1], 2] else -1) - X[p[:, -1 - j], 2])
                    q.X0 = X[q.wz]; q.v0 = q.X0[q.low]
        bl = Blatt(m, name, s, pl, M, res, gew, ohne)
        if s == "jacke": oben(bl, K["o"], name)
        elif s == "hose": unten(bl, K["u"], name)
        else: q = Maler(bl, A3(.52, .52, .52), .92); g = bl.P["k"]; a = bl.linie(g[:, 0], g[:, -1]); q.naht(bl.linie(g[-1])); q.naht(np.abs(a - .022), .0012); q.fertig()
        if F is None: F, R, H_, Z = np.zeros((res, res, 3)), np.full((res, res), .85), np.zeros((res, res, 3)) + (.5, .5, 1), np.zeros((res, res))
        mk = bl.mask; no = bl.normal(bl.X0, bl.v0); F[mk] = np.clip(bl.alb, 0, 1)[mk]; R[mk] = bl.rau[mk]; H_[mk] = no[mk]; Z[mk] = bl.zo[mk]; MA |= mk
        N = normalen(bl.v0, bl.f); T = np.concatenate([bl.f[:, [0, 1, 2]], bl.f[:, [0, 2, 3]]]); U = np.concatenate([bl.uvc[:, [0, 1, 2]], bl.uvc[:, [0, 2, 3]]]); teile.append((s, bl.v0, T, U, bl.W, N))
        r = innenrand(bl.v0, bl.f, bl.uvc, bl.W, N, .0045, 99 if s == "kapuze" else 3); teile.append((s + "_innen", *r))
    f = lambda x: FB.fuellen(x, MA); return dict(teile=teile, farbe=f(FB.SRGB(F)), relief=f(H_), rauh=f(R), zone=f(Z), M=M)

if __name__ == "__main__":
    wer = [n for n in sys.argv[1:] if n in NAHT] or list(NAHT)
    if "-bild" in sys.argv:                                              # nur das Stoffblatt ansehen
        for n in wer:
            k = kleid(n, koerper(n)); a = np.concatenate([k["farbe"], k["relief"], np.stack([k["zone"], k["rauh"], k["zone"] * 0], -1)], 1); cv2.imwrite(f"{CA}/{n}_blatt.jpg", cv2.resize((np.clip(a, 0, 1)[..., ::-1] * 255).astype(np.uint8), None, fx=.5, fy=.5, interpolation=cv2.INTER_AREA)); print(n, "Kante", round(k["M"], 2), "m, Dreiecke", [len(t[2]) for t in k["teile"]])
        sys.exit()
    for n in wer:
        if os.path.exists(f"{CA}/{n}_jacke.npz") and "-neu" not in sys.argv: continue
        naehen(n)
