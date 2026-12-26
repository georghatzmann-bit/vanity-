extends SceneTree
## Bilder von Polizei und Beamten.
##   tools/run.sh 1280x720 --script res://dev/polizei_bild.gd -- --art=figur --bilder=vorn,hinten,kopf,schreiben --aus=/pfad/praefix [--hour=15]
##   ... --art=szene --szenen=/pfad/szenen.json --aus=/pfad/praefix        (Streife im Dorf, siehe _szene)
var a := {}; var cam: Camera3D
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	cam = Camera3D.new(); cam.near = .05; cam.far = 6000.0; root.add_child(cam); cam.make_current(); root.get_node("Game").camera = cam
	if a.get("art", "figur") == "figur": await _figur()
	else: await _szene()
	quit()

func _knips(n: String, bilder := 8) -> void:
	for i in bilder: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%s.png" % [a.get("aus", "/tmp/polizei"), n]); print("Bild ", n)

func _figur() -> void:
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"]); root.get_node("Events").time_changed.emit(float(a.get("hour", 15.0)))
	var bo := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); bo.mesh = pm; var m := StandardMaterial3D.new(); m.albedo_color = Color(.22, .22, .21); m.roughness = .9; bo.material_override = m; root.add_child(bo); bo.position.y = 200.0
	var f: Node3D = load("res://scripts/life/police_beamter.gd").new(); root.add_child(f); f.baue(null); f.stelle(Vector2.ZERO, Vector2(.25, -1)); f.set("_y", 200.0); f.process_mode = Node.PROCESS_MODE_ALWAYS
	var ziel := Node3D.new(); root.add_child(ziel); ziel.global_position = Vector3(.3, 200.2, -2.4)
	for n: String in str(a.get("bilder", "vorn,hinten,kopf")).split(","):
		var von := Vector3(1.0, 1.35, -3.0); var nach := Vector3(0, .98, 0); var fov := 42.0; f.tu("stehen"); f.ziel_blick = null; f.weg = PackedVector2Array(); f.stelle(Vector2.ZERO, Vector2(.25, -1))
		match n:
			"hinten": von = Vector3(-1.1, 1.4, 3.0)
			"seite": von = Vector3(3.2, 1.2, .2)
			"kopf": von = Vector3(.42, 1.74, -.95); nach = Vector3(0, 1.70, 0); fov = 32.0
			"brust": von = Vector3(.4, 1.5, -1.5); nach = Vector3(0, 1.32, 0); fov = 40.0
			"guertel": von = Vector3(.9, 1.15, -1.0); nach = Vector3(0, .98, 0); fov = 40.0
			"schreiben", "abriss", "gruss", "schauen", "zeigen", "kelle": f.tu(n); f.ziel_blick = ziel; von = Vector3(1.3, 1.5, -2.2); nach = Vector3(0, 1.15, 0)
			"schreibennah": f.tu("schreiben"); f.ziel_blick = ziel; von = Vector3(.55, 1.62, -1.15); nach = Vector3(0, 1.25, -.2); fov = 45.0
			"gehen", "gehen2", "gehen3": f.gehe(PackedVector2Array([Vector2(0, -9)])); von = Vector3(3.0, 1.2, -2.6); nach = Vector3(0, .95, -1.6)
			"sitz": f.stelle(Vector2.ZERO, Vector2(0, -1)); f.sitze("lenken"); f.global_position = Vector3(0, 200.45, 0); von = Vector3(2.2, 1.3, -1.2); nach = Vector3(0, .7, -.3)
			"sitzkelle": f.stelle(Vector2.ZERO, Vector2(0, -1)); f.sitze("beifahrer"); f.kelle_raus = 1.0; f.global_position = Vector3(0, 200.45, 0); von = Vector3(1.8, 1.3, -1.9); nach = Vector3(.2, .8, -.2)
		cam.fov = fov; cam.look_at_from_position(von + Vector3.UP * 200.0, nach + Vector3.UP * 200.0)
		var schritte := {gehen = 60, gehen2 = 67, gehen3 = 74, gruss = 40, zeigen = 50}.get(n, 50) as int
		for i in schritte: f._process(.033)
		await _knips(n, 5)

# ================================================================ Streife im Dorf
var pol: Node3D; var puppe: Node3D; var moped: Node3D; var netz: RefCounted
## Zeit laufen lassen, ohne jedes Bild zu zeichnen; die letzten Bilder werden gezeichnet (Schatten, Belichtung)
func _zeit(sek: float, bis: Callable = Callable()) -> void:
	RenderingServer.render_loop_enabled = false; var t := 0.0
	while t < sek:
		await process_frame; t += 1.0 / 30.0; _moped_mit()
		if bis.is_valid() and bis.call(): break
	RenderingServer.render_loop_enabled = true
