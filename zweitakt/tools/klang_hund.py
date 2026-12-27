#!/usr/bin/env python3
"""KLAENGE FUER FABIANS HUND (scripts/life/hund.gd), aus echten Aufnahmen (freesound.org ueber den Datensatz FSD50K, alle CC0, siehe docs/QUELLEN.md).
  hund_bell_1..6    einzelnes Bellen, immer derselbe mittelgrosse Hund (164311)
  hund_winsel_1..5  Winseln (118967, 118970)
  hund_hechel       Hecheln als Schleife, rund 4 Atemzuege je Sekunde (181767)
Aufruf: python3 -I tools/klang_hund.py <Ordner mit den Rohdateien als NUMMER.wav, 44,1 kHz mono> <Zielordner>   schreibt neue Dateien und benennt sie dann um"""
import sys, os, subprocess
import numpy as np, scipy.io.wavfile as wav
from scipy.signal import butter, sosfiltfilt, stft, istft
SR = 44100; ROH, ZIEL = sys.argv[1], sys.argv[2]
def lies(nr): r, x = wav.read(os.path.join(ROH, "%d.wav" % nr)); assert r == SR; return x.astype(float) / 32768.
def f(x, a, art, o=2): return sosfiltfilt(butter(o, a, art, fs=SR, output="sos"), x)
def ruhe(x, still, tief=.12):
    """Grundrauschen senken: Pegel je Frequenz aus der stillen Stelle, weich abgezogen"""
    _, _, G = stft(x[int(still[0] * SR):int(still[1] * SR)], SR, nperseg=1024); g = np.sqrt((np.abs(G) ** 2).mean(1))[:, None]
    _, _, X = stft(x, SR, nperseg=1024); m = np.clip(1 - (1.8 * g / np.maximum(np.abs(X), 1e-9)) ** 1.5, tief, 1); m = (m + np.roll(m, 1, 1) + np.roll(m, -1, 1)) / 3; return istft(X * m, SR, nperseg=1024)[1][:len(x)]
def ab(x, t0, t1, ein=.006, aus=.06):
    y = x[int(t0 * SR):int(t1 * SR)].copy(); e, a = int(ein * SR), int(aus * SR); y[:e] *= np.linspace(0, 1, e); y[-a:] *= .5 + .5 * np.cos(np.linspace(0, np.pi, a)); return y
def raus(n, x, p, schleife=False):
    x = x / np.abs(x).max() * p; z = os.path.join(ZIEL, n + ".ogg"); wav.write(z + ".wav", SR, np.round(x * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", z + ".wav", "-c:a", "libvorbis", "-q:a", "5", "-f", "ogg", z + ".neu"], check=True); os.remove(z + ".wav"); os.replace(z + ".neu", z); print(n, "%.2f s" % (len(x) / SR), "Mittel %.1f dB" % (20 * np.log10(np.sqrt((x ** 2).mean()))))
def huelle(x, h=256): n = len(x) // h * h; return np.abs(x[:n]).reshape(-1, h).max(1)
# Bellen: jedes Bellen einzeln, Beginn und Ende aus der Lautstaerke
x = f(ruhe(lies(164311), (.0, .5)), 90, "high"); e = huelle(x); e = np.convolve(e, np.ones(9) / 9, "same"); s = e > .06; i = 0; B = []
while i < len(s):
    if s[i]:
        j = i
        while j < len(s) and s[max(0, j - 12):j + 12].any(): j += 1
        if (j - i) * 256 / SR > .1: B.append((i * 256 / SR - .03, j * 256 / SR + .10, e[i:j].max()))
        i = j
    i += 1
B = sorted(sorted(B, key=lambda b: -b[2])[:6]); print("Bellen bei", ["%.2f" % b[0] for b in B])
for n, b in enumerate(B): raus("hund_bell_%d" % (n + 1), ab(x, max(b[0], 0), b[1], .004, .09), .85)
a, b = (f(lies(118970), 180, "high"), f(ruhe(lies(118967), (2.7, 2.95)), 180, "high"))
for n, (q, t0, t1) in enumerate([(a, .10, 1.02), (a, 1.62, 2.30), (b, 3.72, 4.30), (b, 6.45, 7.12), (b, 7.38, 8.05)]): raus("hund_winsel_%d" % (n + 1), ab(q, t0, t1, .02, .10), .60)
# Hecheln: ruhiger Abschnitt, Anfang und Ende an gleichen Stellen des Atems, dann ueberblendet
x = f(ruhe(lies(181767), (.2, .6), .25), 160, "high"); u = int(.12 * SR); a0 = int(3.0 * SR); e = np.convolve(np.abs(x), np.ones(1200) / 1200, "same"); m = e[a0 - u:a0 + 8 * u]; m = m - m.mean(); best = max(range(int(9.5 * SR), int(11.5 * SR), 64), key=lambda k: (m * (e[k - u:k + 8 * u] - e[k - u:k + 8 * u].mean())).sum() / (e[k - u:k + 8 * u].std() + 1e-9))
y = x[a0:best].copy(); w = np.linspace(0, np.pi / 2, u); y[-u:] = y[-u:] * np.cos(w) + x[a0 - u:a0] * np.sin(w); raus("hund_hechel", np.tanh(y / np.percentile(np.abs(y), 99.7) * .9), .5)
