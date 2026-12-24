extends SceneTree
## Bilder der Missionen im Spiel (Tore, Gegner, Leonie, Einblendungen, Mitspieler). Aufruf:
## tools/run.sh 1280x720 --script res://dev/missionen_studio.gd -- --sys=sky,ground,buildings --out=/pfad/ [--nur=start,rennen,tor,leonie,kerze,ergebnis,nacht,netz]
const Strecke := preload("res://scripts/jobs/strecke.gd")
var g: Node; var ev: Node; var geo: Node; var m: Node; var p: Node3D; var cam: Camera3D; var a := {}; var aus := "/tmp/"; var b: RefCounted
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	aus = a.get("out", "/tmp/"); g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); var alt := {}
	for f: String in [g.SAVE, g.SETTINGS]: alt[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	g.state = g.new_state(); g.settings = g.default_settings(); g.state.money = 1240; g.in_menu = true; load("res://scripts/core/input_setup.gd").setup(); cam = Camera3D.new(); cam.far = 6000; cam.near = .05; cam.fov = 68; root.add_child(cam); cam.make_current(); g.camera = cam
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(a.get("sys", "sky,ground")).split(","))); g.world = w
	p = load("res://scripts/bike/bike.gd").new(); root.add_child(p); p.set_remote(true); p.setup(g.config()); p.collision_layer = 0; g.player = p; p.st.engine_on = true; p.st.headlight = true
	for f: String in ["res://scripts/career/economy.gd", "res://scripts/ui/ui.gd"]: var n: Node = load(f).new(); root.add_child(n)
	m = load("res://scripts/missions/missions.gd").new(); root.add_child(m); await m.build(w); m.set_physics_process(false); m.fach("geschichte").kap = 8; g.in_menu = false
	var ui := get_first_node_in_group("ui"); if ui.has_method("start_game"): ui.start_game()
	setze(Vector2(15, 975), Vector2(0, -1), 0.0); await takt(3)
	for n: String in str(a.get("nur", "start,rennen,tor,leonie,kerze,ergebnis")).split(","): var t := Time.get_ticks_msec(); await call("b_" + n); print("%s %d ms" % [n, Time.get_ticks_msec() - t])
	for f: String in alt:
		if alt[f] == null: DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		else: var d := FileAccess.open(f, FileAccess.WRITE); d.store_buffer(alt[f]); d.close()
	quit()
func setze(q: Vector2, d: Vector2, v: float) -> void:
	var y := Strecke.hoehe(q); p.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Vector3(q.x, y, q.y)); p.st.transform = p.global_transform; p.st.speed = v; p.st.velocity = Vector3(d.x, 0, d.y) * v; p.st.contact_f = true; p.st.contact_r = true; p.st.gear = 0 if v < 1.0 else 3; p.st.rpm = 1500 if v < 1.0 else 6200; p.st.susp_f = .035; p.st.susp_r = .045; p.apply_remote(p.st); p.global_transform = p.st.transform
func takt(n: int, dt := 1.0 / 30.0) -> void:
	for i in n: m._physics_process(dt); if i % 3 == 0: await process_frame
func kam(zurueck: float, hoch: float, seite := 0.0, vor := 6.0) -> void:
	var o := p.global_position; var f := -p.global_basis.z; var r := p.global_basis.x; cam.look_at_from_position(o - f * zurueck + r * seite + Vector3.UP * hoch, o + f * vor + Vector3.UP * 1.0)
func foto(n: String, bilder := 8) -> void:
	for i in bilder: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(aus + n + ".png")
func stunde(h: float) -> void: g.state.hour = h; ev.time_changed.emit(h)
func frei() -> void: for id: String in m.Katalog.ids(): m.fach("liste")[id] = {mal = 1, medaille = 1, best = 9999.0}
func fahre(pts: PackedVector2Array, von: int, bis: int, v: float) -> void:
	for i in range(von, bis): var d := (pts[i + 1] - pts[i]).normalized(); setze(pts[i], d, v); m._physics_process(2.0 / v); if i % 4 == 0: await process_frame
func b_start() -> void:
	stunde(10.5); frei(); m.start("z_altstadt"); while m.lauf.t < -1.75: await takt(1)
	kam(4.6, 2.0, .7); await foto("start", 5); m.abort()
func b_rennen() -> void:
	stunde(17.8); frei(); m.start("r_roemer"); while m.lauf.t < -.4: await takt(1)
	kam(5.2, 2.3, 1.6); await foto("rennen_start", 6); await takt(30); var s: Dictionary = m.lauf._s; await fahre(s.pts, 7, 24, 9.0); kam(4.6, 1.9, .5, 9.0); await foto("rennen", 5); m.abort()
func b_tor() -> void:
	stunde(15.0); frei(); m.start("z_wanne"); while m.lauf.t < 0.0: await takt(2)
	var s: Dictionary = m.lauf._s; var i: int = s.tore[0].i; await fahre(s.pts, 7, i - 9, 12.0); kam(4.4, 1.7, .4, 9.0); await foto("tor", 5); await fahre(s.pts, i - 9, i + 1, 12.0); kam(4.4, 1.7, .4, 9.0); await foto("tor_durch", 2); m.abort(); m.start("z_altstadt"); while m.lauf.t < 0.0: await takt(2)
	s = m.lauf._s; m.lauf.tor_i = s.tore.size() - 1; for x: Node in m.lauf._tore: x.queue_free()
	m.lauf._tore.clear(); m.lauf._tor_bauen(); i = s.tore[-1].i; m.lauf._i = i - 12; await fahre(s.pts, i - 12, i - 8, 8.0); kam(4.4, 1.7, .4, 9.0); await foto("tor_ziel", 6); m.abort()
func b_leonie() -> void:
	stunde(14.0); m.fach("geschichte").kap = 2; m.leonie.neu(false); setze(Vector2(11.5, 975.4), Vector2(-.6, -.8).normalized(), 0.0); await takt(8); kam(3.6, 1.8, 1.7, 2.0); await foto("leonie", 6); m.leonie.aufsteigen(); await takt(45); kam(-3.2, 1.5, 1.8, .3); await foto("leonie_auf", 6); m.fach("geschichte").kap = 8; m.leonie.dabei = false; p.set_passenger(false)
func b_kerze() -> void:
	stunde(12.0); var o: Vector2 = m.kerzen.orte[3]; setze(o + Vector2(3.2, 2.2), Vector2(-.8, -.55).normalized(), 0.0); await takt(26); kam(2.6, 1.5, .8, 3.0); await foto("kerze", 6)
func b_ergebnis() -> void:
	stunde(16.0); frei(); m.leonie.dabei = true; m.leonie.laune = .8; var s: Dictionary = m.Kurse.strecke("panorama"); setze(s.pts[20], s.dir, 9.0); await takt(6); m.anzeige.ergebnis({ok = true, titel = "Panorama-Runde", text = "Gold: 1:16,67", medaille = 3, geld = 150, rekord = true, best = 76.67, neu = "Heimsheim komplett"}); kam(4.4, 1.7, .4, 9.0); await foto("ergebnis", 12); m.leonie.dabei = false
func b_nacht() -> void:
	stunde(22.6); frei(); m.start("r_nacht"); while m.lauf.t < .3: await takt(1)
	var s: Dictionary = m.lauf._s; await fahre(s.pts, 7, 30, 9.0); kam(4.6, 1.9, .5, 9.0); await foto("nacht", 6); m.abort()
