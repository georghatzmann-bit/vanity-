"""ACHTUNG ab 0.2.2: bremse_quietscht, kette, reifen_quietschen, rutschen_schotter, rollen_*, kratzen_metall, scrape, raste_schleift, fahrtwind kommen jetzt aus tools/synth_audio_fahren.py. Hier nicht neu bauen, sonst ist der alte Klang wieder da.
GERAEUSCHE UND UMGEBUNG AUS ECHTEN AUFNAHMEN (ab 0.2.2, vorher gerechnet). Baut assets/audio/fx und umgebung aus freien Aufnahmen (CC0, CC BY; Liste: docs/QUELLEN.md).
Aufruf: TONROH=<Ordner mit <Nummer>.wav und pakl/> TONZIEL=<Ordner> python3 synth_audio_aufnahmen.py [name ...]   ohne Namen: alles
  ein(name, [Fassung, ...])   Einzelklang; Fassung = Liste von Schichten (Quelle, von, bis, dB, Verzug s, Tonhoehe, Filter)
  rausch(name, sek, Stellen)  Schleife aus Geraeusch: lange Koerner aus der Aufnahme, zufaellig gereiht, ringfoermig ueberblendet: keine Naht, keine erkennbare Wiederholung
  klang(name, sek, Stelle)    Schleife aus einem Ton: Stuecke werden phasenrichtig aneinandergesetzt
Aufnahmen holen (Nummer = freesound-Nummer): fast alle liegen als <Nummer>.wav im Datensatz FSD50K (huggingface.co/datasets/Fhrozen/FSD50k, clips/dev oder clips/eval). Nur auf freesound.org selbst:
  104351 104361 152809 349398 378351 422431 422437 440588 465700 488696 697379. pakl/ = Pakete von rubberduck (opengameart.org, 100 CC0 SFX, SFX #2, metal and wood), Dateien ohne Endung, #2 mit Vorsatz v2_
Lautheit: jeder Klang bekommt die Lautheit der alten Fassung (synth_audio_aufnahmen.json), Spitze hoechstens -1 dBFS. Stille am Anfang ist weggeschnitten."""
import sys, os, json, subprocess, zlib
import numpy as np
from scipy import signal as S, ndimage
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth_audio_dsp import SR, limit, lufs, write_wav, write_ogg, kweight
ROH = os.environ.get("TONROH", "roh"); ZIEL = os.environ.get("TONZIEL", "neu"); NUR = set(sys.argv[1:])
ALT = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "synth_audio_aufnahmen.json")))
SPITZE = .87; _c = {}; LISTE = {}
def zufall(n): return np.random.default_rng(zlib.crc32(n.encode()))
def quelle(q, kan=1):
    q = str(q)
    if (q, kan) not in _c:
        p = next(p for p in (ROH + "/" + q + ".wav", ROH + "/pakl/" + q) if os.path.exists(p))
        o = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-f", "f32le", "-ac", str(kan), "-ar", str(SR), "-"], capture_output=True).stdout
        x = np.frombuffer(o, np.float32).astype(float); _c[(q, kan)] = x if kan == 1 else x.reshape(-1, 2)
    return _c[(q, kan)]
def filt(x, f):
    """f = (Tiefen weg unter Hz, Hoehen weg ueber Hz) oder None"""
    if not f: f = (35, 0)
    if f[0]: x = S.sosfiltfilt(S.butter(2, f[0], "high", fs=SR, output="sos"), x, axis=0) if len(x) > 200 else x - x.mean(0)
    if f[1]: x = S.sosfiltfilt(S.butter(2, f[1], "low", fs=SR, output="sos"), x, axis=0)
    return x
