"""MOTORBAENDER (0.2.2, zweiter Durchgang): je Motorsatz EINE Datei aus echten, am Stueck gelassenen Umdrehungen mit 1000 Werten je Umdrehung (QOA, klein).
Jedes Band (Last x Drehzahl) kommt aus genau einer Aufnahme. Alle paar Umdrehungen liegt eine Nahtstelle: dort sind alle Stuecke des Bandes auf 1-4 ms gleich,
das Spiel (scripts/audio/motor_stimmen.gd) springt an diesen Stellen in zufaelliger Folge -> nie dieselbe Schleife, nie zwei Aufnahmen uebereinander.
Aufruf:  TONROH=<Ordner> TONCACHE=<Ordner> TONZIEL=<Ordner> python3 synth_audio_band.py [satz ...]  |  glatt [satz ...]  |  tabelle      Quellen: docs/QUELLEN.md"""
import json, zlib
from scipy import ndimage
import synth_audio_echt as E
from synth_audio_echt import *
from synth_audio_echt import _passt, _blende
S = 1000; REF = 12.5; STUFEN = [round(1000 * 1.165 ** k / 10) * 10 for k in range(18)]          # 1000 ... 13400
KL = {"zug": 0, "teil": 1, "schub": 2, "leer": 3}
E.Q.update(
 v50=dict(nr=198611, ber=[(0, 3.3, 40, 170), (5.6, 8.0, 40, 170)], hp=60),                       # dieselbe alte 50er wie end50, faehrt vorbei und schaltet
 ktm=dict(nr=192396, ber=[(.6, 7.1, 90, 250)], hp=60), ktm2=dict(nr=192387, ber=[(.5, 2.7, 70, 260)], hp=60),
 mop=dict(nr=54901, ber=[(1, 17, 50, 160)], hp=50), kop=dict(nr=168768, ber=[(1, 9, 60, 180)], hp=60),
 crmf=dict(nr=148868, ber=[(0, 32, 14, 180)], hp=45), crmp=dict(nr=148862, ber=[(1, 8, 40, 200)], hp=60), crmp2=dict(nr=148854, ber=[(1, 11, 40, 200)], hp=60))
# Standgas am Stueck: Aufnahme, Abschnitte (s), echte Drehzahl, hp
LEER = {"sims": (378347, [(.15, 6.0)], 1650, 60), "end50": (198613, [(33.2, 42.6)], 1285, 40), "v50": (198611, [(8.7, 13.3)], 1230, 60), "gpr": (127592, [(35.5, 43.5), (49.2, 52.6)], 1500, 45), "px": (158891, [(24.2, 33.8)], 1080, 40),
        "etz": (414263, [(1.6, 7.1)], 1150, 30), "crm": (148855, [(19.0, 21.4)], 1500, 35), "dtr": (175964, [(4.4, 8.6), (31.5, 33.7)], 1500, 40), "schw1": (488696, [(2.6, 3.4), (15.7, 16.5)], 2000, 40), "kleine": ("sse_small", [(.4, 2.6), (3.4, 14.0)], 1560, 45)}
