"""CREW Teil 2: Arbeitskleidung bemalen, Schuerze, Kappe, Strickmuetze, Tuch, Dutt, Bart, Brille -> GLB. Wird von figuren_crew.py aufgerufen (dort Koerper und Schnittmasse).
AUSSTATTUNG = Farben und Zubehoer je Person. Neue Person: Zeile dort + SPEC/KLEID in figuren_crew.py."""
import json, glob, os
import numpy as np, cv2
import figuren as FG
import figuren_bau as B
from figuren_bau import *
from scipy.spatial import ConvexHull
B.CA = FG.CA
A3 = lambda *x: np.array(x, float)
CREME = A3(.62, .57, .46); GRAU = A3(.045, .048, .052); ORANGE = A3(.62, .13, .012)
AUSSTATTUNG = {
    "crew_toni": dict(name="Toni", jacke=A3(.150, .016, .013), passe=A3(.022, .021, .022), garn=A3(.42, .06, .045), hose=A3(.030, .030, .033), knie=A3(.012, .012, .013), hemd=(.016, .016, .018), haut="middleage_caucasian_male", oel=.62, hand="nackt", schuh=(.55, .55, .58)),
    "crew_jessi": dict(name="Jessi", jacke=A3(.018, .066, .078), passe=A3(.30, .062, .010), garn=A3(.55, .16, .03), hose=A3(.020, .058, .068), knie=A3(.012, .030, .036), hemd=(.60, .57, .50), haut="young_african_female", oel=.34, hand="nitril", schuh=(.75, .72, .68)),
    "crew_olaf": dict(name="Olaf", jacke=A3(.085, .100, .118), passe=A3(.060, .072, .088), garn=A3(.22, .25, .28), hose=A3(.040, .034, .027), knie=A3(.022, .018, .014), hemd=(.050, .016, .013), haut="old_caucasian_male", oel=.42, hand="leder", schuh=(.62, .50, .40)),
    # Schnellrestaurant: schlichtes dunkles Hemd mit gelbem Rand, schwarze Hose, schwarze Schuhe, kein Zeichen (dienst=True: hemd_d/hose_d, keine Flecken, keine Muetze)
    "crew_svenja": dict(name="Svenja", dienst=True, jacke=A3(.030, .032, .036), garn=A3(.060, .062, .068), rand=A3(.72, .42, .030), hose=A3(.014, .014, .016), hemd=(.020, .021, .024), haut="young_caucasian_female", hand="nackt", schuh=(.10, .10, .11)),
    "crew_kollege": dict(name="", dienst=True, jacke=A3(.030, .032, .036), garn=A3(.060, .062, .068), rand=A3(.72, .42, .030), hose=A3(.014, .014, .016), hemd=(.020, .021, .024), haut="young_asian_male", hand="nackt", schuh=(.10, .10, .11))}


def fl(sd, w=.0006): return glatt(w, -w, sd)
def rechteck(x, y, bx, by, r=.0): q = np.stack([np.abs(x) - bx + r, np.abs(y) - by + r], -1); return np.hypot(*np.moveaxis(np.maximum(q, 0), -1, 0)) + np.minimum(q.max(-1), 0) - r

def plan(w, name, reihen, rand=.012):
    """Schnittteile platzsparend auf das Texturblatt legen -> Lage je Teil, Kantenlaenge in m"""
    z = np.load(f"{B.CA}/{w}_{name}.npz"); T = json.loads(str(z["teile"])); UV = z["UV"]; P = {}; y = rand; br = 0
    for r in reihen:
        x = rand; h = 0
        for k in r: o, a, b = T[k]; d = np.ptp(UV[o:o + a * b], 0); P[k] = (x, y, 0); x += d[0] + rand; h = max(h, d[1])
        y += h + rand; br = max(br, x)
    return P, max(br, y)

def kolben_bild(n=640):
    im = Image.new("L", (n, n)); d = ImageDraw.Draw(im); s = n / 100; L_ = lambda *p: [(x * s, y * s) for x, y in p]
    d.rounded_rectangle((26 * s, 10 * s, 74 * s, 50 * s), 5 * s, fill=255)
    for y in (17, 23, 29): d.rectangle((24 * s, y * s, 76 * s, (y + 2.4) * s), fill=0)
    d.ellipse((43 * s, 34 * s, 57 * s, 48 * s), fill=0); d.polygon(L_((46, 44), (54, 44), (57, 76), (43, 76)), fill=255); d.ellipse((38 * s, 70 * s, 62 * s, 94 * s), fill=255); d.ellipse((44 * s, 76 * s, 56 * s, 88 * s), fill=0); return im

def faerbe(bl, k, c, r=None, h=0.0, ra=None):
    k = np.asarray(k, np.float32); bl.alb[:] = bl.alb * (1 - k[..., None]) + np.asarray(c) * (1 if r is None else 1 + .06 * r[..., None]) * k[..., None]; bl.h[:] += (h * k).astype(np.float32)
    if ra is not None: bl.rau[:] = bl.rau * (1 - k) + ra * k

def flecken(bl, wo, saat, menge):
    """Oelflecken und Wischer: dunkel, etwas speckig"""
    px = bl.px; f = rausch(bl.U.shape, .13 / px, saat + 1, 2); r = rausch(bl.U.shape, .020 / px, saat, 3); k = glatt(1.75, 2.15, r + .55 * f + .95 * menge * wo) * (wo > 0); s = cv2.GaussianBlur(rausch(bl.U.shape, .004 / px, saat + 2), (0, 0), .0006 / px, sigmaY=.018 / px); s /= s.std(); q = glatt(1.5, 2.6, s + .8 * f + menge * wo) * (wo > 0) * .5
    a = np.clip(k * .82 + q, 0, .9); bl.alb *= (1 - a)[..., None]; bl.alb += (a[..., None] * A3(.008, .0065, .005)); bl.rau -= (.30 * a).astype(np.float32)


