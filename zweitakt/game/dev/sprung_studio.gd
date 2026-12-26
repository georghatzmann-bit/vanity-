extends SceneTree
## Bilder vom Springen: echtes Moped mit Fahrer auf einer Platte, Kamera faehrt neben her. Ein Bogen mit allen Bildern.
##   ZT_TIMEOUT=100 tools/run.sh 480x400 --fixed-fps 60 --script res://dev/sprung_studio.gd -- --bike=s51 --halten=0.5 --kmh=30 --out=/tmp/x.png [--rampe]
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.assist = .6; g.in_menu = false; load("res://scripts/core/input_setup.gd").setup()
	var w := Node3D.new(); root.add_child(w); var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(.55, .62, .70); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.8, .85, .95); env.ambient_light_energy = .7
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we); var so := DirectionalLight3D.new(); so.rotation = Vector3(-.9, -.9, 0); so.light_energy = 1.3; so.shadow_enabled = true; so.directional_shadow_max_distance = 14.0; w.add_child(so)
	for q: Array in [[Vector3(400, 2, 400), Vector3(0, -1, 0), Color(.33, .33, .35)], [Vector3(6, .12, 60), Vector3(30, .06, -70), Color(.6, .58, .55)]]:
		var b := StaticBody3D.new(); var c := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = q[0]; c.shape = s; b.add_child(c); b.position = q[1]; b.set_meta("surface", "asphalt"); var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = q[0]; m.mesh = bm; var st := StandardMaterial3D.new(); st.albedo_color = q[2]; m.material_override = st; b.add_child(m); w.add_child(b)
	for i in 100: var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(.12, .01, .5); m.mesh = bm; m.position = Vector3(-.9, .005, 20 - i * 1.0); w.add_child(m)
	var b: RigidBody3D = load("res://scripts/bike/bike.gd").new(); w.add_child(b); g.player = b; b.setup(g.stock_config(str(a.get("bike", "s51")))); var cam := Camera3D.new(); cam.fov = 30.0; w.add_child(cam); cam.make_current()
	var v := float(a.get("kmh", "30")) / 3.6; b.teleport(Vector3.ZERO, 0.0); b.drive = {gas = 0.0}; RenderingServer.render_loop_enabled = false; for i in 30: await physics_frame
	b._dv += -b.global_basis.z * v; for wh in [b.wf, b.wr]: wh.w = v / wh.R
	var ga := mini(2, b.motor.gears.size() - 1); b.motor.gear = ga; b.motor.w = v / b.wr.R * b.motor.gears[ga]
	var bilder: Array[Image] = []; var halten := float(a.get("halten", "0.5")); var zeiten: Array = [-.1, .08, .2, .4, halten + .03, halten + .08, halten + .14, halten + .24, halten + .38, halten + .52, halten + .66, halten + .74, halten + .80, halten + .88, halten + 1.0, halten + 1.3]; zeiten.sort(); var t := -.4; var k := 0
	while k < zeiten.size():
		b.drive = {gas = clampf((v - b._v.length()) * .8, 0.0, 1.0), sprung = t > 0.0 and t < halten}; await physics_frame; t += 1.0 / Engine.physics_ticks_per_second
		var nah: bool = t >= float(zeiten[k])
		var z: float = b.global_position.z; cam.global_position = Vector3(4.2, 1.0, z - .6); cam.look_at(Vector3(0, .95, z))
		if nah: RenderingServer.render_loop_enabled = true; await RenderingServer.frame_post_draw; RenderingServer.render_loop_enabled = false; var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); bilder.append(im); print("%.2f  hoch %.2f  hocke %.2f  steh %.2f tief %.2f" % [t, b.global_position.y, b.st.hocke, b.rider._steh, b.rider._tief]); k += 1
	var iw := bilder[0].get_width(); var ih := bilder[0].get_height(); var sp := 4; var bogen := Image.create(iw * sp, ih * ceili(bilder.size() / float(sp)), false, Image.FORMAT_RGB8)
	for i in bilder.size(): bogen.blit_rect(bilder[i], Rect2i(0, 0, iw, ih), Vector2i(i % sp * iw, i / sp * ih))
	bogen.save_png(str(a.get("out", "/tmp/sprung.png"))); quit()
