"""Zweiter Teil der Effekte: Turbo, Triebwerk, Kupplungsknall, Defekte, Schleifen am Boden, Polizei, Hupen, Orte.
Gleiche Bausteine wie synth_audio_sfx.py (von dort geladen), alles selbst berechnet."""
from synth_audio_sfx import *

def pha(f): return np.cumsum(f) / SR
def lpha(f): ph = np.cumsum(f) / SR; return ph * (max(1, round(ph[-1])) / ph[-1])            # Phase, die ueber die Schleifennaht passt
def band(n, rng, lo, hi, o=1): return but(rng.standard_normal(n), (lo, hi), "band", o)
def huell(t, sec, an=.005, aus=.05): return np.minimum(1, t / an) * np.clip((sec - t) / aus, 0, 1)
def wrap(y, g, p):
    n = len(y); p = int(p) % n; e = p + len(g)
    if e <= n: y[p:e] += g
    else: y[p:] += g[:n - p]; y[:e - n] += g[n - p:]

# ------------------------------------------------------------------------------------------------ Motor-Extras
@snd("turbo_pfeifen", loop=True, lu=-20)
def _(i):   # Bezug = voller Ladedruck: Schaufelton 5,4 kHz mit Wellenunwucht
    r = R("tp"); s = 2.4; t = tt(s); ph = lpha(5400 * lmod(s, r, 6, .0016)); w = lpha(675 * lmod(s, r, 6, .0016)); y = np.sin(2 * np.pi * ph) * (1 + .30 * np.sin(2 * np.pi * w)) + .30 * np.sin(2 * np.pi * lpha(8100 * lmod(s, r, 5, .0016))) + .22 * np.sin(2 * np.pi * lpha(3380 * lmod(s, r, 5, .002)))
    return y * lmod(s, r, 9, .06) + .45 * lnoise(s, r, lambda f: hp(f, 2400, 1) * lp(f, 9000, 1) * bell(f, 5400, 6, 1.6)) * lmod(s, r, 14, .10)
@snd("turbo_abblasen", 4, lu=-16)
def _(i):
    """0, 1: Ventil auf, langes Pschhh. 2, 3: Luft schlaegt durch den Verdichter zurueck (stu-tu-tu-tu)"""
    r = R("ta", i); s = (.62, .78, .74, .95)[i]; t = tt(s); n = len(t); x = r.standard_normal(n)
    if i < 2:
        y = svf(x, 5200 * np.exp(-t / (.30 + .1 * i)) + 1100, .9, "bp") * huell(t, s, .004, .1) * ex(t, .17 + .05 * i); y = nz(y) + .35 * nz(but(x, 5200, "high", 1) * ex(t, .10)); y += .22 * np.sin(2 * np.pi * pha(3900 * np.exp(-t / .5))) * ex(t, .11) * nz(y).std(); add(y, thump(.12, 210, 90, .02), 0., 1.2); return y
    y = np.zeros(n); p = .0; d = .030 + .006 * (i - 2); a = 1.
    while p < s - .1:
        L = int(min(d * .85, .05) * SR); q = np.arange(L) / SR; g = band(L, r, 700, 5200) * np.minimum(1, q / .0015) * ex(q, d * .30); add(y, nz(g), p, a); add(y, thump(.03, 420, 240, .006), p, a * 1.1); p += d; d *= 1.085; a *= .885
    return y + .16 * nz(band(n, r, 1500, 8000) * ex(t, .2))
@snd("duese_start", 1, lu=-17)
def _(i):
    """Zuendfunken, der Brenner faengt mit einem Wumms"""
    r = R("dst"); s = 1.6; y = Z(s); t = tt(s)
    for k in range(9): add(y, hit([(3100, .006, 1), (5200, .006, .9), (8200, .004, .6)], .05, r, 7, .5), .02 + k * .052, .35)
    add(y, thump(.6, 95, 32, .15, .07), .50, 2.4); add(y, burst(.5, .10, r, 120, 4200, .02), .49, 1.0); g = np.clip((t - .5) / .25, 0, 1) * np.clip((s - t) / .45, 0, 1); add(y, nz(svf(r.standard_normal(len(t)), 300 + 1900 * g, .8, "lp")) * g, 0., .26); return np.tanh(y * 1.2)
