"""FAHRGERAEUSCHE AUS ECHTEN AUFNAHMEN (ab 0.2.2): Bremse, Reifen, Kette, Fahrtwind, nasse Strasse, Rutschen, Helm, Verkleidung.
Schneidet, legt Stuecke uebereinander, filtert und gleicht die Lautheit an; nichts wird gerechnet. Quellen: docs/QUELLEN.md
Aufruf:  TONROH=<Ordner mit Aufnahmen> TONZIEL=<Ordner> python3 synth_audio_fahren.py [name ...]
Ordner TONROH: <Nummer>.wav = freesound/FSD50K; nb/ne/nf.wav = Mitfahrt Nairobi (archive.org) Sekunde 640-690, 1040-1080, 505-540;
s_bauch/gleit/klein/foley = SSE METAL, s_skida/b/d/e = SSE VEHICLES (Skid), s_schlag = SSE CHAINS (Namen in dieser Reihenfolge in docs/QUELLEN.md);
alt_* = rollen_asphalt/pflaster/schotter/gras, kratzen_metall, scrape, raste_schleift aus synth_audio_aufnahmen.py bzw. synth_audio_zusatz.py (Stand 0.2.1).
Einspielen: Dateien neu schreiben und umbenennen, dann tools/import.sh. Gespielt wird alles in scripts/audio/roll_audio.gd.
korn(): eine kurze gleichmaessige Stelle wird zur langen Schleife. Zufaellige Stuecke, weich ueberblendet, nie zweimal hintereinander
dieselbe Stelle: dadurch wiederholt sich nichts hoerbar. Die Schleife schliesst ohne Naht, weil im Kreis geschrieben wird."""
from synth_audio_dsp import *
import subprocess
from scipy.ndimage import minimum_filter1d, uniform_filter1d
ROH = os.environ.get("TONROH", "roh"); ZIEL = os.environ.get("TONZIEL", "neu"); _X = {}
def ton(n, a=0., b=None, st=False):
    """Aufnahme n (Nummer bei freesound, s_* = SSE-Bibliothek, n? = Mitfahrt Nairobi, alt_* = Klang aus dem Spiel vor diesem Umbau), Sekunde a bis b"""
    if (n, st) not in _X:
        p = next(os.path.join(ROH, n + e) for e in (".wav", ".flac", ".mp3") if os.path.exists(os.path.join(ROH, n + e)))
        o = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-f", "f32le", "-ac", "2" if st else "1", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
        x = np.frombuffer(o, np.float32).astype(float); _X[n, st] = x.reshape(-1, 2) if st else x
    x = _X[n, st]; return x[int(a * SR):None if b is None else int(b * SR)].copy()
def farbe(y, *H):
    n = len(y); N = n + 8192; f = np.fft.rfftfreq(N, 1 / SR); X = np.fft.rfft(y, N, axis=0)
    for h in H: g = h(f); X = X * (g if y.ndim == 1 else g[:, None])
    return np.fft.irfft(X, N, axis=0)[:n]
def rund(y, *H):
    """Filter auf eine Schleife: im Kreis, damit die Naht bleibt"""
    f = np.fft.rfftfreq(len(y), 1 / SR); X = np.fft.rfft(y, axis=0)
    for h in H: g = h(f); X = X * (g if y.ndim == 1 else g[:, None])
    return np.fft.irfft(X, len(y), axis=0)
def hoeher(y, q): return np.interp(np.arange(0, len(y) - 1, q), np.arange(len(y)), y)
def eben(y, sek=.12, k=.7):
    """langsame Pegelschwankung zum Teil herausnehmen"""
    w = int(sek * 2 * SR) | 1; e = np.sqrt(np.maximum(uniform_filter1d(uniform_filter1d(y * y, w), w), 0) + 1e-12); return y * (np.median(e) / e) ** k
