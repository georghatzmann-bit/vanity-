#!/usr/bin/env python3
"""Alle Klaenge von ZWEITAKT: HEIMSHEIM erzeugen (ab 0.2.2 aus echten, freien Aufnahmen, Liste in docs/QUELLEN.md).
Aufruf: python3 tools/synth_audio.py [motor] [zusatz] [sfx] [demo] [fahrt] [pruefen]      ohne Angabe: nur pruefen (nimmt den Spielmotor in Godot auf, vorher tools/import.sh)
  motor:50_stock,80_resonanz   nur diese Saetze        sfx:hupe_s51,glas   nur diese
Braucht gcc, ffmpeg (libvorbis), numpy, scipy, opencv (nur fuer Bilder bei "pruefen"). fahrt:serie,jagd nimmt echte Fahrten auf und misst sie. Dauer rund 25 min auf 3 Kernen."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
if __name__ == "__main__":
    P = int(os.environ.get("ZT_PROCS", "3")); os.environ.setdefault("OMP_NUM_THREADS", "1")
    A = sys.argv[1:] or ["pruefen"]
    for a in A:
        k, _, s = a.partition(":"); only = s.split(",") if s else None
        if k in ("motor", "zusatz"): sys.exit("Motoren, Ankicken, Knaller und Kupplung sind ab 0.2.2 echte Aufnahmen: tools/synth_audio_echt.py und synth_audio_echt_kurz.py")
        elif k == "sfx":                                                                    # nie mehr aus der alten Synthese (synth_audio_sfx*.py): das wuerde die Aufnahmen ueberschreiben
            if not os.environ.get("TONROH"): print("Geraeusche sind ab 0.2.2 echte Aufnahmen (docs/QUELLEN.md). Neu bauen: TONROH=<Ordner mit den Aufnahmen> TONZIEL=<Ordner> python3 tools/synth_audio_aufnahmen.py [namen]"); continue
            import subprocess; subprocess.run([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "synth_audio_aufnahmen.py"), *(only or [])], check=True)
        elif k == "fahrt": import synth_audio_check as m; sys.exit(m.fahrt(only))
        elif k == "demo": import synth_audio_check as m; m.demo()
        elif k == "pruefen": import synth_audio_check as m; sys.exit(m.check())
        else: sys.exit("unbekannt: " + a)
