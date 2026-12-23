# ZWEITAKT: HEIMSHEIM – Bauplan

Open-World-Mopedspiel (Windows-EXE) in **Godot 4.7.2 Forward+ (Vulkan)**. Heimsheim (71296, Enzkreis) wird aus amtlichen
Vermessungsdaten 1:1 nachgebaut. Grafik-Messlatte: **MX Bikes / moderne PC-Rennspiele**. Fahrgefühl: glaubwürdige Zweirad-Physik,
aber mit übertriebenen Wheelies, Flips und Tricks. Start mit einer serienmäßigen Simson S51, Geld verdienen, Teile kaufen,
Schwalbe KR51/2 beim Händler im Finkenweg kaufen. Mitfahrerin **Leonie** (nur Vorname, 19, erfundene Figur, gute Freundin,
KEINE Romanze, KEIN Wohnort – Treffpunkt Marktplatz). Alle sichtbaren Texte **Deutsch, einfache Sprache, Du-Form**.

## Regeln für alle Module
1. Nur Dateien im eigenen Bereich anlegen/ändern (Tabelle unten). Braucht ihr etwas von anderen: über `Events`/`Geo`/`Game` oder im Abschlussbericht melden.
2. **Kein `class_name`** – immer `preload("res://...")`. GDScript statisch typisieren, wo es Tempo bringt. Tabs zum Einrücken.
3. Schwere Vorarbeit offline (Python/Blender/headless Godot) nach `game/baked/` (nicht im Git, wird durch `tools/bake_all.sh` neu erzeugt). Laufzeit-Schleifen über >100k Elemente in GDScript vermeiden.
4. Skripte: `tools/run.sh` (Rendern mit Software-Vulkan, max. 2 gleichzeitig, wartet selbst), `tools/import.sh` (nach neuen Assets; gesperrt), `tools/check.sh [res://…]` (Syntax). Niemals `godot --import` oder den Editor direkt starten. Der Rechner hat 4 Kerne/15 GB für ~8 Leute: `--sys=` auf das Nötige begrenzen, 1280x720, wenige Frames, mehrere Bilder pro Lauf (`--shots=`).
5. **Jedes sichtbare Ergebnis per Screenshot rendern, mit Read ansehen, ehrlich kritisieren, verbessern – mehrere Runden.** „Kompiliert“ reicht nicht. Software-Rendering ist langsam (1–10 s/Bild), das ist normal.
6. Bodenplatte: Ziel 60 FPS auf GTX 1650/RX 570 in „mittel“, 90+ auf RTX 3060 in „hoch“. Sichtbare Dreiecke < 5 Mio, Zeichenaufrufe < 2500. LODs (`ImporterMesh.generate_lods`), `visibility_range_*`, MultiMesh, Occlusion nutzen. Qualitätsstufen auf `Events.graphics_changed(preset)` reagieren: `niedrig|mittel|hoch|ultra`.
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
`zylinder`: stock, 60, 70, 90, 125 · `kolben` — · `kurbelwelle` — · `vergaser`: stock(16N1), 19, 21, 28 · `luftfilter`: stock, sport · `auspuff`: stock, sport, resonanz, doppel · `zuendung` — · `kupplung` — · `getriebe` — (4-Gang, 5-Gang) · `ritzel` — · `kette` — · `reifen`: strasse, gelaende, slick · `felgen`: stock(Chromspeichen), schwarz, alu, gold · `gabel`: stock, sport, · `daempfer`: stock, sport, offroad · `bremsen`: stock(Trommel), renn, scheibe · `lenker`: stock, enduro, stummel · `sitzbank`: stock, hoecker, lang · `scheinwerfer`: stock, led, maske · `spiegel`: stock, sport, ohne · `kotfluegel`: stock, kurz, enduro · `extra`: ohne, nitro, rakete · `unterlicht`: ohne, blau, rot, gruen, lila · `lack`/`lack2` über `colors`.
```json
{"bikes":{"s51":{"name":"Simson S51","year":1980,"price":0,"desc":"…","base":{…Physikwerte…},"stock":{"zylinder":"zyl_stock",…},"colors":{"lack":"#7a1f1c","lack2":"#1a1a1a","felge":"#d0d0d0","sitz":"#151515"}},"schwalbe":{…,"price":2400}},
 "slots":[{"id":"zylinder","name":"Zylinder","group":"Motor","desc":"einfach erklärt"}],
 "parts":[{"id":"zyl_70","slot":"zylinder","name":"70er-Zylinder","desc":"Mehr Hubraum = mehr Kraft.","price":420,"fits":["s51","schwalbe"],"visual":"70","level":2,"needs":[],"mods":{"ccm":70,"power":1.5,…}}]}
```
`Game.config()` = `{bike, parts:{slot:part_id}, colors:{lack:"#rrggbb",…}}`; Besitz `Game.state.owned[bike][part_id]=true`. Nach Änderungen `Events.bike_config_changed.emit()`.

## Bike-Szene (`scripts/bike/bike.gd`, extends Node3D bzw. RigidBody3D)
`func setup(cfg)`, `var st` (BikeState), `func teleport(pos: Vector3, yaw: float)`, `func reset_upright()`, `func set_input_enabled(b)`, `func add_impulse(v)`, `func set_passenger(b)`; bindet – falls vorhanden – `bike_visual.gd`, `rider.gd` (2×), `engine_audio.gd`, `bike_fx.gd` und ruft deren `update_state(st, dt)`. `var remote := false` → folgt nur Netzdaten (`apply_remote(st)`).
`scripts/bike/rider.gd`: `func setup(kind: "fahrer"|"leonie", visual)`, `func update_state(st, dt)`, `func ragdoll(on: bool, velocity: Vector3)`, `func emote(name)`.
`scripts/audio/engine_audio.gd`: `func setup(bike_id, cfg)`, `func update_state(st, dt)`. `scripts/fx/bike_fx.gd`: ebenso.
`scripts/bike/dyno.gd`: `static func curve(cfg) -> Array[Vector3]` (Drehzahl, PS, Nm), `static func stats(cfg) -> Dictionary` (ps, nm, vmax, gewicht, wheelie, grip …) für die Werkstatt.
`scripts/camera/camera_rig.gd`: `func follow(bike)`, `var mode` in verfolger|nah|helm|kino|frei, `func shake(a)`.

## Eingaben (Aktionen legt `scripts/core/input_setup.gd` an – Physik-Modul)
`gas`(W/↑/RT) `bremse`(S/↓/LT, im Stand rückwärts) `links` `rechts` (A/D/←/→/Stick) `gewicht_hinten`(Shift/A-Taste halten = Wheelie ziehen) `gewicht_vorn`(Strg) `vorderbremse`(Leertaste/B) `kupplung`(C/LB) `hoch`(E) `runter`(Q) `nitro`(N/RB) `hupe`(H) `licht`(L) `kamera`(V) `reset`(R) `interagieren`(F/Y) `trick1..3`(1,2,3) `karte`(M) `pause`(Esc) `foto`(P) `handbremse`(X).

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
| installer | installer/ |
| Leitung | game/scripts/core/*, main.gd, world.gd, project.godot, export |
