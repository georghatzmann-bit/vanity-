extends "res://scripts/ui/schirm.gd"
## Mitwirkende und Quellen. Pflichtangaben stehen fest hier, die vollstaendige Liste kommt aus data/quellen.txt (= docs/QUELLEN.md, kopiert von tools/bake_all.sh).
const ABSATZ := [["Karte und Gelände", "Geländemodell, 3D-Gebäude und Luftbilder: LGL-BW (2026), Datenlizenz Deutschland – Namensnennung – Version 2.0, www.lgl-bw.de, bearbeitet."], ["Straßen und Orte", "© OpenStreetMap-Mitwirkende, Open Database License (ODbL) 1.0, www.openstreetmap.org/copyright"], ["Umland", "Terrain Tiles mit EU-DEM und SRTM, © Europäische Union, Copernicus; NASA."],
	["Oberflächen", "Fotoscans von Poly Haven und ambientCG, beide CC0."], ["Figuren", "Grundkörper: MakeHuman und MPFB, CC0. Alle Personen im Spiel sind erfunden."], ["Klänge und Musik", "Komplett selbst im Programm erzeugt, keine fremden Aufnahmen."], ["Schriften", "Barlow Condensed (Jeremy Tribby) und Inter (Rasmus Andersson), SIL Open Font License 1.1. Schilder: D-DIN, SIL OFL 1.1."], ["Technik", "Godot Engine, MIT-Lizenz, © 2014 bis heute Godot-Mitwirkende, © 2007 bis 2014 Juan Linietsky und Ariel Manzur. Physik: Jolt, MIT-Lizenz."],
	["Marken", "McDonald's, Esso, Edeka, Lidl, dm, Simson und andere Namen gehören ihren Inhabern. Sie bezeichnen hier nur den wirklichen Ort oder das nachgebaute Fahrzeug. Es gibt keine Verbindung zum Spiel."], ["Bitte beachten", "Das ist ein Spiel. Im echten Leben gelten Helm, Zulassung und die Straßenverkehrsordnung."]]
var _s: ScrollContainer; var _v := 0.0
func hinweise() -> Array: return [["rauf_runter", "Blättern"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	kopf("Mitwirkende", "Woher die Welt von ZWEITAKT: HEIMSHEIM kommt"); _s = B.rolle(); _s.focus_mode = FOCUS_ALL; inhalt.add_child(_s); var m := B.rand(0, 6, 20, 40); m.size_flags_horizontal = SIZE_EXPAND_FILL; _s.add_child(m); var v := B.spalte(8); m.add_child(v)
	for a: Array in ABSATZ: v.add_child(_absatz(a[0], a[1]))
	if FileAccess.file_exists("res://data/quellen.txt"):
		v.add_child(B.luft(18)); v.add_child(Stil.label("ALLE QUELLEN IM EINZELNEN", "klein", Stil.AKZENT)); for z: String in FileAccess.get_file_as_string("res://data/quellen.txt").split("\n"): if z.begins_with("- "): var l := Stil.label(z.trim_prefix("- ").replace("**", ""), "hinweis", null, true); l.custom_minimum_size.x = 400; v.add_child(l)
func _absatz(t: String, x: String) -> Control: var k := B.Flaeche.new(0, Color(1, 1, 1, .04)); k.linie = Color(0, 0, 0, 0); k.innen_rand(22, 14); var r := B.reihe(24); k.add_child(r); var a := Stil.label(t, "kopf2"); a.custom_minimum_size.x = 250; a.size_flags_vertical = SIZE_SHRINK_BEGIN; r.add_child(a); r.add_child(Stil.label(x, "text", Stil.TEXT2, true)); return k
func fokus_start() -> Control: return _s
func _process(dt: float) -> void: var a := Input.get_axis("ui_up", "ui_down"); _v = lerpf(_v, a * 1100.0, 1.0 - exp(-dt * 9.0)); if absf(_v) > 4.0: _s.scroll_vertical += int(_v * dt)
