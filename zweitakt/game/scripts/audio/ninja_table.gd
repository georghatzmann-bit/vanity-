extends RefCounted
## ERZEUGT von tools/synth_audio_ninja.py - nicht von Hand aendern.
## Lage der Schleifen: ninja_offen = 7x Zug, 7x Teillast, 7x Schub, Begrenzer; ninja_topf (halbe Rate) = 7x Zug, 7x Schub;
## ninja_motor = 7x Mechanik, 7x Ansaugen (halbe Rate); ninja_hall (Viertelrate) = 7x Zug, Begrenzer. Umdrehungszahlen immer gerade (Viertakt).
const REF := 12.5           ## Umdrehungen/s bei pitch_scale 1
const RPM: Array[float] = [1500.0, 2400.0, 3500.0, 5000.0, 7000.0, 9200.0, 11200.0]
const SPR: Array[int] = [1920, 1152, 768, 576, 400, 320, 256]
const REV: Array[int] = [96, 118, 146, 186, 230, 276, 320]
## Schalldruck aus der Rechnung in dB: Zug, Teillast, Schub, Begrenzer
const LEVEL: Array[float] = [-9.8, -1.7, 4.9, 10.9, 15.3, 23.0, 20.7, -10.4, -2.3, 4.1, 9.1, 10.7, 16.0, 15.2, -12.2, 7.1, 10.9, 11.9, 14.5, 18.0, 21.6, 21.9]
