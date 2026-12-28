extends SceneTree
## KAUFEN, WECHSELN, SPEICHERN mit dem Opel Rocks, ohne Bild
##   cd game && XDG_DATA_HOME=/ordner godot --headless --fixed-fps 60 --path . --script res://dev/test_rocks_kauf.gd
var gut := 0; var schlecht := 0
func _initialize() -> void: _lauf.call_deferred()
func ok(n: String, w: bool, info := "") -> void:
	if w: gut += 1
	else: schlecht += 1
	print("   %s %s  %s" % ["OK    " if w else "FEHLER", n, info])
func _lauf() -> void:
	var g := root.get_node("Game"); g.settings = g.default_settings(); g.state = g.new_state(); g.in_menu = false; g.save(); g.state.money = 7999
	var boden := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(400, 2, 400); cs.shape = bx; boden.add_child(cs); boden.position.y = -1; root.add_child(boden)
	var eco: Node = load("res://scripts/career/economy.gd").new(); root.add_child(eco); var Fz: GDScript = load("res://scripts/bike/fahrzeug.gd")
	var b: RigidBody3D = Fz.neu("s51"); b.set_meta("no_rider", true); root.add_child(b); g.player = b; b.setup(g.config()); b.teleport(Vector3(0, .5, 0), 0.0); for i in 60: await physics_frame
	g.state.money = 7999; ok("mit 7.999 Euro geht es nicht", not eco.moped_kaufen("rocks"), "%s, hat %d" % [eco.letzter_grund, g.state.money]); g.state.money = 9500
	ok("Kauf fuer 8.000", eco.moped_kaufen("rocks") and int(g.state.money) == 1500, "%d Euro bleiben" % int(g.state.money)); ok("nicht zweimal", not eco.moped_kaufen("rocks"), eco.letzter_grund)
	# zehnmal hin und her: es gibt immer genau ein Fahrzeug, es steht frei auf dem Boden und faehrt
	var fehler := []
	for i in 10:
		var id := "rocks" if i % 2 == 0 else "s51"; eco.wechseln(id); for k in 40: await physics_frame
		var p: RigidBody3D = g.player; if not is_instance_valid(p) or Fz.ist_auto(p) != (id == "rocks") or p.freeze or not p.input_enabled or p.global_position.y > 1.5 or p.global_position.y < -.5: fehler.append("%d %s" % [i, id])
		var n := 0; for c: Node in root.get_children(): n += int(c is RigidBody3D and not c.is_queued_for_deletion())
		if n != 1: fehler.append("%d: %d Fahrzeuge" % [i, n])
	ok("zehnmal gewechselt", fehler.is_empty(), str(fehler)); eco.wechseln("rocks"); for k in 40: await physics_frame
	var a: RigidBody3D = g.player; a.drive = {gas = 1.0}; for k in 240: await physics_frame
	ok("faehrt nach dem Wechsel", a.st.speed > 5.0, "%.1f km/h" % (a.st.speed * 3.6)); a.drive = {}
	# umbauen, zerbeulen, Akku leer fahren, speichern, frisch laden
	g.state.money = 9000; ok("Teil gekauft und eingebaut", eco.kaufen("roc_chip_55", "rocks") and eco.einbauen("roc_chip_55", "rocks"), eco.letzter_grund); g.state.bikes.rocks.akku = .37; a.setup(g.config()); a.crash.beule(a, 7.0, Vector3(.69, .6, .3)); g.save()
	var alt: Dictionary = g.state.duplicate(true); g.state = {}; g.state = g._load(g.SAVE, {}); if g.has_method("_heil"): g.call("_heil")
	var c: Dictionary = g.state.bikes.rocks; ok("Spielstand", str(g.state.current) == "rocks" and str(c.parts.drossel) == "roc_chip_55" and absf(float(c.akku) - .37) < .01 and float(c.beulen) > 0.0, "Akku %.2f, Beulen %.2f" % [float(c.akku), float(c.get("beulen", 0.0))]); ok("nichts verloren", g.state.bikes.size() == alt.bikes.size() and alt.bikes.keys().all(func(q: String) -> bool: return g.state.bikes.has(q)) and g.state.owned.rocks.has("roc_chip_55"), "%s, vorher %s, Teile %s" % [g.state.bikes.keys(), alt.bikes.keys(), g.state.owned.rocks.keys()])
	a.setup(g.config()); for k in 30: await physics_frame
	ok("nach dem Laden fahrbereit", a.crash.stellen.size() == 1 and absf(a.strom.akku - .37) < .01 and not a.freeze)
	# alter Spielstand ohne die neuen Felder, mit Unsinn darin
	c = c.duplicate(true); g.state.bikes.rocks = c
	for k: String in ["akku", "beulen", "dellen", "beulen_werk", "pannen", "zustand"]: c.erase(k)
	c.dellen = "kaputt"; c.beulen = "nein"; c.parts.erase("drossel"); a.setup(g.config()); for k in 30: await physics_frame
	ok("kaputte Felder", a.crash.beulen == 0.0 and a.strom.akku > .9 and not a.freeze)
	print("[Kauf] ", gut, " gut, ", schlecht, " schlecht"); quit(mini(schlecht, 100))