# ================================================================ Arbeitsjacke / Kittel
def jacke_w(m, w, gew, A):
    pl, M = plan(w, "jacke", [["al", "ar"], ["vr", "vl", "hl", "hr"], ["kr"]]); bl = Blatt(m, w, "jacke", pl, M, 2048, gew, HAENDE + ["head"]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv; W = KLEID[w]["jacke"]["W"]; L = i["aermel"]; olaf = w == "crew_olaf"; g_ = A["garn"]
    rumpf, arm, vorn, hint, kr = bl.teil("vl", "vr", "hl", "hr"), bl.teil("al", "ar"), bl.teil("vl", "vr"), bl.teil("hl", "hr"), bl.teil("kr"); r = rausch(U.shape, 80, 4, 4); fein = rausch(U.shape, 3, 9); bl.alb[:] = A["jacke"] * (1 + .07 * r[..., None] + .035 * fein[..., None]); bl.rau[:] = .84 + .04 * r; top = float(bl.UV[P["vl"]][..., 1].max()); f = g_
    side = [P[k][:, 0] for k in ("vl", "vr", "hl", "hr")]
    # Passe an der Schulter, Kragen und Manschetten in der zweiten Farbe
    y0 = top - (.135 if olaf else .150); d = np.where(rumpf, Vv - y0 - .012 * np.cos(U / W * 2 * np.pi) * hint, 1)
    if not olaf: faerbe(bl, rumpf * fl(-d), A["passe"], r, .0007); faerbe(bl, kr * 1.0, A["passe"], r); faerbe(bl, arm * glatt(L - .062, L - .061, Vv), A["passe"], r, .0009); faerbe(bl, arm * fl(np.hypot((U) / .052, (Vv - L * .56) / .078) * .05 - .05), A["passe"], r, .0010); bl.naht(np.where(arm, np.abs(np.hypot(U / .052, (Vv - L * .56) / .078) * .06 - .06), 1), .0006)
    bl.naht(np.abs(d), .0009); bl.stich(np.where(d > 0, d, 1), .003, f, U, wo=rumpf); bl.stich(np.where(d > 0, d, 1), .009, f, U, wo=rumpf)
    bl.naht(bl.linie(*side)); bl.stich(bl.linie(*side), .004, f, Vv, wo=rumpf); ds = bl.linie(*[P[k][-1, :i["nS"]] for k in ("vl", "vr", "hl", "hr")]); bl.naht(ds); bl.stich(ds, .005, f, U, wo=rumpf); da = bl.linie(P["al"][0], P["ar"][0]); bl.naht(da, .0015); bl.stich(da, .004, f, U, wo=arm); bl.stich(da, .010, f, U, wo=arm)
    bl.naht(bl.linie(*[P[k][i["jA"]:, 0] for k in ("vl", "vr", "hl", "hr")]), .0014); bl.naht(bl.linie(P["al"][:, 0], P["al"][:, -1], P["ar"][:, 0], P["ar"][:, -1]))
    for y, wo in ((.028, rumpf), (L - .061, arm), (L - .006, arm)): d = np.where(wo, np.abs(Vv - y), 1); bl.naht(d, .0012 if y < .1 else .0014); bl.stich(d, .003, f, U, wo=wo)
    k = arm * fl(np.hypot(U - .055, Vv - (L - .032)) - .0062); faerbe(bl, k, (.05, .05, .052) if not olaf else (.36, .33, .28), None, .0018, .3)
    # Knopfleiste vorn
    dz = bl.linie(P["vl"][:, -1], P["vr"][:, -1]); lei = vorn * fl(dz - .024); bl.h += (.0013 * lei).astype(np.float32); bl.stich(np.where(vorn, dz, 1), .021, f, Vv, wo=vorn); bl.stich(np.where(vorn, dz, 1), .004, f, Vv, wo=vorn)
    for y in np.arange(.075, top - .03, .098): k = bl.teil("vl") * fl(np.hypot(dz - .012, Vv - y) - .0065); faerbe(bl, k, (.36, .33, .28) if olaf else (.42, .40, .37), None, .0020, .32); bl.met[k > .5] = 0 if olaf else 1; bl.h -= (.0012 * bl.teil("vl") * fl(np.hypot(dz - .012, Vv - y) - .0028)).astype(np.float32)
    # Brusttaschen, Seitentaschen
    cx, cy = W / 4 + .012, y0 - .072; bx, by = .058, .064
    def tasche(cx, cy, bx, by, patte=True, wo=vorn):
        s = rechteck(U - cx, Vv - cy, bx, by, .008); t = fl(s); bl.h[:] += (wo * .0016 * t).astype(np.float32); bl.naht(np.where(wo, np.abs(s), 1), .0007, .0016)
        for ab in (.003, .0085): bl.stich(np.where(wo & (s < 0), -s, 1), ab, f, U + Vv, wo=wo)
        if patte: p = rechteck(U - cx, Vv - (cy + by - .012), bx + .004, .024, .005); bl.h[:] += (wo * .0018 * fl(p)).astype(np.float32); bl.naht(np.where(wo, np.abs(p), 1), .0006); bl.stich(np.where(wo & (p < 0), -p, 1), .003, f, U + Vv, wo=wo); k = wo * fl(np.hypot(U - cx, Vv - (cy + by - .026)) - .0055); faerbe(bl, k, (.36, .33, .28) if olaf else (.42, .40, .37), None, .0015, .32)
        return s
    tasche(cx, cy, bx, by, not olaf); tasche(W / 4 - .005, .125 if not olaf else .165, .070, .075, False)
    # Namensschild, Rueckendruck
    g = P["vl"]; a, b = bl.AT[g[:, 0], 0].mean(), bl.AT[g[:, -1], 0].mean(); nx = a + (b - a) * (cx / (W / 2)); ny = pl["vl"][1] + y0 + .030; sch = Image.new("L", (520, 190)); ImageDraw.Draw(sch).rounded_rectangle((6, 6, 514, 184), 80, fill=255); bl.text("", nx, ny, .088, CREME, .97, bild_=sch, hoehe=.0010); ra = Image.new("L", (520, 190)); ImageDraw.Draw(ra).rounded_rectangle((18, 18, 502, 172), 70, outline=255, width=9); bl.text("", nx, ny, .088, A["jacke"] * .6, .95, bild_=ra, hoehe=.0003)
    schr = [q for q in glob.glob(os.path.dirname(os.path.abspath(__file__)) + "/../game/assets/fonts/Caveat*.ttf") if "Bold" in q or "wght" in q]; bl.text(A["name"], nx, ny - .001, .050, A["jacke"] * .5, .97, fontb=schr[0] if schr else None, hoehe=.0005)
    rx = (bl.AT[P["hl"]][..., 0].min() + bl.AT[P["hr"]][..., 0].max()) / 2; ry = pl["hl"][1] + y0; druck = CREME * (.92 if not olaf else .8)
    bl.text("", rx, ry - .115, .120, druck, .93, bild_=kolben_bild(), hoehe=.0004); bl.text("SPÄTSCHICHT", rx, ry - .200, .255, druck, .95, hoehe=.0004)
    # Abrieb auf den Graten, dunkle Taeler, Flecken
    g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, bl.hn(bl.X1))], 1)); bl.alb *= (1 + .30 * np.clip(-g.mean(2), 0, 1) * (.6 + .4 * r) - .20 * np.clip(g.mean(2), 0, 1))[..., None]
    flecken(bl, arm * (.35 + .9 * glatt(L * .45, L, Vv)) + vorn * (.55 + .6 * glatt(.40, .10, Vv)) + hint * .10 + kr * .1, 31 + len(w), A["oel"]); bl.alb = SRGB(np.clip(bl.alb, 0, 1)); bl.sichern(); bl.cx, bl.top, bl.y0, bl.cy = cx, top, y0, cy + by; return bl


# ================================================================ Arbeitshose mit Kniebesatz und Beintaschen
def hose_w(m, w, gew, A):
    pl, M = plan(w, "hose", [["vr", "vl", "hl", "hr"]]); bl = Blatt(m, w, "hose", pl, M, 2048, gew, ARME + ["head", "neck_01", "upperarm_l", "upperarm_r"]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv; Lg = i["L"]; vorn, hint = bl.teil("vl", "vr"), bl.teil("hl", "hr"); r = rausch(U.shape, 60, 6, 5); f = A["garn"] * .8; kn = i["vk"]
    bl.alb[:] = A["hose"] * (1 + .08 * r[..., None] + .04 * rausch(U.shape, 3, 8)[..., None]); bl.rau[:] = .86; seite = bl.linie(*[P[k][:, 0] for k in P]); innen = bl.linie(*[P[k][:, -1] for k in P])
    k = vorn * fl(rechteck(U - .125, Vv - kn, .30, .135, .0)); faerbe(bl, k, A["knie"], r, .0011, .9)
    for y in (kn - .135, kn + .135): d = np.where(vorn, np.abs(Vv - y), 1); bl.naht(d, .0008); bl.stich(d, .003, f, U, wo=vorn); bl.stich(d, .009, f, U, wo=vorn)
    for d in (seite, innen): bl.naht(d, .0010, .0012); bl.stich(d, .0035, f, Vv); bl.stich(d, .0095, f, Vv)
    yb = Lg - .042; b = glatt(yb - .001, yb + .001, Vv); bl.h += (.0014 * b).astype(np.float32); bl.naht(np.abs(Vv - yb), .0006); bl.stich(np.abs(Vv - yb), .0024, f, U)
    for s_, wo in ((rechteck(U - .035, Vv - (kn + .245), .070, .085, .008), vorn | hint), (rechteck(U - .145, Vv - (Lg - .130), .064, .072, .006), hint)):
        bl.h += (wo * .0022 * fl(s_)).astype(np.float32); bl.naht(np.where(wo, np.abs(s_), 1), .0009, .0016); bl.stich(np.where(wo & (s_ < 0), -s_, 1), .003, f, U + Vv, wo=wo); bl.stich(np.where(wo & (s_ < 0), -s_, 1), .009, f, U + Vv, wo=wo)
    p = rechteck(U - .035, Vv - (kn + .245 + .078), .074, .022, .004); bl.h += (.0018 * fl(p)).astype(np.float32); bl.naht(np.abs(p), .0005); bl.naht(np.abs(Vv - .018), .0012); bl.stich(np.abs(Vv - .018), .002, f, U)
    g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, bl.hn(bl.X1))], 1)); bl.alb *= (1 + .45 * np.clip(-g.mean(2), 0, 1.2) - .20 * np.clip(g.mean(2), 0, 1) + .55 * vorn * np.exp(-((Vv - kn) / .09) ** 2) * np.clip(.4 + .4 * r, 0, 1) + .3 * glatt(.10, .0, Vv))[..., None]
    flecken(bl, vorn * (.35 + .8 * np.exp(-((Vv - kn - .20) / .16) ** 2)) + hint * (.15 + .6 * np.exp(-((Vv - (Lg - .16)) / .07) ** 2)), 57 + len(w), A["oel"]); bl.alb = SRGB(np.clip(bl.alb, 0, 1)); bl.sichern(); return bl