@snd("duese_loop", loop=True, lu=-14)
def _(i):
    """Kleines Strahltriebwerk bei voller Drehzahl: Schaufeltoene oben, Strahl als breites Fauchen, darunter Druckschwankungen"""
    r = R("dl"); s = 4.; n = int(s * SR); j = lnoise(s, r, lambda f: hp(f, 90, 1) * lp(f, 2300, 1) * bell(f, 480, 5, .6)) * np.clip(lmod(s, r, 22, .16), .2, 2); low = lnoise(s, r, lambda f: hp(f, 34, 2) * lp(f, 120, 1)) * lmod(s, r, 7, .25); hi = lnoise(s, r, lambda f: hp(f, 2600, 1) * lp(f, 10500, 1)) * lmod(s, r, 30, .12)
    v = lambda sd: lmod(s, R("dl", sd), 4, .0011); w = np.sin(2 * np.pi * lpha(3150 * v(1))) + .75 * np.sin(2 * np.pi * lpha(4720 * v(1))) + .55 * np.sin(2 * np.pi * lpha(7870 * v(1))) + .35 * np.sin(2 * np.pi * lpha(6290 * v(2))); w *= 1 + .25 * np.sin(2 * np.pi * lpha(1575 * v(1)))
    cr = grains(n, 45, r, lambda q: burst(.01, .0015, q, 600, 6000), lambda q: q.pareto(2.2)); return np.tanh((j + .55 * low + .34 * hi + .62 * w + .22 * nz(cr)) * .5)
@snd("nitro_ende", 2, lu=-20)
def _(i): r = R("ne", i); s = .5; t = tt(s); y = nz(svf(r.standard_normal(len(t)), 7000 * np.exp(-t / .12) + 900, 1., "bp")) * ex(t, .07) * huell(t, s, .002, .1); add(y, hit([(1600, .02, 1), (2900, .02, .9), (4700, .015, .6)], .12, r, 4), .0, 1.1); return y
@snd("sprung_zisch", 2, lu=-14)
def _(i):
    """Huepf-Zylinder: Ventil knallt auf, Pressluft faucht, Kolbenstange schlaegt am Anschlag an"""
    r = R("sz", i); s = .95; t = tt(s); y = Z(s); add(y, hit([(820, .03, 1), (1750, .035, 1), (3200, .03, .7)], .2, r, 3), 0., .9); a = nz(svf(r.standard_normal(len(t)), 900 + 5200 * np.exp(-t / .13), .8, "bp")) * ex(t, .16) * huell(t, s, .004, .2); add(y, a, .004, .8); add(y, thump(.3, 150, 46, .06, .03), .01, 2.); add(y, hit(frame(r, .9), .5, r, 1.6), .075, .7); add(y, thump(.2, 200, 80, .03), .075, 1.); return np.tanh(y * 1.3)
@snd("geblaese", loop=True, lu=-22)
def _(i):   # Kuehlgeblaese (Star, Habicht, SR50) bei 6000/min: 14 Schaufeln -> 1400 Hz
    r = R("geb"); s = 2.; t = tt(s); a = lnoise(s, r, lambda f: hp(f, 260, 1) * lp(f, 2600, 1) * bell(f, 900, 4, .8)) * lmod(s, r, 18, .10); y = sum(g * np.sin(2 * np.pi * f * t + p) for f, g, p in ((1400, 1., 0), (2800, .4, 1), (700, .25, 2), (100, .3, 1), (200, .25, .5))); return .6 * a + .8 * y * (1 + .25 * np.sin(2 * np.pi * 100 * t))
@snd("primaer_gerade", loop=True, lu=-20)
def _(i):   # geradverzahnter Primaertrieb bei 6000/min: 20 Zaehne -> 2000 Hz, Korb 20/65
    s = 1.3; t = tt(s); r = R("pg"); y = sum(g * np.sin(2 * np.pi * 2000 * h * t + p) for h, g, p in ((1, 1., 0), (2, .55, 1), (3, .28, 2), (.5, .3, .4))); return y * (1 + .35 * np.sin(2 * np.pi * 400 / 13 * t) + .30 * np.sin(2 * np.pi * 100 * t)) + .35 * lnoise(s, r, lambda f: hp(f, 1200, 1) * lp(f, 5000, 1) * bell(f, 2000, 6, 1.2))

