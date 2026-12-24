#!/usr/bin/env python3
"""POLIZEI: Streifenbeamter (frei erfundene Person) und Handwerkszeug (Anhaltekelle, Block, Stift, Taschenlampe).
Aufruf: python3 blender/polizei_figur.py [stoff] [bau] [teile]      (ohne Angabe: alles)
Nutzt Koerper, Stoffsimulation und Export der FIGUREN (figuren*.py), eigene Schnitte, Farben, Muetze, Koppel."""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import figuren as FG
import figuren_koerper as KO
FG.CA = os.environ.get("ZT_POL", KO.S + "/../polizei/fig")
SPEC = KO.SPEC; W_ = "beamter"
SPEC[W_] = dict(gender="male", height=1.86, muscle=.58, weight=.58, ideal=.45, details={"head/head-square": .30, "nose/nose-hump-incr": .30, "nose/nose-scale-horiz-incr": .15, "nose/nose-point-down": .15, "chin/chin-width-incr": .35, "chin/chin-jaw-drop-decr": .1,
    **KO.wange("volume-incr", .25), **KO.beide("bag-incr", .30), **KO.beide("height2-decr", .10), "mouth/mouth-angles-up": .22, "mouth/mouth-scale-horiz-incr": .2, "neck/neck-scale-horiz-incr": .15})
FG.KLEID[W_] = dict(hose=dict(bund=.93, huefte=1.10, schenkel=.665, knie=.49, saum=.425, stau=.03, k=(0, 0, .4, 24.)), jacke=dict(W=.600, lang=.600, A=.248, aermel=.545, cuff=.250, zip=1.0, kragen=.052, kragen_k=(0, 0, .2, 1.0), saum=.985, hoch=.05, k=(0, 0, .3, 10.)), th=.010, pulli=.007)
import figuren_bau as B
from figuren_bau import *
B.CA = FG.CA; ZIELNAME = f"{ZIEL}/{W_}.glb"
BLAU = np.array([.0125, .0185, .0400]); SILBER = np.array([.52, .54, .55]); WEISS = np.array([.80, .81, .80])


def flaeche(sd, w=.0006): return glatt(w, -w, sd)            # weicher Rand aus Abstandsfeld (innen < 0)
def rechteck(x, y, bx, by, r=.0): q = np.stack([np.abs(x) - bx + r, np.abs(y) - by + r], -1); return np.hypot(*np.moveaxis(np.maximum(q, 0), -1, 0)) + np.minimum(q.max(-1), 0) - r
def schild(x, y, b, h): return np.maximum(np.maximum(np.abs(x) - b * np.where(y > 0, 1, np.sqrt(np.clip(1 - (y / h) ** 2, 0, 1)) * 1.0), y - h * .62), -y - h)

def stern_bild(n=5):
    im = Image.new("L", (400, 400)); a = np.arange(2 * n) * np.pi / n - np.pi / 2; r = np.where(np.arange(2 * n) % 2, 78, 190); ImageDraw.Draw(im).polygon([(200 + q * np.cos(w), 200 + q * np.sin(w)) for q, w in zip(r, a)], fill=255); return im

def wappen_bild():
    """Aermelabzeichen der (erfundenen) Dorfpolizei: Schild mit Tannenzweig und Schriftband"""
    im = Image.new("L", (640, 760)); d = ImageDraw.Draw(im); d.polygon([(30, 30), (610, 30), (610, 420), (560, 560), (440, 670), (320, 735), (200, 670), (80, 560), (30, 420)], outline=255, width=16); f = ImageFont.truetype(FONT[0], 104); d.text((320, 105), "POLIZEI", 255, font=f, anchor="mm"); d.line((60, 180, 580, 180), fill=255, width=10)
    for i, y in enumerate(range(250, 640, 62)): b = 40 + i * 24; d.polygon([(320, y - 58), (320 - b, y + 24), (320 + b, y + 24)], fill=255)
    d.rectangle((300, 630, 340, 690), fill=255); return im


