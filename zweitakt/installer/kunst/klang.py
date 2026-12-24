#!/usr/bin/env python3
"""Klaenge des Setups, alle aus der eigenen Synthese des Spiels (tools/synth_audio*.py): Auftakt, Anspringen, Motorschleifen fuer den Drehzahlmesser, Bedienklaenge.
  python3 kunst/klang.py   ->  assets/klang/*.wav"""
import os, sys, wave
import numpy as np
HIER = os.path.dirname(os.path.abspath(__file__)); INST = os.path.dirname(HIER); WURZEL = os.path.dirname(INST); sys.path.insert(0, WURZEL + "/tools")
from synth_audio_dsp import *
AUDIO = WURZEL + "/game/assets/audio/"; ZIEL = INST + "/assets/klang/"
RPM = [1000, 1500, 2300, 3300, 4500, 5800, 7200, 8600, 10200, 11800, 13500]; SPR = [2560, 1280, 1280, 640, 640, 320, 320, 320, 320, 160, 160]; REV = [39, 52, 65, 78, 104, 130, 156, 182, 221, 247, 286]; TEIL = [1, 2, 3, 4, 5, 6]

def lies(p):
    w = wave.open(p); x = np.frombuffer(w.readframes(w.getnframes()), np.int16).reshape(-1, w.getnchannels()) / 32768.; return x
