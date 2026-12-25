extends SceneTree
## Zusammenspiel ohne Bild: echtes Moped (Physik), HUD, Jobs, Polizei-Recht, Missionen und Netz in einem Spiel, wie main.gd es startet, nur mit Boden statt ganzer Stadt.
##   cd game && godot --headless --path . --script res://dev/test_zusammen.gd        Startet selbst einen zweiten Prozess als Mitspieler.
const P := {ui = "res://scripts/ui/ui.gd", bike = "res://scripts/bike/bike.gd", cam = "res://scripts/camera/camera_rig.gd", missions = "res://scripts/missions/missions.gd", net = "res://scripts/net/net.gd", economy = "res://scripts/career/economy.gd", jobs = "res://scripts/jobs/jobs.gd"}
const PORT := 24788
var g: Node; var ev: Node; var geo: Node; var mod := {}; var bike: Node3D; var fails := 0; var checks := 0; var ende := []; var gast := false; var geld0 := 0; var alt := {}
func _initialize() -> void: _run.call_deferred()
func ok(name: String, cond: bool, info := "") -> void:
	checks += 1; if not cond: fails += 1
	print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])
func mk(k: String) -> Node:
	if not ResourceLoader.exists(P[k]): return null
	var n: Node = load(P[k]).new(); n.name = k; root.add_child(n); mod[k] = n; return n
func bis(sek: float, c := Callable()) -> bool:
	var e := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame; if c.is_valid() and c.call(): return true
	return false
func taste(a: String, an: bool) -> void:
	if an: Input.action_press(a)
	else: Input.action_release(a)
func _run() -> void:
	gast = OS.get_cmdline_user_args().has("--gast"); g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); Engine.max_fps = 60
	if not gast: for f: String in [g.SAVE, g.SETTINGS]: alt[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	g.state = g.new_state(); g.settings = g.default_settings(); g.settings.name = "Gast" if gast else "Chef"; g.in_menu = true; load("res://scripts/core/input_setup.gd").setup(); ev.mission_ended.connect(func(d: Dictionary, o: bool) -> void: ende.append([d.id, o])); ev.toast.connect(func(a: String, b: String, _k: String) -> void: print("   [Meldung] ", a, " / ", b))
	mk("economy"); mk("ui"); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["ground"]); g.world = w
	for k: String in ["missions", "jobs"]: var n := mk(k); if n and n.has_method("build"): await n.build(w)
	mk("net"); mod.net.upnp_an = false
	if gast: var da: bool = await mod.net.join("127.0.0.1:%d" % PORT); if not da: quit(1); return
	g.in_menu = false; bike = load(P.bike).new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(Vector3(15, w.sys.ground.ground_y(15.0, 975.0) + .05, 975), -.6); mk("cam").follow(bike); mod.ui.start_game()
	if gast: await _mitspieler()
	else: await _chef()
	mod.net.leave()
	for f: String in alt:
		if alt[f] == null: DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		else: var d := FileAccess.open(f, FileAccess.WRITE); d.store_buffer(alt[f]); d.close()
	if not gast: print("\n%d Pruefungen, %d Fehler" % [checks, fails])
	quit(mini(fails, 100))
func _mitspieler() -> void:
	taste("gas", true); await bis(60.0, func() -> bool: return not mod.net.online); taste("gas", false)
func _chef() -> void:
	mod.missions.start_story(); print("   sofort: ", mod.missions.current.get("id"), " ", ende); await bis(2.0); print("   danach: ", mod.missions.current, " ", ende); print("   Kapitel ", mod.missions.kapitel(), " beschaeftigt: ", mod.missions._beschaeftigt()); ok("Neues Spiel ist freie Fahrt", mod.missions.current.is_empty()); ok("Geschichte laeuft an", mod.missions.start("kap0") and mod.missions.current.get("id", "") == "kap0", str(mod.missions.current.get("text", ""))); var a := bike.global_position; taste("gas", true); await bis(7.0); taste("gas", false)
	ok("Moped faehrt", bike.global_position.distance_to(a) > 8.0, "%.0f m, %.0f km/h" % [bike.global_position.distance_to(a), bike.st.speed * 3.6]); mod.missions.abort(); await bis(.5); ok("abgebrochen", mod.missions.current.is_empty())
	for id: String in mod.missions.Katalog.ids(): mod.missions.fach("liste")[id] = {mal = 1, medaille = 1, best = 9999.0}
	mod.missions.fach("geschichte").kap = 8; ok("Rennen startet", mod.missions.start("r_altstadt")); await bis(2.5); var s: Dictionary = mod.missions.Kurse.strecke("altstadt"); ok("steht am Start", Vector2(bike.global_position.x, bike.global_position.z).distance_to(s.start) < 9.0); taste("gas", true); await bis(6.5); taste("gas", false)
	ok("Rennen laeuft mit Gegnern", mod.missions.lauf != null and mod.missions.lauf.t > 2.0 and mod.missions.lauf.gegner.size() == 2, "t %.1f s, vorderster Gegner %.0f m" % [mod.missions.lauf.t if mod.missions.lauf else -1.0, mod.missions.lauf.gegner.map(func(q: Node3D) -> float: return q.s).max() if mod.missions.lauf else 0.0]); mod.missions.abort(); await bis(.5)
	ok("Spiel offen", await mod.net.host(PORT)); var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://dev/test_zusammen.gd", "--", "--gast"]); ok("Gast kommt", await bis(50.0, func() -> bool: return mod.net.players.size() == 2)); var weg := [0.0, Vector3.INF, INF]
	await bis(14.0, func() -> bool:
		if not mod.net.players.has(2): print("   Gast ist weg: ", mod.net.status); return true
		var k: Node3D = mod.net.players[2].knoten; if k.letzt.is_empty(): return false
		var o: Vector3 = k.ort(); if weg[1] == Vector3.INF: weg[2] = o.distance_to(bike.global_position)
		if weg[1] != Vector3.INF: weg[0] += minf(o.distance_to(weg[1]), 5.0)
		weg[1] = o; return false)
	ok("Gast erscheint beim Gastgeber", weg[2] < 40.0,          # net.gd _zum_gastgeber: naechste Strasse (bis 30 m), dort 3 bis 8 m hinter ihm
		 "%.1f m" % weg[2]); ok("Gast faehrt sichtbar", weg[0] > 15.0, "%.0f m gesehen" % weg[0]); ok("online: Kamera weiss Bescheid", mod.net.online and mod.net.is_in_group("net")); ok("Spieler unversehrt", is_instance_valid(bike) and bike.global_position.y > geo.height(bike.global_position.x, bike.global_position.z) - 2.0)
	mod.net.leave(); await bis(2.0); if OS.is_process_running(pid): OS.kill(pid)
