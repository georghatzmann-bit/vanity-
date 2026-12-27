extends SceneTree
## Buehne fuer den McDonald's innen: Haus 3613 (landmarks.gd), echter Raum (scripts/shop/mcd.gd), einfacher Himmel. Kameras wie auf den fuenf Fotos (Plan Abschnitt 2) oder frei.
## tools/run.sh 600x800 --script res://dev/mcd_studio.gd -- --ziel=/ordner [--nur=f1,f4] [--uhr=15] [--kamera=datei.json] [--ohnehaus] [--ohneraum] [--boden]
## kamera.json: {"name": [x, y, hoehe, blick, neigung, halber Bildwinkel quer, rollen]} lokal wie im Plan; --takt misst das Laden in Haeppchen
const K := {f1 = [3.44, 1.83, 1.695, 41.1, -4.8, 16.0, -.8], f2 = [2.45, 2.80, 1.507, 117.8, 5.2, 24.9, .9], f3 = [.98, 1.85, 1.093, 246.0, -15.7, 27.4, -2.4], f4 = [2.00, 2.41, 1.167, -42.5, -7.5, 26.8, -1.8], f5 = [2.20, 2.50, 1.013, 30.5, -21.3, 43.8, -2.3],
	raum = [1.2, 1.0, 1.7, 40, -6, 45, 0], theke = [9.0, 7.6, 1.6, 75, -4, 40, 0], hinten = [17.8, 2.2, 1.7, 165, -6, 42, 0], fenster = [14.0, 6.6, 1.65, 215, -5, 42, 0], aussen = [4.6, -6.5, 1.7, 88, 0, 38, 0], weit = [12.0, -34.0, 2.2, 95, 0, 26, 0], wagen = [3.4, 7.2, 1.6, 150, -10, 38, 0], trenn = [9.6, 5.0, 1.6, 8, -2, 38, 0]}
var a := {}
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g: Node = root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = str(a.get("stufe", "hoch")); g.state = g.new_state(); g.in_menu = false; var h := float(a.get("uhr", "15")); var nacht := h > 20.5 or h < 6.0; g.state.hour = h
	var w := Node3D.new(); root.add_child(w); var m: Node3D = load("res://scripts/shop/mcd.gd").new(); m.selbst = false; m.leute_an = a.has("leute")
	if not a.has("ohnehaus"):
		var L: Node3D = load("res://scripts/world/landmarks.gd").new(); w.add_child(L); L._materialien(); ResourceLoader.load_threaded_request(L.DIR + "3613.glb")
		for q: Dictionary in L.TABELLE: if str(q.modell) == "3613": L._setzen(q)
		L._stufe("hoch"); L._zeit(h); w.add_child(m); m.haus_ist(L.get_node_or_null("wz_3613"))
	else: w.add_child(m)
	RenderingServer.global_shader_parameter_set("night", 1.0 if nacht else 0.0)
	var cam := Camera3D.new(); cam.near = .05; cam.far = 1500.0; cam.keep_aspect = Camera3D.KEEP_WIDTH; root.add_child(cam); cam.make_current(); g.camera = cam
	var so := DirectionalLight3D.new(); root.add_child(so); so.look_at_from_position(Vector3.ZERO, Vector3(.55, -.75, -.62) if not nacht else Vector3(.2, -1, .1)); so.light_energy = 1.7 if not nacht else .03; so.light_color = Color(1, .955, .88); so.shadow_enabled = true; so.directional_shadow_max_distance = 80.0
	var we := WorldEnvironment.new(); var e := Environment.new(); var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(.24, .43, .74); pm.sky_horizon_color = Color(.72, .8, .88); pm.ground_horizon_color = Color(.62, .66, .66); pm.ground_bottom_color = Color(.25, .25, .24); pm.sky_energy_multiplier = 1.0 if not nacht else .012; pm.ground_energy_multiplier = pm.sky_energy_multiplier
	sk.sky_material = pm; e.background_mode = Environment.BG_SKY; e.sky = sk; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_agx_contrast = 1.22; e.tonemap_agx_white = 12.0; e.ssao_enabled = true; e.ssao_radius = 1.4; e.ssao_intensity = 2.2; e.ssao_power = 1.35; e.ssao_horizon = .07; e.ssao_light_affect = .06
	e.glow_enabled = true; e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN; e.glow_intensity = .5; e.glow_strength = .95; e.glow_hdr_threshold = 2.1
	we.environment = e; var at := CameraAttributesPractical.new(); var mi := .225 if not nacht else .064; at.auto_exposure_enabled = true; at.auto_exposure_scale = mi * (1.62 if not nacht else 1.2); at.auto_exposure_min_sensitivity = mi * .78 / .00125; at.auto_exposure_max_sensitivity = mi * (1.22 if not nacht else 1.45) / .00125; at.auto_exposure_speed = 20.0; we.camera_attributes = at; root.add_child(we)
	var bo := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(300, 300); var bm := StandardMaterial3D.new(); bm.albedo_color = Color(.36, .36, .35); pl.material = bm; bo.mesh = pl; bo.position = m.welt(Vector2(9, 5), -.12); w.add_child(bo)
	if not a.has("ohneraum"):
		if a.has("takt"):
			m._sofort = false; m._anfangen(); var laengst := 0.0; var bild := 0; var alt := Time.get_ticks_usec()
			while not m._schritte.is_empty():
				var f: Callable = m._schritte[0]; var t := Time.get_ticks_usec(); if f.call() != false: m._schritte.pop_front()
				var ms := (Time.get_ticks_usec() - t) * .001; laengst = maxf(laengst, ms); if ms > 2.0: print("SCHRITT %s%s %.1f ms" % [f.get_method(), f.get_bound_arguments(), ms])
				await process_frame; bild += 1
			print("LADEN %d Bilder, laengster Schritt %.1f ms, zusammen %.0f ms" % [bild, laengst, (Time.get_ticks_usec() - alt) * .001])
		else: m.lade_jetzt()
	var Ks: Dictionary = K.duplicate(); if a.has("kamera"): Ks = JSON.parse_string(FileAccess.get_file_as_string(a.kamera))
	var nur := str(a.get("nur", "f1,f2,f3,f4,f5")).split(",", false)
	for i in 6: await process_frame
	for n: String in Ks:
		if not a.has("kamera") and not n in nur or a.has("kamera") and a.has("nur") and not n in nur: continue
		var q: Array = Ks[n]; var o: Vector3 = m.welt(Vector2(q[0], q[1]), q[2]); cam.fov = 2.0 * float(q[5])
		cam.global_transform = Transform3D(Basis(Vector3.UP, m.gier(q[3])) * Basis(Vector3.RIGHT, deg_to_rad(q[4])) * Basis(Vector3.BACK, deg_to_rad(-float(q[6]))), o)
		if a.has("person"): pass
		for i in int(a.get("bilder", "16")): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [a.get("ziel", "/tmp"), n], .93)
		print("Speicher %d MB, Grafik %d MB, davon Bilder %d MB" % [OS.get_static_memory_usage() / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576]); print("MCD %s %d Dreiecke, %d Aufrufe" % [n, root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)])
	quit()