# ------------------------------------------------------------------------------------------------ Antrieb
@snd("kupplung_knall", 3, lu=-14)
def _(i):
    """Kupplung schnalzt: Schlag im Getriebe, Kette reisst stramm, Schwinge und Rahmen dröhnen kurz"""
    r = R("kk", i); y = Z(.55); add(y, thump(.3, 165, 58, .045, .015), 0., 2.); add(y, hit([(390, .035, 1), (760, .045, 1), (1380, .04, .8), (2350, .03, .5)], .3, r, 1.7), 0., .9)
    for k in range(5): add(y, hit([(1900 * q, .012, .6), (2950 * q, .018, 1), (4300 * q, .016, .8), (6300 * q, .01, .5)], .12, r, 5), .012 + .017 * k + r.uniform(0, .008), .42 * .72 ** k) if (q := r.uniform(.94, 1.06)) else 0
    add(y, hit(frame(r, 1.15), .4, r, 1.2), .015, .45); add(y, burst(.08, .012, r, 200, 3200), 0., .6); return np.tanh(y * 1.5)
@snd("reifen_chirp", 3, lu=-15)
def _(i):
    """kurzes Aufquietschen beim Kupplungsstart: Ton faellt, dahinter Reiben"""
    r = R("rc", i); s = (.24, .32, .42)[i]; t = tt(s); n = len(t); fm = np.interp(t, np.linspace(0, s, 24), r.standard_normal(24)) * .018; y = np.zeros(n)
    for f0, g in ((905, 1.), (1240, .5), (1690, .25)): ph = pha(f0 * (1.05 - .17 * t / s) * (1 + fm)); y += g * sum(np.sin(2 * np.pi * h * ph + h) / h ** 1.05 for h in range(1, 9))
    y = np.tanh(nz(y) * 1.4) + .5 * nz(band(n, r, 700, 5200)); return y * huell(t, s, .012, s * .55) * (1 + .35 * np.interp(t, np.linspace(0, s, 40), r.standard_normal(40)))
@snd("getriebe_kratzt", 3, lu=-16)
def _(i):
    """Gang ohne Kupplung: Klauen rattern ueber die Zahnraeder, dann rastet es"""
    r = R("gk", i); s = .62; y = Z(s); x = Z(s); p = .004; d = .0072
    while p < .36: x[int(p * SR)] += r.uniform(.5, 1.3); p += d * r.uniform(.8, 1.25); d *= 1.012
    m = [(640, .012, .8), (1180, .014, 1.), (1930, .014, 1.), (2750, .012, .9), (4100, .009, .6), (6000, .006, .3)]; q = modal(x, m).astype(float); add(y, nz(q), 0., .8); add(y, nz(band(int(.36 * SR), r, 900, 5200)) * np.hanning(int(.36 * SR)), 0., .28); add(y, hit([(520, .03, 1), (1150, .035, 1), (2050, .03, .8), (3300, .02, .5)], .25, r, 2), .37, 2.6); add(y, thump(.12, 210, 95, .02), .37, 2.2); return np.tanh(y * .9)
@snd("kupplung_hebel", 2, lu=-27)
def _(i): r = R("kh", i); y = Z(.16); add(y, hit([(1450, .010, 1), (2700, .010, .8), (4300, .007, .5)], .1, r, 4), 0., .8); add(y, nz(band(int(.06 * SR), r, 1800, 6000)) * np.hanning(int(.06 * SR)), .005, .10); add(y, hit([(980, .012, 1), (2100, .010, .7)], .1, r, 3), .055, .5); return y
@snd("kette_riss", 1, lu=-13)
def _(i):
    r = R("kr"); s = 1.7; y = Z(s); add(y, hit([(1700, .05, 1), (2900, .06, 1), (4700, .05, .8), (7300, .03, .5)], .4, r, 6), 0., 1.4); add(y, burst(.1, .010, r, 300, 9000), 0., 1.2); add(y, thump(.2, 230, 80, .03), 0., 1.6); p = .035; d = .021
    while p < 1.35: q = r.uniform(.9, 1.12); add(y, hit([(1500 * q, .015, .6), (2650 * q, .02, 1), (4200 * q, .018, .8), (6100 * q, .012, .5)], .16, r, 4), p, r.uniform(.25, .8) * np.exp(-p * 1.3)); p += d * r.uniform(.5, 1.6); d *= 1.05
    add(y, hit(frame(r, 1.3), .5, r, 1.4), .11, .7); return np.tanh(y * 1.3)
