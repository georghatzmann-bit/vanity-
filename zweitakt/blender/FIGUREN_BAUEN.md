# Figuren bauen

Der Fahrer, der Streifenbeamte und alle weiteren Personen (Werkstatt-Leute Toni, Jessi, Olaf) entstehen mit derselben Kette.
Alles frei erfunden, alle erwachsen. Rohdaten: MakeHuman/MPFB (CC0), Kleidung selbst geschnitten und simuliert.

## Befehle
```
python3 blender/figuren.py laden              # CC0-Rohdaten nach $ZT_FIG/dl holen (einmal)
python3 blender/figuren.py stoff              # Kleidung nähen + simulieren (stehend und sitzend), ca. 5 min je Figur -> $ZT_FIG/cache
python3 blender/figuren.py bau                # Netze, Texturen, Haare, Helme, GLB, ca. 1 min je Figur
python3 blender/figuren.py haarprobe          # nur Haare, 10 s -> $ZT_FIG/haar_fahrer.glb (ansehen mit HAAR=1)
tools/import.sh
```
Ohne Angabe läuft alles nacheinander. Crew, Verkäufer und Beamter haben eigene Skripte (`figuren_crew.py`, `shop_figur.py`, `polizei_figur.py`). Die zwei Bedienungen im McDonald's (`crew_svenja`, `crew_kollege`) stehen in `figuren_crew.py` (`python3 blender/figuren_crew.py stoff bau svenja kollege`), die Gäste in `gaeste.py` (gleiche Leute wie `passanten.py`, dazu Finger, Mund und eigene Bewegungen). `ZT_FIG` = Arbeitsordner (nicht im Projekt).

## Dateien
| Datei | Inhalt |
|---|---|
| `figuren_koerper.py` | `SPEC` (Körper/Gesicht je Person), `MORPHS` (Gesichtsausdrücke), `Mensch` (Netz, Skelett, Gewichte) |
| `figuren_stoff.py` | Stoffsimulation (`Stoff`), Haltungen (`Pose`) |
| `figuren_kleidung.py` | Schnittmuster `hose`, `jacke`, `kapuze`; `sitzpose`; Maße `MASS` |
| `figuren.py` | Ablauf, `KLEID` (Schnittmaße je Person) |
| `figuren_bau.py` | `Blatt` (Texturraum eines Kleidungsstücks), Jacken/Jeans bemalen, Haut, Schuhe, `Szene` (GLB) |
| `figuren_haare.py` | Haar-Atlas, Leitlinien, Karten; Frisuren `fahrer` (kurz), `lang` (schulterlang) |
| `figuren_teile.py` | Helme, Brille, Schuhe, Raster- und Netzhelfer |

## Neue Person in 4 Schritten
Vorlage zum Abschauen: `polizei_figur.py` (eigene Jacke, Hose, Mütze, Gürtel) und `scripts/life/police_beamter.gd` (eigene Haltungen).

1. **Eigene Datei** (z. B. `figuren_crew.py`), Person eintragen und eigenen Zwischenspeicher setzen:
```python
import figuren as FG, figuren_koerper as KO
FG.CA = KO.S + "/crew"                                   # nie den Speicher des Fahrers überschreiben
KO.SPEC["toni"] = dict(gender="male", height=1.78, muscle=.55, weight=.70, ideal=.4, details={"nose/nose-hump-incr": .4, **KO.wange("volume-incr", .3)})
FG.KLEID["toni"] = dict(FG.KLEID["fahrer"], basis="fahrer", helme=(), handschuhe=False, haar="fahrer")
import figuren_bau as B; B.CA = FG.CA
FG.stoff("toni"); B.bau("toni")                          # -> toni.glb + tex/toni_* (Probe: `bau` geprüft, `stoff` für neue Maße noch nicht)
```
   `basis` = Bauplan (`fahrer`: Lederjacke, Stiefel, Männerhaut · `nylon`: Nylonblouson, Turnschuhe, Frauenhaut), `helme`, `handschuhe`, `haar` sind frei wählbar.
   Breite Körper brauchen weitere Schnitte: `jacke.W` (halber Umfang in m), `hose.bund/huefte/schenkel`. Sonst spannt der Stoff und stößt durch.
