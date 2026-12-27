#!/usr/bin/env python3
"""CREW der Werkstatt SPAETSCHICHT: Toni (Motor), Jessi (Elektrik/Vergaser), Olaf (Fahrwerk/Blech). Dazu die Bedienung im Schnellrestaurant: Svenja und ein Kollege. Frei erfundene, erwachsene Personen.
-> game/assets/models/figuren/crew_{toni,jessi,olaf}.{glb,json} + tex/crew_*      Aufruf: python3 blender/figuren_crew.py [stoff] [bau] [toni|jessi|olaf|svenja|kollege]   (ohne Angabe: alles)
Koerper, Stoffsimulation, Haarkarten und Export aus figuren*.py (nur importiert). Eigene Schnitte, Flecken, Schuerze, Kappen, Bart, Brille.
Zwischenspeicher: $ZT_CREW (sonst neben dem Figuren-Ordner). Haltung und Arbeit im Spiel: game/scripts/shop/crew.gd"""
import os, sys, json, glob
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import figuren as FG
import figuren_koerper as KO
FG.CA = os.environ.get("ZT_CREW", KO.S + "/../crew_fig"); FG.kapuzen = lambda *x: None
SPEC = KO.SPEC; beide, wange = KO.beide, KO.wange
def mak(g, a, w=1.0, von="caucasian-%s-young"): return {f"macrodetails/{a}": w, "macrodetails/" + von % g: -w}

SPEC["crew_toni"] = dict(gender="male", height=1.76, muscle=.70, weight=.66, ideal=.35, details={**mak("male", "caucasian-male-old", .16), "head/head-square": .35, "nose/nose-hump-incr": .55, "nose/nose-scale-horiz-incr": .40, "nose/nose-scale-vert-incr": .15, "chin/chin-width-incr": .45,
    **wange("volume-incr", .40), **beide("bag-incr", .20), "mouth/mouth-angles-up": .35, "mouth/mouth-scale-horiz-incr": .30, "neck/neck-scale-horiz-incr": .25})
SPEC["crew_jessi"] = dict(gender="female", height=1.71, muscle=.60, weight=.45, ideal=.55, cup="averagecup", cupw=.4, details={**mak("female", "african-female-young", .92), "head/head-oval": .35, "nose/nose-scale-horiz-decr": .10, **wange("bones-incr", .35), **beide("scale-incr", .10), **beide("bag-decr", .4),
    "mouth/mouth-angles-up": .12, "chin/chin-width-decr": .12, "neck/neck-scale-horiz-decr": .1})
SPEC["crew_olaf"] = dict(gender="male", height=1.89, muscle=.46, weight=.50, ideal=.40, details={**mak("male", "caucasian-male-old", .55), "head/head-rectangular": .55, "nose/nose-hump-incr": .15, "nose/nose-scale-vert-incr": .35, "nose/nose-point-down": .25, "chin/chin-height-incr": .25,
    **wange("bones-incr", .45), **beide("bag-incr", .45), **beide("height2-decr", .15), "mouth/mouth-angles-up": .05})
FG.KLEID["crew_toni"] = dict(basis="fahrer", th=.010, pulli=.006, hose=dict(bund=.98, huefte=1.15, schenkel=.695, knie=.50, saum=.430, stau=.03, k=(0, 0, .4, 24.)),
    jacke=dict(W=.640, lang=.590, A=.262, aermel=.520, cuff=.262, zip=1.0, kragen=.044, kragen_k=(0, 0, .2, 1.0), saum=.985, hoch=.05, k=(0, 0, .3, 10.)))
FG.KLEID["crew_jessi"] = dict(basis="nylon", th=.009, pulli=.005, hose=dict(bund=.77, huefte=1.05, schenkel=.635, knie=.465, saum=.400, stau=.010, k=(0, 0, .4, 22.)),
    jacke=dict(W=.575, lang=.600, A=.238, aermel=.495, cuff=.236, zip=1.0, kragen=.042, kragen_k=(0, 0, .2, 1.0), saum=1.0, hoch=.06, k=(0, 0, .35, 14.)))
FG.KLEID["crew_olaf"] = dict(basis="fahrer", th=.010, pulli=.006, hose=dict(bund=.92, huefte=1.10, schenkel=.660, knie=.485, saum=.425, stau=.02, k=(0, 0, .4, 24.)),
    jacke=dict(W=.604, lang=.665, A=.248, aermel=.560, cuff=.250, zip=1.0, kragen=.050, kragen_k=(0, 0, .2, 1.0), saum=1.02, hoch=.05, k=(0, 0, .35, 14.)))
# Bedienung im Schnellrestaurant (scripts/shop/mcd_bedienung.gd): frei erfunden, erwachsen, eigene schlichte Arbeitskleidung ohne Zeichen
SPEC["crew_svenja"] = dict(gender="female", height=1.69, muscle=.52, weight=.50, ideal=.55, cup="averagecup", cupw=.4, details={"head/head-oval": .30, "head/head-round": .20, "nose/nose-scale-horiz-decr": .10, "nose/nose-scale-vert-decr": .10, **wange("volume-incr", .22), **beide("scale-incr", .12), **beide("bag-decr", .3),
    "mouth/mouth-angles-up": .25, "chin/chin-width-decr": .10, "neck/neck-scale-horiz-decr": .10})
SPEC["crew_kollege"] = dict(gender="male", height=1.80, muscle=.52, weight=.46, ideal=.5, details={**mak("male", "asian-male-young", .35), "head/head-oval": .30, "nose/nose-scale-horiz-incr": .10, "chin/chin-width-incr": .10, **wange("bones-incr", .15), "mouth/mouth-angles-up": .20})
FG.KLEID["crew_svenja"] = dict(basis="nylon", th=.0075, pulli=.004, hose=dict(bund=.78, huefte=1.05, schenkel=.625, knie=.445, saum=.375, stau=.008, k=(0, 0, .4, 22.)),
    jacke=dict(W=.548, lang=.610, A=.222, aermel=.490, cuff=.222, zip=1.0, kragen=.040, kragen_k=(0, 0, .2, 1.0), saum=1.0, hoch=.05, k=(0, 0, .35, 14.)))
FG.KLEID["crew_kollege"] = dict(basis="fahrer", th=.008, pulli=.005, hose=dict(bund=.84, huefte=1.04, schenkel=.625, knie=.450, saum=.395, stau=.015, k=(0, 0, .4, 22.)),
    jacke=dict(W=.565, lang=.620, A=.236, aermel=.525, cuff=.236, zip=1.0, kragen=.042, kragen_k=(0, 0, .2, 1.0), saum=1.0, hoch=.05, k=(0, 0, .3, 14.)))
LEUTE = ["crew_toni", "crew_jessi", "crew_olaf", "crew_svenja", "crew_kollege"]

if __name__ == "__main__":
    a = sys.argv[1:]; wer = [w for w in LEUTE if w[5:] in a] or LEUTE; st = [x for x in a if "crew_" + x not in LEUTE] or ["stoff", "bau"]; os.makedirs(FG.CA, exist_ok=True)
    if "stoff" in st:
        for w in wer: FG.stoff(w)
    if "bau" in st:
        import figuren_crew_bau as CB
        for w in wer: CB.bau(w)