# ================================================================ Diensthemd und schlichte Hose (Schnellrestaurant)
def hemd_d(m, w, gew, A):
    pl, M = plan(w, "jacke", [["al", "ar"], ["vr", "vl", "hl", "hr"], ["kr"]]); bl = Blatt(m, w, "jacke", pl, M, 2048, gew, HAENDE + ["head"]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv; W = KLEID[w]["jacke"]["W"]; L = i["aermel"]; g_ = A["garn"]; gelb = A["rand"]
    rumpf, arm, vorn, hint, kr = bl.teil("vl", "vr", "hl", "hr"), bl.teil("al", "ar"), bl.teil("vl", "vr"), bl.teil("hl", "hr"), bl.teil("kr"); r = rausch(U.shape, 80, 4, 4); fein = rausch(U.shape, 2, 9); bl.alb[:] = A["jacke"] * (1 + .05 * r[..., None] + .05 * fein[..., None]); bl.rau[:] = .80 + .03 * r; top = float(bl.UV[P["vl"]][..., 1].max())
    side = [P[k][:, 0] for k in ("vl", "vr", "hl", "hr")]; d = np.where(rumpf, Vv - (top - .120) - .010 * np.cos(U / W * 2 * np.pi) * hint, 1); bl.naht(np.abs(d), .0006); bl.stich(np.where(d > 0, d, 1), .003, g_, U, wo=rumpf)      # Sattel
    bl.naht(bl.linie(*side), .0008); ds = bl.linie(*[P[k][-1, :i["nS"]] for k in ("vl", "vr", "hl", "hr")]); bl.naht(ds, .0008); bl.stich(ds, .004, g_, U, wo=rumpf); da = bl.linie(P["al"][0], P["ar"][0]); bl.naht(da, .0010); bl.stich(da, .004, g_, U, wo=arm); bl.naht(bl.linie(*[P[k][i["jA"]:, 0] for k in ("vl", "vr", "hl", "hr")]), .0010); bl.naht(bl.linie(P["al"][:, 0], P["al"][:, -1], P["ar"][:, 0], P["ar"][:, -1]), .0008)
    # gelber Rand: Kragenkante und Manschetten; Saum unten nur gesteppt
    faerbe(bl, kr * fl(bl.linie(P["kr"][-1]) - .0065), gelb, r, .0004); faerbe(bl, arm * glatt(L - .0125, L - .0120, Vv), gelb, r, .0004); dm = np.where(arm, np.abs(Vv - (L - .055)), 1); bl.naht(dm, .0008); bl.stich(dm, .003, g_, U, wo=arm); dm = np.where(rumpf, np.abs(Vv - .016), 1); bl.naht(dm, .0008); bl.stich(dm, .002, g_, U, wo=rumpf)
    dz = bl.linie(P["vl"][:, -1], P["vr"][:, -1]); bl.h += (.0009 * vorn * fl(dz - .017)).astype(np.float32); bl.stich(np.where(vorn, dz, 1), .0145, g_, Vv, wo=vorn)      # Knopfleiste
    for y in np.arange(.060, top - .03, .085): q = np.hypot(dz - .0085, Vv - y); k = bl.teil("vl") * fl(q - .0050); faerbe(bl, k, (.045, .046, .050), None, .0016, .28); bl.h -= (.0010 * bl.teil("vl") * fl(q - .0022)).astype(np.float32)
    k = arm * fl(np.hypot(U - .050, Vv - (L - .032)) - .0048); faerbe(bl, k, (.045, .046, .050), None, .0015, .28)
    # eine Brusttasche (rechts im Bild), Namensschild auf der anderen Seite
    cx, cy = W / 4 + .006, top - .215; q = rechteck(U - cx, Vv - cy, .048, .055, .008); wo = bl.teil("vr"); bl.h[:] += (wo * .0011 * fl(q)).astype(np.float32); bl.naht(np.where(wo, np.abs(q), 1), .0005, .0012); bl.stich(np.where(wo & (q < 0), -q, 1), .003, g_, U + Vv, wo=wo)
    if A["name"]:
        g = P["vl"]; a, b = bl.AT[g[:, 0], 0].mean(), bl.AT[g[:, -1], 0].mean(); nx = a + (b - a) * (cx / (W / 2)); ny = pl["vl"][1] + top - .175; sch = Image.new("L", (520, 170)); ImageDraw.Draw(sch).rounded_rectangle((4, 4, 516, 166), 34, fill=255); bl.text("", nx, ny, .066, A3(.80, .79, .76), .98, bild_=sch, hoehe=.0014); st = Image.new("L", (520, 170)); ImageDraw.Draw(st).rectangle((24, 132, 496, 146), fill=255); bl.text("", nx, ny, .066, gelb, .97, bild_=st); bl.text(A["name"], nx, ny + .0022, .036, A3(.02, .02, .022), .97)
    g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, bl.hn(bl.X1))], 1)); bl.alb *= (1 + .16 * np.clip(-g.mean(2), 0, 1) - .22 * np.clip(g.mean(2), 0, 1))[..., None]; bl.alb = SRGB(np.clip(bl.alb, 0, 1)); bl.sichern(); return bl

def hose_d(m, w, gew, A):
    pl, M = plan(w, "hose", [["vr", "vl", "hl", "hr"]]); bl = Blatt(m, w, "hose", pl, M, 2048, gew, ARME + ["head", "neck_01", "upperarm_l", "upperarm_r"]); P, i = bl.P, bl.info; U, Vv = bl.U, bl.Vv; Lg = i["L"]; vorn, hint = bl.teil("vl", "vr"), bl.teil("hl", "hr"); r = rausch(U.shape, 60, 6, 5); f = A["hose"] * 2.0
    bl.alb[:] = A["hose"] * (1 + .06 * r[..., None] + .05 * rausch(U.shape, 2, 8)[..., None]); bl.rau[:] = .84; seite = bl.linie(*[P[k][:, 0] for k in P]); innen = bl.linie(*[P[k][:, -1] for k in P])
    for d in (seite, innen): bl.naht(d, .0008, .0009); bl.stich(d, .0035, f, Vv)
    yb = Lg - .038; bl.h += (.0012 * glatt(yb - .001, yb + .001, Vv)).astype(np.float32); bl.naht(np.abs(Vv - yb), .0006); bl.stich(np.abs(Vv - yb), .0024, f, U)
    d = np.where(vorn & (Vv < yb) & (Vv > yb - .16), np.abs(U - .030 - (yb - Vv) * -.12), 1); bl.naht(d, .0008, .0012); q = rechteck(U - .145, Vv - (Lg - .120), .058, .062, .006); bl.h += (hint * .0011 * fl(q)).astype(np.float32); bl.naht(np.where(hint, np.abs(q), 1), .0006, .0010); bl.naht(np.abs(Vv - .022), .0008); bl.stich(np.abs(Vv - .022), .002, f, U)
    g = bl.tex(np.stack([bl.hohl(bl.X0, bl.hn(bl.X0)), bl.hohl(bl.X1, bl.hn(bl.X1))], 1)); bl.alb *= (1 + .30 * np.clip(-g.mean(2), 0, 1.2) - .20 * np.clip(g.mean(2), 0, 1))[..., None]; bl.alb = SRGB(np.clip(bl.alb, 0, 1)); bl.sichern(); return bl