func _moped_mit() -> void:
	if moped: moped.apply_remote(puppe.st)
func _blick(ziel: Node3D, von: Vector3, nach: Vector3, fov := 50.0) -> void:
	var t := ziel.global_transform; var h := -t.basis.z; h.y = 0; h = h.normalized(); var r := Vector3(-h.z, 0, h.x); var o := t.origin
	cam.fov = fov; cam.look_at_from_position(o + r * von.x + Vector3.UP * von.y - h * von.z, o + r * nach.x + Vector3.UP * nach.y - h * nach.z)
func _foto(n: String, bilder := 6) -> void:
	for i in bilder: _moped_mit(); await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%s.png" % [a.get("aus", "/tmp/polizei"), n]); print("Bild ", n, "  Aufrufe ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  Dreiecke ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
func _linie(orte: Array) -> RefCounted:
	var ids := PackedInt64Array([netz.knoten(Vector2(orte[0][0], orte[0][1]))])
	for i in range(1, orte.size()): ids.append_array(netz.weg(ids[-1], netz.knoten(Vector2(orte[i][0], orte[i][1])), false, ids[-2] if ids.size() > 1 else -1).slice(1))
	return netz.linie(ids, false)
func _wagen_auf(w: Node3D, l: RefCounted, wo: float, v := 9.0) -> void: w.parken = false; w.halt_bei = Vector2.INF; w.fern = false; w.collision_layer = 8; w.setze(l, wo); w.v = v; w.set_meta("vorrat", PackedInt64Array()); w.set_meta("auftrag", "streife"); w.set_meta("nie_fern", true)

