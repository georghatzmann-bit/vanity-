extends SceneTree
## Screenshot-Werkzeug. Beispiel:
## tools/run.sh 1280x720 --script res://dev/shot.gd -- --sys=sky,ground,buildings --hour=15 --out=/tmp/a.png --cam=-56,g+12,950 --look=-56,g+8,890 [--fov=60] [--frames=12]
## Mehrere Bilder in einem Lauf: --shots=/pfad/shots.json  = [{"cam":[x,"g+2",z],"look":[x,"g+1",z],"out":"/tmp/x.png","hour":15,"fov":60}, ...]
## g = Gelaendehoehe an dieser Stelle.
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var geo := root.get_node("Geo"); var ev := root.get_node("Events")
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); var cam := Camera3D.new(); cam.far = 6000; cam.near = .05; root.add_child(cam); cam.make_current(); root.get_node("Game").camera = cam
	await w.build(Array(str(a.get("sys", "sky,ground")).split(",")))
	var shots: Array = JSON.parse_string(FileAccess.get_file_as_string(a.shots)) if a.has("shots") else [{cam = a.get("cam", "0,g+40,900").split(","), look = a.get("look", "0,g,800").split(","), out = a.get("out", "/tmp/shot.png")}]
	for s in shots:
		var f := func(v) -> Vector3:
			var x := float(v[0]); var z := float(v[2]); var y := str(v[1]); return Vector3(x, geo.height(x, z) + float(y.trim_prefix("g")) if y.begins_with("g") else float(y), z)
		cam.fov = float(s.get("fov", a.get("fov", 65))); cam.look_at_from_position(f.call(s.cam), f.call(s.look)); ev.time_changed.emit(float(s.get("hour", a.get("hour", 15))))
		if s.has("weather") or a.has("weather"): ev.weather_changed.emit(str(s.get("weather", a.get("weather"))))
		var t := Time.get_ticks_msec(); var n := int(s.get("frames", a.get("frames", 10)))
		for i in n: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(s.out); print("%s  %d ms/Bild  Zeichenaufrufe %d  Dreiecke %d" % [s.out, (Time.get_ticks_msec() - t) / n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
