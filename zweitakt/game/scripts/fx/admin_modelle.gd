extends RefCounted
## MODELLE FUER DEN ADMIN (fx/admin_spieler.gd): Kaefig, Fallschirm, Ballonkopf, Raketen. Alles aus dem Code gebaut, je Art ein Netz, einmal gerechnet und dann geteilt.
##   kaefig()          2,8 x 1,8 x 2,45 m, Ursprung = Mitte am Boden, lang in z (wie das Moped)
##   schirm()          Ursprung = Schultern des Fahrers, die Kuppel haengt 5 m darueber. Kind "tuch"
##   ballon(farbe)     Ursprung = Halsansatz, Gesicht nach vorn (-z)
##   raketen(zu_fuss)  zwei Raketen links und rechts, Ursprung = Boden unter dem Moped (oder den Fuessen). Kinder "flamme0", "flamme1"
const FLAMME := preload("res://shaders/fx_flamme.gdshader")
static var _lager := {}

static func _mat(rau: float, metall := 0.0, zwei := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = rau; m.metallic = metall
	if zwei: m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
## Ein Dreieck, immer richtig herum (Godot: vorn ist im Uhrzeigersinn)
static func _drei(s: SurfaceTool, p: Array[Vector3], n: Array[Vector3]) -> void:
	var f := (p[1] - p[0]).cross(p[2] - p[0]).dot(n[0] + n[1] + n[2]) > 0.0
	for i: int in ([0, 2, 1] if f else [0, 1, 2]): s.set_normal(n[i]); s.add_vertex(p[i])
static func _vier(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	_drei(s, [a, b, c], [na, nb, nc]); _drei(s, [a, c, d], [na, nc, nd])
## Runder Stab von a nach e, am Ende so dick wie r2. zu = Deckel
static func _stab(s: SurfaceTool, a: Vector3, e: Vector3, r: float, n := 6, r2 := -1.0, zu := false) -> void:
	if r2 < 0.0: r2 = r
	var y := (e - a).normalized(); var x := y.cross(Vector3.RIGHT if absf(y.x) < .8 else Vector3.UP).normalized(); var z := x.cross(y)
	for i in n:
		var w := TAU * i / n; var u := TAU * (i + 1) / n; var p := x * cos(w) + z * sin(w); var q := x * cos(u) + z * sin(u)
		_vier(s, a + p * r, a + q * r, e + q * r2, e + p * r2, p, q, q, p)
		if zu: _drei(s, [a, a + p * r, a + q * r], [-y, -y, -y]); _drei(s, [e, e + p * r2, e + q * r2], [y, y, y])
static func _ring(s: SurfaceTool, m: Vector3, r: float, d: float, ach := Vector3.UP, n := 20) -> void:
	var x := ach.cross(Vector3.RIGHT if absf(ach.x) < .8 else Vector3.UP).normalized(); var z := x.cross(ach)
	for i in n: var a := TAU * i / n; var b := TAU * (i + 1) / n; _stab(s, m + (x * cos(a) + z * sin(a)) * r, m + (x * cos(b) + z * sin(b)) * r, d, 5)
static func _kugel(s: SurfaceTool, m: Vector3, r: Vector3, ba := Basis(), ri := 8, se := 12) -> void:
	for j in ri:
		for i in se:
			var p: Array[Vector3] = []; var n: Array[Vector3] = []
			for q: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				var a := TAU * q.x / se; var h := PI * q.y / ri; var k := Vector3(sin(h) * cos(a), cos(h), sin(h) * sin(a)); p.append(m + ba * (k * r)); n.append((ba * (k / r)).normalized())
			_vier(s, p[0], p[1], p[2], p[3], n[0], n[1], n[2], n[3])
static func _fertig(s: SurfaceTool, m: Material) -> ArrayMesh: s.set_material(m); return s.commit()
static func _neu() -> SurfaceTool: var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES); return s
static func _bild(me: Mesh, n := "netz") -> MeshInstance3D: var x := MeshInstance3D.new(); x.mesh = me; x.name = n; return x

# ---------------------------------------------------------------- Kaefig
## Eisblock: ein klarer Klotz mit gebrochenen Kanten, innen ein wenig trueb
static func eis() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var n := 14; var r := RandomNumberGenerator.new(); r.seed = 7; var ring: Array[PackedVector3Array] = []
	for q: Array in [[.0, 1.0], [.5, 1.02], [1.3, .97], [2.0, .90], [2.18, .74]]:
		var l := PackedVector3Array(); for i in n: var w := TAU * i / n; var v := Vector2(cos(w), sin(w)); var e := pow(pow(absf(v.x), 5.0) + pow(absf(v.y), 5.0), -.2); l.append(Vector3(v.x * e * .80 * q[1] + r.randf_range(-.04, .04), q[0] + r.randf_range(-.05, .05) * float(q[0] > 0.0), v.y * e * 1.32 * q[1] + r.randf_range(-.05, .05)))
		ring.append(l)
	var drei := func(a: Vector3, b: Vector3, c: Vector3) -> void: st.set_normal((c - a).cross(b - a).normalized()); st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	for j in ring.size() - 1: for i in n: var k := (i + 1) % n; drei.call(ring[j][i], ring[j][k], ring[j + 1][i]); drei.call(ring[j][k], ring[j + 1][k], ring[j + 1][i])
	for i in n: drei.call(ring[-1][i], ring[-1][(i + 1) % n], Vector3(.05, 2.24, 0))
	var m := StandardMaterial3D.new(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(.62, .84, .96, .42); m.roughness = .06; m.metallic_specular = .8; m.rim_enabled = true; m.rim = .8; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.emission_enabled = true; m.emission = Color(.10, .22, .30); m.emission_energy_multiplier = .35; st.set_material(m); return st.commit()
static func kaefig() -> Node3D:
	if not _lager.has("kaefig"):
		var s := _neu(); var a := .9; var l := 1.4; var h := 2.2; s.set_color(Color("#4a4d50"))
		for y: float in [.045, 1.1, h]:                                             # drei Rahmen, unten der dickste
			var d := .045 if y < .1 else .030
			var e: Array[Vector3] = [Vector3(-a, y, -l), Vector3(a, y, -l), Vector3(a, y, l), Vector3(-a, y, l)]
			for i in 4: _stab(s, e[i], e[(i + 1) % 4], d, 8)
			for p in e: _kugel(s, p, Vector3.ONE * d * 1.25, Basis(), 5, 8)
		for x: float in [-a, a]: for z: float in [-l, l]: _stab(s, Vector3(x, 0, z), Vector3(x, h, z), .036, 8, -1.0, true)
		s.set_color(Color("#5b5f62"))
		for i in range(1, 16): var z := lerpf(-l, l, i / 16.0); _stab(s, Vector3(-a, .04, z), Vector3(-a, h, z), .013); _stab(s, Vector3(a, .04, z), Vector3(a, h, z), .013)
		for i in range(1, 10): var x := lerpf(-a, a, i / 10.0); _stab(s, Vector3(x, .04, -l), Vector3(x, h, -l), .013); _stab(s, Vector3(x, .04, l), Vector3(x, h, l), .013)
		var k := Vector3(0, h + .34, 0)                                             # Dach: Staebe laufen oben zusammen
		for i in 16:
			var w := TAU * (i + .5) / 16.0; var c := Vector2(cos(w), sin(w)); var f := 1.0 / maxf(absf(c.x) / a, absf(c.y) / l); _stab(s, Vector3(c.x * f, h, c.y * f), k, .013)
		_stab(s, k - Vector3(0, .05, 0), k + Vector3(0, .05, 0), .07, 10, -1.0, true); s.set_color(Color("#8b8e90")); _ring(s, k + Vector3(0, .15, 0), .10, .017, Vector3.RIGHT)
		for i in 5: _ring(s, k + Vector3(0, .30 + i * .13, 0), .055, .013, Vector3.RIGHT if i % 2 else Vector3.BACK, 10)          # ein Stueck Kette
		_lager.kaefig = _fertig(s, _mat(.42, .75))
	var o := Node3D.new(); o.add_child(_bild(_lager.kaefig)); return o

# ---------------------------------------------------------------- Fallschirm
const BAHNEN := 12
static func _tuch(u: float, v: float) -> Vector3:
	## u = 0..BAHNEN rundum, v = 0 (oben) .. 1 (Saum). Zwischen den Naehten woelbt sich die Bahn nach aussen, am Saum zieht sie sich hoch
	var w := TAU * u / BAHNEN; var b := sin(PI * fposmod(u, 1.0)); var h := lerpf(.10, 1.42, v); var r := 2.65 * sin(h) * (1.0 + .055 * b * v); return Vector3(cos(w) * r, 3.35 + 1.95 * cos(h) + .16 * b * v * v, sin(w) * r)
static func schirm() -> Node3D:
	if not _lager.has("tuch"):
		var s := _neu(); var n := func(u: float, v: float) -> Vector3: var x := (_tuch(u + .01, v) - _tuch(u - .01, v)).cross(_tuch(u, minf(v + .01, 1.0)) - _tuch(u, maxf(v - .01, 0.0))).normalized(); return x if x.dot(_tuch(u, v) - Vector3(0, 3.0, 0)) > 0.0 else -x
		for i in BAHNEN:
			s.set_color(Color("#c23a2b") if i % 2 else Color("#eee6d2"))
			for j in 7:
				for k in 4:
					var u := i + k * .25; var u2 := u + .25 - (.0001 if k == 3 else 0.0); var ua := u + (.0001 if k == 0 else 0.0); var v := j / 7.0; var v2 := (j + 1) / 7.0
					_vier(s, _tuch(ua, v), _tuch(u2, v), _tuch(u2, v2), _tuch(ua, v2), n.call(ua, v), n.call(u2, v), n.call(u2, v2), n.call(ua, v2))
		var m := _mat(.85, 0.0, true); m.backlight_enabled = true; m.backlight = Color(.28, .24, .20); _lager.tuch = _fertig(s, m)
		s = _neu(); s.set_color(Color("#d9d4c6"))
		for i in BAHNEN: var o := _tuch(i, 1.0); _stab(s, Vector3(.20 * signf(o.x) if absf(o.x) > .01 else .20, .02, 0), o, .008, 3)
		s.set_color(Color("#2c2f33")); for x: float in [-.20, .20]: _stab(s, Vector3(x, -.30, .10), Vector3(x, .06, 0), .020, 6)
		_lager.leinen = _fertig(s, _mat(.9))
	var o := Node3D.new(); o.add_child(_bild(_lager.tuch, "tuch")); o.add_child(_bild(_lager.leinen, "leinen")); return o

# ---------------------------------------------------------------- Ballonkopf
static func ballon(farbe: Color) -> Node3D:
	if not _lager.has("ballon"):
		var s := _neu(); s.set_color(Color.WHITE); var form := func(h: float, a: float) -> Vector3: var y := cos(h); var r := sin(h) * (1.0 - .20 * pow(maxf(-y, 0.0), 1.6)); return Vector3(cos(a) * r * .43, .56 + y * (.44 if y > 0.0 else .50), sin(a) * r * .43)
		var nor := func(h: float, a: float) -> Vector3: var x: Vector3 = ((form.call(h, a + .02) as Vector3) - (form.call(h, a - .02) as Vector3)).cross((form.call(minf(h + .02, PI), a) as Vector3) - (form.call(maxf(h - .02, 0.0), a) as Vector3)); var d: Vector3 = (form.call(h, a) as Vector3) - Vector3(0, .56, 0); return (d if x.length() < 1e-6 else x if x.dot(d) > 0.0 else -x).normalized()
		for j in 16:
			for i in 24: var h := PI * j / 16.0; var h2 := PI * (j + 1) / 16.0; var a := TAU * i / 24.0; var a2 := TAU * (i + 1) / 24.0; _vier(s, form.call(h, a), form.call(h, a2), form.call(h2, a2), form.call(h2, a), nor.call(h, a), nor.call(h, a2), nor.call(h2, a2), nor.call(h2, a))
		_stab(s, Vector3(0, .075, 0), Vector3(0, .02, 0), .022, 10, .05); _ring(s, Vector3(0, .02, 0), .048, .010, Vector3.UP, 12); _lager.ballon = s.commit()
		s = _neu(); s.set_color(Color("#17181a")); var auf := func(gi: float, ho: float, dr := 1.0) -> Vector3: var q: Vector3 = form.call(PI * .5 - ho, 0.0); return Vector3(sin(gi) * q.x, q.y, -cos(gi) * q.x * dr)          # genau auf der Haut, sonst verschwindet der Mund darin
		for x: float in [-.36, .36]: _kugel(s, auf.call(x, .20, .985), Vector3(.047, .082, .016), Basis(Vector3.UP, -x) * Basis(Vector3.RIGHT, .20), 7, 12)
		var alt := Vector3.INF
		for i in 13:
			var u := lerpf(-1.0, 1.0, i / 12.0); var p: Vector3 = auf.call(u * .52, -.36 + .22 * u * u, 1.0)
			if alt != Vector3.INF: _stab(s, alt, p, .015, 8)
			alt = p
		for i: int in [0, 12]: var u := lerpf(-1.0, 1.0, i / 12.0); _kugel(s, auf.call(u * .52, -.36 + .22 * u * u, 1.0), Vector3.ONE * .021, Basis(), 5, 8)
		s.set_color(Color("#f4f2ec")); for x: float in [-.36, .36]: _kugel(s, (auf.call(x, .28, 1.0) as Vector3) + Vector3(.014, 0, -.016), Vector3(.013, .018, .008), Basis(), 5, 8)
		_lager.gesicht = _fertig(s, _mat(.35))
	var o := Node3D.new(); var k := _bild(_lager.ballon, "haut"); var m := StandardMaterial3D.new(); m.albedo_color = farbe; m.roughness = .16; m.metallic_specular = .6; m.clearcoat_enabled = true; m.clearcoat_roughness = .06; m.backlight_enabled = true; m.backlight = farbe * .25; k.material_override = m; o.add_child(k); o.add_child(_bild(_lager.gesicht, "gesicht")); return o

# ---------------------------------------------------------------- Raketen
static func raketen(zu_fuss := false) -> Node3D:
	if not _lager.has("rakete"):
		var s := _neu(); s.set_color(Color("#b8322a")); _stab(s, Vector3(0, 0, 0), Vector3(0, .74, 0), .078, 16, -1.0, true); s.set_color(Color("#eee6d2")); _stab(s, Vector3(0, .52, 0), Vector3(0, .60, 0), .080, 16); _stab(s, Vector3(0, .74, 0), Vector3(0, .86, 0), .078, 16, .058); _stab(s, Vector3(0, .86, 0), Vector3(0, .97, 0), .058, 16, .010, true)
		s.set_color(Color("#3a3c3e")); _stab(s, Vector3(0, -.07, 0), Vector3(0, .02, 0), .070, 14, .046)
		s.set_color(Color("#eee6d2"))
		for i in 3:
			var d := Vector3(sin(TAU * i / 3.0), 0, cos(TAU * i / 3.0)); var n := d.cross(Vector3.UP); var q: Array[Vector3] = [d * .07 + Vector3(0, .24, 0), d * .17 + Vector3(0, .02, 0), d * .17 - Vector3(0, .07, 0), d * .07 + Vector3(0, .02, 0)]
			for v: float in [-1.0, 1.0]: _vier(s, q[0] + n * v * .006, q[1] + n * v * .006, q[2] + n * v * .006, q[3] + n * v * .006, n * v, n * v, n * v, n * v)
		_lager.rakete = _fertig(s, _mat(.38, .1, true)); s = _neu(); s.set_color(Color("#2a2c2e")); _stab(s, Vector3(-1, 0, 0), Vector3(1, 0, 0), .014, 6); _lager.halter = _fertig(s, _mat(.5, .5))
	var o := Node3D.new(); var x := .10 if zu_fuss else .36; var fuss := Vector3(0, .92, .185) if zu_fuss else Vector3(0, .34, .50); var k := .70 if zu_fuss else 1.0
	for i in 2:
		var r := _bild(_lager.rakete, "rakete%d" % i); r.position = fuss + Vector3(x if i else -x, 0, 0); r.scale = Vector3.ONE * k; o.add_child(r)
		var q := MeshInstance3D.new(); var me := QuadMesh.new(); me.size = Vector2.ONE; me.subdivide_depth = 6; q.mesh = me; q.name = "flamme%d" % i; var m := ShaderMaterial.new(); m.shader = FLAMME; m.render_priority = 6; m.set_shader_parameter("art", 2); m.set_shader_parameter("laenge", 1.7 * k); m.set_shader_parameter("dicke", .20 * k); m.set_shader_parameter("zufall", i * .37); m.set_shader_parameter("rauschen", _rauschen())
		q.material_override = m; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.extra_cull_margin = 3.0; q.visible = false; q.transform = Transform3D(Basis(Vector3.RIGHT, PI * .5), r.position - Vector3(0, .07 * k, 0)); o.add_child(q)
	for y: float in [.16, .56]: var h := _bild(_lager.halter, "halter"); h.position = fuss + Vector3(0, y * k, 0); h.scale = Vector3(x, 1, 1); o.add_child(h)
	return o
static func _rauschen() -> Texture3D:
	var w: Variant = Game.world; var sky: Variant = w.sys.get("sky") if is_instance_valid(w) and w.get("sys") is Dictionary else null
	if is_instance_valid(sky) and sky.has_method("textur"): return sky.textur("wolken")
	if not _lager.has("rauschen"):                                                  # Buehne ohne Himmel: ein kleiner Block Rauschen
		var n := FastNoiseLite.new(); n.frequency = .09; var l: Array[Image] = n.get_seamless_image_3d(24, 24, 24); var t := ImageTexture3D.new(); for b in l: b.convert(Image.FORMAT_RGBA8)
		t.create(Image.FORMAT_RGBA8, 24, 24, 24, false, l); _lager.rauschen = t
	return _lager.rauschen