# ================================================================ Dienstjacke: dunkelblauer Blouson
def jacke_b(m, gew):
    W = FG.KLEID[W_]["jacke"]["W"]; bl = Blatt(m, W_, "jacke", dict(vr=(.01, .575, 0), vl=(.01 + W / 2, .575, 0), hl=(.630, .575, 0), hr=(.630 + W / 2, .575, 0), al=(.01, .005, 0), ar=(.53, .005, 0), kr=(.01, 1.186, 0)), 1.25, 2048, gew, HAENDE + ["head"]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv; L = i["aermel"]; lang = i["lang"]; top = lang - .05
    rumpf, arm, vorn, hint, kr = bl.teil("vl", "vr", "hl", "hr"), bl.teil("al", "ar"), bl.teil("vl", "vr"), bl.teil("hl", "hr"), bl.teil("kr"); r = rausch(U.shape, 80, 4, 4); bl.alb[:] = BLAU * (1 + .07 * r[..., None]); bl.rau[:] = .70 + .05 * r; f = BLAU * 2.6
    def farbe(k, c, h=.0, ra=None, wo=1.0):
        k = np.asarray(k, np.float32) * wo; bl.alb[:] = bl.alb * (1 - k[..., None]) + np.asarray(c) * (1 + .04 * r[..., None]) * k[..., None]; bl.h[:] += (h * k).astype(np.float32)
        if ra is not None: bl.rau[:] = bl.rau * (1 - k) + ra * k
    side = [P[k][:, 0] for k in ("vl", "vr", "hl", "hr")]; bl.naht(bl.linie(*side)); ds = bl.linie(*[P[k][-1, :i["nS"]] for k in ("vl", "vr", "hl", "hr")]); bl.naht(ds); bl.stich(ds, .005, f, U, wo=rumpf); da = bl.linie(P["al"][0], P["ar"][0]); bl.naht(da, .0014); bl.stich(da, .005, f, U, wo=arm); bl.naht(bl.linie(*[P[k][i["jA"]:, 0] for k in ("vl", "vr", "hl", "hr")]), .0014); bl.naht(bl.linie(P["al"][:, 0], P["al"][:, -1], P["ar"][:, 0], P["ar"][:, -1]))
    # Bund und Aermelabschluss: breites Band mit Gummizug, Klett
    for y, wo in ((.052, rumpf), (L - .045, arm)): d = np.where(wo, np.abs(Vv - y), 1); bl.naht(d, .0014); bl.stich(d, .004, f, U, wo=wo)
    bund = rumpf * glatt(.052, .050, Vv) * (U < .17); bl.h += (bund * .0009 * np.sin(U / .0065 * 2 * np.pi) * (.6 + .4 * r)).astype(np.float32)
    farbe(arm * flaeche(rechteck(np.abs(U) - .055, Vv - (L - .022), .028, .014, .003)), BLAU * .7, .0014, .85)
    # Reflexstreifen: Passe vorn und hinten, Oberarm
    for d, wo in ((np.where(hint, Vv - (top - .118), 1), hint), (np.where(vorn, Vv - (top - .100), 1), vorn), (np.where(arm, Vv - .225, 1), arm)): k = flaeche(np.abs(d) - .0062) * wo; farbe(k, SILBER * (1 + .10 * np.sign(np.sin(U / .0022) * np.sin(Vv / .0022)))[..., None], .0006, .34); bl.stich(np.abs(d), .0052, BLAU * 1.5, U, wo=wo)
    # Reissverschluss unter Leiste
    dz = bl.linie(P["vl"][:, -1], P["vr"][:, -1]); leiste = vorn * flaeche(dz - .021); bl.h += (.0012 * leiste).astype(np.float32); bl.stich(np.where(vorn, dz, 1), .0185, f, Vv, wo=vorn); z = vorn * (dz < .0030) * (np.mod(Vv, .0032) < .0020); bl.h -= (.0010 * vorn * flaeche(dz - .006)).astype(np.float32); zz = gaussian_filter(z.astype(np.float32), .5) > .35; bl.met[zz] = 1; bl.rau[zz] = .3; bl.alb[zz] = .25
    # Brusttaschen mit Patte und Druckknopf, schraege Seitentaschen
    cx, cy = W / 4 + .010, top - .205; bx, by = .062, .070; k = rechteck(U - cx, Vv - cy, bx, by, .008); bl.h += (vorn * (.0011 * flaeche(k) + .0006 * np.exp(-((np.abs(U - cx) - .0) / .010) ** 4) * flaeche(k))).astype(np.float32); bl.naht(np.where(vorn, np.abs(k), 1), .0006); bl.stich(np.where(vorn & (k < 0), -k, 1), .003, f, U + Vv, wo=vorn)
    p = np.maximum(rechteck(U - cx, Vv - (cy + by - .012), bx + .004, .026, .004), -(Vv - (cy + by - .040)) - .004 + .010 * np.abs(U - cx) / bx); bl.h += (vorn * .0018 * flaeche(p)).astype(np.float32); bl.naht(np.where(vorn, np.abs(p), 1), .0005); bl.stich(np.where(vorn & (p < 0), -p, 1), .003, f, U + Vv, wo=vorn); kn = vorn * flaeche(np.hypot(U - cx, Vv - (cy + by - .030)) - .0055); farbe(kn, (.02, .02, .022), .0016, .35)
    q0, q1 = np.array([.070, .085]), np.array([.128, .205]); d = q1 - q0; ln = np.linalg.norm(d); d /= ln; q = np.stack([U - q0[0], Vv - q0[1]], -1); al = q @ d; qu = np.abs(q @ np.array([-d[1], d[0]])); dr = vorn * glatt(-.004, 0, al) * glatt(ln + .004, ln, al); bl.h += (dr * (.0014 * np.exp(-((qu - .010) / .003) ** 2) - .0012 * (qu < .006))).astype(np.float32); bl.stich(qu, .014, f, al, wo=dr)
    # Schulterstueck: aufgesetzter Riegel mit zwei Sternen
    y0 = .055; k = arm * 0.0
    for t_ in ("al", "ar"):
        w = bl.teil(t_); s = rechteck(U, Vv - .040, .024, .052, .010); farbe(w * flaeche(s), BLAU * .75, .0022, .75); bl.stich(np.where(w & (s < 0), -s, 1), .003, SILBER * .6, U + Vv, wo=w)
    st = stern_bild()
    for t_, x0 in (("al", None), ("ar", None)):
        g = P[t_]; m0 = bl.AT[g[0, (g.shape[1] - 1) // 2]]
        for y in (.030, .054): bl.text("", m0[0], m0[1] + y, .015, SILBER, .98, bild_=st, hoehe=.0008)
        bl.text("", m0[0] + (-.0 if t_ == "al" else .0), m0[1] + .150, .078, (.66, .67, .66), .95, bild_=wappen_bild(), hoehe=.0006)
    # Aufschriften
    bl.text("POLIZEI", .630 + W / 2, .575 + top - .185, .300, WEISS * .92, .97, hoehe=.0004); vl = P["vl"]; vr = P["vr"]; mx = lambda g: bl.AT[g[:, :]].reshape(-1, 2)
    for t_ in ("vl",):
        g = P[t_]; a, b = bl.AT[g[:, 0], 0].mean(), bl.AT[g[:, -1], 0].mean(); x = a + (b - a) * (cx / (W / 2)); bl.text("POLIZEI", x, .575 + top - .118, .088, WEISS * .92, .97, hoehe=.0004)
    farbe(kr * flaeche(np.abs(Vv - .046) - .0012), BLAU * 2.0, 0)
    g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, bl.hn(bl.X1))], 1)); bl.alb *= (1 + .22 * np.clip(-g.mean(2), 0, 1) - .18 * np.clip(g.mean(2), 0, 1))[..., None]; bl.alb = SRGB(np.clip(bl.alb, 0, 1)); bl.sichern(); return bl


