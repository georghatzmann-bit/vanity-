extends SceneTree
## Gaeste und Bedienung im Schnellrestaurant als Bildstreifen: ein Bild je Reihe, die Figur n-mal nebeneinander, jede eine Zeit weiter.
## tools/run.sh 1500x420 --script res://dev/mcd_leute_studio.gd -- --aus=/tmp/x --reihen="pulli:sitzen_essen:6:60;studentin:setzen:7:90" [--z=6 --hy=.8 --fov=20 --ab=1.1 --tisch=1]
## Reihe = Person : Bewegung : Anzahl : Drehung (Grad, 180 = von vorn) : Zeit von : Zeit bis
var w: Node3D
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var L: Script = load("res://scripts/life/leute.gd"); w = Node3D.new(); root.add_child(w); var e := WorldEnvironment.new(); var u := Environment.new(); u.background_mode = Environment.BG_COLOR; u.background_color = Color(.60, .57, .53); u.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; u.ambient_light_color = Color(1.0, .95, .88); u.ambient_light_energy = .55; u.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.environment = u; w.add_child(e)
	var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-52, 25, 0); so.light_energy = 1.1; so.light_color = Color(1, .95, .87); so.shadow_enabled = true; w.add_child(so); _kasten(w, Vector3(60, .02, 60), Vector3(0, -.01, 0), Color(.55, .47, .37))
	var c := Camera3D.new(); w.add_child(c); c.fov = float(a.get("fov", 20)); var hy := float(a.get("hy", .82)); c.position = Vector3(0, hy + float(a.get("hoch", .5)), float(a.get("z", 6.5))); c.look_at(Vector3(0, hy, 0)); c.make_current(); var nr := 0
	for r in str(a.get("reihen", "pulli:sitzen_essen:6:60")).split(";"):
		var q := r.split(":"); var n := int(q[2]) if q.size() > 2 else 6; var ab := float(a.get("ab", 1.15)); var l: Array = []; var v0 := float(q[4]) if q.size() > 4 else 0.0; var v1 := float(q[5]) if q.size() > 5 else 1.0
		for i in n:
			var halt := Node3D.new(); w.add_child(halt); halt.position = Vector3((i - (n - 1) * .5) * ab, 0, 0); halt.rotation.y = deg_to_rad(float(q[3]) if q.size() > 3 else 60.0); l.append(halt); var f: Node3D = L.bringe_gast(q[0], halt); f.anziehen(nr * 17 + 3); var cl := q[1]; var sitzt := cl.begins_with("sitzen") or cl == "setzen" or cl == "aufstehen" or cl == "ranruecken"
			var weit := .42 if cl in ["setzen", "aufstehen"] else 0.0
			if sitzt and a.get("tisch", "1") == "1": _tisch(halt, weit)
			for d: String in f.p.spur.get(cl, {}): f.ding(d, _ding(d))
			if cl.begins_with("sitzen"):
				for d: String in ["burger", "becher", "handy"]: if not f.dinge.has(d): var k := _ding(d); k.position = {burger = Vector3(-.02, .798, -.36), becher = Vector3(.14, .832, -.475), handy = Vector3(.275, .756, -.34)}[d]; if d == "handy": k.rotation.x = -PI * .5
				if true: halt.add_child(_ding("tablett")); halt.get_child(-1).position = Vector3(0, .75, -.405); var pk := _kasten(halt, Vector3(.07, .09, .04), Vector3(-.125, .81, -.48), Color(.75, .12, .08))
			f.spiel(cl, .01, 1.0, false, clampf(lerpf(v0, v1, float(i) / maxi(n - 1, 1)), 0.0, .9999)); f.misch = 0.0; f.weiter(0.0)
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%d.png" % [a.get("aus", "/tmp/leute"), nr]); nr += 1
		for f in l: f.queue_free()
	quit()
func _kasten(p: Node3D, g: Vector3, o: Vector3, f: Color) -> MeshInstance3D: var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = g; m.mesh = b; var s := StandardMaterial3D.new(); s.albedo_color = f; s.roughness = .6; m.material_override = s; m.position = o; p.add_child(m); return m
func _tisch(p: Node3D, weit: float) -> void:
	_kasten(p, Vector3(.62, .03, .62), Vector3(0, .735, -.24 - .31 - weit), Color(.88, .87, .84)); _kasten(p, Vector3(.05, .72, .05), Vector3(0, .36, -.55 - weit), Color(.1, .1, .11)); _kasten(p, Vector3(.42, .03, .42), Vector3(0, .435, .02), Color(.85, .62, .12)); _kasten(p, Vector3(.42, .35, .03), Vector3(0, .64, .24), Color(.85, .62, .12))
func _ding(n: String) -> Node3D:
	var k := Node3D.new()
	match n:
		"burger": var m := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = .054; s.height = .072; m.mesh = s; var x := StandardMaterial3D.new(); x.albedo_color = Color(.72, .42, .16); m.material_override = x; k.add_child(m)
		"becher": var m := MeshInstance3D.new(); var s := CylinderMesh.new(); s.top_radius = .044; s.bottom_radius = .033; s.height = .13; m.mesh = s; var x := StandardMaterial3D.new(); x.albedo_color = Color(.85, .84, .80); m.material_override = x; k.add_child(m); var h := MeshInstance3D.new(); var t := CylinderMesh.new(); t.top_radius = .003; t.bottom_radius = .003; t.height = .08; h.mesh = t; h.position = Vector3(0, .09, .012); h.material_override = x; k.add_child(h)
		"happen": _kasten(k, Vector3(.007, .06, .007), Vector3.ZERO, Color(.93, .76, .32))
		"tablett": _kasten(k, Vector3(.42, .012, .31), Vector3(0, .006, 0), Color(.28, .22, .18))
		"handy": _kasten(k, Vector3(.071, .148, .008), Vector3(0, 0, 0), Color(.03, .03, .035)); _kasten(k, Vector3(.065, .14, .001), Vector3(0, 0, .0045), Color(.35, .55, .75))
	return k
