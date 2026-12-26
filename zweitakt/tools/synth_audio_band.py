"""MOTORBAENDER (0.2.2, zweiter Durchgang): je Motorsatz EINE Datei aus echten, am Stueck gelassenen Umdrehungen mit 1000 Werten je Umdrehung (QOA, klein).
Jedes Band (Last x Drehzahl) kommt aus genau einer Aufnahme. Alle paar Umdrehungen liegt eine Nahtstelle: dort sind alle Stuecke des Bandes auf 1-4 ms gleich,
das Spiel (scripts/audio/motor_stimmen.gd) springt an diesen Stellen in zufaelliger Folge -> nie dieselbe Schleife, nie zwei Aufnahmen uebereinander.
Aufruf:  TONROH=<Ordner> TONCACHE=<Ordner> TONZIEL=<Ordner> python3 synth_audio_band.py [satz ...]  |  tabelle      Quellen: docs/QUELLEN.md"""
import json, zlib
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
 "beta_stock":   dict(zug=["gpr", "v50", "end50"], teil=["gpr", "v50", "end50"], schub=["gpr", "v50", "end50"], leer="gpr", form=1.0, bis=10500, art="beta"),
 "beta_renn":    dict(zug=["gpr", "ktm", "cr85"], teil=["gpr", "ktm", "cr85"], schub=["gpr", "ktm", "cr85"], leer="gpr", form=1.04, bis=13500, art="resonanz"),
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
def regler2(art, f):
    if art == "serie": return bell(f, 240, 2., .8) * bell(f, 3400, -1.5, 1) * lp(f, 11000, 1)
    if art == "sport": return bell(f, 220, 2.5, .7) * bell(f, 1500, 1.5, .8)
    if art == "resonanz": return bell(f, 2400, 2.5, .7)
    if art == "beta": return bell(f, 260, 2., .8) * lp(f, 9000, 1)                                                      # Enduro-50er mit grossem Serientopf
    if art == "doppel": return bell(f, 190, 3.5, .6) * np.abs(1 + .55 * np.exp(-2j * np.pi * f * .0011)) / 1.3          # zwei Rohre: das zweite kommt 1,1 ms spaeter
    if art == "offen": return bell(f, 170, 3., .7) * bell(f, 1250, 1.5, .9) * shelf(f, 3500, 1.5)
    if art == "titan": return bell(f, 3600, 3.5, .7) * shelf(f, 5000, 2.)
    return 1.
def terz(x, fs):
    """Pegel je Terz; was die Rate nicht mehr hergibt, wird mit dem letzten gueltigen Wert aufgefuellt"""
    P = np.abs(np.fft.rfft(x)) ** 2; f = np.fft.rfftfreq(len(x), 1 / fs); c = np.concatenate([[0], np.cumsum(P)]); a = np.searchsorted(f, FB / 2 ** .5); b = np.maximum(a + 1, np.searchsorted(f, FB * 2 ** .5)); gut = FB * 2 ** .5 < .47 * fs; v = np.array([10 * np.log10((c[q] - c[p]) / (q - p) + 1e-12) if g else np.nan for p, q, g in zip(a, b, gut)]); v[~gut] = v[gut][-1]; return v, gut