# ================================================================ Diensthose mit Beintaschen
def hose_b(m, gew):
    bl = Blatt(m, W_, "hose", dict(vr=(.01, .01, 0), vl=(.355, .01, 0), hl=(.70, .01, 0), hr=(1.09, .01, 0)), 1.48, 2048, gew, ARME + ["head", "neck_01", "upperarm_l", "upperarm_r"]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv; Lg = i["L"]; vorn, hint = bl.teil("vl", "vr"), bl.teil("hl", "hr"); r = rausch(U.shape, 60, 6, 5); c = BLAU * np.array([.95, .97, .92]); f = c * 2.4
    bl.alb[:] = c * (1 + .08 * r[..., None]); bl.rau[:] = .84; seite = bl.linie(*[P[k][:, 0] for k in P]); innen = bl.linie(*[P[k][:, -1] for k in P])
    for d in (seite, innen): bl.naht(d, .0010, .0012); bl.stich(d, .0035, f, Vv)
    yb = Lg - .042; b = glatt(yb - .001, yb + .001, Vv); bl.h += (.0014 * b).astype(np.float32); bl.naht(np.abs(Vv - yb), .0006); bl.stich(np.abs(Vv - yb), .0024, f, U)
    # Beintasche seitlich: Balg mit Patte, halb vorn, halb hinten
    kn = i["vk"]; cy = kn + .165; by, bx = .092, .078; x = U; s = rechteck(x, Vv - cy, bx, by, .008); t = flaeche(s); bl.h += (.0024 * t + .0010 * t * np.exp(-((x - .038) / .006) ** 4)).astype(np.float32); bl.naht(np.abs(s), .0010, .0016); bl.stich(np.where(s < 0, -s, 1), .003, f, U + Vv); p = rechteck(x, Vv - (cy + by + .004), bx + .004, .030, .004); bl.h += (.0022 * flaeche(p)).astype(np.float32); bl.naht(np.abs(p), .0007, .0016); bl.stich(np.where(p < 0, -p, 1), .003, f, U + Vv)
    # Knie mit Abnaehern, Gesaesstaschen
    for y in (kn - .075, kn + .055): d = np.where(vorn, np.abs(Vv - y - .02 * np.cos(U / .13 * np.pi)), 1); bl.naht(d, .0008); bl.stich(d, .003, f, U, wo=vorn)
    s = rechteck(U - .145, Vv - (Lg - .130), .064, .070, .006); bl.h += (hint * .0010 * flaeche(s)).astype(np.float32); bl.naht(np.where(hint, np.abs(s), 1), .0006); p = rechteck(U - .145, Vv - (Lg - .070), .068, .020, .004); bl.h += (hint * .0016 * flaeche(p)).astype(np.float32); bl.naht(np.where(hint, np.abs(p), 1), .0005)
    bl.naht(np.abs(Vv - .018), .0012); g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, bl.hn(bl.X1))], 1)); bl.alb *= (1 + .30 * np.clip(-g.mean(2), 0, 1.2) - .20 * np.clip(g.mean(2), 0, 1) + .25 * vorn * np.exp(-((Vv - kn) / .09) ** 2) * np.clip(.4 + .4 * r, 0, 1))[..., None]; bl.alb *= (1 + .5 * glatt(.09, .0, Vv) * np.clip(.4 + .5 * r, 0, 1))[..., None]
    bl.alb = SRGB(np.clip(bl.alb, 0, 1)); bl.sichern(); return bl


