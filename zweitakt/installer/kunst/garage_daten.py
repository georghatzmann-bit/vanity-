#!/usr/bin/env python3
"""Schreibt installer/assets/garage/garage.json: Namen und Werte der Mopeds fuer die Garage des Launchers, aus game/data/parts.json."""
import json, os, re, sys
HIER = os.path.dirname(os.path.abspath(__file__)); WURZEL = os.path.join(HIER, "../.."); NACH = sys.argv[1] if len(sys.argv) > 1 else HIER + "/../assets/garage/garage.json"
d = json.load(open(WURZEL + "/game/data/parts.json"))["bikes"]
KURZ = dict(s51="S51", sr50="SR50", s50="S50", schwalbe="SCHWALBE", star="STAR", s51e="ENDURO", habicht="HABICHT", beta="BETA", eride="E RIDE")
def punkte(s): return re.sub(r"\s+[–—-]\s+", ", ", s)      # kein Gedankenstrich im Fliesstext
aus = [dict(id=k, name=v["name"], kurz=KURZ.get(k, v["name"].upper()), text=punkte(v["desc"]), ps=v["daten"]["ps"], nm=v["daten"]["nm"], vmax=v["daten"]["vmax"], gaenge=v["daten"]["gaenge"], gewicht=v["daten"]["gewicht"], motor=v["daten"]["motor"], bauzeit=v["daten"]["bauzeit"]) for k, v in d.items()]
os.makedirs(os.path.dirname(NACH), exist_ok=True); json.dump(aus, open(NACH, "w"), ensure_ascii=False, separators=(",", ":")); print(len(aus), "Mopeds ->", os.path.normpath(NACH))
