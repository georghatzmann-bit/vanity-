#!/usr/bin/env python3
"""Menue-Geraeusche des Spiels (ui_*.wav) aus echten Aufnahmen: Schalter, Schloss, Riegel, Klingel. Gleicher Stil wie im Launcher.
Aufnahmen und Quellen: installer/kunst/aufnahmen/ (QUELLEN.txt dort). Lautheit: das lauteste Stueck von 0,4 s nach ITU-R BS.1770, Sollwerte = wie in 0.2.1, die Klingeltoene und das Antippen etwas leiser
  python3 tools/klang_ui.py [ZIELORDNER]"""
import os, subprocess, sys, wave
import numpy as np
Z = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); ROH = Z + "/installer/kunst/aufnahmen/"; ZIEL = sys.argv[1] if len(sys.argv) > 1 else Z + "/game/assets/audio/fx"; SR = 44100
def hol(n): return np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-i", ROH + n, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout, np.float32).astype(float)
def teil(n, ab, bis, aus=.05, ein=.002): x = hol(n)[int(ab * SR):int(bis * SR)].copy(); a, b = int(ein * SR), min(len(x), int(aus * SR)); x[:a] *= np.linspace(0, 1, a); x[-b:] *= .5 + .5 * np.cos(np.pi * np.arange(b) / b); return x / np.abs(x).max()
def mix(dauer, *t):
    y = np.zeros(int(dauer * SR))
    for x, ab, g in t: i = int(ab * SR); n = min(len(x), len(y) - i); y[i:i + n] += x[:n] * g
    return y
def tiefer(x, f): return np.interp(np.arange(int(len(x) * f)) / f, np.arange(len(x)), x)       # langsamer abgespielt, wie ein Band
def lautheit(x):
    X = np.fft.rfft(np.concatenate([x, np.zeros(SR)])); f = np.fft.rfftfreq(len(x) + SR, 1 / SR); s = 1j * f; g1 = 10 ** (4 / 20); hs = (g1 * (s / 1682) ** 2 + np.sqrt(g1) * 1.414 * (s / 1682) + 1) / ((s / 1682) ** 2 + 1.414 * (s / 1682) + 1); hp = (s / 38.1) ** 2 / ((s / 38.1) ** 2 + 2 * (s / 38.1) + 1)
    y = np.fft.irfft(X * hs * hp) ** 2; n = int(.4 * SR); c = np.concatenate([[0], np.cumsum(y)]); return -.691 + 10 * np.log10((c[n:] - c[:-n]).max() / n + 1e-12)
def zart(x, g): return np.where(np.abs(x) > g * .7, np.sign(x) * (g * .7 + g * .3 * np.tanh((np.abs(x) - g * .7) / (g * .3))), x)
#            Klang                                                                                                  Lautheit, hoechste Spitze
KLAENGE = dict(
    ui_hover   = (teil("taste.wav", .012, .057, .03), -35., .30),
    ui_klick   = (teil("schalter_1.wav", .088, .24, .08), -26., .55),
    ui_zurueck = (teil("schalter_2.wav", .108, .27, .08), -26., .50),
    ui_auf     = (mix(.36, (teil("schloss_auf.ogg", .040, .16, .06), 0, .35), (teil("schloss_auf.ogg", .468, .70, .12), .085, 1.)), -24., .50),
    ui_zu      = (teil("riegel.ogg", .148, .42, .15), -25., .50),
    ui_info    = (mix(.42, (teil("schalter_3.ogg", .024, .22, .1), 0, .5), (teil("tock.ogg", .085, .30, .12), .10, 1.)), -23., .45),
    ui_erfolg  = (mix(1.25, (teil("schalter_3.ogg", .024, .20, .1), 0, .35), (teil("klingel_1.ogg", .030, 1.25, .7), .07, 1.)), -21., .50),
    ui_warnung = (mix(.62, (teil("blech.ogg", .008, .34, .2), 0, 1.), (teil("blech.ogg", .008, .34, .2), .20, .9)), -20.5, .55),
    ui_fehler  = (teil("schwalbe_antreten.ogg", 12.862, 13.22, .12), -22., .55),
    ui_level   = (mix(2.6, (teil("schloss_auf.ogg", .468, .70, .12), 0, .55), (teil("klingel_2.ogg", .070, 1.78, .9), .16, 1.), (teil("klingel_1.ogg", .030, 1.29, .8), .78, .95)), -18.5, .60))
if __name__ == "__main__":
    os.makedirs(ZIEL, exist_ok=True)
    for n, (x, soll, spitze) in KLAENGE.items():
        x = x * 10 ** ((soll - lautheit(x)) / 20); vor = np.abs(x).max(); x = zart(x, spitze) if vor <= spitze * 2 else zart(x / vor * spitze * 2, spitze); p = "%s/%s.wav" % (ZIEL, n); w = wave.open(p + ".neu", "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767 + np.random.default_rng(1).uniform(-.5, .5, len(x))).astype("<i2").tobytes()); w.close(); os.replace(p + ".neu", p); print("%-11s %.2f s  Lautheit %.1f (soll %.1f)  Spitze %.2f" % (n, len(x) / SR, lautheit(x), soll, np.abs(x).max()))