# ================================================================ Schirmmuetze (weisser Bezug), Lage relativ zur Kopfmitte
def muetze(kopf):
    """kopf(az) -> Halbmesser des behaarten Kopfs in Hoehe des Muetzenbandes (Punkt relativ zur Kopfmitte)"""
    n = 97; az = np.linspace(0, 2 * np.pi, n); neig = lambda x, y, z: np.stack([x, y * np.cos(.10) - z * np.sin(.10) * -1 * 0 - 0 * z, z + y * .115], -1)       # vorn hoeher
    def ring(rf, z, aus=0.0): r = rf(az) + aus; return np.stack([np.sin(az) * r, np.cos(az) * r, np.broadcast_to(z, az.shape)], -1)
    def mantel(zeilen, rgb, ra, uvh=1.0):
        X = np.stack(zeilen); a = gitter(n, len(zeilen), lambda s, t: X[np.round(t * (len(zeilen) - 1)).astype(int), np.round(s * (n - 1)).astype(int)], zu=True); a["v"] = np.stack([a["v"][:, 0], a["v"][:, 1], a["v"][:, 2] + a["v"][:, 1] * .13], 1); a["n"] = normalen(a["v"], a["f"]); g = np.arange(n * len(zeilen)).reshape(len(zeilen), n); a["n"][g[:, 0]] = a["n"][g[:, -1]] = a["n"][g[:, 0]] + a["n"][g[:, -1]]; a["n"] /= np.maximum(np.linalg.norm(a["n"], axis=1, keepdims=True), 1e-9)
        if (a["n"] * (a["v"] - [0, 0, .05])).sum() < 0: a["f"] = a["f"][:, ::-1]; a["n"] = -a["n"]
        return farbig(a, rgb, ra)
    z0, z1 = .040, .082; r0 = lambda a: kopf(a) + .0045; vo = np.exp(-((np.minimum(az, 2 * np.pi - az)) / .85) ** 2)
    band = mantel([ring(r0, z0, -.004), ring(r0, z0 - .0015, -.001), ring(r0, z0, .0012), ring(r0, z0 + .003, .0018), ring(r0, z1 - .003, .0022), ring(r0, z1, .0012)], (.010, .013, .030), .85)
    borte = mantel([ring(r0, z0 + .004, .0018), ring(r0, z0 + .005, .0034), ring(r0, z0 + .031, .0038), ring(r0, z0 + .032, .0022)], (.006, .006, .0065), .55)
    aus = np.array([0, .010, .021, .030, .0335, .0340, .0325, .028]); hoch = np.array([.000, .010, .021, .031, .037, .041, .0445, .0465]); wulst = lambda k: (aus[k] * (1 + .12 * np.cos(2 * az)), z1 + hoch[k] * (1 + .42 * vo))
    zeil = [ring(r0, wulst(k)[1], .0010 + wulst(k)[0]) for k in range(len(aus))]; rand = zeil[-1]; c = rand.mean(0) * [0, 1, 1]
    for q, h_ in ((.90, .0015), (.75, .0022), (.55, .0018), (.35, .0), (.15, -.001), (.01, -.001)): x = c + (rand - c) * q; x[:, 2] += h_; zeil.append(x)
    bezug = mantel(zeil, WEISS * .93, .62); keder = schlauch(np.stack([zeil[5][:, 0], zeil[5][:, 1], zeil[5][:, 2] + zeil[5][:, 1] * .13], 1), kreis(.0021, 6)); keder = farbig(keder, WEISS * .80, .6)
    # Schirm: aus der Bandkante nach vorn unten, gewoelbt, Lack
    ns, nt = 41, 9
    def schirm(unten):
        def fn(s, t):
            a = (s - .5) * 2 * 1.13; r = r0(np.mod(a, 2 * np.pi)) + .002; l = .056 * np.sqrt(np.clip(1 - (np.abs(s - .5) * 2) ** 2.6, 0, 1)); q = t * l; x = np.sin(a) * r; y = np.cos(a) * r; x = x * (1 + .10 * t) + np.sin(a) * q * .25; y = y + q * .90; z = z0 + .0035 - q * .60 - .10 * q * q / .05 - unten; return np.stack([x, y, z + y * .13 - q * .10], 1)
        a = gitter(ns, nt, fn, flip=False); auf = (a["n"][:, 2].mean() > 0) == (unten == 0)
        if not auf: a["f"] = a["f"][:, ::-1]; a["n"] = -a["n"]
        return farbig(a, (.006, .006, .0065) if unten == 0 else (.012, .012, .013), .07 if unten == 0 else .5), fn
    so, fo = schirm(0); su, _ = schirm(.0022); s_ = np.linspace(.0, 1, 61); kante = farbig(schlauch(fo(s_, np.ones(61)) - [0, 0, .0011], kreis(.0017, 6), zu=False), (.008, .008, .009), .15)
    # Silberkordel mit Knoepfen, Stern und Kokarde
    k_ = np.linspace(-1.02, 1.02, 60); rr = r0(np.mod(k_, 2 * np.pi)) + .0060; l = np.stack([np.sin(k_) * rr, np.cos(k_) * rr, z0 + .0085 + np.cos(k_) * rr * .13], 1); u = np.linspace(0, 1, 60) * 120; kord = [farbig(schlauch(l + np.stack([0 * u, .0009 * np.cos(u + p), .0014 * np.sin(u + p)], 1), kreis(.0013, 5), zu=False), (.62, .63, .64), .26, True) for p in (0, np.pi)]
    vor = lambda a_, z, d_: np.array([np.sin(a_) * (r0(np.array([a_ % (2 * np.pi)]))[0] + d_), np.cos(a_) * (r0(np.array([a_ % (2 * np.pi)]))[0] + d_), z + np.cos(a_) * r0(np.array([a_ % (2 * np.pi)]))[0] * .13]); kn = [farbig(T_.scheibe(vor(a_, z0 + .0085, .0055), np.array([np.sin(a_), np.cos(a_), 0]), .0065, .004, 16), (.62, .63, .64), .22, True) for a_ in (-1.05, 1.05)]
    kok = [farbig(T_.scheibe(vor(0, z0 + .024, .005 + .001 * j), np.array([0, 1., .13]), r_, .0022, 24), c_, ra_, me) for j, (r_, c_, ra_, me) in enumerate(((.0115, (.60, .61, .62), .25, True), (.0088, (.010, .012, .030), .4, False), (.0055, (.60, .61, .62), .25, True)))]
    # Stern vorn auf dem hochstehenden Bezug
    p = zeil[3][0]; p = np.array([0, p[1], p[2] + p[1] * .13]); e1 = np.array([1., 0, 0]); no = np.array([0, .86, -.30 + .13]); no /= np.linalg.norm(no); no[2] = abs(no[2]) * .15; no /= np.linalg.norm(no); e2 = np.cross(no, e1) * -1; e2 *= np.sign(e2[2]); m2 = 12; V, F = [p + no * .0075], []
    for j in range(2 * m2): w = j * np.pi / m2; q = .0245 if j % 2 == 0 else .0135; V.append(p + no * .0035 + q * (np.sin(w) * e1 + np.cos(w) * e2))
    for j in range(2 * m2): V2 = 1 + j, 1 + (j + 1) % (2 * m2); F.append([0, V2[1], V2[0]])
    V = np.array(V)[np.array(F)].reshape(-1, 3); F = np.arange(len(V)).reshape(-1, 3); nn = np.cross(V[1::3] - V[0::3], V[2::3] - V[0::3]); 
    if (nn @ no).sum() < 0: F = F[:, ::-1]; nn = -nn
    nn /= np.linalg.norm(nn, axis=1, keepdims=True); stern = farbig(dict(v=V, f=F, uv=np.zeros((len(V), 2)), n=np.repeat(nn, 3, 0)), (.66, .67, .69), .20, True); sm = farbig(T_.scheibe(p + no * .006, no, .0085, .004, 20), (.012, .016, .045), .3)
    return verein_c(band, borte, bezug, keder, so, su, kante, *kord, *kn, *kok, stern, sm)


