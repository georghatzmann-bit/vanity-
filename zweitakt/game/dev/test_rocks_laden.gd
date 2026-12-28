extends SceneTree
## Laden des Rocks: daheim langsam, Ladesaeule schneller und mit Kabel, kostet etwas. Aufruf: godot --headless --path . --script res://dev/test_rocks_laden.gd
var gut := 0; var schlecht := 0
func ok(b: bool, t: String) -> void:
	if b: gut += 1
	else: schlecht += 1
	print(("ok      " if b else "FEHLER  ") + t)
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	await process_frame; var g: Node = root.get_node("Game"); var Geo_: Node = root.get_node("Geo"); g.fluechtig = true; g.settings = g.default_settings(); g.state = g.new_state(); g.in_menu = false
	var S: GDScript = load("res://scripts/world/ladesaeule.gd"); var L: GDScript = load("res://scripts/bike/laden.gd")
	ok(S.orte().size() == 5, "%d Ladesaeulen aus den Kartendaten" % S.orte().size())
	g.state.bikes["rocks"] = g.stock_config("rocks"); g.state.current = "rocks"; g.state.bikes.rocks.akku = .5; g.state.money = 100
	var w := Node3D.new(); w.set_script(_welt()); root.add_child(w); g.world = w
	var Fz: GDScript = load("res://scripts/bike/fahrzeug.gd"); var b: Node3D = Fz.neu("rocks"); root.add_child(b); b.setup(g.config()); g.player = b
	var l: Node = L.new(); root.add_child(l); await process_frame
	var p: Vector2 = S.orte()[1]; b.global_position = Vector3(p.x + 2.4, Geo_.height(p.x + 2.4, p.y), p.y); b.st.speed = 0.0; b.set_physics_process(false); b.freeze = true
	await process_frame; await process_frame
	ok(l.quelle() == "saeule", "Quelle an der Saeule: " + l.quelle())
	for i in 40: l._process(.25)
	print("nach 10 s an der Saeule: akku %.3f geld %d" % [g.state.bikes.rocks.akku, g.state.money]); ok(absf(g.state.bikes.rocks.akku - .72) < .02, "Saeule laedt 22 % in 10 s"); ok(l._saeulen._kabel != null and l._saeulen._kabel.visible, "Kabel liegt")
	b.global_position = Vector3(0, 60, 0); for i in 4: l._process(.25)
	ok(l.quelle() == "", "weg von der Saeule: nichts"); ok(not l._saeulen._kabel.visible, "Kabel weg")
	var a: float = g.state.bikes.rocks.akku; l._zonen["zuhause"] = true; for i in 40: l._process(.25)
	ok(absf(g.state.bikes.rocks.akku - a - .11) < .02, "daheim laedt langsamer: %.3f" % (g.state.bikes.rocks.akku - a))
	print("%d gut, %d schlecht" % [gut, schlecht]); quit(1 if schlecht else 0)
func _welt() -> GDScript: var s := GDScript.new(); s.source_code = "extends Node3D\nvar sys := {}\n"; s.reload(); return s