# ================================================================ Lederschuerze: liegt auf Jacke und Hose, Latz, Beutel, Nackenriemen, Bindebaender
def schuerze(m, bj, bh, w):
    armw = bj.W[:, [m.bi[b] for b in ARME + ["upperarm_l", "upperarm_r"]]].sum(1); X = np.concatenate([bj.v0[armw < .25], bh.v0]); XW = np.concatenate([bj.W[armw < .25], bh.W]); T = cKDTree(X); nz = m.bones["neck_01"]["head"][2]; zt, zw = nz - .165, bh.info["zw"] if "zw" in bh.info else bh.v0[:, 2].max() - .02; zu = m.bones["calf_l"]["head"][2] + .055; ny, nx = 61, 45
    zz = np.linspace(zt, zu, ny); halb = lambda z: np.interp(z, [zu, zw - .06, zw + .03, zw + .12, zw + .20, zt], [.315, .325, .285, .165, .128, .112])
    def huell(z, aus=.0075):
        q = X[np.abs(X[:, 2] - z) < .040][:, :2]; h = q[ConvexHull(q).vertices]; d = np.diff(np.r_[h, h[:1]], axis=0); l = np.linalg.norm(d, axis=1); t = np.r_[0, np.cumsum(l)]; s = np.linspace(0, t[-1], 400, endpoint=False); p = np.stack([np.interp(s, t, np.r_[h[:, k], h[:1, k]]) for k in (0, 1)], 1); p = gaussian_filter(p, (5, 0), mode="wrap"); c = p.mean(0); n = np.roll(p, -1, 0) - np.roll(p, 1, 0); n = np.stack([n[:, 1], -n[:, 0]], 1); n /= np.linalg.norm(n, axis=1, keepdims=True); n *= np.sign((n * (p - c)).sum()); p = p + n * aus
        i0 = np.argmin(np.abs(p[:, 0]) + 9 * (p[:, 1] < c[1])); p = np.roll(p, -i0, 0); 
        if p[5, 0] < 0: p = np.roll(p[::-1], 1, 0)
        return p
    def auf(p, s): q = np.r_[p[-200:], p[:201]]; l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]; l -= l[200]; return np.stack([np.interp(s, l, q[:, k]) for k in (0, 1)], 1)
    H = [huell(z) for z in zz]; S = np.stack([np.linspace(-1, 1, nx) * halb(z) for z in zz]); V = np.stack([np.c_[auf(h, s), np.full(nx, z)] for h, s, z in zip(H, S, zz)]); V[..., :2] = gaussian_filter(V[..., :2], (1.6, 1.0, 0), mode="nearest")
    unten_ = glatt(zw - .05, zu, zz)[:, None]; V[..., 1] += unten_ * (.010 + .006 * np.sin(S * 34) * unten_); d, k = T.query(V.reshape(-1, 3), k=10); g = 1 / (d + .004) ** 2; g /= g.sum(1, keepdims=True); Wt = (XW[k] * g[..., None]).sum(1).reshape(ny, nx, -1); Wt = gaussian_filter(Wt, (3, 2.5, 0), mode="nearest"); Wt /= Wt.sum(2, keepdims=True); Wt = vier(Wt.reshape(-1, Wt.shape[-1]))
    v = V.reshape(-1, 3); gi = np.arange(ny * nx).reshape(ny, nx); f = np.stack([gi[:-1, :-1], gi[1:, :-1], gi[1:, 1:], gi[:-1, 1:]], -1).reshape(-1, 4); n = normalen(v, f)
    if n[:, 1].sum() < 0: f = f[:, ::-1]; n = -n
    MS = zt - zu + .03; uv = np.stack([(S.ravel() + MS / 2) / MS, (np.repeat(zz, nx) - zu + .015) / MS], 1); wind = np.stack([.35 * glatt(zw - .1, zu, v[:, 2]), 0 * v[:, 0], 0 * v[:, 0], 1 + 0 * v[:, 0]], 1)
    vo = dict(v=v, f=f, uv=uv, n=n, W=Wt, mat="schuerze", col=wind); hi = dict(vo, v=v - n * .0028, f=f[:, ::-1], n=-n)
    # Leder: Relief, Naht am Rand, Beutel, Stiftfach, Abrieb, Flecken
    R = 1024; px = MS / R; y, x = np.mgrid[0:R, 0:R]; Sx = (x + .5) * px - MS / 2; Zz = zu - .015 + (R - y - .5) * px; r = rausch((R, R), 90, 3, 5); fe = rausch((R, R), 5, 6, 2); hb = halb(Zz); dr = np.minimum(np.minimum(hb - np.abs(Sx), zt - Zz), Zz - zu); c = A3(.062, .034, .019) * (1 + .16 * r[..., None] + .05 * fe[..., None]); ra = .56 + .06 * r; h = .00012 * fe
    def nah(d, wo=1.0): nonlocal h, c; s = np.exp(-(d / .0009) ** 2) * wo; st = s * (np.mod(Sx + Zz, .0052) < .0036); h = h - .0004 * np.exp(-(d / .0016) ** 2) * wo + .0007 * st; c = c * (1 - st[..., None]) + A3(.30, .17, .07) * st[..., None]
    nah(np.abs(dr - .008)); kl = fl(np.abs(dr) - .003); c = c * (1 - .45 * kl[..., None])
    for cx, cz, bx, bz in ((0, zw - .155, .150, .090), (.030, zt - .115, .040, .052)):
        s = rechteck(Sx - cx, Zz - cz, bx, bz, .012); t = fl(s); h += .0020 * t; c = c * (1 - .06 * t[..., None]); nah(np.abs(s + .005)); nah(np.abs(s + .011)); k = np.exp(-(np.abs(s) / .002) ** 2); c = c * (1 - .5 * k[..., None])
        if bx > .1: nah(np.where(np.abs(Zz - cz) < bz, np.abs(Sx - .02), 1)); 
        for sg in (-1, 1): q = np.hypot(Sx - cx - sg * (bx - .006), Zz - cz - bz + .006); k = fl(q - .0042); c = c * (1 - k[..., None]) + A3(.42, .28, .12) * k[..., None]; h += .0012 * k; ra = ra * (1 - k) + .3 * k
    ab = np.clip(np.exp(-((Zz - zw + .02) / .09) ** 2) + .8 * np.exp(-((Sx) / .10) ** 2) * np.exp(-((Zz - zw - .16) / .10) ** 2) + np.exp(-((dr) / .010) ** 2), 0, 1) * np.clip(.5 + .5 * r, 0, 1); c = c * (1 + 1.1 * ab[..., None]); ra = ra - .10 * ab; o = glatt(1.1, 1.7, rausch((R, R), 46, 21, 3) + .5 * rausch((R, R), 200, 22)); c = c * (1 - .72 * o[..., None]); ra = ra - .24 * o; gy, gx = np.gradient(h, px); no = np.stack([-gx, gy, np.ones_like(gx)], 2); no /= np.linalg.norm(no, axis=2, keepdims=True)
    bild(f"{TEX}/{w}_schuerze_a.jpg", SRGB(np.clip(c, 0, 1))); bild(f"{TEX}/{w}_schuerze_n.jpg", no * .5 + .5, 92); eins = np.ones((R, R)); bild(f"{TEX}/{w}_schuerze_m.png", cv2.resize(np.stack([eins, eins, np.clip(ra, .1, 1), eins], 2).astype(np.float32), (512, 512), interpolation=cv2.INTER_AREA))
    # Riemen
    J = bj.v0; JN = normalen(J, bj.f); TJ = cKDTree(J); led = (.034, .018, .010); teile = []
    def druck(p, ab, n_=3):
        for _ in range(n_): d, k = TJ.query(p, k=14); g = 1 / (d + .006) ** 2; g /= g.sum(1, keepdims=True); b = (J[k] * g[..., None]).sum(1); q = (JN[k] * g[..., None]).sum(1); q /= np.linalg.norm(q, axis=1, keepdims=True); p = p + q * (ab - ((p - b) * q).sum(1))[:, None]; p[1:-1] = .5 * p[1:-1] + .25 * (p[2:] + p[:-2])
        return p, q, (bj.W[k] * g[..., None]).sum(1)
    def riemen(p, q, W_, b, dick=.0026):
        t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True); s = np.cross(t, q); s /= np.linalg.norm(s, axis=1, keepdims=True); E = np.stack([p + s * b * u + q * dick * o for u, o in ((-.5, 0), (-.46, 1), (.46, 1), (.5, 0))], 1); n_ = len(p); gi = np.arange(n_ * 4).reshape(n_, 4); f = np.stack([gi[:-1, :-1], gi[:-1, 1:], gi[1:, 1:], gi[1:, :-1]], -1).reshape(-1, 4); v = E.reshape(-1, 3); nn = normalen(v, f)
        if (nn * np.repeat(q, 4, 0)).sum() < 0: f = f[:, ::-1]; nn = -nn
        a = farbig(dict(v=v, f=f, uv=np.zeros((len(v), 2)), n=nn), led, .5); a["W"] = vier(np.repeat(W_, 4, 0)); a["mat"] = "teile"; teile.append(a)
    ob = V[0]; nk = m.bones["neck_01"]["head"]; hinten = J[(np.abs(J[:, 0]) < .03) & (np.abs(J[:, 2] - nz - .01) < .03)][:, 1].min()
    K = np.array([ob[2] - [0, 0, .012], [ob[2][0] * .86, ob[2][1] - .01, nz - .06], [-.080, nk[1] + .035, nz + .005], [-.078, nk[1] - .025, nz + .030], [-.045, hinten, nz + .022], [0, hinten - .004, nz + .016]]); K = np.r_[K, K[-2::-1] * [-1, 1, 1]]; t = np.linspace(0, len(K) - 1, 70); from scipy.interpolate import CubicSpline
    p = CubicSpline(np.arange(len(K)), K)(t); e0, e1 = p[:4].copy(), p[-4:].copy(); p, q, W_ = druck(p, .0050, 4); riemen(p, q, W_, .026)
    h_ = huell(zw + .015, .0095); q_ = np.r_[h_, h_[:1]]; l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q_, axis=0), axis=1))]; hb = halb(zw + .015) - .012; s = np.linspace(hb, l[-1] - hb, 60); p = np.c_[np.stack([np.interp(s, l, q_[:, k]) for k in (0, 1)], 1), np.full(60, zw + .015) + .012 * np.sin(np.linspace(0, np.pi, 60))]; t = np.gradient(p, axis=0); q = np.stack([t[:, 1], -t[:, 0], 0 * t[:, 0]], 1); q /= np.linalg.norm(q, axis=1, keepdims=True); q *= np.sign((q * (p - p.mean(0))).sum()); d, k = T.query(p, k=12); riemen(p, q, XW[k].mean(1), .030); mi = p[30]; Wm = XW[k][30].mean(0)[None]
    for sg, lg in ((-1, .20), (1, .16)): u = np.linspace(0, 1, 14); s_ = np.stack([mi[0] + sg * (.012 + .040 * u), mi[1] - .006 - .010 * np.sin(u * 3), mi[2] - lg * u], 1); riemen(s_, np.tile([0, -1., 0], (14, 1)), np.repeat(Wm, 14, 0), .024); a_ = np.linspace(0, 2 * np.pi, 22); lo = np.stack([mi[0] + sg * (.034 - .034 * np.cos(a_)), mi[1] - .010 - .010 * np.abs(np.sin(a_ / 2)), mi[2] - .010 + .020 * np.sin(a_) - .012 * (1 - np.cos(a_)) / 2], 1); riemen(lo, np.tile([0, -1., 0], (22, 1)), np.repeat(Wm, 22, 0), .020)
    return [vo, hi], teile


