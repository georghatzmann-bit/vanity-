"""Motorklang: rechnet mit dem Gasdynamik-Kern (synth_audio.c) Zweitakt-Schleifen fuer 11 Drehzahlen x Last x Auspuff x Hubraum.

Ergebnis je Satz eine WAV-Datei mit allen Schleifen hintereinander + Tabelle game/scripts/audio/engine_table.gd.
Alle Schleifen eines Satzes laufen im Spiel phasenstarr: jede hat S Werte je Umdrehung und wird mit Rate S*12,5 Hz abgelegt,
d. h. pitch_scale = Drehzahl / 750 gilt fuer alle gemeinsam (AudioStreamSynchronized)."""
import os, sys, zlib
import numpy as np
from synth_audio_dsp import *

RPM = [1000, 1500, 2300, 3300, 4500, 5800, 7200, 8600, 10200, 11800, 13500]
SPR = [2560, 1280, 1280, 640, 640, 320, 320, 320, 320, 160, 160]      # Werte je Umdrehung im Spiel
REV = [39, 52, 65, 78, 104, 130, 156, 182, 221, 247, 286]             # Vielfache von 13 (Primaertrieb 20:65 -> 13 KW = 4 Korb)
REF = 12.5                                                            # Umdrehungen/s bei pitch_scale 1
TEIL = [1, 2, 3, 4, 5, 6]                                             # Drehzahlen mit eigener Teillast-Schleife ("Viertakten")

# Bohrung, Hub, Pleuel, Einlass-Halbwinkel, Breite Auslass/Ueberstroemer/Einlass, Kruemmer-Durchmesser
# 50k = Kurzhub-Motor aus S50, Star und Habicht (40 x 39,5 mm), 50 = Motor der S51-Reihe (38 x 44 mm)
CCM = {"50": (.038, .044, .085, 70, .023, .034, .020, .027), "50k": (.040, .0395, .085, 67, .024, .034, .020, .026), "80": (.046, .046, .088, 74, .029, .044, .024, .031), "125": (.054, .054, .105, 78, .036, .056, .029, .037)}

def pipes(kind, cc):
    """Rohrprofil [(Laenge, D Anfang, D Ende)], Auslass-/Ueberstroem-Winkel, Mikrofonstelle (Anteil), Schalldaempfer"""
    h = CCM[cc][7]; k = {"50": 1., "50k": .97, "80": 1.12, "125": 1.3}[cc]
    if kind == "stock":
        return [[(.33, h, h * 1.05), (.10, h * 1.05, .056 * k), (.30, .056 * k, .056 * k), (.012, .030 * k, .030 * k), (.16, .056 * k, .056 * k), (.012, .024 * k, .024 * k), (.09, .056 * k, .050 * k), (.03, .050 * k, .021 * k), (.09, .021 * k, .021 * k)]], 98, 120, .45
    if kind == "sport":
        return [[(.28, h, h * 1.1), (.30, h * 1.1, .064 * k), (.12, .064 * k, .064 * k), (.16, .064 * k, .026 * k), (.07, .026 * k, .026 * k), (.018, .034 * k, .034 * k), (.14, .026 * k, .025 * k)]], 91, 117, .5
    if kind == "offen":      # kurzes, fast leeres Rohr: Kruemmer, kleiner Trichter, weite Muendung
        return [[(.27, h, h * 1.08), (.17, h * 1.08, .050 * k), (.05, .050 * k, .050 * k), (.09, .050 * k, .035 * k), (.06, .035 * k, .034 * k)]], 89, 116, .5
    s = {"50": 1., "80": 1.01, "125": .90}[cc]
    if kind == "titan":      # Rennbirne: kurz, steile Kegel, duenne Wand -> Resonanz weit oben
        return [[(.232 * s, h, h * 1.14), (.10 * s, h * 1.14, .052 * k), (.14 * s, .052 * k, .093 * k), (.085 * s, .093 * k, .093 * k), (.178 * s, .093 * k, .0212 * k), (.13, .0212 * k, .0206 * k)]], 82, 112, .55
    r = [(.27 * s, h, h * 1.12), (.12 * s, h * 1.12, .048 * k), (.17 * s, .048 * k, .086 * k), (.13 * s, .086 * k, .086 * k), (.22 * s, .086 * k, .0205 * k), (.17, .0205 * k, .0200 * k)]
    if kind == "resonanz": return [r], 85, 114, .55
    q = .82; d = [[(L * f, a * q, b * q) for L, a, b in r] for f in (.965, 1.035)]                # Doppel: zwei schlankere Birnen, leicht verstimmt
    return d, 84, 113, .55