@snd("kette_rasselt", loop=True, lu=-19)
def _(i):   # lange Kette schlaegt auf die Schwinge. Bezug 10 m/s
    r = R("krl"); s = 3.; n = int(s * SR); y = np.zeros(n); k = int(23 * s)
    for j in range(k):
        q = r.uniform(.92, 1.08); a = np.exp(r.normal(0, .55)); wrap(y, hit([(430 * q, .02, .7), (980 * q, .022, .9), (2050 * q, .02, 1), (3350 * q, .018, .9), (5200 * q, .012, .5)], .10, r, 3) * a, (j + r.normal(0, .22)) * n / k)
        for _k in range(r.integers(1, 4)): q = r.uniform(.9, 1.1); wrap(y, hit([(2700 * q, .012, 1), (4400 * q, .012, .8), (6500 * q, .008, .4)], .05, r, 5) * a * r.uniform(.15, .45), (j + r.uniform(.1, .7)) * n / k)
    return y
@snd("kette_sprung", 3, lu=-16)
def _(i): r = R("ks", i); y = Z(.32); add(y, hit([(560, .025, .9), (1320, .03, 1), (2500, .03, 1), (4000, .02, .7)], .25, r, 3.5), 0., 1.2); add(y, thump(.14, 240, 95, .022), 0., 1.7); add(y, hit([(1450, .02, 1), (2900, .02, .9), (4700, .015, .5)], .15, r, 4), .045 + r.uniform(0, .02), .6); return np.tanh(y * 1.4)
@snd("kolben_klemmt", 1, lu=-14)
def _(i):
    """Kolben frisst sich fest: Kreischen, das mit der Drehzahl abstuerzt, dann der Schlag"""
    r = R("kkl"); s = .95; t = tt(s); n = len(t); u = np.clip(t / .55, 0, 1); f = 1500 * (1 - .62 * u ** 1.6) * (1 + .02 * np.interp(t, np.linspace(0, s, 60), r.standard_normal(60))); ph = pha(f); y = sum(np.sin(2 * np.pi * h * ph + h * .6) / h ** .8 for h in range(1, 9)); puls = np.clip(np.sin(2 * np.pi * pha(95 * (1 - .85 * u))) + .5, 0, 1.5)
    y = np.tanh(nz(y)) * puls * (t < .57) * np.minimum(1, t / .02) + .5 * nz(band(n, r, 900, 6500)) * puls * (t < .57); add(y, thump(.3, 150, 48, .06, .02), .56, 2.4); add(y, hit(frame(r, 1.1), .35, r, 1.8), .56, 1.1); return np.tanh(y * 1.1)
@snd("kolben_fresser", 1, lu=-12)
def _(i):
    r = R("kf"); y = Z(1.5); p = 0.
    for k in range(9): add(y, hit([(380, .03, 1), (860, .04, 1), (1640, .04, .8), (2900, .03, .6)], .2, r, 2.4), p, r.uniform(.5, .9)); p += .038 * 1.06 ** k
    add(y, thump(.6, 140, 38, .12, .03), p, 3.); add(y, burst(.3, .04, r, 150, 7000), p, 1.8); add(y, hit(frame(r, .8), 1., r, 2.), p, 1.5)
    for k in range(9): add(y, hit([(1900, .04, 1), (3300, .04, .8), (5300, .03, .5)], .2, r, 4), p + .05 + r.exponential(.16), r.uniform(.1, .35))
    return np.tanh(y * 1.3)

