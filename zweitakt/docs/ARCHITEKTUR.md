# ZWEITAKT: HEIMSHEIM – Bauplan

> **Wichtig: Ganz unten stehen „ERWEITERUNG 1“, „ERWEITERUNG 2“, „ERWEITERUNG 3“, „ERWEITERUNG 4“, „ERWEITERUNG 5“ und „ERWEITERUNG 6“ mit neuen Wünschen des Auftraggebers. Sie gelten vor allem anderen – unbedingt mitlesen und umsetzen.**

Open-World-Mopedspiel (Windows-EXE) in **Godot 4.7.2 Forward+ (Vulkan)**. Heimsheim (71296, Enzkreis) wird aus amtlichen
Vermessungsdaten 1:1 nachgebaut. Grafik-Messlatte: **MX Bikes / moderne PC-Rennspiele**. Fahrgefühl: glaubwürdige Zweirad-Physik,
aber mit übertriebenen Wheelies, Flips und Tricks. Start mit einer serienmäßigen Simson S51, Geld verdienen, Teile kaufen,
Schwalbe KR51/2 beim Händler im Finkenweg kaufen. Der Spieler fährt allein, auf dem Moped
ist nur ein Platz (Ware kommt auf den Gepäckträger). Alle sichtbaren Texte **Deutsch, einfache Sprache, Du-Form**.

## Regeln für alle Module
1. Nur Dateien im eigenen Bereich anlegen/ändern (Tabelle unten). Braucht ihr etwas von anderen: über `Events`/`Geo`/`Game` oder im Abschlussbericht melden.
2. **Kein `class_name`** – immer `preload("res://...")`. GDScript statisch typisieren, wo es Tempo bringt. Tabs zum Einrücken.
3. Schwere Vorarbeit offline (Python/Blender/headless Godot) nach `game/baked/` (nicht im Git, wird durch `tools/bake_all.sh` neu erzeugt). Laufzeit-Schleifen über >100k Elemente in GDScript vermeiden.
4. Skripte: `tools/run.sh` (Rendern mit Software-Vulkan, max. 2 gleichzeitig, wartet selbst), `tools/import.sh` (nach neuen Assets; gesperrt), `tools/check.sh [res://…]` (Syntax). Niemals `godot --import` oder den Editor direkt starten. Der Rechner hat 4 Kerne/15 GB für ~8 Leute: `--sys=` auf das Nötige begrenzen, 1280x720, wenige Frames, mehrere Bilder pro Lauf (`--shots=`).
5. **Jedes sichtbare Ergebnis per Screenshot rendern, mit Read ansehen, ehrlich kritisieren, verbessern – mehrere Runden.** „Kompiliert“ reicht nicht. Software-Rendering ist langsam (1–10 s/Bild), das ist normal.
6. Bodenplatte (0.2): „hoch“ = 90+ Bilder/s auf RTX 3060 Ti bei 2560×1440, „mittel“ = 60 auf GTX 1660/RTX 3050 bei 1920×1080, „niedrig“ = eingebaute Grafik. SDFGI, SSIL und SSR nur in „ultra“ (nur von Hand wählbar). Grafikspeicher höchstens 3 / 2,2 / 1,5 GB. **Automatik ist Standard** (`settings.stufe_auto`): `core/regler.gd` rechnet, `core/startklar.gd` misst und stellt um (Auflösung → einzelne Effekte → Stufe; bei langsamem Prozessor Verkehr, Schattenweite, Gras statt Auflösung). Nach einer Störung (Aufnahme, Download) springt der Regler von selbst zurück auf `heim`, die Stufe, die zur Karte passt; `heim` und `hoechste` kommen bei jedem Start frisch aus der Schätzung. Prüfen: `dev/test_startklar.gd`. Bildgrenze ab Werk `fps_grenze = -1` (passend zum Bildschirm, rechnet `Startklar.grenze`). Der Ladeschirm wartet auf `Startklar.vorgezeichnet()`, höchstens 120 s. Module nehmen die Stufe aus dem Wert von `graphics_changed`, nicht aus `settings.preset`: Bei langsamem Prozessor bekommt die Stadt eine kleinere Stufe als das Bild (`Startklar.nur_welt`). Umstellen kommt mitten in der Fahrt vor und darf nicht hängen. Wer Verkehr dosiert, nimmt `Startklar.verkehr` mal. Was erst in der Fahrt auftaucht (Shader, Teilchen, Figuren), gehört in die Liste von `core/vorzeichnen.gd`; Nachweis `dev/test_vorzeichnen.gd` (0 Fassungen zu spät). **Falle:** `RenderingServer.directional_/positional_soft_shadow_filter_set_quality` werfen in Godot 4.7 bei jedem Aufruf alle übersetzten Shader weg, auch mit gleichem Wert (`decals_set_filter` und `light_projectors_set_filter` nur bei neuem Wert) – im Spiel nur über `sky.gd _schattenfilter`. Karten mit wenig Speicher laden die Stadtbilder halb so groß (`core/bilder_klein.gd`). Sichtbare Dreiecke < 5 Mio, Zeichenaufrufe < 2500. LODs (`ImporterMesh.generate_lods`), `visibility_range_*`, MultiMesh, Occlusion nutzen. Qualitätsstufen auf `Events.graphics_changed(preset)` reagieren: `niedrig|mittel|hoch|ultra`.
7. Fremdmaterial nur CC0/eigene Arbeit: polyhaven (`tools/fetch_assets.py`), ambientcg, blender.org human-base-meshes. Quelle in `docs/QUELLEN.md` anhängen (nur eigene Zeilen anfügen).
8. Kein Git-Commit/Push – macht die Leitung.
9. API-Fragen zu Godot 4.7: Klassenreferenz als XML unter `/tmp/claude-0/s/774785565310/scratchpad/gdoc/doc/classes/*.xml` (grep!). Nicht raten.
10. Keine echten Privatpersonen, keine Hausnummern mit „Dealer“ o. ä.; Händler heißt „Zweirad-Händler, Finkenweg“.

## Koordinaten
x = Ost, y = hoch (Meter über 380 m NN), z = Süd. Welt: x ∈ [-1536, 1536], z ∈ [-2048, 2048]. UTM32: E = x + 489936, N = 5406748 − z.
Blender-Modelle: **+Y = vorwärts, Z = hoch** → glTF-Export (+Y up) → in Godot vorwärts = **−Z**. Maßstab Meter.
Wichtige Orte (x, z): Marktplatz ≈ (15, 975) · Schleglerschloss (-102, 846) · Stadtkirche (-56, 894) · Graevenitz'sches Schloss/Rathaus (-91, 817) · Zehntscheune (-38, 803) · Feuerwehr (632, 807) · McDonald's (489, -1212) · Esso (412, -1208) · Kreisverkehr davor ≈ (480,-1135) · A8-Brücke über L1134 ≈ (470,-1708) · JVA ≈ (-178,-1408) · Händler Finkenweg ≈ (-270, 1240) · Lidl (-222, 363) · dm (-155, 499) · Edeka (-206, 428).

## Daten (`game/data/`)
- `height.r32` Float32 1537×2049 (Zeile = z Nord→Süd, Spalte = x), 2-m-Raster, schon minus 380. Zugriff `Geo.height(x,z)`.
- `map.json`: `nodes[[x,z]]`, `roads[{k:highway-Klasse,w:Breite,p:[Knoten],n:Name,r:Ref,o:Einbahn(1/-1),l:Spuren,v:Tempo,b:Brücke,t:Tunnel,j:Kreisel,s:Gehweg 0 kein/1 links/2 rechts/3 beide,f:Belag 0 Asphalt/1 Pflaster/2 Schotter/3 Erde,sv:service-Art,pr:privat}]`, `areas[[Art,[[x,z]..]]]` (P Parkplatz, W Wasser, S:sport, Y Spielplatz, F Wald, A Acker, M Wiese/Streuobst, O Solar, J JVA, C Friedhof), `pois[[Name,Art,x,z]]`, `addr[[Straße,Nr,x,z]]`, `lines[[Art,Höhe,[[x,z]..]]]` (wall, fence, hedge, guard_rail, retaining_wall, gantry, stream…), `pts[[Art,x,z,…]]` (bus_stop, crossing, give_way, traffic_signals, bench, fountain, city_limit, sign:…), `cars[[x,z,yaw]]` (3126 aus Oberflächenmodell erkannte Autos 2019; Fehlalarme möglich).
- `buildings_meta.json` je Gebäude: `i` Index, `f` ALKIS-Funktion (1010 Wohnhaus, 2463 Garage, 2723/2721 Scheune/landw., 2112/2111 Gewerbe, 2140 Halle, 3041 Kirche, 3072 Feuerwehr, 2081 Gaststätte, 3021 Schule …), `c` Mitte, `y` Bodenhöhe, `h` Höhe, `a` Fläche, `p` Umriss, `poi`, `adr`.
- `buildings.bin` LoD2-Geometrie (Format siehe Schreibcode Ende von `tools/buildings.py`; gleiche Reihenfolge wie meta): je Gebäude Wände (Typ 0), Flachdach (1), Schrägdach mit 42 cm Überstand (2) inkl. echter Dachfarbe aus Luftbild; Vertices int16 cm (x, y, z) relativ zu (ox, gz, oz); y im Header absolut, d. h. minus 380 rechnen.
- Rohdaten (nur zum Backen, nicht im Repo) unter `S=/tmp/claude-0/s/774785565310/scratchpad`: `$S/out/dgm.npy`, `dom.npy` (1 m, 4096×3072, Zeile 0 = Nord, absolute Höhe), `chm.npy` (Bewuchs-/Objekthöhe ohne Gebäude), `exg.npy` (Grünindex), `bm.npy` (Gebäudemaske), `$S/dop/t_{i}_{j}.jpg` Luftbild 0,25 m (i = Ost 0..5, j = Nord 0..7 von Süden, 512-m-Kacheln 2048²), `$S/osm/osm.json`, `$S/old/public/data/{trees,bushes}.bin.gz`, `$S/old/public/data/mask.png`, farblich angeglichene Kacheln `$S/old/public/data/ortho/{i}_{7-j}.webp`. `$S/tools/crop.py E N radius out.png` schneidet Luftbilder aus (zum Anschauen!). Farbangleich Nord/Süd siehe `corr()` in `tools/ground.py`. `trees.bin`: 4 Blöcke x u16 (÷20 m, ab West), z u16 (÷16 m, ab Nord), Höhe u8 (÷5 m), Typ u8 (1 = Nadel).

