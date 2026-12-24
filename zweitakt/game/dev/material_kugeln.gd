extends "res://dev/foto_studio.gd"
## Kugelbogen aller Moped-Werkstoffe: oben sauber (Hoehe 900 mm), unten bodennah mit Staub und Spritzern (Hoehe 140 mm)
##   tools/run.sh 640x360 --script res://dev/material_kugeln.gd -- --out=/pfad/kugeln.png [--hdri=suburban_garden] [--alter=0.3 --schmutz=0.35] [--nur=lack|teil] [--breite=1600]
const NAMEN := ["chrom", "motor", "alu", "stahl", "schwarz", "plastik", "gummi", "reifen", "sitz", "felge", "feder", "rot", "keramik", "messing", "heiss", "schlauch", "spiegel", "dekorw", "nitro", "dekor", "dekor2", "zeiger", "glas2", "gummi_flex", "edelstahl", "titan", "hitzeband", "schraube", "gelbzink", "zinkguss", "gabelalu", "gefraest", "rippen", "grauguss", "bruenier", "kette", "kasten", "kabel", "naht"]
func _kugel(id: int, b: float, r := .046) -> ArrayMesh:
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2; s.radial_segments = 96; s.rings = 48; var q := s.get_mesh_arrays(); var n := (q[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(); var c := PackedColorArray(); var uv: PackedVector2Array = q[Mesh.ARRAY_TEX_UV]
	for i in n: c.append(Color(1, 1, b, id / 255.0)); uv[i] = uv[i] * Vector2(TAU * r, PI * r) * 10.0
	q[Mesh.ARRAY_COLOR] = c; q[Mesh.ARRAY_TEX_UV] = uv; q[Mesh.ARRAY_TEX_UV2] = uv; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q); return m
func _los() -> void:
	for s in OS.get_cmdline_user_args(): var q := s.trim_prefix("--").split("=", true, 1); a[q[0]] = q[1] if q.size() > 1 else "1"
	vp = SubViewport.new(); vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; vp.own_world_3d = true; root.add_child(vp); w = Node3D.new(); vp.add_child(w); vp.msaa_3d = Viewport.MSAA_4X; vp.use_debanding = true
	_umgebung(); cam = Camera3D.new(); w.add_child(cam); cam.make_current(); var bv: Node3D = load("res://scripts/bike/bike_visual.gd").new(); w.add_child(bv); bv.setup("s51", {parts = {}, colors = {}}); bv.zustand(float(a.get("alter", .3)), float(a.get("schmutz", .35))); bv.visible = false
	await _licht({}); _boden({tex = "concrete_pavers_02", masstab = 1.0, z = -60}); var l := []
	if a.get("nur", "teil") == "teil":
		for i in NAMEN.size(): l.append([NAMEN[i], bv.mats.teil, i, 0.0])
		for x: Array in [["schraube grau", 27, .5], ["schraube rost", 27, .9], ["krümmer heiß", 0, .7], ["naht rost", 38, .6], ["reifen schrift", 7, .35]]: l.append([x[0], bv.mats.teil, x[1], x[2]])
		l.append(["carbon", bv.mats.carbon, 0, 0.0])
	else:
		for x: Array in [["uni rot", "#e8452a", 0, 0, 0], ["uni blau", "#4d7fa6", 0, 0, 0], ["uni grün", "#6f7f4a", 0, 0, 0], ["creme", "#e6e0cc", 0, 0, 0], ["schwarz", "#141414", 0, 0, 0], ["silber", "#c4c8cb", 1, 0, 0], ["metallic", "#2a5a9a", 1, 0, 0], ["matt", "#3a4a3a", 0, 1, 0], ["perl", "#7a2a8a", .6, 0, 1]]:
			for al: float in [0.0, .3, .9]:
				var m := (bv.mats.lack as ShaderMaterial).duplicate() as ShaderMaterial; m.set_shader_parameter("dekor_an", 0.0); m.set_shader_parameter("farbe", Color(x[1])); m.set_shader_parameter("glimmer", float(x[2])); m.set_shader_parameter("matt", float(x[3])); m.set_shader_parameter("perl", float(x[4]))
				m.set_shader_parameter("alter", al); m.set_shader_parameter("schmutz", al); l.append(["%s %d%%" % [x[0], al * 100], m, 0, 0.0])
	var sp := 9; var i := 0; var d := .105
	for e: Array in l:
		for z in 2:
			var mi := MeshInstance3D.new(); mi.mesh = _kugel(e[2], e[3]); mi.set_surface_override_material(0, e[1]); w.add_child(mi); mi.position = Vector3((i % sp - (sp - 1) * .5) * d, -(i / sp) * d * 2.05 - z * d * .93, 0); mi.set_instance_shader_parameter("lage", Vector4([.9, .14][z], 0, 1, 0))
			if z == 1: var t := Label3D.new(); t.text = e[0]; t.pixel_size = .0005; t.font_size = 26; t.outline_size = 8; t.position = mi.position + Vector3(0, -.052, .03); w.add_child(t)
		i += 1
	bo.visible = false; var ze := ceili(l.size() / float(sp)); var hoch := ze * d * 2.05; var br := int(a.get("breite", "1500")); vp.size = Vector2i(br, roundi(br * hoch / (sp * d))); cam.keep_aspect = Camera3D.KEEP_HEIGHT; cam.fov = 14.0; cam.position = Vector3(0, -hoch * .5 + d * .52, hoch * .5 / tan(deg_to_rad(7.0)))
	var im := await _bild(); im.save_jpg(str(a.out), .92); print(a.out); quit()
