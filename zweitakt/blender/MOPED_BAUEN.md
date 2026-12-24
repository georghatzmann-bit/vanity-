# Ein Moped bauen

Kurzanleitung für Schwalbe, S50, S51 Enduro, Star, Habicht und SR50. Vorlage ist `moped_s51.py`.
Der Vertrag (Knoten, Slots, Varianten) steht in `docs/ARCHITEKTUR.md`, Abschnitt „ERWEITERUNG 1“. Hier steht, wie man ihn erfüllt.

## 1. Wie es läuft

Blender ist nicht nötig. Alles ist Python mit numpy, das GLB wird direkt geschrieben.

| Datei | Inhalt |
|---|---|
| `moped_kit.py` | Geometriekern: Kurven, Rohre, Extrusion, SDF, Schrift, Normalen, Verschattung, GLB. Kennt kein Moped. |
| `moped_lib.py` | Fertige Teile: Reifen, Felgen, Nabe, Bremsen, Motor, Zylinder, Vergaser, Gabel, Federbein, Griffe, Hebel, Lampen, Tacho, Kettenkasten, Rasten. |
| `moped_auspuff.py` | 5 Krümmer und 8 Auspuffe. Du gibst nur die Wege vor (Klasse `Abgas`). |
| `moped_bau.py` | Klasse `Bau` (Knotenbaum, Marker, Vertragsprüfung), Verschattung, Kommandozeile. |
| `moped_<id>.py` | Das Moped selbst: Maße, Rahmen, Blech, `build()`. |
| `moped_tex.py` | Abziehbilder (`dekor_<id>.png`), Tacho, Detailtextur. |
| `moped_teile*.py` | Bausatz `teile.glb`: Kennzeichenhalter, Koffer, Verkleidung … Hängt sich an die `anb_*`-Marker. Nicht doppelt bauen. |

**Einheiten:** Millimeter. **x = rechts, y = vorn, z = oben**, Nullpunkt = Boden mittig zwischen den Rädern.
In Godot wird daraus Meter mit −Z = vorn: Godot (x, y, z) = (x, z, −y) / 1000.
Geometrie wird IMMER in Fahrzeugkoordinaten gebaut, auch bei gedrehten Knoten. Ursprung und Drehung stehen nur am Knoten.

## 2. Grundgerüst

```python
from moped_bau import *
import moped_auspuff as AP
def build(only=None,tausch=None):
    B=Bau(only,tausch)
    B.bloecke('frame',{'rahmen':rahmen,'tank':tank,'motor':lambda:engine_case().xf(t=EN)})   # ein Knoten aus tauschbaren Blöcken
    B.motor(EN)                                   # zylinder__*, vergaser__*, luftfilter__sport
    B.abgas(AP.Abgas(HDR,WEGE,halter,PORT))       # kruemmer__*, auspuff__*, auslass, flansch, fx_exhaust*
    B.node('sitzbank__stock','frame',lambda:bank())
    B.haende({'stock':(gi,o,M,t)},'steer',FR)     # ik_hand_*, anb_griff_*, griffe__stock__l/r
    B.federbeine(OBEN,UNTEN); B.rad('v','wheel_f',AF,scheibe=True); B.rad('h','wheel_r',AR)
    B.marken({'ik_seat':('frame',(0,-345,764)),'light_head':('steer',HLC,(0,1,-.05))})        # name: (Eltern, Ort[, vorn[, oben]])
    return B.fertig()                             # meldet, was nach Vertrag fehlt
if __name__=='__main__':hauptprogramm('s50',build)
```

**S50 und Enduro** ändern nur, was anders ist:

```python
import moped_s51 as S
def build(only=None,tausch=None):
    t={'sitzbank__stock':lambda:S.seat('stock','S50'),'frame.tank':mein_tank,'kotfluegel__stock__v':mein_blech,'gepaeck__stock':None}
    t.update(tausch or {});return S.build(only,t)
```

- Schlüssel ist ein Knotenname (`'sitzbank__stock'`) oder ein Block (`'frame.tank'`). Wert: `P`, Funktion oder `None` (weglassen).
- Marker: neuer Ort als Wert, zum Beispiel `'anb_ruecklicht':(0,-930,580)`. `'abgas'` = eigenes `Abgas`-Objekt, `'lenker'` = eigenes `{variante: bar_controls(...)}`.
- Blöcke in `frame`: rahmen, tank, seitendeckel, kasten, motor, kleinteile, heckbock. In `steer`: bruecken, lampenhalter, tachohalter, bremszug.
- Tippfehler meldet `fertig()` mit „tausch ohne Wirkung“.
- Neue Knoten: Rückgabe von `S.build` ist eine Liste, einfach `Node(...)` anhängen und `.build()` aufrufen.

## 3. Die wichtigsten Bausteine

`P` = Baugruppe (Liste aus Geometrie, Material, Maske). `p.add(geo,'chrom')`, `p+=andere`, `.xf(R,t)` bewegen, `.mir()` an x spiegeln, `.both()` beide Seiten, `.re(lack='schwarz')` Material tauschen.