# ================================================================ Kopfbedeckung (Lage relativ zur Kopfmitte kc)
def kopfring(m, kc, z0, z1, pz=90):
    V, W = m.V[:m.nb], m.W[:m.nb]; q = V[W[:, m.bi["head"]] > .5] - kc; top = q[:, 2].max(); q = q[(q[:, 2] > z0) & (q[:, 2] < z1)]; a = np.arctan2(q[:, 0], q[:, 1]); r = np.hypot(q[:, 0], q[:, 1]); az = np.linspace(0, 2 * np.pi, 97); R = np.array([np.percentile(r[np.abs(np.angle(np.exp(1j * (a - w)))) < .28], pz) for w in az]); R[:-1] = gaussian_filter(R[:-1], 2.5, mode="wrap"); R[-1] = R[0]; return (lambda w: np.interp(np.mod(w, 2 * np.pi), az, R)), top

def mantel(X, C, ra, mitte=(0, 0, .05)):
    """Ringe (Zeilen x Spalten x 3) -> Netz, C = Farbe je Punkt oder eine Farbe"""
    nz, n = X.shape[:2]; g = np.arange(nz * n).reshape(nz, n); f = np.stack([g[:-1, :-1], g[:-1, 1:], g[1:, 1:], g[1:, :-1]], -1).reshape(-1, 4); v = X.reshape(-1, 3); no = normalen(v, f); a, b = g[:, 0], g[:, -1]; q = no[a] + no[b]; q /= np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9); no[a] = q; no[b] = q
    if (no * (v - np.asarray(mitte))).sum() < 0: f = f[:, ::-1]; no = -no
    f = np.concatenate([f[:, [0, 1, 2]], f[:, [0, 2, 3]]]); C = np.broadcast_to(np.asarray(C, float), X.shape).reshape(-1, 3); return dict(v=v, f=f, uv=np.zeros((len(v), 2)), n=no, col=np.c_[C, np.full(len(v), ra * .5 + .5)])

def kappe(m, kc):
    """Schirmkappe, verkehrt herum: Schirm hinten, vorn der Verstellriemen mit Halbmond"""
    rf, top = kopfring(m, kc, .030, .075); az = np.linspace(0, 2 * np.pi, 241); nei = lambda X: np.concatenate([X[..., :2], X[..., 2:] + X[..., 1:2] * .20], -1); t = np.r_[0, .02, np.linspace(.06, .6, 19), np.linspace(.64, 1, 10)]; z0 = .046; zt = top + .010; ST = (.085, .012, .010); Z = []
    for q in t: w = q * np.pi / 2; r = (rf(az) + .0065 + .004 * np.sin(2 * w)) * max(np.cos(w), 0) ** .62; z = z0 + (zt - z0) * np.sin(w) ** 1.06; Z.append(np.stack([np.sin(az) * r, np.cos(az) * r, np.full_like(az, z)], 1))
    X = np.stack(Z); C = np.tile(ST, (len(t), len(az), 1)).astype(float); sp = np.abs(np.mod(az * 3 / np.pi + .5, 1) - .5); C *= (1 - .55 * np.exp(-(sp / .035) ** 2))[None, :, None]; C[:2] *= .7; X = X * (1 - .008 * np.exp(-(sp / .05) ** 2))[None, :, None]; a = mantel(nei(X), C, .85); aa = np.angle(np.exp(1j * np.tile(az, len(t)))); hz = np.repeat(X[:, 0, 2], len(az)); loch = (aa / .50) ** 2 + ((hz - z0) / .040) ** 2 < 1; a["f"] = a["f"][~loch[a["f"]].all(1)]; T = [a]; inn = mantel(nei(X[:19] * [.985, .985, 1] - [0, 0, .001]), np.array(ST) * .35, .9); inn["f"] = inn["f"][:, ::-1][~loch[inn["f"]].all(1)]; inn["n"] = -inn["n"]; T.append(inn)
    w = np.linspace(-.62, .62, 25); b = [np.stack([np.sin(w) * (rf(w) + d), np.cos(w) * (rf(w) + d), np.full_like(w, z)], 1) for d, z in ((.0050, z0), (.0075, z0 + .001), (.0075, z0 + .017), (.0050, z0 + .018))]; T.append(mantel(nei(np.stack(b)), (.02, .02, .021), .7)); k = np.linspace(-.50, .50, 31); zb = z0 + .040 * np.sqrt(np.clip(1 - (k / .50) ** 2, 0, 1)); wb = np.arcsin(np.clip((zb - z0) / (zt - z0), 0, 1) ** (1 / 1.06)); rb = (rf(k) + .0065 + .004 * np.sin(2 * wb)) * np.cos(wb) ** .62 + .0008; bg = np.stack([np.sin(k) * rb, np.cos(k) * rb, zb], 1); T.append(farbig(schlauch(nei(bg), kreis(.0026, 8), zu=False), np.array(ST) * .6, .85))
    ns, nt = 41, 9
    for u, c in ((0, ST), (.0026, (.030, .029, .028))):
        def fn(s, t_): a_ = (s - .5) * 2 * 1.02; r = rf(a_ + np.pi) + .004; l = .066 * np.sqrt(np.clip(1 - (np.abs(s - .5) * 2) ** 2.8, 0, 1)); q = t_ * l; return nei(np.stack([-np.sin(a_) * (r + .28 * q) , -(np.cos(a_) * r + q * .95), z0 + .004 - .010 * t_ - 9 * (np.sin(a_) * r) ** 2 * t_ - u], -1))
        g = gitter(ns, nt, fn); 
        if (g["n"][:, 2].mean() > 0) != (u == 0): g["f"] = g["f"][:, ::-1]; g["n"] = -g["n"]
        T.append(farbig(g, c, .8))
    T.append(farbig(T_.scheibe(A3(0, 0, zt - .002), A3(0, 0, 1), .0065, .005, 16), ST, .8)); st = A3(0, -(rf(np.pi) + .010), z0 + .045); return verein_c(*T), .062, .20

