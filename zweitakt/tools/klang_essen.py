#!/usr/bin/env python3
"""ESSEN UND TRINKEN (0.2.5): Biss weich und knusprig, Kauen, Schluck, leerer Becher. Echte Aufnahmen, alle CC0, Liste in docs/QUELLEN.md. Abgespielt von scripts/shop/mcd_besuch.gd.
  TONROH=<Ordner mit <Nummer>.wav> TONZIEL=<Ordner> python3 tools/klang_essen.py        fertig: TONZIEL/fx/mund_*.ogg  ->  game/assets/audio/fx/
Aufnahmen: <Nummer>.wav = freesound-Nummer aus dem Datensatz FSD50K (huggingface Fhrozen/FSD50k)."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synth_audio_aufnahmen as A
from synth_audio_aufnahmen import *
from klang_mcd import st, mix, saal, aus
A.NUR = set()
def bau():
    # Broetchen: vom Baguette und vom Croissant nur der erste Biss, Hoehen gedaempft, damit es weich klingt und nicht nach Zwieback
    for i, (q, a, b, p) in enumerate([(320673, .24, .98, .92), (320674, .0, .66, .90), (365550, 4.50, 5.0, .95)]): aus("mund_biss_%d" % (i + 1), saal(st(q, a, b, (90, 4200), p, 1., .004, .16), .05, .4), -27.)
    # Pommes, Nuggets, Fluegel: kurzer knuspriger Biss
    for i, (q, a, b, p) in enumerate([(244243, .38, .95, .95), (364924, .08, .55, .92), (320674, .95, 1.5, 1.05)]): aus("mund_knusper_%d" % (i + 1), saal(st(q, a, b, (140, 7000), p, 1., .003, .14), .05, .4), -28.)
    # Kauen mit geschlossenem Mund, leise
    for i, (q, a, b) in enumerate([(262595, 3.7, 5.6), (262595, 6.4, 8.2), (365550, 5.9, 7.8)]): aus("mund_kauen_%d" % (i + 1), st(q, a, b, (90, 2600), .95, 1., .10, .35), -36.)
    for i, (a, b) in enumerate([(.08, .42), (.93, 1.34), (1.91, 2.28), (6.62, 7.14)]): aus("mund_schluck_%d" % (i + 1), st(418853, a, b, (80, 5200), .97, 1., .01, .10), -31.)
    # der letzte Schluck: der Halm zieht Luft
    for i, (a, b) in enumerate([(2.3, 3.5), (3.5, 4.85)]): aus("mund_leer_%d" % (i + 1), saal(st(167454, a, b, (120, 8000), 1.08, 1., .03, .18), .05, .4), -28.)
if __name__ == "__main__": bau()
