extends SceneTree
## Kurze Bildfolge der Lenkung auf leerer Strasse, dieselbe Hand wie im Messstand: --strecke= --ab=Meter --sek=6 --ziel=Ordner --jede=10 --moped= --fahrer=
const Mess := preload("res://dev/lenk_mess.gd"); const Orte := preload("res://dev/lenk_film.gd").Orte
var a := {}
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	RenderingServer.render_loop_enabled = false
	var g := root.get_node("Game"); var geo := root.get_node("Geo"); g.settings = g.default_settings(); g.settings.pannen = false; g.settings.verschleiss = "aus"; g.settings.stufe_auto = false; g.settings.preset = "niedrig"; g.state = g.new_state(); g.state.hour = 15.5; g.state.weather = "klar"
	load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; var netz = load("res://scripts/life/netz.gd").new(); netz.laden()
	if ResourceLoader.exists("res://scripts/bike/strassenblick.gd"): load("res://scripts/bike/strassenblick.gd").quelle = netz
	var welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground"]); netz.boden = welt.sys.ground; print("Welt fertig ", Time.get_ticks_msec())
	var li: PackedVector3Array = netz.linie(netz.route(Orte[a.strecke][0], Orte[a.strecke][1]), 2.0, 1.0); li = li.slice(int(str(a.get("ab", "0")))); var f = Mess.Mensch.new(); var w: Dictionary = Mess.FAHRER[str(a.get("fahrer", "ruhig"))]
	for n: String in w: f.set(n, w[n])
	f.linie(li); if f.has_method("bereit"): f.bereit()
	var b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(g.stock_config(str(a.get("moped", "s51")))); b.assist = .6; b.motor.auto = true; g.player = b
	var kam = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(kam); kam.follow(b); var s0: Vector2 = f.start(); var r: Vector2 = f.richtung()
	var so := DirectionalLight3D.new(); so.rotation = Vector3(-.9, .7, 0); so.light_energy = 1.1; so.shadow_enabled = false; root.add_child(so); var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.62, .74, .86); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.8, .84, .9); e.ambient_light_energy = .7; we.environment = e; root.add_child(we)
	b.freeze = true; b.global_position = Vector3(s0.x, li[0].y + 1.0, s0.y); for i in 40: await physics_frame
	b.freeze = false; var hit: Dictionary = geo.ray_ground(root.get_world_3d(), s0.x, s0.y); b.teleport(Vector3(s0.x, (hit.position.y if hit else li[0].y) + .05, s0.y), atan2(-r.x, -r.y)); for i in 40: await physics_frame
	var v0 := float(str(a.get("v", "38"))) / 3.6; var vo: Vector3 = -b.global_basis.z; b._dv += vo * v0
	for wh in [b.wf, b.wr]: wh.w = v0 / wh.R
	var gi := 1
	while gi < b.motor.gears.size() - 1 and v0 / b.wr.R * b.motor.gears[gi] * 9.55 > b.motor.n_peak * .85: gi += 1
	b.motor.gear = gi; b.motor.w = v0 / b.wr.R * b.motor.gears[gi]
	b.st.headlight = false; root.msaa_3d = Viewport.MSAA_DISABLED
	var n := 0; var nr := 0; var jede := int(str(a.get("jede", "10"))); f.zeit = 0.0
	while f.zeit < float(str(a.get("sek", "6"))) and not f.fertig:
		b.drive = f.tick(1.0 / 60.0, b); await physics_frame; await process_frame
		if n % jede == 0: RenderingServer.force_draw(false); var im := root.get_texture().get_image(); im.save_jpg("%s/%03d.jpg" % [a.ziel, nr], .9); nr += 1; print("%d (%d ms) t %.2f %3.0f km/h Lage %4.0f Taste %d neben %.2f" % [nr, Time.get_ticks_msec(), f.zeit, b._v.length() * 3.6, rad_to_deg(b.st.lean), f._h, f.werte[-1] if f.werte.size() else 0.0])
		n += 1
	quit()
