extends SceneTree
## Bilder vom DRAG RACE auf der echten Straße, ohne Häuser (das ganze Spiel braucht mit Software-Grafik über 8 GB): Einstellen, Aufstellen, Ampel, Lauf, Zettel. Gemalt wird nur für die Bilder.
##   ZT_TIMEOUT=600 tools/run.sh 1280x720 --fixed-fps 60 --script res://dev/rennen_studio.gd -- --out=/pfad/ [--stufe=niedrig] [--moped=ninja] [--gegner=olli] [--stunde=20]
var a := {}; var g: Node; var ui: Node; var k: Node; var S: GDScript; var out := ""; var b0: RefCounted
func _initialize() -> void: _run.call_deferred()
func bild(n: String) -> void:
	if DisplayServer.get_name() == "headless": print("BILD %s ph %s s %.1f" % [n, k.ph, k.ich.s if k.ich else 0.0]); return
	if a.has("nur") and not n.left(1) in str(a.nur): return
	RenderingServer.render_loop_enabled = true; for i in 3: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(out + n + ".png"); print("BILD %s ph %s s %.1f" % [n, k.ph if k else "", k.ich.s if k and k.ich else 0.0]);; RenderingServer.render_loop_enabled = false
func bis(f: Callable, s: float) -> bool:
	for i in int(s * 60.0):
		if f.call(): return true
		await process_frame
	return bool(f.call())
func takt(n: int) -> void: for i in n: await process_frame
func lenk() -> float:
	var b: RigidBody3D = g.player; var r: Vector2 = S.ri(k.r.ort, k.ich.s + 6.0); var q: Vector2 = S.lage(k.r.ort, k.vorn(b)); var hz := -b.global_basis.z; var qv: float = Vector2(b.linear_velocity.x, b.linear_velocity.z).dot(Vector2(-r.y, r.x)); return clampf(-(q.y - S.SPUR[int(k.r.spur)]) * .10 - qv * .10 - r.angle_to(Vector2(hz.x, hz.z)) * 1.6, -1.0, 1.0)
func roll() -> bool:
	if k.ph == "stell" and k.ich: g.player.drive = {gas = .45 if k.ich.s < -3.0 and g.player.st.speed < 3.0 else 0.0, lenk = lenk() if g.player.st.speed > .5 else 0.0}
	return k.ph == "ampel"
func voll(s: float) -> Callable: return func() -> bool:
	if k.ich == null or not k.ph in ["ampel", "lauf"]: return true
	g.player.drive = {gas = 1.0 if k.jetzt() - float(k.r.gruen) > 220.0 else 0.0, lenk = lenk() if g.player.st.speed > 1.0 else 0.0}; return k.ich.s > s
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = str(a.out); DirAccess.make_dir_recursive_absolute(out); S = load("res://scripts/rennen/strecken.gd"); b0 = load("res://dev/ui_buehne.gd").new(self); g = root.get_node("Game"); ui = b0.ui; RenderingServer.render_loop_enabled = false
	g.settings.preset = a.get("stufe", "niedrig"); g.settings.pannen = false; g.settings.verschleiss = "aus"; g.state.weather = "klar"; g.state.hour = float(a.get("stunde", "17")); g.state.money = 200; g.state.km = 60.0; var mo: String = a.get("moped", "ninja"); g.state.bikes[mo] = g.stock_config(mo); g.state.current = mo
	var welt: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(welt); g.world = welt; await welt.build(["sky", "ground"] + ([] if a.has("karg") else ["nature"])); root.get_node("Events").time_changed.emit(g.state.hour)
	b0.p.queue_free(); var b: RigidBody3D = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(g.stock_config(mo)); b.motor.auto = true; g.player = b; b.freeze = true; var p0: Vector2 = S.punkt("moensheimer", -30.0); b.global_position = Vector3(p0.x, S.Strecke.hoehe(p0) + 1.0, p0.y)
	for s in range(-60, 420, 60): var q: Vector2 = S.punkt("moensheimer", s); welt.sys.ground.ensure_collision(Vector3(q.x, 0, q.y), 80.0); await takt(3)
	var cam: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(cam); cam.follow(b); cam.schnitt(); cam.cam.make_current(); g.camera = cam.cam; b.freeze = false; g.in_menu = false; ui.start_game()
	if a.has("karg"): root.scaling_3d_scale = .5; cam.cam.far = 260.0; for q: Node in welt.find_children("*", "DirectionalLight3D", true, false): q.shadow_enabled = false          # sonst rechnet die Software-Grafik Minuten an einem Bild
	k = load("res://scripts/rennen/rennen.gd").new(); root.add_child(k); await takt(60)
	var ge: String = a.get("gegner", "olli"); k.geld.fach().blatt = {ort = "moensheimer", lang = 201, einsatz = 20, gegner = ge}; ui.schliesse_alle(); await takt(30); ui.oeffne("rennen", {}); await takt(50); await bild("1_einstellen")
	ui.schliesse_alle(); await takt(20)
	print("allein: '", k.allein(ge, "moensheimer", 201, 20), "'"); await bis(func() -> bool: return k.ph == "stell", 6.0); await takt(50); await bild("2_schwenk")
	await takt(130); await bild("3_aufstellen")
	for i in 150: g.player.drive = {gas = 1.0, bremse = 1.0}; await process_frame
	await bild("4_burnout"); g.player.drive = {}; await bis(roll, 25.0); await bis(func() -> bool: return k.gelb() >= 2, 5.0); g.player.drive = {}; await bild("5_ampel"); await bis(func() -> bool: return k.gelb() == 4, 3.0); await bild("6_gruen")
	await bis(voll(25.0), 20.0); await bild("7_lauf"); await bis(voll(190.0), 40.0); await bild("8_ziel"); await bis(func() -> bool: g.player.drive = {bremse = .8, vorn = .4}; return k.ph == "ende", 30.0); await takt(60); await bild("9_zettel"); b0.zurueck(); quit()
