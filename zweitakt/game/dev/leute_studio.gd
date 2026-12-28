extends SceneTree
## Fussgaenger ansehen: tools/run.sh 1500x400 --script res://dev/leute_studio.gd -- --aus=/tmp/leute --reihen="alle:gehen,stehen:155;opa:sprung:90"
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var L: Script = load("res://scripts/life/leute.gd"); var w := Node3D.new(); root.add_child(w); var e := WorldEnvironment.new(); var u := Environment.new(); u.background_mode = Environment.BG_COLOR; u.background_color = Color(.62, .70, .78); u.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; u.ambient_light_color = Color(.72, .8, .95); u.ambient_light_energy = .75; u.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.environment = u; w.add_child(e)
	var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-42, 150, 0); so.light_energy = 1.5; so.shadow_enabled = true; w.add_child(so); var b := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(60, 60); b.mesh = pl; var bm := StandardMaterial3D.new(); bm.albedo_color = Color(.36, .36, .37); b.material_override = bm; w.add_child(b)
	so.rotation_degrees = Vector3(-38, 30, 0); var n: Array = L.namen(); var c := Camera3D.new(); w.add_child(c); c.fov = float(a.get("fov", 24)); c.position = Vector3(0, 1.5, float(a.get("z", 13.0))); c.look_at(Vector3(0, .92, 0)); c.make_current(); var nr := 0
	# reihen: "alle:gehen,stehen,handy:155;opa:sprung:90" = Wer : Bewegungen : Drehung, je Reihe ein Bild <aus>_<nr>.png
	for r in str(a.get("reihen", "alle:gehen,stehen,handy,reden,schimpfen,rennen:155")).split(";"):
		var q := r.split(":"); var clips := q[1].split(","); var alle := q[0].begins_with("alle"); var z := n.size() if alle else (q[0].split("+").size() if "+" in q[0] else 10); var l: Array = []; var ab := float(q[4]) if q.size() > 4 else (.95 if alle else 1.15); var hy := float(q[5]) if q.size() > 5 else .92
		c.position = Vector3(0, hy + .1 * float(q[3] if q.size() > 3 else "6") * .9, float(q[3]) if q.size() > 3 else float(a.get("z", 13.0))); c.look_at(Vector3(0, hy, 0))
		for i in z:
			var f: Node3D = L.bringe(n[i] if alle else q[0].split("+")[i % q[0].split("+").size()], w); f.anziehen(i); f.position = Vector3((i - (z - 1) * .5) * ab, 0, 0); f.rotation.y = deg_to_rad(float(q[2])); f.clip(clips[i % clips.size()], .01); f.misch = 0.0; f.t = float(i) / z if not alle else .12; f.weiter(0.0); l.append(f)
			if q[0] == "alle_fern": f.g0.visible = false; f.g1.visibility_range_begin = 0.0
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%d.png" % [a.get("aus", "/tmp/leute"), nr]); nr += 1
		for f in l: f.queue_free()
	quit()
