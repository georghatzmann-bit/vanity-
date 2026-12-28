extends SceneTree
## Stufe mehrmals wechseln, waehrend die Stadt steht: jedes Bild muss danach die Groesse seiner Klasse haben (core/bilder_lader.gd).   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://dev/test_bilder_wechsel.gd
var fehler := 0
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	await process_frame; var G := root.get_node("Game"); G.fluechtig = true; G.leer(); G.settings = G.default_settings(); G.settings.stufe_auto = false; G.settings.preset = "hoch"
	var L: GDScript = load("res://scripts/core/bilder_lader.gd"); L.anmelden(); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); var c := Camera3D.new(); root.add_child(c); G.camera = c
	await w.build(["ground", "buildings", "nature"])
	for st: String in ["hoch", "niedrig", "mittel", "hoch", "niedrig", "ultra"]:
		G.settings.preset = st; root.get_node("Events").graphics_changed.emit(st); var n: int = await L.umstellen(self); for i in 60: await process_frame
		var k: int = L.klasse; var soll: int = {hoch = 0, ultra = 0, mittel = 1, niedrig = 2}[st]; var da := [L.stand.get("res://baked/buildings_tex_alb.res", 0), L.stand.get("res://assets/models/natur/blatt_farbe.res", 0), L.stand.get("res://baked/ground/layers_a.dds", 0)]
		var bew: String = w.sys.nature._flur_mats[0].get_shader_parameter("karte").resource_path.get_file(); var gut: bool = k == soll and da == ([1, 1, 1] if k == 2 else [0, 0, 0]) and (bew == "karte_klein.res") == (k == 2)
		print("  %s %-8s Klasse %d, %d getauscht, Waende/Blaetter/Strasse %s, %s" % ["OK    " if gut else "FEHLER", st, k, n, da, bew]); if not gut: fehler += 1
	print("%d Fehler" % fehler); quit(fehler)
