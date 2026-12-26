"""KLANG DER JETFORCE aus den Aufnahmen des Auftraggebers (0.2.2). Baut auspuff_jet_renn / _sport / _stock (gleiche Aufteilung wie alle Motorsaetze) und die
kurzen Klaenge jet_anlasser (anlassen, erste Zuendungen, er laeuft hoch: am Stueck) und jet_patsch_1..6 (einzelne Zuendungen beim Gaswegnehmen).
Quellen (liegen NICHT im Projekt, Liste: docs/QUELLEN.md), Ordner TONROH/<name>/a.wav, 44,1 kHz:
  jet2   Garage: Anlasser 1,3-2,9 s, er kommt 2,9-3,75 s, Gasstoesse 4600 bis 9000/min, Gas weg 9000 bis 5900/min
  jet3   Mitfahrt mit Dauergas, 9000 bis 9170/min (ueber 3,5 kHz vom Handy gedaempft: die Hoehen kommen darum aus den Gasstoessen)
  140384 Standgas und Ausrollen eines 50er Zweitakt-Rollers (CC0): ein Standgas kommt in den Aufnahmen der Jetforce nicht vor
Weg je Schleife: passende Stellen (Drehzahl, Last) -> kurze Stuecke in zufaelliger Folge, zuendungsgenau aneinandergelegt, nie dieselbe Stelle kurz hintereinander
-> Klangfarbe auf die gemessene der Jetforce ziehen -> Regler je Auspuff. renn = wie aufgenommen (genau dieser Auspuff ist am Startmoped), sport = gedaempfter, stock = leise und rund.
Aufruf: TONROH=.. TONCACHE=.. TONZIEL=.. python3 synth_audio_jet.py [renn sport stock kurz]      danach: synth_audio_jet.py tabelle"""
import synth_audio_echt as E
from synth_audio_echt import *
RPM, SPR = E.RPM, E.SPR; N = 11
SPUR = {"jet2": [(3.3, 9.35, 38, 170)], "jet3": [(.33, 4.4, 100, 170)]}
#        Quelle, von, bis
GAS = [("jet2", 3.96, 4.47), ("jet2", 4.95, 5.46), ("jet2", 5.87, 6.10), ("jet2", 7.02, 7.25), ("jet2", 7.60, 7.81), ("jet2", 7.95, 8.30), ("jet2", 8.94, 9.17)]
ZU = [("jet2", 4.53, 4.92), ("jet2", 5.53, 5.85), ("jet2", 6.14, 7.0), ("jet2", 7.28, 7.57), ("jet2", 8.36, 8.92)]
DAUER = [("jet3", .52, 3.55)]
LEER = [("140384", 53.5, 57.1), ("140384", 37.6, 39.6)]; SCHNELL = [("140384", 3.7, 9.6)]; ROLL = [("140384", 21.7, 23.1), ("140384", 23.62, 25.8), ("140384", 33.15, 37.3)]
LINIE = [(3.6, 9.65, 95, 135), (21.6, 23.15, 180, 370), (23.55, 25.85, 150, 370), (33.05, 37.5, 120, 370), (37.55, 39.65, 95, 135), (53.4, 57.2, 95, 170)]      # 3. Ordnung des Rollers: von, bis, Hz
HPF = {"jet2": 70, "jet3": 105, "140384": 45}
def linie(x, a, b, lo, hi):
    """starke 3. Ordnung verfolgen und mit Heterodyn nachziehen -> Umdrehungen/s je Abtastwert"""
    y = x[int(a * SR):int(b * SR)]; f, t, P = signal.spectrogram(y, SR, "hann", 8192, 8192 - 512); m = (f > lo) & (f < hi); L = 10 * np.log10(P[m] + 1e-14); F = f[m]; C = L[:, 0]; B = []
    for k in range(1, L.shape[1]): st = np.stack([np.concatenate([np.full(max(0, -d), -1e9), C[max(0, d):len(C) + min(0, d)], np.full(max(0, d), -1e9)]) - abs(d) * 1.5 for d in range(-3, 4)]); j = st.argmax(0); B.append(j - 3); C = st.max(0) + L[:, k]
    p = [C.argmax()]
    for q in B[::-1]: p.append(int(np.clip(p[-1] + q[p[-1]], 0, len(F) - 1)))
    T = np.arange(len(y)) / SR; g = np.interp(T, t, gaussian_filter1d(F[np.array(p[::-1])], 2.))
    for bw in (9., 6.):
        c = y * np.exp(-2j * np.pi * np.cumsum(g) / SR); c = signal.sosfiltfilt(signal.butter(2, bw / (SR / 2), output="sos"), c); ph = np.unwrap(np.angle(c)); g = g + np.gradient(gaussian_filter1d(ph, SR * .02)) * SR / (2 * np.pi)
    return g / 3
