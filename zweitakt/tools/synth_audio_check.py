"""Objektive Pruefung aller Klaenge und Demo-Mitschnitt.
check(): Grundton jeder Motorschleife = Drehzahl/60, Naht ohne Sprung, Pegel, Martinshorn 440/585 Hz, Musik (Laenge, Pegel, Naht).
demo():  20 s "Beschleunigen durch 4 Gaenge": der echte Spielmotor (engine.gd + engine_audio.gd + Busse) wird in Godot aufgenommen."""
import json, subprocess
from scipy import ndimage
from synth_audio_dsp import *
from synth_audio_echt import RPM, SPR, REF, TEIL, SATZ                            # ab 0.2.2 echte Aufnahmen
def laengen():
    """Umdrehungen je Schleife aus engine_table.gd (LAEN)"""
    import re; t = open(os.path.join(ROOT, "game/scripts/audio/engine_table.gd")).read(); return {m[1]: json.loads(m[2]) for m in re.finditer(r'\t"((?:auspuff|motor|zusatz)_\w+)": (\[[0-9, ]+\])', t)}
TMP = os.environ.get("ZT_AUDIO_OUT", os.path.join(os.environ.get("TMPDIR", "/tmp"), "zt_audio"))

def naht(x):
    """Sprung an der Naht in % des Spitzenwerts: Abweichung des 1. Werts von der Fortsetzung (kubisch) minus der groessten Abweichung, die im Signal selbst vorkommt (Zuendstoesse sind steil, aber kein Fehler)"""
    y = np.concatenate([x[-4:], x[:4]]); e = lambda a: np.abs(a[..., 1] * -1 + a[..., 2] * 4 - a[..., 3] * 6 + a[..., 4] * 4 - a[..., 5])                      # 4. Differenz: Knick/Sprung
    s = np.lib.stride_tricks.sliding_window_view(x, 6); here = max(e(y[i:i + 6]) for i in range(3)); usual = e(s).max(); return max(0., here - usual) / np.abs(x).max() * 100 / 6
def grund(x, spr, rev, _rpm):
    """Grundton gemessen/erwartet: Kammsuche - fuer welche Grundfrequenz (0,6 bis 1,7 x n/60) ragen die Obertoene am hoechsten aus dem Rauschen? Dazu der Energieanteil der Harmonischen von n/60."""
    P = np.abs(np.fft.rfft(x)) ** 2; H = P[rev::rev].sum() / P[1:].sum(); lg = np.log(P + P.max() * 1e-12); w = max(9, int(rev * .6) | 1); lg = lg - ndimage.median_filter(lg, w); m = min(40, int(len(P) / rev / 1.75)); c = np.arange(.6 * rev, 1.7 * rev, .02); h = np.arange(1, m + 1); S = lg[np.round(c[:, None] * h).astype(int)].mean(1); return c[S >= S.max() - 1e-9].mean() / rev, H
def ogg(p): r = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-ac", "2", "-f", "f32le", "-ar", "44100", "-"], capture_output=True).stdout; return np.frombuffer(r, np.float32).reshape(-1, 2).astype(float)