def baue(n):
    s = SATZ[n]; stufen = [r for r in STUFEN if r <= s["bis"]]; R = []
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
        W = np.array([np.exp(-(np.log(b["r"] / c["r"]) / .3) ** 2) * (1. if c["cls"] == b["cls"] else .3) for c in R]); G = np.array([c["g"] for c in R]) * W[:, None]; soll = (G * np.array([c["b"] for c in R])).sum(0) / np.maximum(G.sum(0), 1e-6); d = np.clip(gaussian_filter1d(soll - b["b"], 1.2) * .65, -9, 9); fs = S * b["r"] / 60.; f = np.fft.rfftfreq(len(b["y"]), 1 / fs)
        ob = b["g"]; b["y"] = np.fft.irfft(np.fft.rfft(b["y"]) * db(np.interp(np.log(np.maximum(f, 1)), np.log(FB[ob]), d[ob])) * regler2(s["art"], f), len(b["y"]))
    # Kurbelstellung angleichen (Kette): ueberblendet wird dann Schlag auf Schlag
    def bild(b): y = b["y"]; k = len(y) // S; return signal.resample(y[:k * S].reshape(k, S).mean(0), 256)
    zug = [b for b in R if b["cls"] == "zug"]; ket = [(b, a) for a, b in zip(zug[:-1], zug[1:])] + [(b, min(zug, key=lambda c: abs(np.log(c["r"] / b["r"])))) for b in R if b["cls"] != "zug"]
    for b, a in ket: c = np.fft.irfft(np.fft.rfft(bild(a)) * np.conj(np.fft.rfft(bild(b))) * (np.arange(129) < 20), 256); v = int(round(c.argmax() / 256 * S)) % S; b["y"] = b["y"][(S - v) % S:]          # vorn abschneiden statt drehen: bleibt am Stueck
    if s.get("leer"):
        b = leerlauf(s["leer"]); f = np.fft.rfftfreq(len(b["y"]), 60. / (S * b["r"])); b["y"] = np.fft.irfft(np.fft.rfft(b["y"]) * regler2(s["art"], f), len(b["y"])); R.append(b)
    out = []; o = 0; tab = []
    for b in R:
        fs = S * b["r"] / 60.; naehte(b); y = norm(b["y"], int(fs)) if fs > 9000 else b["y"] * .12 / b["y"].std(); y = y[:b["P"][-1] + S + S // 4]; pad = -len(y) % S; y = np.concatenate([y, np.zeros(pad)]); P = [o + p for p in b["P"]]; gleich = b["cls"] != "leer"
        tab.append([KL[b["cls"]], b["r"], P[0] if gleich else P, b["q"] * S, len(P)]); out.append(y); o += len(y)
    y = np.concatenate(out + [np.zeros(16 * S)]); ziel = os.environ["TONZIEL"]; p = os.path.join(ziel, "band_%s.wav" % n); t = p + ".neu.wav"; write_wav(t, y, int(S * REF), import_mode=2); os.replace(t, p); os.replace(t + ".import", p + ".import") if not os.path.exists(p + ".import") else os.remove(t + ".import")
    json.dump(dict(park=o, b=tab, aus=[[b["cls"], b["r"], b["aus"], b["quell"], b["note"], len(b["P"]), b["laeufe"]] for b in R]), open(os.path.join(ziel, "band_%s.json" % n), "w")); return n, R, len(y)
def tabelle():
    """motor_table.gd aus den Beschreibungen schreiben"""
    ziel = os.environ["TONZIEL"]; z = ["extends RefCounted", "## Nahtstellen der Motorbaender, geschrieben von tools/synth_audio_band.py tabelle, nicht von Hand aendern.", "## Je Band: [Last (0 Zug, 1 Teillast, 2 Schub, 3 Standgas), Drehzahl, erste Naht (Standgas: alle Naehte), Abstand der Naehte, Zahl der Naehte]", "const S := %d              ## Werte je Umdrehung" % S, "const REF := %.1f          ## Umdrehungen/s bei pitch_scale 1" % REF, "const SATZ := {"]
    for f in sorted(os.listdir(ziel)):
        if f.startswith("band_") and f.endswith(".json"): d = json.load(open(os.path.join(ziel, f))); z.append('\t"%s": {park = %d, b = %s},' % (f[5:-5], d["park"], json.dumps(d["b"], separators=(",", ":"))))
    p = os.path.join(ROOT, "game/scripts/audio/motor_table.gd"); open(p + ".neu", "w").write("\n".join(z) + "\n}\n"); os.replace(p + ".neu", p)
if __name__ == "__main__":
    if sys.argv[1:] == ["tabelle"]: tabelle(); sys.exit()
    os.makedirs(os.environ["TONZIEL"], exist_ok=True)
    for a in sys.argv[1:] or list(SATZ):
        n, R, l = baue(a); print(n, "%.1f Mio Werte, QOA %.2f MB" % (l / 1e6, l * .405 / 1e6)); print("  " + "  ".join("%s%d<-%s:%d(%.2f,%dx,%d)" % (b["cls"][0], b["r"], b["aus"], b["quell"], b["note"], len(b["P"]), b["laeufe"]) for b in R), flush=True)