INTAKE = {"50k": [(.03, .034, .020), (.08, .016, .016), (.10, .018, .021)], "50": [(.03, .034, .021), (.09, .017, .017), (.10, .019, .022)], "80": [(.03, .040, .025), (.09, .021, .021), (.10, .023, .027)], "125": [(.035, .052, .034), (.08, .029, .029), (.11, .031, .036)]}

def profile(segs, dx=.0115):
    x = 0.; X, D = [], []
    for L, a, b in segs: X += [x + 1e-6, x + L]; D += [a, b]; x += L
    n = int(round(x / dx)); xs = np.linspace(0, x, n + 1); d = np.interp(xs, X, D); return n, x / n, np.pi * d * d / 4

def sim(cc, kind, rpm, thr, spr, rec, seed, idle, load):
    b, st, rod, io, wE, wT, wI, _ = CCM[cc]; P, eo, to, mic = pipes(kind, cc); nI, dI, AI = profile(INTAKE[cc], .0115); out = []; info = np.zeros(4, np.float32)
    race = kind in ("resonanz", "doppel", "titan"); misf = (.55 if race else .50) if idle else {"zug": .40, "teil": .58 if race else .52, "schub": .44}[load]
    for i, seg in enumerate(P):
        nE, dE, AE = profile(seg); w = wE * (1 if len(P) == 1 else .5)
        # zwei Rohre an einem Zylinder: je Rohr halber Zylinder (gleiche Zuendfolge ueber gleichen Startwert)
        half = 1. if len(P) == 1 else .5; bb = b * np.sqrt(half)
        Q = f_([bb, st, rod, eo, to, io, w, wT * half, wI * half, 9.5 if race else 8.4, 1.42 if race else 1.36, 2.7e6, 17, 46, .55 if idle else .16 if load == "zug" and rpm > 4000 else .30, 520, .011, misf])
        o = [np.zeros(spr * rec, np.float32) for _ in range(5)]
        r = LIB.zt_motor(Q, nE, dE, AE, nI, dI, AI * half, nI // 2, rpm, thr, spr, 14, rec, seed, int(nE * mic), *o, info)
        if r: raise RuntimeError("Kern instabil: %s %s %d %.2f" % (cc, kind, rpm, thr))
        out.append([a.astype(float) for a in o])
    return out, info

def seam(x, spr, rev):
    """rev+2 Umdrehungen -> rev, phasenrichtig ueberlappt"""
    n = spr * rev; f = 2 * spr; w = .5 - .5 * np.cos(np.pi * np.arange(f) / f); y = x[:n].copy(); y[:f] = x[:f] * w + x[n:n + f] * (1 - w); return y
def deriv(x, fs): X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / fs); return np.fft.irfft(X * 2j * np.pi * f * lp(f, 17000, 3), len(x))
def modal_loop(x, modes, fs): y = modal(np.concatenate([x, x]), modes, fs); return y[len(x):].astype(float)
def soft(x, k): s = np.std(x) * k; return s * np.tanh(x / s)
def decim(x, m): X = np.fft.rfft(x); n = len(x) // m; X = X[:n // 2 + 1].copy(); X[-1] = 0; w = np.linspace(0, 1, len(X)); X *= np.clip((1 - w) / .06, 0, 1); return np.fft.irfft(X, n) / m
def wobble(x, spr, rev, amt, rng):
    """Leerlauf laeuft unrund: jede Umdrehung etwas anders lang, Summe bleibt gleich."""
    d = rng.standard_normal(rev); d = d - .45 * np.roll(d, 1); d -= d.mean(); p = np.concatenate([[0], np.cumsum(1 + amt * d / d.std())]); p *= rev / p[-1]
    t = np.interp(np.arange(len(x)) / spr, p, np.arange(rev + 1)) * spr; n = len(x); i = np.floor(t).astype(int); f = t - i; return x[i % n] * (1 - f) + x[(i + 1) % n] * f

