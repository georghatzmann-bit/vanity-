"""Motorsatz ohne Spiel anhoeren und messen: gleiche Mischregeln wie engine_audio.gd (_mix), nur nachgerechnet.
  probe(ordner, satz, motor, verlauf) -> Ton 44,1 kHz; verlauf: [(s, Drehzahl, Last)], dazwischen gerade Linien
Aufruf: python3 synth_audio_probe.py <ordner> <satz> <motorsatz> <ziel.wav>   (Ordner ohne laengen.json = alte Aufteilung)"""
import json, sys
from synth_audio_dsp import *
ALT = dict(SPR=[2560, 1280, 1280, 640, 640, 320, 320, 320, 320, 160, 160], REV=[39, 52, 65, 78, 104, 130, 156, 182, 221, 247, 286])
RPM = np.array([1000, 1500, 2300, 3300, 4500, 5800, 7200, 8600, 10200, 11800, 13500.]); NEU = [1920, 1280, 840, 584, 428, 332, 268, 224, 188, 164, 144]; TEIL = [1, 2, 3, 4, 5, 6]
def satz(ordner, n):
    x, _ = read_wav(os.path.join(ordner, n + ".wav")); idx = list(range(11)) * 2 + (TEIL if n.startswith("auspuff") else [])
    if n.startswith("zusatz"): idx = list(range(11))
    lf = os.path.join(ordner, "laengen.json"); L = json.load(open(lf)).get(n) if os.path.exists(lf) else None; S = NEU if L else ALT["SPR"]; out = []; o = 0
    for k, i in enumerate(idx): rev = L[k] if L else ALT["REV"][i]; out.append((x[o:o + rev * S[i]], S[i], rev, i)); o += rev * S[i]
    assert o == len(x), (n, o, len(x)); return out
def verlauf(V, fs=SR): V = np.array(V, float); n = int(V[-1, 0] * fs); t = np.arange(n) / fs; return np.interp(t, V[:, 0], V[:, 1]), np.interp(t, V[:, 0], V[:, 2])
def probe(ordner, aus, mot, V, level, nur=None, saat=1):
    a, b = satz(ordner, "auspuff_" + aus), satz(ordner, "motor_" + mot); r, L = verlauf(V); n = len(r); rng = np.random.default_rng(saat); g = np.cumsum(rng.standard_normal(n // 441 + 2)); g = np.interp(np.arange(n) / 441, np.arange(len(g)), but(rng.standard_normal(len(g) + 200), 6, "low", 2, 100)[200:]); r = r * (1 + g / g.std() * .3 * np.interp(r, [0, 6000], [.022, .004]))
    ph = np.cumsum(r / 60) / SR; k = np.clip(np.searchsorted(RPM, r, "right") - 1, 0, 9); f = np.clip(np.log(r / RPM[k]) / np.log(RPM[k + 1] / RPM[k]), 0, 1); f = f * f * (3 - 2 * f); ss = lambda a, b, x: (lambda q: q * q * (3 - 2 * q))(np.clip((x - a) / (b - a), 0, 1))
    z = ss(.34, .86, L); s = 1 - ss(.03, .30, L); m = np.maximum(0, 1 - z - s); ref = max(level[:11]); cu = lambda l: db(np.clip((l - ref) * .45, -11.5, 0)); ex = np.zeros(n); mo = np.zeros(n)
    def lies(q): y, S, rev, _ = q; p = (ph % rev) * S; j = p.astype(int); d = p - j; Y = np.concatenate([y, y[:2]]); return Y[j] * (1 - d) + Y[j + 1] * d
    for i in range(11):
        w = np.where(k == i, (1 - f) ** .7, np.where(k + 1 == i, f ** .7, 0)); 
        if w.max() < .003: continue
        t = i in TEIL; wz = z if t else z + m * .5; ws = s if t else s + m * .5
        ex += w * (np.sqrt(wz) * cu(level[i]) * lies(a[i]) + np.sqrt(ws) * cu(level[11 + i]) * db(-4.5) * lies(a[11 + i]))
        if t: ex += w * np.sqrt(m) * cu(level[22 + i - 1]) * lies(a[22 + i - 1])
        up = np.clip(r / 9000, 0, 1.2); mo += w * (db(-12 + up * 10 + L * 2) * lies(b[i]) + db(-8 + up * 7) * np.maximum(.05, L) * lies(b[11 + i]))
    return ex if nur == "ex" else mo if nur == "mo" else ex + mo * db(-4)
STAND_BIS_GAS = [(0, 1300, .12), (2.5, 1300, .12), (2.7, 3000, .7), (3.2, 3400, .5), (6, 7000, 1), (6.05, 7000, 0), (6.3, 4600, 0), (6.35, 4600, 1), (9.3, 7200, 1), (9.35, 7200, 0), (9.6, 5300, 0), (9.65, 5300, 1), (13, 7400, 1), (15, 7450, 1), (15.1, 7400, 0), (18, 3300, 0), (19, 3000, .3), (20, 1400, .1)]
def hoch(q): return [(t, 1300 + (r - 1300) * q if r > 1300 else r, l) for t, r, l in STAND_BIS_GAS]
def level(aus):
    import re; t = open(os.path.join(ROOT, "game/scripts/audio/engine_table.gd")).read(); m = re.search(r'"%s": \[([^\]]*)\]' % aus, t); return [float(v) for v in m[1].split(",")] if m else [0.] * 28
if __name__ == "__main__":
    o, aus, mot, ziel = sys.argv[1:5]; q = float(sys.argv[5]) if len(sys.argv) > 5 else 1.; y = probe(o, aus, mot, hoch(q), level(aus)); y = y * db(-16 - lufs(y)); y = np.tanh(y); write_wav(ziel, y); os.remove(ziel + ".import"); spec_png(ziel[:-4] + ".png", y, SR, fmax=6000, h=420, w=1400, nfft=2048, title=aus + " " + o[-12:])
