"""Vier eigene Stuecke, komplett hier komponiert und gemischt. Jedes ist eine nahtlose Schleife (Hallfahnen laufen in den Anfang).
menue      100 BPM d-Moll   filmischer Synthwave mit Breakbeat
phonk      156 BPM fis-Moll Drum&Bass/Phonk mit 808 und Kuhglocke
hardtek    150 BPM a-Moll   Hardtek/Techno mit Acid-Linie
werkstatt   78 BPM c-Moll   Lo-Fi mit E-Piano und Ratsche"""
import os, zlib
import numpy as np
from synth_audio_dsp import *
rg = lambda *k: np.random.default_rng(zlib.crc32(repr(k).encode()))
hz = lambda m: 440. * 2 ** ((np.asarray(m, float) - 69) / 12)
NN = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
def n(s):
    """'f#4' -> MIDI"""
    o = int(s[-1]); a = NN[s[0]] + s.count("#") - (len(s) > 2 and s[1] == "b"); return 12 * (o + 1) + a
def seq(s, step=.5):
    """Tonfolge als Text: 'd4 - f4 . a4:1.5'  (- haelt, . Pause, :Laenge in Schlaegen). Liefert [(Schlag, Dauer, MIDI)]"""
    out, t = [], 0.
    for w in s.split():
        q, _, d = w.partition(":"); d = float(d) if d else step
        if q == "-" and out: out[-1][1] += d
        elif q not in (".", "|"): out.append([t, d, n(q)])
        if q != "|": t += d
    return [tuple(x) for x in out]
def env(m, a, d, s, r, dur):
    """ADSR in Sekunden, dur = Tastendauer"""
    t = np.arange(m) / SR; e = np.minimum(1, t / max(a, 1e-4)) * (s + (1 - s) * np.exp(-np.maximum(0, t - a) / max(d, 1e-4))); return e * np.where(t > dur, np.exp(-(t - dur) / max(r, 1e-4)), 1) * np.minimum(1, (m - np.arange(m)) / 200)
def st(x): return x if x.ndim == 2 else np.stack([x, x], 1)
def pan(x, p): a = (p + 1) * np.pi / 4; return st(x) * np.array([np.cos(a), np.sin(a)]) * 1.2
def width(x, w): m = x.mean(1, keepdims=True); return m + (x - m) * w
def filt(x, f, k="low", o=2): return but(x, f, k, o)
def drive(x, g): return np.tanh(x * g) / np.tanh(g)
def eqc(x, *bands):
    """Klangregelung im Frequenzbereich (kreisfoermig): (Hz, dB, Guete) oder ('hp'|'lp', Hz)"""
    X = np.fft.rfft(x, axis=0); f = np.fft.rfftfreq(len(x), 1 / SR); H = np.ones(len(f))
    for b in bands: H = H * (hp(f, b[1], 2) if b[0] == "hp" else lp(f, b[1], 2) if b[0] == "lp" else shelf(f, b[1], b[2]) if b[0] == "hs" else bell(f, *b))
    return np.fft.irfft(X * (H[:, None] if x.ndim == 2 else H), len(x), axis=0)

class Mix:
    def __init__(s, bpm, bars): s.bpm = bpm; s.bars = bars; s.b = 60. / bpm; s.L = int(round(bars * 4 * s.b * SR)); s.tail = int(9 * SR); s.bus = {}; s.kicks = []
    def put(s, bus, x, beat, g=1., p=None):
        B = s.bus.setdefault(bus, np.zeros((s.L + s.tail, 2), np.float32)); i = int(round((beat % (s.bars * 4)) * s.b * SR)); x = pan(x, p) if p is not None else st(x); m = min(len(x), len(B) - i); B[i:i + m] += x[:m] * g
    def fold(s, x): y = x[:s.L].astype(float); y[:s.tail] += x[s.L:]; return y
    def curve(s, pts):
        """Automation: [(Takt, Wert)] linear"""
        t = np.arange(s.L) / SR / s.b / 4; return np.interp(t, [q[0] for q in pts], [q[1] for q in pts])
    def duck(s, depth=.8, rel=.22, beats=None, hold=.03):
        g = np.ones(s.L + 1); m = int((rel * 3 + hold) * SR); t = np.arange(m) / SR; c = 1 - depth * np.where(t < hold, 1, np.exp(-(t - hold) / rel * 1.6))
        for b in (beats if beats is not None else s.kicks):
            i = int((b % (s.bars * 4)) * s.b * SR); e = min(s.L, i + m); g[i:e] = np.minimum(g[i:e], c[:e - i])
        return g[:s.L, None]
_ir = {}
def hall(x, sec=2.2, dark=4500, pre=.018, lo=220, seed=1):
    k = (sec, dark, pre, lo, seed)
    if k not in _ir:
        m = int(sec * 1.25 * SR); t = np.arange(m) / SR; c = []
        for q in (0, 1):
            r = rg("ir", seed, q); w = r.standard_normal(m); y = filt(w, 700) * np.exp(-6.9 * t / sec) + filt(w, (700, dark), "band", 1) * np.exp(-6.9 * t / (sec * .8)) + .5 * filt(w, dark, "high", 1) * np.exp(-6.9 * t / (sec * .35)); y *= 1 - np.exp(-t / .012)
            for _ in range(9): y[int(r.uniform(.004, .06) * SR)] += r.choice([-1, 1]) * 12 * r.uniform(.4, 1)
            y = np.concatenate([np.zeros(int(pre * SR)), filt(y, lo, "high", 1)]); c.append(y / np.sqrt((y ** 2).sum()))
        _ir[k] = np.stack(c, 1)
    ir = _ir[k]; L = len(x); I = np.zeros((L, 2)); m = min(L, len(ir)); I[:m] = ir[:m]; mid = x.mean(1); a = .72
    return np.stack([np.fft.irfft(np.fft.rfft(x[:, c] * a + mid * (1 - a)) * np.fft.rfft(I[:, c]), L) for c in (0, 1)], 1)
def echo(x, sec, fb=.42, m=7, lo=350, hi=4200):
    d = int(sec * SR); y = np.zeros_like(x); z = x.mean(1); z = filt(filt(z, lo, "high", 1), hi, "low", 1); g = 1.
    for k in range(1, m + 1): g *= fb if k > 1 else 1; y[:, k % 2] += np.roll(z, d * k) * g; y[:, 1 - k % 2] += np.roll(z, d * k) * g * .25
    return y
def chorus(x, depth=.0022, rate=.6, base=.011, mix=.5):
    L = len(x); t = np.arange(L); y = np.empty_like(x); per = max(1, round(rate * L / SR)) / L
    for c in (0, 1): q = t - (base + depth * np.sin(2 * np.pi * (per * t + c * .25))) * SR; y[:, c] = np.interp(q % L, t, x[:, c], period=L)
    return x * (1 - mix * .5) + y * mix

# ------------------------------------------------------------------------------------------------ Schlagzeug
_dc = {}
def memo(f):
    def g(*a, **k):
        q = (f.__name__, a, tuple(sorted(k.items())))
        if q not in _dc: _dc[q] = f(*a, **k)
        return _dc[q]
    return g
@memo
def kick(f1=49., f0=210., sweep=.028, tau=.16, sec=.42, click=.35, dr=1.4):
    t = tt(sec); f = f1 + (f0 - f1) * np.exp(-t / sweep) + 900 * np.exp(-t / .0025); y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-(t / tau) ** 1.35) * np.minimum(1, t / .0008); r = rg("k"); c = filt(r.standard_normal(len(t)), (1800, 9000), "band", 1) * np.exp(-t / .0035); return drive(y, dr) + c * click
@memo
def tekkick(f1=51.9, sec=.36, dr=5.5):
    """Hardtek-Kick: langer Sinus-Sturz, mehrfach verzerrt, tonal gestimmt"""
    t = tt(sec); f = f1 + 190 * np.exp(-t / .030) + 1500 * np.exp(-t / .0032); y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-(t / (sec * .72)) ** 3); y = drive(y, dr); y = filt(y, 5200, "low", 1); y = drive(y + .35 * filt(y, (900, 2600), "band", 1), 2.2); r = rg("tk"); return (y * np.minimum(1, (sec - t) / .025) + filt(r.standard_normal(len(t)), 3000, "high", 1) * np.exp(-t / .003) * .5) * .8
