"""Gestaltung der einzelnen Fahrzeuge (frei erfunden, ohne Markenzeichen)."""
from autos_pkw import *
LS = sg.LineString
def sicht(V, N): return N[:, 0] > .12
def oben(V, N): return N[:, 1] > .15
def hinten(V, N): return N[:, 2] > .10
def vorn(V, N): return N[:, 2] < -.05
def spg(pts, r=.03): return rund(sg.Polygon([(x, y) for x, y in pts] + [(-x, y) for x, y in pts[::-1]]).buffer(0), r)      # symmetrisch, von unten Mitte aussen herum nach oben
def bogen(pts, n=7):
    """Linienzug mit runden Ecken (B-Spline)"""
    return LS(spl(np.array(pts, float), n))
def eck(pts, r=.03):
    """Linienzug mit Radius r an den Ecken"""
    P = [np.array(p, float) for p in pts]; o = [P[0]]
    for a, b, c in zip(P[:-2], P[1:-1], P[2:]):
        u, w = a - b, c - b; lu, lw = np.linalg.norm(u), np.linalg.norm(w); q = min(r, lu * .45, lw * .45); s, e = b + u / lu * q, b + w / lw * q
        for t in np.linspace(0, 1, 5): o.append((1 - t) ** 2 * s + 2 * t * (1 - t) * b + t * t * e)
    return LS(o + [P[-1]])
def weich(P, n=2):
    """Ecken abrunden (Chaikin), Enden bleiben"""
    P = np.array(P, float)
    for _ in range(n): q = np.empty((2 * len(P) - 2, 2)); q[0::2] = P[:-1] * .75 + P[1:] * .25; q[1::2] = P[:-1] * .25 + P[1:] * .75; P = np.concatenate([P[:1], q[1:-1], P[-1:]])
    return P
def tueren(k, A, B, C, DLO, y0=.30, nb=.10, oberkante=.016, vk=.02, hk=.16, zc0=None):
    """Umriss vordere/hintere Tuer in Seitenansicht. A/B/C = Laengslage der Fugen auf Schwellerhoehe"""
    u = k.bs; yb = lambda z: float(np.interp(z, u[:, 0], u[:, 1])); top = k.band(0, oberkante, 0, 9); zmin, _, zmax, _ = DLO.bounds; f = []
    o = [p for p in np.asarray(top.exterior.coords) if p[1] > yb(p[0]) + .06]; o = np.array(sorted(o, key=lambda p: p[0])); a = o[(o[:, 0] > zmin - .02) & (o[:, 0] < (C if C else B) + hk + .0)]
    ob = [tuple(p) for p in a[::3]] + [tuple(a[-1])]; vorne = [(A + .02, y0), (A - .005, .52), (A - .012, yb(A) - .06), (A + .012, yb(A) - .005)] + [p for p in ob if p[0] > A + .06]
    if C:
        z2, y2 = k.zh, k.yr; R = k.Ra + .062; w0 = math.pi - math.asin(np.clip((y0 - y2) / R, -1, 1)); boge = [(z2 + R * math.cos(w), y2 + R * math.sin(w)) for w in np.linspace(w0, math.radians(128), 7)]; e = ob[-1]; ru = [e, (e[0] + .035, yb(e[0]) + .02), (e[0] + .01, yb(e[0]) - .06), (z2 + R * math.cos(math.radians(112)) + .0, y2 + R * math.sin(math.radians(118)) + .06)] + boge[::-1]
        f.append((LS(np.concatenate([weich([((A + B) / 2, y0)] + vorne + ru + [((A + B) / 2, y0)], 2)])), PR_S, sicht)); f.append((LS([(B, y0), (B - .004, .6), (B + .004, yb(B)), (B + nb, float(np.interp(B + nb, o[:, 0], o[:, 1])))]), PR_S, sicht))
    else: f.append((LS(vorne + [(B + nb, ob[-1][1]), (B + .01, yb(B) - .02), (B, .60), (B - .02, y0), (A + .02, y0)]), PR_S, sicht))
    return f
def scheibe_unten(b, k, sp, x0=.64, hoehe=.0):
    """Wasserkasten-Blende und Wischer"""
    pass

# ================================================================= Kompaktwagen
def _k_front(k):
    pass
KOMPAKT = dict(name='kompakt', L=4.28,
 B=[(.22,.665,.70),(.45,.775,.81),(.80,.855,.84),(1.18,.91,.85),(1.45,.935,.85),(1.80,.945,.85),(2.12,.955,.85),(2.55,.965,.85),(3.05,.985,.845),(3.5,1.01,.825),(3.78,1.025,.79),(3.95,1.01,.75),(4.05,.965,.72),(4.12,.89,.70)],
 C=[(.14,.695,.50),(.42,.82,.60),(.80,.905,.665),(1.17,.97,.715),(1.42,1.09,.71),(1.78,1.285,.655),(2.08,1.382,.62),(2.5,1.415,.605),(3.05,1.398,.595),(3.5,1.352,.58),(3.80,1.30,.56),(3.95,1.19,.575),(4.08,1.02,.60),(4.15,.91,.62)],
 M=[(.06,.715),(.42,.865),(.80,.945),(1.08,.995),(1.34,1.125),(1.72,1.335),(2.03,1.438),(2.48,1.472),(3.02,1.455),(3.52,1.405),(3.88,1.35),(3.99,1.23),(4.12,1.03),(4.20,.92)],
 W=[(.2,.79),(.4,.86),(.7,.893),(1.2,.895),(3.2,.895),(3.7,.885),(3.95,.86),(4.2,.80)],U=[(.0,.21),(.5,.19),(.9,.185),(3.4,.185),(3.8,.21),(4.28,.27)],
 bug=[(.15,.13),(.21,.06),(.30,.015),(.45,.0),(.56,.01),(.66,.04),(.75,.09)],heck=[(.2,4.16),(.3,4.245),(.45,4.28),(.62,4.275),(.70,4.24),(.92,4.22),(1.0,4.2)],pfeil=((.24,2.6),(.20,2.8)),achsen=(.86,3.48),rad=(.318,.215,17),
 sicken=[dict(linie=linie((.75,.70),(1.6,.715),(3.0,.75),(4.0,.80)),neig=.13,laenge=.10,unter=.006),dict(linie=linie((1.25,.335),(3.05,.345)),neig=-.12,laenge=.05,weich=.012)],
 haubensicken=[dict(linie=linie((.2,.30),(.6,.42),(1.0,.52)),hoch=.007)], scheibe=(1.10,2.00), a_saeule=.045, chrom=0,
 fenster=dict(z0=1.43,z1=3.44,oben=.055,pfosten=[(2.44,.085,.10),(1.68,.026,-.25),(3.13,.045,.16)],r=.03),
 heckscheibe=dict(z=(4.12,3.92),form=[(.545,1.01),(.575,1.055),(.50,1.30),(.47,1.318)]),
 leuchten=[dict(pr=PR_E,punkte=[('v',.355,.612),('v',.355,.655),('v',.56,.688),('s',.48,.752),('s',.64,.772),('s',.55,.712),('s',.42,.640),('v',.60,.604)],r=.014,tief=.06,
    streifen=[(lambda p:p.buffer(-.006).difference(p.buffer(-.017)).intersection(shapely.affinity.translate(p,0,-.030)).buffer(-.001).buffer(.001).difference(sg.box(-9,-9,9,p.bounds[1]+.0)),'tfl',.018)] if 0 else [(lambda p:p.buffer(-.007).difference(p.buffer(-.018)).intersection(sg.box(-9,-9,9,(p.bounds[1]+p.bounds[3])/2)),'tfl',.022)],
    linsen=[(.40,.50,.027,dict(mat=13)),(.62,.56,.025,dict(mat=13)),(.80,.60,.016,dict(mat=16,kanal=2.))]),
  dict(pr=PR_H,rot=1,punkte=[('h',.40,.80),('h',.40,.905),('h',.60,.925),('s',4.0,.94),('s',3.86,.915),('s',3.92,.835),('h',.62,.79)],r=.022,tief=.045,innen='rueck',wand='rueck',
    streifen=[(lambda p:p.buffer(-.012).difference(p.buffer(-.026)),'brems',.016),(lambda p:shapely.affinity.scale(p.buffer(-.036),1,.32),'blink',.010)])],
 gitter=[dict(poly=spg([(0,.618),(.33,.618),(.335,.652),(0,.660)],.008),teilung=.020,tief=.03,rand=.007),dict(poly=spg([(0,.245),(.50,.245),(.60,.30),(.56,.42),(0,.435)],.03),teilung=.032,tief=.05,rand=.012)],
 flaechen=[dict(pr=PR_V,poly=spg([(0,.10),(.75,.10),(.75,.205),(0,.205)],0),mat='kunststoff',maske=vorn),dict(pr=PR_V,poly=spg([(0,.20),(.70,.20),(.66,.33),(.50,.37),(0,.37)],.02),mat='kunststoff',maske=hinten,tief=.004),
   dict(pr=PR_S,poly=sg.box(1.2,.10,3.14,.245),mat='kunststoff',maske=sicht)],
 kz_v=.505,kz_h=.70,tank=(3.72,.86,.075))