| Funktion | Wofür |
|---|---|
| `tube(punkte,r,n,fil=Biegeradius)` | Rohre, Züge, Kabel. `fil` darf je Punkt verschieden sein, `caps=None` = offen |
| `sweep(weg,profil,up=…)` | Flacheisen, Leisten, Kotflügelkanten |
| `lathe(profil)` / `rev(profil)` | Drehteile um z, mit / ohne gerundete Kanten |
| `ext(kontur,h0,h1,fase,löcher)` | Bleche und Platten; Kontur mit `fillet`, `rrect`, `circle` |
| `sdf_geo(fn,lo,hi,raster,tris=…)` | Gussteile, Tank, Sitz, Verkleidung. `fn` aus `smin/smax` + `s_box/s_cyl/s_cap/s_poly/s_ext` |
| `aim(richtung,oben)` | Drehung: lokales z zeigt in `richtung`. `dirR(vorn,oben)` ist das Gegenstück für Marker |
| `bolt(d,typ='hex'\|'inbus'\|'slot'\|'mutter')` | Schrauben. Kein Halter ohne sichtbare Schraube |
| `text_geo(text,FB,höhe,tiefe)` | erhabene Schrift |
| `@cached` über einer Funktion | teure SDF-Teile merken (`/tmp/moped_cache`, Schlüssel = Quelltext) |

**Material** = Name in `moped_kit.PAL`. Alle Palettenteile landen in EINER Fläche `teil`; der Shader liest die Nummer aus der Vertexfarbe (A). R = Verschattung, G = Fugenschmutz, B = Maske (Anlauffarbe, 0…1).
Eigene Flächen: lack, lack2, felge, sitz, glas, tacho, schild, licht_vorn, licht_hinten, blinker, carbon, unterlicht.
**Neues Palettenmaterial:** hinten an `PAL` anhängen, dazu eine Zeile in `PALETTE` (`bike_visual.gd`) und `N` in `moped_teil.gdshader`. Alle drei müssen gleich lang sein. Danach alle Mopeds und `teile.glb` neu backen.

**Oberfläche und Zustand** (`moped_zustand.gdshaderinc`, Texturen: `python3 blender/moped_material.py` → `tex/material.png`, danach `tools/import.sh`):
Staub, Spritzer, Ölfilm, Bremsstaub, Rost, Kantenabrieb, Steinschlag, Orangenhaut und Gusskorn macht der Shader selbst. Er rechnet in Moped-Millimetern (Ruhelage), Räder erkennt er am Knotennamen `wheel_*`. Deshalb nichts davon modellieren.
- Freiwillige Masken je Bauteil: `p.add(geo,'motor',dict(b=…,uv2=…,abrieb=0..1,oel=0..1))`, Zahl oder Funktion `f(V,N)`. Minuswerte heißen „bleibt schön“ (abrieb) und „Staubnest ohne Öl“ (oel). Beim Sitz ist `oel` = Falten.
- Kanten brauchen eine echte Fase (0,5–1,5 mm, 2 Segmente), sonst findet der Shader keinen Abrieb.
- 1 UV = 100 mm, Riefen und Bürstspuren laufen entlang U.
- Lange Rohre: `tube` und `rev` teilen gerade Stücke über 70 mm selbst. Große ebene Böden mit dunklem Rand (Schriftfelder) selbst unterteilen, sonst zieht die Verschattung Zacken.
- Bild zum Vergleich mit dem Foto: `game/dev/foto_studio.gd`. Alle Werkstoffe als Kugeln: `game/dev/material_kugeln.gd`. Spiegelungssonde: `game/dev/sonde_test.gd`.

**Abziehbilder:** `p.add(g,'lack',dict(uv2=funktion))` legt Tank und Deckel in den Atlas `tex/dekor_<id>.png` (526 × 526 mm). S-Reihe: `moped_tex.dekor('dekor_s50.png',tank='S50',deckel='S50',zeile='3-GANG · 50 ccm')`. Andere Formen brauchen einen eigenen Zweig.

## 4. Auspuff und Krümmer

`Abgas(HDR, WEGE, halter, PORT)`: `HDR` = Punkte vom Auslass bis zum Flansch. `WEGE` = ein Weg je Auspuff, erster Punkt immer `HDR[-1]`.
Schlüssel: stock, sport, resonanz, doppel (+ `_links`, `_bruecke`), hoch, kurz, titan, flammen. Durchmesser, Nähte, Farben, Töpfe und Nieten kommen von selbst.
`halter(art,bahn,x,r)` liefert den Träger vom Rahmen zur Schelle. Mit `art=='_spule'` liefert er die Zündspule: `(P, Endpunkt, Richtung)`.
Freiraum prüfen: Raste, Bremshebel, Ständer, Federbein, Kettenkasten, Blinker. Der dickste Bauch hat rund 58 mm Radius.

## 5. Knoten und Marker