2. **Kleidung bemalen**: eigene Funktion wie `jacke_nylon(m, gew, w)`. In `Blatt` sind `alb` (Farbe linear), `h` (Relief in m), `rau`, `met` Bilder in Metern auf dem Schnitt;
   `linie()` = Abstand zu einer Kante, `naht()`, `stich()` setzen Nähte. Schürze: eigenes `Stoff`-Teil oder Gitter 6 mm vor dem Körper (`huelle(m, .02)`), Ölflecken über `rausch()` in `alb` und `rau`.
3. **Kleinteile** (Kappe, Brille): Netz als `dict(v, f, W, mat="teile")` mit `farbig(...)`, am Kopf befestigt wie `kopfteil` in `bau()`.
4. **Im Spiel**: `rider.gd` erweitern (`extends "res://scripts/bike/rider.gd"`), `kind = "toni"; _laden(); _stehend = true`. Material kommt aus `tex/<kind>_<name>_{a,n,ns,m}`; `basis` steht in `<kind>.json`.
   Haltungen: `_oberkoerper()`, `_kopf()`, `_hand(seite, Ziel, Finger-Richtung, Handkante, Ellbogen-Pol)`, `_bein_ik()`, danach `_fertig(dt)`.

## Leute im Ort (Passanten, Fahrer, McDonald's-Gäste)
```
python3 blender/leute_naehen.py [Namen]       # Kleidung nähen + simulieren -> $ZT_LEUTE (Vorgabe leute_fig), 1 bis 2 min je Person
python3 blender/passanten.py [Namen]          # Köpfe, Haare, Blätter, drei Netzstufen, Bewegungen, leute.bin; "binden" bindet nur neu
python3 blender/gaeste.py                     # Gäste aus denselben Netzen, 30 Knochen und Mimik; Zwischendateien in $ZT_GAST
tools/import.sh
```
- `verkleinern(rand=True)` hält Säume und die Naht vorn in der Mitte fest. Ohne das werden Reißverschluss, Knöpfe und Streifen krumm.
- `schultern()` streicht die Schulter in der Stehhaltung glatt (genäht wird mit abstehenden Armen, sonst sieht sie wie ein Polster aus). Kragen, Säume und Brustmitte bleiben dabei fest, das Futter geht mit.
- Die Farbblätter kommen mit höchstens 1536 Pixeln ins Paket (Zeile `process/size_limit` in der .import, schreibt `passanten.py`).
- Ansehen: `dev/leute_studio.gd`, im Auto `dev/insassen_studio.gd`.

## Regeln, die Ärger sparen
- Blender: +Y vorwärts, Z hoch. Punktfarbe Kleidung: r = Flattern im Wind. `teile`: rgb = Farbe linear, a = Rauheit/2 (+0,5 ohne Metall).
- Jacke und Hose haben den Morph `sitz` (Falten im Sitzen); `rider.gd` steuert ihn mit dem Hüftwinkel.
- Höchstens 4 Knochen je Punkt (`vier()`). Keine Kapuze unter dem Kragen (stößt durch), nur mit `KLEID[w]["kapuze"]=True`.
- `P`/`R` in `rider.gd` kennen die Finger nicht; Fingerpositionen nur über `skel.get_bone_global_pose()`.
- Haltungsgrößen nie hart umschalten (`if x > .3: break`), immer über `_weich()` oder `smoothstep` ausblenden, sonst ruckt die Figur.
- Haare: Wurzeln im Atlas kurz ausfransen lassen, sonst wird der Scheitel kahl. Mehr als ca. 12 Punkte je Strähne lohnt nicht.

## Prüfen
```
godot --headless --path game --script res://dev/test_figuren.gd                                # Griffe, Rasten, Schieben, Auf-/Absteigen, Sturz, alle Mopeds
tools/run.sh 720x720 --script res://dev/figuren_studio.gd -- kopf,stehen,sitz,verfolger,farben /tmp/bilder/
```
Modi: `stehen gesicht kopf nah sitz verfolger wheelie tricks emote sturz farben`; `HAAR=1`, `MOPED=schwalbe`.