SHELL = {"stock": [(310, .05, 1.), (640, .04, .8), (1180, .035, .5), (2100, .025, .25)], "sport": [(420, .06, 1.), (870, .05, .9), (1540, .045, .7), (2750, .035, .45), (4100, .03, .2)],
         "resonanz": [(380, .09, .9), (735, .10, 1.1), (1130, .09, 1.), (1720, .08, .9), (2480, .07, .7), (3650, .06, .45), (5200, .05, .3)], "offen": [(520, .05, 1.), (1090, .05, .9), (1900, .04, .7), (3300, .03, .5)],
         "titan": [(560, .10, .7), (1020, .12, .9), (1590, .12, 1.), (2420, .11, .95), (3560, .09, .75), (5150, .07, .5), (7050, .05, .3)], "doppel": [(340, .10, 1.), (690, .10, 1.1), (1010, .10, 1.), (1590, .09, .9), (2300, .08, .7), (3300, .06, .5), (4700, .05, .3)]}
def silencer(kind, f):
    if kind == "stock": return lp(f, 3600, 1) * lp(f, 8500, 2) * bell(f, 240, 5, .8) * bell(f, 900, 2, 1) * hp(f, 60)
    if kind == "sport": return lp(f, 6500, 1) * bell(f, 200, 6, .7) * bell(f, 1500, 2.5, .8) * hp(f, 60)
    if kind == "resonanz": return lp(f, 10500, 1) * bell(f, 230, 7, .6) * bell(f, 2600, 3.5, .7) * bell(f, 850, -3, 1.5) * hp(f, 65)
    if kind == "offen": return lp(f, 12500, 1) * bell(f, 165, 7, .7) * bell(f, 1250, 3, .9) * bell(f, 3300, 2, .8) * hp(f, 50)
    if kind == "titan": return lp(f, 13000, 1) * bell(f, 260, 5, .6) * bell(f, 3300, 4, .7) * bell(f, 900, -2.5, 1.5) * hp(f, 75)
    return lp(f, 9500, 1) * bell(f, 180, 9, .6) * bell(f, 2100, 3.5, .7) * hp(f, 55)