- Serienteile, die man tauschen kann, sind eigene Knoten: `<slot>__stock` für griffe (`__l/__r`), fussrasten (`__l/__r`), tacho, ruecklicht, blinker (`__vl/__vr/__hl/__hr`), gepaeck.
- `kennzeichen__stock` kommt aus `teile.glb`. Es sitzt am Marker `anb_kennzeichen`: 85 mm über der Unterkante des Schutzblechs, auf der Blechoberfläche. Der Halter ragt 40 mm nach hinten, die Schildmitte liegt 51 mm höher.
- `kennzeichen__stock__arm` ist nur zu sehen, wenn das Schutzblech gekürzt ist. Dann gilt `anb_kennzeichen__kurz` / `__enduro`.
- Marker mit Endung `__<variante>` gelten nur bei dieser Variante von lenker, auspuff, kruemmer, sitzbank oder kotfluegel.
- Marker drehen sich mit: −Z = vorn (bei Licht und Auspuff: Strahlrichtung), +Y = oben. `anb_tacho` und `speedo` liegen in der Zifferblattebene.
- Vorn gehört alles unter `steer`: Lampe, Tacho, vordere Blinker, Griffe, `ik_hand_*`.
- Langschwinge (Schwalbe, Star, Habicht): `steer` → `swing_f` (Ursprung Schwingenlager) → `wheel_f`. `fork_lower` bleibt leerer Knoten unter `steer`. Federbeine `daempfer_f__l/r` mit `__u` und `__f`; `shock()` aus der Lib liefert sie.
- Die Feder (`__f`) muss am Ursprung beginnen und nach unten zeigen, `__u` hat seinen Ursprung im unteren Auge. Sonst springt das Federbein.

## 6. Befehle

```bash
export OMP_NUM_THREADS=2
python3 blender/moped_s51.py --bild=heck,abgas --v=auspuff:hoch,kotfluegel:kurz --teile=frame,auspuff --out=/pfad/bild_   # Schnellbild, etwa 10–60 s
python3 blender/moped_s51.py --loecher             # sucht verkehrt herum gebaute Flächen, etwa 1,5 min. Über 0,5 cm2 immer beheben
nice -n 10 python3 blender/moped_s51.py            # GLB backen, etwa 1 min
nice -n 15 python3 blender/moped_render.py s51 --bild=v34,motor --out=/pfad/s51_   # schoene Bilder mit Blender aus dem fertigen GLB, etwa 1-4 min je Bild (--ort=strasse, --farben=lack:#7a1512)
tools/import.sh                                    # danach immer
godot --headless --path game --script res://dev/moped_studio.gd -- --pruefen --bike=s51        # Vertrag + jede Katalog-Variante
tools/run.sh 1200x800 --script res://dev/moped_studio.gd -- --bike=s51 --serie=auspuff:hoch+kurz+titan --bilder=abgas --out=/pfad/x_
```

Ansichten im Studio: rechts links vorn34 heck34 heck heckl heckn abgas abgasl endtopf kruemmer motor cockpit … (Tabelle `A`). `--glut=1` zeigt den glühenden Krümmer.
Reihenfolge beim vollen Backen: `moped_tex.py`, `moped_teile_tex.py`, `moped_<id>.py`, `moped_teile.py`, `tools/import.sh`.

## 7. Fallen

1. **Fotos lügen.** Teile, die vor der Mittelebene liegen, sind im Foto größer. `RP(y,z,x)` in `moped_s51.py` rechnet das heraus. Erst Radstand und Raddurchmesser eichen, dann messen.
2. **Verkehrte Flächen:** Godot zeigt nur Vorderseiten, das Schnellbild zeigt beide. Ein verdrehtes Teil ist dort da und im Spiel weg. `--loecher` findet es. Regel für `rev`/`lathe`: Profil unten in der Mitte anfangen, nach außen, dann hoch. Innenwände und Mündungen: `.flip()`. Offene Schalen (Lampenmaske) brauchen eine eigene Innenseite.
3. **`node(..., lambda v=v: …)`**: ohne `v=v` bekommen alle Varianten die letzte Form.
4. **Reifen, Felge, Scheibe** drehen sich. Nichts Festes unter `wheel_*` hängen.
5. **Bremsplatten und Sattel** gehören unter `fork_lower` / `swingarm`, nicht ans Rad.
6. **`@cached`** sieht nur Quelltext und Argumente. Wer eine globale Zahl ändert, die in der Funktion benutzt wird, muss `/tmp/moped_cache` leeren.
7. **`import`** eines Moped-Moduls darf nichts bauen. Schwere Arbeit nur in Funktionen, `moped_tex.py` und `moped_teile.py` importieren das Modul.
8. **Kein Name fest einbauen.** `bike_visual.gd` findet alles über Knotennamen. Was fehlt, fällt still auf `stock` zurück: `--pruefen` zeigt es.
9. **Dreiecke:** Serie rund 265 000 beim S51, ein Extrateil höchstens 40 000. Teuer sind Text, Schrauben und Schweißnähte.
10. **Schnellbild ist nicht Godot.** Anlauffarben, Gewebe, Carbon und Lack sieht man erst im Studio.