## Kern (fertig, Leitung)
Autoloads `Events` (Signale, `scripts/core/events.gd`), `Geo` (Karte/Höhen/Straßensuche, `geo.gd`), `Game` (Spielstand/Katalog/Einstellungen, `game.gd`). `scripts/world/world.gd` lädt Systeme mit `func build(world)` (await erlaubt) und optional `func stream(cam_pos)`. `scripts/bike/bike_state.gd` = Momentaufnahme eines Mopeds. **Vor Arbeitsbeginn alle fünf lesen.** Screenshot-Werkzeug `game/dev/shot.gd`.
Physik-Ebenen: 1 Boden (Gelände, Straße, Bordstein, Brücken), 2 Statisch (Gebäude, Mauern, Stämme, Masten), 3 lose Teile, 4 Fahrzeuge, 5 Moped, 6 Ragdoll. Collider tragen `set_meta("surface", "asphalt|cobble|concrete|grass|gravel|dirt|forest|metal")`. Beim Gelände liefert `Game.world.sys.ground.surface(x, z) -> String` die Art.

## Moped-Modell-Vertrag (`game/assets/models/mopeds/{s51,schwalbe}.glb`)
Knoten: `frame` · `steer` (Ursprung auf Lenkachse, lokale Y = Lenkachse) → `fork_lower` (gleitet entlang lokaler Y um +susp_f) → `wheel_f` (dreht um lokale X) · `swingarm` (Ursprung Schwingenlager, dreht um X) → `wheel_r` · `kickstand`, `kickstarter`, `gear_lever`, `brake_pedal`.
Leere Marker: `ik_seat`, `ik_hand_l`, `ik_hand_r` (unter `steer`), `ik_foot_l`, `ik_foot_r`, `ik_pass_seat`, `ik_pass_foot_l/r`, `ik_pass_hand_l/r`, `fx_exhaust`, `light_head` (unter steer), `light_tail`, `cam_fp` (Helmkamera), `speedo`.
Tuning-Varianten: Knoten `<slot>__<variante>` (genau einer je Slot sichtbar). Materialnamen: `lack`, `lack2`, `chrom`, `motor`, `gummi`, `sitz`, `felge`, `glas`, `licht_vorn`, `licht_hinten`, `blinker`, `tacho`.
`scripts/bike/bike_visual.gd`: `func setup(bike_id: String, cfg: Dictionary)`, `func update_state(st, dt)`, `func marker(name) -> Node3D`. Auch in Garage/Menü/Multiplayer ohne Physik nutzbar.

## Teile-Slots und Varianten (Katalog `game/data/parts.json`)
Slots → Varianten (Variante = `visual` im Teil; „—“ = unsichtbar, nur Werte):
`zylinder`: stock, 60, 70, 90, 125 · `kolben` — · `kurbelwelle` — · `vergaser`: stock(16N1), 19, 21, 28 · `luftfilter`: stock, sport · `auspuff`: stock, sport, resonanz, doppel · `zuendung` — · `kupplung` — · `getriebe` — (4-Gang, 5-Gang) · `ritzel` — · `kette` — · `reifen`: strasse, gelaende, slick · `felgen`: stock(Chromspeichen), schwarz, alu, gold · `gabel`: stock, sport, · `daempfer`: stock, sport, offroad · `bremsen`: stock(Trommel), renn, scheibe · `lenker`: stock, enduro, stummel · `sitzbank`: stock, hoecker, lang · `scheinwerfer`: stock, led, maske · `spiegel`: stock, sport, ohne · `kotfluegel`: stock, kurz, enduro · `extra`: ohne, nitro · `unterlicht`: ohne, blau, rot, gruen, lila · `lack`/`lack2` über `colors`.
```json
{"bikes":{"s51":{"name":"Simson S51","year":1980,"price":0,"desc":"…","base":{…Physikwerte…},"stock":{"zylinder":"zyl_stock",…},"colors":{"lack":"#7a1f1c","lack2":"#1a1a1a","felge":"#d0d0d0","sitz":"#151515"}},"schwalbe":{…,"price":2400}},
 "slots":[{"id":"zylinder","name":"Zylinder","group":"Motor","desc":"einfach erklärt"}],
 "parts":[{"id":"zyl_70","slot":"zylinder","name":"70er-Zylinder","desc":"Mehr Hubraum = mehr Kraft.","price":420,"fits":["s51","schwalbe"],"visual":"70","level":2,"needs":[],"mods":{"ccm":70,"power":1.5,…}}]}
```
`Game.config()` = `{bike, parts:{slot:part_id}, colors:{lack:"#rrggbb",…}}`; Besitz `Game.state.owned[bike][part_id]=true`. Nach Änderungen `Events.bike_config_changed.emit()`.

## Bike-Szene (`scripts/bike/bike.gd`, extends Node3D bzw. RigidBody3D)
`func setup(cfg)`, `var st` (BikeState), `func teleport(pos: Vector3, yaw: float)`, `func reset_upright()`, `func set_input_enabled(b)`, `func add_impulse(v)`; bindet – falls vorhanden – `bike_visual.gd`, `rider.gd`, `engine_audio.gd`, `bike_fx.gd` und ruft deren `update_state(st, dt)`. `var remote := false` → folgt nur Netzdaten (`apply_remote(st)`).
`scripts/bike/rider.gd`: `func setup(kind: "fahrer", visual)`, `func update_state(st, dt)`, `func ragdoll(on: bool, velocity: Vector3)`, `func emote(name)`.
`scripts/audio/engine_audio.gd`: `func setup(bike_id, cfg)`, `func update_state(st, dt)`. `scripts/fx/bike_fx.gd`: ebenso.
`scripts/bike/dyno.gd`: `static func curve(cfg) -> Array[Vector3]` (Drehzahl, PS, Nm), `static func stats(cfg) -> Dictionary` (ps, nm, vmax, gewicht, wheelie, grip …) für die Werkstatt.
`scripts/camera/camera_rig.gd`: `func follow(bike)`, `var mode` in verfolger|nah|helm|kino|frei, `func shake(a)`.

## Eingaben (Aktionen legt `scripts/core/input_setup.gd` an – Physik-Modul)
`gas`(W/↑/RT) `bremse`(S/↓/LT, im Stand rückwärts) `links` `rechts` (A/D/←/→/Stick) `kupplung`(Umschalt/LB: Gas + loslassen = Wheelie, dazu `bremse` = Stoppie) `gewicht_hinten`(Strg/A) `gewicht_vorn`(C) `vorderbremse`(Leertaste/B, normale Vorderbremse, keine Stoppie-Taste) `hoch`(E) `runter`(Q) `nitro`(N/RB) `hupe`(H) `licht`(L) `kamera`(V) `reset`(R) `interagieren`(F/Y) `trick1..3`(1,2,3) `karte`(M) `pause`(Esc) `foto`(P) `handbremse`(X).