# ------------------------------------------------------------------------------------------------ Metall am Boden
@snd("heck_schleift", loop=True, lu=-15)
def _(i):
    """Kotfluegel, Halter und Rasten auf Asphalt beim steilen Wheelie: grobes Mahlen, Blech droehnt, Funken prasseln"""
    r = R("hs"); s = 3.4; n = int(s * SR); g = grains(n, 1300, r, lambda q: burst(.005, .0009, q, 700, 9500)); e = nz(g) * np.clip(lmod(s, r, 11, .45) * lmod(s, r, 37, .3), .08, 3); y = cres(e, [(340, .05, .8), (610, .06, 1), (1020, .06, 1), (1630, .05, .9), (2540, .045, .8), (3700, .035, .6), (5600, .02, .35)])
    f = grains(n, 150, r, lambda q: burst(.004, .0006, q, 3500, 14000), lambda q: q.pareto(1.8)); return nz(y) + .45 * nz(e) + .30 * nz(f) + .5 * lnoise(s, r, lambda f: hp(f, 70, 1) * lp(f, 380, 1)) * lmod(s, r, 9, .35)
@snd("heck_aufsetzen", 2, lu=-15)
def _(i): r = R("ha", i); y = Z(.6); add(y, thump(.25, 190, 70, .035), 0., 1.8); add(y, hit([(320, .05, .9), (640, .07, 1), (1090, .07, 1), (1780, .06, .8), (2900, .045, .6), (4700, .03, .3)], .5, r, 2.2), 0., 1.2); add(y, burst(.12, .02, r, 900, 9000), .004, .9); add(y, hit([(700, .05, 1), (1500, .05, .8), (3100, .03, .5)], .3, r, 3), .06, .4); return np.tanh(y * 1.4)
@snd("raste_schleift", loop=True, lu=-18)
def _(i):   # Fussraste oder Auspuff kratzt in der Kurve: heller und duenner
    r = R("ras"); s = 2.6; n = int(s * SR); g = grains(n, 1100, r, lambda q: burst(.004, .0007, q, 1500, 10000)); e = nz(g) * np.clip(lmod(s, r, 16, .5), .08, 3); y = cres(e, [(1180, .03, .7), (2050, .035, 1), (3150, .035, 1), (4600, .03, .7), (6900, .02, .4)]); return nz(y) + .5 * nz(e)

# ------------------------------------------------------------------------------------------------ Defekte
@snd("bremse_quietscht", loop=True, lu=-18)
def _(i):   # Trommel ohne Belag: Haftgleiten um 1,9 kHz, unruhig
    r = R("bq"); s = 2.8; n = int(s * SR); y = np.zeros(n)
    for f0, g, sd in ((1870, 1., 1), (2790, .45, 2), (3760, .25, 3)): rr = R("bq", sd); ph = lpha(f0 * lmod(s, rr, 5, .012) * lmod(s, rr, 40, .004)); y += g * (np.sin(2 * np.pi * ph) + .3 * np.sin(4 * np.pi * ph + 1)) * np.clip(lmod(s, rr, 6, .45), .05, 2)
    return nz(y) + .16 * lnoise(s, r, lambda f: hp(f, 1200, 1) * lp(f, 6500, 1)) * lmod(s, r, 20, .3)
@snd("bremse_schleift", loop=True, lu=-18)
def _(i):   # Niete auf Trommel. 4 Radumdrehungen bei 6 m/s (1,83 m Umfang)
    r = R("bsl"); s = 4 * 1.83 / 6; n = int(s * SR); th = np.arange(n) / n * 4; am = .55 + .45 * np.cos(2 * np.pi * th) + .2 * np.cos(4 * np.pi * th + 1); g = grains(n, 900, r, lambda q: burst(.004, .0009, q, 600, 7000)); e = nz(g) * np.clip(am, .1, 2); y = cres(e, [(720, .03, .9), (1330, .035, 1), (2240, .03, 1), (3600, .025, .7), (5200, .015, .4)]); return nz(y) + .4 * lnoise(s, r, lambda f: hp(f, 200, 1) * lp(f, 1500, 1)) * np.clip(am, .1, 2)
