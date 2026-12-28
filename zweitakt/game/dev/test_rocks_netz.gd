extends SceneTree
## Rocks online ohne Netz: Der Zustand geht durch paket.gd packe/entpacke, beim Mitspieler kommen Tueren, Blinker, Aus- und Einsteigen an. Beim Moped aendert sich kein Byte.
##   godot --headless --fixed-fps 60 --path . --script res://dev/test_rocks_netz.gd
var gut := 0; var schlecht := 0
func ok(t: String, b: bool, i := "") -> void:
	if b: gut += 1
	else: schlecht += 1
	print("%s %s  %s" % ["ok     " if b else "FEHLER ", t, i])
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	await process_frame; var g: Node = root.get_node("Game"); g.fluechtig = true; g.settings = g.default_settings(); g.state = g.new_state(); g.in_menu = false
	(load("res://scripts/core/input_setup.gd") as GDScript).setup()
	var P: GDScript = load("res://scripts/net/paket.gd"); var F: GDScript = load("res://scripts/bike/fahrzeug.gd"); var BS: GDScript = load("res://scripts/bike/bike_state.gd"); var MF: GDScript = load("res://scripts/net/mitfuss.gd")
	var boden := StaticBody3D.new(); var fo := CollisionShape3D.new(); fo.shape = WorldBoundaryShape3D.new(); boden.add_child(fo); boden.collision_layer = 1; root.add_child(boden)
	var a: Node3D = F.neu("rocks"); root.add_child(a); a.setup(g.stock_config("rocks")); g.player = a; a.teleport(Vector3(0, .05, 0), 0.0)
	var b: Node3D = F.neu("rocks"); root.add_child(b); b.set_remote(true); b.setup(g.stock_config("rocks"))
	for i in 60: await physics_frame
	var schick := func() -> void:
		var x := {auto = a.netz_extra()}; var alt: Transform3D = a.st.transform; a.st.transform = a.global_transform; var by: PackedByteArray = P.packe(a.st, x, Time.get_ticks_msec()); a.st.transform = alt
		var d: Dictionary = P.entpacke(by); if d.is_empty(): ok("Paket lesbar", false); return
		var s: RefCounted = BS.new(); P.fuelle(s, d, d, 0.0); s.transform.origin += Vector3(6, 0, 0); b.apply_remote(s)
	schick.call(); ok("Paket geht durch", b.st.tuer_l == 0.0 and b.st.blinker == 0 and b.st.steigt == 0)
	for w: int in [-1, 1, 2, 0]: a.st.blinker = w; schick.call(); ok("Blinker %d kommt an" % w, b.st.blinker == w, str(b.st.blinker))
	ok("Fahrer da", b.rider != null and a.rider != null)
	# Aussteigen: beim Spieler ueber den Fahrer, beim anderen dieselbe Bewegung
	a.rider.absteigen(a.rider.EinAus.AUS_S); var auf := 0.0; var bew := 0.0; var fertig := -1
	for i in 220:
		await physics_frame; await process_frame; schick.call(); auf = maxf(auf, float(b.visual._t.l)); if b.rider._auf < 1.0: bew += 1.0
		if fertig < 0 and b.rider._stehend: fertig = i
	ok("Tuer geht bei ihm auf", auf > .8, "%.2f" % auf); ok("er steigt bei ihm aus", bew > 60.0 and fertig > 0, "%d Bilder Bewegung, steht nach %.1f s" % [int(bew), fertig / 60.0])
	# zu Fuss, dann einsteigen
	var m := Node3D.new(); var sk := GDScript.new(); sk.source_code = "extends Node3D\nvar n: Node3D; var st: RefCounted; var fuss: RefCounted; var nr := 2\nfunc _init() -> void: pass\n"; sk.reload(); m.set_script(sk); root.add_child(m); m.n = b; m.st = b.st
	var mf: RefCounted = MF.new(); mf._m = m; m.fuss = mf; var pl: Transform3D = b.global_transform * b.rider.auf_ab.platz(); var o: Vector3 = pl.origin + Vector3(-.12, 0, .1); var gi: float = pl.basis.get_euler().y
	for i in 30: mf._nachricht({t = "fuss", nr = 2, s = i + 1, a = 1, x = o.x, y = o.y, z = o.z, g = gi, v = 0.0, l = 0.0, u = 0.0, b = 0.0, j = 0, h = 0.0}); mf.lauf(1.0 / 60.0); mf.bild(1.0 / 60.0); await process_frame
	ok("er laeuft als Figur", mf.gang.r == b.rider and b.rider.top_level)
	mf._nachricht({t = "fuss", nr = 2, s = 99, a = 0}); a.rider.aufsteigen(a.rider.EinAus.EIN_S); auf = 0.0; bew = 0.0; var sprung := 0.0; var kopf := Vector3.INF; fertig = -1
	for i in 240:
		await physics_frame; await process_frame; schick.call(); auf = maxf(auf, float(b.visual._t.l)); if b.rider._auf < 1.0: bew += 1.0
		var k: Vector3 = b.rider.global_transform * (b.rider.P[b.rider.bi.head] as Vector3); if kopf != Vector3.INF:
			var w := k.distance_to(kopf); if w > .04: print("        Bild %d: %.3f m, _auf %.3f" % [i, w, b.rider._auf])
			sprung = maxf(sprung, w)
		kopf = k; if fertig < 0 and i > 20 and b.rider._auf >= 1.0: fertig = i
	ok("er steigt bei ihm durch die Tuer ein", auf > .8 and bew > 60.0 and fertig > 60, "Tuer %.2f, %d Bilder, sitzt nach %.1f s" % [auf, int(bew), fertig / 60.0]); ok("ohne Sprung", sprung < .12, "Kopf hoechstens %.3f m je Bild" % sprung)
	ok("Tuer ist wieder zu", float(b.visual._t.l) < .05, "%.2f" % float(b.visual._t.l)); ok("Figur gehoert wieder dem Auto", b.rider.gang == null and not b.rider.top_level)
	# Moped: ohne "auto" aendert sich nichts
	var s1: RefCounted = BS.new(); s1.clutch = .5; s1.body_z = .1; s1.clutch_kick = .3; var q: PackedByteArray = P.packe(s1, {}, 5); var e: Dictionary = P.entpacke(q); ok("Moped wie vorher", absf(float(e.clutch) - .5) < .01 if e.has("clutch") else not e.is_empty(), str(e.keys().size()))
	print("%d gut, %d schlecht" % [gut, schlecht]); quit(1 if schlecht else 0)
