extends SceneTree
## Tablett aus der Naehe: tools/run.sh 640x480 --script res://dev/mcd_essen_studio.gd -- --was=11,35,44;1,36,144,40 --stufen=0,2,4 --aus=/tmp/e [--weit=.62 --hoch=42 --dreh=0 --ding=0]
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w := WorldEnvironment.new(); var u := Environment.new(); u.background_mode = Environment.BG_COLOR; u.background_color = Color(.62, .58, .52); u.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; u.ambient_light_color = Color(1, .96, .90); u.ambient_light_energy = .55; u.tonemap_mode = Environment.TONE_MAPPER_AGX; u.ssao_enabled = true; u.ssao_radius = .06; u.ssao_intensity = 2.0; w.environment = u; root.add_child(w)
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-58, 40, 0); l.shadow_enabled = true; l.light_energy = 1.15; l.light_color = Color(1, .95, .87); l.directional_shadow_max_distance = 3.0; root.add_child(l)
	var t := MeshInstance3D.new(); var p := BoxMesh.new(); p.size = Vector3(1.2, .03, .7); t.mesh = p; t.position.y = -.015; var m := StandardMaterial3D.new(); m.albedo_color = Color("b98d5c"); m.roughness = .45; p.material = m; root.add_child(t)
	var c := Camera3D.new(); c.fov = 40; c.near = .02; root.add_child(c); var h := deg_to_rad(float(a.get("hoch", 42))); var d := deg_to_rad(float(a.get("dreh", 0))); var r := float(a.get("weit", .62)); c.look_at_from_position(Vector3(sin(d) * cos(h), sin(h), cos(d) * cos(h)) * r + Vector3(0, .03, .01), Vector3(0, .03, .01)); c.make_current()
	var Tab: GDScript = load("res://scripts/shop/mcd_tablett.gd"); var n := 0; var zeit := Time.get_ticks_usec()
	for bund: String in str(a.get("was", "11,35,44")).split(";"):
		var k: Node3D = Tab.baue(Array(bund.split(",")).map(func(x: String) -> int: return int(x))); root.add_child(k); print("ms ", (Time.get_ticks_usec() - zeit) / 1000.0); var f: Node3D = Tab.nummer(163); root.add_child(f); f.position = Vector3(.26, 0, -.17); f.rotation.y = -.3
		for s: String in str(a.get("stufen", "0")).split(","):
			var st := int(s); if st >= 0: k.setze_stufen(k.dinge().map(func(x: Dictionary) -> int: return mini(st, x.stufen)))
			if st == 0: k.oeffne_alles()
			for i in (8 if n == 0 else 3): await process_frame
			await RenderingServer.frame_post_draw; root.get_texture().get_image().save_jpg("%s_%02d.jpg" % [a.get("aus", "/tmp/e"), n], .9); n += 1
		k.queue_free(); f.queue_free(); zeit = Time.get_ticks_usec()
	quit()
