#!/usr/bin/env python3
"""WELT-KLANG, ZWEITER DURCHGANG (0.2.2): Autos, Orte, Wetter, Glocken, Polizei, Laden, Menue. Alles aus echten Aufnahmen, Liste mit Lizenz in docs/QUELLEN.md.
  TONROH=<Ordner mit Aufnahmen> TONZIEL=<Ordner> python3 tools/klang_welt.py [teil oder name ...]        Teile: autos betten glocken wetter polizei laden punkte menue
Aufnahmen: <Nummer>.flac = freesound-Nummer aus dem Datensatz FSD50K, a<Nummer>.mp3 = archive.org, Sammlung radio-aporee-maps (aporee_*_<Nummer>).
VORBEIFAHRTEN: Jede Datei ist EINE echte Vorbeifahrt am Stueck, mit echtem Doppler, echter Klangfarbe von vorn, neben und hinten. Gemessen wird, wann der Wagen am naechsten war (tp)
und wie spitz die Kurve ist (T = Abstand / Tempo). scripts/audio/vorbeifahrt.gd spielt sie so ab, dass tp genau mit der engsten Stelle im Spiel zusammenfaellt. Tabelle: scripts/audio/vorbei_table.gd"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synth_audio_aufnahmen as A
from synth_audio_aufnahmen import *
WAHL = set(sys.argv[1:]); A.NUR = set(); LISTE_NEU = {}
def dran(teil, name=""): return not WAHL or teil in WAHL or name in WAHL
_qalt = A.quelle
def quelle(q, kan=1):
    """wie im ersten Durchgang, nur mit flac/mp3 und schonend mit dem Speicher (haelt nur die letzten vier)"""
    q = str(q)
    if (q, kan) not in A._c:
        while len(A._c) > 3: A._c.pop(next(iter(A._c)))
        p = next(p for p in ([ROH + "/" + q + e for e in (".flac", ".mp3", ".wav", ".ogg")] + [ROH + "/pakl/" + q, ROH + "/" + q]) if os.path.exists(p))
        o = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-f", "f32le", "-ac", str(kan), "-ar", str(SR), "-"], capture_output=True).stdout
        x = np.frombuffer(o, np.float32).astype(float); A._c[(q, kan)] = x if kan == 1 else x.reshape(-1, 2)
    return A._c[(q, kan)]
A.quelle = quelle
def ogg(name, x, ordner="fx", loop=False, q=5):
    p = "%s/%s/%s.ogg" % (ZIEL, ordner, name); os.makedirs(os.path.dirname(p), exist_ok=True); write_ogg(p, x if x.ndim > 1 else x[:, None], q=q, loop=loop); print("%-24s %6.1f s  %4d KB  Spitze %.2f" % (name, len(x) / SR, os.path.getsize(p) // 1024, np.abs(x).max()))

# ================================================================ AUTOS
#  Name, Aufnahme, von, bis, Tempo (km/h, aus dem Titel oder geschaetzt), Art
VORBEI = [
    ("pkw", 425650, 1., 17.5, 30), ("pkw", 425649, 2.5, 19., 40), ("pkw", 425503, 1.5, 21., 35), ("pkw", 425527, .8, 15., 40), ("pkw", 237339, 1., 16.5, 38), ("pkw", 237337, 1.5, 14., 32), ("pkw", 241721, .8, 12.4, 50),
    ("pkw", 39120, 1.5, 18., 55), ("pkw", 425504, .8, 15.5, 60), ("pkw", 233467, 1.5, 17.5, 50), ("pkw", 425381, 2.5, 24., 70), ("pkw", 425865, .3, 14.5, 70), ("pkw", 425492, 1., 14.5, 90), ("pkw", 425868, .8, 15., 90), ("pkw", "a73069", 20., 42., 85), ("pkw", "a73069", 182., 206., 90),
    ("nass", 425529, 1.5, 22., 60), ("nass", 425505, 1., 22., 90), ("nass", 425510, 1., 19., 100),
    ("transporter", 425850, .8, 14., 28), ("transporter", 425835, 1.5, 23., 35), ("transporter", 425843, 1.5, 22., 55),
    ("lkw", 428606, .15, 10.4, 40), ("lkw", 33872, .5, 18.5, 35), ("lkw", 219558, .05, 13.2, 30), ("lkw", "a73069", 50., 70.8, 60),
    ("pflaster", 245282, 6., 21., 40), ("pflaster", 245359, 3., 22., 35)]
#  Anfahren aus dem Stand: Art, Aufnahme, von (Gas auf), bis
ANFAHREN = [("pkw", 425383, 8.4, 19.), ("pkw", 425867, 9.4, 17.6), ("pkw", 151876, 1.2, 6.6), ("transporter", 425849, 10.8, 20.), ("lkw", 219558, .05, 10.)]
def verlauf(x, L):
    """gehoerter Pegel ueber der Zeit, alle 0,25 s, in dB neben dem Bezugspegel: damit rechnet das Spiel die Entfernung der Aufnahme heraus und die echte hinein"""
    y = kweight(x); h = 10 * np.log10(ndimage.uniform_filter1d(y * y, int(.2 * SR))[::int(.25 * SR)] + 1e-9) - L; return [max(-60, int(round(v * 10)) / 10) for v in h]
def anpassen(x):
    """Zeitpunkt der engsten Stelle und Spitzigkeit T: Kurve -20 log10 sqrt(1 + ((t - tp) / T)^2) durch den gemessenen Pegel legen"""
    y = kweight(x); n = int(.03 * SR); h = 10 * np.log10(ndimage.uniform_filter1d(y * y, int(.12 * SR))[::n] + 1e-12); t = np.arange(len(h)) * .03; k0 = t[int(np.argmax(ndimage.uniform_filter1d(h, 9)))]; best = (1e9,)
    for tp in np.arange(k0 - .5, k0 + .5, .03):
        for T in np.geomspace(.1, 2., 40):
            m = np.abs(t - tp) < max(6 * T, 1.2); k = -10 * np.log10(1 + ((t[m] - tp) / T) ** 2); d = h[m] - k; o = np.median(d); e = np.mean(np.minimum(np.abs(d - o), 8))
            if e < best[0]: best = (e, tp, T, o)
    return best
def vorbei():
    Z = []; zahl = {}
    def fertig(name, x, L):
        x = x * 10 ** ((-14. - L) / 20); s = np.abs(x).max()
        if s > .89: x = np.asarray(limit(np.stack([x, x], 1), .89), float)[:, 0]
        x = rand(x, .5, 1.2); ogg(name, x, q=5); return x, max(0, 20 * np.log10(s / .89))
    for art, q, a, b, v in VORBEI:
        zahl[art] = zahl.get(art, 0) + 1; name = "vorbei_%s_%d" % (art, zahl[art]); x = filt(quelle(q)[int(a * SR):int(b * SR)], (38, 0)); e, tp, T, L = anpassen(x); x, zu = fertig(name, x, L)
        Z.append([name, art, round(tp, 2), round(T, 3), v, round(len(x) / SR, 2), verlauf(x, -14.)]); print("    %-7s engste Stelle %5.2f s  T %.2f s  Abweichung %.1f dB  Begrenzt %.1f dB" % (q, tp, T, e, zu))
    zahl = {}
    for art, q, a, b in ANFAHREN:
        zahl[art] = zahl.get(art, 0) + 1; name = "anfahrt_%s_%d" % (art, zahl[art]); x = filt(quelle(q)[int(a * SR):int(b * SR)], (38, 0)); y = kweight(x); L = 10 * np.log10(ndimage.uniform_filter1d(y * y, int(.3 * SR)).max()); x, zu = fertig(name, x, L)
        Z.append([name, "an_" + art, 0., 1., 0, round(len(x) / SR, 2), verlauf(x, -14.)])
    zeile = lambda z: '\t["%s", "%s", %s, %s, %d, %s, [%s]],\n' % (*z[:6], ", ".join("%g" % w for w in z[6]))
    t = "extends RefCounted\n## Gemessen von tools/klang_welt.py (nicht von Hand aendern): echte Vorbeifahrten und Anfahrten.\n## [Datei, Art, engste Stelle s, T = Abstand / Tempo s, Tempo km/h, Laenge s, Pegelverlauf alle 0,25 s (dB, 0 = engste Stelle)]\nconst FAHRTEN := [\n" + "".join(map(zeile, Z)) + "]\n"
    open(ZIEL + "/vorbei_table.gd", "w").write(t)
def autos():
    if dran("autos", "vorbei"): vorbei()
    O = dict(ogg=True)
    if dran("autos", "schleifen"):
        band("auto_benzin", 10.5, (425493, 2.0, 13.2), -20., (35, 0), .6, .5, dyn=.5, **O)
        band("auto_diesel", 17., (425386, 3.0, 21.4), -19., (35, 0), .8, .5, dyn=.5, **O)
        band("auto_lkw", 10.6, (54909, .2, 11.6), -17.5, (30, 0), .6, .5, dyn=.5, **O)
        rausch("auto_rollen", 16., [(425381, 10.6, 14.), (425503, 7.8, 10.8), (425527, 4., 6.4), (425504, 5.7, 7.2), (233467, 8.6, 10.6), (39120, 8.5, 10.)], -20., (45, 0), 1.3, .2, ogg=True)
        rausch("auto_rollen_lkw", 12., [(425843, 11.3, 14.2), (425835, 10.3, 13.4), (33872, 6.5, 9.5), (428606, 5.5, 8.5)], -18., (35, 0), 1.3, .2, ogg=True)
        rausch("auto_nass", 12., [(425529, 7.8, 10.6), (425505, 8.0, 9.5), (425510, 7.3, 8.8)], -21., (900, 0), 1.0, .15, ogg=True)
        rausch("auto_sport", 8., [(370317, 3.4, 7.8)] if os.path.exists(ROH + "/370317.flac") else [(425383, 9.6, 12.5)], -18., (60, 0), .8, .2, ogg=True)
    if dran("autos", "einzeln"):
        ein("bus_tuer", [(379373, 1.4, 4.2), (379373, 8.2, 10.6)], -21., .3, ogg=True, db=-24)
# ================================================================ ORTE: lange Betten am Stueck (30 bis 70 s), stereo, aus deutschen, oesterreichischen und schweizer Orten
def bett(name, teile, ziel, f=(80, 0), blende=3., glatt=8., dyn=.6, kan=2, q=3):
    """teile = [(Aufnahme, von, bis), ...] werden weich aneinandergereiht, das Ende in den Anfang geblendet. glatt/dyn: lange Lautstaerkewellen halb zuruecknehmen"""
    if not dran("betten", name): return
    b = int(blende * SR); w = np.sin(np.linspace(0, np.pi / 2, b))[:, None]; aus = None
    for t in teile:
        x = filt(quelle(t[0], kan)[int(t[1] * SR):int(t[2] * SR)], f); x = x if x.ndim > 1 else x[:, None]; e = np.sqrt(ndimage.uniform_filter1d((kweight(x) ** 2).mean(1), int(glatt * SR), mode="nearest")) + 1e-6; x = x * ((np.median(e) / e) ** dyn)[:, None]; x = x / np.sqrt((kweight(x) ** 2).mean())
        if aus is None: aus = x
        else: aus = np.concatenate([aus[:-b], aus[-b:] * w[::-1] + x[:b] * w, x[b:]])
    n = len(aus) - b; y = aus[:n].copy(); y[:b] = aus[:b] * w + aus[n:] * w[::-1]; y = y * 10 ** ((ziel - lufs(y if kan > 1 else np.repeat(y, 2, 1) * .5 ** .5)) / 20)
    if np.abs(y).max() > .89: y = np.asarray(limit(y if kan > 1 else np.repeat(y, 2, 1), .89), float)[:, :kan]
    ogg(name, y, "umgebung", True, q)
def betten():
    bett("stadt_tag", [("a41690", 60, 131)], -25.)                                                     # Kronshagen, Wohnviertel, Sonntagnachmittag
    bett("haupt_tag", [("a69936", 18, 88)], -24., (60, 0))                                             # Muenchen, mehrspurige Strasse in der Naehe
    bett("stadt_nacht", [("a50010", 6.5, 35.8), ("a50010", 117, 150)], -31., (90, 0), glatt=3., dyn=.85)     # Schwarzwalddorf um Mitternacht
    bett("haupt_nacht", [("a35353", 1, 70)], -27., (70, 0))                                            # Graz, Strasse am Abend
    bett("wald", [("a27159", 6, 74)], -27., (110, 0))                                                  # Essen, Winkhauser Tal, unter Baeumen
    bett("feld", [("a73069", 112, 172)], -30., (90, 0))                                                # Nordfriesland, Landstrasse zwischen zwei Autos
    bett("parkplatz", [("a19057", 52, 122)], -26., (90, 0), glatt=2.5, dyn=.7)                         # Potsdam, Parkplatz
    bett("platz_abend", [("a37415", 22, 92)], -27., (120, 0))                                          # Aarau, Kirchplatz am Abend
    bett("gastraum", [("a36861", 62, 122)], -26., (120, 0), kan=1)                                     # Raststaette, Geschirr und Stimmen durcheinander
    bett("wind_baeume", [("a30106", 40, 110)], -26.5, (110, 0), glatt=20.)                             # Berlin, Pappeln
    bett("wind_offen", [("a24436", 20, 90)], -27.5, (70, 0), glatt=20.)                                # Berlin, Wind im Gras
    bett("grillen", [("a32859", 8, 78)], -30., (250, 0))                                               # Niedertiefenbach, Grillen nachts
    bett("regen", [("a20517", .5, 33.5)], -22.5, (90, 0), blende=2.5)                                  # Leipzig, Strasse bei Regen
    bett("regen_stark", [("a28892", 3, 38)], -20.5, (90, 0), blende=2.5)                               # Siegburg, Starkregen
    bett("brunnen", [("a15905", 10, 60)], -23.5, (110, 0), kan=1); bett("bach", [("a50109", 60, 130)], -25.5, (130, 0), kan=1); bett("autobahn", [("a69936", 96, 160)], -24.5, (50, 0), kan=1)
# ================================================================ KIRCHTURMUHR: Viertel = Bissingen an der Teck, Stunden = ein Dorf im Schwarzwald um Mitternacht (zwoelf Schlaege am Stueck)
VIERTEL = (234.10, 236.00, 249.); STUNDEN = [50.28 + d for d in (0, 2.66, 5.10, 7.62, 10.08, 12.56, 15.10, 17.58, 20.08, 22.54, 25.08, 27.60)] + [89.]
def glocken():
    if not dran("glocken"): return
    f = (170, 9000); h = lambda q, a, b: filt(quelle(q)[int((a - .4) * SR):int(b * SR)], f)[int(.4 * SR):]
    v1 = rand(h("a28442", VIERTEL[0], VIERTEL[1] + .06), .012, .06); v2 = rand(h("a28442", VIERTEL[1], VIERTEL[2]), .012, 5.); st = lambda n: rand(h("a50010", STUNDEN[12 - n], STUNDEN[12]), .012, 5.)
    v1, v2 = v1 / np.abs(v2).max(), v2 / np.abs(v2).max(); sg = np.abs(st(12)).max()
    def viertel(n):
        y = np.zeros(int((n - 1) * 1.9 * SR) + len(v2))
        for i in range(n): x = v2 if i == n - 1 else v1 * (1 - .06 * (i % 2)); o = int(i * 1.9 * SR); y[o:o + len(x)] += x
        return y
    for n in (1, 2, 3): ogg("glocke_v%d" % n, .5 * viertel(n), "umgebung", q=3)
    for n in range(1, 13):
        v = viertel(4); x = st(n) / sg * .95; o = int((3 * 1.9 + 4.4) * SR); y = np.zeros(max(len(v), o + len(x))); y[:len(v)] += v; y[o:o + len(x)] += x; ogg("glocke_h%d" % n, .5 * y, "umgebung", q=3)
# ================================================================ POLIZEI: echtes deutsches Martinshorn (zwei Aufnahmen aus Muenchen), Funk und Lautsprecher mit echter Stimme, Woerter nicht zu verstehen
def freistellen(x, tief=-26., n=2048):
    """Strassenrauschen unter dem Horn weg: je Frequenz der leise Pegel (20 % der Zeit) als Grund, alles darunter abgesenkt. Der Nachhall der Strasse bleibt"""
    h = n // 4; w = np.hanning(n); z = np.concatenate([np.zeros(n), x, np.zeros(n)]); S = np.array([np.fft.rfft(z[i:i + n] * w) for i in range(0, len(z) - n, h)]); P = np.abs(S) ** 2; g = np.percentile(P[4:-4], 20, 0); g = ndimage.median_filter(g, 41); G = np.clip(1 - 5. * g / (P + 1e-20), 10 ** (tief / 20), 1) ** 1.; G = ndimage.uniform_filter(G, (2, 3))
    y = np.zeros(len(z)); 
    for k, i in enumerate(range(0, len(z) - n, h)): y[i:i + n] += np.fft.irfft(S[k] * G[k], n) * w
    return y[n:n + len(x)] / 1.5
def horn(name, q, a, b, f0, f1, perioden, zu=440., f=(400, 7500)):
    """a..b = ganze Tatue-Perioden. Tonhoehe wandert in der Aufnahme von f0 nach f1 (Doppler, Hz des tiefen Tons): auf zu Hz geradeziehen (DIN 14610: 360 bis 630 Hz, tief und hoch im Verhaeltnis 1 zu 1,33). Lautstaerkewellen heraus, Ende in den Anfang blenden"""
    L = (b - a) / perioden; x = freistellen(filt(quelle(q)[int((a - .5) * SR):int((b + 1.2) * SR)], f)); n = len(x); t = np.arange(n) / SR - .5; v = np.interp(t, [0, b - a], [f0, f1]) / zu; pos = np.concatenate([[0], np.cumsum(v)]); ziel = np.arange(0, pos[-2])
    x = np.interp(np.interp(ziel, pos[:-1], np.arange(n)), np.arange(n), x); st = lambda s: int(np.interp((s - a + .5) * SR, np.arange(n), pos[:-1])); x = eben(x, .35, .85); i0, i1 = st(a), st(b); m = int(.03 * SR)
    w = np.sin(np.linspace(0, np.pi / 2, m)); y = x[i0:i1].copy(); y[:m] = y[:m] * w + x[i1:i1 + m] * w[::-1]; print("    %s: Periode %.2f s, Zug %.2f bis %.2f" % (name, L * f0 / zu, zu / f0, zu / f1)); raus(name, y, soll("sirene"), True, ogg=True)
def ohneworte(q, a, sek, saat, lang=(.10, .23)):
    """echte Stimme, Silben an leisen Stellen geschnitten und vertauscht: klingt nach Deutsch, sagt aber nichts"""
    r = np.random.default_rng(saat); x = filt(quelle(q)[int(a * SR):int((a + sek * 1.7) * SR)], (90, 9000)); h = np.sqrt(np.maximum(ndimage.uniform_filter1d(x * x, int(.02 * SR)), 0)); laut = h > h.max() * .04; k = [0]
    while k[-1] < len(x) - int(lang[1] * SR): i = k[-1] + int(lang[0] * SR); j = i + int(np.argmin(h[i:k[-1] + int(lang[1] * SR)])); k.append(j)
    st = [(u, v) for u, v in zip(k[:-1], k[1:]) if laut[u:v].mean() > .35]; o = list(range(len(st)))
    for _ in range(400):
        r.shuffle(o)
        if all(abs(p - q_) > 1 for p, q_ in zip(o, o[1:])): break
    m = int(.007 * SR); w = np.linspace(0, 1, m); y = np.zeros(0)
    for z, i in enumerate(o):
        u, v = st[i]; t = x[max(0, u - m):v].copy(); t[:m] *= w[:len(t[:m])]; t[-m:] *= w[::-1]
        if len(y) > m: y = np.concatenate([y[:-m], y[-m:] + t[:m], t[m:]])
        else: y = t
        if z % 6 == 5: y = np.concatenate([y, np.zeros(int(r.uniform(.05, .14) * SR))])      # Atempause
        if len(y) > sek * SR: break
    return rand(y[:int(sek * SR)], .004, .03)
def funkgeraet(x, band_=(420, 2750), stoss=2.6, rausch_=.05, saat=0):
    """kleiner Lautsprecher: schmales Band, stark verdichtet, leicht uebersteuert, Rauschen des Kanals (Aufnahme 334149)"""
    x = filt(x, band_); h = np.sqrt(np.maximum(ndimage.uniform_filter1d(x * x, int(.05 * SR)), 0)) + 1e-4 * np.abs(x).max(); x = x / h ** .6; x = x / np.abs(x).max(); x = np.tanh(x * stoss) / np.tanh(stoss); n = filt(quelle(334149)[int((1 + saat % 4) * SR):][:len(x)], band_); n = np.resize(n / np.abs(n).max(), len(x)); return filt(x + n * rausch_, (band_[0] * .9, band_[1] * 1.15))
def polizei():
    if not dran("polizei"): return
    horn("sirene_1", "a69936", 169.49, 175.12, 491., 488.5, 4, 470.); horn("sirene_2", "a27029", 5.73, 9.94, 381.6, 392.4, 3, 378., (700, 7500))
    for i, (q, a, sek) in enumerate([("l_heimarbeit_fm", 24., .9), ("l_zwiesprache_hok", 30., 1.3), ("l_heimarbeit_fm", 41., 1.6), ("l_werwolf_ke", 26., .8), ("l_zwiesprache_hok", 52., 2.0), ("l_heimarbeit_fm", 60., .55)]):
        y = funkgeraet(ohneworte(q, a, sek, 10 + i), saat=i); vor, nach = filt(stueck("pakl/v2_switch_01", 0, .3), (500, 0)), filt(stueck("pakl/v2_switch_02", 0, .3), (500, 0)); r = filt(quelle(334149)[int((2.2 + i * .3) * SR):][:int(.11 * SR)], (500, 3600)); r = rand(r / np.abs(r).max(), .001, .02)
        x = np.zeros(int((sek + .55) * SR)); 
        for t, o, g in ((vor, 0, .35), (y * .8, int(.05 * SR), 1.), (r, int((.06 + sek) * SR), .7), (nach, int((.15 + sek) * SR), .3)): t = t / max(np.abs(t).max(), 1e-6) * g; x[o:o + len(t)] += t[:len(x) - o]
        raus("funk_%d" % (i + 1), x, soll("funk"), False)
    for i, (q, a, sek) in enumerate([("l_heimarbeit_fm", 34., 1.9), ("l_sonnetxxi_db", 28., 1.7), ("l_heimarbeit_fm", 50., 2.4)]):      # Druckkammerlautsprecher auf dem Dach
        y = funkgeraet(ohneworte(q, a, sek, 30 + i, (.13, .27)), (480, 3900), 1.7, .015, i); y = y + .5 * filt(y, (1050, 1700)); raus("durchsage_%d" % (i + 1), np.concatenate([y, np.zeros(int(.1 * SR))]), soll("funk") + 5, False)
    raus("anhaltesignal_1", rand(filt(quelle(159743)[int(1.42 * SR):int(2.85 * SR)], (300, 9000)), .02, .10), soll("anhaltesignal"), False); raus("anhaltesignal_2", rand(filt(quelle(159743)[int(3.0 * SR):int(4.1 * SR)], (300, 9000)), .02, .10), soll("anhaltesignal"), False)
# ================================================================ LADEN: Kasse aus Schublade, Muenzen, Schein, ohne gezogene Glocke
def laden():
    if not dran("laden"): return
    lade = lambda g=1.: rand(filt(quelle(79063)[:int(.58 * SR)], (210, 0)), .003, .12) * g; mz = lambda a, b: rand(filt(quelle(407143)[int(a * SR):int(b * SR)], (250, 0)), .003, .12); st = lambda q, a, b, f=(250, 0): rand(filt(quelle(q)[int(a * SR):int(b * SR)], f), .002, .12)
    norm = lambda x, g: x / np.abs(x).max() * g
    def mix(d, *t):
        y = np.zeros(int(d * SR))
        for x, o, g in t: i = int(o * SR); x = norm(x, g); y[i:i + len(x)] += x[:len(y) - i]
        return rand(y, .001, .08)
    raus("kasse_1", mix(1.0, (lade(), 0, .8), (mz(.44, .77), .42, .8)), soll("kasse") - 3, False); raus("kasse_2", mix(1.05, (lade(), 0, .7), (mz(.96, 1.37), .38, .9)), soll("kasse") - 3, False)
    raus("kasse_3", mix(1.0, (lade(), 0, .75), (st(349274, .06, .40), .40, .7), (mz(1.90, 2.03), .62, .5)), soll("kasse") - 3, False); raus("kasse_4", mix(1.15, (lade(), 0, .7), (mz(1.67, 1.76), .36, .5), (mz(1.9, 2.35), .5, .8)), soll("kasse") - 3, False)
    for i, k in enumerate((2.03, 7.89, 13.68)): raus("handy_brummt_%d" % (i + 1), rand(filt(quelle(182857)[int((k - .02) * SR):int((k + .80) * SR)], (60, 9000)), .01, .06), -25., False)      # Handy auf dem Tisch, zwei Stoesse
    kl = lambda a, b: st(425641, a, b, (120, 0))
    raus("paket_1", mix(1.9, (kl(1.41, 1.90), 0, .7), (kl(6.95, 8.16), .62, .8)), -21., False); raus("paket_2", mix(2.0, (kl(14.47, 15.24), 0, .8), (kl(5.44, 5.80), .92, .8), (kl(9.50, 9.93), 1.42, .7)), -21., False); raus("paket_3", mix(2.1, (kl(15.87, 16.67), 0, .8), (kl(13.33, 13.66), .95, .7), (kl(23.37, 23.78), 1.42, .8)), -21., False)
# ================================================================ PUNKTE: Kunststueck geschafft, Rekord. Ein paar Muenzen, die weich ineinander rutschen (Geldbeutel).
def punkte():
    """Vorher fiel eine einzelne Muenze in eine Pfanne: 10 ms Metallschlag, 24 dB ueber dem Nachklang. Neben dem leisen E Ride klang das wie ein Schlag am Fahrzeug.
    Darum: viele kleine Beruehrungen statt eines Schlags, nichts unter 900 Hz (da sitzen die Schlaege am Moped), Spitzen eingeebnet, weich hinein und hinaus."""
    if not dran("punkte"): return
    for i, (a, b) in enumerate(((.44, .80), (.94, 1.31), (1.66, 2.04), (.60, .97))):
        x = filt(quelle(407143)[int(a * SR):int(b * SR)], (900, 11000)); h = np.sqrt(ndimage.uniform_filter1d(x * x, int(.008 * SR))) + 1e-6; x = x / np.maximum(h, np.percentile(h, 45)) ** .72
        raus("stunt_%d" % (i + 1), rand(x, .012, .14), -27., False)
if __name__ == "__main__":
    os.makedirs(ZIEL + "/fx", exist_ok=True); os.makedirs(ZIEL + "/umgebung", exist_ok=True)
    autos(); betten(); glocken(); polizei(); laden(); punkte()