def _k_fugen(k, DLO, WS, PW, mw):
    f = tueren(k, 1.36, 2.38, 3.05, DLO, hk=.30); zc = 1.0
    f += [(eck([(0, .125), (.30, .135), (.515, .175), (.60, .45), (.665, .80), (.700, 1.16), (.60, 1.150), (0, 1.055)], .04), PR_O, oben)]
    f += [(eck([(0, .445), (.60, .455), (.628, .56), (.64, .80)], .03), PR_V, hinten), (eck([(.64, .925), (.655, 1.02), (.60, 1.27), (.56, 1.40)], .03), PR_V, hinten), (LS([(0, 3.80), (.58, 3.77), (.70, 3.755)]), PR_O, oben)]
    f += [(eck([(.62, .665), (.60, .63), (.545, .60), (.535, .50)], .02), PR_S, sicht), (eck([(3.80, .56), (3.86, .60), (3.95, .64), (4.02, .78)], .02), PR_S, sicht)]
    return f
KOMPAKT['fugen'] = _k_fugen
def _k_anbau(b, k, st):
    for s in (1, -1): spiegel(b, k, 1.60, .985, .85, s)
    if st == 0:
        griff(b, k, 2.20, .80); griff(b, k, 3.08, .83); wischer(b, k, -.60, .02); wischer(b, k, -.02, .56); p, n = k.pkt('o', 0, 3.62); finne(b, p, n)
    [auspuff(b, s * .48, .285, 4.262, .034, .10) for s in (1, -1)] if st == 0 else None
KOMPAKT['anbau'] = _k_anbau
KOMPAKT['innen'] = dict(vorn=2.24, hinten=3.02, y=.28)
KOMPAKT['raeder'] = dict(art='stern5', felge='felge')

# ================================================================= Kleinwagen
KLEIN = dict(name='klein', L=3.70,
 B=[(.20,.70,.66),(.38,.80,.755),(.65,.88,.785),(.92,.93,.79),(1.17,.955,.79),(1.50,.965,.79),(1.80,.975,.79),(2.15,.985,.79),(2.60,1.005,.785),(2.95,1.03,.765),(3.22,1.045,.735),(3.38,1.03,.70),(3.48,.98,.67),(3.54,.90,.655)],
 C=[(.13,.735,.48),(.36,.85,.575),(.65,.94,.635),(.91,.995,.67),(1.15,1.12,.665),(1.48,1.315,.615),(1.76,1.415,.58),(2.15,1.445,.565),(2.60,1.432,.555),(2.95,1.395,.54),(3.25,1.345,.525),(3.38,1.23,.535),(3.50,1.05,.56),(3.57,.92,.575)],
 M=[(.05,.755),(.34,.90),(.62,.98),(.83,1.025),(1.07,1.155),(1.42,1.365),(1.71,1.468),(2.12,1.502),(2.55,1.488),(2.95,1.445),(3.31,1.39),(3.42,1.26),(3.55,1.05),(3.62,.93)],
 W=[(.2,.745),(.36,.80),(.6,.83),(1.0,.835),(2.7,.835),(3.1,.828),(3.4,.80),(3.65,.755)],U=[(.0,.22),(.4,.20),(.75,.19),(2.9,.19),(3.3,.22),(3.7,.28)],
 bug=[(.16,.11),(.22,.05),(.31,.012),(.46,.0),(.58,.008),(.70,.035),(.80,.085)],heck=[(.2,3.60),(.3,3.675),(.45,3.70),(.62,3.69),(.72,3.66),(.92,3.63),(1.0,3.61)],pfeil=((.22,2.5),(.18,2.7)),achsen=(.68,3.10),rad=(.298,.185,15),
 sicken=[dict(linie=linie((.9,.77),(1.8,.79),(3.4,.90)),neig=.14,laenge=.09,unter=.005),dict(linie=linie((1.05,.36),(2.7,.40)),neig=-.12,laenge=.05,weich=.012)], scheibe=(.86,1.68), a_saeule=.045,
 fenster=dict(z0=1.12,z1=3.10,oben=.055,pfosten=[(2.12,.085,.08),(1.38,.024,-.25),(2.78,.045,.10)],r=.035),
 heckscheibe=dict(z=(3.54,3.36),form=[(.50,1.045),(.53,1.09),(.455,1.335),(.43,1.352)]),
 leuchten=[dict(pr=PR_E,punkte=[('v',.36,.63),('v',.37,.70),('v',.52,.745),('s',.36,.785),('s',.56,.835),('s',.52,.76),('s',.38,.665),('v',.56,.61)],r=.03,tief=.07,
    streifen=[(lambda p:p.buffer(-.010).difference(p.buffer(-.024)),'tfl',.020)],linsen=[(.42,.52,.042,dict(mat=13)),(.68,.60,.030,dict(mat=16,kanal=2.))]),
  dict(pr=PR_H,rot=1,punkte=[('h',.56,.74),('h',.565,.98),('h',.60,1.02),('s',3.36,1.03),('s',3.30,.98),('s',3.36,.76)],r=.025,tief=.04,innen='rueck',wand='rueck',
    streifen=[(lambda p:p.buffer(-.012).difference(p.buffer(-.024)),'brems',.014),(lambda p:p.buffer(-.034).intersection(sg.box(-9,.82,9,.88)),'blink',.010),(lambda p:p.buffer(-.034).intersection(sg.box(-9,.0,9,.805)),'rueckw',.010)])],
 gitter=[dict(poly=spg([(0,.235),(.46,.235),(.52,.30),(.47,.44),(0,.45)],.03),teilung=.036,tief=.05,rand=.012,rmat='kunststoff')],
 flaechen=[dict(pr=PR_V,poly=spg([(0,.10),(.8,.10),(.8,.205),(0,.205)],0),mat='kunststoff',maske=vorn),dict(pr=PR_V,poly=spg([(0,.20),(.8,.20),(.8,.30),(.50,.36),(0,.36)],.02),mat='kunststoff',maske=lambda V,N:V[:,2]>3.3),
   dict(pr=PR_S,poly=sg.box(.95,.10,2.78,.25),mat='kunststoff',maske=sicht),dict(pr=PR_V,poly=spg([(0,.665),(.31,.660),(.335,.70),(0,.708)],.012),mat='schwarz',maske=vorn,tief=.004)],
 kz_v=.545,kz_h=.70,tank=(3.20,.88,.07))