@snd("rad_eiert", loop=True, lu=-20)
def _(i):   # krumme Felge streift einmal je Umdrehung. 4 Umdrehungen bei 6 m/s
    r = R("re"); s = 4 * 1.83 / 6; n = int(s * SR); y = np.zeros(n); u = n / 4
    for k in range(4):
        L = int(u * .42); w = np.hanning(L) ** 1.4 * r.uniform(.8, 1.15); wrap(y, nz(band(L, r, 700, 4200)) * w, k * u); wrap(y, hit([(1650, .02, 1), (2900, .025, .9), (4700, .015, .6)], .12, r, 4) * .9, k * u + L * .5); wrap(y, thump(.12, 130, 75, .02) * .9, k * u + L * .45)
    return y + .05 * lnoise(s, r, lambda f: hp(f, 300, 1) * lp(f, 3000, 1))
@snd("platt_walkt", loop=True, lu=-17)
def _(i):   # platter Reifen: der Schlauch walkt und klatscht. 4 Umdrehungen bei 6 m/s
    r = R("pw"); s = 4 * 1.83 / 6; n = int(s * SR); y = np.zeros(n); u = n / 4
    for k in range(4):
        for at, g in ((0., 1.), (.23, .35), (.55, .55), (.80, .3)): p = (k + at + r.normal(0, .015)) * u; a = g * r.uniform(.8, 1.2); wrap(y, thump(.16, 115, 58, .035, .02) * a * 1.3, p); wrap(y, burst(.09, .014, r, 250, 2600, .003) * a, p)
    return nz(y) + .45 * lnoise(s, r, lambda f: hp(f, 80, 1) * lp(f, 900, 1)) * lmod(s, r, 8, .3)
@snd("radlager", loop=True, lu=-20)
def _(i):   # trockenes Lager heult. Bezug 10 m/s
    r = R("rl"); s = 2.92; am = 1 + .35 * np.sin(2 * np.pi * np.arange(int(s * SR)) / int(s * SR) * 16); y = sum(g * np.sin(2 * np.pi * lpha(f * lmod(s, R("rl", int(f)), 5, .006))) for f, g in ((214, .8), (428, 1.), (642, .7), (856, .5), (1290, .25), (1930, .12))); return y * am + .6 * lnoise(s, r, lambda f: hp(f, 180, 1) * lp(f, 1300, 1)) * am
@snd("falschluft", loop=True, lu=-22)
def _(i):   # Luft zieht durch einen Spalt: heiseres Pfeifen
    r = R("fal"); s = 2.6; ph = lpha(2480 * lmod(s, r, 7, .012)); y = np.sin(2 * np.pi * ph) + .4 * np.sin(4 * np.pi * ph + 1) + .5 * np.sin(2 * np.pi * lpha(3320 * lmod(s, R("fal", 1), 8, .015))); return y * np.clip(lmod(s, r, 13, .25), .1, 2) + 1.2 * lnoise(s, r, lambda f: hp(f, 1500, 1) * lp(f, 7000, 1) * bell(f, 2500, 8, 2)) * lmod(s, r, 25, .2)
@snd("blech_scheppert", loop=True, lu=-18)
def _(i):   # loser Auspuff schlaegt gegen Halter und Rahmen
    r = R("bls"); s = 2.7; n = int(s * SR); y = np.zeros(n); k = int(38 * s)
    for j in range(k):
        q = r.uniform(.96, 1.04); a = np.exp(r.normal(0, .6)); wrap(y, hit([(260 * q, .05, .9), (545 * q, .07, 1), (890 * q, .06, .9), (1420 * q, .05, .8), (2310 * q, .04, .6), (3700 * q, .025, .35)], .22, r, 2.4) * a, (j + r.normal(0, .25)) * n / k)
    return y
@snd("schieben", loop=True, lu=-23)
def _(i):   # Moped wird geschoben: Reifen auf Asphalt, Freilauf der Kette, ab und zu ein Steinchen. Bezug 1,4 m/s
    r = R("sch"); s = 4.; n = int(s * SR); y = .8 * lnoise(s, r, lambda f: hp(f, 90, 1) * lp(f, 650, 1)) * lmod(s, r, 5, .2); c = np.zeros(n); k = int(26 * s)
    for j in range(k): q = r.uniform(.95, 1.05); wrap(c, hit([(1900 * q, .008, .7), (3100 * q, .010, 1), (4900 * q, .007, .6)], .04, r, 4) * r.uniform(.3, 1), (j + r.normal(0, .08)) * n / k)
    st = grains(n, 5, r, lambda q: hit([(q.uniform(1500, 3500), .008, 1), (q.uniform(4000, 7000), .006, .6)], .04, q, 5)); return nz(y) + .42 * nz(c) + .30 * nz(st)

