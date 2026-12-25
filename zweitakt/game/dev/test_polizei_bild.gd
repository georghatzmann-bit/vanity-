extends SceneTree
## Bild der Motorradstreife ohne Ort:  tools/run.sh 960x540 --script res://dev/test_polizei_bild.gd -- --aus=/pfad/praefix [--hour=15] [--mini]
var a := {}
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var cam := Camera3D.new(); cam.near = .05; cam.far = 3000.0; cam.fov = 40.0; root.add_child(cam); cam.make_current(); root.get_node("Game").camera = cam; root.get_node("Game").start_new()
	var st := float(a.get("hour", 15.0))
	if a.has("mini"):                                             # ohne Himmel und Wetter: braucht wenig Speicher
		var we := WorldEnvironment.new(); var en := Environment.new(); en.background_mode = Environment.BG_COLOR; en.background_color = Color(.55, .65, .78); en.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; en.ambient_light_color = Color(.75, .8, .9); en.ambient_light_energy = .7; we.environment = en; root.add_child(we)
		var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-48, 35, 0); so.light_energy = 1.3; so.shadow_enabled = true; root.add_child(so)
	else: var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"]); root.get_node("Events").time_changed.emit(st)
	var bo := StaticBody3D.new(); var bm := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(80, 80); bm.mesh = pm; var m := StandardMaterial3D.new(); m.albedo_color = Color(.22, .22, .21); m.roughness = .9; bm.material_override = m; bo.add_child(bm); root.add_child(bo); bo.position.y = 200.0
	var k: AnimatableBody3D = load("res://scripts/life/police_kraftrad.gd").new(); root.add_child(k); k.set_physics_process(false); var t0 := Time.get_ticks_msec(); var o: Node3D = load("res://scripts/life/police_kraftrad_optik.gd").new(); k.add_child(o); o.setup(k); print("Kraftrad gebaut in ", Time.get_ticks_msec() - t0, " ms")
	k.fern = false; k.visible = true; k.sonder = true; k.set_meta("nacht", 1.0 if st > 20.0 or st < 6.3 else 0.0); k.h = Vector2(0, -1); k.v = 12.0; k.gas = .4; k.global_position = Vector3(0, 200, 0)
	var n := 0
	for bild: Array in [["vorn", Vector3(2.0, 1.5, -3.4), Vector3(0, .85, 0), 0.0], ["hinten", Vector3(-1.9, 1.5, 3.3), Vector3(0, .9, 0), 0.0], ["seite", Vector3(3.6, 1.1, .1), Vector3(0, .85, 0), 0.0], ["kurve", Vector3(1.2, 1.2, -4.2), Vector3(0, .8, 0), 6.0]]:
		k.aq = bild[3]; cam.look_at_from_position(bild[1] + Vector3.UP * 200.0, bild[2] + Vector3.UP * 200.0)
		for i in 40: await process_frame
		for i in 60:                                            # auf einen Blitz warten
			if o._punkt.visible: break
			await process_frame
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%s.png" % [a.get("aus", "/tmp/krad"), bild[0]]); n += 1
	print("Bilder ", n); quit()
