extends RefCounted
## ERZEUGT von tools/synth_audio_ninja_echt.py - nicht von Hand aendern. Schleifen aus echten Aufnahmen einer Ninja 125 ohne Endtopf.
## Lage der Schleifen: ninja_offen = 8x Zug, 8x Teillast, 8x Schub, Begrenzer; ninja_topf (halbe Rate) = 8x Zug, 8x Schub;
## ninja_motor = 8x Mechanik, 8x Ansaugen (halbe Rate); ninja_hall (Viertelrate) = 8x Zug, Begrenzer. Umdrehungszahlen immer gerade (Viertakt).
const REF := 12.5           ## Umdrehungen/s bei pitch_scale 1
const RPM: Array[float] = [1500.0, 2000.0, 2650.0, 3500.0, 4700.0, 6300.0, 8400.0, 11000.0]
const SPR: Array[int] = [1920, 1440, 1088, 816, 608, 456, 344, 264]
const REV: Array[int] = [96, 118, 156, 188, 236, 290, 346, 412]
## Schalldruck in dB: Zug, Teillast, Schub, Begrenzer
const LEVEL: Array[float] = [-9.8, -5.0, -0.2, 4.9, 10.0, 14.0, 20.0, 21.0, -10.4, -5.6, -0.8, 4.1, 8.4, 10.1, 14.2, 15.2, -12.2, 0.0, 8.2, 10.9, 11.8, 13.7, 17.0, 21.7, 21.9]