func _szene() -> void:
	var g: Node = root.get_node("Game"); var ev: Node = root.get_node("Events"); g.start_new(); g.in_menu = false; g.settings.quality = 3
	var welt: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(Array(str(a.get("sys", "sky,ground,buildings")).split(","))); welt.sys.ground.load_all_collision()
	pol = load("res://scripts/life/police.gd").new(); root.add_child(pol); pol.setup(welt); netz = pol.netz; g.world = welt
	ev.say.connect(func(w: String, t: String, _s: float) -> void: print("   ", w, ": ", t))
	puppe = load("res://dev/test_polizei.gd").Puppe.new(); puppe.netz = netz; root.add_child(puppe); g.player = puppe
	moped = load("res://scripts/bike/bike.gd").new(); root.add_child(moped); moped.set_remote(true); moped.setup(g.config()); moped.collision_layer = 0
	var orte := [[15, 975], [35, 939], [0, 804], [-93, 509], [-124, 448]]; var l := _linie(orte); var w: Node3D = pol.wagen[0]; _wagen_auf(pol.wagen[1], _linie([[-458, 610], [-376, 752], [-310, 889]]), 20.0)
	for n: String in str(a.get("bilder", "fahrt")).split(","):
		var nacht := n.ends_with("_n"); ev.time_changed.emit(22.4 if nacht else float(a.get("hour", 15.0))); g.state.hour = 22.4 if nacht else 15.0; pol._ende(); pol.akte.clear(); if pol._optik(w): pol._optik(w)._tuer_z = 0.0
		match n.trim_suffix("_n"):
			"fahrt":
				puppe.linie = null; puppe.setze(Vector2(1200, 1500), Vector2(0, 1)); _wagen_auf(w, l, 88.0, 11.0); await _zeit(1.2); _blick(w, Vector3(3.6, 1.35, -7.2), Vector3(-.2, .75, -.4), 42.0); await _foto(n)
				_blick(w, Vector3(-4.6, 1.7, 7.4), Vector3(0, .8, 0), 44.0); await _foto(n + "_h", 3)
			"jagd":
				load("res://scripts/law/zulassung.gd").abmelden("s51"); puppe.linie = l; puppe.s = 82.0; puppe.v = 14.0; puppe.ziel = 16.0; puppe.st.headlight = true; _wagen_auf(w, l, 66.0, 14.0); pol._erster = w; pol.phase = 1; pol._verfolgen(); await _zeit(1.6)
				_blick(puppe, Vector3(-3.4, 1.25, -9.5), Vector3(.2, 1.0, 5.0), 27.0); await _foto(n); _blick(w, Vector3(2.6, 2.3, 8.5), Vector3(-.2, 1.0, -9.0), 58.0); await _foto(n + "_h", 4)
			"kontrolle", "kelle":
				g.state.money = 500; load("res://scripts/law/zulassung.gd").abmelden("s51"); g.state.bikes.s51.parts.kennzeichen = "ken_ohne"; puppe.linie = l; puppe.s = 82.0; puppe.v = 11.0; puppe.ziel = 11.0; puppe.quer = 1.0; puppe.st.headlight = true; _wagen_auf(w, l, 64.0, 11.0); pol._anhalten(w); await _zeit(1.8)
				if n.begins_with("kelle"): _blick(w, Vector3(4.4, 1.55, -5.4), Vector3(.7, 1.05, -.2), 40.0); await _foto(n); continue
				puppe.ziel = 0.0; await _zeit(30.0, func() -> bool: return pol.phase == 4); await _zeit(1.15); _blick(w, Vector3(4.2, 1.5, -3.0), Vector3(.9, .85, -.1), 46.0); await _foto(n + "_aus", 3)
				await _zeit(12.0, func() -> bool: return pol._optik(w).am_moped()); print("   Phase ", pol.phase, " Schritt ", pol._kschritt, " Zustand ", pol._optik(w)._z)
				_blick(puppe, Vector3(2.4, 1.55, -4.2), Vector3(.3, .95, 1.0), 48.0); await _foto(n, 5); await _zeit(1.0); _blick(puppe, Vector3(-3.2, 1.7, -2.6), Vector3(.4, .95, .4), 48.0); await _foto(n + "_b", 4)
			"tuer":
				puppe.linie = null; puppe.setze(Vector2(1200, 1500), Vector2(0, 1)); _wagen_auf(w, l, 88.0, 0.0); w.parken = true; w.set_meta("park_t", 999.0); w.sonder = true; w.set_meta("kelle", true); await _zeit(1.0); var o: Node = pol._optik(w); o._tuer_z = 1.0; await _zeit(1.5)
				_blick(w, Vector3(3.3, 1.45, 1.9), Vector3(.7, .75, -.3), 42.0); await _foto(n, 4); _blick(w, Vector3(3.4, 1.5, -2.6), Vector3(.8, .8, .1), 42.0); await _foto(n + "_v", 3); _blick(w, Vector3(1.0, 1.75, 4.6), Vector3(.1, 1.45, 0), 38.0); await _foto(n + "_h", 3)
			"stelle":                                                # Kontrollstelle am Strassenrand: winken, dann ein Auto pruefen
				puppe.linie = null; puppe.setze(Vector2(1200, 1500), Vector2(0, 1)); cam.global_position = Vector3(1200, 60, 1500); await _zeit(.3); w.set_meta("nie_fern", true); seed(int(a.get("saat", 1)))
				print("   aufgebaut ", pol.stelle.aufbauen(w, Vector2(1200, 1500)), " bei ", w.mitte().round()); pol.stelle.rest = 9999.0; _blick(w, Vector3(5.5, 1.7, -9.0), Vector3(1.0, 1.0, 0), 44.0); await _zeit(4.0); _blick(w, Vector3(-3.6, 1.65, -11.5), Vector3(1.0, 1.0, 0), 40.0); w.set_meta("posten", 2); await _zeit(2.0); await _foto(n, 4)
				_blick(w, Vector3(6.4, 1.8, 5.0), Vector3(.8, 1.0, -1.5), 50.0); await _foto(n + "_v", 4); var re := Vector2(-w.h.y, w.h.x); w.set_meta("posten_auto", w.mitte() - w.h * 8.6 + re * .3); w.set_meta("posten", 3); await _zeit(8.0); _blick(w, Vector3(-4.6, 1.7, -13.5), Vector3(1.2, 1.0, -5.0), 46.0); await _foto(n + "_auto", 4)
				w.set_meta("posten", 0); await _zeit(1.6); _blick(w, Vector3(-4.2, 1.7, 7.0), Vector3(.2, .9, 0), 46.0); await _foto(n + "_rein", 4); await _zeit(9.0); print("   wieder im Wagen ", pol._optik(w).im_wagen())
			"posten":
				puppe.linie = null; puppe.setze(Vector2(1200, 1500), Vector2(0, 1)); cam.fov = 58.0; var geo: Node = root.get_node("Geo"); cam.look_at_from_position(Vector3(-52, geo.height(-52, 986) + 1.8, 986), Vector3(-60, geo.height(-60, 969) + 2.6, 969)); await _zeit(.5); await _foto(n)