# ================================================================ Koppel mit Taschen
def koppel(m, bh, bj):
    """Breiter Guertel auf der Hose, dicht unter dem Jackensaum; Taschen haengen daran"""
    zw = bh.info["zw"]; V = bh.v0; n = 97; az = np.linspace(0, 2 * np.pi, n); z = zw - .030; c = np.array([0, V[np.abs(V[:, 2] - z) < .02][:, 1].mean()]); q = V[np.abs(V[:, 2] - z) < .035]; w = np.arctan2(q[:, 0], q[:, 1] - c[1]); r = np.hypot(q[:, 0], q[:, 1] - c[1]); R = np.array([r[np.abs(np.angle(np.exp(1j * (w - a)))) < .16].max() for a in az]); R[-1] = R[0]; e = np.concatenate([R[:-1]] * 3); e = gaussian_filter(e, 3); R = np.maximum(e[n - 1:2 * n - 1], R - .004) + .006
    rf = lambda a: np.interp(np.mod(a, 2 * np.pi), az, R); pt = lambda a, d, h: np.stack([np.sin(a) * (rf(a) + d), c[1] + np.cos(a) * (rf(a) + d), z + h + 0 * a], -1); T = []
    pr = [(-.026, .0), (-.026, .0042), (-.023, .0055), (.023, .0055), (.026, .0042), (.026, .0)]; X = np.stack([pt(az, d, h) for h, d in pr]); a = gitter(n, 6, lambda s, t: X[np.round(t * 5).astype(int), np.round(s * (n - 1)).astype(int)], zu=True)
    if (a["n"] * np.stack([np.sin(np.tile(az, 6)), np.cos(np.tile(az, 6)), 0 * np.tile(az, 6)], 1)).sum() < 0: a["f"] = a["f"][:, ::-1]; a["n"] = -a["n"]
    T.append(farbig(a, (.010, .010, .011), .45)); BK = [a["v"]]
    def tasche(a0, b, h, d, z0=.0, rgb=(.012, .012, .013), ra=.55, klappe=True, rund=.35):
        """Gewoelbter Kasten: Breite b, Hoehe h, Tiefe d, Oberkante z0"""
        m_ = 13; k = 9; S, H = np.meshgrid(np.linspace(-1, 1, m_), np.linspace(0, 1, k)); x = S.ravel(); y = H.ravel(); ar = a0 + x * b / 2 / rf(np.array([a0]))[0]; di = d * (1 - np.abs(x) ** 5) ** .5 * (1 - (2 * np.abs(y - .5)) ** 7) ** .5; v = pt(ar, .004 + di, z0 - h * y); g = np.arange(m_ * k).reshape(k, m_); f = np.stack([g[:-1, :-1], g[:-1, 1:], g[1:, 1:], g[1:, :-1]], -1).reshape(-1, 4); no = normalen(v, f); r_ = np.array([np.sin(a0), np.cos(a0), 0])
        if (no @ r_).sum() < 0: f = f[:, ::-1]; no = -no
        T.append(farbig(dict(v=v, f=f, uv=np.stack([x, y], 1), n=no), rgb, ra))
        if klappe: k2 = 5; S, H = np.meshgrid(np.linspace(-1.04, 1.04, m_), np.linspace(0, 1, k2)); x = S.ravel(); y = H.ravel() * (.40 + .06 * np.cos(S.ravel() * 1.5)); ar = a0 + x * b / 2 / rf(np.array([a0]))[0]; di = d * (1 - np.clip(np.abs(x), 0, 1) ** 5) ** .5 * (1 - (2 * np.abs(y - .5)) ** 7) ** .5 + .0022; v = pt(ar, .004 + di, z0 + .001 - h * y); g = np.arange(m_ * k2).reshape(k2, m_); f = np.stack([g[:-1, :-1], g[:-1, 1:], g[1:, 1:], g[1:, :-1]], -1).reshape(-1, 4); no = normalen(v, f); f, no = (f[:, ::-1], -no) if (no @ r_).sum() < 0 else (f, no); T.append(farbig(dict(v=v, f=f, uv=np.stack([x, y], 1), n=no), np.array(rgb) * 1.15, ra)); T.append(farbig(T_.scheibe(pt(np.array([a0]), .005 + d + .0022, z0 - h * .34)[0], r_, .0048, .002, 12), (.35, .35, .36), .3, True))
    tasche(1.05, .070, .100, .030, .030); tasche(1.62, .046, .085, .034, .028); tasche(-.80, .062, .080, .030, .028); tasche(-2.35, .105, .078, .036, .030); tasche(2.35, .060, .115, .030, .030)
    tasche(-1.52, .062, .175, .040, .034, klappe=False); tasche(-1.52, .050, .045, .046, .062, (.016, .016, .017), .4, False)   # geschlossenes Holster
    # Funkgeraet mit Antenne hinten links
    tasche(-1.98, .052, .120, .036, .060, (.014, .014, .015), .5, False); q = pt(np.array([-2.05]), .024, .055)[0]; T.append(farbig(schlauch(np.linspace(q, q + [0, 0, .085], 6), kreis(.0042, 8), zu=False, kappen=True), (.010, .010, .010), .6))
    # Schnalle
    s = pt(np.array([0.]), .0062, 0)[0]; T.append(farbig(T_.quader_auf(None, 0, 0, 0, 0, 0), (0, 0, 0), .5)) if False else None
    for bx, bz, dd, rgb, ra in ((.034, .025, .0045, (.012, .012, .013), .35), (.010, .017, .0065, (.02, .02, .022), .3)):
        v = np.array([[x, y, z_] for y in (0, dd) for x, z_ in ((-bx, -bz), (bx, -bz), (bx, bz), (-bx, bz))]) + s; f = np.array([(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]); V_ = v[f].reshape(-1, 3); nn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]); nn /= np.linalg.norm(nn, axis=1, keepdims=True); mi = v.mean(0); f2 = np.arange(20).reshape(5, 4); fl = ((v[f].mean(1) - mi) * nn).sum(1) < 0; f2[fl] = f2[fl][:, ::-1]; nn[fl] *= -1; T.append(farbig(dict(v=V_, f=f2, uv=np.zeros((20, 2)), n=np.repeat(nn, 4, 0)), rgb, ra))
    r = verein_c(*[t for t in T if t is not None]); _, i = cKDTree(bh.v0).query(r["v"], k=6); w = bh.W[i].mean(1); w2 = np.zeros_like(w); w2[:, m.bi["pelvis"]] = 1; r["W"] = vier(.45 * w + .55 * w2); r["mat"] = "teile"; d = w * 0; return r