def norm(y): return y / (np.sqrt((y * y).mean()) + 1e-12)
def korn(q, sek, lang=(.2, .4), zieh=.0, blende=.4, seed=1):
    """q = Liste gleichmaessiger Stellen -> Schleife von sek Sekunden aus zufaelligen Stuecken"""
    r = np.random.default_rng(seed); N = int(sek * SR); y = np.zeros(N); p = 0; ges = np.array([len(a) for a in q], float); alt = []
    while p < N:
        L = int(r.uniform(*lang) * SR); L = min(L, int(min(ges) * .9)); L = L if N - p > L else max(N - p, int(.08 * SR)); F = int(L * blende); z = 2 ** (r.uniform(-zieh, zieh) / 12)
        best = -1.
        for _ in range(10):      # von zehn Stellen die nehmen, die am weitesten weg ist von den letzten vier
            i0 = int(r.choice(len(q), p=ges / ges.sum())); s0 = int(r.integers(0, max(1, len(q[i0]) - int((L + F) * z) - 2))); d = min([abs(s0 - b) if i0 == a else 9e9 for a, b in alt[-4:]] or [9e9])
            if d > best: best, i, s = d, i0, s0
        alt.append((i, s)); g = hoeher(q[i][s:s + int((L + F) * z) + 2], z)[:L + F]; w = np.ones(len(g)); m = min(F, len(g) // 2); t = np.sin(np.pi / 2 * (np.arange(m) + .5) / m); w[:m] = t; w[-m:] = np.minimum(w[-m:], t[::-1])
        k = (p + np.arange(len(g))) % N; np.add.at(y, k, g * w); p += L
    return y
def lang(y, fade): return loopify(y, int(fade * SR))
def huelle(y, an, ab):
    n = max(1, int(an * SR)); m = int(ab * SR); y = y.copy(); y[:n] *= .5 - .5 * np.cos(np.pi * np.arange(n) / n); y[-m:] *= (.5 + .5 * np.cos(np.pi * np.arange(m) / m)) ** 1.5; return y
def auf(sek, *teile):
    """Schlaege legen: (Ton, ab Sekunde, Faktor)"""
    z = np.zeros(int(sek * SR))
    for y, a, g in teile: o = int(a * SR); m = min(len(y), len(z) - o); z[o:o + m] += y[:m] * g
    return z
def raus(n, y, laut, spitze=.89, schleife=False):
    w = int(.0015 * SR); s = np.abs(y) if y.ndim == 1 else None
    for i in range(4):
        y = y * db(np.clip(laut - lufs(y, SR, False), -60, 4 if i else 60)); a = np.abs(y) if y.ndim == 1 else np.abs(y).max(1); g = np.minimum(1, spitze / np.maximum(a, 1e-9)); m = "wrap" if schleife else "nearest"
        g = uniform_filter1d(minimum_filter1d(g, 2 * w + 1, mode=m), w, mode=m); y = np.clip(y * (g if y.ndim == 1 else g[:, None]), -spitze, spitze)
    p = os.path.join(ZIEL, n + ".wav"); write_wav(p, y, SR, loop=schleife); print("%-22s %5.2f s  Spitze %.2f  %.1f LUFS" % (n, len(y) / SR, np.abs(y).max(), lufs(y, SR, False)), flush=True)
def H(f): return lambda x: hp(x, f)
def T(f): return lambda x: lp(x, f)
def B(f, g, q=1.): return lambda x: bell(x, f, g, q)

def fahrtwind():
    # Mitfahrt auf dem Motorrad durch Nairobi, Mikrofon im Wind. Ruhige schnelle Stelle ohne Verkehr; die tiefste Wucht vom Mikrofon gebremst, sonst droehnt es
    y = lang(ton("nb", 3., 22.2, True), 1.2); raus("fahrtwind", rund(y, H(55), B(70, -6, .9), B(320, 3, .5), B(1500, 5, .5)), -19., schleife=True)
    y = lang(ton("ne", 18., 33.2, True), 1.2); raus("fahrtwind_schnell", rund(y, H(70), B(85, -6, .9), B(900, 3, .5), B(3500, 7, .45)), -19., schleife=True)
def rollen():
    # Asphalt: Reifen dicht am Mikrofon (15 mph) und der Teil ueber 400 Hz aus der Motorrad-Mitfahrt (Reifen, Kette, Luft unter dem Moped)
    r = [ton("60042"), ton("60044")]; r = [eben(farbe(a[int(.4 * SR):-int(.4 * SR)], H(45))) for a in r]; m = eben(farbe(ton("ne", 2, 38), lambda f: hp(f, 420, 3)), .3, .5)
    y = norm(korn(r, 11., (.6, 1.1), .3, .4, 3)) + .55 * norm(lang(m[:int(11.8 * SR)], .8)[:11 * SR]); raus("rollen_asphalt", rund(y, T(4600)), -20., schleife=True)
    # schneller: dieselben Reifen heller, dazu aus der Mitfahrt alles ueber 150 Hz. Unten bleibt es voll, sonst klingt es nach Rauschen statt nach Strasse
    a = ton("alt_rollen_asphalt"); m = farbe(ton("nf", 2, 34), lambda f: hp(f, 150, 2))
    y = .55 * norm(korn([farbe(a, H(160))], 13., (.5, 1.1), .2, .4, 4)) + .5 * norm(korn(r, 13., (.6, 1.1), .3, .4, 30)) + .8 * norm(lang(m[:int(13.8 * SR)], .8)[:13 * SR]); raus("rollen_tempo", rund(y, H(50), B(900, 2, .7), B(3000, 2, .6), T(7500)), -20., schleife=True)
    # Pflaster, Schotter, Wiese: dieselben Aufnahmen wie vorher, aus 6 bis 7 Sekunden werden 12 bis 13 ohne hoerbare Wiederholung
    for n, sek, l, seed in (("pflaster", 13., (.3, .75), 31), ("schotter", 12., (.35, .8), 32), ("gras", 12., (.3, .7), 33)): raus("rollen_" + n, korn([farbe(ton("alt_rollen_" + n), H(45))], sek, l, .5, .4, seed), lufs(ton("alt_rollen_" + n), SR, False), schleife=True)
def nass():
    # ein Motorrad faehrt dicht vorbei, die Strasse ist nass: nur Spritzwasser und Reifen (ueber 900 Hz), dazu ein Auto, dem das Mikrofon folgt
    a = eben(farbe(ton("249920", 9.15, 10.75), lambda f: hp(f, 900, 4)), .08, .9); x = ton("425529"); e = uniform_filter1d(x * x, SR); i = int(e.argmax()); b = eben(farbe(x[max(0, i - SR):i + SR], H(500)), .1, .9)
    raus("rollen_nass", rund(.8 * norm(korn([a], 11., (.25, .5), .4, .5, 5)) + .6 * norm(korn([b], 11., (.4, .8), .3, .5, 6)), B(5000, 3, .5), T(12000)), -21., schleife=True)
def bremse():
    # ein echtes Moped bremst (Trommel): nur die gleichmaessige Stelle, wird zur langen Schleife
    m = eben(farbe(ton("124597", .10, .98), H(240)), .05, .9); y = korn([m], 7., (.16, .3), .5, .5, 7); raus("bremse_reibt", rund(y, B(2300, -2, 1.2), B(480, 4, .7)), -20., schleife=True)
    # Scheibe: heller und feiner, Metall auf Belag (dieselbe Bremsung oben herum, dazu das Zischen am Ende)
    y = korn([eben(farbe(ton("124597", .10, 1.02), lambda f: hp(f, 1500, 2)), .05, .9)], 7., (.12, .25), .8, .5, 8); raus("bremse_scheibe", rund(y, B(6500, 7, .6), B(2300, -5, 1.)), -22., schleife=True)
    # kurz vor dem Stand piept eine Ducati mit der Scheibe
    for i, (n, a, b, h, q) in enumerate((("338126", 5.13, 5.36, 2300, .93), ("338126", 5.13, 5.36, 2300, .80), ("338128", 2.95, 3.45, 1900, 1.0), ("194968", .02, .52, 1300, .94))): raus("bremse_piept_%d" % (i + 1), huelle(hoeher(farbe(ton(n, a, b), lambda f, h=h: hp(f, h, 4), T(11000)), q), .03, .12), -24.)
    # Belag weg: langes Kreischen (Strasse, Fahrzeug bremst; dazu ein kurzes Quietschen)
    a = eben(farbe(ton("90845", .55, 3.9), lambda f: hp(f, 2600, 5)), .05, .9); b = eben(farbe(ton("194968", .1, .5), lambda f: hp(f, 1300, 4)), .04, .9)
    raus("bremse_quietscht", norm(korn([hoeher(a, .88)], 9., (.9, 1.6), .12, .3, 9)) + .4 * norm(korn([b], 9., (.22, .34), .3, .5, 10)), -18., schleife=True)
def reifen():
    # blockiert oder quer: Gummi auf Asphalt in Hilversum, schmaler Reifen = etwas hoeher; dazu Schlittern aus der SSE-Bibliothek
    a = eben(farbe(ton("104026", .13, 1.12), H(500)), .05, .9); b = eben(farbe(ton("s_skida", 6.7, 9.9), H(420)), .08, .8); c = eben(farbe(ton("s_skidb", 3.35, 6.2), H(380)), .08, .8)
    raus("reifen_quietschen", norm(korn([hoeher(a, 1.03)], 9., (.3, .55), .5, .45, 12)) + .7 * norm(korn([hoeher(b, 1.12)], 9., (.5, .9), .4, .4, 13)) + .4 * norm(korn([c], 9., (.4, .8), .4, .4, 14)), -17., schleife=True)
    # Reifen dreht durch: echter Burnout eines Motorrads ohne den Motor darunter, dazu reissender Gummi
    a = eben(farbe(ton("180671", .35, 2.95), lambda f: hp(f, 820, 4)), .06, .85); raus("reifen_burnout", rund(norm(korn([a], 10., (.35, .7), .4, .4, 15)) + .75 * norm(korn([farbe(c, lambda f: hp(f, 350, 2))], 10., (.4, .8), .6, .4, 16)) + .22 * norm(korn([hoeher(eben(farbe(ton("104026", .13, 1.12), H(700)), .05, .9), .94)], 10., (.25, .45), .8, .45, 17)), B(1300, 2, .7)), -17., schleife=True)
    # auf Schotter und Wiese: Auto rutscht auf Erde, Motor aus
    a = eben(farbe(ton("s_skide", 2.7, 5.3), H(90)), .1, .8); r = np.concatenate([ton("s_skidd", x, x + 2.) for x in (9., 24.)]); r = eben(farbe(r, H(150)), .1, .7)
    raus("rutschen_schotter", norm(korn([a], 9., (.4, .8), .5, .4, 18)) + .6 * norm(korn([r], 9., (.3, .6), .5, .4, 19)), -17., schleife=True)
def kette():
    # echte Stahlkette laeuft ueber ein Kettenrad (langsam, jedes Glied einzeln). Am Moped kommen die Glieder viel schneller: dieselben Schlaege dichter gelegt
    x = farbe(ton("88468"), H(170), T(9500)); e = np.abs(x); e = uniform_filter1d(e, int(.002 * SR)); k = signal.find_peaks(e, height=np.percentile(e, 97), distance=int(.035 * SR))[0]; k = [i for i in k if 300 < i < len(x) - 2600]; S = [huelle(x[i - 90:i + 1900], .001, .025) for i in k]; S = [s / np.abs(s).max() for s in S]; r = np.random.default_rng(20)
    def lauf(rate, sek, streu, umlauf):
        N = int(sek * SR); y = np.zeros(N); n = int(rate * sek); alt = -1
        for j in range(n):
            i = int(r.integers(len(S))); i = (i + 1) % len(S) if i == alt else i; alt = i; p = int((j + r.normal(0, streu)) / n * N) % N; g = (.55 + .45 * r.random()) * (1 + .16 * np.sin(2 * np.pi * round(sek / umlauf) * j / n)); np.add.at(y, (p + np.arange(len(S[i]))) % N, S[i] * g)
        return y
    raus("kette", rund(lauf(46, 9., .16, 1.5), B(3800, -7, .5), T(4200)), -24., schleife=True); raus("kette_schnell", rund(lauf(150, 9., .22, .75), B(900, 4, .7), B(4200, -7, .5), T(4800)), -24., schleife=True)
    # Kette schlaegt auf Schwinge und Ritzel: harter Schlag auf eine Kette, danach klappern ein paar Glieder nach
    h = ton("s_schlag", 40, 60); e = uniform_filter1d(np.abs(h), 200); pk = [i for i in signal.find_peaks(e, height=e.max() * .3, distance=SR // 2)[0] if i > 600 and i + SR // 4 < len(h)][:5]
    for j, i in enumerate(pk):
        s = huelle(farbe(h[i - 500:i + SR // 5], H(130), T(5200)), .003, .12); s /= np.abs(s).max(); t = [(s, .0, 1.)]; o = .012
        for m in range(5): o += r.uniform(.014, .034); t.append((S[int(r.integers(len(S)))], o, .55 * .75 ** m))
        raus("kette_schlag_%d" % (j + 1), farbe(auf(.34, *t), lambda f: bell(f, 380, 4, .8)), -20.)
def sturz():
    # Metall schlittert ueber Zement (SSE), Blechstreifen; dazu die bisherige Fassung leise darunter
    a = eben(ton("s_bauch", 3.3, 7.8), .15, .6); g = ton("s_gleit"); e = uniform_filter1d(g * g, int(.05 * SR)); g = eben(farbe(g[e > e.max() * .12], H(200)), .1, .6); alt = ton("alt_kratzen_metall")
    raus("kratzen_metall", rund(norm(korn([a], 10., (.5, 1.), .4, .35, 21)) + .4 * norm(korn([g], 10., (.3, .7), .6, .4, 22)) + .4 * norm(korn([alt], 10., (.5, 1.), .3, .4, 23)), H(110)), -15.1, schleife=True)
    # Wheelie-Scrape (Halter und Auspuff auf der Strasse) und Fussraste in der Kurve: laenger und mit dem Blech auf Zement, damit es nicht nach Stuhlbein klingt
    b = eben(farbe(ton("s_bauch", 3.3, 7.8), lambda f: hp(f, 420, 2)), .1, .7)
    for n, h, g1, laut, seed in (("scrape", 260, .75, -15.5, 24), ("raste_schleift", 900, .5, -17., 26)): raus(n, rund(norm(korn([farbe(ton("alt_" + n), H(120))], 9., (.3, .7), .5, .4, seed)) + g1 * norm(korn([hoeher(b, 1.12)], 9., (.3, .8), .6, .4, seed + 1)), H(h), B(3000, 3, .6)), laut, schleife=True)
    # Helm schlaegt auf: Klopfen auf einen Mopedhelm, dazu der dumpfe Koerper eines Reifenschlags
    d = ton("267921", 2.12, 2.4); d = farbe(d / np.abs(d).max(), T(420))
    for i, a in enumerate((.868, .942, 1.128)): s = farbe(ton("378337", a, a + .07), H(260), T(8500)); s = huelle(s / np.abs(s).max(), .002, .04); raus("helm_schlag_%d" % (i + 1), auf(.4, (hoeher(s, .9), .0, 1.), (huelle(d, .001, .1), .0, .5), (hoeher(s, 1.02), .085 + .03 * i, .22), (s, .19 + .02 * i, .10)), -17.)
    # Verkleidung: Plastik bricht und klappert nach
    p = [ton("272065", .015, .75), ton("272065", 1.015, 1.95), ton("249873", .06, .9)]; v = [ton("s_klein", 1.1, 1.8), ton("s_klein", .55, 1.1), ton("s_foley", .1, .8)]
    for i in range(3): x = huelle(farbe(p[i], H(170)), .002, .2); y = huelle(farbe(v[i], H(300), T(7000)), .01, .25); raus("plastik_bruch_%d" % (i + 1), auf(1., (x / np.abs(x).max(), 0., 1.), (y / np.abs(y).max(), .04, .28)), -18.)
def kleines():
    # Stoss von unten: eine echte Schwalbe scheppert (sie wird auf den Staender gezogen), Bleche, Staender und Kette. Der dumpfe Reifenschlag kommt im Spiel dazu
    x = farbe(ton("488696"), H(210), T(9000), B(700, 3, .7)); st = []
    for a, b in ((.80, 1.32), (11.9, 12.3), (12.72, 13.2), (22.7, 23.2), (23.58, 24.15)):
        t = x[int(a * SR):int(b * SR)]; i = int(np.argmax(np.abs(t) > .3 * np.abs(t).max())); t = t[max(0, i - int(.002 * SR)):]; st.append(huelle(t / np.abs(t).max(), .0015, .12))
    for i in range(6): raus("moped_klappert_%d" % (i + 1), auf(.46, (hoeher(st[i % 5], (1., 1.04, .97, 1.02, .96, 1.07)[i]), 0., 1.), (hoeher(st[(i * 2 + 2) % 5], 1.05), .055 + .018 * i, .32)), -19.)
    y = ton("198612", .625, 1.36); raus("hupe_50er", korn([farbe(y, H(200))], 2.4, (.4, .5), 0., .3, 24), -14.5, schleife=True)
    for i, (n, a, b, q) in enumerate((("158891", .352, .47, 1.), ("158891", 2.095, 2.24, 1.), ("158891", .352, .47, .93), ("158891", 2.095, 2.24, 1.08), ("488696", 22.62, 22.76, 1.))): raus("kupplung_hebel_%d" % (i + 1), auf(.17, (huelle(hoeher(farbe(ton(n, a, b), H(250), T(8000)), q), .003, .06), 0., 1.)), -23., .85)
TEILE = dict(fahrtwind=fahrtwind, rollen=rollen, nass=nass, bremse=bremse, reifen=reifen, kette=kette, sturz=sturz, kleines=kleines)
if __name__ == "__main__":
    os.makedirs(ZIEL, exist_ok=True)
    for n in sys.argv[1:] or TEILE: TEILE[n]()