def strickmuetze(m, kc):
    rf, top = kopfring(m, kc, .000, .060); nr = 46; az = np.linspace(0, 2 * np.pi, nr * 4 + 1); rip = np.cos(az * nr); nei = lambda X: np.concatenate([X[..., :2], X[..., 2:] + X[..., 1:2] * .24], -1); C0 = A3(.215, .110, .018); z0 = .030; zt = top + .020; Z, C = [], []
    for q in np.linspace(0, 1, 16): w = q * np.pi / 2; r = (rf(az) + .0068 + .007 * np.sin(2 * w)) * max(np.cos(w), 0) ** .60 + .0013 * rip * (1 - q); z = z0 + (zt - z0) * np.sin(w) ** 1.02; Z.append(np.stack([np.sin(az) * r, np.cos(az) * r - .020 * q ** 2 * np.sin(2 * w), np.full_like(az, z) - .004 * q * np.cos(az)], 1)); C.append(C0[None] * (1 + .32 * rip[:, None] * (1 - .6 * q)))
    a = mantel(nei(np.stack(Z)), np.stack(C), .95); Z, C = [], []
    for d, z in ((.004, z0 - .004), (.0115, z0 - .003), (.0140, z0 + .008), (.0145, z0 + .028), (.0135, z0 + .046), (.0105, z0 + .052), (.0050, z0 + .051)): r = rf(az) + d + .0016 * rip; Z.append(np.stack([np.sin(az) * r, np.cos(az) * r, z + .0012 * np.sin(az * 3 + 1)], 1)); C.append(C0[None] * .86 * (1 + .40 * rip[:, None]))
    return verein_c(a, mantel(nei(np.stack(Z)), np.stack(C), .95, (0, 0, z0 + .02))), .040, .24

def tuch(m, kc):
    """Gefaltetes Kopftuch als breites Band, Knoten oben vorn"""
    rf, top = kopfring(m, kc, .020, .085, 94); az = np.linspace(0, 2 * np.pi, 121); C0 = A3(.52, .085, .010); nei = lambda X: np.concatenate([X[..., :2], X[..., 2:] + X[..., 1:2] * .46], -1); Z, C = [], []; vo = np.cos(az) * .5 + .5
    for q in np.linspace(0, 1, 15): h = (q - .5) * (.036 + .014 * vo); fa = np.cos(q * 6 * np.pi + .9 * np.sin(az * 2)); r = rf(az) * (1 - .20 * np.clip(h + .012, 0, 1)) + .0035 + .0045 * np.sin(np.pi * q) ** .5 + .0013 * fa; Z.append(np.stack([np.sin(az) * r, np.cos(az) * r, .036 + h + 0 * az], 1)); C.append(C0[None] * (1 + .22 * fa[:, None] - .10 * np.sin(az * 7 + q * 5)[:, None]))
    T = [mantel(nei(np.stack(Z)), np.stack(C), .82)]; r0 = rf(0.0); p = A3(0, r0 + .009, .036 + (r0 + .009) * .46 + .010); T.append(farbig(dict(gitter(18, 10, lambda s, t: p + np.stack([.0150 * np.sin(np.pi * t) * np.cos(2 * np.pi * s), .0105 * np.sin(np.pi * t) * np.sin(2 * np.pi * s), .0130 * np.cos(np.pi * t)], -1) * (1 + .10 * np.cos(6 * np.pi * s + 3 * t))[..., None], zu=True)), C0 * .85, .8))
    for sg in (-1, 1):
        def ohr(s, t, o=0.0): b = .017 * np.sin(np.pi * np.clip(t * .82 + .10, 0, 1)) ** .7; u = (s - .5) * 2; return p + np.stack([sg * (.008 + .044 * t) + .3 * b * u * 0, -.004 - .010 * t + .006 * u * u - o, .004 + .030 * t - .020 * t * t + b * u], -1)
        for o in (0, .0016): g = gitter(9, 11, lambda s, t: ohr(s, t, o)); s_ = (g["n"][:, 1].sum() > 0) == (o == 0); g = g if s_ else dict(g, f=g["f"][:, ::-1], n=-g["n"]); T.append(farbig(g, C0 * (1 if o == 0 else .7), .82))
    return verein_c(*T), .0, .46


# ================================================================ Haare: Dutt, Bart
def linie_frei(p):
    """Haaransatz ohne Tuch und Muetze: hinter dem Ohr und im Nacken tiefer als haarlinie()"""
    x, y, z = p[..., 0], p[..., 1], p[..., 2]; c = np.stack([x, y + .088, z - .012], -1); az = np.abs(np.arctan2(c[..., 0], c[..., 1])); el = np.arctan2(c[..., 2], np.hypot(c[..., 0], c[..., 1])); return el - np.interp(az, [0, .35, .75, 1.0, 1.22, 1.40, 1.56, 1.76, 1.90, 2.1, 2.45, np.pi], [.58, .55, .44, .30, .04, -.16, .02, .05, -.18, -.72, -1.12, -1.20])
def dutt(m, frei=False):
    """Straff nach hinten oben gekaemmt, Knoten, Flaum am Ansatz"""
    rg = np.random.default_rng(21); e, c, ctr, hl, wurzeln, auf = HA._kopfhaut(m, linie_frei if frei else haarlinie, ["head", "neck_01"], .3 if frei else .5); mehr = 1.45 if frei else 1; W = wolke(m.V[:m.nb], m.bf); H, lage = [], []; mitte = c + A3(0, -.098, .078); bo, bn = auf(mitte[None]); bo = bo[0] + bn[0] * .006; bn = bn[0]
    def ziel(p, s): t = bo - p; d = np.linalg.norm(t, axis=1, keepdims=True); return HA.EINS(t + bn * np.clip(.03 - d, 0, .03) * .8)
    for n, wo, ab, br, sp, l, st in ((420, (hl > .015) * 1., .0014, .016, [.6, .3, .1, 0, 0, 0, 0, 0], .1, .10), (420, (hl > .03) * 1., .0030, .012, [.1, .3, .35, .25, 0, 0, 0, 0], .5, .15), (260, (hl > .02) * 1., .0044, .009, [0, 0, .2, .3, .3, .2, 0, 0], .9, .2), (330, np.exp(-((hl - .022) / .022) ** 2), .0014, .0075, [0, 0, .1, .3, .35, .25, 0, 0], .7, .12)):
        n = int(n * mehr); a, b = wurzeln(n, wo, rg); L_ = np.linalg.norm(a - bo, axis=1) * 1.18 + .006; g, nn = HA.wachse(a, b, ziel, L_, W, 11, ab + rg.uniform(0, .0016, n), .30, lambda p: np.ones(len(p)), start=st); H.append(HA.karten(g, nn, rg.normal(br, .002, n).clip(.004, .022), rg, sp)); lage.append(l)
    n = int(150 * mehr ** 2); a, b = wurzeln(n, np.exp(-((hl - .002) / .014) ** 2) * (.3 + (ctr[:, 1] > c[1])), rg); g, nn = HA.wachse(a, b, ziel, rg.uniform(.012, .034, n), W, 6, .0010 + rg.uniform(0, .003, n), .16, None, start=.35); H.append(HA.karten(g, nn, rg.uniform(.003, .006, n), rg, [0, 0, 0, 0, .1, .3, .4, .2])); lage.append(.8)      # Flaum
    # Knoten: Straehnen als Windungen um die Achse bn
    o = bo + bn * .026; e1 = HA.EINS(np.cross(bn, A3(1, 0, 0))[None])[0]; e2 = np.cross(bn, e1); n = 170; ph = rg.uniform(0, 2 * np.pi, n); la = np.arcsin(rg.uniform(-.75, 1, n)); q = np.linspace(0, 1, 11)[None]; wi = ph[:, None] + q * rg.uniform(1.3, 2.3, n)[:, None]; lt = np.clip(la[:, None] + (q - .5) * rg.normal(.25, .35, n)[:, None], -1.2, 1.45); R_ = (.0350 + .0035 * np.sin(wi * 2 + lt * 3) + rg.uniform(-.004, .003, n)[:, None]) * (1 - .10 * np.sin(np.clip(lt, 0, 2)))
    N_ = (np.cos(lt) * np.cos(wi))[..., None] * e1 + (np.cos(lt) * np.sin(wi))[..., None] * e2 + np.sin(lt)[..., None] * bn; G = o + N_ * R_[..., None]; H.append(HA.karten(G, N_, rg.normal(.013, .002, n), rg, [.25, .35, .25, .15, 0, 0, 0, 0])); lage.append(.8); wi2 = wi[:46] + 1; G2 = o + N_[:46] * (R_[:46, :, None] + .003 + .010 * q[..., None] ** 3); H.append(HA.karten(G2, N_[:46], rg.uniform(.004, .008, 46), rg, [0, 0, 0, 0, .1, .3, .4, .2])); lage.append(1.)
    r = HA._netze(H, lage, len(m.order), m.bi["head"]); r["mat"] = "haar"; return r