## Zuständigkeiten
| Modul | Dateien |
|---|---|
| boden | tools/bake_ground.py, game/scripts/world/ground.gd, game/shaders/ground_*.gdshader, game/dev/bake_ground.gd |
| gebaeude | tools/bake_buildings.py, blender/fenster.py, game/scripts/world/buildings.gd, game/shaders/bld_*.gdshader, game/dev/bake_buildings.gd |
| natur | blender/baeume.py, tools/bake_nature.py, game/scripts/world/nature.gd, game/shaders/veg_*.gdshader, game/assets/models/natur/ |
| wahrzeichen | blender/wahrzeichen.py, game/scripts/world/landmarks.gd, game/assets/models/wahrzeichen/ |
| kleinkram | blender/kleinkram.py, tools/bake_props.py, game/scripts/world/props.gd, game/shaders/prop_*.gdshader, game/assets/models/kleinkram/ |
| mopeds | blender/moped_*.py, game/assets/models/mopeds/, game/scripts/bike/bike_visual.gd, game/shaders/moped_*.gdshader |
| figuren | blender/figuren.py, game/assets/models/figuren/, game/scripts/bike/rider.gd |
| physik | game/scripts/bike/{bike,engine,dyno,crash}.gd, game/scripts/core/input_setup.gd, game/data/parts.json, game/dev/test_physik.gd |
| audio | tools/synth_audio.py, game/assets/audio/, game/scripts/audio/*.gd |
| leben | blender/autos.py, game/assets/models/autos/, game/scripts/life/*.gd |
| himmel_fx | game/scripts/world/sky.gd, game/scripts/fx/*.gd, game/scripts/camera/*.gd, game/shaders/{sky,fx,post}_*.gdshader |
| ui | game/scripts/ui/*.gd, game/scripts/career/*.gd, game/assets/ui/, game/shaders/ui_*.gdshader |
| missionen_netz | game/scripts/missions/*.gd, game/scripts/net/*.gd |
| installer | installer/ (Launcher), tools/{make_installer.sh,ablage.py} |
| Leitung | game/scripts/core/*, main.gd, world.gd, project.godot, export |

## ERWEITERUNG 1 – Wunsch des Auftraggebers (gilt VOR älteren Auftragstexten und vor den Abschnitten oben)
Wörtlich: „andere Modelle, individuelle Tuningteile und Tuning mit Garage usw., Sachen womit man Geld verdienen kann, der Simson-Kennzeichenhalter richtig, die Schwalbe, und wirklich krasse Sachen mit Krümmer und Aussehen-Tuning“. Also: mehr Mopeds, sehr viel mehr sichtbare Teile, viele Wege zu Geld.

### Mopeds (`bikes` im Katalog, je ein `game/assets/models/mopeds/<id>.glb`)
`s51` (Start) · `schwalbe` KR51/2 · `s50` S50 B2 · `s51e` S51 Enduro · `star` SR4-2 · `habicht` SR4-4 · `sr50` Roller SR50. Der Händler zeigt ALLE Mopeds aus dem Katalog (keine „Bald mehr“-Karten für diese), sortiert nach Preis; fehlt das GLB noch, wird das Moped ausgeblendet. Weitere Mopeds müssen nur Katalog-Eintrag + GLB brauchen – nirgends Moped-IDs fest einbauen.
Vorderrad-Langschwinge (Schwalbe, Star, Habicht): Knoten `swing_f` (Ursprung Schwingenlager, Kind von `steer`, dreht um lokale X) → `wheel_f`; `fork_lower` ist dann ein leerer Knoten. Federbeine vorn `daempfer_f__l/r` (Ursprung oben) mit Kindern `…__u` (unteres Auge) und `…__f` (Feder), gleiche Mechanik wie `daempfer__*`. `bike_visual.gd` dreht `swing_f` so, dass die Achse um `susp_f` steigt. Wer es zuerst braucht, baut es ein; wer später kommt, benutzt es.

### Neue Slots (zusätzlich zu oben; Werkstatt baut ihre Liste IMMER aus `slots`/`parts` des Katalogs, Gruppen aus `group`)
| Slot | Varianten (`visual`) | Ort |
|---|---|---|
| `kruemmer` | stock (28 mm Chrom), sport (32 mm Edelstahl, Schweißnähte), renn (36 mm konisch, blau-gold angelaufen), titan (Regenbogen-Anlauffarben), hitzeband (umwickelt) | im Moped-GLB |
| `auspuff` (mehr) | + hoch (hochgelegt), kurz (kurzer Brülltopf), titan (Resonanzbirne Titan + Carbon-Endtopf), flammen (offenes Rohr mit Flammenzünder) | im Moped-GLB |
| `kennzeichen` | stock (ECHTER Simson-Halter, siehe unten), kurz, seitlich, heck (unter der Bank), ohne | teile.glb |
| `ruecklicht` | stock, eckig, led | teile.glb (stock im Moped-GLB) |
| `blinker` | stock, mini, lauflicht, ohne | teile.glb (stock im Moped-GLB) |
| `gepaeck` | stock, ohne, sissybar, koffer, lieferbox | teile.glb (stock im Moped-GLB) |
| `verkleidung` | ohne, windschild, cockpit, voll, bugspoiler | teile.glb |
| `spoiler` | ohne, klein, riesig | teile.glb |
| `griffe` | stock, sport, chrom | teile.glb (stock im Moped-GLB) |
| `fussrasten` | stock, alu, renn | teile.glb (stock im Moped-GLB) |
| `buegel` | ohne, chrom, schwarz | teile.glb |
| `tacho` | stock, digital, drehzahl | teile.glb (stock im Moped-GLB) |
| `deko` | ohne, fuchsschwanz, fahne, antenne, wuerfel | teile.glb |
| `extra` (mehr) | + turbo. Rakete, Düse, Hüpf-Zylinder und der Riesen-Spoiler sind seit 0.2.1 aus dem Katalog raus; wer sie im Spielstand hat, bekommt den ganzen Kaufpreis aus 0.2 zurück und sieht das beim Losfahren (`game.gd ENTFALLEN`). Ebenso die Freischaltungen der E Ride: SPORT fährt ab Werk 80, RACE ist frei, es gibt dafür nichts mehr zu kaufen | teile.glb |
| `hupe` | — (nur Ton: stock, mehrklang, lkw, ente, sirene) | — |
| `design` | ohne, streifen, doppelstreifen, flammen, blitz, karo, camo, rallye, rost, neon, carbon, heimsheim | Textur über `lack` (UV2) |

**Krümmer/Auspuff:** Alle `kruemmer__*` laufen vom Zylinder-Auslass bis zum gemeinsamen Punkt `flansch` (Marker), alle `auspuff__*` beginnen genau dort. Dadurch passt jeder Krümmer zu jedem Auspuff. `doppel` hat sein Y-Stück im Auspuff. `fx_exhaust__<variante>` je Auspuff.
**Anbauteile-Bausatz `teile.glb`:** Knoten `<slot>__<variante>`, Ursprung = Befestigungspunkt, −Z vorwärts. Montage an Markern des Mopeds: `anb_kennzeichen` (Kotflügelspitze hinten, Blech-Oberseite), `anb_kennzeichen_seite` (linkes Schwingenende), `anb_ruecklicht`, `anb_blinker_vl/vr/hl/hr`, `anb_gepaeck` (Trägerbasis hinter der Bank), `anb_verkleidung` (unter `steer`, Lampenmitte), `anb_verkleidung_rahmen` (Lenkkopf, fest), `anb_bug` (unter dem Motor), `anb_spoiler`, `anb_griff_l/r`, `anb_raste_l/r`, `anb_buegel`, `anb_tacho`, `anb_deko`, `anb_extra`. Jedes Moped-GLB liefert diese Marker; Serienteile heißen `<slot>__stock` im Moped-GLB und verschwinden bei anderer Variante. Regie: `game/scripts/bike/bike_anbau.gd` (`func setup(visual: Node3D, cfg: Dictionary)`, `func update_state(st, dt)`), aufgerufen aus `bike_visual.gd`.
**Kennzeichenhalter richtig:** Vor dem Bauen echte Fotos vom Heck einer S51/S50/Schwalbe ansehen (Suche „Kennzeichenhalter Simson S51“, „Rücklichthalter S51“). Blechhalter mit Sicken und Schrauben am hinteren Kotflügel, in der echten Lage zu Rücklicht und Blinkern, NICHT am Gepäckträger klebend. Versicherungskennzeichen echt: 101 × 130 mm, oben drei Ziffern, unten drei Buchstaben, Farbe je Jahr (schwarz/blau/grün), Jahreszahl klein, leicht gewölbtes Blech mit geprägter Schrift. Ab 60 cm³ wahlweise großes Motorrad-Kennzeichen (zweizeilig, „PF ZT 71“).

### Konfiguration (`Game.config()`)
`{bike, parts:{slot:part_id}, colors:{lack,lack2,felge,sitz,rahmen,motor,feder,finish:"uni|metallic|perl|matt"}, design:{farbe:"#…",farbe2:"#…"}, kennzeichen:{text:"071 ZWT",farbe:"blau"}, startnummer:""}`. Alle neuen Schlüssel sind freiwillig (alte Spielstände müssen laufen; fehlende Slots = Serienteil aus `stock`). Werkstatt: Kennzeichen-Text (3 Ziffern + 3 Buchstaben, Schimpfwort-/NS-Kürzel-Sperrliste) und Startnummer eingeben, Farben je Bereich, bis zu 5 eigene „Looks“ speichern/laden (`Game.state.looks[bike]`), „Zufalls-Look“.

### Geld verdienen – Modul `jobs` (`game/scripts/jobs/*.gd`)
`jobs.gd` (Node; `func build(world)`): `board() -> Array[Dictionary]` {id,art,titel,text,lohn,km,zeit,schwer,ort:Vector2}, `accept(id) -> bool`, `cancel()`, `current: Dictionary`, `level`/`ruf`, Signale `changed`, `finished(id, lohn, sterne)`. `markt.gd`: `offers()`, `buy(id)`, `sell_part(bike, part_id)`, `sell_bike(bike)`, `wracks()`. `kunden.gd` (Kundenaufträge in der eigenen Werkstatt): `orders()`, `check(order_id) -> Dictionary`, `deliver(order_id)`. `marker.gd`: `static func make(art: String, farbe: Color, text: String) -> Node3D` – auch für Missionen benutzen, siehe „Ziele und Marken“.
Arten: Lieferdienst (Pizza, Döner, Burger, Brötchen früh morgens, Zeitung, Pakete, Getränke zum Feuerwehrfest), Kundenaufträge („mach mein Moped 10 PS stark“), Gebrauchtmarkt (Teile + Wracks kaufen, reparieren, teurer verkaufen), Scheunenfunde, Wettrennen/Wheelie-Wetten um Spielgeld, Sponsoren, Fotojob, Tagesaufträge mit Serienbonus, eigene Zweirad-Werkstatt mit kleinem Einkommen. Missionen-Modul behält Story, Rennen, Stunts, Torte und Pommes, Flucht; wiederholbare Lieferjobs gehören zu `jobs`.
UI: **Handy** (Taste `handy` = T, Steuerkreuz hoch) mit Apps Jobs, Markt, Karte, Nachrichten, Konto (Einnahmen/Ausgaben), Mopeds; ruft die APIs oben auf, falls die Dateien da sind. Kundenaufträge zusätzlich als Pinnwand in der Werkstatt.
**Ziel und freiwillige Missionen (0.2, gilt vor älteren Texten):** Nichts startet von selbst, nichts sperrt Mopeds, Teile, Orte, Geld oder Multiplayer. Ein neues Spiel ist freie Fahrt (`missions.start_story()` zeigt nur einen Hinweis). Einstellung `Game.settings.tipps` = `an | selten | aus`.
Wer etwas annimmt, bekommt sofort ein Ziel: `current`/`mission_started` bringt `ziel: Vector2` (Vector2.INF = geht überall), `ziel_name`, `strecke`, `rest_m` (Meter auf der Straße), `farbe`, `symbol`. Den Weg sucht nur `jobs/weg.gd` (`takt(hier, ziel, dt)`; neu nur nach Abbiegen, höchstens alle 2,5 s). Fehlt `strecke`, sucht das HUD selbst. Eigenes Ziel: `hud.setze_ziel(ort, name)`, Vector2.INF löscht. Zeile oben: `ui/orte.gd hin(name)`. Missionen, die weit weg angenommen werden, beginnen mit der Anfahrt (`typ = "anfahrt"`, keine Uhr).
Abbrechen geht immer und kostet nichts: `handy_api.tu("abbrechen")` für Auftrag, Mission und Wette, `handy_api.laeuft()` sagt, was läuft. `mission_ended` hat dann `abgebrochen = true`. Danach darf nichts übrig sein (Marken, Gegner, Uhr, Streife der Mission).
**Ziele und Marken (0.2.1, gilt vor älteren Texten):** In der Welt schwebt und leuchtet nichts: keine Lichtsäulen, Symbole, Ringe, Zündkerzen, Lichttore. Ein Ziel ist ein Punkt auf der Minikarte mit Weg und dazu ein kleiner ruhiger Pfeil mit Entfernung im Bild (`ui/zielpfeil.gd`, hängt sich selbst ins HUD). Er verblasst, wenn man nah ist. `Marker.make(art, farbe, text)` bleibt der Aufruf dafür: `ziel = false` = kein Pfeil, `kegel` 1 = zwei Pylonen am Rand, 2 = Startlinie aus Kreide mit Pylonen, `fuellung(0..1)` = Fortschritt als kleiner Ring am Pfeil. Alle Marken und Tore stehen in der Gruppe `weltmarken` (Prüfstände zählen dort Reste). Streckentore (`missions/tor.gd`) sind Pylonen an beiden Fahrbahnrändern, am Ziel liegt eine Kreidelinie. Pylonen und Kreide baut `jobs/pylon.gd`.
**Geld (0.2.1):** Jeder Lohn ist Minuten × `RATE[Ruf]` in `jobs/wirtschaft.gd` (11 bis 28 € je Minute). Nur dort drehen, wenn alles schneller oder langsamer gehen soll. Richtwerte: erstes eigenes Teil nach 10 bis 15 Minuten, voller Umbau rund 6 bis 9 Stunden (S51 mit dem größten Motor am längsten), alle Mopeds über 15 Stunden. Teilepreise: bis 120 € wie in 0.2, darüber 28 % vom Rest, aber nie unter 42 % des Preises aus 0.2; der Stundenlohn ist auf rund 34 % gefallen, darum kostet kein Teil weniger Arbeitszeit als früher. `test_jobs.gd --only=wirtschaft` spielt eine Karriere durch und prüft genau das. Start mit 20 €.
Hinweise statt Gerede: Lernschritte und alles unterwegs stehen als kurzer Satz in der Auftragszeile (`current.hinweis`). Es spricht nur, wer in der Szene eine eigene Rolle hat (Feuerwehr, Edeka, Bürgerbüro, Benno, Crew).

### Zuständigkeiten (neu)
| Modul | Dateien |
|---|---|
| katalog | game/data/parts.json, game/scripts/bike/{bike,engine,dyno,crash}.gd, game/scripts/core/input_setup.gd, game/dev/test_physik.gd, game/dev/test_katalog.gd |
| teile | blender/moped_teile*.py, game/assets/models/mopeds/teile.glb, game/assets/models/mopeds/tex/{teile_*,design_*,schild_*}, game/scripts/bike/bike_anbau.gd, game/dev/teile_studio.gd |
| star_habicht | blender/moped_vogel*.py, blender/moped_star.py, blender/moped_habicht.py, star.glb, habicht.glb |
| sr50 | blender/moped_sr50*.py, sr50.glb |
| s50_s51e | blender/moped_s50.py, blender/moped_s51e.py, s50.glb, s51e.glb; nach Abschluss des S51-Kollegen auch moped_s51.py (Krümmer-Trennung, Marker) |
| jobs | game/scripts/jobs/*.gd, game/dev/test_jobs.gd |

## ERWEITERUNG 2 – Shop, Edeka, Polizei, legal oder illegal (gilt VOR älteren Auftragstexten)
Wörtlich: „mach diesen Shop viel besser und auch die Map mit Edeka und Polizei, echte Polizei, die einen verfolgt, aber nicht zu krass, das machen wir später. Also Polizei fährt halt durchs Dorf, und wenn sie sehen, dass du illegal fährst, dann verfolgen die dich. Du kannst auch entscheiden, ob du anmelden willst oder nicht, legal oder illegal fahren willst.“

### Moped-Shop („Zweirad-Händler, Finkenweg“)
Richtiger Verkaufsraum statt Bude: helle Halle mit Glasfront, ALLE Katalog-Mopeds auf Podesten mit Preisschild, Teile-Wand, Theke, Gebraucht-Ecke, Leuchtschrift, abends beleuchtet, vom Moped aus durch die Scheibe sichtbar. `game/scripts/shop/showroom.gd` (Node3D): `func build(world)`, `func open()`, `func close()`, `func show_bike(id: String, cfg := {})`, `func camera_for(id: String) -> Transform3D`, `func slots() -> Array`, `signal ready_to_show`. Das Menü (`ui/dealer.gd`) zeigt die Mopeds IN diesem Raum (Kamera fährt von Podest zu Podest), falls die Datei da ist. Funktionen: Kaufen, Farbe vor dem Kauf wählen, **Probefahrt** (2 Minuten, `shop/probefahrt.gd`: `start(id)`, `stop()`), **altes Moped in Zahlung geben**, Vergleich mit dem eigenen Moped als Balken, Angebot des Tages, Gebrauchte (aus `jobs/markt.gd`), direkt Anmelden (siehe unten).

### Karte und Orte
Edeka (Gebäude-Index 1805, Mitte (-205, 423), Vordach/Nebenbau 2215) wird wie McDonald's als eigenes Wahrzeichen nachgebaut: Fassade, Eingang, Vordach, Schriftzug, Werbepylon, Parkplatz mit Buchten, Einkaufswagen-Unterstand. Zone-id `edeka` (Snacks/Getränke kaufen, Lieferjobs starten). Zone-id `rathaus` (Anmelden) und `polizei` (Polizeiposten, (-59, 969)). Die Vollbildkarte und die Minikarte zeigen gut lesbare Symbole mit Namen mindestens für: Edeka, McDonald's, Lidl, dm, Tankstellen, Zweirad-Händler, Werkstatt, Rathaus, Polizei, Feuerwehr, Schloss, Kirche, Bäcker, Marktplatz; Filter nach Art; Klick = Ziel + Route.

### Legal oder illegal – `game/scripts/law/zulassung.gd` (statische Funktionen, Daten in `Game.state.bikes[id].zulassung`)
Der Spieler entscheidet frei, beides muss sich lohnen:
- `art`: `keine` · `versicherung` (kleines Kennzeichen, nur Serien-Leistung bis 50 cm³ und 60 km/h) · `gross` (angemeldetes Motorrad mit großem Kennzeichen; Umbauten müssen eingetragen sein).
- `status(id) -> {art, legal: bool, gruende: Array[String], bis_tag: int}` · `kosten(id, art) -> int` · `anmelden(id, art) -> bool` · `abmelden(id)` · `eintragen(id) -> bool` (TÜV-Termin für alle verbauten Teile; nach weiterem Umbau wieder nötig) · `verstoss(st, ctx) -> Array[Dictionary]` {id, text, schwere 1..3} für laufende Verstöße (kein Kennzeichen, nicht angemeldet, nicht eingetragene Umbauten, deutlich zu schnell, nachts ohne Licht, Wheelie auf der Straße, Gehweg, falsche Richtung).
- Legal: Lieferjobs mit bestem Lohn, Sponsoren, ruhiges Fahren. Illegal: keine Kosten, höhere Einsätze bei Straßenrennen/Wetten, dafür Risiko. Kein Zeigefinger, trockener Humor. Neue Karriere startet mit angemeldeter Serien-S51.
- Anmelden geht am Rathaus, beim Händler und (teurer) per Handy.

### Polizei – achtet auf die Fahrweise (0.2)
1–2 Streifenwagen fahren normal nach Verkehrsregeln durchs Dorf, halten auch mal an der Hauptstraße (`PLAETZE`, nur wo neben dem Wagen mindestens 2,8 m der eigenen Spur frei bleiben). Sie reagieren NUR auf das, was sie wirklich sehen: Sichtkegel ~110°, ~45 m (nachts weniger), freie Sichtlinie per Strahl. Aufmerksamkeit (`police.verdacht`, `Events.police_seen(0..1)`, Auge im HUD) steigt mit Fahrfehlern vor ihren Augen: zu schnell, Wheelie, Stoppie, Drift, Gegenspur, Gehweg, Wiese, rote Ampel, Vorfahrt, sehr laut, jemanden fast angefahren, ohne Licht, Rempler, Fahrerflucht. Sauber fahren baut sie ab. Fehlende Teile und Papiere führen nur selten zur Kontrolle (Würfel je Begegnung, locker unter 10 %); wer legal und sauber fährt, wird nie angehalten (Ausnahme „hart“: 2 %).
- `police.zustand` + Signal `zustand_neu(name, daten)`: ruhe → guckt (Funkgerät) → ermahnt (Lichthupe + ein Satz, 3,5 s Zeit) → haelt_an (Blaulicht, Kelle, Grund) → kontrolle oder verfolgung → verloren. Schlimmes (Schwere 3, ab 30 km/h drüber) überspringt die Ermahnung.
- Springt ein Fußgänger zur Seite, hat der Spieler nur Schuld, wenn er selbst auf ihn zufährt und dann mit mehr als 3 m/s näher als 0,95 m dort vorbeikommt, wo der Fußgänger stand (`_gesprungen`, `_beinahe`). Autos, Mitspieler, Stehen, Bremsen und Ausweichen zählen nicht.
- Kontrolle: beginnt nur in `kontrolle_beginnt(b, grund)`, endet nur in `kontrolle_endet(b, ergebnis)`. Die Streife sagt zuerst in einem einfachen Satz, warum („Du warst mit 71 in der 30er-Zone.“).
- Anhalten (< 5 km/h, 3 s) → Bußgeld nach Verstoß oder Verwarnung, Mängelkarte, weiterfahren.
- Weiterfahren → Verfolgung. Rammt nie, keine Straßensperren, kein Hubschrauber. Abschütteln: außer Sicht 18/26/38 s (locker/normal/hart; abseits der Straße oder weit weg zählt es schneller), dazu Geduld 45/90/220 s. Höchststufe 2 (hart: 5).
- Einstellung `polizei`: `aus | locker (Standard) | normal | hart`; die alten Stufen 3–5 gibt es nur bei `hart`. Wer legal und normal fährt, wird nie verfolgt.
- Erkennbares deutsches Streifenwagen-Design (silber/blau/neongelb, Blaulicht, Martinshorn), Polizisten als erfundene Figuren.

### Verkehr – Rücksicht auf das Moped (0.2)
Autos sehen das Moped immer (auch zwischen den Spuren, quer, gestürzt), halten 1,7 s Abstand, weichen aus, wenn der Bremsweg nicht reicht, schieben nie. Steht es im Weg, warten sie kurz und fahren langsam vorbei. Einsetzen nie unter 60 m neben dem Moped. Hupen nur bei: Vorfahrt genommen, Gegenspur, über 8 s grundlos blockiert, gerammt; je Auto höchstens alle 25 s, insgesamt höchstens alle 10 s. Signal `verkehr.vorfall(art, wagen)`: vorfahrt | entgegen | blockiert | ramm | rot.

| Modul | Dateien |
|---|---|
| recht | game/scripts/law/*.gd, game/dev/test_recht.gd |
| shop_edeka | blender/wz_edeka.py, blender/wz_shop.py, game/scripts/shop/*.gd, game/assets/models/wahrzeichen/{edeka,shop}*; nach Abschluss des Wahrzeichen-Kollegen auch blender/wz_haendler.py und Einträge in landmarks.gd |
| polizei_locker | nach Abschluss des Leben-Kollegen: game/scripts/life/police.gd |

### Freiflächen der Wahrzeichen
Auf den Grundstücken aus `game/assets/models/wahrzeichen/freiflaechen.json` (McDonald's, Tankstellen, Händler, Schmiede, Feuerwehr, Platz; bei neuen Orten wie Edeka/Shop Polygon ergänzen) stellen Kleinkram und Natur nichts auf. Prüffunktion: `tools/freiflaechen.py` → `belegt(x, z, rand)` / `linie_belegt(a, b)`. Einbau in `tools/bake_props.py` und `tools/bake_nature.py` durch die Leitung, sobald beide Module fertig sind; danach neu backen.

## ERWEITERUNG 3 – Geheime Werkstatt hinter dem McDonald's, kaputte Teile (gilt VOR älteren Auftragstexten)
Wörtlich: „mach die Tuning-Werkstatt hinter McDonald's, so versteckt, und McDonald's-Mitarbeiter helfen dir beim Tuning. Und dein Moped kann kaputtgehen, bestimmte Teile wie im echten Leben. Dann muss man entweder selbst Teile kaufen oder in die Werkstatt gehen beim McDonald's mit Mitarbeiter.“

### Werkstatt „SPÄTSCHICHT“ (ersetzt die „2-Takt Schmiede“ im Gewerbegebiet; dort wird nichts mehr gebaut, vorhandene Modelle dürfen innen weiterverwendet werden)
- **Eingang:** der echte kleine weiße Schuppen hinter dem Drive-in am Baumstreifen (Gebäude-Index 3614, Mitte (518, −1228), ca. 28 m², 6 m hoch). Außen unauffällig: Anlieferungstor, Paletten, Müllcontainer, Lüfter; nur kleine Hinweise (Ölfleck, Kritzelei eines Kolbens, abends orangenes Licht unter dem Tor). 2× hupen davor → Tor geht auf.
- **Innen:** Der Schuppen ist ein Lastenaufzug. Reinfahren, Tor zu, kurze Fahrt nach unten, dann der versteckte Raum (eigener Innenraum weit unter der Karte bei y ≈ −80, KEIN Loch im Gelände nötig, Versetzen im geschlossenen Aufzug unsichtbar). Unten eine richtig geile Tuning-Höhle: Hebebühne, Prüfstand-Rolle, Werkzeugwände, Motorenregal, Neon, Sofa aus Autositzen, Burger-Tabletts, alte Fritteuse als Teilewaschbecken.
- Zone-id `werkstatt` (dieselbe id wie bisher, neuer Ort) → Menü Werkstatt/Garage. Die Garage-Szene der UI nutzt den echten Innenraum: `game/scripts/shop/spaetschicht.gd` (Node3D): `func build(world)`, `func open()`, `func close()`, `func platz() -> Transform3D` (Moped auf der Bühne), `func camera_for(slot: String) -> Transform3D`, `func arbeite(slot: String, wer: String, sekunden: float)` (Mitarbeiter schraubt), `func mitarbeiter() -> Array`, `func versteckt() -> bool`.
- **Versteck:** Wer mit geschlossenem Tor drin ist, wird nicht gesucht; Streife gibt auf (`police.give_up()` falls vorhanden) – außer sie hat das Reinfahren direkt gesehen, dann wartet sie kurz draußen.
- **Mitarbeiter:** drei erfundene Leute in schlichter Arbeitskleidung mit Schürze/Kappe und Ölflecken: **Toni** (Motor, laut, übertreibt), **Jessi** (Elektrik/Vergaser, kann alles, trocken), **Olaf** (Nachtschicht-Leiter, Fahrwerk/Blech, will, dass es keiner merkt). Alle erwachsen. Sie schrauben sichtbar am Moped, geben Tipps nach dem echten Zustand/Umbau, haben Vertrauens-Stufen (durch Aufträge, Trinkgeld, Lieferjobs für den McDonald's): Rabatt, Spezialteile, Nachtschicht-Angebote (22–5 Uhr).
- Gefunden wird sie, wenn man selbst hinfährt, oder durch eine Handy-Nachricht von „Unbekannt“ nach der ersten Panne oder den ersten 200 € (`spaet.nachricht()`, nicht bei „Tipps: Aus“); davor steht auf der Karte nur „???“. Im Hauptmenü bleibt die freie Werkstatt-Ansicht.
- **Anbauen mit einem Klick (0.2, gilt vor allen älteren Texten):** Keine Schraub-Aufgabe, kein Arbeitslohn, keine Folgen durch „schlecht festgezogen“. „Kaufen & anbauen“ = Teil ist dran, Einbau-Bild ≤ 0,8 s, jeder Klick/Esc überspringt es. Pflichtteile gehen im selben Klick mit. Fertige Pakete gibt es seit 0.2.1 nicht mehr, jedes Teil wird einzeln ausgesucht. Zündung/Düse stimmen sich beim Anbauen selbst ab; Regler nur unter „Für Profis“. Vier Reiter: Umbauen, Reparieren, Prüfstand, Kunden. Rechnen: `scripts/ui/umbau.gd` (`GRUPPEN`, `kette`, `kosten`, `montiere`, `passt_dazu`, `klein_ab/dran`), Anzeige: `scripts/ui/garage.gd`, Karten: `T2.Teilkarte`. Neue Slots/Teile/Mopeds aus dem Katalog erscheinen von selbst (Gruppe aus `group`). Die Spätschicht hilft sichtbar mit und gibt mit Vertrauen Rabatt auf Teile (`spaetschicht.rabatt()`).

### Verschleiß und Pannen – `game/scripts/bike/verschleiss.gd` (Kind-Knoten am Moped)
Einstellung `verschleiss`: `aus | locker (Standard) | realistisch`. Zustand je Teil 0..1 in `Game.state.bikes[id].zustand[slot]`, alte Spielstände = alles 1.0.
- Defekte wie in echt, je mit Vorwarnung (Ton/Verhalten/Rauch), Wirkung, Notreparatur und richtiger Reparatur, mindestens: Zündkerze verölt, Kolbenklemmer, Kolbenfresser, Kurbelwellenlager, Zylinderfuß-/Kopfdichtung, Kupplung verschlissen, Kette lang/gerissen, Ritzel, Reifen platt, Speichen/Felge krumm, Gas-/Kupplungs-/Bremszug gerissen, Bremsbeläge, Gabel undicht, Dämpfer weich, Vergaser verstopft, Unterbrecher/Zündung, Birne/Rücklicht durch, Krümmer lose/gerissen, Auspuff-Halter gebrochen, Lenker/Fußraste verbogen (Sturz), Spiegel/Blinker abgebrochen (Sturz), Kennzeichen verloren (→ Polizei!).
- Ursachen nachvollziehbar: Kilometer, Vollgas/Begrenzer, Überhitzung, harte Landungen, Stürze, Burnouts, falsche Abstimmung, zu starker Motor an Serienteilen (`needs`/Belastbarkeit), Billig-/Gebrauchtteile. Gute Teile halten länger. In „locker“ geht im Schnitt höchstens alle 20–30 Minuten etwas Kleines kaputt, große Schäden nur mit deutlicher Vorwarnung oder bei grobem Unfug.
- Nie festsitzen: Notreparatur am Straßenrand (kostenlos, hält begrenzt, Leistung runter), Schieben, oder per Handy Abschleppen durch die Spätschicht (kostet etwas; bei leerem Konto anschreiben lassen).
- API: `zustand(slot) -> float`, `defekte() -> Array[Dictionary]` {id, slot, name, text, schwere, symptom}, `notreparatur(id)`, `reparieren(slot, art: "selbst"|"werkstatt") -> bool`, `kosten(slot, art) -> int`, `schaden(slot, menge, grund)`, `faktor: Dictionary` (liest die Physik: `leistung`, `aussetzer`, `kupplung`, `bremse_v`, `bremse_h`, `grip_v`, `grip_h`, `feder_v`, `feder_h`, `zieht`, `licht`, `antrieb`), Signale `defekt(d)`, `repariert(slot)`. Global zusätzlich `Events.toast`/`Events.say` für Hinweise.
- Anzeige: HUD zeigt nur bei Problemen ein kleines Symbol je Bauteil (gelb/rot); Werkstatt zeigt Zustandsbalken je Teil; Handy-App „Mopeds“ zeigt Zustand + „Abschleppen“.

| Modul | Dateien |
|---|---|
| verschleiss | game/scripts/bike/verschleiss.gd, game/data/defekte.json, game/dev/test_verschleiss.gd; nach Abschluss von `katalog` minimale Anschlüsse in bike.gd/engine.gd/crash.gd |
| spaetschicht | blender/wz_spaetschicht.py, blender/figuren_crew.py, game/scripts/shop/spaetschicht.gd, game/scripts/shop/crew.gd, game/assets/models/wahrzeichen/spaetschicht*, game/assets/models/figuren/crew_*; nach Abschluss des Wahrzeichen-Kollegen Einträge in landmarks.gd (alte Schmiede raus) |

## ERWEITERUNG 4 – Fahrgefühl: Perspektiven, Schalten, Kupplungs-Wheelie (gilt VOR älteren Auftragstexten)
Wörtlich: „man soll zwischen den Perspektiven switchen können, damit sich Wheelie usw. viel besser anfühlt. Man kann einstellen zwischen manuell und automatisch schalten. Für den Wheelie muss man, wenn das Moped nicht genug Leistung hat, eine Taste für die Clutch drücken, damit das dann hochpoppt. Bei fully tuned Bikes eher nicht, weil die viel zu viel PS haben, da geht das von allein.“

### Schalten
- `Game.settings.auto_shift` (bool, Standard true) = Automatik/Manuell, im Menü UND während der Fahrt umschaltbar: neue Aktion `schaltmodus` (Taste G; am Pad: `runter`+`hoch` gleichzeitig), Rückmeldung per Toast. Manuell: `hoch`/`runter`, Halbautomatik (Kupplung trennt beim Schalten selbst), Drehzahl-Blitz als Schalthinweis.
- `Game.settings.kupplung_echt` (bool, Standard false): nur bei Manuell; Schalten geht nur mit gezogener Kupplung, zu langsames Einkuppeln/Anfahren würgt ab.
- Automatik schaltet nie, solange die Kupplung gezogen ist, das Vorderrad oben ist oder gerade ein Kupplungs-Wheelie läuft; sie wählt für den Wheelie-Versuch bei passendem Tempo den richtigen (kleinen) Gang. Hoch schaltet sie erst, wenn der nächste Gang dort auch zieht und das Moped nicht gerade langsamer wird (enge Kurve, Berg); wird es unter Gas langsamer, geht sie früher zurück (`engine.gd`, `_automatik`).

### Wheelie (0.2.1: echtes Balancieren)
- Umgekehrtes Pendel um das Hinterrad (`bike.gd` `_wheelie`), kein Regler auf einen Winkel. W hebt und hält, loslassen senkt, `bremse` antippen = ein paar Grad runter, halten = schnell runter. Um den Kipppunkt schwebt es, etwa 12–15° dahinter fällt man nach hinten (Sturz "ueberschlag"). Voll einlenken auf einem Rad rutscht nach etwa 2,5 s weg.
- Hebt auch das Hinterrad ab (`WH_LUFT` 0,16 s, z. B. Rampe), ist der Wheelie vorbei: normaler Flug, Salto nur mit Gewicht nach hinten. Am Berg kommt der Zug dazu, den die Steigung braucht.
- Sehr starke Mopeds und E Ride werden nach 1 bis 4 s zappeliger (`WH_NERVOES`), sonst hielte sie jeder beliebig lange.
- Wie gern sie vorn hochkommt, kommt nur aus der Physik (echte Werte, kein Ausgleich je Bauform, kein `steigt` mehr): `Motor.hebt()` = Zugkraft am Hinterrad × Höhe des Schwerpunkts gegen Gewicht (Moped + 75 kg Fahrer) × Abstand des Schwerpunkts vor dem Hinterrad, abzüglich der Kraft, die Motor und Räder zum Hochdrehen selbst brauchen (`Motor.hochdrehen`). `bike.gd` (`kraft`) und Werkstatt (`Dyno.hebt`) nehmen dieselbe Funktion. Zurücklehnen = höchstens 15 cm × 75 kg (`Motor.zurueck`). Mit Werksdrossel (`schnalz` 0) geht gar kein Wheelie; `geschichte.gd` `gedrosselt(moped)` fragt das ab, Kapitel 2 zeigt dann den Stoppie.
- Benziner: Kupplung halten (Umschalt / LB) + Gas, loslassen = Schlag. Der Stoß (`_knall`) ist reine Physik: Die Kupplung gibt weiter, was sie hält, höchstens was der Reifen trägt, bis die Schwungmasse eingefangen ist. Gedrosselte Beta gar nicht, Simson in Serie ein Hopser, ab 60er mit Auspuff hält es mit Umschalt, nur mit Gas heben Rennmotor (130), 88er Beta und E Ride. Schleift die Kupplung im Wheelie, dreht der Motor erst hoch (`schleif` in `engine.gd`), sonst verhungern spitze Motoren.
- E Ride: Umschalt antippen = Wheelie-Modus an/aus (`wh_modus`). Ohne Modus hebt Vollgas in RACE das Rad 20–40°, der Fahrer hält es (`_wh == 2`); ab etwa 60 km/h bleibt es unten.
- Fahrhilfe `assist`: Leicht 1.0 (kippt nie nach hinten), Normal 0.6 (Standard), Echt 0.1. Im Mehrspieler bestimmt sie der Ersteller (Regel `assist`).
- Kennzahl `Dyno.hebt(cfg)` (1. Gang): unter 0,30 rührt sich nichts (`HOPSER`), ab 0,55 kann man oben bleiben (`HAELT`, Wetten und Wheelie-Aufgaben erst ab da), ab 1,02 reicht Gas (`Motor.GAS_REICHT`). Text dazu: `Dyno.wheelie_art(cfg)`, Grund in einfachen Worten: `Dyno.wheelie_grund(cfg)`.
- Echte Werte: `daten` und `base` je Moped sowie die Teile in `data/parts.json` sind auf belegte Werte gestellt (Gewicht fahrfertig, PS, Nm, Tempo, Übersetzung). Sollwerte der üblichen Umbauten: `dev/echte_werte.gd`; Prüfung `dev/test_katalog.gd -- --only=echt,ninja`; Messtabelle `dev/pruef_echt.gd -- --moped=s51`. Wer dort Teile ändert, muss diese Prüfung grün halten. Der alte Motor (S50, Star, Habicht) hat eigene Ritzel (`rit_a*`, `rit_h*`) und endet bei 75 cm³; alte Spielstände bekommen den Nachfolger gratis (`game.gd` `NACHFOLGER`).
- `BikeState.clutch_kick` (0..1, klingt in ~0,4 s ab) für Kamera, Ton, Rauch, Verschleiß; `BikeState.wheelie_art` ("gas" | "kupplung" | ""). Anzeige im Wheelie: Bogen in `ui/hud.gd` (`_bogen`).
- Prüfen: `dev/test_wheelie.gd` (mit nachgemachtem Fahrer, 200 und 60 ms Verzug), Tabelle: `dev/pruef_wheelie.gd -- --only=tabelle --moped=s51`.

### Stoppie (0.2)
- Umschalt halten + S (Pad: LB + LT) ab etwa 20 km/h: Hinterrad kommt hoch (15–45°) und setzt weich wieder auf, sobald eine Taste los ist. Danach löst das Loslassen der Kupplung keinen Wheelie aus. S allein = kurze, sichere Bremsung. Mit Fahrhilfe kein Überschlag, ohne geht es über den Lenker. `BikeState.stoppie`, Event `stunt` "stoppie".

### Lenkung und Takt (0.2)
- `bike.gd` `_controls` glättet den Lenkbefehl, `_lenken` macht daraus Drehrate, Schräglage und Lenkereinschlag, `_takt` führt Rollen und Gieren in 480 Teilschritten je Sekunde nach. Federung, Reifen und Nicken bleiben freie Physik. Ohne Eingabe hält das Moped den Kurs. Stellwerte und ihre Wirkung stehen im Kopf von `bike.gd`.
- 60 Physikschritte je Sekunde. Nirgends „alle N Schritte“ zählen, immer mit `dt`.
- Kanten und Wände: Eine steile Fläche ist nie Boden (`_probe`, `ground_n`). Bordsteine bis 12 cm nimmt jedes Moped ab Schritttempo mit höchstens etwa 2,5 g. Gegen die Wand: bis rund 25 km/h stehen bleiben, darüber Sturz; schräg streift man entlang.
- Eigenart je Moped: `_flink` (aus `wendig`) = wie schnell es sich hinlegt, wie gern es vorn steigt, kommt allein aus Kraft, Gewicht und Schwerpunkt (`Motor.hebt`).
- Prüfen: `dev/test_lenkung.gd` (Zahlen auf dem Prüfplatz), `dev/test_ort.gd` (Tastatur-Fahrer `dev/fahrer_tastatur.gd` im echten Heimsheim: haupt, kreisel, altstadt, wohnen), `dev/test_wheelie.gd`, `dev/test_physik.gd`. Alle mit `--fixed-fps 60`.

### Perspektiven (Stand 0.2)
Grundsatz: Die Kamera ist ruhig und vorhersehbar. Sie wechselt nie von selbst die Seite und schwenkt nie ohne klaren Grund.
- Taste `kamera` (V / R3) schaltet durch, F1–F7 wählt direkt. `kamera` lang gehalten = Blick nach hinten, und zwar als Schnitt, nicht als Schwenk. Übergänge zwischen Ansichten weich (≤ 0,35 s), Schnitt bei Helm/Lenker, nach Zurücksetzen und Versetzen. Gewählte Ansicht wird gespeichert; im Menü ein-/ausblendbar, welche Ansichten in der Runde sind.
- Ansichten: Verfolger (Standard), Nah dran, Tief am Hinterrad, Seite, Am Lenker, Helm, Kino.
- Verfolger: Moped fest im unteren Bilddrittel. Blick höchstens 10–14 Grad hinter der Fahrtrichtung, in der Kurve schaut er leicht hinein. Der Nase folgt er sofort, dem Rutschen langsam. Höhe folgt weich: Bordsteine und Federung sieht man nicht. Tempo: Sichtfeld höchstens +8 Grad, Abstand höchstens +0,5 m.
- Ruheband (`SPIEL`, 2,4 Grad, bei hohem Tempo schmaler): Kleine Lenktipper der Tastatur bewegen das Bild nicht. Wie weit das Moped in der Kurve weiter innen fährt, als die Nase zeigt, rechnet die Kamera aus Drehung und Tempo (`NACHLAUF`), nicht aus `st.velocity` (zappelt).
- Wheelie/Stoppie: Der Aufhängepunkt (`_anker`) kippt nicht mit. Im Wheelie geht der Verfolger etwas tiefer und sanft nach links, damit man Vorderrad und Straße sieht; nur wenn dort eine Wand steht, nach rechts.
- Hindernisse: Wände und Boden = weich näher heran (`_frei_stellen`, schaut 0,3 s voraus und erst nach einer Weile wieder zurück). Pfosten, Schilder, Baumstämme, dünne Zäune, Laub und Autos sind nie eine Wand: Was davon zwischen Kamera und Moped steht, wird weggeschnitten (`_freischneiden`, Nahgrenze der Kamera). „Seite“ und „Tief“ rücken in engen Gassen hinter das Moped.
- Maus/rechter Stick: wirkt sofort, kommt nach 1,5 s Fahrt weich zurück. Ein kleiner Stups an der Maus zählt nicht.
- Alle Filter rechnen in festen Schritten von 1/240 s mit der interpolierten Lage des Mopeds: gleiches Bild bei 30, 60 und 144 Bildern je Sekunde.
- Einstellungen: `kamera_abstand` ("nah"|"normal"|"weit"), `fov`, `shake` (0–1, Standard 0,25; in den Ansichten von außen nur bei Stürzen und harten Schlägen, nie vom Motor), `kamera_mitlegen` (0–1, Standard 0,5 = 12 % der Schräglage im Verfolger, höchstens 25 %), `kamera_empf` (Maus, Standard 1), `kamera_ansichten`; unter „Mehr“: `fov_innen`, `ruhiger_horizont`, `stuntkamera` (Standard false, schaltet bei Wheelies > 1 s selbst um), `kamera_umkehren`.
- `kamera_fassung` (Standard 1): `CameraRig.vorgaben_heben()` hebt einmalig alte Werte auf die neuen Vorgaben (shake, stuntkamera) und setzt es auf 2.
- Prüfen: `dev/test_kamera.gd`. `--nur=fahrten` spielt aufgezeichnete Fahrten auf der kleinen Bühne `dev/kamera_buehne.gd` ab (ohne Stadt, ohne Bild), `--nur=folge` macht Bilderfolgen, `--nur=ort` fährt mit `dev/fahrer_tastatur.gd` vier echte Strecken, `--nur=ruck,wheelie,eingabe,enge,orte` prüft in der Stadt.

## ERWEITERUNG 5 – Ton, Einstellungen, Regeln der Runde (0.2, gilt VOR älteren Texten)
- **Spielregeln liest jedes System nur über `Game.regel(name)`**, nie direkt aus `Game.settings`: `polizei`, `verschleiss`, `pannen`, `traffic`, `tageszeit`, `zeitraffer` (0 bei fester Tageszeit), `wetter`, `assist` (eigene Fahrhilfe, gedeckelt), `assist_max`. dazu `tuning`, `nitro`, `stoss`. Allein = eigene Einstellungen, in einer Runde (auch als Gastgeber) = `Game.runden_regeln`, siehe ERWEITERUNG 6. Ändern nur mit `Game.setze_regel(name, wert)` (gibt in fremden Runden `false`). Signal `Game.regeln_neu`. Das Moped liest über `_regel()` in `bike.gd`: beim Umbau von `bike.gd` behalten, `dev/test_ton.gd` prüft es.
- **Fahrhilfe** heißt für den Spieler Leicht (1,0, Standard), Normal (0,6), Profi (0,1), nie „Prozent“. `scripts/ui/fahrhilfe.gd` fragt einmal vor der ersten Fahrt (`settings.hilfe_gefragt`).
- **Startmoped:** `scripts/ui/startwahl.gd` fragt vor einem neuen Spiel, beim ersten Weiterspielen mit einem Stand aus 0.1 und vor dem Beitreten: „Welches Moped fährst du in echt?“. Es steht in `state.start = {moped, schild, alt}`, am Moped selbst `original = ""` (meins). `Game.start_new({moped = id})` beginnt damit, `Game.start_dazu(id)` schenkt es einem alten Stand genau einmal dazu. Kein Händler kauft es an. Prüfstand: `dev/test_startwahl.gd`.
- **Busse:** Master ← Welt (← Motor ← MotorIch, FX, Umgebung), Musik, Stimmen, UI. Fahrzeuge, Wind, Wetter, Tiere = `Umgebung`. Reifen, Stürze, Funken = `FX`. Hinweistöne, Funk, Publikum = `Stimmen`. Regler: `vol_master, vol_music, vol_engine, vol_umgebung, vol_fx, vol_stimmen, vol_ui` und `settings.stumm`. Der Motor führt: bei Vollgas liegt die Musik gut 10 dB darunter. Prüfstand: `dev/test_ton.gd`.
- **Lautstärke nie je Bild setzen (0.2.1):** `AudioStreamPlayer` (ohne Ort) nur über `Sfx.pegel(p, db)` stellen (jede Zuweisung legt in Godot 4.7 einen neuen Speicherblock an). 3D-Töne regelt `audio/waechter.gd` von selbst: höchstens 24 zugleich, Unhörbares ruht, 20 Auffrischungen je Sekunde; Meta `schnell` = jeder Takt (nur eigener Motor). Zählen: `dev/test_tonlast.gd`.
- **Tonabsturz von Godot 4.7 (0.2.1):** Godot löscht alte Lautstärken, während der Tonfaden sie noch liest. Dagegen hilft nur die Schranke in `audio/waechter.gd` (einmal je Bild `AudioServer.lock()/unlock()`), die Drosselung allein reicht nicht. Der Tonwächter muss immer laufen, sobald Töne laufen (hängt an `sfx.gd`). Härteprobe: `dev/tonprobe.sh`, auch nach jeder neuen Godot-Fassung.
- **Laden im Hintergrund (0.2.1):** `ui/raum3d.gd` liest Mopeds und den Werkstatt-Keller im Hintergrund, `raum.visual` kann nach `moped()` also noch kurz fehlen. Messen: `dev/test_oeffnen.gd`.
- **Tasten:** K = Musik aus/an (`musik`, geht überall, auch im Ladeschirm), B = nächster Sender (`radio`).
- **Tasten erklären:** Beim Fahren steht nie mehr als eine Taste im Bild, immer an derselben Stelle (Mitte, 70 % der Höhe). `scripts/ui/tipps.gd` zeigt auf der ersten Fahrt nacheinander Gas, Lenken, Bremse, Kupplung (jeder höchstens 8 s, wer es macht, sieht kurz einen Haken), alles andere erst, wenn man es braucht (feststecken, Auftrag angenommen, Nachricht, rückwärts …). Gelerntes steht in `settings.gelernt` und kommt nicht wieder. Neue Taste erklären: Eintrag in `TEXT` und Bedingung in `_brauche()`, keine Tastenlisten im HUD und keine Tasten in Startmeldungen.
- **Meldungen (`Events.toast`) verdecken kein Menü:** Beim Fahren rechts oben, zwei auf einmal. Geht ein Menü auf, warten sie, bis es zu ist. Was im Menü entsteht, steht einzeln in der leeren Stelle der Kopfzeile (`schirm.gd kopf_frei`, setzt `kopf()` selbst), ohne Kopfzeile in der Fußzeile. Prüfstand: `dev/test_tipps.gd`.
- **Einstellungen:** je Reiter höchstens etwa sechs sichtbare Zeilen, Seltenes nach `_mehr("…")`. Fenster und Bildtakt werden nur angefasst, wenn genau diese Zeile geändert wurde. Gespeichert wird 0,6 s nach der letzten Änderung.

## ERWEITERUNG 6 – Mehrspieler: Der Ersteller bestimmt (0.2, gilt VOR älteren Texten)
- **Ablauf:** Lobby → „Runde aufmachen“ → sofort ein Code aus 6 Zeichen, „Einladung kopieren“, „Losfahren“. Kein Warteraum: Freunde kommen mitten im Spiel dazu. Regeln auf der zweiten Seite, jederzeit zu ändern (`net/regeln.gd`: `VORLAGEN` Entspannt/Normal/Hart/Nur Stunts, `FELDER`, die ersten `IMMER` = 6 sichtbar, Rest unter „Mehr“). Während der Fahrt: Pause → „Regeln der Runde“ = `ui.oeffne("lobby", {reiter = 1})`. Gäste sehen dieselbe Seite gesperrt.
- **Game:** Gastgeber `setze_runde(regeln, true)`, Gast `setze_runde(regeln)`, Ende `setze_runde({})`. In einer Runde ändert `setze_regel` nur `runden_regeln`, nie `settings`. `runde_eigen` = ich bin Gastgeber, `fremde_runde()` = nur ansehen. Uhr und Wetter von vor der Runde werden gemerkt, beim Verlassen zurückgesetzt und allein sie kommen in den Spielstand. Letzte eigene Runde: `settings.runde`.
- **Leitung:** `Paket.PROTO` = 7 (bei jeder Änderung am Format erhöhen). „willkommen“ trägt `regeln` und `runde {name, max, privat}`, Änderungen kommen als Nachricht „regeln“ (0,35 s gesammelt). Alles aus dem Netz läuft durch `Regeln.pruefe` / `Regeln.runde_pruefe` / `Paket.*`; Regeln von Gästen werden verworfen. `tuning`/`nitro` setzt `Regeln.erlaubt(cfg, r)` durch, beim Gastgeber noch einmal für alle; der Spielstand bleibt unberührt.
- **Fremde Mopeds** (`net/mitfahrer.gd`, zu Fuß `net/mitfuss.gd`): Zustand 30-mal je Sekunde im Physiktakt mit Physik-Uhr. Die weiche Fahrt daraus rechnet `net/wiedergabe.gd` (Uhr, Vorhersage, Fehler weich abbauen; der Kopf der Datei erklärt es), wer wie oft was bekommt, plant `net/verteiler.gd`. `dev/test_netz.gd --only=puffer` prüft neun Leitungen mit gerechneter Uhr (`dev/netz_leitung.gd`), auf jedem Rechner gleiches Ergebnis. Mitspieler stehen in der Gruppe `mitspieler`, Autos bremsen für sie. Ebene 8 nur bei Regel `stoss`, nicht im Sturz und nicht in den ersten 1,5 s. Über das Netz gehen nur `bike, parts, colors, design, startnummer, kennzeichen, pflege` (`Paket.cfg_raus`). Wer der Moped-Konfiguration ein neues sichtbares Feld gibt, trägt es dort und in `Paket.cfg` (Prüfung) ein, sonst sehen es die Freunde nicht.
- **Gleich für alle:** Regeln, Uhr, Wetter, Mopeds, Stürze, Rennen und Spiele, Streifenwagen (`life/police_teilen.gd`). **Je Rechner eigen:** einzelne Autos und Fußgänger.
- **Tasten im Netz:** nur Tab (Tafel) und Enter (Schreiben, darin 1–8 = schneller Spruch). Prüfstand: `dev/test_netz.gd` (Teile einzeln mit `--only=`).

### Wie zwei Rechner zueinander finden (0.2.1, ohne Router-Einstellungen, ohne VPN)
- **Treffpunkt** (`net/vermittler.gd`, Adressen in `data/netz_dienste.json`, warum diese: Kopf der Datei): Aus dem Code entstehen Raumname und Schlüssel. Darüber laufen nur wenige kurze, verschlüsselte Nachrichten, nie das Spiel. Zwei Dienste laufen immer nebeneinander, einer reicht. Eigene Grenze: 100 Nachrichten am Tag, gemerkt in `user://netz_tag.json`. Das Feld `z` jeder Nachricht ist die Uhrzeit, nie anders benutzen.
- **Wege** (`net/weg.gd`, in dieser Reihenfolge, der erste gewinnt): gleiches Haus · beide klopfen gleichzeitig beim anderen an · echte Verbindungsversuche bei allen Adressen (je Adresse eine eigene `ENetConnection`, Godot lässt pro Stück nur einen Versuch zu) · viele Anschlüsse auf einer Seite, wenn ein Router streng ist · Nummern vorhersagen, wenn beide streng sind (`net/stun.gd`, `net/bruecke.gd`) · Freigabe auch am Router des Gastes, dann kommt der Gastgeber zu ihm (`net/upnp.gd`; das ist der Rollentausch von allein) · über einen Mitspieler (`net/bruecke.gd`). Danach alles noch einmal mit frischer Messung, höchstens 17 s.
- **Was der Spieler liest:** Beim Aufmachen zählt nur, ob der Treffpunkt steht. Über das eigene Netz wird nie etwas gemeldet. Erst wenn ein Beitritt nach beiden Durchgängen scheitert, kommt ein Satz (`Weg.SATZ_…`) mit dem, was als Nächstes hilft (`net.rat()`); der Gastgeber erfährt es höchstens einmal in der Minute. Keine Fachwörter, keine Schuld am WLAN (`dev/test_ui2.gd` prüft das).
- **Zwei Router mit zufälligen Nummern** und ohne Freigabe kommen nur über einen Dritten zusammen. Gemessen: Langes Streuen auf beiden Seiten trifft mit verträglicher Menge in 15 s nur 1 von 12 Mal. Vergibt der Router seine Nummern aus einem engen Bereich, kann es klappen: im echten Internet einmal nach 8,3 s.
- **Wiederkommen und Gastgeberwechsel** (`net/umzug.gd`): Der Platz bleibt 60 s frei (`players[nr].fehlt`). Geht der Gastgeber oder stürzt er ab, führt ein anderer die Runde unter demselben Code weiter. Wer gerade fehlt, steht bei Rennen und Spielen nicht am Start, und im Ziel wartet man höchstens 10 s auf ihn (`net/modus.gd`). Anwesende zählen: `players` ohne `fehlt`, nicht `players.size()`.
- **Freunde** (`net/freunde.gd`): einmal „Ja“ in einer Runde, danach mit einem Klick mitfahren. Auf dem Rechner in `user://freunde.json`.
- **Keine Adressen in Protokolle.** Auch der Ablauf in `weg.protokoll` nennt nur Arten, nie Adressen.
- **`net.host()` und `net.join()` sind Wartefunktionen:** immer mit `await`, sonst bricht der Aufrufer ab.
- **Beenden:** `Stun.schluss()` zieht offene Namensfragen zurück, sonst stürzt Godot beim Beenden ab, wenn das WLAN steht, aber dahinter kein Internet ist.
- **Prüfen:** `dev/test_netz.gd`, `dev/test_freunde.gd`, `dev/test_ui2.gd --nur=lobby` · zwei echte Spiele mit echter Lobby: `dev/test_lobby_zwei.sh ORDNER` (root) · Heimnetze nachstellen: `dev/netz_labor.py` (root; `--fall=vier,falsch,wechsel,umzug,zurueck,bruecke,halten,quote`, `--waechter`, `--freigabe=`, `--ohne=`, `--traege=`, `--verlust=`) · echtes Internet mit zwei Rechnern: `dev/netz_probe.gd`.

## ERWEITERUNG 7 – E Ride und Beta (0.2)
### Dateien: `bike/elektro.gd`, `bike/strom.gd`, `bike/laden.gd`, `audio/elektro_audio.gd`
- Ob ein Moped elektrisch ist, steht im Katalog (`bikes.<id>.antrieb = "elektro"`). Überall über `Game.elektrisch(id)` fragen, in Anzeige und Ton über `st.elektro`. Keine Texte mit Gang, Kupplung, Tank oder Zylinder zeigen (`daten.gaenge == 0`).
- `elektro.gd` ersetzt `engine.gd` mit denselben Feldern, `gear` ist immer 1. Umschalt + W baut Schub auf (`st.spann` 0..1), Loslassen hebt das Vorderrad. W allein hebt es mit Fahrhilfe nie (`halt`).
- `strom.gd`: Akku 0..1, Fahrstufen eco | sport | race auf den Gangtasten, ab 10 % halbe Kraft, bei 0 % noch 25 km/h. Rennen und Duelle kosten keinen Strom. Spielstand: `bikes.<id>.akku`, `fahrstufe`. Im Netzpaket steht davon nichts, das Moped des Mitspielers rechnet Klang und Bild aus Drehzahl und Last.
- `laden.gd` lädt von selbst und kostenlos: alles, was gerade nicht gefahren wird, dazu das gefahrene Moped im Garagen-Schirm, in der Werkstatt, beim Händler und an der Tankstelle.
- `klein_kmh` im Katalog: So schnell darf ein Moped mit kleinem Kennzeichen sein (E Ride und Beta 45, sonst 60).
- Teile, die es an einem Moped nicht gibt, gehen nie kaputt (`verschleiss.gd hat_slot()`). Beide haben eigene Teile (`er_*`, `bt_*`). Prüfstand: `dev/test_strom.gd`.

## ERWEITERUNG 8 – Zu Fuß (0.2.1, `scripts/bike/zufuss.gd`)
- `Game.player` ist IMMER das Moped. `Game.ich()` ist der Ort des Spielers (zu Fuß die Figur, sonst das Moped) und hat immer `.st`. Wer wissen will, wo der Spieler ist (Zonen, Musik, Karte, Kollisionen laden), nimmt `Game.ich()`; wer etwas mit dem Moped macht (Schaden, Ladung, Nitro, Lohn), nimmt `Game.player`.
- `Game.zu_fuss()`, `Game.f_belegt()` (F gehört gerade dem Moped nebenan oder der Kontrolle, `fuss.sperre`; wer mit F auf- oder absteigt, behält diesen Druck bis zum Loslassen). **Ein Druck auf F tut genau eine Sache:** Wer die Taste selbst abfragt, prüft `Game.f_belegt()` und reagiert nur auf einen neuen Druck (Prüfung: `test_zufuss --teil=spiel`, „Ein Druck auf F“). `orte.gd auftraege()` liefert auch Missionen und das eigene Moped, nur echte Aufträge haben das Feld `job`. Etwas geht nur mit Moped: `if Game.fuss and not Game.fuss.mit_moped(): return` (steht es nah, sitzt der Spieler sofort drauf, sonst kommt ein Hinweis).
- `bike.teleport()` setzt den Fahrer immer von selbst wieder drauf. Moped bewegen, ohne ihn aufzusetzen: `Game.fuss.stelle(Transform3D)`.
- Spieler festhalten: Eintrag in `Game.fuss.halt`. Umrempeln: `stolpern(v)`. Moped umwerfen: `umwerfen(v)`.
- Haltung: `bike/zufuss_gang.gd` (Mitspieler laufen mit derselben Datei, `net/mitfuss.gd`). Kamera `camera/fuss_kamera.gd`, Anzeige `ui/fuss_schild.gd`, Spielstand `state.zufuss` (fehlt = sitzt auf dem Moped).
- **Polizei** (`life/police_fuss.gd`, von `police.gd` gerufen): Kontrolle auf dem Moped: F = absteigen; weiter als 5,5 m weg = Flucht, solange noch nicht bezahlt ist. Jagd zu Fuß: Wagen bleiben auf der Straße, halten 9 m Abstand und stehen; keine Sperren, keine Verstärkung. Gestellt: in Sicht stehen bleiben (nah 1,6 s, bis 26 m 6 s). Weg: 20/25/30 s außer Sicht (locker/normal/hart). Kein Wagen bewegt sich in den Menschen (`police_wagen.gd` `_im_weg`).
- **Moped bei der Polizei** (`law/verwahrung.gd`, `state.verwahrt[id] = {preis, grund}`): Findet eine Streife es in der Jagd oder 75 s danach, oder steht es über 60 s ohne gültiges Schild, wird es nach 14 s abgeholt, nie in Sicht des Spielers. Es steht wirklich neben der Wache (`HOF`). F daneben oder das Handy löst es aus, fehlendes Geld wird angeschrieben (`recht.offen`). Laden, R, Versetzen und der Mehrspieler lösen es von selbst aus: Niemand bleibt ohne Moped.
- Streifen bremsen auch für Mitspieler zu Fuß (Gruppe `mitspieler`, `m.fuss.an`/`ort` aus `net/mitfuss.gd`; `police.gd _umfeld`, `police_wagen.gd _mensch_im_weg`; Prüfung `dev/test_polizei.gd --only=mitfuss`).
- Prüfen: `dev/test_zufuss.gd` (kern, spiel, polizei, weg, netz); Teil netz ohne `--fixed-fps`, sonst laufen die zwei Spiele auseinander, `dev/test_verkehr.gd --zufuss`, ansehen: `dev/zufuss_studio.gd`.
- **GDScript-Falle:** `if a: if b: x` in einer Zeile und darunter `elif`/`else`: Das `elif` hängt am INNEREN `if`, trotz Einrückung. Entweder `if a and b:` schreiben oder umbrechen.

## RECHENZEIT (Stand 0.2, gilt für alles, was pro Bild oder pro Physikschritt läuft)
- 60 Physikschritte je Sekunde (nicht mehr 120), höchstens 4 je Bild: Ist der Rechner zu langsam, läuft das Spiel kurz in Zeitlupe, statt zu hängen.
- Nie „alle N Schritte“ zählen, sondern `dt` sammeln. Was weit weg ist, rechnet seltener (10–30 Hz) oder schläft. Im Hauptmenü ruht alles, was man nicht sieht.
- Pro Bild keine Suche mit `get_nodes_in_group`/`get_node`, keine neuen Arrays, Dictionaries oder Texte. Shader-Werte nur setzen, wenn sie sich geändert haben.
- Schweres verteilen: höchstens ein teures Teil je Bild, Netze im Nebenfaden bauen, im Ladebildschirm vorbauen (`wetten.vorbauen()`).
- Bodenkollision (`ground.gd`): Kacheln werden im Nebenfaden in Stücke zerlegt und mit festem Zeitbudget eingesetzt. Ein Körper je Kachel mit vielen Formen, keine `CollisionShape3D`-Knoten.
- Speichern: `Game.save()` merkt nur vor, geschrieben wird im Nebenfaden. Wer sofort eine fertige Datei braucht: `Game.sichern_fertig()`. In Prüfständen (Skript am SceneTree) wird sofort geschrieben.
- Messen: `dev/zeitmesser.gd` (Schalter stehen oben in der Datei).

## WIEDERAUFNAHME UND STANDBLÄTTER
Aufträge können jederzeit mittendrin abbrechen. Darum gilt für jedes Modul:
- Vorhandene Dateien im eigenen Bereich sind die Arbeit des Vorgängers und werden WEITERgebaut, nicht neu begonnen.
- Nach jedem fertigen Schritt das eigene Standblatt aktualisieren (Pfad steht im Auftrag): was fertig ist, was gerade halb offen ist, nächster Schritt, Backbefehle, bekannte Fehler. Höchstens 60 Zeilen, immer ersetzen statt anhängen.
- Nach jedem Schritt muss das Projekt laufen (tools/check.sh ohne Fehler für die eigenen Dateien).
