#!/usr/bin/env python3
"""McDONALD'S INNEN (0.2.3): Raumton, Gemurmel ohne Worte, Kueche, Tablett, Aufsteller, Rueckgabe. Alles aus echten Aufnahmen, Liste mit Lizenz in docs/QUELLEN.md.
  TONROH=<Ordner mit Aufnahmen> TONZIEL=<Ordner> python3 tools/klang_mcd.py [name ...]        fertig: TONZIEL/fx/mcd_*.ogg  ->  game/assets/audio/fx/
Aufnahmen: <Nummer>.wav = freesound-Nummer aus dem Datensatz FSD50K (huggingface Fhrozen/FSD50k), nur CC0 und CC BY.
GEMURMEL: mehrere echte Gastraeume, in Koerner von 0,36 s zerlegt und neu gemischt. Uebrig bleibt der Klang vieler Stimmen, kein Wort ist zu verstehen und niemand zu erkennen.
Abgespielt von scripts/shop/mcd_klang.gd."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synth_audio_aufnahmen as A
from synth_audio_aufnahmen import *
WAHL = set(sys.argv[1:]); A.NUR = set()
def dran(n): return not WAHL or any(n.startswith(w) for w in WAHL)
def st(q, a, b, f=None, p=1., g=1., an=.002, ab=.04):
    x = rand(anfang(stueck(q, a, b, f, p), -34), an, min(ab, (b - a) * .4)); return x / np.abs(x).max() * g
def mix(sek, *teile):
    y = np.zeros(int(sek * SR))
    for x, t in teile: i = int(t * SR); x = x[:max(0, len(y) - i)]; y[i:i + len(x)] += x
    return y
def saal(x, wet=.16, sek=.55, hoch=3800, seed=1):
    """kleiner Nachhall des Gastraums: abklingendes Rauschen, Hoehen zuerst weg"""
    n = int(sek * SR); t = np.arange(n) / SR; h = np.random.default_rng(seed).normal(0, 1, n) * np.exp(-t * 6.9 / sek); h = S.sosfilt(S.butter(1, hoch, "low", fs=SR, output="sos"), h); h[:int(.008 * SR)] = 0; h /= np.sqrt((h ** 2).sum())
    y = np.concatenate([x, np.zeros(n - 1)]); return y + wet * S.fftconvolve(x, h)
def aus(name, x, ziel, schleife=False): raus(name, x, ziel, schleife, "fx", True)
def bau():
    if dran("mcd_raum"): rausch("mcd_raum", 13., [(232691, .4, 13.), (232696, 4., 20., -3), (16754, .3, 8.2, -9)], -31., (45, 850), .9, .5, ogg=True, kan=2)
    if dran("mcd_stimmen"): rausch("mcd_stimmen", 23., [(338964, .4, 19.), (79012, 1.2, 12.4), (363712, .2, 5.5, -2), (333395, .5, 7.2, -4)], -27., (130, 3600), .36, .8, ogg=True, kan=2, dyn=.55)
    if dran("mcd_fritteuse"): rausch("mcd_fritteuse", 9., [(232691, .4, 14.), (16754, .3, 8.2, -2)], -27., (300, 9000), .7, .3, ogg=True)
    # Kueche: Wecker, jedes Mal eine eigene Folge (nicht die Tonfolge einer Kette)
    P = lambda a, b, p=1., g=1.: st(154954, a, b, (900, 7000), p, g, .003, .02); e = lambda p=1., g=1.: st(422814, .02, .30, (500, 6500), p, g, .003, .03)
    for i, y in enumerate([mix(1.3, (P(.50, .98, .80), 0), (P(1.50, 1.98, .80, .85), .62)), mix(1.5, (e(.9), 0), (e(.9, .9), .42), (e(.9, .8), .84)), mix(.9, (P(.50, .98, .66), 0)), mix(1.7, (e(1.12), 0), (e(.84, .9), .34), (e(1.12, .9), .95), (e(.84, .8), 1.29))]):
        if dran("mcd_piep"): aus("mcd_piep_%d" % (i + 1), saal(y, .30, .7, 3000, i), -28.)
    if dran("mcd_dampf"):
        aus("mcd_dampf_1", saal(st(153290, .30, 4.7, (300, 9000), 1., 1., .08, .5), .12), -24.); aus("mcd_dampf_2", saal(st(218285, .15, 5.2, (200, 9000), 1., 1., .10, .5), .12), -24.)
    # Geschirr weit weg: Besteck, Becher, Kunststoff
    G = [(419969, 1.05, 1.75), (419969, 2.0, 2.55), (376854, .98, 1.5), (419969, 2.6, 3.15), (376854, 1.5, 1.95)]
    for i, (q, a, b) in enumerate(G):
        if dran("mcd_geschirr"): aus("mcd_geschirr_%d" % (i + 1), saal(st(q, a, b, (250, 5200), .92), .34, .7, 3200, 10 + i), -29.)
    # Tablett: Kunststoff auf Holz = dumpfer Schlag, kurzes Nachklappern, darauf raschelt das Papier
    tk = lambda g=1., p=1.: st(427390, .16, .55, (70, 3600), p, g, .001, .12); k = lambda p=1., g=1.: st(435557, .195, .33, (160, 7000), p, g, .001, .05); k2 = lambda p=1., g=1.: st(435557, .33, .62, (160, 7000), p, g, .001, .08); r = lambda a, b, g=.2: st(426815, a, b, (700, 9000), 1., g, .02, .1)
    if dran("mcd_tablett"):
        aus("mcd_tablett_1", saal(mix(.75, (tk(.9, 1.15), 0), (k(.62, .75), .004), (k2(.7, .35), .075), (r(.3, .7, .16), .03)), .12), -22.); aus("mcd_tablett_2", saal(mix(.75, (tk(.8, 1.28), 0), (k(.70, .7), .006), (k(.85, .30), .10), (r(1.4, 1.8, .16), .05)), .12, seed=2), -22.); aus("mcd_tablett_3", saal(mix(.8, (k(.58, .9), 0), (tk(.6, 1.2), .015), (k2(.6, .4), .12), (r(2.3, 2.8, .18), .02)), .12, seed=3), -22.)
    if dran("mcd_heben"): aus("mcd_heben_1", mix(.6, (k(.8, .4), .0), (tk(.35, 1.5), .02), (r(.9, 1.35, .22), .06)), -27.); aus("mcd_heben_2", mix(.6, (k2(.75, .5), .0), (tk(.3, 1.6), .03), (r(3.0, 3.5, .22), .04)), -27.)
    # Aufsteller aus Kunststoff: greifen, hinstellen
    if dran("mcd_nummer"): aus("mcd_nummer_1", mix(.4, (k(1.5), 0), (k2(1.55, .4), .055)), -25.); aus("mcd_nummer_2", mix(.4, (k(1.62), 0), (k(1.7, .35), .07)), -25.)
    if dran("mcd_greifen"): aus("mcd_greifen_1", mix(.35, (k2(1.9, .8), 0), (k(2.1, .35), .05)), -30.); aus("mcd_greifen_2", mix(.35, (k(2.0, .7), 0), (k2(2.0, .5), .06)), -30.)
    if dran("mcd_papier"):
        for i, (q, a, b) in enumerate([(426815, .2, .85), (426816, 1.9, 2.5), (426815, 2.2, 2.9), (426816, 2.4, 3.1)]): aus("mcd_papier_%d" % (i + 1), st(q, a, b, (450, 9500), 1., 1., .03, .15), -28.)
    # Rueckgabe: Klappe schwingt, es faellt hinein, das Tablett kommt auf den Stapel
    if dran("mcd_klappe"): aus("mcd_klappe_1", saal(mix(1.0, (r(.3, .9, .35), 0), (tk(.8, .78), .30), (k(.5, .5), .33), (tk(.35, .85), .52), (tk(.18, .9), .70)), .12), -23.); aus("mcd_klappe_2", saal(mix(1.0, (r(1.7, 2.3, .35), 0), (tk(.85, .72), .26), (k(.55, .4), .30), (tk(.4, .8), .50), (tk(.15, .9), .69)), .12, seed=5), -23.)
    if dran("mcd_stapel"): aus("mcd_stapel_1", saal(mix(.7, (k(.8, .9), 0), (tk(.8, 1.4), .008), (k2(.9, .5), .06), (k(1.1, .25), .13)), .14), -22.)
    if dran("mcd_tippen"): aus("mcd_tippen_1", mix(.10, (st(435557, .195, .25, (250, 4500), 1.9, 1., .001, .02), 0)), -33.); aus("mcd_tippen_2", mix(.10, (st(435557, .33, .39, (250, 4500), 2.1, 1., .001, .02), 0)), -33.)
    if dran("mcd_karte"): aus("mcd_karte_1", mix(.50, (e(1.32), 0), (e(1.32, .8), .20)), -27.)
    if dran("mcd_bon"): aus("mcd_bon_1", mix(1.9, (st(345056, .05, 1.35, (350, 9000), 1., .8, .01, .03), 0), (r(3.4, 3.62, .5), 1.48)), -25.)
    if dran("mcd_stuhl"): aus("mcd_stuhl_1", st(120178, 1.95, 2.95, (120, 7000), 1., 1., .03, .1), -25.); aus("mcd_stuhl_2", st(120180, 1.15, 1.72, (120, 7000), 1., 1., .03, .1), -25.); aus("mcd_stuhl_3", st(188204, 16.6, 17.5, (120, 7000), 1.1, 1., .05, .15), -25.)
if __name__ == "__main__": bau()
