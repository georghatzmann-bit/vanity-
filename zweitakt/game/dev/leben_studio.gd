extends SceneTree
## Fahrzeug-Studio (Modul leben). tools/run.sh 1600x900 --script res://dev/leben_studio.gd -- --autos=kompakt,suv --out=/tmp/x.png [--hour=15] [--ansicht=v|h|s|n] [--bits=257] [--reihe]
const Fz := preload("res://scripts/life/fahrzeug.gd")
const Kat := preload("res://scripts/life/auto_katalog.gd")
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var ev := root.get_node("Events"); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"])
	var cam := Camera3D.new(); cam.far = 4000; cam.near = .05; root.add_child(cam); cam.make_current(); root.get_node("Game").camera = cam
	var b := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(300, 300); b.mesh = pm; var m := StandardMaterial3D.new(); m.albedo_color = Color(.20, .20, .205); m.roughness = .85; b.material_override = m; b.position.y = 100; root.add_child(b)
	var bits := int(a.get("bits", "256")); var i := 0; var liste := str(a.get("autos", "kompakt")).split(","); var out := str(a.get("out", "/tmp/leben.png")); ev.time_changed.emit(float(a.get("hour", 15)))
	for ansicht in str(a.get("ansicht", "v")).split(""):
		for n in liste:
			var f: Node3D = Fz.new(); root.add_child(f); var ff := int(a.get("farbe", str(Kat.farbe(n, i * 7 + 3)))); f.setup(n, ff, int(a.get("kz", str(i * 5 + 2))), float(a.get("zufall", ".3"))); f.position = Vector3(0, 100, 0); f.bits = bits; f.rollen(.3, .35 if n != "auflieger" else 0.0)
			if bits & 1: f.scheinwerfer(true)
			var l := float(f.info.L); var h := float(f.info.H); var z: float = (float(f.info.heck) - float(f.info.bug)) * .5; var k := maxf(l, 2.2) / 4.5; cam.fov = 32
			match ansicht:
				"v": cam.look_at_from_position(Vector3(3.6 * k + .9, 100 + .75 + h * .35, z - 4.6 * k - .8), Vector3(0, 100 + h * .42, z - .15 * k))
				"h": cam.look_at_from_position(Vector3(-3.6 * k - .9, 100 + .8 + h * .38, z + 4.6 * k + .8), Vector3(0, 100 + h * .42, z + .15 * k))
				"s": cam.look_at_from_position(Vector3(8.6 * k, 100 + h * .5, z), Vector3(0, 100 + h * .45, z))
				"n": cam.look_at_from_position(Vector3(1.9, 100 + h * .55, -float(f.info.bug) - 1.5), Vector3(.35, 100 + h * .40, -float(f.info.bug) + .5))
				"m": cam.look_at_from_position(Vector3(20, 103, -30), Vector3(0, 101, 0)); cam.fov = 12
				"w": cam.look_at_from_position(Vector3(44, 106, -60) * Vector3(1, 1, 1), Vector3(0, 101, 0)); cam.fov = 6
				"x": cam.look_at_from_position(Vector3(110, 110, -120), Vector3(0, 101, 0)); cam.fov = 3
			for _q in int(a.get("frames", "14")): await process_frame
			await RenderingServer.frame_post_draw
			var zi := out.replace(".png", "_%s_%s.png" % [n, ansicht]); root.get_texture().get_image().save_png(zi); print(zi, " Dreiecke ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)); f.queue_free(); await process_frame; i += 1
	quit()