def _kl_fugen(k, DLO, WS, PW, mw):
    f = tueren(k, 1.06, 2.05, 2.70, DLO, hk=.30)
    f += [(eck([(0, .115), (.28, .125), (.47, .165), (.545, .40), (.61, .70), (.645, .94), (.56, .93), (0, .81)], .04), PR_O, oben)]
    f += [(eck([(0, .455), (.52, .465), (.54, .55), (.548, .74)], .03), PR_V, hinten), (eck([(.56, 1.02), (.60, 1.10), (.555, 1.30), (.52, 1.43)], .03), PR_V, hinten), (LS([(0, 3.235), (.54, 3.21), (.66, 3.195)]), PR_O, oben)]
    f += [(eck([(.52, .70), (.50, .66), (.45, .62), (.415, .50)], .02), PR_S, sicht), (eck([(3.36, .52), (3.38, .60), (3.40, .72)], .02), PR_S, sicht)]
    return f
def _kl_anbau(b, k, st):
    for s in (1, -1): spiegel(b, k, 1.32, 1.0, .785, s, .94)
    if st == 0: griff(b, k, 1.86, .84); griff(b, k, 2.72, .87); wischer(b, k, -.55, .03); wischer(b, k, -.0, .50); p, n = k.pkt('o', 0, 3.02); b.rohr([p + [0, -.01, 0], p + [0, .03, .02], p + [0, .16, .16]], [.010, .006, .002], 2, 5); auspuff(b, .42, .26, 3.66, .024, .10)
KLEIN.update(fugen=_kl_fugen, anbau=_kl_anbau, innen=dict(vorn=1.92, hinten=2.66, y=.30, x=.33, lehne=.54, brett=.93, breit=.66, brett_t=.46), raeder=dict(art='kappe', felge='felge'))

# ================================================================= Kombi (auch Grundlage der Streife)
KOMBI = dict(name='kombi', L=4.76,
 B=[(.24,.66,.72),(.5,.77,.83),(.88,.85,.86),(1.30,.91,.865),(1.58,.935,.865),(1.95,.945,.865),(2.28,.95,.865),(2.75,.96,.865),(3.4,.98,.86),(3.95,1.0,.845),(4.25,1.01,.81),(4.42,1.0,.77),(4.52,.96,.74),(4.58,.89,.72)],
 C=[(.15,.69,.52),(.46,.81,.62),(.88,.90,.685),(1.28,.965,.735),(1.55,1.085,.725),(1.92,1.28,.67),(2.24,1.375,.635),(2.75,1.41,.62),(3.4,1.40,.61),(3.95,1.372,.595),(4.30,1.335,.575),(4.43,1.22,.585),(4.54,1.03,.61),(4.61,.91,.635)],
 M=[(.07,.71),(.46,.855),(.88,.94),(1.18,.99),(1.46,1.12),(1.86,1.33),(2.18,1.432),(2.7,1.468),(3.35,1.46),(3.95,1.428),(4.37,1.378),(4.47,1.24),(4.59,1.03),(4.66,.92)],
 W=[(.2,.80),(.42,.875),(.75,.908),(1.3,.912),(3.7,.912),(4.1,.902),(4.4,.875),(4.7,.82)],U=[(.0,.20),(.5,.18),(.95,.175),(3.7,.175),(4.2,.21),(4.76,.27)],
 bug=[(.15,.13),(.21,.06),(.30,.015),(.45,.0),(.56,.01),(.66,.04),(.75,.09)],heck=[(.2,4.64),(.3,4.725),(.45,4.76),(.62,4.755),(.70,4.72),(.92,4.69),(1.0,4.67)],pfeil=((.26,2.6),(.22,2.8)),achsen=(.92,3.71),rad=(.335,.225,18),
 sicken=[dict(linie=linie((.8,.73),(1.8,.745),(3.4,.775),(4.45,.82)),neig=.15,laenge=.11,unter=.007),dict(linie=linie((1.35,.33),(3.25,.36)),neig=-.12,laenge=.05,weich=.012)],
 haubensicken=[dict(linie=linie((.2,.28),(.6,.40),(1.1,.54)),hoch=.008)], scheibe=(1.21,2.15), a_saeule=.045, chrom=1,
 fenster=dict(z0=1.56,z1=4.17,oben=.055,pfosten=[(2.62,.09,.10),(1.86,.026,-.25),(3.50,.075,.16)],r=.03),
 heckscheibe=dict(z=(4.59,4.42),form=[(.565,1.01),(.595,1.055),(.52,1.325),(.49,1.342)]),
 leuchten=[dict(pr=PR_E,punkte=[('v',.40,.600),('v',.40,.655),('v',.60,.690),('s',.50,.742),('s',.72,.765),('s',.62,.700),('s',.44,.632),('v',.64,.592)],r=.012,tief=.06,
    streifen=[(lambda p:p.buffer(-.007).difference(p.buffer(-.019)).intersection(sg.box(-9,(p.bounds[1]*.62+p.bounds[3]*.38),9,9)),'tfl',.022)],linsen=[(.36,.44,.026,dict(mat=13,eckig=True)),(.56,.50,.024,dict(mat=13,eckig=True)),(.76,.58,.015,dict(mat=16,kanal=2.))]),
  dict(pr=PR_H,rot=1,punkte=[('h',.30,.82),('h',.30,.90),('h',.62,.915),('s',4.42,.925),('s',4.22,.90),('s',4.30,.835),('h',.62,.79)],r=.016,tief=.04,innen='rueck',wand='rueck',
    streifen=[(lambda p:p.buffer(-.010).difference(p.buffer(-.022)).intersection(sg.box(-9,p.bounds[1]+.03,9,9)),'brems',.014),(lambda p:shapely.affinity.scale(p.buffer(-.034),1,.26),'blink',.010)])],
 gitter=[dict(poly=spg([(0,.50),(.30,.50),(.375,.56),(.365,.648),(0,.662)],.02),teilung=.022,tief=.04,rand=.013,rmat='chrom',dicke=.36,laengs=.09),dict(poly=spg([(0,.235),(.40,.235),(.45,.30),(.42,.355),(0,.36)],.02),teilung=.032,tief=.05,rand=.010),
   dict(poly=so.unary_union([rund(sg.Polygon([(.50,.26),(.70,.275),(.735,.42),(.60,.40)]),.02)]),teilung=.032,tief=.05,rand=.010)],
 flaechen=[dict(pr=PR_V,poly=spg([(0,.10),(.8,.10),(.8,.195),(0,.195)],0),mat='kunststoff',maske=vorn),dict(pr=PR_V,poly=spg([(0,.19),(.74,.19),(.70,.32),(.52,.36),(0,.36)],.02),mat='kunststoff',maske=hinten,tief=.004),dict(pr=PR_S,poly=sg.box(1.3,.10,3.36,.235),mat='kunststoff',maske=sicht)],
 kz_v=.425,kz_h=.68,tank=(4.10,.86,.075))