class Ton:
    def __init__(s, n):
        if n in SPUR: x, g, ph = spur(n, SPUR[n])
        else:
            x = lade(n); g = np.zeros(len(x))
            for a, b, lo, hi in LINIE: q = linie(x, a, b, lo, hi); g[int(a * SR):int(a * SR) + len(q)] = q
            ph = np.cumsum(g) / SR
        x = but(x, HPF[n], "high", 3); s.n = n; s.g = g; s.ph = ph
        if n == "140384": x = x - signal.sosfiltfilt(signal.butter(2, [10500 / (SR / 2), 20000 / (SR / 2)], "band", output="sos"), x) * .5
        s.x = signal.resample_poly(x, 2, 1).astype(np.float32); s.ebn = None
    def hole(s, t0, n, M, kap=1.):
        """n Werte ab Zeit t0, M Werte je Umdrehung"""
        i0 = int(t0 * SR); r = s.ph[i0] + np.arange(n) * kap / M; i1 = np.searchsorted(s.ph, r[-1]) + 2; i1 = min(i1, len(s.ph) - 1); j = i0 + np.interp(r, s.ph[i0:i1 + 1], np.arange(i1 - i0 + 1)); pos = j * 2; a = max(0, int(pos[0]) - 8); b = int(pos[-1]) + 9
        y = map_coordinates(s.x[a:b], [pos - a], order=3, mode="nearest"); return y, i1 / SR
_T = {}
def ton(n):
    if n not in _T: _T[n] = Ton(n)
    return _T[n]
def stellen(liste, rpm, mind):
    """zusammenhaengende Zeitstuecke nahe der Drehzahl; Umkreis waechst, bis mind Sekunden da sind"""
    for tol in np.concatenate([np.arange(.07, .5, .03), np.arange(.5, 2.4, .08)]):
        out = []
        for n, a, b in liste:
            u = ton(n); i = np.arange(int(a * SR), int(b * SR), 64); ok = np.abs(np.log(u.g[i] * 60 / rpm)) < tol; k = np.flatnonzero(np.diff(np.concatenate([[0], ok.astype(int), [0]])))
            for p, q in zip(k[::2], k[1::2]):
                if (q - p) * 64 / SR > .035: out.append((n, i[p] / SR, i[q - 1] / SR))
        if sum(q - p for _, p, q in out) >= mind: break
    return out, tol
def eben(y, M, w):
    e = np.convolve(y * y, np.ones(M) / M, "same"); e = gaussian_filter1d(np.maximum(e, 1e-12), M * w, mode="nearest"); return y / np.sqrt(e)