def bart(m, art, D, MO):
    """Schnauzer oder Vollbart aus kurzen Haarkarten, folgt den Gesichtsausdruecken"""
    rg = np.random.default_rng(8); e, c, ctr, _, wurzeln, auf = HA._kopfhaut(m, lambda p: p[..., 0] * 0, ["head"], .3); V = m.V[:m.nb]; W = wolke(V, m.bf); p = ctr - e; x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]; H, lage = [], []; vorn = glatt(-.012, .004, y)
    schnauz = np.exp(-((z + .0600 + .10 * np.clip(x - .012, 0, 1)) / .0052) ** 2) * glatt(.034, .026, x) * vorn; mund = np.exp(-((x / .027) ** 4 + ((z + .0755) / .0098) ** 4)); voll = glatt(-.066, -.082, z + .10 * np.clip(.055 - x, 0, .02)) * glatt(-.088, -.062, y) * glatt(-.142, -.128, z) + .9 * glatt(.052, .060, x) * glatt(-.028, -.048, z) * glatt(-.086, -.066, y) * glatt(-.05, -.035, -np.abs(y + .035)); voll = np.clip(voll, 0, 1) * (1 - np.clip(mund * 1.5, 0, 1))
    zs = lambda p_, s: HA.EINS(np.stack([np.clip((p_[:, 0] - e[0]) / .013, -1, 1) * .66, .10 + 0 * p_[:, 0], -.75 + 0 * p_[:, 0]], 1)); zv = lambda p_, s: HA.EINS(np.stack([(p_[:, 0] - e[0]) * -2.0, .22 * glatt(-.02, .02, p_[:, 1] - e[1]) - .12, -1 + 0 * p_[:, 0]], 1))
    def lage_(n, wo, zl, L_, ab, br, sp, l, st=.30): a, b = wurzeln(n, wo, rg); g, nn = HA.wachse(a, b, zl, L_ * rg.uniform(.50, 1.35, n), W, 5, np.full(n, ab), .20, None, start=st); H.append(HA.karten(g, nn, rg.uniform(br * .7, br * 1.3, n), rg, sp)); lage.append(l)
    lage_(520, schnauz, zs, .015 if art == "schnauzer" else .012, .0012, .0030, [.2, .3, .3, .2, 0, 0, 0, 0], .3); lage_(300, schnauz, zs, .017 if art == "schnauzer" else .013, .0030, .0026, [0, 0, .2, .35, .3, .15, 0, 0], .8)
    if art == "vollbart": lage_(1500, (voll > .15) * voll, zv, .014, .0010, .0036, [.2, .3, .3, .2, 0, 0, 0, 0], .2); lage_(950, (voll > .3) * voll, zv, .020, .0036, .0030, [0, 0, .25, .35, .3, .1, 0, 0], .7, .45); lage_(240, (voll > .05) * np.clip(1.2 - voll, .1, 1), zv, .009, .0008, .0035, [0, 0, 0, 0, .3, .4, .3, 0], .5, .2)
    r = HA._netze(H, lage, len(m.order), m.bi["head"]); r["mat"] = "haar"; d, k = cKDTree(V).query(r["v"], k=6); g = 1 / (d + .002); g /= g.sum(1, keepdims=True); r["mo"] = {q: r["v"] + (m.dwelt(D[q][k]) * g[..., None]).sum(1) for q in MO}; return r

def lesebrille(m, e, kc):
    rf, _ = kopfring(m, kc, .0, .03, 97); T = []; yv = lambda x: e[1] + .0262 - 5.0 * np.asarray(x) ** 2; gl = []; w = np.linspace(0, 2 * np.pi, 40, endpoint=False); se = lambda v, p_: np.sign(v) * np.abs(v) ** p_; F_ = (.018, .012, .008)
    for sg in (-1, 1):
        x = sg * .0325 + .0255 * se(np.cos(w), .72); z = e[2] - .0045 + .0185 * se(np.sin(w), .72); T.append(farbig(schlauch(np.stack([x, yv(x), z], 1), kreis(.0017, 8)), F_, .22)); n = len(w); v = np.r_[[[sg * .0325, yv(sg * .0325) + .0005, e[2] - .0045]], np.stack([x, yv(x), z], 1)]; f = np.array([(0, 1 + i, 1 + (i + 1) % n) for i in range(n)]); no = np.tile([0, 1., 0], (n + 1, 1)); f = f if np.cross(v[1] - v[0], v[2] - v[0])[1] > 0 else f[:, ::-1]; gl.append(dict(v=v, f=f, uv=np.zeros((n + 1, 2)), n=no))
        xo = sg * (rf(1.45) + .003); P_ = np.array([[sg * .0575, float(yv(.0575)), e[2] + .004], [sg * .0640, float(yv(.0575)) - .008, e[2] + .005], [xo * .985, e[1] - .055, e[2] + .004], [xo, e[1] - .090, e[2] - .002], [xo * .995, e[1] - .112, e[2] - .022]]); from scipy.interpolate import CubicSpline
        T.append(farbig(schlauch(CubicSpline(np.arange(5), P_)(np.linspace(0, 4, 30)), kreis(.0014, 6, .0024), zu=False, kappen=True), F_, .25))
    x = np.linspace(-.0085, .0085, 9); T.append(farbig(schlauch(np.stack([x, yv(x) + .001, e[2] + .003 + .0035 * np.cos(x / .0085 * np.pi / 2)], 1), kreis(.0016, 6), zu=False), F_, .22)); return verein_c(*T), verein_c(*[farbig(q, (1, 1, 1), .05) for q in gl])


