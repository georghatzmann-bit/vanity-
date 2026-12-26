extends SceneTree
## Kleine Buehne fuer die Wahrzeichen (scripts/world/landmarks.gd): nur die genannten Modelle, echter Boden, einfacher Himmel, eine Sonne. Braucht rund 1 GB statt 4.
## tools/run.sh 960x540 --script res://dev/orte_studio.gd -- --modell=3613,3614 --kamera=/ordner/kamera.json --ziel=/ordner [--nur=name,name] [--uhr=15] [--ohneboden] [--aus=/ordner/ frisch gebaute .glb von dort, ohne Import]
## kamera.json: {"name": [x, z, hoehe, ziel_x, ziel_z, ziel_hoehe, bildwinkel]}; Hoehen ueber dem Gelaende (Geo.height). Je Bild werden Dreiecke und Zeichenaufrufe gedruckt.
var a := {}
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g: Node = root.get_node("Game"); var geo: Node = root.get_node("Geo"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.state = g.new_state(); g.in_menu = false
	var h := float(a.get("uhr", "15")); var nacht := h > 20.5 or h < 6.0; g.state.hour = h
	var w := Node3D.new(); root.add_child(w); var L: Node3D = load("res://scripts/world/landmarks.gd").new(); w.add_child(L); L._materialien()
	var liste: Array = L.TABELLE.duplicate()
	for n in str(a.get("neu", "")).split(",", false): liste.append({modell = n, nah = 130, innen = 0, ersetzt = [], zonen = {}})      # noch nicht in der TABELLE
	for m: Dictionary in liste:
		var neu := str(a.get("aus", "")); L.quelle = neu if neu != "" and FileAccess.file_exists(neu + str(m.modell) + ".glb") else L.DIR
		if str(m.modell) in (str(a.get("modell", "")) + "," + str(a.get("neu", ""))).split(","):
			if ResourceLoader.exists(L.DIR + str(m.modell) + ".glb"): ResourceLoader.load_threaded_request(L.DIR + str(m.modell) + ".glb")
			L._setzen(m)
	L._stufe("hoch"); L._zeit(h); RenderingServer.global_shader_parameter_set("night", 1.0 if nacht else 0.0)
	var K: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(a.get("kamera", "")))); var nur := str(a.get("nur", "")).split(",", false)
	var cam := Camera3D.new(); cam.near = .05; cam.far = 3000.0; root.add_child(cam); cam.make_current(); g.camera = cam
	var so := DirectionalLight3D.new(); root.add_child(so); so.look_at_from_position(Vector3.ZERO, Vector3(.55, -.9, -.62) if not nacht else Vector3(.2, -1, .1)); so.light_energy = 1.55 if not nacht else .04; so.light_color = Color(1, .955, .88); so.shadow_enabled = true; so.directional_shadow_max_distance = 140.0
	var we := WorldEnvironment.new(); var e := Environment.new(); var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(.24, .43, .74); pm.sky_horizon_color = Color(.72, .8, .88); pm.ground_horizon_color = Color(.62, .66, .66); pm.ground_bottom_color = Color(.3, .3, .28); pm.energy_multiplier = 1.0 if not nacht else .02
	sk.sky_material = pm; sk.process_mode = Sky.PROCESS_MODE_REALTIME if false else Sky.PROCESS_MODE_QUALITY; e.background_mode = Environment.BG_SKY; e.sky = sk; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.25; e.ssao_enabled = true; e.ssao_radius = 1.2; we.environment = e; root.add_child(we)
	var b: Node3D = null
	if not a.has("ohneboden"): b = load("res://scripts/world/ground.gd").new(); b.name = "ground"; w.add_child(b); await b.build(w)
	for n: String in K:
		if nur.size() and not n in nur: continue
		var q: Array = K[n]; var y := func(x: float, z: float) -> float: return b.ground_y(x, z) if b else geo.height(x, z)
		cam.fov = float(q[6]); cam.look_at_from_position(Vector3(q[0], y.call(q[0], q[1]) + float(q[2]), q[1]), Vector3(q[3], y.call(q[3], q[4]) + float(q[5]), q[4]))
		if b: b._update(Vector2(q[0], q[1])); b.flush()
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [a.get("ziel", "/tmp"), n], .92)
		print("ORT %s %d Dreiecke, %d Aufrufe" % [n, root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)])
	quit()
