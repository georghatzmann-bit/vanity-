extends SceneTree
## Pruefstand fuer Himmel, Effekte und Kamera mit echtem Moped. tools/run.sh 960x540 --fixed-fps 30 --script res://dev/himmel_test.gd -- --plan=/pfad/plan.json [--sys=sky,ground,fx] [--voll]
## plan: [{ort:[x,z,gier_grad], hour, weather, mode, drive:{gas,..}, v: m/s Start, vor: Bilder, bilder: Anzahl, alle: Abstand, out:"/tmp/x", tun:"explosion"}]
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var G := root.get_node("Game"); var ev := root.get_node("Events"); var geo := root.get_node("Geo"); load("res://scripts/core/input_setup.gd").setup(); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(a.get("sys", "sky,ground,fx")).split(","))); G.in_menu = false
	var b: Node3D = load("res://scripts/bike/bike.gd").new(); root.add_child(b); var c: Dictionary = G.config(); if a.has("bike"): c.bike = a.bike
	b.setup(c); G.player = b; var rig: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(b); w.sys.sky.uhr_an(false)
	for s: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(a.plan)):
		ev.time_changed.emit(float(s.get("hour", 15))); ev.weather_changed.emit(str(s.get("weather", "klar"))); w.sys.sky.sofort(); var o: Array = s.ort; var gr: Node = w.sys.ground; var p := Vector3(o[0], geo.height(o[0], o[1]), o[1])
		if gr.has_method("ensure_collision"): gr.ensure_collision(p, 90.0)
		p.y = gr.ground_y(p.x, p.z, p.y) + .05; b.teleport(p, deg_to_rad(float(o[2]))); b.nitro_fill = 1.0; b.hitze = float(s.get("hitze", .6)); rig.mode = str(s.get("mode", "verfolger")); rig._r.seed = int(s.get("saat", 7)); b.drive = s.get("drive", {})
		if s.has("v"): await physics_frame; b._v_set = -Basis(Vector3.UP, deg_to_rad(float(o[2]))).z * float(s.v)
		root.disable_3d = true
		for i in int(s.get("vor", 60)): await process_frame
		root.disable_3d = false
		if s.has("drive2"): b.drive = s.drive2
		if s.get("tun", "") == "explosion": w.sys.fx.explosion(b.global_position - b.global_basis.z * 9.0 + b.global_basis.x * 2.0 + Vector3.UP * .4, 1.0)
		var t := Time.get_ticks_msec()
		for i in int(s.get("bilder", 1)):
			for k in int(s.get("alle", 6)): await process_frame
			await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [s.out, i]); print("%s_%d  %d ms  v=%.1f  spin=%.1f  %s  Aufrufe %d  Dreiecke %d  Kamera %s Moped %s" % [s.out, i, Time.get_ticks_msec() - t, b.st.speed, b.st.spin_r, b.st.surface_r, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), rig.cam.global_position.snapped(Vector3.ONE * .1), b.global_position.snapped(Vector3.ONE * .1)]); t = Time.get_ticks_msec()
	quit()