# ================================================================ Zusammenbau
def bau(w):
    A = AUSSTATTUNG[w]; os.makedirs(TEX, exist_ok=True); m = Mensch(B.SPEC[w]); gew = koerpergewichte(m); V, W, NV = m.V[:m.nb], m.W[:m.nb], normalen(m.V[:m.nb], np.array(m.bf)); p0 = Pose(m); ruhe_normalen(m, p0); p1 = sitzpose(m, basis(w)); s = Szene(m); nz = m.bones["neck_01"]["head"][2]; e = (m.joints["joint-l-eye"] + m.joints["joint-r-eye"]) / 2; kc = e + [0, -.088, .012]; MO = list(MORPHS)
    dienst = A.get("dienst", False); B.haarlinie = linie_frei if dienst and basis(w) == "nylon" else haarlinie; bj = (hemd_d if dienst else jacke_w)(m, w, gew, A); bh = (hose_d if dienst else hose_w)(m, w, gew, A); print(w, "Kleidung bemalt")
    def kleid(bl, name, wulst, wind):
        d = p1.unskin(bl.v1, bl.W); mm = [dict(v=bl.v0, f=bl.f, uvc=bl.uvc, W=bl.W, mat=name, col=wind(bl.v0), mo=dict(sitz=d))]; q, x1 = saumwulst(bl, *wulst); T = cKDTree(bl.v0); i = T.query(q["v"])[1]; ww = bl.W[i]; q.update(W=ww, mat=name, col=wind(q["v"]), mo=dict(sitz=p1.unskin(x1, ww))); q.pop("n"); mm.append(q); s.netz(name, mm, ["sitz"])
    P = bj.P; ring = lambda a, b: np.r_[a, b[::-1]]; wj = lambda v: np.stack([0 * v[:, 0], 0 * v[:, 0], 0 * v[:, 0], 1 + 0 * v[:, 0]], 1)
    kleid(bj, "jacke", ([(np.r_[P["vl"][0][::-1], P["hl"][0], P["hr"][0][::-1], P["vr"][0]], False), (P["al"][-1], True), (P["ar"][-1], True), (P["kr"][-1], False)], .0026), wj); P = bh.P
    kleid(bh, "hose", ([(ring(P["v" + q][0], P["h" + q][0]), True) for q in "lr"], .0022), wj)
    b = farbig(bib(m, .0045, huelle(m, .004)), A["hemd"], .9); b["mat"] = "teile"; so = [f for f in m.bf if (V[f][:, 2] > .035).all() and (V[f][:, 2] < .22).all() and (np.abs(V[f][:, 0]) > .05).all()]; u = np.unique(so); mp = -np.ones(m.nb, int); mp[u] = np.arange(len(u)); sk = farbig(dict(v=V[u] + NV[u] * .0025, f=mp[np.array(so)], uv=np.zeros((len(u), 2)), n=NV[u]), (.012, .012, .013), .9); sk["W"] = vier(W[u]); sk["mat"] = "teile"; aus = [b, sk]
    if w == "crew_toni": tuch_, riem = schuerze(m, bj, bh, w); s.netz("schuerze", tuch_); aus += riem
    if w == "crew_olaf":                                  # Stifte in der Brusttasche
        g = bj.P["vl"].ravel()
        for k, (du, c, ra) in enumerate(((-.018, (.30, .02, .015), .3), (-.004, (.012, .030, .12), .3), (.012, (.45, .30, .02), .6))):
            j = g[np.argmin(np.hypot(bj.UV[g][:, 0] - bj.cx - du, bj.UV[g][:, 1] - bj.cy + .012))]; n_ = bj.hn(bj.X0)[j]; q = bj.X0[j] + n_ * .0055; a = farbig(schlauch(np.array([q - [0, 0, .01], q + [0, 0, .030], q + [0, .001, .034]]), kreis(.0036, 8), zu=False, kappen=True), c, ra); a["W"] = np.repeat(bj.W[cKDTree(bj.v0).query(q)[1]][None], len(a["v"]), 0); a["mat"] = "teile"; aus.append(a)
    s.netz("ausruestung", aus)
    # Kopf und Haende; Hautbild je Person
    hk = W[:, m.bi["head"]] + W[:, m.bi["neck_01"]]; kf = [i for i, f in enumerate(m.bf) if (V[f][:, 2] > nz - .055).all() and (np.abs(V[f][:, 0]) < .115).all() and (hk[f] > .12).any()]; hs = A["hand"] != "nackt"; hf = handflaechen(m); al = kf + hf; ii = kf if hs else al
    mw = "female" if basis(w) == "nylon" else "male"; sys_ = B.SYS; ers = f"{FG.CA}/sys_{w}"; q = f"{ers}/skins/young_caucasian_{mw}/young_lightskinned_{mw}_diffuse.png"; os.makedirs(os.path.dirname(q), exist_ok=True)
    if not os.path.exists(q): os.symlink(sorted(glob.glob(f"{sys_}/skins/{A['haut']}/*diffuse*.png"))[0], q)
    B.SYS = ers; ziel = hautbilder(m, w, [m.bf[i] for i in al], [m.bft[i] for i in al]); B.SYS = sys_
    if not dienst: schmutz(m, w, ziel, V, e, A)
    F = np.array([m.bf[i] for i in ii]); FT = np.array([m.bft[i] for i in ii]); u = np.unique(F); mp = -np.ones(m.nb, int); mp[u] = np.arange(len(u)); D = {k: m.gesicht(MORPHS[k]) for k in MO}
    teile = [dict(v=V[u], f=mp[F], uvc=ziel[FT], W=vier(W[u]), mat="haut", mo={k: V[u] + m.dwelt(D[k][u]) for k in MO})]; kw = np.zeros((1, len(m.order))); kw[0, m.bi["head"]] = 1
    def anhang(a, mat, mo=None, **x): a = dict(a, W=np.repeat(kw, len(a["v"]), 0), mat=mat, **x); a["mo"] = mo or {}; teile.append(a)
    for j in ("joint-l-eye", "joint-r-eye"): anhang(auge(m.joints[j] + [0, .0004, 0]), "auge")
    br = brauen(m, w); TV = cKDTree(V); dd, i4 = TV.query(br["v"], k=4); qq = 1 / (dd + 1e-3); qq /= qq.sum(1, keepdims=True); anhang(br, "brauen", {k: br["v"] + (m.dwelt(D[k][i4]) * qq[..., None]).sum(1) for k in MO})
    vf = lambda L_: np.array([f if len(f) == 4 else f + f[-1:] for f in L_]); lp = m.proxy(SYS + "/eyelashes/eyelashes01/eyelashes01.mhclo"); anhang(dict(v=lp["v"], f=vf(lp["f"]), uvc=lp["vt"][vf(lp["ft"])]), "wimpern", {k: lp["v"] + m.dwelt(lp["fit"](D[k])) for k in MO})
    tp = m.proxy(SYS + "/teeth/teeth_base/teeth_base.mhclo"); zf, zv, zi = dezimiere(tp, .16); zd = {k: m.dwelt(tp["fit"](D[k]))[zi] for k in MO}; anhang(dict(v=zv, f=zf[0], uvc=zf[1]), "zaehne", {k: zv + zd[k] for k in MO}); s.netz("koerper", teile, MO)
    if hs:
        s.netz("handschuhe", [handschuhe(m, ziel, w)]); p = f"{TEX}/{w}_handschuhe_"; a = np.asarray(Image.open(p + "a.jpg").convert("RGB"), np.float32) / 255; l = a.mean(2, keepdims=True); l = l / l.mean()
        c = np.array([.17, .20, .27]) if A["hand"] == "nitril" else np.array([.56, .43, .27]); r = rausch(l.shape[:2], 60, 5, 4); k = glatt(.7, 1.6, r)[..., None] * (.35 if A["hand"] == "nitril" else .72); bild(p + "a.jpg", c * (.75 + .25 * l) * (1 - k) * (1 + .05 * r[..., None]))
        if A["hand"] == "nitril": o = np.asarray(Image.open(p + "m.png"), np.float32) / 255; o[..., 2] = .36; bild(p + "m.png", o)
    s.netz("schuhe", schuhe(m, w)); p = f"{TEX}/{w}_schuhe_a.jpg"; a = np.asarray(Image.open(p).convert("RGB"), np.float32) / 255; bild(p, a * np.array(A["schuh"]) * (1 - .30 * glatt(.6, 1.7, rausch(a.shape[:2], 70, 6, 4)))[..., None])
    auf_kopf = lambda a, mat: dict(a, v=a["v"] + kc, W=np.repeat(kw, len(a["v"]), 0), mat=mat)
    def unter(a, z, nei): f = np.asarray(a["f"]); r = a["v"] - kc; a["f"] = f[(r[:, 2] - r[:, 1] * nei)[f].max(1) < z]; a["mat"] = "haar"; return a
    if dienst: h = None; s.netz("haar_offen", [dutt(m, True) if basis(w) == "nylon" else dict(haar_fahrer(m), mat="haar")])
    elif w == "crew_jessi": h, _, _ = tuch(m, kc); s.netz("haar_offen", [dutt(m)])
    else: h, z, nei = (kappe if w == "crew_toni" else strickmuetze)(m, kc); s.netz("haar_offen", [unter(haar_fahrer(m), z, nei)]); s.netz("bart", [bart(m, "schnauzer" if w == "crew_toni" else "vollbart", D, MO)], MO)
    if h is not None: s.netz("muetze", [auf_kopf(h, "teile")])
    if w == "crew_olaf": a, g = lesebrille(m, e, kc); s.netz("lesebrille", [dict(a, W=np.repeat(kw, len(a["v"]), 0), mat="teile"), dict(g, W=np.repeat(kw, len(g["v"]), 0), mat="glas")])
    s.export(f"{ZIEL}/{w}.glb"); json.dump(dict(basis=basis(w), hoehe=B.SPEC[w]["height"], sohle=.027, kopf=[float(x) for x in kc], auge=[float(x) for x in e], sitz_becken=float((m.bones["thigh_l"]["head"][2] - m.bones["pelvis"]["head"][2]))), open(f"{ZIEL}/{w}.json", "w")); print(w, "fertig")

def schmutz(m, w, ziel, V, e, A):
    """Oel an blossen Haenden, ein Wischer auf der Wange"""
    p = f"{TEX}/{w}_haut_a.jpg"; a = np.asarray(Image.open(p).convert("RGB"), np.float32) / 255; R = a.shape[0]; y, x = np.mgrid[0:R, 0:R]; k = np.zeros((R, R), np.float32)
    if A["hand"] == "nackt": k += (x > 1098) * np.clip(glatt(.4, 1.7, rausch((R, R), 36, 3, 4)) * .55 + glatt(.9, 1.8, rausch((R, R), 9, 5, 2)) * .35, 0, .7)
    ip = np.argmin(np.linalg.norm(V - (e + A3(.047 if w != "crew_jessi" else -.050, -.010, -.050)), axis=1)); t = [ft[f.index(ip)] for f, ft in zip([list(f) for f in m.bf], [list(f) for f in m.bft]) if ip in f][0]; cx, cy = ziel[t] * [R, -R] + [0, R]; q = .5; u, v = (x - cx) * np.cos(q) + (y - cy) * np.sin(q), -(x - cx) * np.sin(q) + (y - cy) * np.cos(q); g = np.exp(-(u / 62) ** 2 - (v / 17) ** 2) * np.clip(.55 + .45 * cv2.GaussianBlur(rausch((R, R), 4, 8), (0, 0), 2.0) * 1.6, 0, 1); k = np.clip(k + .62 * g * (w != "crew_olaf"), 0, .8)[..., None]; bild(p, a * (1 - k) + np.array([.075, .062, .052]) * k, 94)