NB = {("zug", "teil"): .15, ("zug", "schub"): .6, ("schub", "teil"): .12, ("schub", "zug"): .8, ("teil", "schub"): .14, ("teil", "zug"): .12}
SEK = {"zug": 1.5, "teil": 1.5, "schub": 1.2}
# Satz: Quellen je Last (beste zuerst), Tonhoehe (Aufnahme x Wert), hoechste Drehzahl, Klangregler
SATZ = {
 "s51":        dict(zug=["v50", "schw1", "schw2", "end50"], teil=["v50", "schw1", "schw2", "mop"], schub=["v50", "schw1", "end50"], leer="v50", form=1., bis=8700, art="serie"),
 "schwalbe":   dict(zug=["schw1", "schw2"], teil=["schw2", "schw1"], schub=["schw1", "schw2"], leer="end50", form=1.0, bis=8700, art="serie"),
 "80_stock":   dict(zug=["schw1", "sims2", "schw2", "mop"], teil=["mop", "schw1", "schw2"], schub=["schw1", "end50"], leer="end50", form=.94, bis=8700, art="serie"),
 "125_stock":  dict(zug=["etz", "px", "dtr"], teil=["px", "dtr"], schub=["etz", "px", "dtr"], leer="etz", form=1.05, bis=8700, art="serie"),
 "50_sport":     dict(zug=["v50", "end50", "sr50"], teil=["v50", "end50", "sr50"], schub=["end50", "v50"], leer="end50", form=1.02, bis=10500, art="sport"),
 "80_sport":     dict(zug=["sr50", "end50", "cr85"], teil=["sr50", "end50", "cr85"], schub=["sr50", "end50", "cr85"], leer="v50", form=0.96, bis=10500, art="sport"),
 "125_sport":    dict(zug=["px", "dtr", "cr85"], teil=["px", "dtr", "cr85"], schub=["px", "dtr", "cr85"], leer="px", form=1.05, bis=10500, art="sport"),
 "50_resonanz":  dict(zug=["v50", "cr85", "ktm", "sr50"], teil=["v50", "cr85", "ktm", "sr50"], schub=["v50", "cr85", "ktm", "sr50"], leer="v50", form=1.05, bis=13500, art="resonanz"),
 "80_resonanz":  dict(zug=["cr85", "gpr"], teil=["cr85", "gpr"], schub=["cr85", "gpr"], leer="gpr", form=1.0, bis=13500, art="resonanz"),
 "125_resonanz": dict(zug=["crmf", "dtr", "cr85"], teil=["crmf", "dtr", "cr85"], schub=["crmf", "dtr", "cr85"], leer="crm", form=0.98, bis=13500, art="resonanz"),
 "50_doppel":    dict(zug=["end50", "gpr", "cr85"], teil=["end50", "gpr", "cr85"], schub=["end50", "gpr", "cr85"], leer="end50", form=1.0, bis=12000, art="doppel"),
 "80_doppel":    dict(zug=["sr50", "cr85", "gpr"], teil=["sr50", "cr85", "gpr"], schub=["sr50", "cr85", "gpr"], leer="gpr", form=0.97, bis=12000, art="doppel"),
 "125_doppel":   dict(zug=["dtr", "crmf", "cr85"], teil=["dtr", "crmf", "cr85"], schub=["dtr", "crmf", "cr85"], leer="dtr", form=1.03, bis=12000, art="doppel"),
 "50_offen":     dict(zug=["mop", "kop", "ktm", "cr85"], teil=["mop", "kop", "ktm", "cr85"], schub=["mop", "cr85", "gpr"], leer="gpr", form=1.08, bis=12000, art="offen"),
 "80_offen":     dict(zug=["crmp2", "crmp", "ktm", "cr85"], teil=["crmp2", "crmp", "ktm", "cr85"], schub=["crmp", "crmp2", "cr85"], leer="crm", form=1.06, bis=12000, art="offen"),
 "125_offen":    dict(zug=["crmp", "cs", "crm", "cr85"], teil=["crmp", "cs", "crm", "cr85"], schub=["crmp", "cs", "crm", "cr85"], leer="etz", form=0.98, bis=12000, art="offen"),
 "50_titan":     dict(zug=["ktm", "ktm2", "gpr", "cr85"], teil=["ktm", "ktm2", "gpr", "cr85"], schub=["gpr", "cr85", "ktm"], leer="gpr", form=1.08, bis=13500, art="titan"),
 "80_titan":     dict(zug=["ktm2", "cs", "cr85"], teil=["ktm2", "cs", "cr85"], schub=["cr85", "cs"], leer="gpr", form=1.02, bis=13500, art="titan"),
 "125_titan":    dict(zug=["cs", "crmf", "cr85"], teil=["cs", "crmf", "cr85"], schub=["cs", "crmf", "cr85"], leer="crm", form=0.97, bis=13500, art="titan"),
 "beta_stock":   dict(zug=["gpr", "cr85", "end50"], teil=["gpr", "end50", "cr85"], schub=["gpr", "end50", "cr85"], leer="gpr", form=1.0, bis=10500, art="beta"),
 "beta_renn":    dict(zug=["gpr", "ktm", "cr85"], teil=["gpr", "ktm", "cr85"], schub=["gpr", "ktm", "cr85"], leer="gpr", form=1.04, bis=13500, art="betarenn"),
}
def klarheit(q):
    """je Fenster: wie weit das Rauschen zwischen den Zuendlinien unter den Linien liegt (dB). Verwaschene Stellen (Wind, Strasse, weit weg) werden seltener genommen"""
    if not hasattr(q, "klar"):
        q.klar = []
        for f in q.fenster:
            y = q.hole(f[0], f[1], int(f[2] * 256), 256); X = np.abs(np.fft.rfft(y * np.hanning(len(y)), 4 * len(y))) ** 2; o = np.arange(len(X)) / (4 * len(y) / 256); e = lambda c: X[np.abs(o - c) < .13].sum(); q.klar.append(10 * np.log10(sum(e(k + .5) for k in range(1, 12)) / sum(e(k) for k in range(1, 12)) + 1e-9))
    return q.klar