@memo
def snare(body=196., bright=1., tau=.115, sec=.36, snap=1., seed=0):
    r = rg("sn", seed); t = tt(sec); y = np.sin(2 * np.pi * np.cumsum(body * (1 + .9 * np.exp(-t / .006))) / SR) * np.exp(-t / .055) * .9 + np.sin(2 * np.pi * body * 1.68 * t) * np.exp(-t / .035) * .45; w = r.standard_normal(len(t)); y = y + filt(w, (1100, 9500), "band", 1) * np.exp(-t / tau) * .85 * bright + filt(w, (1600, 3600), "band", 1) * np.exp(-t / .012) * 1.5 * snap; return drive(y, 1.5)
@memo
def clap(sec=.4, tau=.11, seed=0):
    r = rg("cl", seed); t = tt(sec); w = filt(r.standard_normal(len(t)), (850, 6200), "band", 1); e = sum(np.where(t >= a, np.exp(-(t - a) / .006), 0) for a in (0, .0105, .021)) + np.where(t >= .030, np.exp(-(t - .030) / tau), 0) * .9; y = w * e; return drive(y * 1.4, 1.4)
@memo
def hat(op=0, k=1., seed=0):
    sec = .42 if op else .09; t = tt(sec); r = rg("hh", seed); y = sum(np.sign(np.sin(2 * np.pi * f * k * 1.7 * t + i)) for i, f in enumerate((205.3, 304.4, 369.6, 522.7, 540., 800.))) * .16 + r.standard_normal(len(t)) * .5; y = filt(filt(y, 7200, "high", 2), 14500, "low", 1); return y * np.exp(-t / (.13 if op else .020 + .006 * (seed % 3))) * np.minimum(1, (sec - t) / .01)
@memo
def ride(sec=1.1): t = tt(sec); r = rg("ri"); y = sum(np.sin(2 * np.pi * f * t + f) for f in (2990, 3710, 4480, 5330, 6470, 7650, 9120, 10400)) * .12 + filt(r.standard_normal(len(t)), 6500, "high", 1) * .4; return y * (np.exp(-t / .28) * .7 + np.exp(-t / .02) * .6)
@memo
def crash(sec=3., seed=0): t = tt(sec); r = rg("cr", seed); return np.stack([(filt(rg("cr", seed, c).standard_normal(len(t)), (2600, 14000), "band", 1) + .10 * sum(np.sin(2 * np.pi * f * t + c + f) for f in (3120, 4290, 5470, 6930, 8210))) * np.exp(-t / .75) * np.minimum(1, t / .002) for c in (0, 1)], 1)
@memo
def tom(f, sec=.5): t = tt(sec); return drive(np.sin(2 * np.pi * np.cumsum(f * (1 + .8 * np.exp(-t / .02))) / SR) * np.exp(-t / .13), 1.6) + .15 * filt(rg("to").standard_normal(len(t)), (500, 4000), "band", 1) * np.exp(-t / .01)
@memo
def shaker(seed=0): t = tt(.11); return filt(rg("sh", seed).standard_normal(len(t)), (5200, 12000), "band", 1) * np.sin(np.pi * np.minimum(1, t / .10)) ** 1.6
@memo
def rim(): t = tt(.09); return (np.sin(2 * np.pi * 1720 * t) + .7 * np.sin(2 * np.pi * 480 * t)) * np.exp(-t / .010) + filt(rg("rm").standard_normal(len(t)), 2500, "high", 1) * np.exp(-t / .003) * .6
def riser(sec, f0=300, f1=9000, seed=0):
    t = tt(sec); u = t / sec; c = [svf(rg("rs", seed, q).standard_normal(len(t)), f0 * (f1 / f0) ** (u ** 1.4), 1.6, "bp") for q in (0, 1)]; return np.stack(c, 1) * (u ** 2.2)[:, None] * np.minimum(1, (sec - t) / .02)[:, None]
def uplift(sec, m0, m1): t = tt(sec); u = t / sec; f = hz(m0 + (m1 - m0) * u ** 1.6); y = osc(f, len(t), "saw") + osc(f * 1.008, len(t), "saw"); return svf(y, 500 + 5500 * u ** 2, 1.2, "lp") * u ** 1.8 * np.minimum(1, (sec - t) / .02)
@memo
def boom(sec=3.2): t = tt(sec); f = 34 + 62 * np.exp(-t / .14); y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .75) + .35 * filt(rg("bm").standard_normal(len(t)), 420) * np.exp(-t / .5) * 3; return drive(y, 1.6) * np.minimum(1, (sec - t) / .3)

# ------------------------------------------------------------------------------------------------ Toene
def supersaw(m, dur, a=.01, d=.3, s=.7, r=.15, cut=5000, res=.1, envf=0., det=.10, voices=7, seed=0, tau=.25):
    k = int((dur + r * 5) * SR); q = rg("ss", seed, m, round(dur, 3)); y = np.zeros((k, 2)); f = hz(m)
    for i in range(voices): c = (i - (voices - 1) / 2) / max(1, (voices - 1) / 2); o = osc(f * 2 ** (c * det / 12), k, "saw", q.random()); a_ = (c * .85 + 1) * np.pi / 4; y[:, 0] += o * np.cos(a_); y[:, 1] += o * np.sin(a_)
    t = np.arange(k) / SR; fc = cut * (1 + envf * np.exp(-t / tau)); y = np.stack([ladder(y[:, c] / voices ** .5, fc, res, drive=.8) for c in (0, 1)], 1); return y * env(k, a, d, s, r, dur)[:, None]
def pluck(m, dur=.2, cut=2600, dec=.16, res=1.4, wave="saw", r=.10, sub=.2):
    k = int((dur + .5) * SR); t = np.arange(k) / SR; f = hz(m); y = osc(f, k, wave, .1, pw=.32) + osc(f * 1.004, k, wave, .6, pw=.4) + sub * osc(f / 2, k, "sq"); return ladder(y * .6, 180 + cut * np.exp(-t / dec), res, drive=1.1) * env(k, .002, dec * 2.2, .12, r, dur)
def reese(m, dur, c0=300, c1=900, rate=.5, det=.16, seed=0, r=.03):
    k = int((dur + r * 5) * SR); t = np.arange(k) / SR; q = rg("re", seed, m, round(dur, 3)); f = hz(m); y = [sum(osc(f * 2 ** (c * det / 12), k, "saw", q.random()) for c in cs) for cs in ((-1., .3, .8), (1., -.3, -.7))]; fc = c0 + (c1 - c0) * (.5 - .5 * np.cos(2 * np.pi * rate * t + q.random() * 2)); z = np.stack([ladder(v * .5, fc, .9, drive=1.6) for v in y], 1); return z * env(k, .004, 1, 1, r, dur)[:, None]
def sub(m, dur, a=.006, r=.03, h=.15): k = int((dur + r * 5) * SR); t = np.arange(k) / SR; f = hz(m); y = np.sin(2 * np.pi * f * t); return drive(y + h * np.sin(4 * np.pi * f * t), 1.2) * env(k, a, 1, 1, r, dur)
def b808(notes, b, dr=2.6, tau=1.1):
    """808-Linie mit Gleiten: [(Schlag, Dauer, MIDI, von-MIDI oder None)] -> ein Feld"""
    T = max(s + d for s, d, *_ in notes); k = int((T * b + .4) * SR); y = np.zeros(k)
    for s, d, m, *g in notes:
        j = int((d * b + .05) * SR); t = np.arange(j) / SR; f = np.full(j, float(hz(m)))
        if g and g[0]: f = hz(m + (g[0] - m) * np.exp(-t / .045))
        f = f * (1 + 2.2 * np.exp(-t / .010)); w = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau) * np.minimum(1, t / .001) * np.minimum(1, (j - np.arange(j)) / (.02 * SR)); i = int(s * b * SR); y[i:i + j] += w[:max(0, k - i)]
    return filt(drive(y, dr), 3800, "low", 1) * .7 + y * .4
@memo
def cowbell(m, dur=.22, dr=2.2):
    k = int((dur + .25) * SR); t = np.arange(k) / SR; f = float(hz(m)); y = osc(f, k, "sq", 0.) + .8 * osc(f * 1.4983, k, "sq", .3) + .25 * osc(f * 2.0, k, "sq", .2); y = svf(y, min(9000, f * 2.6), 1.1, "bp") + .35 * svf(y, 5200, .9, "bp"); e = np.exp(-t / .018) * .7 + np.exp(-t / (dur * .75)) * .6; y = drive(y * e * 1.3, dr); return filt(y, 260, "high", 1) * np.minimum(1, (k - np.arange(k)) / 900) * np.minimum(1, t / .0007)