def _kb_fugen(k, DLO, WS, PW, mw):
    f = tueren(k, 1.48, 2.56, 3.36, DLO, hk=.42)
    f += [(eck([(0, .125), (.36, .140), (.53, .185), (.62, .45), (.685, .85), (.725, 1.24), (.62, 1.245), (0, 1.155)], .04), PR_O, oben)]
    f += [(eck([(0, .455), (.63, .465), (.655, .56), (.665, .80)], .03), PR_V, hinten), (eck([(.665, .92), (.675, 1.02), (.62, 1.30), (.58, 1.42)], .03), PR_V, hinten), (LS([(0, 4.30), (.58, 4.275), (.70, 4.26)]), PR_O, oben)]
    f += [(eck([(.66, .69), (.64, .65), (.58, .60), (.565, .50)], .02), PR_S, sicht), (eck([(4.07, .56), (4.14, .62), (4.24, .66), (4.33, .82)], .02), PR_S, sicht)]
    return f
def _kb_anbau(b, k, st):
    for s in (1, -1): spiegel(b, k, 1.73, .985, .865, s)
    if not k.sp.get('streife'): reling(b, k, 2.40, 4.15, .035, 27)
    if st == 0: griff(b, k, 2.38, .815); griff(b, k, 3.34, .845); wischer(b, k, -.62, .02); wischer(b, k, -.02, .58); p, n = k.pkt('o', 0, 4.10); finne(b, p, n); [auspuff(b, s * .50, .27, 4.74, .036, .10) for s in (1, -1)]
KOMBI.update(fugen=_kb_fugen, anbau=_kb_anbau, innen=dict(vorn=2.42, hinten=3.28, y=.27, brett_t=.52), raeder=dict(art='y5', felge='felge'))

# ================================================================= SUV
SUV = dict(name='suv', L=4.48,
 B=[(.22,.80,.72),(.45,.915,.83),(.82,.985,.865),(1.20,1.03,.87),(1.47,1.05,.87),(1.80,1.06,.87),(2.10,1.068,.87),(2.55,1.08,.87),(3.1,1.10,.865),(3.6,1.125,.845),(3.92,1.14,.81),(4.10,1.13,.775),(4.22,1.08,.745),(4.28,1.0,.73)],
 C=[(.14,.84,.53),(.42,.965,.63),(.82,1.045,.70),(1.18,1.09,.745),(1.43,1.22,.735),(1.76,1.435,.685),(2.05,1.545,.65),(2.5,1.585,.635),(3.1,1.575,.625),(3.6,1.54,.61),(3.98,1.49,.585),(4.12,1.36,.60),(4.25,1.16,.625),(4.32,1.03,.65)],
 M=[(.06,.865),(.42,1.01),(.82,1.085),(1.08,1.125),(1.35,1.26),(1.71,1.49),(2.0,1.605),(2.46,1.645),(3.05,1.635),(3.6,1.595),(4.05,1.535),(4.16,1.39),(4.29,1.16),(4.37,1.04)],
 W=[(.2,.80),(.4,.875),(.7,.915),(1.2,.92),(3.3,.92),(3.8,.912),(4.1,.885),(4.4,.82)],U=[(.0,.30),(.5,.26),(.9,.25),(3.4,.25),(3.8,.28),(4.48,.36)],
 bug=[(.22,.13),(.30,.05),(.42,.012),(.58,.0),(.72,.01),(.84,.04),(.92,.09)],heck=[(.3,4.36),(.42,4.445),(.6,4.48),(.76,4.47),(.86,4.44),(1.03,4.415),(1.1,4.40)],pfeil=((.24,2.7),(.20,2.9)),achsen=(.88,3.56),rad=(.362,.235,18),luft=.05,kotfl=.020,kotfl_b=.075,
 sicken=[dict(linie=linie((.75,.865),(1.6,.88),(3.0,.905),(4.15,.96)),neig=.16,laenge=.11,unter=.008),dict(linie=linie((1.3,.47),(3.1,.50)),neig=-.13,laenge=.05,weich=.012)],
 haubensicken=[dict(linie=linie((.2,.32),(.6,.45),(1.0,.58)),hoch=.012)], scheibe=(1.10,1.98), a_saeule=.045, chrom=0,
 fenster=dict(z0=1.44,z1=3.90,oben=.06,pfosten=[(2.46,.09,.10),(1.70,.028,-.25),(3.26,.085,.22)],r=.035),
 heckscheibe=dict(z=(4.29,4.10),form=[(.58,1.14),(.61,1.18),(.53,1.475),(.50,1.495)]),
 leuchten=[dict(pr=PR_E,punkte=[('v',.40,.745),('v',.40,.785),('v',.60,.815),('s',.46,.862),('s',.64,.885),('s',.54,.825),('s',.42,.772),('v',.62,.738)],r=.012,tief=.055,streifen=[(lambda p:p.buffer(-.008).difference(p.buffer(-.020)).union(shapely.affinity.scale(p.buffer(-.03),1,.2)),'tfl',.020)]),
  dict(pr=PR_E,punkte=[('v',.60,.56),('v',.58,.68),('v',.72,.69),('s',.42,.69),('s',.42,.58),('v',.70,.55)],r=.02,tief=.06,linsen=[(.32,.55,.034,dict(mat=13)),(.70,.55,.026,dict(mat=16,kanal=2.))]),
  dict(pr=PR_H,rot=1,punkte=[('h',.36,.945),('h',.36,1.02),('h',.62,1.04),('s',4.08,1.06),('s',3.90,1.03),('s',4.02,.90),('h',.70,.84),('h',.66,.93)],r=.018,tief=.04,innen='rueck',wand='rueck',
    streifen=[(lambda p:p.buffer(-.012).difference(p.buffer(-.026)),'brems',.014),(lambda p:shapely.affinity.scale(p.buffer(-.036),1,.25),'blink',.010)])],
 gitter=[dict(poly=spg([(0,.55),(.42,.55),(.50,.61),(.46,.705),(0,.715)],.02),teilung=.030,tief=.045,rand=.014,laengs=.11,rmat='schwarz')],
 flaechen=[dict(pr=PR_V,poly=spg([(0,.2),(.95,.2),(.95,.42),(.62,.44),(.55,.50),(0,.505)],.0),mat='kunststoff',maske=lambda V,N:V[:,2]<.6),dict(pr=PR_V,poly=spg([(0,.2),(.95,.2),(.95,.50),(.62,.52),(0,.53)],.0),mat='kunststoff',maske=lambda V,N:V[:,2]>3.9),dict(pr=PR_V,poly=spg([(0,.29),(.44,.29),(.40,.385),(0,.39)],.02),mat='alu',maske=lambda V,N:np.abs(N[:,2])>.2,tief=-.004),
   dict(pr=PR_S,poly=sg.box(3.86,.1,4.36,.50),mat='kunststoff',maske=lambda V,N:V[:,0]>.5),dict(pr=PR_S,poly=sg.box(.5,.1,4.0,.405),mat='kunststoff',maske=lambda V,N:V[:,0]>.4),*[dict(pr=PR_S,poly=sg.Point(z,.374).buffer(.482,quad_segs=10),mat='kunststoff',maske=lambda V,N:V[:,0]>.6) for z in (.88,3.56)]],
 kz_v=.50,kz_h=.80,tank=(3.92,.99,.08))
