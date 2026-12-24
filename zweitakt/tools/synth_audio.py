#!/usr/bin/env python3
"""Alle Klaenge von ZWEITAKT: HEIMSHEIM erzeugen (eigene Synthese, keine fremden Aufnahmen).
Aufruf: python3 tools/synth_audio.py [motor] [zusatz] [sfx] [musik] [demo] [fahrt] [pruefen]      ohne Angabe: alles ausser demo (nimmt den Spielmotor in Godot auf, vorher tools/import.sh)
  motor:50_stock,80_resonanz   nur diese Saetze        sfx:hupe_s51,glas   nur diese        musik:menue   nur dieses Stueck
Braucht gcc, ffmpeg (libvorbis), numpy, scipy, opencv (nur fuer Bilder bei "pruefen"). fahrt:serie,jagd nimmt echte Fahrten auf und misst sie. Dauer rund 25 min auf 3 Kernen."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
if __name__ == "__main__":
    P = int(os.environ.get("ZT_PROCS", "3")); os.environ.setdefault("OMP_NUM_THREADS", "1")
    A = sys.argv[1:] or ["motor", "zusatz", "sfx", "musik", "pruefen"]
    for a in A:
        k, _, s = a.partition(":"); only = s.split(",") if s else None
        if k == "motor": import synth_audio_motor as m; m.build(only, P)
        elif k == "zusatz": import synth_audio_zusatz as m; m.build(only)
        elif k == "sfx": import synth_audio_sfx as m; m.build(only, P)
        elif k == "musik": import synth_audio_musik as m; m.build(only, P)
        elif k == "fahrt": import synth_audio_check as m; sys.exit(m.fahrt(only))
        elif k == "demo": import synth_audio_check as m; m.demo()
        elif k == "pruefen": import synth_audio_check as m; sys.exit(m.check())
        else: sys.exit("unbekannt: " + a)