def acid(notes, b, total, cut, res=3.3, dr=2.2, dec=.16, amt=1.):
    """303: durchgehender Oszillator mit Gleiten und Akzent. notes: (Schlag, Dauer, MIDI, Akzent, Gleiten); cut: Feld (Hz)"""
    k = int(total * b * SR); f = np.full(k, 110.); a = np.zeros(k); e = np.zeros(k); last = None; t_ = np.arange(k) / SR
    for s, d, m, ac, sl in notes:
        i = int(s * b * SR); j = min(k, int((s + d) * b * SR)); q = np.arange(k - i) / SR; tgt = float(hz(m)); f[i:] = tgt if not sl or last is None else tgt * (last / tgt) ** np.exp(-q / .022); last = tgt
        w = np.arange(j - i) / SR; g = (1. if ac else .72); a[i:j] = np.maximum(a[i:j], g * np.exp(-w / .35)) if not sl else g * .85; e[i:j] = np.exp(-w / (dec * (.7 if ac else 1.))) * (1.6 if ac else 1.) if not sl else e[max(0, i - 1)] * np.exp(-w / dec)
    a = np.convolve(a, np.hanning(180) / np.hanning(180).sum(), "same"); y = osc(f, k, "saw"); y = ladder(y, np.minimum(9000, cut * (.55 + 2.6 * amt * e)), res, drive=1.5); return drive(y * a * 1.5, dr)
def lead(notes, b, total, cut=3200, glide=.03, vib=.0035, dr=1.2, wave="saw", a=.012, r=.12, det=.07):
    """Monophone Melodiestimme mit Gleiten und spaetem Vibrato"""
    k = int((total * b + 1.) * SR); f = np.zeros(k); g = np.zeros(k); last = None
    for s, d, m in notes:
        i = int(s * b * SR); j = int((s + d) * b * SR); q = np.arange(k - i) / SR; tg = float(hz(m)); f[i:] = tg if last is None else tg * (last / tg) ** np.exp(-q / glide); f[i:] *= 1 + vib * np.sin(2 * np.pi * 5.3 * q) * np.clip((q - .22) / .3, 0, 1); last = tg; w = np.arange(k - i) / SR; e = np.minimum(1, w / a) * (.75 + .25 * np.exp(-w / .15)) * np.where(w > d * b * .96, np.exp(-(w - d * b * .96) / r), 1); g[i:] = np.maximum(e, g[i:] * (np.arange(k - i) < 60) * (1 - np.minimum(1, np.arange(k - i) / 60)))
    f[f == 0] = 200.; c = [osc(f * 2 ** (x * det / 12), k, wave, p) + osc(f * 2 ** (-x * det * .6 / 12), k, wave, p + .37) + .5 * osc(f / 2, k, "sq", p) for x, p in ((1, .1), (-1, .5))]; return np.stack([drive(ladder(v * .4, cut * (.6 + .4 * g), .6) * g, dr) for v in c], 1)
def ep(m, dur, vel=.7, seed=0):
    """E-Piano: FM mit Stimmgabel-Anschlag"""
    k = int((dur + .9) * SR); t = np.arange(k) / SR; f = float(hz(m)) * (1 + .0012 * rg("ep", m, seed).standard_normal()); tau = 1.9 * (60 / m) ** 1.5; b_ = np.sin(2 * np.pi * f * t + vel * 1.5 * np.exp(-t / .45) * np.sin(2 * np.pi * f * t)); g = np.sin(2 * np.pi * f * t + vel * .55 * np.exp(-t / .07) * np.sin(2 * np.pi * f * 14 * t)); y = (b_ * .7 + g * .45) * np.exp(-t / tau) * np.minimum(1, t / .003) * np.where(t > dur, np.exp(-(t - dur) / .12), 1) * np.minimum(1, (k - np.arange(k)) / 900); tr = .22 * np.sin(2 * np.pi * 4.6 * t); return np.stack([y * (1 + tr), y * (1 - tr)], 1) * vel
def ubass(m, dur, vel=.8): k = int((dur + .25) * SR); t = np.arange(k) / SR; f = float(hz(m)) * (1 + .02 * np.exp(-t / .03)); ph = 2 * np.pi * np.cumsum(f) / SR; y = np.sin(ph) * np.exp(-t / .9) + .45 * np.sin(2 * ph) * np.exp(-t / .3) + .2 * np.sin(3 * ph) * np.exp(-t / .15) + .1 * filt(rg("ub").standard_normal(k), (300, 1500), "band", 1) * np.exp(-t / .012); return drive(y * vel, 1.3) * np.where(t > dur, np.exp(-(t - dur) / .05), 1) * np.minimum(1, t / .002) * np.minimum(1, (k - np.arange(k)) / 900)
def guitar(m, dur, seed=0, bright=.5):
    """Gezupfte Saite (Karplus-Strong als langes rueckgekoppeltes Filter)"""
    k = int((dur + .6) * SR); f = float(hz(m)); N = int(SR / f - .5); r = rg("gt", seed, m); x = np.zeros(k); x[:N] = filt(r.standard_normal(N * 3), 1500 + 5000 * bright, "low", 1)[N:2 * N]; g = .5 ** (1 / (f * 1.1)); fr = SR / f - .5 - N; a = np.zeros(N + 3); a[0] = 1; h = np.convolve([.5, .5], [1 - fr, fr]) * g; a[N:N + 3] -= h; y = signal.lfilter([1.], a, x); y -= y.mean(); t = np.arange(k) / SR; return filt(y, 90, "high", 1) * np.where(t > dur, np.exp(-(t - dur) / .08), 1) * np.minimum(1, (k - np.arange(k)) / 900) * .9

def master(M, parts, target=-14., bands=(), wid=1.):
    """parts: {Bus: (Signal, Ziel-LUFS)} -> jede Gruppe auf festen Pegel, dann Summe, Klebekompressor, Begrenzer"""
    out = np.zeros((M.L, 2)); rep = {}
    for k, (x, lv) in parts.items(): g = db(lv - lufs(x)); out += x * g; rep[k] = round(float(20 * np.log10(g)), 1)
    out = eqc(out, ("hp", 27), *bands); lo = filt(out[::-1], 110, "low", 1)[::-1]; side = (lo[:, :1] - lo[:, 1:]) * .5; out[:, :1] -= side; out[:, 1:] += side      # Bass mono
    out = width(out, wid); out *= db(-15. - lufs(out)); twice = np.concatenate([out, out]); g = comp_gain(np.abs(twice).max(1), -13, 2., .018, .16, 8)[M.L:]; out = out * g[:, None]
    for _ in range(5): y = out; y = np.where(np.abs(out) < .7, out, np.sign(out) * (.7 + .28 * np.tanh((np.abs(out) - .7) / .28))); z = limit(np.concatenate([y, y]), .82)[M.L:]; d = target - lufs(z); out = out * db(d)
    return z.astype(float), rep

