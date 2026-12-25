extends SceneTree
## Leute auf Baenken und Blickrichtung ansehen: tools/run.sh 1200x700 --script res://dev/leute_bank.gd -- --clips=sitzen,sitzen_handy,stehen --leute=parka,oma --out=/ordner/bild.png [--blick=1.0] [--bank]
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-42, 150, 0); l.shadow_enabled = true; l.light_energy = 1.5; root.add_child(l); var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.6, .7, .82); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.8, .88, 1); e.ambient_light_energy = .6; e.tonemap_mode = Environment.TONE_MAPPER_AGX; we.environment = e; root.add_child(we)
	var b := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); b.mesh = pm; var m := StandardMaterial3D.new(); m.albedo_color = Color(.3, .3, .3); b.material_override = m; root.add_child(b)
	var Leute: Script = load("res://scripts/life/leute.gd"); var clips := str(a.get("clips", "sitzen")).split(","); var wer := str(a.get("leute", "parka,oma,anzug,studentin")).split(","); var x := 0.0; var bank: Mesh = null; var alle: Array = []
	if a.has("bank"): var sc: Node = load("res://assets/models/kleinkram/kleinkram.glb").instantiate() if ResourceLoader.exists("res://assets/models/kleinkram/kleinkram.glb") else null; if sc: var q := sc.find_child("bank_0", true, false) as MeshInstance3D; bank = q.mesh if q else null
	for c in clips: for n in wer:
		var t := Time.get_ticks_usec(); var f: Node3D = Leute.bringe(n, root); if x < 20: print(n, " ", (Time.get_ticks_usec() - t) / 1000, " ms")
		f.position = Vector3(x, 0, 0); f.clip(c, .01); f.t = .3; f.sieh(float(a.get("blick", "0"))); alle.append(f)
		if bank and c.begins_with("sitzen"): var g := MeshInstance3D.new(); g.mesh = bank; g.position = f.position; root.add_child(g)
		x += 1.3
	var cam := Camera3D.new(); root.add_child(cam); cam.fov = 34; var mi := (x - 1.3) * .5; var w := float(a.get("weit", str(maxf(4.0, x * 1.1)))); cam.look_at_from_position(Vector3(mi + w * .55, 1.5, -w), Vector3(mi, .8, 0)); cam.make_current()
	for i in 10: await process_frame; for f in alle: f.weiter(.05, 1.3)
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(str(a.get("out", "/tmp/leute.png"))); quit()