def wahl(namen, r, cls, form, need, vor=""):
    """beste Fenster aus EINER Aufnahme, moeglichst am Stueck"""
    best = None
    for k, n in enumerate(namen):
        q = quelle(n); F = q.fenster; K = np.zeros(len(F)); kl = klarheit(q)
        for i, f in enumerate(F):
            d = abs(np.log(f[3] * form / r)); c = "schub" if f[4] == "leer" else f[4]; K[i] = d + 5 * max(0, d - .11) + (0 if c == cls else NB[(cls, c)]) + 2 * f[7] + (.15 if cls == "schub" else 1.) * q.unruhe[id(f)] + (.006 if cls == "schub" else .02) * float(np.clip(kl[i] + 20, 0, 16))
        nb = [[j for j in (i - 1, i + 1) if 0 <= j < len(F) and F[j][0] == F[i][0] and abs(F[j][1] - F[i][1]) < 1.6 * max(F[i][2], F[j][2])] for i in range(len(F))]
        G = np.array([.55 * K[i] + .45 * (np.mean([K[j] for j in nb[i]] + [K[i]] * (2 - len(nb[i]))) + .08 * (2 - len(nb[i]))) for i in range(len(F))]); o = np.argsort(G); tot = 0; w = []
        for i in o:
            if w and (tot >= need or (G[i] > G[o[0]] + .28 and tot > need * .35)): break
            w.append(i); tot += F[i][2]
        if not w: continue
        note = np.average([G[i] for i in w], weights=[F[i][2] for i in w]) + .07 * k + .35 * max(0, 1 - tot / (.6 * need)) - (.14 if n == vor else 0)          # lieber dieselbe Aufnahme wie das Nachbarband: sonst springt die Klangfarbe beim Stufenwechsel
        if best is None or note < best[0]: best = (note, n, sorted(w), tot)
    note, n, w, tot = best; F = quelle(n).fenster; L = []
    for i in w:
        f = F[i]
        if L and L[-1][0] == f[0] and abs(L[-1][1] + L[-1][2] - f[1]) < .01: L[-1][2] += f[2]
        else: L.append([f[0], f[1], f[2]])
    return n, L, note, float(np.average([F[i][3] for i in w], weights=[F[i][2] for i in w])), tot
def kreisfrei(y, M, rev, r, stark=.8):
    """langsame Schwankung (Wind, Entfernung) glaetten; Zuendung zu Zuendung bleibt"""
    e = (y[:rev * M].reshape(rev, M) ** 2).mean(1); g = gaussian_filter1d(e, max(1.5, .09 * r / 60), mode="nearest"); g = np.maximum(g, 1e-9) ** (-.5 * stark); return y * np.interp(np.arange(len(y)) / M, np.arange(rev) + .5, g)