def hoehe(x, p): return x if abs(p - 1) < 1e-4 else S.resample_poly(x, 1000, int(round(1000 * p)), axis=0)
def stueck(q, a, b, f=None, p=1., kan=1): return hoehe(filt(quelle(q, kan)[int(a * SR):int(b * SR)], f), p)
def rand(x, an=.002, ab=.03):
    x = x.copy(); n = max(int(an * SR), 1); m = min(max(int(ab * SR), 1), len(x) // 2); w = np.hanning(2 * m)[m:]; v = np.linspace(0, 1, n)
    if x.ndim > 1: w = w[:, None]; v = v[:, None]
    x[-m:] *= w; x[:n] *= v; return x
def anfang(x, db=-32, vor=.0025):
    """Stille vorn weg: ab der ersten Stelle, die db unter der Spitze liegt"""
    e = np.abs(x) if x.ndim == 1 else np.abs(x).max(1); i = np.argmax(e > e.max() * 10 ** (db / 20)); return x[max(0, i - int(vor * SR)):]
def putzen(x, db, stelle=None):
    """Grundrauschen senken (Spektralminderung, sanft): db = hoechstens so viel leiser"""
    f, t, Z = S.stft(x, SR, nperseg=1024, noverlap=768); M = np.abs(Z); r = np.percentile(M, 18, axis=1, keepdims=True) * 1.6
    g = np.clip(1 - (r / (M + 1e-9)) ** 1.5, 10 ** (-db / 20), 1); g = ndimage.uniform_filter(g, (3, 3)); return S.istft(Z * g, SR, nperseg=1024, noverlap=768)[1][:len(x)]
def spitzlaut(x):
    y = kweight(np.concatenate([x if x.ndim == 1 else x.mean(1), np.zeros(int(.4 * SR))])) ** 2; n = int(.4 * SR); c = np.concatenate([[0], np.cumsum(y)]); return -.691 + 10 * np.log10((c[n:] - c[:-n]).max() / n + 1e-12)
def eben(x, fen=.25, staerke=1.):
    """langsame Lautstaerke-Wellen ausgleichen"""
    e = x if x.ndim == 1 else x.mean(1); h = np.sqrt(ndimage.uniform_filter1d(e * e, int(fen * SR), mode="nearest") + 1e-10); g = (np.median(h) / h) ** staerke; g = np.clip(g, .2, 5); return x * (g if x.ndim == 1 else g[:, None])
def messen(f):
    """(Klang wie im Spiel, Schleife?, Lautheit) einer Datei; Einkanaliges in voller Hoehe lesen (ffmpeg -ac 2 naehme 3 dB weg)"""
    k = int(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=channels", "-of", "csv=p=0", f], capture_output=True, text=True).stdout.split()[0])
    x = np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-i", f, "-f", "f32le", "-ar", str(SR), "-"], capture_output=True).stdout, np.float32).reshape(-1, k).astype(float)
    schl = b"smpl" in open(f, "rb").read() if f.endswith("wav") else "loop=true" in open(f + ".import").read(); y = x if k > 1 else x[:, 0]
    return y, schl, float(lufs(y if k > 1 else np.stack([y, y], 1) * .5 ** .5)) if schl else spitzlaut(y)
def dichter(x, h):
    """Schlaege aus Aufnahmen haben sehr hohe Spitzen: der Nachklang wird etwas angehoben (Verhaeltnis 1/(1-h)), damit der Schlag nicht abgeschnitten werden muss"""
    e = np.abs(x) if x.ndim == 1 else np.abs(x).max(1); e = ndimage.maximum_filter1d(e, int(.006 * SR)); e = ndimage.gaussian_filter1d(e, .002 * SR); g = np.maximum(e / e.max(), .02) ** -h; return x * (g if x.ndim == 1 else g[:, None])
ERSETZT = "stadt_tag stadt_nacht wind_baeume wind_offen grillen regen brunnen bach autobahn glocke_viertel1 glocke_viertel2 glocke_stunde glocke_gross sirene kasse stunt funk anhaltesignal auto_benzin auto_diesel auto_lkw auto_rollen auto_sport".split()      # zweiter Durchgang: baut jetzt tools/klang_welt.py
def raus(name, x, ziel, schleife, ordner="fx", ogg=False, sr=SR):
    if __name__ == "__main__" and (name in ERSETZT or name.rsplit("_", 1)[0] in ERSETZT): return
    if not schleife: x = x - x.mean(0) * 0
    if not schleife:
        for _ in range(3):                                                                       # hoechstens 4 dB begrenzen, vorher sanft verdichten
            if 20 * np.log10(np.abs(x).max() / SPITZE) + ziel - spitzlaut(x) > 4: x = dichter(x, .16)
    if x.ndim > 1 and np.allclose(x[:, 0], x[:, 1]): x = np.stack([x[:, 0], np.roll(x[:, 1], len(x) // 2)], 1)      # einkanalige Aufnahme als breites Bett: rechts eine halbe Schleife versetzt
    ist = lufs(x if x.ndim > 1 else np.stack([x, x], 1) * .5 ** .5) if schleife else spitzlaut(x); g = ziel - ist; x = x * 10 ** (g / 20); hoch = 20 * np.log10(np.abs(x).max())
    zu = hoch - 20 * np.log10(SPITZE)
    if zu > 7: x = x * 10 ** (-(zu - 7) / 20)                                                    # mehr als 7 dB Begrenzung drueckt den Schlag platt: dann lieber etwas leiser
    if np.abs(x).max() > SPITZE:
        d = np.concatenate([x, x, x]) if schleife else np.concatenate([x, np.zeros((256,) + x.shape[1:])]); l = d if d.ndim > 1 else np.stack([d, d], 1); y = np.asarray(limit(l, SPITZE), float); y = y if x.ndim > 1 else y[:, 0]
        x = y[len(x):2 * len(x)] if schleife else y[:len(x)]
        if np.abs(x).max() > SPITZE + .02: x *= SPITZE / np.abs(x).max()
    p = "%s/%s/%s" % (ZIEL, ordner, name); os.makedirs(os.path.dirname(p), exist_ok=True)
    if ogg: write_ogg(p + ".ogg.neu.ogg", x if x.ndim > 1 else x[:, None], q=5, loop=schleife); os.replace(p + ".ogg.neu.ogg", p + ".ogg"); os.path.exists(p + ".ogg.neu.ogg.import") and os.replace(p + ".ogg.neu.ogg.import", p + ".ogg.import")
    else: write_wav(p + ".wav", x, SR, schleife)
    LISTE[name] = [round(len(x) / SR, 2), round(ist + g - max(zu - 7, 0), 1), round(max(zu, 0), 1)]
    print("%-22s %5.2f s  Ziel %6.1f  Begrenzt %4.1f dB  Spitze %.2f" % (name, len(x) / SR, ziel, max(0, min(zu, 7)), np.abs(x).max()))
def soll(name, vorgabe=None):
    if vorgabe is not None: return vorgabe
    k = [v for n, v in ALT.items() if n == name or n.rsplit("_", 1)[0] == name and n.rsplit("_", 1)[1].isdigit()]; return float(np.mean(k))
def ein(name, fassungen, ziel=None, ab=.05, ordner="fx", ogg=False, nummer=True, laenge=None, putz=0, db=-32):
    if NUR and name not in NUR: return
    for i, fa in enumerate(fassungen):
        fa = fa if isinstance(fa, list) else [fa]; teile = []
        for s in fa:
            q, a, b, g, v, p, f = (list(s) + [0, 0, 1., None][len(s) - 3:])[:7]; x = rand(anfang(stueck(q, a, b, f, p), db), .0015, min(ab, (b - a) * .4)); x = putzen(x, putz) if putz else x
            teile.append((x / np.abs(x).max() * 10 ** (g / 20), int(v * SR)))
        n = max(len(x) + v for x, v in teile); y = np.zeros(n)
        for x, v in teile: y[v:v + len(x)] += x
        y = anfang(y, db); y = y[:int(laenge * SR)] if laenge else y; raus(name + ("_%d" % (i + 1) if nummer else ""), rand(y, .001, ab), soll(name, ziel), False, ordner, ogg)
def rausch(name, sek, stellen, ziel=None, f=None, korn=.55, glatt=.25, ordner="fx", ogg=False, kan=1, p=1., putz=0, dyn=1., puls=None):
    """stellen = [(Quelle, von, bis[, dB]), ...]; puls = (Schlaege je Schleife, Tiefe, Schaerfe): Rad dreht sich mit"""
    if NUR and name not in NUR: return
    r = zufall(name); Q = []
    for s in stellen:
        x = stueck(s[0], s[1], s[2], f, p, kan); x = putzen(x, putz) if putz else x; x = eben(x, glatt, dyn) if glatt else x; Q.append(x / np.sqrt((x ** 2).mean()) * 10 ** ((s[3] if len(s) > 3 else 0) / 20))
    n = int(sek * SR); k = int(korn * SR); m = int(np.ceil(n / (k / 2))); y = np.zeros((n,) + Q[0].shape[1:]); w = np.sqrt(np.hanning(k + 1)[:k]); w = w[:, None] if kan > 1 else w; alt = []
    lang = [max(len(x) - k, 1) for x in Q]; an = np.array(lang) / sum(lang)
    for j in range(m):
        for _ in range(40):                                                                  # nie dieselbe Stelle kurz hintereinander
            i = r.choice(len(Q), p=an); o = r.integers(0, lang[i])
            if all(i != i2 or abs(o - o2) > k * .4 for i2, o2 in alt[-4:]): break
        alt.append((i, o)); st = int(round(j * n / m)); idx = (st + np.arange(k)) % n; g = Q[i][o:o + k]
        np.add.at(y, idx[:len(g)], g * w[:len(g)])
    if puls: t = np.arange(n) / n; y *= 1 - puls[1] + puls[1] * (.5 + .5 * np.cos(2 * np.pi * puls[0] * (t - .03))) ** puls[2] * (1 + .15 * np.sin(2 * np.pi * t))
    raus(name, y, soll(name, ziel), True, ordner, ogg)
def band(name, sek, stelle, ziel=None, f=None, blende=.35, glatt=0, ordner="fx", ogg=False, kan=1, p=1., putz=0, dyn=1.):
    """Schleife aus einem langen Stueck am Stueck (natuerlicher Verlauf bleibt), Ende leistungsgleich in den Anfang geblendet"""
    if NUR and name not in NUR: return
    q, a, b = stelle[:3]; x = stueck(q, a, b, f, p, kan); x = putzen(x, putz) if putz else x; x = eben(x, glatt, dyn) if glatt else x; n = min(int(sek * SR), len(x) - int(blende * SR)); b_ = int(blende * SR); y = x[:n].copy(); w = np.sin(np.linspace(0, np.pi / 2, b_)); w = w[:, None] if kan > 1 else w
    y[:b_] = x[:b_] * w + x[n:n + b_] * w[::-1]; raus(name, y, soll(name, ziel), True, ordner, ogg)
def klang(name, sek, stelle, ziel=None, f=None, korn=.12, glatt=.05, ordner="fx", p=1., putz=0):
    if NUR and name not in NUR: return
    q, a, b = stelle[:3]; x = stueck(q, a, b, f, p); x = putzen(x, putz) if putz else x; x = eben(x, glatt) if glatt else x; r = zufall(name); k = int(korn * SR); u = k // 3; such = int(.012 * SR); aus = x[:k].copy()
    def passt(ende, von, bis):
        bis = min(bis, len(x) - k - 1); von = max(0, min(von, bis - 1)); s = x[von:bis + u]; c = S.fftconvolve(s, ende[::-1], "valid"); e = np.sqrt(np.convolve(s * s, np.ones(u), "valid")) + 1e-6; return von + int(np.argmax(c / e))
    while len(aus) < (sek + .4) * SR:
        o = int(r.integers(0, max(1, len(x) - k - 2 * such))); o = passt(aus[-u:], o, o + 2 * such); g = x[o:o + k]; w = np.linspace(0, 1, u); aus = np.concatenate([aus[:-u], aus[-u:] * (1 - w) + g[:u] * w, g[u:]])
    n0 = int(sek * SR); kopf = aus[:u]; best = max(range(n0 - such, n0 + such), key=lambda n: float((aus[n:n + u] * kopf).sum())); y = aus[:best].copy(); w = np.linspace(0, 1, u); y[:u] = kopf * w + aus[best:best + u] * (1 - w); raus(name, y, soll(name, ziel), True, ordner)
def folge(name, sek, teile, ziel=None, bett=None, ordner="fx"):
    """Schleife aus einzelnen Klaengen an festen Zeiten: [(Zeit, Quelle, von, bis[, dB, Tonhoehe, Filter]), ...]"""
    if NUR and name not in NUR: return
    n = int(sek * SR); y = np.zeros(n)
    for t in teile:
        q, a, b, g, p, f = (list(t[1:]) + [0, 1., None][len(t) - 4:])[:6]; x = rand(anfang(stueck(q, a, b, f, p)), .001, min(.06, (b - a) * .4)); x = x / np.abs(x).max() * 10 ** (g / 20); np.add.at(y, (int(t[0] * SR) + np.arange(len(x))) % n, x)
    raus(name, y, soll(name, ziel), True, ordner)
def akkord(name, sek, stelle, hoehen, ziel=None, f=None):
    """mehrere Hoerner aus einer Aufnahme (Mehrklang)"""
    if NUR and name not in NUR: return
    q, a, b = stelle[:3]; n = int(sek * SR); y = np.zeros(n)
    for p in hoehen:
        x = eben(stueck(q, a, b, f, p), .05); g0 = 1 / np.sqrt((x ** 2).mean()); u = int(.12 * SR); m = min(n, len(x) - u); z = np.tile(np.concatenate([x[m:m + u] * np.linspace(1, 0, u) + x[:u] * np.linspace(0, 1, u), x[u:m]]), 1 + n // m)[:n]; k = int(.02 * SR); z[:k] = z[:k] * np.linspace(0, 1, k); z[-k:] *= np.linspace(1, 0, k); y += z * g0
    raus(name, y, soll(name, ziel), True)
def schlaege(q, n, a=0., b=1e9, abst=.25, f=None):
    """n deutlichste einzelne Schlaege in einer Aufnahme, der Reihe nach: [(von, bis), ...]"""
    x = quelle(q); b = min(b, len(x) / SR); y = np.abs(filt(x[int(a * SR):int(b * SR)], f or (90, 0))); h = np.sqrt(ndimage.uniform_filter1d(y * y, int(.012 * SR))); an = h / (ndimage.maximum_filter1d(np.roll(h, int(.03 * SR)), int(.04 * SR)) + h.max() * .02); st = np.minimum(an, 6) * h; o = []
    for i in np.argsort(st)[::-1]:
        if all(abs(i - j) > abst * SR for j in o): o.append(i)
        if len(o) == n: break
    return sorted(a + max(0, i / SR - .02) for i in o)
# =================================================================== REZEPTE ===================================================================
def bau():
    # --- SCRAPE: Metall auf Beton (Stuhl, Rohr), Metall kratzt und kreischt. Ein bisschen Tiefe, weil das Moped mitschwingt
    rausch("scrape", 5., [(104351, .35, 3.9), (104361, 4.3, 7.9), (121677, 1.05, 1.75, -3), (121677, 2.9, 3.7, -3), (422437, .35, .95, -2)], -15.1, (140, 0), .38, .12)
    ein("scrape_an", [[(422431, .33, .9), ("metal_hit_03", 0, .3, -5, .0, .8)], [(337399, .04, .6), ("metal_sheet_02", 0, .4, -6, 0, .85)], [(121677, 1.0, 1.45), (241651, 0, .3, -4)], [("metal_sheet_05", 0, .3), (104361, 12.0, 12.9, -3, .02)]], -14.0, .12, laenge=.7)
    rausch("heck_schleift", 4., [(104351, .35, 3.9), (104361, 4.3, 7.9)], None, (180, 0), .4, .12)
    ein("heck_aufsetzen", [[("metal_sheet_01", 0, .4), (422431, .33, .8, -4)], [("metal_sheet_04", 0, .4), (422431, .33, .8, -6, 0, .9)], [(241651, 0, .3), (337399, .04, .5, -6)]], None, .1, laenge=.6)
    rausch("raste_schleift", 4., [(422437, .35, .95), (121677, 1.05, 1.75), (121677, 2.0, 2.75), (121677, 4.1, 5.0)], None, (400, 0), .3, .1)
    rausch("kratzen_metall", 4., [(121677, 1.05, 1.75), (121677, 2.0, 2.75), (121677, 2.9, 3.8), (104351, .35, 3.9, -2), (337409, 1.55, 2.05)], None, (120, 0), .34, .3, dyn=.6)
    # --- ROLLEN
    rausch("rollen_asphalt", 8., [(60042, .3, 12.5), (60044, .3, 6.0), (425525, 6.2, 7.6, -2), (425529, 8.5, 9.9, -5)], None, (70, 9000), .7, .3)
    rausch("rollen_schotter", 7., [(17923, 2.3, 3.4, 1), (218301, 4., 22.), (332500, 4.2, 4.9, 0)], None, (110, 0), .45, .3, dyn=.7)
    rausch("rollen_gras", 7., [(31153, .3, 8.4), (155920, 15., 29., 0), (27977, 0, 3.2, -4)], None, (140, 0), .4, .12, dyn=.8)
    rausch("rollen_pflaster", 6., [(245282, 12.6, 14.6), (233689, 6.3, 8.2), (103326, 6.5, 11.5)], None, (60, 9000), .6, .3, dyn=.8)
    band("schieben", 6., (324269, 3., 12.), None, (150, 0), .4, .3)
    # --- REIFEN: Quietschen (Auto auf der Stelle im Kreis, Handbremse), Schotter (Fahrrad blockiert, Auto bremst)
    klang("reifen_quietschen", 5., (71739, 3., 13.8), None, (350, 0), .32, .15, putz=8)
    ein("reifen_chirp", [[(104026, .02, .42)], [(71741, 6.28, 6.8)], [(71737, 5.85, 6.25)], [(71738, 6.25, 6.75)], [(71736, 6.1, 6.5)]], None, .12, laenge=.5, putz=6)
    rausch("rutschen_schotter", 5., [(267903, 1.3, 2.35), (267903, 11.1, 11.8), (267904, .1, .95), (267904, 6.65, 7.8), (253286, 11.2, 12.4, -2)], None, (90, 0), .35, .3, dyn=.7)
    # --- KETTE, BREMSE, RAEDER
    band("kette", 5., (390139, 4., 10.), None, (300, 0), .3, .3)
    band("kette_rasselt", 5., (390139, 12., 18.), None, (150, 0), .3, 0)
    klang("bremse_quietscht", 3.5, (95376, 2.8, 4.8), None, (900, 0), .22, .12, putz=10)
    rausch("radlager", 4., [(186960, .2, 9.)] if os.path.exists(ROH + "/186960.wav") else [(384021, .5, 13.)], None, (150, 0), .5, .25)
    # --- AUFPRALL
    n = lambda x: "metal_" + x
    ein("aufprall_leicht", [[(54850, .16, .5), (n("hit_02"), 0, .3, -7)], [(54850, 1.44, 1.8), (n("sheet_01"), 0, .3, -7)], [(54850, 2.85, 3.2), (n("hit_04"), 0, .4, -8)], [(54850, 4.27, 4.6), ("misc_16", 0, .4, -7)], [("metal_09", 0, .5), ("misc_12", 0, .4, -8)]], None, .1, laenge=.55)
    ein("aufprall_mittel", [[(241651, 0, .33), (n("sheet_06"), 0, .6, -3, .01), (54850, .16, .6, -2)], [("metal_10", 0, .9), (n("sheet_03"), 0, .6, -5, .03), (54850, 1.44, 1.9, -2)], [(20791, 1.85, 2.5), (n("falling_02"), 0, 1., -8, .06), (54850, 2.85, 3.3, -3)], [(78483, .2, 1.1), (n("sheet_04"), 0, .5, -4)], [(n("close_01"), 0, .9), (n("sheet_02"), 0, .7, -3, .02), (54850, 4.27, 4.7, -1)]], None, .2, laenge=1.1)
    ein("aufprall_schwer", [[(346299, 3.62, 5.4), (54850, .16, .8, -4)], [(95078, 0, 2.0), (54850, 1.44, 2., -4)], [(209772, .2, 1.4, -2), (n("sheet_06"), 0, .6, -3), (n("falling_01"), 0, 1.7, -8, .12), (54850, 2.85, 3.4, -2)], [(426021, 1.3, 2.7), (54850, 4.27, 4.9, -3)]], None, .5, laenge=1.9)
    ein("koerper", [(346692, .45, .95), (346693, .75, 1.3), (346694, .4, 1.0), (187136, .34, .66), (389665, .35, 1.0), (346695, .6, 1.0)], None, .12)
    ein("glas", [(344272, .5, 2.2), (179227, 2.05, 3.5), (179231, 2.5, 4.2), (355340, 8.3, 9.6), (216280, .26, .95)], None, .3)
    ein("muelltonne", [[(427390, .2, .85), ("wood_falling_03", 0, 1.2, -9, .15)], [(254982, 1.55, 2.7), (427390, .2, .85, -3)], [(254982, 3.05, 4.3), (54850, .16, .6, -4)]], None, .3, laenge=1.5)
    ein("bordstein", [[(267921, .16, .45), (54850, .16, .4, -5, 0, .8)], [(267921, 2.13, 2.45), (n("hit_01"), 0, .2, -12)], [(267921, 4.36, 4.75), (54850, 1.44, 1.7, -6, 0, .85)], [(256822, 5.05, 5.35, 0, 0, .8), (267921, .16, .45, -1)]], None, .1, laenge=.45)
    ein("landung", [[(267921, .16, .7), ("spring_02", 0, .5, -10, .01), (346692, .45, .9, -4)], [(267921, 2.13, 2.7), ("misc_07", 0, .8, -11, .02), (54850, 1.44, 1.9, -5, 0, .75)], [(267921, 4.36, 5.), ("misc_15", 0, .5, -10, .01), (346695, .6, 1., -3)], [(267921, .16, .7, 0, 0, .9), ("misc_17", 0, .6, -11, .015), (54850, 2.85, 3.3, -5, 0, .75)]], None, .2, laenge=.9)
    ein("gabel_schlag", [[(54850, .16, .4, 0, 0, .9), ("hammer_02", 0, .3, -10)], [(54850, 1.44, 1.7, 0, 0, .85), ("metal_06", 0, .4, -9)], [(54850, 2.85, 3.1, 0, 0, .95), ("misc_12", 0, .4, -10)]], None, .1, laenge=.4)
    # --- SPRUNG: Moped (Federn entlasten, Reifen loest sich / setzt weich auf), zu Fuss
    ein("sprung_ab", [[("spring_02", 0, .4, -4), (267921, .16, .5, -2, .05, 1.15), (13842, 1.8, 2.1, -8)], [("misc_01", 0, .4, -4), (267921, 2.13, 2.5, -2, .05, 1.2), (13845, .45, .8, -8)], [("misc_16", 0, .4, -6), (267921, 4.36, 4.7, -2, .04, 1.1), (13849, 0, .3, -8)]], -18., .1, laenge=.45)
    ein("sprung_auf", [[(267921, .16, .7), ("spring_02", 0, .5, -11, .03)], [(267921, 2.13, 2.7), ("misc_12", 0, .4, -13, .02)], [(267921, 4.36, 5.), ("misc_01", 0, .5, -11, .02)]], -15.5, .2, laenge=.6)
    # --- ZU FUSS
    h = schlaege(431902, 6, abst=.4); ein("schritt_hart", [(431902, a, a + .24) for a in h] + [(348752, .7, .98)], -24., .07, putz=10)
    h = schlaege(398778, 7, .6, 8., .45); ein("schritt_kies", [(398778, a - .06, a + .34) for a in h], -24., .12, db=-13)
    h = schlaege(155920, 6, 14., 29., .8); ein("schritt_gras", [(155920, a - .05, a + .3) for a in h], -26., .12, db=-13)
    ein("fuss_sprung_ab", [[(13842, 1.75, 2.15), (431902, schlaege(431902, 6, abst=.4)[1], schlaege(431902, 6, abst=.4)[1] + .2, -4)], [(13849, 0, .4), (431902, schlaege(431902, 6, abst=.4)[3], schlaege(431902, 6, abst=.4)[3] + .2, -4)], [(13845, .4, .85), (348752, .7, .98, -4)]], -25., .12, putz=6)
    ein("fuss_sprung_auf", [[(348752, .7, .98), (346695, .6, 1., -6), (13849, 0, .4, -12, .04)], [(348752, 1.48, 1.85), (346693, .8, 1.3, -6), (13842, 1.75, 2.1, -12, .03)], [(431902, schlaege(431902, 6, abst=.4)[2], schlaege(431902, 6, abst=.4)[2] + .24), (346692, .5, .95, -7), (13845, .4, .8, -12, .03)]], -20., .15, putz=6)
    ein("kleidung", [(13842, 0, .6), (13845, .2, .75), (13849, 0, .55), (13842, 1.7, 2.2), (13849, 2.0, 2.7)], -30., .15, db=-20)
    # --- HUPEN. Simson: echte Simson-Hupe (Batterie), die Schwalbe bekommt dieselbe eine Spur tiefer
    klang("hupe_s51", 1.5, (378351, .52, .78), None, (200, 0), .09, 0)
    klang("hupe_schwalbe", 1.5, (378351, 3.78, 4.05), None, (170, 0), .09, 0, p=.86)
    klang("auto_hupe", 1.2, (125520, 1.95, 3.8), None, (200, 0), .2, .1)
    klang("auto_hupe_tief", 1.2, (19026, .3, .6), None, (150, 0), .1, 0, p=.92)
    klang("lkw_hupe", 1.2, (425848, 2.05, 2.85), None, (120, 0), .2, .1, p=.8)
    akkord("hupe_mehrklang", 1.6, (125520, 1.95, 3.8), (.8, 1.0, 1.26), None, (200, 0))
    folge("hupe_ente", .9, [(.0, 27881, 0, .2), (.42, 27882, 0, .25, -1)])
    band("hupe_sirene", 4.75, (159753, 4.3, 9.6), None, (200, 0), .2)
    band("sirene", 1.487, (465700, .81, 2.4), None, (250, 6500), .04, .3, p=.975, dyn=.7, putz=6)
    ein("anhaltesignal", [(223824, 12.35, 14.0)], None, .06, nummer=False)
    # --- AUTOS
    rausch("auto_benzin", 4., [(236905, 3.6, 11.5)], None, (45, 5500), .5, .3, p=1.35)
    band("auto_diesel", 5., (332850, 7., 16.), None, (40, 7000), .4, .4, p=1.35)
    band("auto_lkw", 4.5, (186935, .1, 6.0), None, (35, 6000), .4, .4, p=1.1)
    rausch("auto_sport", 3., [(370317, 3.4, 7.8)], None, (70, 7000), .35, .2)
    rausch("auto_rollen", 7., [(60044, .3, 6.), (425843, 5.5, 8.), (425528, 9.8, 12.), (60042, .3, 12.)], None, (90, 9000), .7, .3)
    ein("auto_bremsen", [(425861, 6.0, 7.9), (268899, 3.0, 4.2), (71738, 6.25, 7.2, -2)], None, .3, laenge=1.4)
    ein("auto_tuer", [(184896, .04, .8), (335092, .45, 1.2), (329624, .28, 1.0), (151874, .14, .8), (315728, .55, 1.2)], None, .2, laenge=.8)
    ein("schiebetuer", [(332853, 9.25, 11.7), (332853, 5.2, 7.05)], None, .35, laenge=2.)
    ein("vorbei", [(425527, 1.6, 4.2, 0, 0, 1.25), (425525, 5.8, 8.2, 0, 0, 1.25), (425381, 11., 13.4, 0, 0, 1.2)], None, .5, db=-7, laenge=1.3)
    # --- LUFT, GAS, WIND
    rausch("fahrtwind", 8., [(162417, .2, 6.0), (244807, 8., 20., -3)], None, (60, 9000), .9, .3)
    rausch("lueftung", 6., [(384021, .5, 13.)], None, (50, 7000), .9, .3)
    rausch("geblaese", 3., [(384021, .5, 13.), (388349, .5, 6., -3)], None, (80, 0), .6, .3)
    rausch("falschluft", 3.5, [(87316, 1.75, 2.8)], None, (900, 0), .4, .15)
    ein("turbo_abblasen", [(87316, 1.6, 2.6, 0, 0, 1.15), (253973, .5, 1.4), (393663, .33, 1.0), (253973, .5, 1.4, 0, 0, 1.25), (393663, .33, 1.0, 0, 0, .85)], None, .3, laenge=.9)
    klang("turbo_pfeifen", 3., (186960, 9.5, 12.5), None, (1400, 0), .2, .1, p=1.3, putz=10)
    klang("primaer_gerade", 2., (697379, 3.4, 6.8), None, (260, 0), .25, .15, p=1.5, putz=6)
    rausch("nitro_loop", 3., [(87316, 1.75, 2.9), (244229, 8., 18., -2)], None, (300, 0), .45, .15)
    ein("nitro_start", [(87316, 1.55, 2.9)], None, .4, nummer=False)
    ein("nitro_ende", [(253973, .9, 1.6), (87316, 2.6, 3.3)], None, .25, laenge=.6)
    ein("sprung_zisch", [(393663, .33, 1.2), (253973, .48, 1.5), (87316, 1.6, 2.6)], None, .3, laenge=.9)
    rausch("duese_loop", 5., [(244229, 7.5, 18.5)], None, (60, 9000), .7, .2)
    rausch("rakete_loop", 5., [(244229, 7.5, 18.5), (213036, 2., 13., -1)], None, (40, 6000), .6, .1, p=.7)
    ein("duese_start", [[(244229, 5.4, 7.6, 0, 0, 1.0), (393663, .33, 1.2, -8)]], None, .5, nummer=False, laenge=1.8)
    ein("rakete_start", [[(424136, .0, 1.8, -2, 0, 1.0), (244229, 5.4, 7.6, 0, 0, .7), (87316, 1.55, 2.9, -6)]], None, .5, nummer=False, laenge=1.8)
    # --- DEFEKTE
    rausch("rad_eiert", 1.22, [(60042, .3, 12.5)], None, (60, 5000), .35, .3, puls=(4, .8, 3))
    folge("platt_walkt", 1.22, [(1.22 * i / 8 + (.004 if i % 2 else 0), 267921, *[(.16, .5), (2.13, 2.5), (4.36, 4.75)][i % 3], [-3, -7, 0, -6, -2, -8, -1, -5][i], [.85, 1., .9][i % 3], (50, 3500)) for i in range(8)])
    rausch("bremse_schleift", 1.22, [(79016, 2., 12.) if os.path.exists(ROH + "/79016.wav") else (79014, 2., 8.)], None, (250, 0), .25, .15, puls=(4, .55, 2))
    rausch("blech_scheppert", 4., [(254982, 1.55, 2.4), (254982, 3.1, 3.9), (20791, 1.8, 2.9), (319806, 0, .4, -4)], None, (180, 0), .12, .06, dyn=.6)
    ein("kette_riss", [[("metal_hit_03", 0, .3), (390139, 12., 13.2, -8, .04), ("metal_falling_01", 0, 1.7, -4, .18), (319806, 0, .4, -9, .3)], [("metal_slam_01", 0, .5) if os.path.exists(ROH + "/pakl/metal_slam_01") else ("slam_01", 0, .5), (390139, 14., 15.2, -8, .04), ("metal_falling_02", 0, 1., -4, .2)]], None, .4, laenge=1.8)
    ein("kette_sprung", [("tools_01", 0, .35), ("tools_02", 0, .3), ("metal_hit_05", 0, .3), ("metal_07", 0, .3), ("misc_13", 0, .4)], None, .1, laenge=.35)
    ein("kolben_klemmt", [[(79014, 8.6, 9.5, 0, 0, .8), ("slam_01", 0, .5, -1, .5, .7), ("metal_10", 0, .6, -5, .5, .8)]], None, .2, nummer=False, laenge=1.2, db=-24)
    ein("kolben_fresser", [[(121677, 2.0, 2.75, -4, 0, .7), ("slam_01", 0, .5, 0, .62, .6), ("metal_sheet_06", 0, .6, -3, .62, .7), (346299, 3.62, 4.6, -6, .62, .8), ("metal_falling_02", 0, 1., -9, .75)]], None, .35, nummer=False, laenge=1.7, db=-24)
    ein("getriebe_kratzt", [(79014, 8.6, 9.2, 0, 0, .9), (121677, 2.9, 3.5, 0, 0, .75), (79014, 9.95, 10.7, 0, 0, .8)], None, .15, laenge=.6)
    # --- STAENDER, WERKSTATT, LADEN
    ein("staender", [(488696, .75, 1.6), (488696, 12., 12.7), (488696, 22.7, 23.5), (78979, .42, 1.0)], None, .2)
    ein("ratsche", [(386206, .1, 1.3), (386202, 0, 1.2), (386202, 2.85, 4.1), (399011, 0, 1.3), (399012, 0, 1.3)], None, .15, laenge=1.3)
    ein("schlagschrauber", [(349398, 0, 1.6), (349398, 1.9, 3.6), (349398, 4.35, 6.0), (184895, .03, 1.5)], None, .2, laenge=1.6)
    ein("teil_einbau", [[("tools_03", 0, .6), ("metal_06", 0, .5, -6, .35)], [("tools_05", 0, .6), ("misc_13", 0, .4, -6, .4)], [("tools_08", 0, .6), ("metal_07", 0, .5, -7, .38)], [("tools_10", 0, .6), ("metal_hit_05", 0, .3, -8, .4)]], None, .15, laenge=.85)
    ein("spraydose", [[(118075, .0, .9, -4), (440588, 12.0, 13.6, 0, .9)], [(390334, .0, .9, -4), (440588, 13.2, 14.7, 0, .9)]], None, .25, laenge=2.6, db=-26)
    ein("kasse", [(91924, 0, 1.9)], None, .3, nummer=False)
    ein("geld_aus", [(349274, .05, .9), (349281, .1, .9), (336572, 0, 1.), (336573, 0, 1.)], None, .2, laenge=.9)
    band("tanken", 6., (152809, 8., 16.), None, (90, 0), .5, .5, dyn=.6)
    ein("foto", [(260610, .34, .8), (178186, 0, .5)], None, .08, laenge=.45)
    ein("blitzer", [(409096, 1.62, 2.4)], None, .2, nummer=False, laenge=.7)
    ein("tuerglocke", [(182879, 1.32, 3.4), (182879, 2.02, 4.0)], None, .5, laenge=2.)
    ein("einkaufswagen", [[("metal_falling_01", 0, 1.7), (319806, 0, .4, -3, .1), (319806, 0, .4, -5, .55, 1.1), (319806, 0, .4, -8, 1.0, .9)], [("metal_falling_02", 0, 1.), (319806, 0, .4, -2, .3, .92), (319806, 0, .4, -5, .75, 1.05), ("metal_slam_01" if os.path.exists(ROH + "/pakl/metal_slam_01") else "slam_02", 0, .5, -6, 1.1)], [("metal_slam_01", 0, 1., 0) if os.path.exists(ROH + "/pakl/metal_slam_01") else ("metal_09", 0, .5), (319806, 0, .4, -5, .05)]], None, .4, laenge=2.2)
    ein("kelle", [(13845, .2, .75, 0, 0, 1.1)], None, .15, nummer=False)
    ein("stunt", [[(389665, .05, .4, -8, 0, 1.6), ("bell_01", 0, 1.5, 0, .12)], [(389665, .05, .4, -8, 0, 1.5), ("bell_02", 0, 1.5, 0, .12)]], None, .5, laenge=1.5, db=-30)
    # Funk OHNE Menschen: Rauschsperre aus echtem Rauschen, durch einen kleinen Lautsprecher (300 bis 3000 Hz), davor und danach die Sprechtaste
    F = (420, 2600)
    ein("funk", [[("v2_switch_01", 0, .3, -3, 0, 1., (500, 0)), (334149, 1. + i, 1. + i + d, -4, .04, 1., F), ("v2_switch_02", 0, .3, -5, .04 + d, 1., (500, 0))] for i, d in enumerate((.45, .7, .35, .95))], None, .02)
    # --- E RIDE: echter Radnabenmotor eines Elektrorollers (Grundton bei 4000 U/min = 334 Hz), dazu eine echte Kette. Tonhoehe macht elektro_audio.gd
    klang("e_surren", 4., (697379, 3.3, 6.9), -16., (60, 0), .3, .15, putz=6)
    band("e_kette", 5., (324269, 14., 22.), -19., (250, 0), .4, .25, dyn=.8)
    klang("e_regler", 3., (697379, 3.3, 6.9), -16., (2200, 0), .3, .15, putz=8)
    klang("e_schub", 3., (697379, 12.5, 17.), -18., (150, 0), .3, .1, p=1.25, putz=6)
    # --- NATUR UND STADT
    U = dict(ordner="umgebung")
    rausch("regen", 8., [(334149, .1, 6.3)], None, (90, 0), 1.0, .5, ogg=True, kan=2, **U)
    ein("donner", [[(424136, 0, 9.)], [(198496, 5.6, 13.)], [(249950, .3, 4.3)], [(155833, 1.8, 9.)]], None, 2.5, ogg=True, laenge=8., db=-26, **U)
    band("wind_baeume", 14., (85570, .5, 20.), None, (90, 0), 1.5, 2., ogg=True, kan=2, dyn=.5, **U)
    band("wind_offen", 10., (188501, .5, 16.), None, (60, 6000), 1.5, 2., ogg=True, kan=2, dyn=.5, **U)
    band("grillen", 8., (395207, 1., 14.), None, (1800, 0), 1.0, 1., ogg=True, kan=2, dyn=.8, **U)
    band("bach", 9., (145228, .5, 13.), None, (120, 0), 1.0, .6, ogg=True, dyn=.6, **U)
    band("brunnen", 8., (387955, .5, 12.), None, (120, 0), 1.0, .6, ogg=True, dyn=.6, **U)
    band("autobahn", 18., (337635, .5, 21.8), None, (45, 5000), 2.0, 2., ogg=True, dyn=.6, **U)
    band("stadt_tag", 6.4, (166171, .1, 7.45), -24.5, (60, 7000), .9, 0, ogg=True, **U)
    band("stadt_nacht", 16., (337635, 1., 21.8), -30.5, (45, 900), 2.0, 2., ogg=True, dyn=.8, **U)
    A = dict(ogg=True, putz=14, ordner="umgebung", db=-24)
    ein("amsel", [(i, 0, 4.2) for i in (189521, 189522, 189523, 189524, 189525, 189527, 189528, 189529, 189530)], None, .3, laenge=4., **A)
    ein("buchfink", [(44526, .2, 2.95), (44526, 5.1, 7.6), (44526, 10.3, 12.7), (44526, 15.6, 17.9)], None, .3, **A)
    ein("meise", [(53702, 1.9, 4.1), (53702, 8.4, 10.1), (53702, 13.1, 14.9), (429156, 0, 1.5)], None, .3, **A)
    ein("spatz", [(4221, .2, 2.9, 0, 0, 1., (1800, 0)), (4221, 3.8, 6.8, 0, 0, 1., (1800, 0)), (342342, .5, 3.2, 0, 0, 1., (2200, 0))], None, .3, **A)
    ein("taube", [(108776, .3, 4.6, 0, 0, 1., (330, 1100)), (108776, 13., 17.6, 0, 0, 1., (330, 1100))], None, .4, **A)
    ein("kraehe", [(213133, 0, 3.3), (213138, 0, 3.), (274078, 0, 3.)], None, .3, laenge=3.4, **A)
    ein("eule", [(59517, .9, 6.6)], None, .5, nummer=False, **A)
    ein("hund", [(261286, 1.75, 3.1), (261286, 3.3, 5.3), (328729, .05, 2.6), (170015, 1.2, 3.4), (118961, 0, 3.)], None, .4, laenge=3.8, **A)
    G = dict(nummer=False, ogg=True, ordner="umgebung")
    ein("glocke_viertel1", [(219047, .1, 6.5, 0, 0, .79)], None, 2.5, laenge=7., **G)
    ein("glocke_viertel2", [(219051, 2.55, 9., 0, 0, .665)], None, 2.5, laenge=7.5, **G)
    ein("glocke_stunde", [(219047, .1, 6.5, 0, 0, .5)], None, 3.5, laenge=10.5, **G)
    ein("glocke_gross", [[(219051, 2.55, 9., 0, 0, .4), (219047, .1, 6.5, -8, 0, .5)]], None, 4., laenge=12.5, **G)
    band("menge", 9., (397434, 3., 16.), None, (150, 4000), 1.0, .8, **dict(ogg=True, dyn=.6))
    ein("jubel", [[(397434, 1.5, 6.2)], [(237586, 0, 6.3)], [(336994, .05, 5.)]], None, 1.2, ogg=True, laenge=4.6, db=-20)
def pruefen():
    """Misst jede eingebaute Datei: Spitze, Gleichanteil, Stille vorn, Naht der Schleifen, Lautheit gegen die alte Fassung. Aufruf: synth_audio_aufnahmen.py pruefen"""
    from synth_audio_check import naht
    import glob, re
    D = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "game/assets/audio"); namen = set(); schlecht = 0; n = 0; ab = []
    for z in open(os.path.abspath(__file__), encoding="utf-8"):
        m = re.search(r'^    (?:.*; )?(?:ein|rausch|band|klang|folge|akkord)\("(\w+)"', z); namen.update([m[1]] if m else [])
    for f in sorted(glob.glob(D + "/fx/*.wav") + glob.glob(D + "/fx/*.ogg") + glob.glob(D + "/umgebung/*.ogg")):
        b = os.path.basename(f)[:-4]; st = re.sub(r"_\d+$", "", b)
        if st not in namen and b not in namen: continue
        y, schl, L = messen(f); x = y if y.ndim > 1 else y[:, None]; n += 1; g = []
        sp = np.abs(x).max(); dc = np.abs(x.mean(0)).max(); vorn = np.argmax(np.abs(x).max(1) > sp * .02) / SR
        if sp > .93: g.append("Spitze %.2f" % sp)
        if dc > .003: g.append("Gleichanteil %.4f" % dc)
        if not schl and vorn > .012: g.append("Stille vorn %.0f ms" % (vorn * 1000))
        if schl and f.endswith("wav") and naht(x[:, 0]) > 1.: g.append("Naht %.1f %%" % naht(x[:, 0]))
        if schl and st not in ("hupe_ente", "platt_walkt", "sirene"): r = np.sqrt((x[:int(.2 * SR)] ** 2).mean()) / (np.sqrt((x[-int(.2 * SR):] ** 2).mean()) + 1e-9); (r > 2.5 or r < .4) and g.append("Naht Lautstaerke x%.1f" % r)
        a = [v for k, v in ALT.items() if k == b or re.sub(r"_\d+$", "", k) == st]
        if a: d = L - float(np.mean(a)); ab.append(abs(d)); abs(d) > 3.0 and g.append("Lautheit %+.1f dB gegen vorher" % d)
        if g: schlecht += 1; print("%-22s %s" % (b, ", ".join(g)))
    print("GEPRUEFT %d Dateien (%d Namen), auffaellig %d, Lautheit im Mittel %.1f dB neben der alten Fassung" % (n, len(namen), schlecht, np.mean(ab)))
if __name__ == "__main__":
    if sys.argv[1:] == ["pruefen"]: pruefen(); sys.exit()
    bau(); json.dump(LISTE, open(ZIEL + "/liste.json", "w"), indent=0)