def loop(cc, kind, ri, load):
    """load: zug|teil|schub. Rueckgabe (Auspuff, Ansaug, Mechanik) als Spielschleifen + physikalischer Pegel"""
    rpm, S, rev = RPM[ri], SPR[ri], REV[ri]; m = 1
    while S * m * rpm / 60 < 150000: m *= 2
    spr = S * m; fs = spr * rpm / 60.; seed = zlib.crc32(("%s%s%d%s" % (cc, kind, rpm, load)).encode()) & 0xffff; rng = np.random.default_rng(seed); idle = ri <= 1
    thr = {"zug": 1.0 if rpm > 1200 else .5, "teil": .16 + .10 * min(1, rpm / 7000), "schub": .055 if idle else .035}[load]
    raw, info = sim(cc, kind, rpm, thr, spr, rev + 2, seed, idle, load); n = spr * rev; ex = np.zeros(n); f = np.fft.rfftfreq(n, 1 / fs); lev = 0.
    for i, (mo, mi, pb, pz, me) in enumerate(raw):
        mo, pb, me = seam(mo, spr, rev), seam(pb, spr, rev), seam(me, spr, rev); p = deriv(mo, fs) / (4 * np.pi); lev += np.mean(p * p)
        A = np.pi * (.0205 / 2) ** 2; u = np.abs(mo) / (A * .8); nz = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * hp(f, 1800, 1) * lp(f, 6500, 1), n); env = (u / (np.sqrt(np.mean(u * u)) + 20.)) ** 2.2
        jet = nz / nz.std() * env; jet = np.fft.irfft(np.fft.rfft(jet) * hp(f, 900, 1), n)
        sh = modal_loop(deriv(pb, fs) * 1e-6, SHELL[kind], fs); body = deriv(np.fft.irfft(np.fft.rfft(me) * lp(f, 420, 2), n), fs) / (4 * np.pi)
        r = p.std(); k = {"stock": (.12, .26, .55), "sport": (.13, .28, .42), "resonanz": (.12, .26, .46), "doppel": (.12, .26, .55), "offen": (.16, .14, .58), "titan": (.15, .28, .42)}[kind]; vel = min(1., np.sqrt(np.mean(u * u)) / 90.)
        x = soft(p, 3.4) + jet / (jet.std() + 1e-12) * r * k[0] * vel * (.35 if idle else .6 if load == "schub" else 1.) + sh / (sh.std() + 1e-12) * r * k[1] * (.5 if idle else 1.) + body / (body.std() + 1e-12) * r * k[2]
        ex += np.roll(x, int(i * .0011 * fs)) if i else x
    X = np.fft.rfft(ex); ex = np.fft.irfft(X * silencer(kind, f), n)
    # Ansaugen: Muendung + Luftfilterkasten
    a = raw[0]; pi_ = soft(deriv(seam(a[1], spr, rev), fs), 3.5); tract = bell(f, 260, 5, .9) * bell(f, 780, 4, 1.1) * bell(f, 1900, 3, 1) * lp(f, 5200, 1) * hp(f, 80)
    hs = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * hp(f, 900, 1) * lp(f, 4200, 1), n); ev = np.abs(seam(a[1], spr, rev)); ev = (ev / (ev.std() + 1e-12)) ** 1.6; ins = pi_ + hs / hs.std() * ev * pi_.std() * .30; ins = np.fft.irfft(np.fft.rfft(ins) * tract, n)
    # Mechanik: Verbrennungsdruck regt Kuehlrippen an, Kolbenkippen, Primaertrieb 20 Zaehne
    pz = seam(a[3], spr, rev); th = np.arange(n) / spr; ph = th % 1.
    kick = np.zeros(n); 
    for r in range(rev):
        for at, g in ((.5 + .035, 1.), (.02, .55), (.5 - .10, .22), (.5 + .27, .30), (.5 - .27, .26)):                 # OT liegt in Taktmitte
            kick[int((r + at + rng.normal(0, .003)) * spr) % n] += g * (1 + .35 * rng.standard_normal()) * (1.35 if load == "zug" else .9)
    w = max(3, int(fs * 5e-5)); kick = np.fft.irfft(np.fft.rfft(kick) * lp(f, 9000, 1), n); kick *= np.sqrt(rpm / 3000.) / (kick.std() + 1e-12) * .5
    dp = deriv(pz, fs); dp = dp / 3.0e8 * .9
    scale = {"50": 1., "50k": 1.07, "80": .93, "125": .84}[cc]; fins = [(q * scale * (1 + .01 * rng.standard_normal()), t, g) for q, t, g in ((420, .012, .9), (980, .015, .8), (1650, .022, .7), (2370, .035, .9), (3180, .045, 1.), (4260, .05, .8), (5630, .045, .6), (7400, .035, .4))]
    eng = modal_loop(kick + dp, fins, fs); basket = th * 20 / 65.
    whine = sum(g * np.sin(2 * np.pi * 20 * h * th + p0) for h, g, p0 in ((1, 1., 0.), (2, .5, 1.), (3, .22, 2.), (4, .1, .4))); whine *= 1 + .35 * np.cos(2 * np.pi * basket) + .25 * np.cos(2 * np.pi * th + 1.); whine *= .16 + .5 * np.clip((rpm - 1500) / 7000, 0, 1) ** 1.2
    hiss = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * hp(f, 2500, 1) * lp(f, 7000, 1), n); hiss = hiss / hiss.std() * .12 * (rpm / 6000.) * (.6 + .4 * np.cos(2 * np.pi * ph))
    mech = eng / (eng.std() + 1e-12) + whine * .8 + hiss; mech = np.fft.irfft(np.fft.rfft(mech) * hp(f, 180, 1) * lp(f, 9500, 1), n)
    res = []
    for x in (ex, ins, mech):
        y = decim(x, m)
        res.append(y)
    if ri <= 2: am = (.030, .022, .008)[ri] * (1. if load != "zug" else .5); s = seed; res = [wobble(y, S, rev, am, np.random.default_rng(s)) for y in res]
    return res, 10 * np.log10(lev + 1e-12), info