def eben(y, fs, r, stark=.9):
    """Klangfarbe im Band ruhig halten: je Oktave ab 400 Hz folgt der Pegel dem Mittel des ganzen Bandes. In den Aufnahmen faehrt das Moped vorbei oder dreht den Auspuff weg, die Hoehen fallen dann
    um 8 dB. Beim Sprung an eine fruehere Naht hoerte man das bei gleichem Gas als harte Stufe. Gerechnet mit einem gleitenden Mittelwert (Median, haelt Kanten scharf) ueber mindestens 6 Umdrehungen: Zuendung zu Zuendung bleibt echt"""
    n = max(64, int(.022 * fs) // 4 * 4); h = n // 4; f, t, X = signal.stft(y, fs, nperseg=n, noverlap=n - h); c = np.array([500., 900, 1500, 2400, 3700, 5400, 7600]); c = c[c * 1.3 < fs / 2]
    if len(c) < 2 or X.shape[1] < 12: return y
    m = int(max(.13, 6 * 60. / r) * fs / h) // 2 * 2 + 1; m = min(m, X.shape[1] // 3 * 2 - 1); G = []
    for k in c: e = 10 * np.log10((np.abs(X[(f > k / 1.3) & (f <= k * 1.3)]) ** 2).sum(0) + 1e-9); e = ndimage.median_filter(e, m, mode="nearest"); G.append(np.clip(stark * (np.mean(e) - e), -13, 10))
    G = gaussian_filter1d(gaussian_filter1d(np.array(G), .6, axis=0), 1., axis=1); lf = np.log(np.maximum(f, 1)); H = np.array([np.interp(lf, np.log(np.concatenate([[330.], c])), np.concatenate([[0.], G[:, i]])) for i in range(G.shape[1])]).T
    u = signal.istft(X * db(H), fs, nperseg=n, noverlap=n - h)[1]; u = np.concatenate([u, np.zeros(max(0, len(y) - len(u)))])[:len(y)]; return u
def tiefpass(y, fs, fc):
    X = np.fft.rfft(y); f = np.fft.rfftfreq(len(y), 1 / fs); return np.fft.irfft(X * np.clip((fc * 1.06 - f) / (fc * .1), 0, 1), len(y))
def band_roh(namen, r, cls, form, sek, vor=""):
    q = max(1, round(.085 * r / 60)); K = max(6, round(sek * r / 60 / q)); c = max(1, round(.045 * r / 60)); n, L, note, quell, tot = wahl(namen, r, cls, form, (K + 2) * q, vor); u = quelle(n)
    m = 4 if r < 1400 else 2 if r < 2800 else 1; M = S * m; L = sorted(L, key=lambda l: -l[2]); y = None
    for sg, r0, l in L:
        lo, hi = u.rand(sg); a = max(lo, r0 - c * .5); b = min(hi, r0 + l + c * .5 + 1.2)
        if b - a < q + c + 1.2: continue
        z = u.hole(sg, a, int((b - a) * M), M); e = np.std(z); z = z / (e + 1e-9)
        if y is None: y = z; continue
        cc = c * M; j, rho = _passt(y[-cc:], z[:cc + M], M); z = z[j:]; y = np.concatenate([y[:-cc], _blende(y[-cc:], z[:cc], rho), z[cc:]])
    if y is None: return None
    rev = len(y) // M; y = kreisfrei(y, M, rev, r); fs = M * r / 60.; y = tiefpass(y, fs, min(15500., .47 * S * r / 60.))[::m]; X = np.fft.rfft(y); f = np.fft.rfftfreq(len(y), 60. / (S * r)); y = np.fft.irfft(X * hp(f, max(38., .5 * r / 60), 3), len(y))
    return dict(cls=cls, r=r, q=q, y=y / y.std(), aus=n, note=round(float(note), 2), quell=int(quell * form), rev=len(y) // S, laeufe=len(L))
def leerlauf(n, r=1400):
    """Standgas am Stueck in seinem echten Tempo; Naehte in den stillen Luecken kurz vor einer Zuendung"""
    nr, ab, echt, h = LEER[n]; fs = S * r / 60.; x = lade(nr); T = []; O = 0; naht = []
    for a, b in ab:
        z = but(x[int(a * SR):int(b * SR)], h, "high", 3); t = np.arange(int((b - a) * fs * r / max(r, min(echt, r * 1.12)) * min(echt, r * 1.12) / r)) * SR / fs; z = tiefpass(np.pad(z, 200), SR, .47 * fs); y = map_coordinates(z, [np.minimum(t + 200, len(z) - 1)], order=3); y = y / y.std()
        e = np.sqrt(gaussian_filter1d(y * y, .002 * fs)); e2 = gaussian_filter1d(e, .008 * fs); p = [i for i in range(int(.05 * fs), len(y) - int(.06 * fs), 25) if e2[i] == e2[max(0, i - int(.03 * fs)):i + int(.03 * fs)].min() or e2[i] <= e2[max(0, i - int(.03 * fs)):i + int(.03 * fs)].min() * 1.02]
        nn = []
        for i in p:
            if not nn or i - nn[-1] > .11 * fs: nn.append(i)
        g = np.array([e2[i] for i in nn]); nn = [i for i, v in zip(nn, g) if v <= np.percentile(g, 75)]; naht += [O + i for i in nn]; T.append(y); O += len(y)
    y = np.concatenate(T); return dict(cls="leer", r=r, q=0, y=y, aus=n, note=0., quell=echt, rev=len(y) // S, naht=naht, laeufe=len(ab))
def naehte(b):
    """Nahtstellen setzen: ruhigste Kurbelstellung, dort laufen alle Stuecke kurz durch dieselbe echte Stelle"""
    y = b["y"]; fs = S * b["r"] / 60.
    if b["cls"] == "leer": P = b["naht"]; bt, bh = int(.004 * fs), int(.0012 * fs)
    else:
        k = gaussian_filter1d(y, 3); h = (y - gaussian_filter1d(y, max(2, .0006 * fs))) ** 2 + .35 * (np.gradient(k) / (np.std(np.gradient(k)) + 1e-9) * .3) ** 2; rev = len(y) // S; m = gaussian_filter1d(h[:rev * S].reshape(rev, S).mean(0), max(4, .0007 * fs), mode="wrap"); p0 = int(m.argmin()); q = b["q"]; P = list(range(p0 if p0 > .15 * S else p0 + S, len(y) - S - int(.3 * S), q * S)); bt, bh = min(int(.005 * fs), int(.3 * S)), max(6, min(int(.0010 * fs), int(.12 * S)))
    lo = gaussian_filter1d(y, .00035 * fs); hi = y - lo; w = min(bt, P[0], len(y) - P[-1] - 1); st = np.array([lo[p - w:p + w + 1] for p in P]); ref = int(np.argmin(((st - st.mean(0)) ** 2).sum(1))); rl = lo[P[ref] - w:P[ref] + w + 1].copy(); v = min(bh, w); rh = hi[P[ref] - v:P[ref] + v + 1].copy()
    def h(n): t = np.abs(np.arange(-n, n + 1)); return np.where(t <= 3, 1., .5 + .5 * np.cos(np.pi * np.clip((t - 3) / (n - 3), 0, 1)))
    for p in P: lo[p - w:p + w + 1] += (rl - lo[p - w:p + w + 1]) * h(w); hi[p - v:p + v + 1] += (rh - hi[p - v:p + v + 1]) * h(v)
    b["y"] = lo + hi; b["P"] = P; return b
def regler2(art, f, h=1.):
    """Eigenart der Auspuffart. h = Groesse des Motors (50 cm3 = 1): groesserer Hubraum und laengeres Rohr ruecken alle Betonungen nach unten"""
    if art == "serie": return bell(f, 240 * h, 2.5, .8) * bell(f, 3400, -1.5, 1) * lp(f, 11000, 1)
    if art == "sport": return bell(f, 230 * h, 3., .7) * bell(f, 1700 * h, 3., .8) * bell(f, 620 * h, -2., .8)                                          # kurzer Daempfer: Bass und Naeseln
    if art == "resonanz": return bell(f, 680 * h, 4., .8) * bell(f, 2900 * h, 5., .7) * bell(f, 1500 * h, -2.5, .8)                                       # Birne: singt im Rohr, spitzer Gegenkonus
    if art == "beta": return bell(f, 330, 4., .7) * bell(f, 1200, -4., .9) * bell(f, 2300, 2., .8) * lp(f, 6500, 1)                                       # Enduro-50er mit grossem Serientopf
    if art == "betarenn": return bell(f, 900, 5., .8) * bell(f, 3700, 6., .7) * bell(f, 260, -3., .8)
    if art == "doppel": return bell(f, 190 * h, 4.5, .6) * np.abs(1 + .62 * np.exp(-2j * np.pi * f * .0011 / h)) / 1.3 * bell(f, 3200, -2., .8)       # zwei Rohre: das zweite kommt 1,1 ms spaeter (50 cm3)
    if art == "offen": return bell(f, 170 * h, 5., .7) * bell(f, 1300 * h, 3.5, .9) * shelf(f, 3500, 2.5) * bell(f, 480 * h, -2., .8)                    # kurzes Rohr: bruellt, viel Druck und Zischen
    if art == "titan": return bell(f, 420 * h, -3., .8) * bell(f, 3700 * h ** .5, 6., .7) * shelf(f, 5000, 4.)                                            # duennes Blech: hell und metallisch
    return 1.
def terz(x, fs):
    """Pegel je Terz; was die Rate nicht mehr hergibt, wird mit dem letzten gueltigen Wert aufgefuellt"""
    P = np.abs(np.fft.rfft(x)) ** 2; f = np.fft.rfftfreq(len(x), 1 / fs); c = np.concatenate([[0], np.cumsum(P)]); a = np.searchsorted(f, FB / 2 ** .5); b = np.maximum(a + 1, np.searchsorted(f, FB * 2 ** .5)); gut = FB * 2 ** .5 < .47 * fs; v = np.array([10 * np.log10((c[q] - c[p]) / (q - p) + 1e-12) if g else np.nan for p, q, g in zip(a, b, gut)]); v[~gut] = v[gut][-1]; return v, gut
def baue(n):
    s = SATZ[n]; hub = {"80": .82, "125": .66}.get(n.split("_")[0], 1.); stufen = [r for r in STUFEN if r <= s["bis"]]; R = []
    for cls in ("zug", "teil", "schub"):
        vor = ""
        for r in stufen:
            if cls != "zug" and r < 1500: continue
            b = band_roh(s[cls], r, cls, s["form"], SEK[cls] * (1.3 if 3000 < r < 7500 else 1.) * (1.7 if s["art"] == "serie" and cls != "schub" and 5000 < r < 7600 else 1.), vor)
            if b is None or abs(np.log(b["quell"] / r)) > .2: continue                    # keine echte Aufnahme in der Naehe: Band weglassen, das Nachbarband uebernimmt
            R.append(b); vor = b["aus"]
    # Klangfarbe benachbarter Baender angleichen, Auspuffregler
    for b in R: v, b["g"] = terz(b["y"], S * b["r"] / 60.); m = FB < 6000; b["b"] = v - v[m].mean()
    for b in R:
        W = np.array([np.exp(-(np.log(b["r"] / c["r"]) / .3) ** 2) * (1. if c["cls"] == b["cls"] else .3) for c in R]); G = np.array([c["g"] for c in R]) * W[:, None]; soll = (G * np.array([c["b"] for c in R])).sum(0) / np.maximum(G.sum(0), 1e-6); d = np.clip(gaussian_filter1d(soll - b["b"], 1.2) * .85, -15, 7); fs = S * b["r"] / 60.; f = np.fft.rfftfreq(len(b["y"]), 1 / fs)
        ob = b["g"]; b["y"] = np.fft.irfft(np.fft.rfft(b["y"]) * db(np.interp(np.log(np.maximum(f, 1)), np.log(FB[ob]), d[ob])) * regler2(s["art"], f, hub), len(b["y"])); b["y"] = eben(b["y"], fs, b["r"])
    # Kurbelstellung angleichen (Kette): ueberblendet wird dann Schlag auf Schlag
    def bild(b): y = b["y"]; k = len(y) // S; return signal.resample(y[:k * S].reshape(k, S).mean(0), 256)
    zug = [b for b in R if b["cls"] == "zug"]; ket = [(b, a) for a, b in zip(zug[:-1], zug[1:])] + [(b, min(zug, key=lambda c: abs(np.log(c["r"] / b["r"])))) for b in R if b["cls"] != "zug"]
    for b, a in ket: c = np.fft.irfft(np.fft.rfft(bild(a)) * np.conj(np.fft.rfft(bild(b))) * (np.arange(129) < 20), 256); v = int(round(c.argmax() / 256 * S)) % S; b["y"] = b["y"][(S - v) % S:]          # vorn abschneiden statt drehen: bleibt am Stueck
    if s.get("leer"):
        b = leerlauf(s["leer"]); f = np.fft.rfftfreq(len(b["y"]), 60. / (S * b["r"])); b["y"] = np.fft.irfft(np.fft.rfft(b["y"]) * regler2(s["art"], f, hub), len(b["y"])); R.append(b)
    return schreibe(n, R)
def schreibe(n, R):
    out = []; o = 0; tab = []
    for b in R:
        fs = S * b["r"] / 60.; naehte(b); y = norm(b["y"], int(fs)) if fs > 9000 else b["y"] * .12 / b["y"].std(); y = y[:b["P"][-1] + S + S // 4]; pad = -len(y) % S; y = np.concatenate([y, np.zeros(pad)]); P = [o + p for p in b["P"]]; gleich = b["cls"] != "leer"
        tab.append([KL[b["cls"]], b["r"], P[0] if gleich else P, b["q"] * S, len(P)]); out.append(y); o += len(y)
    y = np.concatenate(out + [np.zeros(16 * S)]); ziel = os.environ["TONZIEL"]; p = os.path.join(ziel, "band_%s.wav" % n); t = p + ".neu.wav"; write_wav(t, y, int(S * REF), import_mode=2); os.replace(t, p); os.replace(t + ".import", p + ".import") if not os.path.exists(p + ".import") else os.remove(t + ".import")
    json.dump(dict(park=o, b=tab, aus=[[b["cls"], b["r"], b["aus"], b["quell"], b["note"], len(b["P"]), b["laeufe"]] for b in R]), open(os.path.join(ziel, "band_%s.json" % n), "w")); return n, R, len(y)
def glaetten(n, mal=2):
    """fertigen Satz nachziehen: ab 300 Hz folgt die Klangfarbe der Drehzahl fliessend (zwei Durchgaenge). Sonst hoert man beim Wechsel von einer Aufnahme zur naechsten einen Sprung im Zischen und Singen"""
    ziel = os.environ["TONZIEL"]; pj = os.path.join(ziel, "band_%s.json" % n); d = json.load(open(pj))
    if d.get("glatt"): return
    pw = os.path.join(ziel, "band_%s.wav" % n); y, sr = read_wav(pw); y = (y if y.ndim == 1 else y.mean(1)).copy(); o = 0; B = []
    for kl, r, P, q, k in d["b"]:
        a = P if isinstance(P, int) else P[0]; e = (P + q * (k - 1)) if isinstance(P, int) else P[-1]; ende = o + int(np.ceil((e + S + S // 4 - o) / S)) * S; v, g = terz(y[a:e], S * r / 60.); m = (FB > 150) & (FB < 2600); B.append(dict(kl=kl, r=r, o=o, e=ende, v=v - 10 * np.log10(np.mean(db(2 * v[m]))), g=g)); o = ende
    assert o == d["park"], (n, o, d["park"])
    for b in B:
        if b["kl"] == 3: continue
        W = np.array([0. if c["kl"] == 3 else np.exp(-(np.log(b["r"] / c["r"]) / .5) ** 2) * (1. if c["kl"] == b["kl"] else .5 if 2 not in (b["kl"], c["kl"]) else .2) for c in B]); G = np.array([c["g"] for c in B]) * W[:, None]
        soll = (G * np.array([c["v"] for c in B])).sum(0) / np.maximum(G.sum(0), 1e-6); k = np.clip(gaussian_filter1d(soll - b["v"], .8) * .95, -9, 9) * np.clip((np.log2(FB) - np.log2(260)) / .8, 0, 1); z = y[b["o"]:b["e"]]; f = np.fft.rfftfreq(len(z), 60. / (S * b["r"])); g = b["g"]
        u = np.fft.irfft(np.fft.rfft(z) * db(np.interp(np.log(np.maximum(f, 1)), np.log(FB[g]), k[g])), len(z)); y[b["o"]:b["e"]] = u * z.std() / u.std()
    for kl, r, P, q, k in d["b"]:                                                             # Nahtstellen wieder genau gleich machen (der Filter hat sie um ein paar Prozent verzogen)
        if kl == 3: continue
        w = min(int(.0025 * S * r / 60), q // 5, P if P else 1); h = np.clip(1.6 * np.hanning(2 * w), 0, 1); J = [P + j * q - w for j in range(k)]; M = np.mean([y[i:i + 2 * w] for i in J], 0)
        for i in J: y[i:i + 2 * w] += h * (M - y[i:i + 2 * w])
    write_wav(pw + ".neu.wav", y, int(sr), import_mode=2); os.replace(pw + ".neu.wav", pw); os.path.exists(pw + ".neu.wav.import") and os.remove(pw + ".neu.wav.import"); d["glatt"] = mal <= 1; json.dump(d, open(pj, "w")); mal > 1 and glaetten(n, mal - 1)
# --- E Ride -------------------------------------------------------------------------------------------------------------------
E_VOLL = 37.14 * 60                              # Drittelumdrehungen des Radmotors je Minute bei voller Fahrt: alle starken Linien der Aufnahme sind Vielfache davon
def spur_e(x, fs, t0, t1, ra, rb):
    """Tempo gegen den Dauerlauf (ra..rb = 1), ueber die Verschiebung des ganzen Klangbilds auf der Tonleiter"""
    lf = np.geomspace(60, 9000, 1600); d = np.log(lf[1] / lf[0]); w = 2048
    def B(t):
        i = max(w // 2, int(t * fs)); y = x[i - w // 2:i + w // 2]; y = np.pad(y, (0, w - len(y))); X = np.abs(np.fft.rfft(y * np.hanning(w), 8 * w)); v = 20 * np.log10(np.interp(lf, np.arange(len(X)) * fs / (8 * w), X) + 1e-6); return np.maximum(v - signal.medfilt(v, 151), 0)
    ref = np.mean([B(t) for t in np.arange(ra, rb, .05)], 0); O = []
    for ts in (np.arange(ra, t0, -.03), np.arange(rb, t1, .03)):
        k0 = 0
        for t in ts:
            v = B(t); ks = range(max(0, k0 - 4), k0 + 30); c = [np.dot(ref[k:], v[:len(v) - k]) / np.sqrt((ref[k:] ** 2).sum() * (v[:len(v) - k] ** 2).sum() + 1e-9) for k in ks]; k0 = ks[int(np.argmax(c))]; O.append((t, float(np.exp(-k0 * d))))
    O += [(t, 1.) for t in np.arange(ra + .03, rb, .03)]; return np.array(sorted(O))
def phasenfest(x, fs, a, b, linie, je):
    """Abschnitt auf feste Zahl Werte je Umlauf bringen: Phase der staerksten Linie (Hz), je = Umlaeufe der Linie auf S Werte"""
    y = x[int(a * fs):int(b * fs)]; X = np.fft.fft(y); f = np.fft.fftfreq(len(y), 1 / fs); z = np.fft.ifft(X * np.exp(-((f - linie) / (.06 * linie)) ** 2)); ph = np.unwrap(np.angle(z)) / (2 * np.pi); ph = gaussian_filter1d(ph, .02 * fs); ph -= ph[0]; u = ph / je; n = int(u[-1] * S) - 2; t = np.interp(np.arange(n) / S, u, np.arange(len(y))); return map_coordinates(y, [t], order=3)
def baue_e():
    """E Ride: echter Radnabenmotor (697379), im Dauerlauf 4,6 s am Stueck. Je Tempo bekommt er die Klangfarbe, die er in der Aufnahme beim Anfahren (Zug) und beim Ausrollen (Schub) wirklich hatte.
    Dazu das Surren eines echten Planetengetriebes unter Last (199929), fest an die Drehzahl gekoppelt"""
    x, fs = read_wav(os.path.join(ROH, "697379/a.wav")); x = x if x.ndim == 1 else x.mean(1); T1 = spur_e(x, fs, .2, 9.6, 3., 7.2); T2 = spur_e(x, fs, 12.3, 18.6, 14., 17.)
    def farben(auf, r):
        P = []
        for T, m in ((T1, 5.), (T2, 15.5)):
            for t, q in T:
                if abs(np.log(q / r)) < .12 and (t < m) == auf and (q < .985 or r > .95): y = x[max(0, int((t - .045) * fs)):int((t + .045) * fs)]; P.append(np.abs(np.fft.rfft(y * np.hanning(len(y)), 8192)) ** 2)
        if len(P) < 2: return None
        P = np.mean(P, 0); f = np.arange(len(P)) * fs / 8192; return np.array([10 * np.log10(P[(f >= c / 1.19) & (f < c * 1.19)].mean() + 1e-12) for c in FE])
    FE = np.geomspace(90, 11000, 24); u = phasenfest(x, fs, 2.75, 7.25, 74.3, 2); b2, fb = read_wav(os.path.join(ROH, "199929/a.wav")); g = b2 if b2.ndim == 1 else b2.mean(1)
    G = np.abs(signal.stft(g, fb, nperseg=4096, noverlap=3584)[2]); tg = np.arange(G.shape[1]) * 512 / fb; fg = np.arange(G.shape[0]) * fb / 4096; ber = (fg > 5000) & (fg < 6400); k = (tg > 7.1) & (tg < 8.0); L = fg[ber][G[ber][:, k].argmax(0)]; linie = float(np.median(L)); a, e = 7.1, 8.0
    gz = phasenfest(g, fb, a, e, linie, linie / 37.14 / (linie / 4300.)); gz = gz[:len(gz) // S * S]; X = np.fft.rfft(gz); o = np.fft.rfftfreq(len(gz), 1. / S); zo = 4300 / 37.14; X *= np.exp(-((o - zo) / 16.) ** 2) + .55 * np.exp(-((o - zo / 2) / 9.) ** 2); gz = np.fft.irfft(X, len(gz)); gz /= gz.std()
    lang = len(u) // S; m = len(gz) // S; c = int(.15 * m); st = gz
    while len(st) < len(u): j, rho = _passt(st[-c * S:], gz[:c * S + S], S); z = gz[j:]; st = np.concatenate([st[:-c * S], _blende(st[-c * S:], z[:c * S], rho), z[c * S:]])
    st = st[:len(u)]; R = []; stufen = [E_VOLL * 1.165 ** i for i in range(-11, 4)]
    for cls, gd in (("zug", -7.), ("teil", -14.), ("schub", -9.)):
        for r in stufen:
            q = min(1., r / E_VOLL); ziel = farben(cls != "schub", max(.22, q)); rate = S * r / 60.; y = u / u.std()
            if ziel is not None and q < .97: X = np.fft.rfft(y); f = np.fft.rfftfreq(len(y), 1 / rate); P = np.abs(X) ** 2; ist = np.array([10 * np.log10(P[(f >= c_ / 1.19) & (f < c_ * 1.19)].mean() + 1e-12) if c_ * 1.19 < rate / 2 else np.nan for c_ in FE]); ok = np.isfinite(ist); d = ziel[ok] - ist[ok]; d = np.clip(gaussian_filter1d(d - np.average(d, weights=FE[ok] < 3000), 1.), -14, 12); y = np.fft.irfft(X * db(np.interp(np.log(np.maximum(f, 1)), np.log(FE[ok]), d)), len(y))
            X = np.fft.rfft(y); o = np.fft.rfftfreq(len(y), 1. / S); y = np.fft.irfft(X / np.sqrt(1 + (4.5 / np.maximum(o, .1)) ** 4), len(y))          # das Rumpeln des Rades (6. Ordnung des Rollers) weit zurueck: die E Ride hat den Motor im Rahmen
            y = y / y.std() + st * db(gd) * min(1., .45 + .6 * q); y = tiefpass(y, rate, min(15500., .47 * rate)); R.append(dict(cls=cls, r=round(r), q=max(3, round(.14 * r / 60)), y=y / y.std(), aus="697379", note=0., quell=round(E_VOLL), rev=len(y) // S, laeufe=1))
    return schreibe("eride", R)
def tabelle():
    """motor_table.gd aus den Beschreibungen schreiben"""
    ziel = os.environ["TONZIEL"]; z = ["extends RefCounted", "## Nahtstellen der Motorbaender, geschrieben von tools/synth_audio_band.py tabelle, nicht von Hand aendern.", "## Je Band: [Last (0 Zug, 1 Teillast, 2 Schub, 3 Standgas), Drehzahl, erste Naht (Standgas: alle Naehte), Abstand der Naehte, Zahl der Naehte]", "const S := %d              ## Werte je Umdrehung" % S, "const REF := %.1f          ## Umdrehungen/s bei pitch_scale 1" % REF, "const SATZ := {"]
    for f in sorted(os.listdir(ziel)):
        if f.startswith("band_") and f.endswith(".json"): d = json.load(open(os.path.join(ziel, f))); z.append('\t"%s": {park = %d, b = %s},' % (f[5:-5], d["park"], json.dumps(d["b"], separators=(",", ":"))))
    p = os.path.join(ROOT, "game/scripts/audio/motor_table.gd"); open(p + ".neu", "w").write("\n".join(z) + "\n}\n"); os.replace(p + ".neu", p)
if __name__ == "__main__":
    if sys.argv[1:] == ["tabelle"]: tabelle(); sys.exit()
    if sys.argv[1:2] == ["glatt"]: [glaetten(a) for a in sys.argv[2:]]; sys.exit()
    os.makedirs(os.environ["TONZIEL"], exist_ok=True)
    for a in sys.argv[1:] or list(SATZ):
        n, R, l = baue_e() if a == "eride" else baue(a); print(n, "%.1f Mio Werte, QOA %.2f MB" % (l / 1e6, l * .405 / 1e6)); print("  " + "  ".join("%s%d<-%s:%d(%.2f,%dx,%d)" % (b["cls"][0], b["r"], b["aus"], b["quell"], b["note"], len(b["P"]), b["laeufe"]) for b in R), flush=True)
        if a != "eride": glaetten(a)
