extends SceneTree
## Pruefstand fuer Himmel, Effekte und Kamera mit echtem Moped. tools/run.sh 960x540 --fixed-fps 30 --script res://dev/himmel_test.gd -- --plan=/pfad/plan.json [--sys=sky,ground,fx] [--voll]
## plan: [{ort:[x,z,gier_grad], hour, weather, mode, drive:{gas,..}, v: m/s Start, vor: Bilder, bilder: Anzahl, alle: Abstand, out:"/tmp/x", tun:"explosion"}]
## Standbild ohne Moped: {cam:[x,"g+2",z], look:[..], fov, hour, weather, frames, out:"/tmp/x.png", env:{glow_enabled:false}, attr:{..}, setze:{nitro:1}, wolken:[2048,56,1]}   --ohne_moped laesst das Moped ganz weg
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var G := root.get_node("Game"); var ev := root.get_node("Events"); var geo := root.get_node("Geo"); load("res://scripts/core/input_setup.gd").setup(); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(a.get("sys", "sky,ground,fx")).split(","))); G.in_menu = false
	var frei := Camera3D.new(); frei.far = 7000; frei.near = .06; root.add_child(frei); w.sys.sky.uhr_an(false); var b: Node3D = null; var rig: Node = null
	if not a.has("ohne_moped"):
		b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); var c: Dictionary = G.config() if G.has_save() else G.stock_config("s51"); if a.has("bike"): c = G.stock_config(a.bike)
		if a.has("teile"): for t in str(a.teile).split(","): c.parts[t.get_slice(":", 0)] = t.get_slice(":", 1)
		b.setup(c); G.player = b; rig = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(b)
	if a.has("tag"): root.get_node("Game").settings.preset = a.tag; ev.graphics_changed.emit(a.tag)
	for s: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(a.plan)):
		ev.time_changed.emit(float(s.get("hour", 15))); ev.weather_changed.emit(str(s.get("weather", "klar"))); w.sys.sky.sofort()
		if s.has("teile") and b: var c3: Dictionary = G.stock_config(str(s.get("bike", "s51"))); c3.parts.merge(s.teile, true); b.setup(c3)
		if s.has("cam"): await _stand(s, frei, geo, w); continue
		if rig: rig.cam.make_current(); G.camera = rig.cam
		var o: Array = s.ort; var gr: Node = w.sys.ground; var p := Vector3(o[0], geo.height(o[0], o[1]), o[1])
		if gr.has_method("ensure_collision"): gr.ensure_collision(p, 90.0)
		p.y = gr.ground_y(p.x, p.z, p.y) + .05; b.teleport(p, deg_to_rad(float(o[2]))); b.nitro_fill = 1.0; b.hitze = float(s.get("hitze", .6)); rig.mode = str(s.get("mode", "verfolger")); rig._r.seed = int(s.get("saat", 7)); b.drive = s.get("drive", {})
		if s.has("v"): await physics_frame; await physics_frame; await physics_frame; b.add_impulse(-Basis(Vector3.UP, deg_to_rad(float(o[2]))).z * float(s.v))
		if s.has("schau"): await _schau(s, b); continue
		root.disable_3d = true
		for i in int(s.get("vor", 60)): await process_frame
		if s.has("drive2"): b.drive = s.drive2
		for i in int(s.get("vor2", 0)): await process_frame
		root.disable_3d = false
		if s.get("tun", "") == "explosion": w.sys.fx.explosion(b.global_position - b.global_basis.z * 9.0 + b.global_basis.x * 2.0 + Vector3.UP * .4, 1.0)
		if s.get("tun", "") == "funken": for i in 14: w.sys.fx.funken(b.global_position - b.global_basis.z * (3.0 + .12 * i) + b.global_basis.x * .3 + Vector3.UP * .08, b.global_basis.z + Vector3.UP * .25, 6, 7.0)
		if s.has("setz"): for k: String in s.setz: b.set(k, s.setz[k])
		if s.get("tun", "") == "knallen": for n: Node in b.find_children("*", "", true, false) + w.sys.fx.get_children() + b.get_parent().get_children(): if n.has_method("fehlzuendung"): n.fehlzuendung(1.2)
		var t := Time.get_ticks_msec()
		for i in int(s.get("bilder", 1)):
			for k in int(s.get("alle", 6)): await process_frame
			await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [s.out, i]); print("%s_%d  %d ms  v=%.1f  spin=%.1f  pitch=%d %s  Aufrufe %d  Dreiecke %d  Kamera %s Moped %s" % [s.out, i, Time.get_ticks_msec() - t, b.st.speed, b.st.spin_r, roundi(rad_to_deg(b.st.pitch)), b.st.surface_r, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), rig.cam.global_position.snapped(Vector3.ONE * .1), b.global_position.snapped(Vector3.ONE * .1)]); t = Time.get_ticks_msec()
	quit()

func _stand(s: Dictionary, frei: Camera3D, geo: Node, w: Node3D) -> void:
	var f := func(v: Array) -> Vector3: var y := str(v[1]); return Vector3(v[0], geo.height(float(v[0]), float(v[2])) + float(y.trim_prefix("g")) if y.begins_with("g") else float(y), v[2])
	frei.make_current(); root.get_node("Game").camera = frei; frei.fov = float(s.get("fov", 62)); frei.look_at_from_position(f.call(s.cam), f.call(s.look)); var env: Environment = w.sys.sky.env; var alt := {}; var at: Object = w.sys.sky.attribute()
	for k: String in s.get("setze", {}): w.sys.sky.post.setze(k, float(s.setze[k]))
	if s.has("wolken"): w.sys.sky._wolken.stufe(int(s.wolken[0]), 8, float(s.wolken[1]), int(s.wolken[2])); w.sys.sky.sofort()
	for k: String in s.get("mat", {}): w.sys.sky._mat.set_shader_parameter(k, s.mat[k])
	var t := Time.get_ticks_msec(); var n := int(s.get("frames", 6))
	for i in n:
		await process_frame
		if i == n - 3: for k: String in s.get("env", {}): alt[k] = env.get(k); env.set(k, s.env[k])
		if i == n - 3: for k: String in s.get("attr", {}): alt["a_" + k] = at.get(k); at.set(k, s.attr[k])
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(s.out); print("%s  %d ms/Bild  Aufrufe %d  Dreiecke %d" % [s.out, (Time.get_ticks_msec() - t) / n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	for k: String in alt:
		if k.begins_with("a_"): at.set(k.trim_prefix("a_"), alt[k])
		else: env.set(k, alt[k])
	for k: String in s.get("setze", {}): w.sys.sky.post.setze(k, 0.0)

func _schau(s: Dictionary, b: Node3D) -> void:
	var m: Node3D = load("res://scripts/camera/mopedschau.gd").new(); root.add_child(m); m.studio(bool(s.get("studio", false))); m.fahrer = bool(s.get("fahrer", false)); if b.get("rider"): b.rider.visible = m.fahrer
	m.zeige(b.visual); m.versatz = Vector2(float(s.get("versatz", 0.0)), 0.0); var i := 0
	for n: String in s.schau:
		if n == "film": m.film(); for k in 2: await process_frame
		else: m.blick(n); m._setze(1.0)
		for k in 4: await process_frame
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%s.png" % [s.out, n]); print("%s_%s" % [s.out, n]); i += 1
	m.zeige(null); m.queue_free(); if b.get("rider"): b.rider.visible = true