# ------------------------------------------------------------------------------------------------ Polizei
@snd("funk", 4, lu=-24)
def _(i):
    """Funkgeraet: Rauschsperre auf, Traegerrauschen mit Stoerung, Quittungston, zu. Keine Stimme."""
    r = R("fu", i); s = (.62, .85, .55, 1.05)[i]; t = tt(s); n = len(t); y = nz(band(n, r, 480, 2900, 2)) * huell(t, s, .004, .02) * np.clip(1 + .35 * np.interp(t, np.linspace(0, s, 90), r.standard_normal(90)), .2, 2); y = np.tanh(y * 1.4) * (.34 + .66 * (t < .07) + .8 * (t > s - .10)); add(y, hit([(1100, .006, 1), (2300, .006, .8)], .04, r, 5), 0., 1.2)
    b = tt(.11); q = np.sin(2 * np.pi * (1240, 1060, 1400, 1240)[i] * b) * huell(b, .11, .004, .01); add(y, q, s * .42, .55)
    if i % 2: add(y, q, s * .42 + .16, .5)
    return but(y, (400, 3200), "band", 2)
@snd("anhaltesignal", 1, lu=-14)
def _(i):   # schnelles Auf und Ab (Anhaltesignal der Streife), 1,7 s
    s = 1.7; t = tt(s); u = (t / .30) % 1.; f = np.where(u < .72, 620 * (1480 / 620.) ** (u / .72), 1480 * (620 / 1480.) ** ((u - .72) / .28)); ph = pha(f); y = np.zeros(len(t))
    for h in range(1, 14): fh = f * h; y += np.sin(2 * np.pi * h * ph + h * h * .3) / h ** .8 * (1 + 1.6 * np.exp(-(np.log2(fh / 1600) / .7) ** 2)) * (fh < 11000)
    return np.tanh(nz(y) * .9) * huell(t, s, .01, .06)
@snd("kelle", 1, lu=-24)
def _(i): r = R("kel"); s = .7; t = tt(s); g = np.sin(np.pi * np.clip(t / .3, 0, 1)) ** 2; y = nz(svf(r.standard_normal(len(t)), 500 + 1500 * g, 1., "bp")) * g * .6; add(y, .35 * np.sin(2 * np.pi * pha(118 + 14 * np.minimum(1, tt(.42) / .1))) * huell(tt(.42), .42, .03, .05), 0., 1.); add(y, hit([(900, .012, 1), (2100, .012, .8)], .1, r, 3), .30, .9); return y

# ------------------------------------------------------------------------------------------------ Hupen (Slot "hupe")
@snd("hupe_mehrklang", loop=True, lu=-14)
def _(i):   # Kompressorfanfare: drei Trichter nacheinander, dann alle zusammen
    y = Z(1.6)
    for at, d, fs_ in ((0., .16, (415.3,)), (.2, .16, (523.3,)), (.4, .16, (659.3,)), (.6, .16, (523.3,)), (.8, .72, (415.3, 523.3, 659.3))): g = discs(fs_, d, [(1100, .8, .8), (2200, 1., .7), (450, .5, .8)]); add(y, g / np.std(g) * huell(tt(d), d, .012, .04)[:len(g)], at, 1.)
    return np.tanh(y * .8)
@snd("hupe_ente", loop=True, lu=-15)
def _(i):   # Gummiente: Quietschen mit Nasenformanten, zwei Laute je Schleife
    y = Z(.9)
    for at, f0, d in ((0., 318, .30), (.44, 292, .34)):
        t = tt(d); u = t / d; ph = pha(f0 * (1.10 - .22 * u + .10 * np.sin(np.pi * u))); x = sum(np.sin(2 * np.pi * h * ph + h * .9) / h ** .35 for h in range(1, 26)); x = np.tanh(nz(x) * 1.6); x = svf(x, 1150 + 500 * np.sin(np.pi * u), 3.2, "bp") * 1.2 + svf(x, 2650 + 300 * u, 4., "bp") * .8 + .12 * x; add(y, nz(x) * huell(t, d, .015, .07), at, 1.)
    return y