SUV['gitter'][0]['tief']=.045
def _su_fugen(k, DLO, WS, PW, mw):
    f = tueren(k, 1.38, 2.38, 3.10, DLO, y0=.435, hk=.44)
    f += [(eck([(0, .125), (.36, .140), (.535, .185), (.62, .43), (.695, .80), (.735, 1.15), (.63, 1.15), (0, 1.055)], .04), PR_O, oben)]
    f += [(eck([(0, .60), (.64, .61), (.675, .70), (.68, .86)], .03), PR_V, hinten), (eck([(.69, 1.05), (.695, 1.12), (.635, 1.46), (.60, 1.57)], .03), PR_V, hinten), (LS([(0, 3.97), (.60, 3.945), (.72, 3.93)]), PR_O, oben)]
    f += [(eck([(.60, .82), (.56, .78), (.50, .74), (.45, .69)], .02), PR_S, sicht), (eck([(3.98, .60), (4.04, .72), (4.06, .89)], .02), PR_S, sicht)]
    return f
def _su_anbau(b, k, st):
    for s in (1, -1): spiegel(b, k, 1.62, 1.10, .87, s, 1.08)
    reling(b, k, 2.22, 3.82, .035, 1, .045)
    if st == 0: griff(b, k, 2.20, .945); griff(b, k, 3.12, .98); wischer(b, k, -.62, .02); wischer(b, k, -.02, .58); p, n = k.pkt('o', 0, 3.78); finne(b, p, n, 1); [auspuff(b, s * .50, .335, 4.45, .034, .10) for s in (1, -1)]
SUV.update(fugen=_su_fugen, anbau=_su_anbau, innen=dict(vorn=2.24, hinten=3.06, y=.46, lehne=.60, brett=1.04), raeder=dict(art='stern10', felge='felge2'), kante='kunststoff')

# ================================================================= Limousine
LIMO = {**KOMBI, 'name': 'limo', 'L': 4.80}
LIMO.update(
 B=[(.24,.66,.72),(.5,.77,.83),(.88,.85,.86),(1.32,.91,.865),(1.60,.935,.865),(1.97,.945,.865),(2.28,.95,.865),(2.72,.96,.865),(3.2,.98,.86),(3.6,1.0,.85),(3.92,1.015,.835),(4.2,1.02,.815),(4.45,1.0,.785),(4.56,.95,.75)],
 C=[(.15,.69,.52),(.46,.81,.62),(.88,.90,.685),(1.30,.965,.735),(1.57,1.085,.725),(1.94,1.28,.665),(2.24,1.365,.63),(2.72,1.395,.615),(3.2,1.365,.605),(3.56,1.27,.61),(3.86,1.13,.645),(4.12,1.045,.68),(4.45,1.02,.66),(4.60,.97,.64)],
 M=[(.07,.71),(.46,.855),(.88,.94),(1.20,.99),(1.48,1.12),(1.88,1.325),(2.20,1.42),(2.68,1.45),(3.12,1.425),(3.50,1.335),(3.92,1.155),(4.20,1.075),(4.52,1.045),(4.68,.985)],
 W=[(.2,.80),(.42,.875),(.75,.908),(1.3,.912),(3.7,.912),(4.1,.902),(4.45,.875),(4.75,.82)],U=[(.0,.20),(.5,.18),(.95,.175),(3.7,.175),(4.2,.21),(4.8,.27)],
 heck=[(.2,4.68),(.3,4.765),(.45,4.80),(.62,4.795),(.75,4.755),(.92,4.72),(1.05,4.70)],achsen=(.90,3.76),scheibe=(1.23,2.17),form=None,
 sicken=[dict(linie=linie((.8,.73),(1.8,.745),(3.4,.785),(4.5,.85)),neig=.15,laenge=.11,unter=.007),dict(linie=linie((1.35,.33),(3.25,.36)),neig=-.12,laenge=.05,weich=.012)],
 fenster=dict(z0=1.58,z1=3.72,oben=.05,pfosten=[(2.60,.09,.10),(1.88,.026,-.25),(3.26,.045,.35)],r=.03,form=[(1.4,.8),(3.68,.8),(3.62,1.10),(3.30,1.5),(1.4,1.6)]),
 heckscheibe=dict(z=(3.92,3.42),flach=1,form=[(.60,1.165),(.625,1.20),(.555,1.335),(.53,1.352)]),
 leuchten=[KOMBI['leuchten'][0],dict(pr=PR_H,rot=1,punkte=[('h',.36,.83),('h',.36,.90),('h',.62,.925),('s',4.46,.935),('s',4.28,.905),('s',4.36,.84),('h',.66,.80)],r=.016,tief=.04,innen='rueck',wand='rueck',
    streifen=[(lambda p:p.buffer(-.010).difference(p.buffer(-.022)).intersection(sg.box(-9,p.bounds[1]+.03,9,9)),'brems',.014),(lambda p:shapely.affinity.scale(p.buffer(-.034),1,.26),'blink',.010)])],
 kz_h=.70,tank=(4.10,.88,.075))
def _li_fugen(k, DLO, WS, PW, mw):
    f = tueren(k, 1.50, 2.54, 3.30, DLO, hk=.18)
    f += [(eck([(0, .125), (.36, .140), (.53, .185), (.62, .45), (.685, .85), (.725, 1.26), (.62, 1.265), (0, 1.175)], .04), PR_O, oben)]
    f += [(eck([(0, .56), (.60, .57), (.63, .66), (.645, .81)], .03), PR_V, hinten), (eck([(.655, 4.75), (.665, 4.45), (.655, 4.12), (.60, 4.02), (0, 4.06)], .06), PR_O, oben)]
    f += [(eck([(.66, .69), (.64, .65), (.58, .60), (.565, .50)], .02), PR_S, sicht), (eck([(4.09, .56), (4.16, .62), (4.28, .66), (4.37, .83)], .02), PR_S, sicht)]
    return f
