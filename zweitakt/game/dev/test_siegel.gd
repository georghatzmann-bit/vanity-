extends SceneTree
## Spielstand ab 0.2.3: Siegel, einmaliges Zuruecksetzen, Geld von aussen zaehlt nicht. Aufruf:
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://dev/test_siegel.gd
var schlecht := 0; var gut := 0
func ok(n: String, x: bool, was := "") -> void:
	if x: gut += 1
	else: schlecht += 1
	print("   OK     " if x else "   FEHLER ", n, "  ", was)
func schreib(p: String, t: String) -> void: var f := FileAccess.open(p, FileAccess.WRITE); f.store_string(t); f.close()
func weg(g: Node) -> void: for p: String in [g.SAVE, g.SAVE + ".tmp", g.SICHERUNG, g.KAPUTT, g.VOR_023, g.VOR_023 + ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
func lade(g: Node) -> Dictionary: g.zurueckgesetzt = false; return g._lade_stand()
func _initialize() -> void:
	await process_frame; var g: Node = root.get_node("Game"); weg(g)
	ok("ohne Datei: neues Spiel, keine Meldung", lade(g).is_empty() and not g.zurueckgesetzt)
	# Stand aus 0.2.2 mit Testgeld, dazu die alte Sicherung
	var alt := {version = 1, money = 9999999, bikes = {s51 = g.stock_config("s51")}, current = "s51"}
	schreib(g.SAVE, JSON.stringify(alt)); schreib(g.SICHERUNG, JSON.stringify(alt))
	ok("alter Stand zaehlt nicht mehr, Meldung kommt", lade(g).is_empty() and g.zurueckgesetzt)
	ok("alter Stand liegt als Kopie da", JSON.parse_string(FileAccess.get_file_as_string(g.VOR_023)).money == 9999999 and not FileAccess.file_exists(g.SAVE) and not FileAccess.file_exists(g.SICHERUNG))
	ok("beim naechsten Start keine Meldung", lade(g).is_empty() and not g.zurueckgesetzt)
	# neues Spiel, speichern, lesen
	g.start_new({moped = "beta"}); g.state.money = 77; g.save(); g.sichern_fertig(); var d := lade(g)
	ok("gespeichert und gelesen", int(d.get("money", 0)) == 77 and d.current == "beta" and not d.has("siegel") and not g.zurueckgesetzt)
	ok("Datei bleibt lesbares JSON (der Launcher liest sie)", JSON.parse_string(FileAccess.get_file_as_string(g.SAVE)) is Dictionary)
	g.state.money = 80; g.save(); g.sichern_fertig()
	# genau das, was die Testgeld-Datei macht
	var r := RegEx.create_from_string("\"money\"\\s*:\\s*-?[0-9][0-9.eE+\\-]*"); schreib(g.SAVE, r.sub(FileAccess.get_file_as_string(g.SAVE), "\"money\":9999999")); d = lade(g)
	ok("Testgeld zaehlt nicht, der letzte echte Stand gilt", int(d.get("money", 0)) == 77, str(d.get("money")))
	ok("die geaenderte Datei liegt daneben", FileAccess.file_exists(g.KAPUTT))
	# Siegel abschneiden und so tun, als waere es ein alter Stand
	g.save(); g.sichern_fertig(); schreib(g.SAVE, JSON.stringify(alt)); d = lade(g)
	ok("nochmal ein Stand ohne Siegel: zaehlt nicht", int(d.get("money", 0)) != 9999999 and not g.zurueckgesetzt, str(d.get("money")))
	# halb geschrieben
	g.save(); g.sichern_fertig(); g.save(); g.sichern_fertig(); schreib(g.SAVE, FileAccess.get_file_as_string(g.SAVE).left(200)); d = lade(g)
	ok("halbe Datei: die Sicherung gilt", int(d.get("money", 0)) == 80, str(d.get("money")))
	# Umlaute und Sonderzeichen im Stand
	g.state.probe = "Köpfe „Fächer“ \"x\" ,\"siegel\":\"y\" 🙂"; g.save(); g.sichern_fertig(); d = lade(g); ok("Sonderzeichen stoeren nicht", d.get("probe") == g.state.probe, str(d.get("probe")))
	var t0 := Time.get_ticks_usec(); for i in 20: g._siegel(FileAccess.get_file_as_string(g.SAVE)); print("   Siegel: %.2f ms" % ((Time.get_ticks_usec() - t0) / 20000.0))
	weg(g); print("test_siegel: %d gut, %d schlecht" % [gut, schlecht]); quit(schlecht)