def check():
    bad = 0; D = os.path.join(OUT, "motor"); allv = []
    LAEN = laengen(); ALLE = [n.split("_") for n in SATZ] + [["jet", a] for a in ("renn", "sport", "stock")]
    for cc in sorted({n[0] for n in ALLE}):
        for kind in [n[1] for n in ALLE if n[0] == cc]:
            p = os.path.join(D, "auspuff_%s_%s.wav" % (cc, kind))
            if not os.path.exists(p): print("FEHLT", p); bad += 1; continue
            x, _ = read_wav(p); o = 0; W = []; REV = LAEN["auspuff_%s_%s" % (cc, kind)]
            for j, i in enumerate(list(range(11)) * 2 + TEIL):
                L = SPR[i] * REV[j]; y = x[o:o + L]; o += L; f, h = grund(y, SPR[i], REV[j], RPM[i]); fs = SPR[i] * RPM[i] / 60; W.append((abs(f - 1) * 100, naht(y), lufs(y, fs), h, np.abs(y).max()))
            W = np.array(W); ok = o == len(x) and np.median(W[:, 0]) < 1.5 and W[:, 1].max() < 1. and W[:, 4].max() < .999; bad += not ok; allv.append(W)
            print("%-4s Auspuff %-3s %-9s Grundton-Abweichung Mitte %.2f %%  Naht max %.2f %%  Pegel %.1f..%.1f LUFS  Spitze %.2f  Anteil der Harmonischen von n/60: %.0f..%.0f %%" % ("ok" if ok else "SCHLECHT", cc, kind, np.median(W[:, 0]), W[:, 1].max(), W[:, 2].min(), W[:, 2].max(), W[:, 4].max(), W[:, 3].min() * 100, W[:, 3].max() * 100), "" if ok else [(j, round(float(v), 1)) for j, v in enumerate(W[:, 0]) if v > 1.5])
        if cc == "jet": continue                                                             # nimmt das Triebwerk motor_80
        x, _ = read_wav(os.path.join(D, "motor_%s.wav" % cc)); o = 0; n_ = []                       # Triebwerk
        for j, i in enumerate(list(range(11)) * 2): L = SPR[i] * LAEN["motor_" + cc][j]; n_.append(naht(x[o:o + L])); o += L
        ok = max(n_) < 1 and o == len(x); bad += not ok; print("%-4s Triebwerk %-3s Naht max %.2f %%" % ("ok" if ok else "SCHLECHT", cc, max(n_)), "" if ok else [round(float(v), 2) for v in n_])
    # seit 0.2.2 ein echtes Martinshorn: die Toene schwanken im Freien um einige Hz, darum 10 statt 6 Hz
    F = os.path.join(OUT, "fx"); x, fs = read_wav(os.path.join(F, "sirene.wav")) if os.path.exists(os.path.join(F, "sirene.wav")) else (None, 0)
    if x is not None:
        x = x if x.ndim == 1 else x.mean(1); got = []
        for a in np.arange(.1, len(x) / fs - .4, .2): s = x[int(a * fs):int((a + .3) * fs)]; X = np.abs(np.fft.rfft(s * np.hanning(len(s)), 1 << 17)); f = np.fft.rfftfreq(1 << 17, 1 / fs); m = (f > 380) & (f < 680); got.append(f[m][X[m].argmax()])
        t = sorted({min((440, 585), key=lambda q: abs(q - g)) for g in got}); dv = max(min(abs(g - 440), abs(g - 585)) for g in got); ok = t == [440, 585] and dv < 10; bad += not ok; print("%-4s Martinshorn a1/d2: Toene %s Hz, Abweichung max %.1f Hz" % ("ok" if ok else "SCHLECHT", t, dv))
    for d in ("fx", "umgebung"):
        w = []; c = 0
        for q in sorted(os.listdir(os.path.join(OUT, d))):
            if not q.endswith((".wav", ".ogg")): continue
            y = read_wav(os.path.join(OUT, d, q))[0] if q.endswith(".wav") else ogg(os.path.join(OUT, d, q)); c += 1; f_ = os.path.join(OUT, d, q); lp_ = b"smpl" in open(f_, "rb").read() if q.endswith(".wav") else "loop=true" in open(f_ + ".import").read()      # Schleife oder nicht steht in der Datei
            if np.abs(y).max() > .999 or np.abs(y).max() < .02 or not np.isfinite(y).all(): w.append(q + " Spitze %.3f" % np.abs(y).max())
            if lp_: v = max(naht(y[:, k]) for k in range(y.shape[1])) if y.ndim == 2 else naht(y); (v > 1.) and w.append(q + " Naht %.1f" % v)
            elif np.abs(y[-20:]).max() > .02: w.append(q + " endet hart")
        bad += len(w); print("%-4s %s: %d Klaenge %s" % ("SCHLECHT" if w else "ok", d, c, w))
    for q in sorted(os.listdir(os.path.join(OUT, "musik"))):
        if q.endswith(".ogg"): y = ogg(os.path.join(OUT, "musik", q)); L = len(y) / SR; lu = lufs(y); e = np.abs(y[-200:]).max(); ok = 60 <= L <= 240 and abs(lu + 14) < 1. and e < .02 and np.abs(y).max() <= .9; bad += not ok; print("%-4s Musik %-16s %.1f s  %.1f LUFS  Spitze %.2f  Ende %.3f" % ("ok" if ok else "SCHLECHT", q, L, lu, np.abs(y).max(), e))    # keine Schleifen mehr: am Ende kommt das naechste Stueck
    print("Fehler:", bad); return 1 if bad else 0