def _li_anbau(b, k, st):
    for s in (1, -1): spiegel(b, k, 1.75, .985, .865, s)
    if st == 0: griff(b, k, 2.36, .815); griff(b, k, 3.24, .845); wischer(b, k, -.62, .02); wischer(b, k, -.02, .58); p, n = k.pkt('o', 0, 3.0); finne(b, p, n); [auspuff(b, s * .52, .27, 4.78, .036, .10) for s in (1, -1)]
LIMO.update(fugen=_li_fugen, anbau=_li_anbau, innen=dict(vorn=2.40, hinten=3.20, y=.26, brett_t=.52, lehne=.54), raeder=dict(art='viel', felge='felge'))

# ================================================================= Streifenwagen
STREIFE = {**KOMBI, 'name': 'streife', 'streife': 1, 'chrom': 0}
STREIFE['flaechen'] = KOMBI['flaechen'] + [dict(pr=PR_S, poly=sg.box(.70, .25, 4.45, .935), mat='folieS', maske=sicht, nur=['lack']), dict(pr=PR_O, poly=sg.box(-1, .22, .60, 1.10), mat='folieO', maske=lambda V, N: N[:, 1] > .6, nur=['lack']), dict(pr=PR_V, poly=spg([(0, .47), (.63, .47), (.63, .80), (0, .80)], 0), mat='folieH', maske=lambda V, N: N[:, 2] > .3, nur=['lack']), dict(pr=PR_O, poly=sg.box(-1, 2.75, .58, 3.95), mat='folieD', maske=lambda V, N: N[:, 1] > .7, nur=['lack'])]
def blaulicht(b, k, z, breite=1.12):
    """Dachbalken: Fuesse, dunkler Sockel, blaue Hauben links/rechts, Anzeige in der Mitte"""
    p, n = k.pkt('o', 0, z); y = p[1] + .035; b.kasten((-breite / 2, y - .012, z - .13), (breite / 2, y + .018, z + .13), 2, .01)
    for s in (1, -1):
        q, _ = k.pkt('o', .44, z); b.kasten((s * .44 - .04, q[1] - .004, z - .08), (s * .44 + .04, y, z + .08), 2, .008)
        S = []
        for x, f in ((.20, 1.), (.40, 1.), (.50, .94), (.555, .74)): S.append([(s * x, y + .016, z - .135 * f), (s * x, y + .050, z - .128 * f), (s * x, y + .078 * (.7 + .3 * f), z - .085 * f), (s * x, y + .078 * (.7 + .3 * f), z + .085 * f), (s * x, y + .050, z + .128 * f), (s * x, y + .016, z + .135 * f)])
        b.loft(S, M_['blau'], glatt=40, kanal=4. if s > 0 else 5.)
    b.kasten((-.20, y + .014, z - .128), (.20, y + .080, z + .128), 1, .008); b.tafel((0, y + .048, z + .1295), (1, 0, 0), (0, 1, 0), .34, .052, M_['anzeige'], uv=(.0, .5, 1, 1), kanal=6.); b.tafel((0, y + .048, z - .1295), (-1, 0, 0), (0, 1, 0), .34, .052, M_['anzeige'], uv=(.0, .5, 1, 1), kanal=6.)
def _st_anbau(b, k, st):
    _kb_anbau(b, k, st); blaulicht(b, k, 2.62)
    if st == 0:
        for s in (1, -1): p, _ = k.pkt('v', .17, .585); b.kasten((s * .17 - .05, .57, p[2] - .004), (s * .17 + .05, .60, p[2] + .03), M_['blau'], .006, kanal=4. if s > 0 else 5.)
        p, n = k.pkt('o', .30, 4.0); b.rohr([p, p + [0, .30, .05]], [.012, .003], 2, 6)
STREIFE.update(kz_h=.61, anbau=_st_anbau, raeder=dict(art='viel', felge='felge'))

# ================================================================= Transporter
TRANSPORTER = dict(name='transporter', L=5.52, schritt=.34,
 B=[(.22,.93,.80),(.42,1.04,.905),(.78,1.13,.955),(1.08,1.18,.965),(1.38,1.20,.968),(1.72,1.21,.968),(2.05,1.22,.968),(2.7,1.22,.968),(3.5,1.22,.968),(4.3,1.22,.968),(4.95,1.22,.965),(5.25,1.22,.955),(5.36,1.20,.94),(5.39,1.08,.93)],
 C=[(.14,.96,.60),(.38,1.09,.71),(.74,1.215,.79),(1.02,1.31,.84),(1.30,1.60,.845),(1.66,2.03,.825),(1.95,2.27,.805),(2.5,2.40,.795),(3.5,2.43,.795),(4.3,2.43,.795),(4.95,2.415,.79),(5.28,2.37,.78),(5.38,1.85,.85),(5.42,1.13,.87)],
 M=[(.05,.985),(.34,1.13),(.67,1.265),(.91,1.345),(1.19,1.65),(1.56,2.09),(1.88,2.36),(2.45,2.525),(3.5,2.555),(4.3,2.555),(4.95,2.535),(5.33,2.46),(5.43,1.85),(5.46,1.13)],
 W=[(.2,.86),(.42,.94),(.8,.985),(1.2,.99),(5.0,.99),(5.25,.975),(5.5,.93)],U=[(.0,.27),(.5,.25),(.95,.24),(4.4,.24),(4.9,.27),(5.52,.36)],kante_b=[(0,.05),(1.2,.05),(2.2,.12),(5.5,.12)],kante_c=.10,kante_d=.12,krone=2.8,bauch=.012,
 bug=[(.2,.13),(.30,.05),(.42,.012),(.58,.0),(.75,.008),(.90,.035),(1.05,.09)],heck=[(.3,5.44),(.4,5.50),(.55,5.52),(.8,5.49),(1.1,5.475),(1.2,5.47)],pfeil=((.24,2.7),(.09,4.)),achsen=(1.0,4.28),rad=(.345,.225,16),luft=.055,kotfl=.018,
 sicken=[dict(linie=linie((1.2,.80),(5.2,.80)),neig=.05,laenge=.05,unter=.006)], scheibe=(.93,1.86), a_saeule=.05, ws_krumm=.10,
 fenster=dict(z0=1.10,z1=2.36,oben=.10,pfosten=[(1.46,.03,-.30)],r=.05,form=[(1.0,1.0),(2.36,1.0),(2.36,2.6),(1.0,2.6)],rand=.018),
 heckscheibe=dict(z=(5.42,5.35),form=[(.68,1.42),(.70,1.46),(.66,2.10),(.63,2.13)]),
 leuchten=[dict(pr=PR_E,punkte=[('v',.56,.76),('v',.57,.88),('v',.68,.935),('s',.42,.985),('s',.60,1.03),('s',.56,.92),('s',.40,.80),('v',.70,.74)],r=.03,tief=.07,streifen=[(lambda p:p.buffer(-.010).difference(p.buffer(-.024)).intersection(sg.box(-9,-9,9,p.bounds[1]+.12)),'tfl',.020)],linsen=[(.38,.50,.050,dict(mat=13)),(.70,.62,.034,dict(mat=16,kanal=2.))]),
  dict(pr=PR_H,rot=1,punkte=[('h',.80,.80),('h',.80,1.20),('h',.86,1.24),('s',5.38,1.24),('s',5.32,1.20),('s',5.32,.80),('h',.86,.77)],r=.02,tief=.035,innen='rueck',wand='rueck',streifen=[(lambda p:p.buffer(-.014).intersection(sg.box(-9,1.10,9,1.17)),'blink',.008),(lambda p:p.buffer(-.014).intersection(sg.box(-9,.95,9,1.08)),'brems',.008),(lambda p:p.buffer(-.014).intersection(sg.box(-9,.80,9,.87)),'rueckw',.008)])],
 gitter=[dict(poly=spg([(0,.70),(.44,.70),(.50,.78),(.48,.865),(0,.885)],.03),teilung=.045,tief=.05,rand=.014,rmat='kunststoff',mat='kunststoff',laengs=.16),dict(poly=spg([(0,.30),(.58,.30),(.60,.42),(0,.43)],.02),teilung=.04,tief=.05,rand=.01,mat='kunststoff')],
 flaechen=[dict(pr=PR_V,poly=spg([(0,.1),(1.1,.1),(1.1,.63),(.75,.65),(.6,.60),(0,.60)],0),mat='kunststoff',maske=lambda V,N:V[:,2]<.62),dict(pr=PR_V,poly=spg([(0,.1),(1.1,.1),(1.1,.56),(0,.56)],0),mat='kunststoff',maske=lambda V,N:V[:,2]>4.9),
   dict(pr=PR_S,poly=sg.box(.6,.1,5.3,.36),mat='kunststoff',maske=lambda V,N:V[:,0]>.5),dict(pr=PR_S,poly=sg.box(.30,.1,.655,.645),mat='kunststoff',maske=lambda V,N:V[:,0]>.5),dict(pr=PR_S,poly=sg.box(4.84,.1,5.46,.56),mat='kunststoff',maske=lambda V,N:V[:,0]>.5),dict(pr=PR_S,poly=so.unary_union([rund(sg.box(1.42,.60,2.24,.71),.015),rund(sg.box(2.32,.60,3.75,.71),.015),rund(sg.box(4.78,.60,5.28,.71),.015)]),mat='kunststoff',maske=sicht,tief=-.010)],
 kz_v=.50,kz_h=(.36,.72),ohne_innen=0,kante='kunststoff')
