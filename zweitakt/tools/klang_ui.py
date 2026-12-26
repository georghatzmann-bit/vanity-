#!/usr/bin/env python3
"""Menue-Geraeusche des Spiels (ui_*.wav) aus echten Aufnahmen: Schalter, Schloss, Riegel, Klingel. Gleicher Stil wie im Launcher.
Aufnahmen und Quellen: installer/kunst/aufnahmen/ (QUELLEN.txt dort). Lautheit: das lauteste Stueck von 0,4 s nach ITU-R BS.1770.
0.2.2, zweiter Durchgang: leiser (2 bis 3 dB) und trocken, keine Klingel mehr, von jedem oft gehoerten Klang mehrere Aufnahmen (ui_klick_1, _2 ...), damit nichts gleich klingt. Weitere Aufnahmen (Kippschalter, Zuendschloss,
Druckknopf, Feuerzeug, Reissverschluss, Muenzen; freesound-Nummern, siehe docs/QUELLEN.md) liegen im Ordner TONROH
  python3 tools/klang_ui.py [ZIELORDNER]"""
import os, subprocess, sys, wave
import numpy as np
Z = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); ROH = Z + "/installer/kunst/aufnahmen/"; ZIEL = sys.argv[1] if len(sys.argv) > 1 else Z + "/game/assets/audio/fx"; SR = 44100; T = os.environ.get("TONROH", "roh")
def pfad(n): return next(p for p in ([ROH + n] if "." in n else [T + "/" + n + e for e in (".flac", ".wav", ".mp3", ".ogg")]) if os.path.exists(p))
def hol(n):
    x = roh(n)
    if "." in n: return x
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR); return np.fft.irfft(X / (1 + (90 / np.maximum(f, 1)) ** 6), len(x))      # Rumpeln weg
def roh(n): return np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-i", pfad(n), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout, np.float32).astype(float)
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
K = lambda a, b, aus=.06: teil("249931", a, b, aus)
#            Klang                                                                                                  Lautheit, hoechste Spitze
KLAENGE = dict(
    ui_hover_1 = (teil("taste.wav", .012, .057, .03), -38., .25), ui_hover_2 = (K(.706, .745, .025), -38., .25), ui_hover_3 = (teil("131218", 8.168, 8.205, .025), -38., .25), ui_hover_4 = (teil("261056", 4.086, 4.128, .03), -38., .25),
    ui_klick_1 = (teil("schalter_1.wav", .088, .24, .08), -28.5, .45), ui_klick_2 = (K(1.062, 1.16), -28.5, .45), ui_klick_3 = (teil("261056", 6.994, 7.10, .06), -28.5, .45), ui_klick_4 = (teil("131218", 5.426, 5.52, .06), -28.5, .45),
    ui_zurueck_1 = (teil("schalter_2.wav", .108, .27, .08), -28.5, .42), ui_zurueck_2 = (K(.706, .80), -28.5, .42), ui_zurueck_3 = (teil("131218", 19.795, 19.90, .06), -28.5, .42),
    ui_auf_1   = (mix(.36, (teil("schloss_auf.ogg", .040, .16, .06), 0, .35), (teil("schloss_auf.ogg", .468, .70, .12), .085, 1.)), -27., .45), ui_auf_2 = (mix(.34, (teil("63515", .008, .19, .06), 0, .35), (teil("131218", 24.514, 24.64, .06), .17, 1.)), -27., .45),
    ui_zu_1    = (teil("riegel.ogg", .148, .42, .15), -28., .45), ui_zu_2 = (mix(.30, (teil("63516", .285, .385, .05), 0, .35), (teil("131218", 24.462, 24.51, .03), .10, 1.)), -28., .45),
    ui_info_1  = (mix(.36, (teil("schalter_3.ogg", .024, .22, .1), 0, .5), (teil("tock.ogg", .085, .30, .12), .10, 1.)), -25.5, .42), ui_info_2 = (mix(.32, (K(.706, .80), 0, .6), (teil("tock.ogg", .012, .24, .12), .09, 1.)), -25.5, .42),
    ui_erfolg_1 = (mix(.62, (teil("schloss_auf.ogg", .468, .70, .12), 0, .8), (teil("schluessel.ogg", .080, .40, .2), .13, 1.)), -24., .48), ui_erfolg_2 = (mix(.60, (teil("261056", 4.086, 4.20, .06), 0, .8), (teil("349274", .066, .36, .16), .15, .9)), -24., .48),
    ui_warnung = (mix(.56, (teil("blech.ogg", .008, .34, .2), 0, 1.), (teil("blech.ogg", .008, .34, .2), .19, .8)), -23.5, .48),
    ui_fehler  = (teil("schwalbe_antreten.ogg", 12.862, 13.22, .12), -24., .48),
    ui_level   = (mix(1.5, (teil("schloss_auf.ogg", .040, .70, .12), 0, .8), (teil("schluessel.ogg", .080, .40, .2), .52, .7), (teil("schwalbe_antreten.ogg", 12.862, 13.22, .12), .86, .9)), -21., .55))
if __name__ == "__main__":
    os.makedirs(ZIEL, exist_ok=True)
    for n, (x, soll, spitze) in KLAENGE.items():
        x = x * 10 ** ((soll - lautheit(x)) / 20); vor = np.abs(x).max(); x = zart(x, spitze) if vor <= spitze * 2 else zart(x / vor * spitze * 2, spitze); p = "%s/%s.wav" % (ZIEL, n); w = wave.open(p + ".neu", "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767 + np.random.default_rng(1).uniform(-.5, .5, len(x))).astype("<i2").tobytes()); w.close(); os.replace(p + ".neu", p); print("%-11s %.2f s  Lautheit %.1f (soll %.1f)  Spitze %.2f" % (n, len(x) / SR, lautheit(x), soll, np.abs(x).max()))