# ================================================================ Zusammenbau
def bau():
    m = Mensch(SPEC[W_]); gew = koerpergewichte(m); V, W, NV = m.V[:m.nb], m.W[:m.nb], normalen(m.V[:m.nb], np.array(m.bf)); p0 = Pose(m); ruhe_normalen(m, p0); p1 = sitzpose(m, W_); s = Szene(m); nz = m.bones["neck_01"]["head"][2]; e = (m.joints["joint-l-eye"] + m.joints["joint-r-eye"]) / 2; kc = e + [0, -.088, .012]; MO = list(MORPHS)
    bj = jacke_b(m, gew); bh = hose_b(m, gew); print("Kleidung fertig")
    def kleid(bl, name, mat, wulst, wind):
        d = p1.unskin(bl.v1, bl.W); mm = [dict(v=bl.v0, f=bl.f, uvc=bl.uvc, W=bl.W, mat=mat, col=wind(bl.v0), mo=dict(sitz=d))]; q, x1 = saumwulst(bl, *wulst); T = cKDTree(bl.v0); i = T.query(q["v"])[1]; ww = bl.W[i]; q.update(W=ww, mat=mat, col=wind(q["v"]), mo=dict(sitz=p1.unskin(x1, ww))); q.pop("n"); mm.append(q); s.netz(name, mm, ["sitz"])
    P = bj.P; ring = lambda a, b: np.r_[a, b[::-1]]; hem = bj.v0[:, 2].min(); wj = lambda v: np.stack([np.clip(glatt(hem + .16, hem, v[:, 2]) * .35 + .15 * (np.abs(v[:, 0]) > .27), 0, 1), 0 * v[:, 0], 0 * v[:, 0], 1 + 0 * v[:, 0]], 1)
    kleid(bj, "jacke", "jacke", ([(np.r_[P["vl"][0][::-1], P["hl"][0], P["hr"][0][::-1], P["vr"][0]], False), (P["al"][-1], True), (P["ar"][-1], True), (P["kr"][-1], False)], .0030), wj); P = bh.P
    kleid(bh, "hose", "hose", ([(ring(P["v" + q][0], P["h" + q][0]), True) for q in "lr"], .0022), lambda v: np.stack([.25 * glatt(.45, .1, v[:, 2]), 0 * v[:, 0], 0 * v[:, 0], 1 + 0 * v[:, 0]], 1))
    # Hemd am Hals (hellblau) mit Kragenring, Socken, Koppel
    b = farbig(bib(m, .0045, huelle(m, .004)), (.23, .33, .46), .85); b["mat"] = "teile"; b["W"] = b["W"]
    so = [f for f in m.bf if (V[f][:, 2] > .035).all() and (V[f][:, 2] < .22).all() and (np.abs(V[f][:, 0]) > .05).all()]; u = np.unique(so); mp = -np.ones(m.nb, int); mp[u] = np.arange(len(u)); sk = farbig(dict(v=V[u] + NV[u] * .0025, f=mp[np.array(so)], uv=np.zeros((len(u), 2)), n=NV[u]), (.008, .008, .009), .9); sk["W"] = vier(W[u]); sk["mat"] = "teile"
    s.netz("ausruestung", [b, sk, koppel(m, bh, bj)])
    # Kopf und Haende
    hk = W[:, m.bi["head"]] + W[:, m.bi["neck_01"]]; kf = [i for i, f in enumerate(m.bf) if (V[f][:, 2] > nz - .055).all() and (np.abs(V[f][:, 0]) < .115).all() and (hk[f] > .12).any()]; hf = handflaechen(m); ii = kf + hf
    sys_ = B.SYS; ers = FG.CA + "/sys"; os.makedirs(ers + "/skins/young_caucasian_male", exist_ok=True); q = ers + "/skins/young_caucasian_male/young_lightskinned_male_diffuse.png"
    if not os.path.exists(q): os.symlink(glob.glob(sys_ + "/skins/middleage_caucasian_male/*diffuse*.png")[0], q)
    B.SYS = ers; ziel = hautbilder(m, W_, [m.bf[i] for i in ii], [m.bft[i] for i in ii]); B.SYS = sys_
    F = np.array([m.bf[i] for i in ii]); FT = np.array([m.bft[i] for i in ii]); u = np.unique(F); mp = -np.ones(m.nb, int); mp[u] = np.arange(len(u)); D = {k: m.gesicht(MORPHS[k]) for k in MO}
    teile = [dict(v=V[u], f=mp[F], uvc=ziel[FT], W=vier(W[u]), mat="haut", mo={k: V[u] + m.dwelt(D[k][u]) for k in MO})]; kw = np.zeros((1, len(m.order))); kw[0, m.bi["head"]] = 1
    def anhang(a, mat, mo=None, **x): a = dict(a, W=np.repeat(kw, len(a["v"]), 0), mat=mat, **x); a["mo"] = mo or {}; teile.append(a)
    for j in ("joint-l-eye", "joint-r-eye"): anhang(auge(m.joints[j] + [0, .0004, 0]), "auge")
    br = brauen(m, W_); TV = cKDTree(V); dd, i4 = TV.query(br["v"], k=4); qq = 1 / (dd + 1e-3); qq /= qq.sum(1, keepdims=True); anhang(br, "brauen", {k: br["v"] + (m.dwelt(D[k][i4]) * qq[..., None]).sum(1) for k in MO})
    lp = m.proxy(SYS + "/eyelashes/eyelashes01/eyelashes01.mhclo"); lf = np.array([f if len(f) == 4 else f + f[-1:] for f in lp["f"]]); lt = np.array([f if len(f) == 4 else f + f[-1:] for f in lp["ft"]]); teile.append(dict(v=lp["v"], f=lf, uvc=lp["vt"][lt], W=np.repeat(kw, len(lp["v"]), 0), mat="wimpern", mo={k: lp["v"] + m.dwelt(lp["fit"](D[k])) for k in MO}))
    tp = m.proxy(SYS + "/teeth/teeth_base/teeth_base.mhclo"); zf, zv, zi = dezimiere(tp, .16); zd = {k: m.dwelt(tp["fit"](D[k]))[zi] for k in MO}; teile.append(dict(v=zv, f=zf[0], uvc=zf[1], W=np.repeat(kw, len(zv), 0), mat="zaehne", mo={k: zv + zd[k] for k in MO})); s.netz("koerper", teile, MO)
    # Schwarze Einsatzstiefel: Form der Fahrerstiefel, Leder umgefaerbt
    te = B.TEX; B.TEX = FG.CA + "/tex"; os.makedirs(B.TEX, exist_ok=True); sh = schuhe(m, "fahrer"); a = np.asarray(Image.open(B.TEX + "/fahrer_schuhe_a.jpg").convert("L"), np.float32) / 255; B.TEX = te; bild(f"{TEX}/{W_}_schuhe_a.jpg", np.clip(np.stack([a * .34, a * .35, a * .375], 2), 0, 1))
    for k, q in (("n", "jpg"), ("m", "png")): im = Image.open(f"{FG.CA}/tex/fahrer_schuhe_{k}.{q}"); im.save(f"{TEX}/{W_}_schuhe_{k}.{q}", **(dict(quality=92, subsampling=0) if q == "jpg" else {})); importdatei(f"{TEX}/{W_}_schuhe_{k}.{q}")
    for a in sh:
        if a["mat"] == "teile": a["col"][:, :3] = (.010, .010, .011)
    s.netz("schuhe", sh)
    # Muetze: sitzt auf dem Kopf, Band folgt der Kopfform
    hv = V[(W[:, m.bi["head"]] > .5)] - kc; q = hv[(hv[:, 2] + 0 > .030) & (hv[:, 2] < .075)]; w = np.arctan2(q[:, 0], q[:, 1]); r = np.hypot(q[:, 0], q[:, 1]); az = np.linspace(0, 2 * np.pi, 97); R = np.array([np.percentile(r[np.abs(np.angle(np.exp(1j * (w - a)))) < .28], 88) for a in az]); R = gaussian_filter(np.concatenate([R[:-1]] * 3), 4)[96:193] + .0035
    print("Kopf rund um das Band", R.min().round(3), R.max().round(3)); h = muetze(lambda a: np.interp(np.mod(a, 2 * np.pi), az, R)); s.netz("muetze", [dict(h, v=h["v"] + kc, W=np.repeat(kw, len(h["v"]), 0), mat="teile")])
    a = haar_fahrer(m); z = a["v"][:, 2] - kc[2] - (a["v"][:, 1] - kc[1]) * .13; f = np.asarray(a["f"]); a["f"] = f[(z[f] < .058).all(1)]; a["mat"] = "haar"; s.netz("haar_helm", [a])
    s.export(ZIELNAME); json.dump(dict(hoehe=SPEC[W_]["height"], sohle=.027, kopf=[float(x) for x in kc], auge=[float(x) for x in e], sitz_becken=float((m.bones["thigh_l"]["head"][2] - m.bones["pelvis"]["head"][2]))), open(f"{ZIEL}/{W_}.json", "w"))


if __name__ == "__main__":
    a = sys.argv[1:] or ["stoff", "bau"]; os.makedirs(FG.CA, exist_ok=True)
    if "laden" in a: KO.laden()
    FG.kapuzen = lambda *x: None
    if "stoff" in a: FG.stoff(W_)
    if "bau" in a: bau()