def _tr_fugen(k, DLO, WS, PW, mw):
    o = lambda z: float(np.interp(z, k.cs[:, 0], k.cs[:, 1])); zz = np.linspace(1.42, 2.36, 8)
    f = [(LS(weich([(1.36, .40), (1.33, .70), (1.10, .95), (1.06, 1.18), (1.16, 1.32)] + [(z, o(z) - .045) for z in zz] + [(2.38, 1.2), (2.38, .40), (1.36, .40)])), PR_S, sicht)]
    f += [(eck([(2.42, .40), (2.42, 2.28), (3.72, 2.29), (3.80, 1.2), (3.80, .40), (2.42, .40)], .06), PR_S, sicht, .007), (LS([(3.80, 1.30), (5.20, 1.30)]), PR_S, sicht, .012)]
    f += [(eck([(0, .20), (.40, .215), (.62, .27), (.72, .45), (.80, .80), (.845, .985), (.72, 1.0), (0, .90)], .05), PR_O, oben)]
    f += [(LS([(0, .58), (0, 2.36)]), PR_V, lambda V, N: N[:, 2] > .3, .009), (eck([(0, .60), (.75, .60), (.75, 2.28), (0, 2.36)], .10), PR_V, lambda V, N: N[:, 2] > .3, .007)]
    f += [(LS([(1.30, .66), (.62, .66)]), PR_S, sicht)]
    return f
def _tr_anbau(b, k, st):
    for s in (1, -1):
        with b.an(T(s * 1.10, 1.42, 1.34) @ np.diag([s, 1, 1, 1.])):
            b.kasten((-.05, -.17, -.06), (.15, .17, .035), 2, .04, stufen=2 if st == 0 else 1); b.tafel((.05, .03, .0365), (1, 0, 0), (0, 1, 0), .15, .19, 4); b.tafel((.05, -.115, .0365), (1, 0, 0), (0, 1, 0), .15, .07, 4); b.kasten((-.17, -.20, -.03), (.02, -.14, .01), 2, .01)
    if st == 0:
        griff(b, k, 2.24, .98, 2); griff(b, k, 2.54, .98, 2); wischer(b, k, -.75, .02); wischer(b, k, -.0, .72)
        for s in (1, -1):
            for y in (.95, 1.75): p, n = k.pkt('h', .83, y); b.rohr([p + [0, -.06, .012], p + [0, .06, .012]], .014, 2, 6) if s > 0 else b.rohr([p * [-1, 1, 1] + [0, -.06, .012], p * [-1, 1, 1] + [0, .06, .012]], .014, 2, 6)
        p, n = k.pkt('h', .12, 1.05); b.kasten((.06, 1.0, p[2]), (.20, 1.04, p[2] + .03), 2, .01); b.kasten((-.95, .36, 5.44), (.95, .44, 5.60), 2, .02)
def _tr_innen(b, k):
    b.kasten((-.85, .40, 1.1), (.85, .44, 2.7), 9); b.kasten((-.88, .44, 2.60), (.88, 1.45, 2.64), 9); b.kasten((-.76, 1.45, 2.60), (.76, 2.22, 2.64), 9)          # die Trennwand war oben breiter als der Wagen: schwarzer Zacken aussen an der Tuer
    for x in (-.52, .08, .50): sitz(b, x, 2.30, .72, .46, .62, neig=12)
    cockpit(b, .82, 1.30, 1.02, .52); lenkrad(b, -.52, 1.28, 1.02 + .62, .21, 45)
TRANSPORTER.update(fugen=_tr_fugen, anbau=_tr_anbau, innen=_tr_innen, innen_ab=1.0, raeder=dict(art='stahl', felge='felge'))

