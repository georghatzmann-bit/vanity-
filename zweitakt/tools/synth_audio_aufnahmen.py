"""GERAEUSCHE UND UMGEBUNG AUS ECHTEN AUFNAHMEN (ab 0.2.2, vorher gerechnet). Baut assets/audio/fx und umgebung aus freien Aufnahmen (CC0, CC BY; Liste: docs/QUELLEN.md).
Aufruf: TONROH=<Ordner mit <Nummer>.wav und pakl/> TONZIEL=<Ordner> python3 synth_audio_aufnahmen.py [name ...]   ohne Namen: alles
  ein(name, [Fassung, ...])   Einzelklang; Fassung = Liste von Schichten (Quelle, von, bis, dB, Verzug s, Tonhoehe, Filter)
  rausch(name, sek, Stellen)  Schleife aus Geraeusch: lange Koerner aus der Aufnahme, zufaellig gereiht, ringfoermig ueberblendet: keine Naht, keine erkennbare Wiederholung
  klang(name, sek, Stelle)    Schleife aus einem Ton: Stuecke werden phasenrichtig aneinandergesetzt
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
        p = next(p for p in (ROH + "/" + q + ".wav", ROH + "/pakl/" + q + ".ogg") if os.path.exists(p))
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
def raus(name, x, ziel, schleife, ordner="fx", ogg=False, sr=SR):
    if not schleife: x = x - x.mean(0) * 0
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
def rausch(name, sek, stellen, ziel=None, f=None, korn=.55, glatt=.25, ordner="fx", ogg=False, kan=1, p=1., putz=0, dyn=1.):
    """stellen = [(Quelle, von, bis[, dB]), ...]"""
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
def schlaege(q, n, a=0., b=1e9, abst=.25, f=None):
    """n deutlichste einzelne Schlaege in einer Aufnahme, der Reihe nach: [(von, bis), ...]"""
    x = quelle(q); b = min(b, len(x) / SR); y = np.abs(filt(x[int(a * SR):int(b * SR)], f or (90, 0))); h = np.sqrt(ndimage.uniform_filter1d(y * y, int(.012 * SR))); an = h / (ndimage.maximum_filter1d(np.roll(h, int(.03 * SR)), int(.04 * SR)) + h.max() * .02); st = np.minimum(an, 6) * h; o = []
    for i in np.argsort(st)[::-1]:
        if all(abs(i - j) > abst * SR for j in o): o.append(i)
        if len(o) == n: break
    return sorted(a + max(0, i / SR - .02) for i in o)