def ziehen(z, fs, soll, st, rand=12.):
    """ein Stueck auf die gemeinsame Klangfarbe ziehen: das Handy hat Hoehen mal mehr, mal weniger durchgelassen, sonst hoert man jeden Stueckwechsel"""
    b = E.band(z * np.hanning(len(z)), fs, E.FB); d = gaussian_filter1d(soll - b, 1.6); w = (E.FB > 200) & (E.FB < 2500); d = np.clip(d - np.average(d[w]), -rand, rand) * st; n = len(z); p = min(n // 2, 1500); y = np.concatenate([z[p:0:-1], z, z[-2:-p - 2:-1]]); f = np.fft.rfftfreq(len(y), 1 / fs)
    return np.fft.irfft(np.fft.rfft(y) * db(np.interp(np.log(np.maximum(f, 1)), np.log(E.FB), d)), len(y))[p:p + n]
def reihe(liste, rpm, rev, M, laenge, rng, mind, idle=False, kap=1., soll=None):
    """rev Umdrehungen am Stueck, ringfoermig geschlossen"""
    st, tol = stellen(liste, rpm * kap, mind); c = 1 if idle else max(2, round(.030 * rpm / 60)); cc = c * M; ziel = (rev + 2 * c + 2) * M; y = None; alt = []; ges = sum(b - a for _, a, b in st)
    while y is None or len(y) < ziel:
        L = rng.uniform(*laenge); best = None
        for _ in range(60):                                                          # Stelle suchen, die am laengsten nicht dran war
            u = rng.uniform(0, ges)
            for n, a, b in st:
                if u <= b - a: break
                u -= b - a
            l = min(L, b - a); t0 = a + min(u, max(0., b - a - l)); d = min([(abs(t0 - q) / L if n == m else 9.) + k * .25 for k, (m, q) in enumerate(alt[::-1][:14])] or [9.])
            if best is None or d > best[0]: best = (d, n, t0, l)
            if d > 3.5: break
        _, n, t0, l = best; alt.append((n, t0)); u = ton(n); nr = max(c + 2, int(l * u.g[int((t0 + l / 2) * SR)] / kap)); z, _ = u.hole(t0, nr * M + M + cc, M, kap); z = z / z.std() if soll is None else ziehen(z, M * rpm / 60, soll, .9 if not idle else .5); z = z / z.std() if idle else eben(z, M, 2.5)
        if y is None: y = z; continue
        j, rho = E._passt(y[-cc:], z[:cc + M], M); z = z[j:]; y = np.concatenate([y[:-cc], E._blende(y[-cc:], z[:cc], rho), z[cc:]])
    n = rev * M; j, rho = E._passt(y[:cc], y[n - M // 2:n + M // 2 + cc], M); ende = n - M // 2 + j; pos = np.arange(n + cc) * (ende / n); y = map_coordinates(y, [np.minimum(pos, len(y) - 1)], order=3, mode="nearest"); y = np.concatenate([E._blende(y[n:n + cc], y[:cc], rho), y[cc:n]])
    # langsame Wellen glaetten, Unterschied von Zuendung zu Zuendung bleibt
    w = max(3, round((1.6 if idle else .07) * rpm / 60)); e = (y.reshape(rev, M) ** 2).mean(1); e = gaussian_filter1d(e, w / 2.5, mode="wrap"); g = np.maximum(e, 1e-9) ** (-.5 * (.45 if idle else .85)); g3 = np.concatenate([g, g, g]); y = y * np.interp(np.arange(n) / M + rev, np.arange(3 * rev) + .5, g3)
    return y / y.std(), (sorted({n for n, _, _ in st}), round(ges, 2), round(float(tol), 2))
def ruhe(y, rev, fs, st=.65):
    """Baender einzeln gleichmaessig halten (rund, ueber die Naht): kein Flackern der Hoehen von Stueck zu Stueck. Die Schwankung von Zuendung zu Zuendung bleibt"""
    n = len(y); X = np.fft.rfft(y); f = np.fft.rfftfreq(n, 1 / fs); o = np.log2(np.maximum(f, 20)); g = np.log2(np.array([450., 1100., 2200., 3400., 5200., 8000.])); u = [np.clip((o - q) / .5 + .5, 0, 1) for q in g]; u = [np.sin(q * np.pi / 2) ** 2 for q in u]; m = [1 - u[0]] + [u[k] - u[k + 1] for k in range(5)] + [u[5]]
    s = max(.016 * fs, 1.1 * n / rev); H = np.exp(-.5 * (2 * np.pi * np.arange(n // 2 + 1) / n * s) ** 2); z = 0
    for q in m: b = np.fft.irfft(X * q, n); e = np.maximum(np.fft.irfft(np.fft.rfft(b * b) * H, n), 1e-9 * (b * b).mean()); z = z + b * np.clip((e / (b * b).mean()) ** (-.5 * st), .4, 2.2)
    return z
def farbe(y, fs): b = E.band(y, fs, E.FB); return b
def terz_quelle(liste, lo, hi):
    """gemessene Klangfarbe der Aufnahme (Terzen, Mittel ueber alle Stellen im Drehzahlbereich)"""
    P = 0
    for n, a, b in liste:
        u = ton(n); i = np.arange(int(a * SR), int(b * SR)); ok = (u.g[i] * 60 > lo) & (u.g[i] * 60 < hi)
        for p in range(0, len(i) - 2048, 1024):
            if ok[p:p + 2048].all(): y = u.x[2 * i[p]:2 * i[p] + 4096].astype(float); P = P + 10 ** (E.band(y / (y.std() + 1e-9) * np.hanning(4096), 2 * SR, E.FB) / 10)
    b = 10 * np.log10(P + 1e-12); return gaussian_filter1d(b, 1.0)
def eins_(plan):
    """plan: dict je Schleife"""
    cls, i, sek, tief, hoch, laenge, mind, soll, stk, kap, saat = plan; rpm = RPM[i]; S = SPR[i]; M = 2 * S; rev = max(8, round(sek * rpm / 60)); rng = np.random.default_rng(zlib.crc32(("%s%d%d" % (cls, i, saat)).encode())); idle = kap > 0
    y, inf = reihe(tief, rpm, rev, M, laenge, rng, mind, idle, max(1., kap), soll); fs = M * rpm / 60; f = np.fft.rfftfreq(len(y), 1 / fs); X = np.fft.rfft(y)
    if hoch:                                                                          # Hoehen aus den Gasstoessen dazu, gleich laut wie es die gemessene Klangfarbe verlangt
        z, _ = reihe(hoch, rpm, rev, M, (.06, .13), rng, .5, False, 1., soll); W = 1 / (1 + (f / 2600) ** 6); a = farbe(y, fs); b = farbe(z, fs); k = (E.FB > 1500) & (E.FB < 3200); X = X * np.sqrt(W) + np.fft.rfft(z) * np.sqrt(1 - W) * db(np.mean((a - b)[k]))
    y = np.fft.irfft(X, len(y)); d = soll - farbe(y, fs); w = (E.FB > 110) & (E.FB < 5000); d = d - np.average(d[w]); d = np.clip(gaussian_filter1d(d, .8), -16, 14) * stk; X *= db(np.interp(np.log(np.maximum(f, 1)), np.log(E.FB), d)); o = np.arange(len(X)) / rev; X *= 1 / np.sqrt(1 + ((.20 if idle else .42) / np.maximum(o, 1e-3)) ** 8); X[0] = 0
    return [cls, i, X, rev, S, dict(aus="+".join(inf[0]), gut=inf[2], quell=int(rpm), menge=inf[1])]
SEK_ = {"renn": {"zug": [.5, .6, .8, 1.2, 1.6, 2.2, 2.5, 3.2, 3.6, 2.6, 1.2], "schub": [3.0, 5.0, 4.2, 2.4, 2.0, 2.0, 2.0, 1.6, 1.0, .6, .4], "teil": [4.0, 3.0, 2.2, 2.4, 2.6, 2.8]},
        "sport": {"zug": [.5, .6, .8, 1.0, 1.4, 1.9, 2.6, 2.8, 2.2, 1.2, .6], "schub": [2.6, 4.4, 3.4, 2.0, 1.7, 1.7, 1.6, 1.3, .8, .4, .3], "teil": [3.0, 2.4, 1.8, 2.2, 2.4, 2.4]},
        "stock": {"zug": [.5, .6, .8, 1.2, 1.6, 2.2, 3.0, 2.2, 1.0, .4, .3], "schub": [2.6, 4.4, 3.4, 2.0, 1.7, 1.7, 1.4, 1.0, .6, .3, .3], "teil": [3.0, 2.4, 2.0, 2.2, 2.4, 2.4]}}
def regler_(art, f, cls):
    if art == "renn": return bell(f, 135, 3.0, .8) * bell(f, 3000, 1.5, .7) * lp(f, 13000, 1)
    if art == "sport": return bell(f, 190, 3.0, .7) * bell(f, 2800, -3.0, .6) * lp(f, 6000, 1)
    return bell(f, 230, 4.0, .7) * bell(f, 1500, -2.5, .7) * bell(f, 3200, -4.0, .6) * lp(f, 3000, 1.3)
def baue(art):
    Z = {r: terz_quelle(GAS, lo, hi) for r, lo, hi in ((5000, 4500, 5900), (6500, 5700, 7300), (8200, 7300, 9100))}; J = terz_quelle(DAUER, 8900, 9300); R = {r: terz_quelle(ZU, lo, hi) for r, lo, hi in ((6200, 5800, 6700), (7300, 6700, 8000), (8300, 7700, 9000))}
    # Uebertragung Roller -> Jetforce: gleiche Lage (Gas weg bei 5800 bis 7000/min) in beiden Aufnahmen verglichen
    G = terz_quelle(ROLL, 5500, 7100); ue = np.clip(gaussian_filter1d(R[6200] - G - np.mean((R[6200] - G)[4:20]), 1.5), -10, 10); G2 = terz_quelle(LEER, 1800, 2900) + ue * .8; G3 = terz_quelle(ROLL, 2800, 5200) + ue * .8; G4 = terz_quelle(SCHNELL, 1800, 2700) + ue * .8
    glatt = lambda s, d: gaussian_filter1d(s, d)
    mitte = lambda a, b, w: a * (1 - w) + (b - np.mean((b - a)[4:22])) * w                      # zwei Klangfarben mischen
    voll = mitte(Z[8200], np.where(E.FB > 3300, Z[8200] + np.mean((J - Z[8200])[8:20]), J), .5); sek = SEK_[art]; P = []; seri = art == "stock"
    st = [("jet2", .07, .16)]
    for i in range(N):
        r = RPM[i]; s = sek["zug"][i]
        if r <= 2300: P.append(("zug", i, s, GAS[:2] + [("jet2", 3.62, 3.95)], None, (.06, .12), .30, glatt(Z[5000], 1.), .8, 0, 1))
        elif r <= 4500: P.append(("zug", i, s, GAS + [("jet2", 3.62, 3.95)], None, (.07, .13), .40, glatt(Z[5000], .6), .8, 0, 1))
        elif r <= 5800 and not seri: P.append(("zug", i, s, GAS, None, (.07, .15), .55, glatt(Z[5000] if r < 5500 else Z[6500], .5), .7, 0, 1))
        else: P.append(("zug", i, s, DAUER, GAS, (.28, .75), 2.6, glatt(voll if r > 7500 else mitte(Z[6500], voll, .3), .5), .85, 0, 1))
        s = sek["schub"][i]
        if r <= 2300: P.append(("schub", i, s, LEER, None, (.6, 1.5), 3.0, glatt(G2, .6), .8, {1000: 2.05, 1500: 1.38, 2300: 1.0}[r], 2))
        elif r <= 4500: P.append(("schub", i, s, ROLL, None, (.22, .5), 1.0, glatt(G3 if r < 4000 else mitte(G3, R[6200], .35), .6), .8, .5, 2))
        else: P.append(("schub", i, s, ZU, None, (.09, .22), .8, glatt(R[6200] if r < 6500 else R[7300] if r < 8000 else R[8300], .5), .8, 0, 2))
    for k, i in enumerate(TEIL):
        r = RPM[i]; s = sek["teil"][k]
        if r <= 2300: P.append(("teil", i, s, SCHNELL, None, (.5, 1.4), 4.0, glatt(G4, .6), .8, {1500: 1.3, 2300: 1.0}[r], 3))
        elif r <= 3300: P.append(("teil", i, s, SCHNELL, None, (.4, 1.), 4.0, glatt(mitte(G4, Z[5000], .5), .6), .8, 0, 3))
        elif r <= 4500: P.append(("teil", i, s, GAS + ZU, None, (.08, .2), .7, glatt(mitte(R[6200], Z[5000], .6), .5), .8, 0, 3))
        else: P.append(("teil", i, s, DAUER + ZU, ZU + GAS, (.2, .6), 2.8, glatt(mitte(R[6200] if r < 6500 else R[7300], Z[6500], .55), .5), .85, 0, 3))
    if art == "sport": P = [p[:-1] + (p[-1] + 40,) for p in P]
    if seri: P = [p[:-1] + (p[-1] + 80,) for p in P]
    R_ = [eins_(p) for p in P]; ord_ = {("zug", i): i for i in range(N)} | {("schub", i): N + i for i in range(N)} | {("teil", i): 2 * N + k for k, i in enumerate(TEIL)}; R_.sort(key=lambda r: ord_[(r[0], r[1])]); out = []
    for r in R_:
        y = E.fertig(r[2], r[3], r[4]); fs = r[4] * RPM[r[1]] / 60; f = np.fft.rfftfreq(len(y), 1 / fs); y = np.fft.irfft(np.fft.rfft(y) * regler_(art, f, r[0]), len(y)); y = ruhe(y, r[3], fs) if RPM[r[1]] > (5000 if r[0] == "schub" else 4000) else y; y /= y.std(); r.append(fs); out.append(y)
    # Anfang jeder Schleife auf dieselbe Kurbelstellung drehen, damit Ueberblenden wie ein Motor klingt (wie in synth_audio_echt)
    def bild(k): y = out[k]; S = R_[k][4]; return signal.resample(y.reshape(-1, S).mean(0), 256)
    folge = [4, 3, 2, 1, 0, 5, 6, 7, 8, 9, 10]; vor = {3: 4, 2: 3, 1: 2, 0: 1, 5: 4, 6: 5, 7: 6, 8: 7, 9: 8, 10: 9}
    for k, v in [(i, vor.get(i)) for i in folge] + [(N + i, i) for i in range(N)] + [(2 * N + k, i) for k, i in enumerate(TEIL)]:
        if v is None: continue
        a, b = bild(v), bild(k); c = np.fft.irfft(np.fft.rfft(a) * np.conj(np.fft.rfft(b)) * (np.arange(129) < 20), 256); out[k] = np.roll(out[k], int(round(c.argmax() / 256 * R_[k][4])))
    return [E.norm(y, r[6]) for y, r in zip(out, R_)], R_
def schreibe(n, y, ordner):
    p = os.path.join(os.environ["TONZIEL"], n + ".wav"); t = p + ".neu.wav"; write_wav(t, y, SR, import_mode=0 if ordner == "motor" else 2); os.replace(t, p)
    if os.path.exists(t + ".import"): os.replace(t + ".import", p + ".import") if not os.path.exists(p + ".import") else os.remove(t + ".import")
def satz(art):
    out, R = baue(art); n = "auspuff_jet_" + art; schreibe(n, np.concatenate(out), "motor"); tf = os.path.join(os.environ["TONZIEL"], "laengen_jet.json"); tab = json.load(open(tf)) if os.path.exists(tf) else {}; tab[n] = [r[3] for r in R]; json.dump(tab, open(tf, "w"))
    print(n, "%.2f MB" % (sum(map(len, out)) * 2e-6)); print("  " + "  ".join("%s%d<-%s(%.2f, %.1fs)" % (r[0], RPM[r[1]], r[5]["aus"], r[5]["gut"], r[5]["menge"]) for r in R), flush=True)
def spitzlaut(x):
    y = kweight(np.concatenate([x, np.zeros(int(.4 * SR))])) ** 2; n = int(.4 * SR); c = np.concatenate([[0], np.cumsum(y)]); return -.691 + 10 * np.log10((c[n:] - c[:-n]).max() / n + 1e-12)
def einzel(n, y, ziel, an=.002, ab=.03):
    y = y.copy(); k = int(an * SR); m = int(ab * SR); y[:k] *= np.linspace(0, 1, k); y[-m:] *= .5 + .5 * np.cos(np.pi * np.arange(m) / m); y *= db(ziel - spitzlaut(y))
    if np.abs(y).max() > .87: y = np.asarray(limit(np.stack([y, y], 1), .87))[:, 0]
    schreibe(n, y, "fx"); print("%-14s %.2f s  %.1f LUFS  Spitze %.2f" % (n, len(y) / SR, spitzlaut(y), np.abs(y).max()))
def kurz():
    """Anlasser (0,42 s Anziehen + 0,37 s Durchziehen, dazwischen im Takt der Verdichtung geschnitten), erste Zuendungen, er laeuft hoch: am Stueck aus der Garage. Patscher beim Gaswegnehmen: einzelne Zuendungen des Rollers"""
    x = but(lade("jet2"), 60, "high", 2); s = lambda a, b: x[int(a * SR):int(b * SR)].copy(); u = int(.030 * SR); a = s(1.297, 1.719 + .030); b = s(2.512, 3.79); j, rho = E._passt(a[-u:], x[int(2.512 * SR):int(2.512 * SR) + u + int(.02 * SR)], u); b = x[int(2.512 * SR) + j:int(3.79 * SR)].copy(); y = np.concatenate([a[:-u], E._blende(a[-u:], b[:u], rho), b[u:]])
    # Pfeifen des Anlassers bei 6,1 kHz und der duennen Handy-Tiefe etwas entgegen
    f = np.fft.rfftfreq(len(y), 1 / SR); y = np.fft.irfft(np.fft.rfft(y) * bell(f, 135, 3., .8), len(y)); e = np.sqrt(gaussian_filter1d(y * y, .05 * SR)); y *= np.clip((np.percentile(e, 80) / e), .6, 1.5) ** .5; einzel("jet_anlasser", y, -15., .004, .17)
    R6 = terz_quelle(ZU, 5800, 6700); G = terz_quelle(ROLL, 5500, 7100); ue = np.clip(gaussian_filter1d(R6 - G - np.mean((R6 - G)[4:20]), 1.5), -8, 8); g = but(lade("140384"), 110, "high", 2)
    for i, t in enumerate((22.136, 24.177, 24.440, 33.634, 33.777, 41.065)):
        z = g[int((t - .012) * SR):int((t + .115) * SR)]; f = np.fft.rfftfreq(len(z), 1 / SR); z = np.fft.irfft(np.fft.rfft(z) * db(np.interp(np.log(np.maximum(f, 1)), np.log(E.FB), ue)), len(z)); einzel("jet_patsch_%d" % (i + 1), z, -18., .003, .06)
def tabelle():
    """Laengen (Umdrehungen je Schleife) nach engine_table.gd schreiben; die Pegelkurve LEVEL steht dort von Hand"""
    import re; tab = json.load(open(os.path.join(os.environ["TONZIEL"], "laengen_jet.json"))); p = os.path.join(ROOT, "game/scripts/audio/engine_table.gd"); t = open(p).read()
    for n, v in tab.items(): z = '\t"%s": %s,\n' % (n, json.dumps(v)); t, k = re.subn(r'\t"%s": \[.*?\],\n' % n, z, t); t = t if k else t.replace("const LAEN := {\n", "const LAEN := {\n" + z, 1)
    open(p + ".jn", "w").write(t); os.replace(p + ".jn", p); print("Laengen geschrieben:", *tab)
if __name__ == "__main__":
    if sys.argv[1:] == ["tabelle"]: tabelle(); sys.exit()
    os.makedirs(os.environ["TONZIEL"], exist_ok=True)
    for a in sys.argv[1:] or ["renn", "sport", "stock", "kurz"]: kurz() if a == "kurz" else satz(a)