# ================================================================= Oldie (Zweitakter mit Heckflossen – Silhouette der 60er)
OLDIE = dict(name='oldie', L=3.56, schritt=.26, ohne_wischer=1,
 B=[(.10,.70,.62),(.30,.80,.69),(.60,.84,.715),(.92,.865,.72),(1.10,.875,.72),(1.40,.88,.72),(1.70,.88,.72),(2.05,.885,.72),(2.40,.89,.72),(2.75,.895,.72),(3.02,.90,.715),(3.25,.895,.70),(3.38,.86,.68),(3.44,.80,.66)],
 C=[(.09,.76,.52),(.28,.865,.58),(.58,.905,.605),(.90,.945,.625),(1.08,1.06,.625),(1.33,1.245,.60),(1.52,1.335,.575),(1.95,1.375,.565),(2.35,1.372,.56),(2.70,1.345,.545),(2.95,1.20,.56),(3.16,1.02,.60),(3.36,.92,.60),(3.45,.86,.60)],
 M=[(.06,.79),(.26,.905),(.56,.955),(.88,.985),(1.06,1.10),(1.31,1.29),(1.50,1.385),(1.92,1.43),(2.32,1.43),(2.68,1.40),(2.95,1.245),(3.18,1.05),(3.40,.965),(3.48,.90)],
 W=[(.10,.70),(.30,.735),(.6,.75),(1.0,.752),(2.6,.752),(3.0,.75),(3.3,.735),(3.5,.70)],U=[(.0,.27),(.4,.24),(.75,.22),(2.8,.22),(3.1,.26),(3.56,.32)],
 bug=[(.24,.10),(.30,.04),(.40,.012),(.50,.0),(.60,.008),(.70,.03),(.78,.05)],heck=[(.28,3.46),(.36,3.52),(.48,3.55),(.62,3.55),(.74,3.53),(.86,3.50),(.92,3.48)],pfeil=((.13,2.6),(.10,2.8)),achsen=(.70,2.72),rad=(.29,.145,13),luft=.04,kotfl=.010,
 sicken=[dict(linie=linie((.3,.70),(1.8,.725),(3.4,.76)),neig=.16,laenge=.05,weich=.008,unter=.004)], scheibe=(.94,1.46), a_saeule=.05, chrom=1,
 fenster=dict(z0=1.16,z1=2.98,oben=.05,pfosten=[(2.12,.075,.02),(1.42,.022,-.15)],r=.04),
 heckscheibe=dict(z=(3.12,2.74),flach=1,form=[(.50,1.085),(.53,1.12),(.47,1.33),(.44,1.35)]),
 leuchten=[dict(pr=PR_V,poly=shapely.affinity.scale(sg.Point(.545,.645).buffer(1,quad_segs=10),.095,.105),r=.0,tief=.04,maske=lambda V,N:(N[:,2]<-.2)&(V[:,2]<.6),innen='gehaeuse',wand='chrom',linsen=[(.5,.5,.062,dict(mat=13))]),
  dict(pr=PR_H,rot=1,punkte=[('h',.545,.56),('h',.545,.80),('h',.60,.83),('s',3.40,.82),('s',3.40,.58)],r=.02,tief=.03,innen='rueck',wand='rueck',streifen=[(lambda p:p.buffer(-.008).intersection(sg.box(-9,.72,9,.79)),'blink',.008),(lambda p:p.buffer(-.008).intersection(sg.box(-9,.62,9,.70)),'brems',.008)])],
 gitter=[dict(poly=spg([(0,.50),(.38,.50),(.42,.56),(.40,.70),(0,.72)],.03),teilung=.028,tief=.03,rand=.014,rmat='chrom',mat='chrom',dicke=.34)],
 flaechen=[dict(pr=PR_O,poly=sg.box(-.02,1.55,.60,2.66),mat='lack2',maske=lambda V,N:(N[:,1]>.55)&(V[:,1]>1.2)),dict(pr=PR_S,poly=sg.box(.2,.66,3.45,.695),mat='lack2',maske=sicht,nur=['lack'])],
 kz_v=.315,kz_v_vor=.06,kz_h=.60)
def _ol_fugen(k, DLO, WS, PW, mw):
    A, B = 1.06, 2.10; o = lambda z: float(np.interp(z, k.cs[:, 0], k.cs[:, 1])); zz = np.linspace(1.36, 2.12, 6)
    f = [(LS(weich([(1.6, .28), (A, .28), (A - .01, .8), (1.12, .90), (1.20, 1.02)] + [(z, o(z) - .025) for z in zz] + [(2.15, 1.2), (B, .8), (B, .28), (1.6, .28)])), PR_S, sicht)]
    f += [(eck([(0, .10), (.50, .13), (.56, .30), (.605, .88), (.50, .93), (0, .86)], .05), PR_O, oben)]
    f += [(eck([(0, .52), (.48, .53), (.50, .62), (.51, .80)], .03), PR_V, hinten), (eck([(.51, 3.5), (.53, 3.3), (.53, 3.17), (.48, 3.14), (0, 3.17)], .04), PR_O, oben)]
    return f
def _ol_anbau(b, k, st):
    # Chrom-Stossstangen mit Hoernern, Zierleisten, Tuergriffe, Spiegel auf der Tuer, Endrohr
    for ve in (1, 0):
        P = []
        for x in np.linspace(-.76, .76, 13): p, n = k.pkt('v' if ve else 'h', min(abs(x), .60), .43); f = max(0, abs(x) - .60); P.append([x * .99, .43, (p[2] - .055 + f * .9) if ve else (p[2] + .055 - f * .9)])
        P = np.array(P); S = [[p + [0, e * .052, d * (-1 if ve else 1)] for e, d in ((-1, -.01), (-.85, .012), (-.3, .022), (.3, .022), (.85, .012), (1, -.01), (.5, -.002), (-.5, -.002))] for p in P]; b.loft(S, 4, glatt=50)
        for s in (1, -1): b.kasten((s * .36 - .022, .355, (P[6][2] - .034) if ve else (P[6][2] - .03)), (s * .36 + .022, .515, (P[6][2] + .03) if ve else (P[6][2] + .034)), 4, .014)
    for s in (1, -1):
        p, n = k.pkt('s', 1.22, .93); b.rohr([(s * p[0], .90, 1.22), (s * (p[0] + .05), .96, 1.21)], .008, 4, 6)
        with b.an(T(s * (p[0] + .085), .99, 1.20, ry=90)): b.dreh([(-.02, .0), (-.018, .035), (0, .052), (.012, .054), (.014, .050)], 4, 18, hart=60); 
        b.tafel((s * (p[0] + .085), .99, 1.2145), (1, 0, 0), (0, 1, 0), .07, .07, 4)
        if st == 0: [b.kasten(*( (s * (k.pkt('s', 2.0, .80)[0][0] + .012) - .008, .79, 1.93), (s * (k.pkt('s', 2.0, .80)[0][0] + .012) + .008, .806, 2.06)), 4, .004)]
        lampe_z = k.pkt('v', .545, .50)[0]; b.kasten((s * .545 - .055, .50, lampe_z[2] - .012), (s * .545 + .055, .528, lampe_z[2] + .02), 16, .006, kanal=2. if s > 0 else 1.)
    if st == 0: wischer(b, k, -.50, -.05); wischer(b, k, .05, .50); auspuff(b, -.42, .24, 3.52, .018, .12, 30); p, n = k.pkt('o', .0, 3.3); b.rohr([(.60, .90, .82), (.62, 1.55, .92)], [.004, .002], 4, 5)
OLDIE.update(fugen=_ol_fugen, anbau=_ol_anbau, innen=dict(vorn=1.98, hinten=2.72, y=.28, x=.30, lehne=.46, brett=.86, breit=.62, brett_t=.34), raeder=dict(art='kappe', felge='chrom'))
