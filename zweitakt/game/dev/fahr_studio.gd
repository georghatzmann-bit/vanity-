extends SceneTree
## Bilder von der echten Fahrt: Moped mit Fahrer auf einer Strasse, drei Kameras. Kleine Buehne, ohne die Stadt.
##   tools/run.sh 960x600 --fixed-fps 60 --script res://dev/fahr_studio.gd -- --bike=jet --start --kmh=45 --bilder=vorn34,seite,lenker,helm,stand --out=/pfad/
## --t=slot:id,slot:id = Teile dazu · --start = Startausstattung statt Serie · --lage=0.3 lenkt vorher ein · stand = angehalten, Fuss am Boden
const M := preload("res://dev/moped_studio.gd")
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	await process_frame
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; load("res://scripts/core/input_setup.gd").setup(); root.msaa_3d = Viewport.MSAA_4X
	var id := str(a.get("bike", "s51")); var out := str(a.get("out", "/tmp/fahrt_")); var c: Dictionary = g.start_config(id) if a.has("start") else g.stock_config(id); c.kennzeichen = {text = "ZT 022", farbe = "blau"}
	for q: String in str(a.get("t", "")).split(",", false): c.parts[q.get_slice(":", 0)] = q.get_slice(":", 1)      # --t=lenker:len_tief,fussrasten:fus_renn
	if a.has("start") and id == "ninja": c.kennzeichen = {text = "PF ZT 125", farbe = "schwarz"}
	g.state.bikes[id] = c; g.state.current = id
	var w := Node3D.new(); root.add_child(w); var env := Environment.new(); var sky := Sky.new(); var sm := ShaderMaterial.new(); sm.shader = Shader.new(); sm.shader.code = M.HIMMEL; sm.set_shader_parameter("k", 1.0); sky.sky_material = sm; env.sky = sky; env.background_mode = Environment.BG_COLOR; env.background_color = Color(.52, .60, .68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.ssao_enabled = true; env.ssao_radius = .35
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we); var so := DirectionalLight3D.new(); so.rotation = Vector3(-.85, .75, 0); so.light_energy = 1.2; so.shadow_enabled = true; so.directional_shadow_max_distance = 14.0; w.add_child(so)
	var bo := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(900, 2, 900); cs.shape = bs; bo.add_child(cs); bo.position.y = -1.0; bo.set_meta("surface", "asphalt"); var bm := MeshInstance3D.new(); var bx := BoxMesh.new(); bx.size = bs.size; bm.mesh = bx; var mt := StandardMaterial3D.new(); mt.albedo_color = Color(.20, .20, .21); mt.roughness = .95; bm.material_override = mt; bo.add_child(bm); w.add_child(bo)
	for i in 130: var m := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = Vector3(.12, .012, 1.4); m.mesh = q; m.position = Vector3(-1.3, .003, 30 - i * 3.0); w.add_child(m)
	var b: RigidBody3D = load("res://scripts/bike/bike.gd").new(); w.add_child(b); g.player = b; b.setup(c); var v := float(a.get("kmh", "45")) / 3.6
	b.teleport(Vector3(0, .05, 0), 0.0); b.drive = {gas = 0.0}; RenderingServer.render_loop_enabled = false; for i in 40: await physics_frame
	var bilder: PackedStringArray = str(a.get("bilder", "vorn34,seite,lenker")).split(","); var rig: Node = null; var cam := Camera3D.new(); cam.near = .03; w.add_child(cam)
	for art: String in bilder:
		var stand := art == "stand"; b.teleport(Vector3(0, .05, 0), 0.0)
		if not stand:
			b._dv += -b.global_basis.z * v; for wh in [b.wf, b.wr]: wh.w = v / wh.R
			if b.motor.vario: b.motor.rollt(v / b.wr.R)
			elif not b.motor.elektro: b.motor.gear = 3 if b.motor.gears.size() > 3 else 2; b.motor.w = v / b.wr.R * b.motor.gears[b.motor.gear]
		for i in 130: b.drive = {gas = 0.0 if stand else clampf((v - b._v.length()) * .6 + .15, 0.0, 1.0), lenk = float(a.get("lage", "0"))}; await physics_frame
		if art in ["lenker", "helm"]:
			if rig == null: rig = load("res://scripts/camera/camera_rig.gd").new(); w.add_child(rig); rig.follow(b)
			rig.waehle(art); rig.schnitt()
			for i in 40: b.drive = {gas = clampf((v - b._v.length()) * .6 + .15, 0.0, 1.0)}; await physics_frame
			for k in rig.find_children("*", "Camera3D", true, false): (k as Camera3D).make_current()
		else:
			var x: Transform3D = b.global_transform; var hin: Vector3 = {vorn34 = Vector3(-1.9, 1.15, -2.7), seite = Vector3(3.6, .95, -.1), links = Vector3(-3.6, .95, -.1), heck = Vector3(1.6, 1.2, 2.8), stand = Vector3(-1.9, 1.05, -2.9), oben = Vector3(-.6, 2.6, .9)}.get(art, Vector3(3.6, 1, 0)); cam.fov = 34.0; cam.global_position = x.origin + Basis(Vector3.UP, x.basis.get_euler().y) * hin; cam.look_at(x.origin + Vector3(0, .72, 0)); cam.make_current()
		RenderingServer.render_loop_enabled = true; for i in 2: await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.save_jpg(out + art + ".jpg", .92); RenderingServer.render_loop_enabled = false
		var r: Node = b.get("rider"); var kn: Dictionary = b.visual.kn; print("%-7s %5.1f km/h  %5d/min  Nick %.1f Grad  Raeder %.3f / %.3f ueber dem Boden  Hoehe %.3f" % [art, b._v.length() * 3.6, b.st.rpm, rad_to_deg(b.st.pitch), (kn.wheel_f as Node3D).global_position.y - b.wf.R, (kn.wheel_r as Node3D).global_position.y - b.wr.R, b.global_position.y])
	quit()