def norm(y, fs, target=-17.):
    """Gleiche Lautheit fuer alle, Spitzen weich gefasst (ueberabtastungsfrei, periodisch)."""
    y = y - y.mean(); g = db(target - lufs(y, fs)); 
    for _ in range(3): z = np.tanh(y * g / .97) * .97; g *= db(target - lufs(z, fs))
    return np.tanh(y * g / .97) * .97

ALLE = ["stock", "sport", "resonanz", "doppel", "offen", "titan"]; KINDS = {"50": ALLE, "80": ALLE, "125": ALLE, "50k": ["stock"]}
def one(a):
    cc, kind, ri, load = a; (ex, ins, me), lev, info = loop(*a); fs = SPR[ri] * RPM[ri] / 60.
    return a, norm(ex, fs), (norm(ins, fs), norm(me, fs)) if (kind, load) == (MOTOR_KIND[cc], "zug") else None, lev, info
MOTOR_KIND = {"50": "stock", "50k": "stock", "80": "sport", "125": "resonanz"}
def jobs(cc, kind): return [(cc, kind, i, "zug") for i in range(11)] + [(cc, kind, i, "schub") for i in range(11)] + [(cc, kind, i, "teil") for i in TEIL]

def build(sets=None, procs=3):
    from multiprocessing import Pool
    import json
    D = os.path.join(OUT, "motor"); os.makedirs(D, exist_ok=True); tabf = os.path.join(D, "pegel.json"); tab = json.load(open(tabf)) if os.path.exists(tabf) else {}
    with Pool(procs) as pool:
        for cc in KINDS:
            for kind in KINDS[cc]:
                if sets and cc + "_" + kind not in sets: continue
                R = pool.map(one, jobs(cc, kind), chunksize=1); x = np.concatenate([r[1] for r in R]); write_wav(os.path.join(D, "auspuff_%s_%s.wav" % (cc, kind)), x, 44100, import_mode=0)
                tab[cc + "_" + kind] = [round(float(r[3]), 1) for r in R]
                if kind == MOTOR_KIND[cc]: q = [r[2] for r in R if r[2]]; write_wav(os.path.join(D, "motor_%s.wav" % cc), np.concatenate([a[1] for a in q] + [a[0] for a in q]), 44100, import_mode=0)
                print("Motor", cc, kind, "%.1f MB" % (len(x) * 2 / 1e6), "Aussetzer Leerlauf %.2f" % R[11][4][0], tab[cc + "_" + kind][:11], flush=True); json.dump(tab, open(tabf, "w"))
    table(tab)

def table(tab):
    L = ["extends RefCounted", "## ERZEUGT von tools/synth_audio.py - nicht von Hand aendern.", "## Lage der Schleifen in auspuff_*.wav: zuerst 11x Zug, dann 11x Schub, dann Teillast (TEIL). motor_*.wav: 11x Mechanik, 11x Ansaugen.",
         "const REF := %.1f           ## Umdrehungen/s bei pitch_scale 1" % REF, "const RPM: Array[float] = %s" % [float(r) for r in RPM], "const SPR: Array[int] = %s" % SPR, "const REV: Array[int] = %s" % REV, "const TEIL: Array[int] = %s" % TEIL, "## Schalldruck aus der Simulation in dB (rel. 1 Pa in 1 m), gleiche Reihenfolge", "const LEVEL := {"]
    for k in sorted(tab): L.append('\t"%s": %s,' % (k, tab[k]))
    open(os.path.join(ROOT, "game", "scripts", "audio", "engine_table.gd"), "w").write("\n".join(L + ["}"]) + "\n")