@snd("hupe_sirene", loop=True, lu=-14)
def _(i):   # Kurbelsirene: heult hoch und wieder herunter
    s = 4.; t = tt(s); f = 340 + 420 * (.5 - .5 * np.cos(2 * np.pi * t / s)) ** .8; ph = lpha(f); y = sum(np.sin(2 * np.pi * h * ph + h) / h ** 1.0 * (1 if h % 2 else .55) for h in range(1, 12)); r = R("hsi"); return np.tanh(nz(y)) * (.8 + .2 * (.5 - .5 * np.cos(2 * np.pi * t / s))) + .10 * lnoise(s, r, lambda f: hp(f, 500, 1) * lp(f, 4000, 1))

# ------------------------------------------------------------------------------------------------ Orte
@snd("tuerglocke", 2, lu=-23)
def _(i):
    """kleine Messingglocke ueber der Ladentuer, dazu das Tuerschloss"""
    r = R("tg", i); y = Z(1.9); f = 2093 * (1, 1.06)[i]; m = [(f, .85, 1.), (f * 1.004, .7, .6), (f * 2.42, .45, .55), (f * 3.9, .25, .3), (f * 5.3, .14, .15)]; add(y, hit([(420, .03, 1), (1100, .025, .7)], .2, r, 2), 0., .6)
    for at, g in ((.10, 1.), (.23, .6), (.35, .75), (.52, .35), (.70, .22)): add(y, hit([(q * r.uniform(.999, 1.001), a, b * r.uniform(.7, 1.2)) for q, a, b in m], 1.15, r, 4, .3), at + r.uniform(-.01, .01), g)
    return y
@snd("einkaufswagen", 3, lu=-24)
def _(i):
    """Einkaufswagen rollt ueber Pflasterfugen; der dritte Klang: Wagen wird in die Reihe geschoben"""
    r = R("ew", i); s = (2.2, 2.6, 1.3)[i]; y = Z(s); n = len(y); t = tt(s)
    if i < 2:
        for k in range(int(s * 17)): p = k / 17 + r.normal(0, .012); add(y, hit([(q * r.uniform(.98, 1.02), a, b) for q, a, b in ((760, .03, .7), (1420, .04, 1), (2380, .04, 1), (3650, .03, .7), (5400, .02, .4))], .2, r, 3), max(0., p), np.exp(r.normal(0, .5)) * .5)
        y += .045 * nz(band(n, r, 180, 1500)); return y * np.sin(np.pi * t / s) ** 1.2
    add(y, nz(band(n, r, 200, 1600)) * np.clip(t / .5, 0, 1) * (t < .5), 0., .3)
    for k in range(9): add(y, hit([(690, .05, .9), (1330, .06, 1), (2270, .06, 1), (3900, .04, .6)], .4, r, 3), .48 + k * .022 + r.uniform(0, .02), .9 * .75 ** k)
    return y
@snd("schiebetuer", 1, lu=-26)
def _(i): r = R("sti"); s = 1.5; t = tt(s); g = np.clip(t / .15, 0, 1) * np.clip((1.2 - t) / .3, 0, 1); y = nz(band(len(t), r, 260, 1700)) * g * .5 + .25 * np.sin(2 * np.pi * pha(92 + 40 * g)) * g; add(y, thump(.2, 120, 65, .03), 1.15, .9); return y
@snd("lueftung", loop=True, lu=-26)
def _(i): r = R("lue"); s = 5.; t = tt(s); return lnoise(s, r, lambda f: hp(f, 70, 1) * lp(f, 700, 1) * bell(f, 240, 4, 1)) * lmod(s, r, 3, .06) + .28 * sum(g * np.sin(2 * np.pi * f * t + f) for f, g in ((50, .8), (100, 1.), (148.4, .5), (200, .4), (296.8, .3)))
