#!/usr/bin/env python3
"""Verkaeufer im Zweirad-Laden (frei erfundene, erwachsene Person). Ablauf nach FIGUREN_BAUEN.md, Koerper/Stoff/Export aus figuren*.py.
-> game/assets/models/figuren/haendler.{glb,json} + tex/haendler_*      Aufruf: python3 blender/shop_figur.py [stoff] [bau]
Zwischenspeicher: $ZT_HAENDLER (sonst neben dem Figuren-Ordner). Haltung im Spiel: game/scripts/shop/verkaeufer.gd"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import figuren as FG
import figuren_koerper as KO
W_ = "haendler"; FG.CA = os.environ.get("ZT_HAENDLER", KO.S + "/../haendler_fig")
KO.SPEC[W_] = dict(gender="male", height=1.79, muscle=.50, weight=.60, ideal=.40, details={"nose/nose-hump-incr": .35, "nose/nose-scale-horiz-incr": .25, "chin/chin-width-incr": .20, "mouth/mouth-angles-up": .30, "mouth/mouth-scale-horiz-incr": .15,
    **KO.wange("volume-incr", .35), **KO.beide("bag-incr", .25)})
j = dict(FG.KLEID["fahrer"]["jacke"]); j.update(W=.592, lang=.605); h = dict(FG.KLEID["fahrer"]["hose"]); h.update(bund=.90, huefte=1.08, schenkel=.64)
FG.KLEID[W_] = dict(FG.KLEID["fahrer"], basis="fahrer", helme=(), handschuhe=False, haar="fahrer", jacke=j, hose=h)
if __name__ == "__main__":
    a = sys.argv[1:] or ["stoff", "bau"]; os.makedirs(FG.CA, exist_ok=True)
    if "stoff" in a: FG.stoff(W_)
    if "bau" in a:
        import figuren_bau as B
        B.CA = FG.CA; B.bau(W_)