def schreib(name, x, fs=SR):
    os.makedirs(ZIEL, exist_ok=True); x = np.asarray(x); x = x[:, None] if x.ndim == 1 else x; w = wave.open(ZIEL + name + ".wav", "wb"); w.setnchannels(x.shape[1]); w.setsampwidth(2); w.setframerate(int(fs))
    w.writeframes((np.clip(x + np.random.default_rng(1).uniform(-.5, .5, x.shape) / 32768, -1, 1) * 32767).astype("<i2").tobytes()); w.close(); print("%-12s %.2f s  Spitze %.2f  %d KB" % (name, len(x) / fs, np.abs(x).max(), len(x) * x.shape[1] * 2 // 1024))

aus = lies(AUDIO + "motor/auspuff_50_sport.wav")[:, 0]; mot = lies(AUDIO + "motor/motor_50.wav")[:, 0]; N = [s * r for s, r in zip(SPR, REV)]; AB = np.cumsum([0] + N)
def schleife(i, last):                       # last: 0 Zug, 1 Schub, 2 Teillast
    if last < 2: a = aus[last * AB[-1] + AB[i]:][:N[i]]
    else: a = aus[2 * AB[-1] + sum(N[t] for t in TEIL[:TEIL.index(i)]):][:N[i]]
    k = mot[AB[i]:][:N[i]]; return a / (a.std() + 1e-9), k / (k.std() + 1e-9)

class Motor:
    """gleiche Mischung wie im Setup (Klang.cs): Schleifen laufen phasenstarr nach Umdrehungen und werden nach Drehzahl ueberblendet"""
    def __init__(s, last): s.l = {i: (lambda a, k: (a * (1 - .30) + k * .30))(*schleife(i, last)) for i in ((1, 2, 3, 4, 5, 6) if last != 0 else range(0, 8))}
    def lauf(s, rpm, start=0.):
        u = start + np.cumsum(rpm) / 60. / SR; y = np.zeros(len(rpm)); ks = sorted(s.l); lg = np.log(np.clip(rpm, RPM[ks[0]], RPM[ks[-1]])); p = np.log([RPM[k] for k in ks])
        for j, k in enumerate(ks):
            g = np.interp(lg, p, np.eye(len(ks))[j])
            if g.max() <= 0: continue
            q = s.l[k]; t = (u % REV[k]) * SPR[k]; i = t.astype(int); f = t - i; y += np.sqrt(g) * (q[i % len(q)] * (1 - f) + q[(i + 1) % len(q)] * f)
        return y
def raum(x, nass=.18, sek=.9, seed=3):
    r = np.random.default_rng(seed); n = int(sek * SR); t = np.arange(n) / SR; aus = []
    for k in range(2):
        h = but(r.standard_normal(n), 4200) * np.exp(-t / (sek / 5)); h[:int(.012 * SR)] = 0; h /= np.sqrt((h ** 2).sum()); y = signal.fftconvolve(x, h) * nass; y[:len(x)] += x; aus.append(y)
    return np.stack(aus, 1)
kurve = lambda sek, pkt: np.interp(np.arange(int(sek * SR)) / SR, *zip(*pkt))

def anspringen():
    """Ankicken: ein Fehlversuch, dann springt er an, ein Gasstoss, Standgas, ausblenden"""
    sek = 5.6; x = np.zeros(int(sek * SR)); k1, k2 = lies(AUDIO + "fx/kick_1.wav")[:, 0], lies(AUDIO + "fx/kick_2.wav")[:, 0]
    def dazu(y, at, g): i = int(at * SR); n = min(len(y), len(x) - i); x[i:i + n] += y[:n] * g
    dazu(k1, 0., .9); dazu(k2, .62, 1.0)
    t0 = 1.02; d = sek - t0
    rpm = kurve(d, [(0, 700), (.10, 1500), (.30, 3300), (.55, 2100), (.80, 1750), (1.10, 1700), (1.34, 5600), (1.52, 6700), (1.72, 5200), (2.15, 2500), (2.6, 1650), (d, 1500)])
    gas = kurve(d, [(0, 1), (.32, .8), (.5, .1), (1.06, .1), (1.14, 1), (1.52, 1), (1.62, 0), (2.4, 0), (d, .1)]); rng = np.random.default_rng(5)
    zz = np.interp(np.arange(len(rpm)), np.linspace(0, len(rpm), 90), rng.normal(0, 1, 90)); rpm = rpm * (1 + .018 * zz * (rpm < 2600))
    y = Motor(0).lauf(rpm) * np.sqrt(gas) + Motor(1).lauf(rpm) * np.sqrt(1 - gas) * .55; y *= np.interp(rpm, [700, 1500, 3000, 6700], [.10, .16, .24, .40]) * kurve(d, [(0, .3), (.05, 1), (3.0, 1), (d, 0)]) ** 1.3
    y = but(y, 45, "high"); y = but(y, 9000); x[int(t0 * SR):] += y[:len(x) - int(t0 * SR)] * .95
    s = raum(x, .16, .8); s = s[:int((sek + .3) * SR)]; s *= np.minimum(1, (len(s) - np.arange(len(s))) / (.4 * SR))[:, None]; s = limit(s / np.abs(s).max() * 1.35, .80); schreib("anspringen", s * .82)

def auftakt():
    """Vorbeirauschen: Luft zieht von links nach rechts, tiefer Schlag, Kuehlrippen singen leise nach"""
    sek = 2.4; n = int(sek * SR); t = np.arange(n) / SR; r = np.random.default_rng(11); m = .62
    huel = np.where(t < m, (t / m) ** 2.4, np.exp(-(t - m) / .30)); fc = 260 + 3600 * np.where(t < m, (t / m) ** 2, np.exp(-(t - m) / .26))
    luft = svf(r.standard_normal(n), fc, 1.1, "bp") * .55 + svf(r.standard_normal(n), fc * .45, .9, "bp") * .7; luft *= huel
    f0 = np.where(t < m, 0, 36 + 64 * np.exp(-(t - m) / .045)); schlag = np.sin(2 * np.pi * np.cumsum(f0) / SR) * np.where(t < m, 0, np.exp(-(t - m) / .26)); schlag = np.tanh(schlag * 1.6)
    ton = np.zeros(n); i = int(m * SR); ton[i] = 1; klang = modal(ton, [(523.3, 1.5, .5), (784.9, 1.2, .35), (1174.7, .9, .24), (1571., .7, .16), (2349., .4, .10)]); klang = klang / (np.abs(klang).max() + 1e-9)
    pan = np.clip((t - m) / .5, -1, 1) * .7; w = (pan + 1) * np.pi / 4; s = np.stack([luft * np.cos(w), luft * np.sin(w)], 1) * .5 + (schlag * .85)[:, None] + np.stack([klang, np.roll(klang, 90)], 1) * .13
    h = raum(s.mean(1), .30, 1.2)[:n]; s = s + (h - s.mean(1)[:, None]) * .8; s *= np.minimum(1, (sek - t) / .5)[:, None]; schreib("auftakt", limit(s / np.abs(s).max(), .75) * .72)

def leerlauf():
    """drei nahtlose Schleifen hintereinander (1500, 3300, 5800 U/min), Lage steht in Klang.cs"""
    t = []; lage = []
    for i, spr in ((1, 640), (3, 640), (5, 320)):
        a, k = schleife(i, 2); y = a * .75 + k * .25; X = np.fft.rfft(y); m = spr * REV[i]; Y = X[:m // 2 + 1].copy(); y = np.fft.irfft(Y, m) * m / len(y); f = np.fft.rfftfreq(m, 1 / (spr * RPM[i] / 60.)); y = np.fft.irfft(np.fft.rfft(y) * lp(f, 2600, 1) * hp(f, 55, 1), m)
        y = np.tanh(y / y.std() / 2.6) * 2.6; t.append(y / 3.4); lage.append((RPM[i], spr, REV[i], m))
    schreib("leerlauf", np.concatenate(t), 32000); print("Lage:", lage)

def bedienung():
    for neu, alt, g, sek in (("klick", "ui_klick", .55, .3), ("hover", "ui_hover", .28, .2), ("schritt", "ui_auf", .42, .9), ("zurueck", "ui_zurueck", .45, .4), ("fehler", "ui_fehler", .60, .75)):
        x = lies(AUDIO + "fx/%s.wav" % alt)[:int(sek * SR)]; n = int(.03 * SR); x = x.copy(); x[-n:] *= np.linspace(1, 0, n)[:, None]; schreib(neu, x / np.abs(x).max() * g)
if __name__ == "__main__": anspringen(); auftakt(); leerlauf(); bedienung()