# ================================================================================================ 1) MENUE
def menue():
    """d-Moll, 100 BPM, 56 Takte = 134 s. Intro 8 - Puls 8 - Thema 16 - Pause 8 - Finale 12 - Ausklang 4"""
    M = Mix(100, 56); b = M.b; P = M.put; r = rg("menue")
    dm, bb, f_, c_, gm, a_ = [n(x) for x in ("d2", "b1", "f2", "c2", "g1", "a1")]; bb -= 1
    A = [(dm, ("d3", "a3", "c4", "e4", "f4")), (bb, ("bb2", "f3", "a3", "c4", "d4")), (f_, ("f2", "c3", "e3", "g3", "a3")), (c_, ("c3", "g3", "bb3", "d4", "e4"))]          # Dm9 Bbmaj9 Fmaj9 C9
    B = [(dm, ("d3", "a3", "c4", "e4", "f4")), (bb, ("bb2", "f3", "a3", "c4", "d4")), (gm, ("g2", "d3", "f3", "a3", "bb3")), (a_, ("a2", "e3", "g3", "c#4", "d4"))]        # ... Gm9 A7sus
    ch = {k: (A if (k // 4) % 2 == 0 else B)[k % 4] for k in range(28)}                                    # je 2 Takte
    for k in range(28):
        root, v = ch[k]; bar = k * 2
        for i, q in enumerate(v): P("pad", supersaw(n(q), 8 * b - .1, a=.5 if bar < 48 else .3, d=2, s=.8, r=.7, cut=1500, res=.15, det=.16, voices=5, seed=i), bar * 4, .8 if i else 1.)
    # Bass: Achtelpuls ab Takt 8, synkopiert im Thema
    for k in range(4, 26):
        root, v = ch[k]; bar = k * 2
        if 32 <= bar < 40: P("sub", sub(root, 7.5 * b, .05, .3), bar * 4, .8); continue
        for e in range(16):
            full = bar >= 16; o = 12 if full and e in (3, 6, 11, 14) else 0; ac = 1. if e % 4 == 0 else .72
            if full and e in (4, 12): continue
            P("bass", pluck(root + o, .20, 700 if not full else 1500, .13, 1.1, sub=.8), bar * 4 + e * .5, ac)
        for s_, d_ in (((0, 1.4), (1.5, 1.), (3, .9), (4, 1.4), (5.5, 1.), (7, .9)) if bar >= 16 else ((0, 7.8),)): P("sub", sub(root, d_ * b), bar * 4 + s_)
    # Arpeggio 16tel, Filter oeffnet sich
    for k in range(28):
        root, v = ch[k]; bar = k * 2; nn = [n(q) for q in v]; pat = [0, 2, 4, 1, 3, 4, 2, 3, 0, 2, 4, 3, 1, 4, 3, 2]
        op = np.interp(bar, [0, 8, 16, 32, 39, 40, 52, 56], [500, 1500, 2600, 900, 3000, 3200, 1600, 500])
        for e in range(32): P("arp", pluck(nn[pat[e % 16]] + 12, .11, op * (1 + .25 * np.sin(e * .7)), .09, 1.6, "sq", sub=0), bar * 4 + e * .25, .55 + .3 * (e % 4 == 0) + .1 * r.random(), .55 * np.sin(e * 1.1))
    # Thema (Achttakter, zwei Fassungen)
    T1 = "a4:1.5 g4:.5 f4:1 e4:1 | f4:2 d4:1.5 c4:.5 | d4:3 .:1 | f4:.5 g4:.5 a4:1.5 f4:.5 c5:1 | c5:2.5 a4:.5 g4:.5 a4:.5 | a4:3 .:1 | g4:1.5 e4:.5 c4:1 e4:1 | g4:2 bb4:1 a4:1"
    T2 = "a4:1.5 g4:.5 f4:1 e4:1 | f4:2 d4:1 a4:1 | d5:2.5 c5:.5 bb4:.5 a4:.5 | bb4:1.5 a4:.5 f4:2 | bb4:1.5 a4:.5 g4:1 d5:1 | d5:2 c5:1 bb4:1 | a4:3 g4:.5 a4:.5 | c#5:2 e5:2"
    def mel(bar, s, o=0, g=1., bus="lead", cut=3000): x = [(t, d * .97, m + o) for t, d, m in seq(s)]; P(bus, lead(x, b, 32, cut * 1.35, .035), bar * 4, g)
    mel(16, T1); mel(24, T2); mel(40, T1, 0, 1.); mel(40, T1, 12, .42, "lead", 5200)
    x = seq("f4:4 e4:4 | d4:4 f4:4 | c4:4 a4:4 | g4:4 e4:4"); [P("strings", supersaw(m, d * b, .25, 1, .85, .5, 2600, .1, det=.13, voices=5, seed=9), 24 * 4 + t) for t, d, m in x]
    y = seq("a4:4 c5:4 | bb4:4 d5:4"); [P("strings", supersaw(m, d * b, .2, 1, .85, .6, 3400, .1, det=.13, voices=7, seed=8), 48 * 4 + t, .9) for t, d, m in y]
    # Pause: einsames Klaviermotiv
    for t, d, m in seq("d5:1.5 a4:.5 f4:2 | .:1 e4:1 f4:1 a4:1 | d5:1.5 a4:.5 f4:1 c5:1 | bb4:3 .:1 | g4:1.5 bb4:.5 d5:2 | .:1 f5:1 e5:1 d5:1 | e5:1.5 c#5:.5 a4:2 | a4:4"): P("keys", ep(m, d * b * 1.6, .75), 32 * 4 + t); P("keys", ep(m - 12, d * b, .35), 32 * 4 + t)
    for t, d, m in seq("a5:3 f5:1 | e5:4 | d5:3 c5:1 | a4:4"): P("keys", ep(m, d * b * 1.4, .5), t); P("keys", ep(m, d * b * 1.4, .4), 52 * 4 + t)
    # Schlagzeug: Breakbeat mit Geisternoten
    K = [(0, 1.), (.75, .55), (2.5, .95), (4, 1.), (5.25, .6), (6.5, .9), (6.75, .5)]; S = [(1, 1.), (3, 1.), (5, 1.), (7, 1.)]; G = [(1.75, .22), (2.25, .28), (3.75, .25), (5.75, .3), (7.25, .22), (7.75, .4)]
    kk = kick(47, 190, .03, .17, .45, .3); sn = snare(188, 1., .13, .4); 
    for bar in range(8, 16): 
        for q in (0, 2): P("kick", kick(47, 150, .03, .15, .4, .08), bar * 4 + q, .75); M.kicks.append(bar * 4 + q)
        for e in range(8): P("hats", hat(0, 1., e % 3), bar * 4 + e * .5 + .02 * (e % 2), .35 if e % 2 else .2, .3)
    for bar in list(range(16, 32, 2)) + list(range(40, 52, 2)):
        for q, g in K: P("kick", kk, bar * 4 + q, g); M.kicks.append(bar * 4 + q)
        for q, g in S: P("snare", sn, bar * 4 + q, g); P("snare", clap(.35, .09), bar * 4 + q + .012, .45 * g)
        for q, g in G: P("snare", snare(205, .8, .06, .2, .5, 1), bar * 4 + q + .012, g)
        for e in range(16):
            P("hats", hat(0, 1., e % 3), bar * 4 + e * .5 + (.025 if e % 2 else 0), .55 if e % 2 == 0 else .38 + .1 * r.random(), .25)
            if e in (3, 11): P("hats", hat(0, 1.05, 1), bar * 4 + e * .5 + .25, .3, .25)
        P("hats", hat(1), bar * 4 + 7.5, .5, .25); P("hats", hat(1), bar * 4 + 2.5, .3, .25)
        if bar in (22, 30, 46, 50):
            for i, q in enumerate((6., 6.25, 6.5, 6.75, 7.25, 7.5, 7.75)): P("snare", tom((190, 165, 165, 140, 120, 105, 92)[i]), bar * 4 + q, .55, .5 - i * .16)
    for bar in (16, 40, 24): P("fx", crash(), bar * 4, .8)
    P("fx", boom(), 16 * 4, 1.); P("fx", boom(), 40 * 4, 1.); P("fx", boom(), 32 * 4, .8); P("fx", riser(4 * 4 * b, 250, 8000), 12 * 4, .7); P("fx", riser(4 * 4 * b, 250, 9500, 1), 36 * 4, .9); P("fx", uplift(2 * 4 * b, 50, 74), 38 * 4, .35)
    for i in range(16): P("snare", snare(200, .9, .07, .2, .8), 38 * 4 + i * .5 if i < 8 else 39 * 4 + (i - 8) * .25 + (0 if i < 12 else 1.), .15 + .035 * i) if i < 12 else None
    F = {k: M.fold(v) for k, v in M.bus.items()}; du = M.duck(.62, .20); cut = M.curve([(0, .35), (8, .7), (16, 1), (32, .8), (39, 1), (40, 1), (52, .8), (56, .35)])[:, None]
    pad = chorus(F["pad"], .003, .4) * du * cut; arp = F["arp"] * (.3 + .7 * du); arp = arp + .5 * echo(arp, .75 * b, .45); ld = F["lead"] + .32 * echo(F["lead"], .75 * b, .4) + .3 * hall(F["lead"], 2.4); keys = F["keys"] + .55 * hall(F["keys"], 3.2, 5200) + .35 * echo(F["keys"], 1.5 * b, .45); strg = chorus(F["strings"], .003, .5) * (.4 + .6 * du); strg = strg + .4 * hall(strg, 2.6)
    dr = F["kick"] * .95 + F["snare"] * .85; dr = drive(dr, 1.15) + .11 * hall(F["snare"], 1.1, 6000); bas = F["bass"] * du
    return master(M, {"drums": (dr, -17.), "hats": (F["hats"], -29.5), "bass": (bas, -20.5), "sub": (F["sub"] * M.duck(.8, .16) * M.curve([(0, .5), (15.9, .5), (16, 1), (32, .8), (40, 1), (56, .6)])[:, None], -25.5), "pad": (pad + .5 * hall(pad, 3.2), -23.), "arp": (arp + .22 * hall(arp, 2.2), -24.), "lead": (ld, -19.5), "strings": (strg, -24.), "keys": (keys, -21.5), "fx": (F["fx"] + .4 * hall(F["fx"], 3), -25.)}, bands=((300, -2., .8), (3200, 2.5, .7), ("hs", 7000, 3.)))

# ================================================================================================ 2) PHONK / DRUM & BASS
def phonk():
    """fis-Moll, 156 BPM, 88 Takte = 135 s. Intro 8 - Aufbau 8 - Drop 16 - Variante 8 - Pause 12 - Aufbau 4 - Drop zwei 24 - Ausklang 8"""
    M = Mix(156, 88); b = M.b; P = M.put; r = rg("phonk"); R1 = n("f#1")
    # Kuhglocken-Riff, zwei Takte, 8tel/16tel mit Luft
    C1 = "f#4:.75 f#4:.75 a4:.5 f#4:.5 c#5:.75 b4:.75 | a4:.5 b4:.5 a4:.5 f#4:1 e4:.5 f#4:1 | f#4:.75 f#4:.75 a4:.5 f#4:.5 e5:.75 c#5:.75 | d5:.5 c#5:.5 b4:.5 a4:1 b4:.5 g#4:1"
    C2 = "c#5:.5 c#5:.25 e5:.5 c#5:.25 b4:.5 a4:.5 b4:.5 c#5:1 | f#5:.5 e5:.5 c#5:.5 b4:.5 a4:.5 b4:.5 g#4:1 | f#4:.5 a4:.5 c#5:.5 f#5:1 e5:.5 f#5:1 | g5:.75 f#5:.75 d5:.5 c#5:.5 b4:.5 a4:.5 g#4:.5"
    def bell_(bar, s, g=1., o=0, bus="bell"): [P(bus, cowbell(m + o, .10 + .16 * d), bar * 4 + t, g * (.82 + .18 * ((t % 1) == 0)), .12 * np.sin(t * 2.1)) for t, d, m in seq(s)]
    for bar in range(0, 8, 4): bell_(bar, C1, .8, 0, "bellf")
    for bar in range(8, 16, 4): bell_(bar, C1, .9, 0, "bellf")
    for bar in range(16, 32, 4): bell_(bar, C1); bell_(bar, C1, .30, 12) if bar >= 24 else None
    for bar in range(32, 40, 4): bell_(bar, C2)
    for bar in range(44, 52, 4): bell_(bar, C1, .7, -12, "bellf")
    for bar in range(56, 80, 4): bell_(bar, C1 if (bar // 4) % 2 == 0 else C2); bell_(bar, C1 if (bar // 4) % 2 == 0 else C2, .28, 12)
    for bar in range(80, 88, 4): bell_(bar, C1, .8, 0, "bellf")
    # 808: Grundton fis, d, e, cis mit Gleiten
    f, d_, e_, c_ = R1, n("d1"), n("e1"), n("c#1")
    L1 = [(0, 1.4, f), (1.5, .9, f), (2.5, 1.4, f + 12, f), (4, 1.4, f), (5.5, 1.4, f, f + 7), (7, .9, e_ + 12, f + 12), (8, 1.4, d_), (9.5, .9, d_), (10.5, 1.4, d_ + 12, d_), (12, 1.4, e_), (13.5, 1.4, e_ + 12, e_), (15, .9, c_ + 12, e_ + 12)]
    L2 = [(0, .7, f), (.75, .7, f), (1.5, 1.4, f + 12, f), (3, .9, f), (4, 1.9, f), (6, .7, f + 15, f + 12), (6.75, 1.1, f + 12, f + 15), (8, .7, d_), (8.75, .7, d_), (9.5, 1.4, d_ + 12, d_), (11, .9, d_), (12, 1.4, c_ + 12, d_), (13.5, .9, c_ + 12), (14.5, 1.4, c_, c_ + 12)]
    for bar in list(range(16, 32, 4)) + list(range(56, 80, 4)): P("b808", b808(L1, b), bar * 4)
    for bar in range(32, 40, 4): P("b808", b808(L2, b), bar * 4)
    for bar, m in ((40, f), (44, d_), (48, e_)): P("b808", b808([(0, 7., m)], b, 1.8, 2.6), bar * 4, .9)
    # Reese darueber im zweiten Drop: das Drum&Bass-Brett
    for bar in range(64, 80, 4):
        for s_, d, m in ((0, 3.8, f), (4, 2.8, f), (7, .9, e_), (8, 3.8, d_), (12, 1.9, e_), (14, 1.9, c_)): P("reese", reese(m + 12, d * b * .96, 260, 1500, 1. / (b * (2 if bar % 8 else 1)), .22), bar * 4 + s_)
    # Trommeln: D&B-Break, im ersten Drop halb so dicht (Phonk), danach volle Fahrt
    kk = kick(50, 230, .022, .13, .34, .5, 1.8); sn = snare(205, 1.1, .13, .4, 1.2); g_ = snare(230, .7, .05, .16, .4, 2)
    def half(bar):
        for q, g in ((0, 1.), (1.5, .8), (2.75, .7), (4, 1.), (5.5, .85), (6.75, .6)): P("kick", kk, bar * 4 + q, g); M.kicks.append(bar * 4 + q)
        for q in (2, 6): P("snare", sn, bar * 4 + q); P("snare", clap(.45, .13), bar * 4 + q + .01, .8)
        for e in range(32): 
            if e % 2 == 0 or e % 16 in (7, 13, 15): P("hats", hat(0, 1.05, e % 3), bar * 4 + e * .25, .5 if e % 4 == 0 else .30, .3)
        for i in range(6): P("hats", hat(0, 1.1, i % 3), bar * 4 + 7 + i / 6, .2 + .06 * i, -.35)
    def dnb(bar, v):
        for q, g in (((0, 1.), (2.5, .95), (4, 1.), (6.5, .9)) if v % 2 == 0 else ((0, 1.), (2.5, .95), (3.25, .5), (4, 1.), (5.5, .7), (6.5, .95))): P("kick", kk, bar * 4 + q, g); M.kicks.append(bar * 4 + q)
        for q in (1, 3, 5, 7): P("snare", sn, bar * 4 + q); P("snare", clap(.3, .07), bar * 4 + q + .008, .35)
        for q, g in ((1.75, .3), (2.25, .35), (3.75, .4), (5.75, .3), (6.25, .3), (7.5, .35), (7.75, .5)): P("snare", g_, bar * 4 + q + .015, g)
        for e in range(16): P("hats", hat(0, 1., e % 3), bar * 4 + e * .5 + .012 * (e % 2), .6 if e % 2 == 0 else .42, .28); P("hats", shaker(e % 4), bar * 4 + e * .5 + .25, .35, -.3)
        for q in (0, 1, 2, 3, 4, 5, 6, 7): P("ride", ride(), bar * 4 + q + .5, .5, .4)
    for bar in range(16, 32, 2): half(bar)
    for i, bar in enumerate(range(32, 40, 2)): dnb(bar, i)
    for i, bar in enumerate(range(56, 80, 2)): dnb(bar, i)
    for bar in range(8, 16, 2):
        for q in (2, 6): P("snare", clap(.45, .13), bar * 4 + q, .6)
        for e in range(16): P("hats", hat(0, 1., e % 3), bar * 4 + e * .5, .4 if e % 2 else .25, .3)
        for q in (0, 1.5, 4, 5.5): P("kick", kick(50, 160, .03, .12, .3, .1), bar * 4 + q, .7); M.kicks.append(bar * 4 + q)
    for bar in range(80, 86, 2):
        for q in (2, 6): P("snare", clap(.45, .13), bar * 4 + q, .55)
        for q in (0, 1.5, 4, 5.5): P("kick", kick(50, 160, .03, .12, .3, .1), bar * 4 + q, .65); M.kicks.append(bar * 4 + q)
    for s_ in (14, 54):                                                                                            # Wirbel vor dem Drop
        for i in range(8): P("snare", snare(200, .9, .07, .2, .9), s_ * 4 + i * .5, .25 + .03 * i)
        for i in range(12): P("snare", snare(200 + i * 6, .9, .06, .2, .9), (s_ + 1) * 4 + i * .25, .45 + .03 * i)
    # Dunkle Flaechen und Chorstimmen
    V = {"a": ("f#3", "a3", "c#4", "f#4"), "b": ("d3", "a3", "d4", "f#4"), "c": ("e3", "g#3", "b3", "e4"), "d": ("c#3", "g#3", "b3", "e#4")}
    prog = [("a", 2), ("b", 1), ("c", 1)]; bar = 0
    while bar < 88:
        for k, L in prog:
            for i, q in enumerate(V[k]): P("pad", supersaw(n(q) if q != "e#4" else 65, L * 4 * b - .05, .08, 1.5, .8, .3, 1300, .3, det=.2, voices=5, seed=i), bar * 4, .8)
            bar += L
    for bar, q in ((40, "c#5:4 b4:4 | a4:6 g#4:2 | f#4:4 a4:4 | b4:4 g#4:4"),(44, "f#5:4 e5:4 | d5:6 c#5:2 | d5:4 e5:4 | c#5:8")): 
        for t, d, m in seq(q):
            k = int((d * b + .8) * SR); u = np.arange(k) / SR; f0 = hz(m) * (1 + .006 * np.sin(2 * np.pi * 5.2 * u)); s_ = osc(f0, k, "saw") + osc(f0 * 1.007, k, "saw", .3) + .15 * r.standard_normal(k); v = sum(svf(s_, q_, 6, "bp") * g for q_, g in ((620, 1.), (1080, .7), (2600, .3))); P("choir", v * env(k, .15, 1, .9, .3, d * b), bar * 4 + t)
    for bar in (16, 32, 56, 64, 72, 80): P("fx", crash(3., bar % 3), bar * 4, .9)
    for bar in (16, 40, 56): P("fx", boom(), bar * 4, 1.)
    P("fx", riser(4 * 4 * b, 250, 9000), 12 * 4, .9); P("fx", riser(6 * 4 * b, 200, 11000, 1), 50 * 4, 1.); P("fx", uplift(2 * 4 * b, 54, 78), 54 * 4, .45); P("fx", crash(3., 1)[::-1] * .8, 40 * 4 - 3 / b, .8)
    kn = r.standard_normal(M.L); kn = np.where(np.abs(kn) > 4.05, kn, 0); vin = eqc(np.stack([kn, np.roll(kn, 40)], 1) * .5 + .004 * r.standard_normal((M.L, 2)), ("hp", 700), ("lp", 7500))
    F = {k: M.fold(v) for k, v in M.bus.items()}; F["bell"] = drive(F["bell"] * .8, 1.6)
    fl = M.curve([(0, 420), (7, 1100), (8, 1500), (15, 6000), (16, 9000), (43, 9000), (44, 700), (52, 3500), (54, 9000), (80, 9000), (81, 4000), (88, 420)]); bf = np.stack([svf(np.tile(F["bellf"][:, c], 2), np.tile(fl, 2), .9, "lp")[M.L:] for c in (0, 1)], 1)
    ks = [x for x in M.kicks]; du = M.duck(.75, .16, ks); bell_m = F["bell"] * (.55 + .45 * du); pad = chorus(F["pad"], .003, .5) * du * M.curve([(0, .9), (15, 1), (16, .55), (39, .55), (40, 1), (55, 1), (56, .5), (80, .6), (81, 1), (88, .9)])[:, None]
    dr = drive(F["kick"] + F["snare"] * .82, 1.35) + .10 * hall(F["snare"], .9, 6500); low = drive(F["b808"] * M.duck(.55, .09, ks), 1.2)
    return master(M, {"drums": (dr, -16.8), "hats": (F["hats"], -28.), "ride": (F["ride"], -33.), "b808": (low, -18.5), "reese": (eqc(F["reese"], ("hp", 95)) * du, -21.), "bell": (bell_m + .16 * hall(F["bell"], 1.5, 5500) + .14 * echo(F["bell"], .75 * b, .35), -20.), "bellf": (bf + .35 * hall(bf, 2.4), -23.), "pad": (pad + .4 * hall(pad, 2.8), -24.5), "choir": (F["choir"] + .8 * hall(F["choir"], 3.4), -22.5), "fx": (F["fx"] + .35 * hall(F["fx"], 2.5), -24.), "vinyl": (vin, -42.)}, bands=((350, -1.5, .8), (2800, 1.5, .7), ("hs", 6500, 2.)), wid=1.15)

# ================================================================================================ 3) HARDTEK
def hardtek():
    """a-Moll, 150 BPM, 88 Takte = 141 s. Intro 8 - Acid 8 - Aufzug 4 - Drop 16 - Atmen 4 - Drop zwei 12 - Pause 8 - Aufbau 4 - Drop drei 20 - Ausklang 4"""
    M = Mix(150, 88); b = M.b; P = M.put; r = rg("tek"); kk = tekkick(55.); drop = list(range(20, 36)) + list(range(40, 52)) + list(range(64, 84)); on = list(range(0, 16)) + drop + [84, 85, 86, 87]
    for bar in on:
        for q in range(4):
            if bar in (35, 51, 83) and q == 3: continue
            P("kick", kk, bar * 4 + q, 1.); M.kicks.append(bar * 4 + q)
        if bar % 8 == 7 and bar in drop: [P("kick", tekkick(55., .18), bar * 4 + 3 + q, .8) for q in ((.5, .75) if bar not in (35, 51, 83) else (0, .25, .5, .75))]
    # Offbeat-Bass: rollt zwischen den Kicks
    roots = [n("a1"), n("a1"), n("f1"), n("g1")]
    for bar in range(8, 88):
        if bar in drop or 8 <= bar < 16 or bar >= 84:
            R_ = roots[(bar // 2) % 4]
            for q in range(4):
                for s_, g in ((.25, .55), (.5, 1.), (.75, .75)): k = pluck(R_, .085, 900 if bar < 16 else 1700, .07, 1.2, sub=1.2, r=.03); P("bass", k, bar * 4 + q + s_, g)
    # Acid-Linie: 16tel-Muster ueber zwei Takte
    a = n("a2"); Z = [(0, a, 1, 0), (1, a, 0, 0), (2, a + 12, 0, 1), (3, a, 0, 0), (5, a + 3, 1, 0), (6, a, 0, 1), (7, a + 7, 0, 0), (9, a, 0, 0), (10, a + 12, 1, 0), (11, a + 10, 0, 1), (12, a + 7, 0, 0), (14, a + 3, 1, 1), (15, a + 5, 0, 0),
                      (16, a, 1, 0), (17, a, 0, 0), (18, a + 12, 0, 1), (19, a + 13, 0, 0), (21, a + 12, 1, 0), (22, a, 0, 0), (23, a + 7, 0, 1), (25, a + 5, 0, 0), (26, a + 3, 1, 0), (27, a, 0, 0), (28, a - 2, 0, 1), (30, a + 10, 1, 0), (31, a + 8, 0, 1)]
    def ac(b0, b1, pts, g=1.):
        t = (b1 - b0) * 4; ev = []
        for k in range(0, b1 - b0, 2):
            R_ = {0: 0, 1: 0, 2: -4, 3: -2}[((b0 + k) // 2) % 4]; ev += [(k * 4 + s_ * .25, .24 if not sl else .26, m + R_, x, sl) for s_, m, x, sl in Z]
        k = int(t * b * SR); c = np.exp(np.interp(np.arange(k) / SR / b / 4 + b0, [p[0] for p in pts], [np.log(p[1]) for p in pts])); P("acid", acid(ev, b, t, c), b0 * 4, g)
    ac(8, 20, [(8, 160), (16, 700), (19.8, 2600), (20, 2600)]); ac(20, 36, [(20, 520), (28, 1100), (35, 1800), (36, 700)], .85); ac(36, 40, [(36, 170), (38, 420), (39.7, 3200), (40, 3200)], .65); ac(52, 64, [(52, 200), (60, 500), (64, 3400)], .8); ac(72, 88, [(72, 700), (80, 1900), (84, 1200), (88, 160)], .9)
    # Rave-Stabs und Hoover-Hauptmelodie
    ST = [(0, "am"), (.75, "am"), (1.5, "am"), (2.75, "am"), (3.5, "g")]; CH = {"am": ("a3", "c4", "e4", "a4"), "f": ("f3", "a3", "c4", "f4"), "g": ("g3", "b3", "d4", "g4"), "em": ("e3", "g3", "b3", "e4")}
    for bar in list(range(24, 36)) + list(range(64, 72)):
        c = ("am", "am", "f", "g")[(bar // 2) % 4]
        for q, k in ST: 
            for m in CH[c if k == "am" else ("g" if c == "am" else c)]: P("stab", supersaw(n(m), .10, .002, .12, .2, .06, 1500, .8, 2.6, .18, 5, seed=3, tau=.08), bar * 4 + q, .7)
    H = "a4:1 c5:.5 b4:.5 a4:1 e5:1 | d5:.75 c5:.75 b4:.5 c5:1 a4:1 | f4:1 a4:.5 c5:.5 f5:1 e5:1 | d5:1 b4:1 g4:1 b4:1 | a4:1 c5:.5 b4:.5 a4:1 e5:1 | g5:.75 e5:.75 d5:.5 e5:1 c5:1 | f5:1 e5:.5 d5:.5 c5:1 a4:1 | b4:1.5 d5:.5 g#4:1 b4:1"
    def hoover(bar, s, g=1., o=0, cut=5200):
        x = [(t, d * .92, m + o) for t, d, m in seq(s)]; y = lead(x, b, 32, cut, .055, .002, 2.4, "saw", .006, .06, .22); P("hoover", y, bar * 4, g)
    hoover(40, H); hoover(48, "a4:1 c5:.5 b4:.5 a4:1 e5:1 | d5:.75 c5:.75 b4:.5 c5:1 a4:1 | f4:1 a4:.5 c5:.5 f5:1 e5:1 | d5:1 b4:1 g#4:2"); hoover(72, H); hoover(72, H, .4, 12, 7500)
    for t, d, m in seq("a4:3 c5:1 | b4:2 g4:2 | a4:3 f4:1 | g4:4 | a4:3 e5:1 | d5:2 b4:2 | c5:3 a4:1 | b4:2 g#4:2"): 
        for i, o in enumerate((0, 7, 12)): P("bpad", supersaw(m + (o if o != 7 else -5), d * b, .06, 1, .8, .4, 2400, .1, det=.18, voices=7, seed=i), 52 * 4 + t, (.9, .45, .6)[i])
    for k, c in enumerate(("am", "am", "f", "g", "am", "g", "f", "em")):
        for i, m in enumerate(CH[c]): P("bpad", supersaw(n(m) - 12 * (i == 0), 4 * b - .05, .1, 1, .85, .3, 1500, .1, det=.18, voices=5, seed=i + 5), (52 + k) * 4, .7)
        for e in range(16): P("arp", pluck(n(CH[c][(0, 2, 3, 1)[e % 4]]) + 12, .09, 1200 + 180 * e, .08, 1.3, "sq", sub=0), (52 + k) * 4 + e * .25, .6, .5 * np.sin(e))
    # Oben: Hats, Clap, Percussion, Fills
    for bar in range(4, 88):
        if bar in drop or bar < 16 or bar >= 84:
            for q in range(4): P("hats", hat(1, 1.02), bar * 4 + q + .5, .75, .12)
            for e in range(16): P("hats", hat(0, 1.1, e % 3), bar * 4 + e * .25, (.18, .30, .10, .34)[e % 4], -.3)
            if bar >= 8: [P("clap", clap(.35, .10), bar * 4 + q, .8) for q in (1, 3)]
            if bar in drop: [P("perc", rim(), bar * 4 + q, g, .5) for q, g in ((.75, .6), (1.25, .4), (2.75, .6), (3.25, .5))]; [P("perc", tom(f, .25), bar * 4 + q, .4, -.4) for q, f in ((1.75, 210), (3.5, 170), (3.75, 150))]
            if bar in range(64, 84): [P("ride", ride(), bar * 4 + q + .5, .7, .3) for q in range(4)]
    for s_, L in ((18, 2), (62, 2)): 
        for i in range(L * 16):
            if i < 16 and i % 2: continue
            P("clap", snare(210 + i * 3, .9, .06, .18, .9), s_ * 4 + i * .25, .2 + .022 * i)
    for bar in (20, 28, 40, 64, 72, 80): P("fx", crash(3., bar % 3), bar * 4, .9)
    for bar in (20, 36, 52, 64): P("fx", boom(), bar * 4, 1.)
    P("fx", riser(4 * 4 * b, 300, 10000), 16 * 4, 1.); P("fx", riser(2 * 4 * b, 400, 9000, 2), 38 * 4, .8); P("fx", riser(6 * 4 * b, 200, 11000, 1), 58 * 4, 1.); P("fx", uplift(4 * 4 * b, 45, 81), 16 * 4, .35); P("fx", uplift(4 * 4 * b, 45, 81), 60 * 4, .45)
    for q in range(16): P("fx", crash(.6, 2)[:int(.12 * SR)] * .3, 36 * 4 + q * .5, .5 * (1 - q / 18))
    F = {k: M.fold(v) for k, v in M.bus.items()}; du = M.duck(.85, .13, hold=.05); d2 = M.duck(.55, .12); fk = M.curve([(0, 260), (3, 500), (7.9, 2600), (8, 14000), (84, 14000), (85, 2500), (88, 260)]); K_ = np.stack([svf(np.tile(F["kick"][:, c], 2), np.tile(fk, 2), .75, "lp")[M.L:] for c in (0, 1)], 1)
    ac_ = F["acid"] * d2; ac_ = eqc(ac_, ("hp", 150)); hv = F["hoover"]; hv = chorus(hv, .004, .8) * d2; hv = hv + .25 * echo(hv, .75 * b, .35) + .18 * hall(hv, 1.6); stb = F["stab"] * (.4 + .6 * du); stb = stb + .3 * echo(stb, .75 * b, .4) + .25 * hall(stb, 1.8); bp = chorus(F["bpad"], .003, .5); bp = bp + .5 * hall(bp, 3.); arp = F["arp"] + .5 * echo(F["arp"], .75 * b, .45) + .3 * hall(F["arp"], 2.4)
    return master(M, {"kick": (K_, -17.8), "bass": (F["bass"] * M.duck(.9, .07, hold=.045), -20.), "acid": (ac_ + .16 * echo(ac_, .75 * b, .35) + .10 * hall(ac_, 1.4), -19.5), "hoover": (hv, -18.), "stab": (stb, -21.), "bpad": (bp, -19.5), "arp": (arp, -23.5), "hats": (F["hats"], -26.), "clap": (F["clap"] + .10 * hall(F["clap"], 1., 6500), -22.), "perc": (F["perc"] + .15 * hall(F["perc"], .9), -29.), "ride": (F["ride"], -32.), "fx": (F["fx"] + .35 * hall(F["fx"], 2.5), -23.5)}, bands=((330, -2., .8), (2600, 3., .7), ("hs", 7000, 3.5)), wid=1.3)

# ================================================================================================ 4) WERKSTATT
def werkstatt():
    """c-Moll/Es-Dur, 78 BPM, 44 Takte = 135 s, Swing. Intro 4 - A 8 - A' 8 - B 8 - Pause 4 - A 8 - Ausklang 4"""
    M = Mix(78, 44); b = M.b; P = M.put; r = rg("lofi"); sw = .085
    def hu(x): e = round(x * 4); return x + (sw if e % 2 else 0) + r.normal(0, .006)
    A = [("c2", "eb3 g3 bb3 d4"), ("f2", "eb3 a3 c4 g4"), ("bb1", "d3 a3 c4 f4"), ("eb2", "d3 g3 bb3 f4")]; A2 = [("ab1", "c3 g3 bb3 eb4"), ("g1", "b2 f3 ab3 eb4"), ("c2", "eb3 g3 bb3 d4"), ("c2", "e3 bb3 d4 a4")]
    B = [("f1", "ab2 eb3 g3 c4"), ("bb1", "ab2 d3 g3 c4"), ("eb2", "g2 d3 f3 bb3"), ("ab1", "g2 c3 eb3 bb3"), ("d2", "ab2 c3 f3 c4"), ("g1", "b2 f3 ab3 eb4"), ("c2", "bb2 eb3 g3 d4"), ("c2", "bb2 eb3 a3 d4")]
    nm = lambda s: n(s.replace("eb", "d#").replace("bb", "a#").replace("ab", "g#")); form = A + A + A2 + A + A2 + B + A2[:4] + A + A2 + A       # 44 Takte
    form = (A + A + A2 + A + A2 + B + A2 + A + A2 + A)[:44]
    quiet = set(range(0, 4)) | set(range(28, 32)) | set(range(40, 44))
    for bar, (ro, vs) in enumerate(form):
        v = [nm(x) for x in vs.split()]; pat = ((0, 1.4, .72), (1.5, .5, .42), (2.5, 1.3, .6)) if bar % 2 == 0 else ((0, 1.9, .7), (2.25, .4, .4), (3., .9, .52))
        if bar in quiet: pat = ((0, 3.6, .66),)
        for q, d, g in pat:
            for i, m in enumerate(v): P("ep", ep(m, d * b, g * (1 - .06 * i), i), bar * 4 + hu(q) + .012 * i)
        if bar not in range(0, 4) and bar not in range(28, 32):
            R_ = nm(ro); nx = nm(form[(bar + 1) % 44][0]); wk = ((0, 1.3, R_), (1.5, .4, R_ + 12), (2.5, .9, R_ + 7 if ro not in ("g1", "d2") else R_ + (7 if ro == "g1" else 6)), (3.5, .45, nx + (1 if nx < R_ else -1)))
            for q, d, m in wk: P("bass", ubass(m if m >= 29 else m + 12, d * b, .85), bar * 4 + hu(q))
    # Trommeln: Boom Bap, staubig
    kk = kick(52, 140, .03, .13, .36, .12, 1.6); sn = drive(snare(178, .65, .10, .3, .5, 3) + .6 * clap(.3, .08)[:int(.3 * SR)], 1.2)
    for bar in range(44):
        if bar in range(0, 4) or bar in range(28, 32): 
            if bar >= 2 or bar > 27: [P("hats", hat(0, .85, 1), bar * 4 + hu(q), .3, .2) for q in (0, 1, 2, 3)]
            continue
        for q, g in ((0, 1.), (.75, .45), (2.5, .9)) if bar % 2 == 0 else ((0, 1.), (1.75, .5), (2.5, .85), (3.75, .4)): P("kick", kk, bar * 4 + hu(q), g); M.kicks.append(bar * 4 + q)
        for q in (1, 3): P("snare", sn, bar * 4 + q + .022, .95)
        if bar % 4 == 3: [P("snare", sn, bar * 4 + hu(q), g) for q, g in ((2.75, .22), (3.5, .35))]
        for e in range(8): P("hats", hat(0, .85, e % 3), bar * 4 + hu(e * .5) , (.55, .34)[e % 2] * r.uniform(.8, 1.1), .22)
        if bar % 2: P("hats", hat(0, .85, 2), bar * 4 + hu(1.25), .25, .22); P("hats", hat(1, .8), bar * 4 + hu(3.5), .28, .22)
        P("perc", rim(), bar * 4 + hu(3.25), .3, -.4) if bar % 4 == 1 else None
    # Werkstattgeraeusch als Percussion: Ratsche auf der Zwei-und
    def ratsch(k):
        y = np.zeros(int(.30 * SR)); 
        for i in range(k): h = np.exp(-tt(.03) / .006) * (np.sin(2 * np.pi * 2350 * tt(.03)) + .8 * np.sin(2 * np.pi * 3600 * tt(.03)) + .4 * np.sin(2 * np.pi * 5200 * tt(.03))); j = int(i * .021 * SR); y[j:j + len(h)] += h * (.6 + .4 * i / k)
        return y
    for bar in range(8, 40, 4):
        if bar not in range(28, 32): P("perc", ratsch(9), bar * 4 + 7.5, .30, .5); P("perc", ratsch(5), bar * 4 + 12.5, .22, -.5)
    # Gitarre: kleine Melodie, die atmet
    G1 = "g4:.75 bb4:.25 c5:1.5 .:.5 bb4:1 | a4:.5 g4:.5 f4:.5 eb4:1.5 .:1 | d4:.5 f4:.5 a4:.5 c5:1.5 bb4:1 | g4:2.5 .:1.5"; G2 = "eb5:1 d5:.5 c5:.5 bb4:1 g4:1 | ab4:.5 b4:.5 d5:.5 f5:1.5 eb5:1 | d5:.5 c5:.5 bb4:.5 g4:1.5 .:1 | e4:.5 g4:.5 bb4:.5 d5:2.5"
    G3 = "c5:1.5 bb4:.5 ab4:1 g4:1 | f4:1 d5:1.5 c5:.5 bb4:1 | bb4:1.5 g4:.5 f4:1 d4:1 | eb4:1 g4:1 bb4:1 eb5:1 | d5:1.5 c5:.5 ab4:1 f4:1 | eb5:1 d5:1 b4:1 ab4:1 | g4:1.5 bb4:.5 d5:2 | c5:3 .:1"
    fx_ = lambda s: s.replace("eb", "d#").replace("bb", "a#").replace("ab", "g#")
    for bar, s in ((4, G1), (8, G2), (12, G1), (16, G2), (20, G3), (32, G1), (36, G2)):
        for t, d, m in seq(fx_(s)): P("git", guitar(m, d * b * 1.1, int(t * 7), .35), bar * 4 + hu(t) + .01, .8 + .2 * r.random(), -.18); P("git", guitar(m - 12, d * b, 3, .2), bar * 4 + hu(t) + .02, .22, .2)
    for t, d, m in seq(fx_("d5:3 c5:1 | bb4:4 | c5:2 a4:2 | g4:4")): P("git", guitar(m, d * b * 1.4, 1, .3), t, .5, -.2); P("git", guitar(m, d * b * 1.4, 1, .3), 28 * 4 + t, .7, -.2)
    kn = r.standard_normal(M.L); pops = np.where(np.abs(kn) > 3.95, kn * r.random(M.L), 0); hiss = r.standard_normal((M.L, 2)) * .012; vin = eqc(np.stack([pops, np.roll(pops, 25)], 1) + hiss, ("hp", 500), ("lp", 6500)); F = {k: M.fold(v) for k, v in M.bus.items()}
    def tape(x):                                                        # Bandlauf: leichte Gleichlaufschwankung, nahtlos
        t = np.arange(M.L); u = t / M.L; w = .0011 * SR * np.sin(2 * np.pi * round(.55 * M.L / SR) * u) + .00022 * SR * np.sin(2 * np.pi * round(6.3 * M.L / SR) * u); return np.stack([np.interp((t + w) % M.L, t, x[:, c], period=M.L) for c in (0, 1)], 1)
    du = M.duck(.35, .18); e_ = drive(eqc(F["ep"], ("hp", 130), ("lp", 3600), (420, -2, 1)) * .8, 1.3) * du; e_ = tape(chorus(e_, .0025, .7, mix=.4)); git = tape(eqc(F["git"], ("hp", 180), ("lp", 4600))); git = git + .30 * echo(git, .75 * b, .38, hi=2800) + .30 * hall(git, 1.8, 3200)
    dr = drive(F["kick"] + F["snare"] * .8, 1.3); dr = eqc(dr, ("lp", 9000)) + .07 * hall(F["snare"], .8, 4000)
    return master(M, {"drums": (dr, -18.), "hats": (eqc(F["hats"], ("lp", 10500)), -30.5), "perc": (F["perc"] + .3 * hall(F["perc"], 1.2), -34.), "bass": (eqc(F["bass"], ("lp", 1400)), -19.5), "ep": (e_ + .2 * hall(e_, 1.8, 3000), -19.5), "git": (git, -21.5), "vinyl": (vin, -38.)}, bands=((260, -1., .8), ("hs", 6000, 1.), ("lp", 13500)), wid=.9)

SONGS = {"menue": menue, "phonk": phonk, "hardtek": hardtek, "werkstatt": werkstatt}
def one(k):
    y, rep = SONGS[k](); write_ogg(os.path.join(OUT, "musik", k + ".ogg"), y, q=5.5 if k != "werkstatt" else 5, loop=True); return k, len(y) / SR, lufs(y), float(np.abs(y).max()), rep
def build(only=None, procs=2):
    """Jedes Stueck in einem eigenen Prozess (bis 3 GB Speicher), nacheinander: so bleibt der Bedarf klein und ein Abbruch faellt auf."""
    import multiprocessing as mp
    from concurrent.futures import ProcessPoolExecutor
    for k in [k for k in SONGS if not only or k in only]:
        with ProcessPoolExecutor(1, mp_context=mp.get_context("spawn")) as p: k, L, lu, pk, rep = p.submit(one, k).result()
        print("  Musik %-10s %.1f s  %.1f LUFS  Spitze %.2f  %s" % (k, L, lu, pk, rep), flush=True)