def aufnahme(name, *args, png=True, fmax=12000, skript=os.path.join(ROOT, "tools", "synth_audio_test.gd")):
    """Spielton in Godot aufnehmen -> <TMP>/<name>.wav + Spektrogramm. Rueckgabe (x, fs, Protokoll)"""
    os.makedirs(TMP, exist_ok=True); raw = os.path.join(TMP, name + ".f32"); r = subprocess.run(["godot", "--headless", "--path", os.path.join(ROOT, "game"), "--audio-driver", "Dummy", "--script", skript, "--", "--out=" + raw, *args], capture_output=True, text=True, timeout=200); print("\n".join(l for l in (r.stdout + r.stderr).splitlines() if l.strip() and "Godot Engine" not in l)[-3000:])
    x = np.fromfile(raw, np.float32).reshape(-1, 2).astype(float); J = json.load(open(raw + ".json")); fs = int(J["rate"]); os.remove(raw); os.remove(raw + ".json"); y = x if fs == SR else signal.resample_poly(x, SR, fs); write_wav(os.path.join(TMP, name + ".wav"), y, SR); os.remove(os.path.join(TMP, name + ".wav.import"))
    if png: spec_png(os.path.join(TMP, name + ".png"), x.mean(1), fs, fmax, 520, 1500, 4096, 75, name, False)
    P = J["log"]; print("  t/s  n/min  Gang Last km/h | LUFS kurz"); w = len(y) / max(P[-1][0], .1)
    for a in range(0, int(P[-1][0])): q = min(P, key=lambda r: abs(r[0] - a - .5)); seg = y[int(a * w):int((a + 1) * w)]; print("  %2d  %6.0f  %d   %.2f  %3.0f  | %.1f" % (a, q[2], q[3], q[4], q[5] * 3.6, lufs(seg)))
    print("%s: %.1f s, %.1f LUFS, Spitze %.2f" % (name, len(x) / fs, lufs(y), np.abs(x).max())); return x, fs, J["log"]
def kurz(x, fs=SR, sek=3.0):
    """groesste Kurzzeit-Lautheit (gleitend 3 s, EBU R128) und die groesste Spitze, vierfach ueberabgetastet"""
    x = np.asarray(x, float); y = kweight(x, fs); c = np.vstack([np.zeros((1, y.shape[1])), np.cumsum(y * y, 0)]); w = int(sek * fs); i = np.arange(0, max(1, len(y) - w + 1), int(.1 * fs)); L = -.691 + 10 * np.log10(np.maximum(((c[np.minimum(i + w, len(y))] - c[i]) / w).sum(1), 1e-15))
    return float(L.max()), float(np.abs(signal.resample_poly(x, 4, 1)).max())
FAHRTEN = ["serie", "s50", "turbo125", "duese", "kupplung", "krank", "kette", "jagd", "flammen", "schieben", "umbau"]
def fahrt(only=None, *args, zusatz=""):
    """echtes Moped fahren lassen und messen (tools/synth_audio_fahrt.gd). Grenze: Kurzzeit nie ueber -9 LUFS, Spitze unter 1,0"""
    bad = 0; T = []
    for n in only or FAHRTEN:
        x, fs, _ = aufnahme("fahrt_" + n + zusatz, "--fall=" + n, *args, skript=os.path.join(ROOT, "tools", "synth_audio_fahrt.gd")); k, p = kurz(x, fs); gut = k <= -9.0 and p < 1.0; bad += not gut; T.append("%-5s %-10s gesamt %6.1f LUFS  kurz max %6.1f LUFS  Spitze %.2f" % ("ok" if gut else "LAUT", n + zusatz, lufs(x, fs), k, p))
    print("\n".join(T)); return bad
def demo(): aufnahme("demo_4_gaenge", "--dur=20", "--teile=zyl_70,aus_reso,zue_vape,kw_verst,ver_21,luf_sport,kup_4,get_4k,kol_einring"); print("->", os.path.join(TMP, "demo_4_gaenge.wav"))
