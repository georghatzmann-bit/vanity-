extends SceneTree
## Kleine Seitenbilder aller Mopeds mit durchsichtigem Grund, fuer die Fahrzeugreihe (startwahl.gd, dealer.gd). Alle im selben Massstab, die Raeder stehen auf derselben Linie.
## Aufruf: tools/run.sh 640x400 --script res://dev/moped_klein.gd -- --out=/pfad/ [--nur=jet,ninja]     Ziel im Spiel: assets/ui/mopeds/<id>.png (danach importieren)
const W := 480; const H := 300; const METER := 2.12          ## so viele Meter passen in die Breite
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); var out: String = a.get("out", "/tmp/"); var nur := str(a.get("nur", "")).split(",", false)
	var sv := SubViewport.new(); sv.size = Vector2i(W * 2, H * 2); sv.transparent_bg = true; sv.own_world_3d = true; sv.render_target_update_mode = SubViewport.UPDATE_DISABLED; root.disable_3d = true; root.add_child(sv)
	var e := Environment.new(); e.background_mode = Environment.BG_CLEAR_COLOR; e.sky = load("res://scripts/ui/raum3d.gd")._spiegel(); e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 3.2; e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.5; var we := WorldEnvironment.new(); we.environment = e; sv.add_child(we)
	for l: Array in [[Vector3(-.75, -.55, 0), 2.6], [Vector3(-.35, .9, 0), 1.1], [Vector3(-.2, 2.4, 0), .8]]: var d := DirectionalLight3D.new(); d.rotation = Vector3(l[0].x, PI * .5 + l[0].y, 0); d.light_energy = l[1]; sv.add_child(d)
	var c := Camera3D.new(); c.projection = Camera3D.PROJECTION_ORTHOGONAL; c.keep_aspect = Camera3D.KEEP_WIDTH; c.size = METER; c.near = .1; c.far = 12.0; sv.add_child(c); var hoch := METER * H / W; c.look_at_from_position(Vector3(5, hoch * .5 - .03, 0), Vector3(0, hoch * .5 - .03, 0)); c.make_current(); print("bereit ", Time.get_ticks_msec())
	var F: GDScript = load("res://scripts/bike/fahrzeug.gd"); var alle: Array = load("res://scripts/ui/startwahl.gd").mopeds().map(func(q: Array) -> String: return q[0]); if not nur.is_empty(): alle = Array(nur)          # auch was kein Startmoped ist (rocks)
	for id: String in alle:
		var v: Node3D = F.sicht(id); sv.add_child(v); v.setup(id, g.start_config(id)); c.size = METER * (1.25 if F.auto(id) else 1.0); hoch = c.size * H / W; c.look_at_from_position(Vector3(5, hoch * .5 - .03, 0), Vector3(0, hoch * .5 - .03, 0)); print(id, " da ", Time.get_ticks_msec()); v.parken(false); v.licht(false); for i in 5: await process_frame
		var z0 := INF; var z1 := -INF          # in der Mitte zwischen vorderstem und hinterstem Punkt
		for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false): if m.mesh and m.is_visible_in_tree(): var r := m.global_transform * m.get_aabb(); z0 = minf(z0, r.position.z); z1 = maxf(z1, r.end.z)
		v.position.z -= (z0 + z1) * .5; for i in 2: sv.render_target_update_mode = SubViewport.UPDATE_ONCE; await process_frame; await RenderingServer.frame_post_draw
		var b := sv.get_texture().get_image(); b.convert(Image.FORMAT_RGBA8); b.resize(W, H, Image.INTERPOLATE_LANCZOS); b.save_png(out + id + ".png"); print(id, " lang %.2f m, %d ms" % [z1 - z0, Time.get_ticks_msec()]); v.queue_free(); await process_frame
	quit()
