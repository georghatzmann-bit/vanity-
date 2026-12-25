#!/usr/bin/env python3
"""Macht aus den EXR-Bildern von buehne.py die Bilder des Launchers (installer/assets/buehne, installer/assets/garage).
python3 kunst/buehne_packen.py ORDNER [--gb=1920] [--garage_gb=1100] [--nach=ORDNER]
Je Szene vier Lichtbilder (Wurzel aus dem Licht, sanft abgeflacht: der Shader rechnet sie zurueck und mischt sie live) und ein kleines Tiefenbild (hell = nah). Garage: Farbbild + Maske."""
import sys, os, json, subprocess, tempfile, glob
import numpy as np, cv2
HIER = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HIER); import buehne as b
OPT = dict(a[2:].split("=", 1) if "=" in a else (a[2:], "") for a in sys.argv[1:] if a.startswith("--")); VON = [a for a in sys.argv[1:] if not a.startswith("--")][0]
NACH = OPT.get("nach", os.path.join(HIER, "../assets")); GB = int(OPT.get("gb", 1920)); JX = os.environ.get("CJPEGLI", "cjpegli")
GUETE = dict(grund=80, streif=84, strich=78, lampe=74)
def jpg(bild, ziel, guete, grau=False):
    os.makedirs(os.path.dirname(ziel), exist_ok=True); x = np.clip(bild * 255 + .5, 0, 255).astype(np.uint8)
    with tempfile.TemporaryDirectory() as t:
        cv2.imwrite(t + "/a.png", x if grau else x[..., ::-1]); subprocess.run([JX, t + "/a.png", ziel, "-q", str(guete), "--chroma_subsampling=" + ("444" if grau else "420"), "-p", "0"], check=True, capture_output=True)
    return os.path.getsize(ziel)
def tiefe(z, breit=512):
    z = z if z.ndim == 2 else z[..., 0]; z = np.where((z > 60) | (z <= 0), 60, z); i = 1 / z; nah = np.percentile(i, 99.6); fern = np.percentile(i, 1); d = np.clip((i - fern) / (nah - fern), 0, 1).astype(np.float32); h = round(breit * z.shape[0] / z.shape[1])
    k = max(3, z.shape[1] // 220 | 1); d = cv2.dilate(d, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))); d = cv2.resize(d, (breit, h), interpolation=cv2.INTER_AREA); return cv2.GaussianBlur(d, (0, 0), 2.2)
# Am Tank der S51 spiegelt sich die Leuchte im unebenen Blech genau auf dem Schriftzug, das sieht nach Bildfehler aus. Ort im Bild (x0, y0, x1, y1), Grenze in Licht
GLANZ_WEG = dict(s51=(.594, .230, .694, .335, .95))
def glanz_weg(n, g):
    if n not in GLANZ_WEG: return
    s = g[1]; H, W = s.shape[:2]; x0, y0, x1, y1, grenze = GLANZ_WEG[n]; a, b_, c, d = int(x0 * W), int(y0 * H), int(x1 * W), int(y1 * H); S = s[b_:d, a:c]; G = g[0][b_:d, a:c]
    hell = cv2.dilate((S.min(axis=2) > grenze).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0; ok = ~hell
    # Was Lack und Schrift ohne die Spiegelung zurueckwerfen, folgt aus den Stellen daneben. Im Grundlicht ist die Schrift grau, der Lack rot
    f = np.clip((G.min(axis=2) / np.maximum(G.max(axis=2), 1e-4) - .3) / .35, 0, 1); grau = G.mean(axis=2); helle = (f > .95) & (grau > np.percentile(grau[f > .95], 45)); lack = np.median(S[ok & (f < .05)], axis=0); wort = np.median(S[ok & helle], axis=0).mean() * np.array([1.03, 1, .95]) * np.clip(grau / np.median(grau[helle]), .05, 1.25)[..., None]
    glatt = (lack * (1 - f[..., None]) + wort * f[..., None]).astype(np.float32)
    m = cv2.GaussianBlur(hell.astype(np.float32), (0, 0), 2.)[..., None]; s[b_:d, a:c] = S * (1 - m) + np.minimum(glatt, S) * m
# Die E Ride ist fast schwarz und geht vor dem dunklen Hintergrund der Garage sonst unter
HELLER = dict(eride=1.4)
def packen():
    szenen = {}; summe = 0
    for j in sorted(glob.glob(VON + "/*.json")):
        n = os.path.basename(j)[:-5]; p = json.load(open(j)); g = [b.lesen("%s/%s_%s" % (VON, n, q)) for q in b.GRUPPEN]; glanz_weg(n, g); h = round(GB * g[0].shape[0] / g[0].shape[1]); s = 0
        for q, x in zip(b.GRUPPEN, g): s += jpg(cv2.resize(b.ton(x), (GB, h), interpolation=cv2.INTER_AREA), "%s/buehne/%s_%s.jpg" % (NACH, n, q), GUETE[q])
        s += jpg(tiefe(b.lesen("%s/%s_tiefe" % (VON, n))), "%s/buehne/%s_tiefe.jpg" % (NACH, n), 88, True); szenen[n] = {k: [round(v[0], 4), round(v[1], 4)] for k, v in p.items() if k in ("lampe", "auspuff")}; summe += s; print("%-9s %4d KB" % (n, s // 1024))
    if szenen: json.dump(szenen, open(NACH + "/buehne/szenen.json", "w"), separators=(",", ":"))
    gg = int(OPT.get("garage_gb", 1100))
    for e in sorted(glob.glob(VON + "/garage_*.exr")):
        n = os.path.basename(e)[7:-4]; x = b.lesen(e[:-4], True); h = round(gg * x.shape[0] / x.shape[1]); a = np.clip(x[..., 3], 0, 1); c = x[..., :3] / np.maximum(a, .02)[..., None] * HELLER.get(n, 1.)
        # Farbe ueber den Rand hinaus ziehen, sonst saeumt das JPEG schwarz
        m = (a > .5).astype(np.float32); f = c * m[..., None]; w = m.copy(); voll = f.copy(); gew = w.copy()
        for r in (3, 9, 27): ff = cv2.GaussianBlur(f, (0, 0), r); ww = cv2.GaussianBlur(w, (0, 0), r); fuell = ff / np.maximum(ww, 1e-4)[..., None]; voll = np.where((gew > .01)[..., None], voll, np.where((ww > .01)[..., None], fuell, voll)); gew = np.maximum(gew, (ww > .01).astype(np.float32))
        s = jpg(cv2.resize(b.ton(np.where((a > .5)[..., None], c, voll)), (gg, h), interpolation=cv2.INTER_AREA), "%s/garage/%s.jpg" % (NACH, n), 75) + jpg(cv2.resize(a, (gg, h), interpolation=cv2.INTER_AREA), "%s/garage/%s_maske.jpg" % (NACH, n), 70, True); summe += s; print("garage %-9s %4d KB" % (n, s // 1024))
    print("zusammen %d KB" % (summe // 1024))
if __name__ == "__main__": packen()
