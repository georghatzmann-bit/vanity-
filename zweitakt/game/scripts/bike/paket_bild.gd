extends Node3D
## DER KARTON: Wellpappe mit leichten Beulen, Klebeband, schlichter Aufkleber "Teile". Ursprung unten in der Mitte, +X rechts vom Fahrer, der bei +Z davor kniet.
##   baue("klein" | "mittel" | "lang" | "gross")      masse = Breite, Hoehe, Tiefe in m
##   schnitt(u) 0..1 Klebeband aufgeschnitten · klappe(i, w) i: 0 hinten, 1 vorn (die grossen), 2 links, 3 rechts · w Bogenmass, 0 = zu, OFFEN = haengt aussen
##   kante(i, u) Weltpunkt an der freien Kante der Klappe, u -1..1 laengs · schnitt_ort(u) · innen() Weltpunkt, an dem das Teil liegt (Oberkante Papier)
##   papier_ab() nimmt den Bausch heraus und gibt ihn her (faellt dann neben den Karton)
const MASSE := {klein = Vector3(.27, .15, .21), mittel = Vector3(.44, .28, .35), lang = Vector3(1.02, .21, .28), gross = Vector3(.76, .24, .64)}
const D := .0045; const OFFEN := 2.05; const INNEN := 1.92
var art := "klein"; var masse := Vector3.ONE; var w := [0.0, 0.0, 0.0, 0.0]; var _kl: Array[Node3D] = []; var _band: Array[Node3D] = []; var _papier: MeshInstance3D; var _naht: MeshInstance3D
static var _mat := {}; static var _saat := 7

static func _m(n: String) -> Material:
	if _mat.has(n): return _mat[n]
	var m: Material
	if n == "pappe": var s := ShaderMaterial.new(); s.shader = load("res://shaders/pappe.gdshader"); m = s
	else:
		var q := StandardMaterial3D.new(); m = q
		match n:
			"band": q.albedo_color = Color(.50, .33, .15); q.roughness = .20; q.metallic_specular = .6; q.cull_mode = BaseMaterial3D.CULL_DISABLED
			"schild": q.albedo_color = Color(.93, .93, .91); q.roughness = .55
			"tinte": q.albedo_color = Color(.05, .05, .055); q.roughness = .7
			"papier": q.albedo_color = Color(.71, .60, .45); q.roughness = .95; q.cull_mode = BaseMaterial3D.CULL_DISABLED
			"dunkel": q.albedo_color = Color(.02, .016, .012); q.roughness = 1.0
	_mat[n] = m; return m
## Platte aus Wellpappe: Ecke o, Kanten u und v (Meter), n nach aussen. beule = so tief sind die Dellen (m)
static func _platte(st: SurfaceTool, o: Vector3, u: Vector3, v: Vector3, n: Vector3, beule: float, saat: int) -> void:
	var f := FastNoiseLite.new(); f.seed = saat; f.frequency = 5.5; var nu := clampi(int(u.length() / .03), 4, 26); var nv := clampi(int(v.length() / .03), 3, 14); var p := []; var lu := u.length(); var lv := v.length()
	for i in nu + 1:
		var z := []
		for j in nv + 1: var a := float(i) / nu; var b := float(j) / nv; var rand := minf(minf(a, 1.0 - a) * lu, minf(b, 1.0 - b) * lv); var d := (f.get_noise_2d(a * lu, b * lv * 1.3 + 9.0) - .15) * beule * smoothstep(0.0, .05, rand); z.append([o + u * a + v * b + n * d, Vector2(a * lu, b * lv), clampf(1.0 - rand / .018, 0.0, 1.0)])
		p.append(z)
	for s: int in [1, 0]:
		var h := n * (0.0 if s == 1 else -D)
		for i in nu: for j in nv: _viereck(st, [p[i][j], p[i + 1][j], p[i + 1][j + 1], p[i][j + 1]], h, n if s == 1 else -n)
	for r: Array in [[0, 0, 1, 0, -v], [0, 1, 1, 1, v], [0, 0, 0, 1, -u], [1, 0, 1, 1, u]]:
		var a: Vector3 = p[r[0] * nu][r[1] * nv][0]; var b: Vector3 = p[r[2] * nu][r[3] * nv][0]; var l := a.distance_to(b); st.set_color(Color(1, 0, 0)); var q := [[a, 0.0, 1.0], [b, l, 1.0], [b - n * D, l, 0.0], [a - n * D, 0.0, 0.0]]; var nr: Vector3 = (r[4] as Vector3).normalized(); var vor := ((q[1][0] - q[0][0]) as Vector3).cross(q[2][0] - q[0][0]).dot(nr) < 0.0
		for k: int in ([0, 1, 2, 0, 2, 3] if vor else [0, 2, 1, 0, 3, 2]): st.set_normal(nr); st.set_uv(Vector2(q[k][1], 0)); st.set_uv2(Vector2(0, q[k][2])); st.add_vertex(q[k][0])
static func _viereck(st: SurfaceTool, q: Array, h: Vector3, n: Vector3) -> void:
	var vor := ((q[1][0] - q[0][0]) as Vector3).cross(q[2][0] - q[0][0]).dot(n) < 0.0
	for k: int in ([0, 1, 2, 0, 2, 3] if vor else [0, 2, 1, 0, 3, 2]): st.set_color(Color(0, q[k][2] * q[k][2], 0)); st.set_uv(q[k][1]); st.set_uv2(Vector2.ZERO); st.set_normal(_neigung(q, n)); st.add_vertex(q[k][0] + h)
static func _neigung(q: Array, n: Vector3) -> Vector3: var a := ((q[1][0] - q[0][0]) as Vector3).cross(q[3][0] - q[0][0]).normalized(); return a if a.dot(n) > 0.0 else -a
static func _netz(st: SurfaceTool, m: String) -> MeshInstance3D: st.generate_tangents(); var i := MeshInstance3D.new(); i.mesh = st.commit(); i.material_override = _m(m); return i
static func _neu() -> SurfaceTool: var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); return st
static func _flaeche(g: Vector2, m: String) -> MeshInstance3D: var q := PlaneMesh.new(); q.size = g; q.material = _m(m); var i := MeshInstance3D.new(); i.mesh = q; return i          # liegt in XZ, schaut nach oben

## m = genaue Groesse, wenn das Teil in keinen der vier Kartons passt (breiter Lenker, Verkleidung)
func baue(a: String, m := Vector3.ZERO) -> void:
	art = a if MASSE.has(a) else "mittel"; masse = MASSE[art] if m == Vector3.ZERO else m; _saat += 1; var h := masse * .5; var st := _neu(); var be := .0045; var hy := masse.y
	_platte(st, Vector3(-h.x, 0, h.z), Vector3(masse.x, 0, 0), Vector3(0, hy, 0), Vector3.BACK, be, _saat); _platte(st, Vector3(h.x, 0, -h.z), Vector3(-masse.x, 0, 0), Vector3(0, hy, 0), Vector3.FORWARD, be, _saat + 1)
	_platte(st, Vector3(h.x, 0, h.z), Vector3(0, 0, -masse.z), Vector3(0, hy, 0), Vector3.RIGHT, be, _saat + 2); _platte(st, Vector3(-h.x, 0, -h.z), Vector3(0, 0, masse.z), Vector3(0, hy, 0), Vector3.LEFT, be, _saat + 3); _platte(st, Vector3(-h.x, .001, -h.z), Vector3(masse.x, 0, 0), Vector3(0, 0, masse.z), Vector3.DOWN, 0.0, _saat); add_child(_netz(st, "pappe"))
	# Klappen: Gelenk an der Oberkante, Platte im Gelenkraum nach innen
	var ti := minf(h.x, h.z) * .92
	for i in 4:
		var g := Node3D.new(); add_child(g); _kl.append(g); var s := _neu()
		match i:
			0: g.position = Vector3(0, hy, -h.z); _platte(s, Vector3(-h.x, 0, 0), Vector3(masse.x, 0, 0), Vector3(0, 0, h.z - .001), Vector3.UP, .003, _saat + 5)
			1: g.position = Vector3(0, hy, h.z); _platte(s, Vector3(h.x, 0, 0), Vector3(-masse.x, 0, 0), Vector3(0, 0, -h.z + .001), Vector3.UP, .003, _saat + 6)
			2: g.position = Vector3(-h.x, hy - D * 1.3, 0); _platte(s, Vector3(0, 0, h.z - .006), Vector3(0, 0, -masse.z + .012), Vector3(ti, 0, 0), Vector3.UP, .002, _saat + 7)
			3: g.position = Vector3(h.x, hy - D * 1.3, 0); _platte(s, Vector3(0, 0, -h.z + .006), Vector3(0, 0, masse.z - .012), Vector3(-ti, 0, 0), Vector3.UP, .002, _saat + 8)
		g.add_child(_netz(s, "pappe"))
	# Klebeband laengs ueber die Naht (je eine Haelfte an jeder grossen Klappe), an den Enden ein Stueck herunter
	for i in 2: var b := _flaeche(Vector2(masse.x + .001, .024), "band"); b.position = Vector3(0, .0038, (h.z - .0125) * (1.0 if i == 0 else -1.0)); _kl[i].add_child(b); _band.append(b)
	for s: float in [-1.0, 1.0]: var b := _flaeche(Vector2(.055, .048), "band"); b.transform = Transform3D(Basis(Vector3(0, -1, 0) * s, Vector3(s, 0, 0), Vector3(0, 0, 1)), Vector3(s * (h.x + .0030), hy - .028, 0)); add_child(b)
	_naht = _flaeche(Vector2(1.0, .0022), "dunkel"); _naht.position = Vector3(0, .0045, h.z - .0005); _kl[0].add_child(_naht); _naht.visible = false
	# Aufkleber oben und Stempel an den Waenden
	var g2 := minf(masse.x * .34, .15); var sch := Node3D.new(); sch.position = Vector3(-masse.x * .5 + g2 * .72, .0042, h.z * .46); sch.rotation.y = .04; _kl[0].add_child(sch); sch.add_child(_flaeche(Vector2(g2, minf(g2 * .62, h.z * .74)), "schild")); var k := minf(g2 * .62, h.z * .74)
	_text(sch, "TEILE", Vector3(0, .0008, -k * .20), k * .36, true)
	for i in 17: var x := -g2 * .40 + g2 * .80 * i / 16.0; var l := _flaeche(Vector2(g2 * (.012 + .020 * float((i * 7) % 3) * .5), k * .26), "tinte"); l.position = Vector3(x, .0007, k * .24); sch.add_child(l)
	for s: float in [1.0, -1.0]: var t := Node3D.new(); t.transform = Transform3D(Basis(Vector3(s, 0, 0), Vector3(0, 0, s), Vector3(0, -1, 0)), Vector3(masse.x * .24 * s, hy * .46, s * (h.z + .0035))); add_child(t); _text(t, "TEILE", Vector3.ZERO, minf(hy * .24, .055), true)
	# Papier: ein grosser Bausch liegt auf dem Teil, darunter Fuellung
	var fu := _bausch(Vector2(masse.x * .94, masse.z * .92), hy * .16, _saat); fu.position.y = hy * .30; add_child(fu); _papier = _bausch(Vector2(minf(masse.x * .86, .42), minf(masse.z * .86, .34)), minf(hy * .20, .035), _saat + 20); _papier.position.y = minf(hy * .76, hy - .006 - _papier.get_aabb().end.y); add_child(_papier); _papier.visible = false          # knapp unter den inneren Klappen: es ist da, sobald man hineinsieht
func _text(e: Node3D, t: String, p: Vector3, hoch: float, liegt: bool) -> void:
	var l := Label3D.new(); l.text = t; l.font = load("res://scripts/ui/stil.gd").satz(); l.font_size = 96; l.pixel_size = hoch / 72.0; l.modulate = Color(.07, .07, .075); l.outline_size = 0; l.shaded = true; l.double_sided = false; l.position = p; l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	if liegt: l.rotation.x = -PI / 2
	e.add_child(l)
## Zerknuelltes Packpapier: viele kleine Knicke, flach schattiert
static func _bausch(g: Vector2, hoch: float, saat: int) -> MeshInstance3D:
	var f := FastNoiseLite.new(); f.seed = saat; f.frequency = 9.0; f.noise_type = FastNoiseLite.TYPE_CELLULAR; f.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB; var st := _neu(); st.set_smooth_group(-1); var n := 15; var p := []; var rng := RandomNumberGenerator.new(); rng.seed = saat
	for i in n + 1:
		var z := []
		for j in n + 1: var a := float(i) / n - .5; var b := float(j) / n - .5; var r := maxf(absf(a), absf(b)) * 2.0; z.append(Vector3(a * g.x * (1.0 - .06 * rng.randf()), (absf(f.get_noise_2d(a * g.x * 1.5, b * g.y * 1.5)) * 2.4 - r * r * .9 + rng.randf() * .35) * hoch, b * g.y * (1.0 - .06 * rng.randf())))
		p.append(z)
	for i in n: for j in n: for v: Vector3 in [p[i][j], p[i + 1][j], p[i + 1][j + 1], p[i][j], p[i + 1][j + 1], p[i][j + 1]]: st.add_vertex(v)
	st.generate_normals(); var m := MeshInstance3D.new(); m.mesh = st.commit(); m.material_override = _m("papier"); return m

## rueck: der Schnitt laeuft vom anderen Ende her (Karton steht laengs vor ihm, er zieht das Messer zu sich)
func schnitt(u: float, rueck := false) -> void: _naht.visible = u > .01; _naht.scale.x = maxf(u, .001) * (masse.x + .002); _naht.position.x = (masse.x * .5 - masse.x * .5 * u) * (1.0 if rueck else -1.0)
func aussen(i: int) -> Vector3: return (global_basis * ([Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][i] as Vector3)).normalized()
func klappe(i: int, x: float) -> void:
	w[i] = x; _kl[i].rotation = [Vector3(-x, 0, 0), Vector3(x, 0, 0), Vector3(0, 0, x), Vector3(0, 0, -x)][i]; if x > .05 and _papier != null: _papier.visible = true
func kante(i: int, u: float) -> Vector3:
	var h := masse * .5; var ti := minf(h.x, h.z) * .92; return _kl[i].global_transform * ([Vector3(u * h.x, 0, h.z), Vector3(u * h.x, 0, -h.z), Vector3(ti, 0, u * h.z), Vector3(-ti, 0, u * h.z)][i] as Vector3)
## Richtung vom Gelenk zur freien Kante und Oberseite der Klappe (Welt)
func richtung(i: int) -> Array: var b := _kl[i].global_basis; return [(b * ([Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][i] as Vector3)).normalized(), b.y.normalized()]
func schnitt_ort(u: float) -> Vector3: return global_transform * Vector3(lerpf(-.5, .5, u) * masse.x * .97, masse.y + .004, 0)
## So tief (m bis zur freien Kante) laeuft die Strecke a-b (Welt) durch eine Wand oder Klappe, 0 = frei. Fuer den Unterarm
func durch(a: Vector3, b: Vector3) -> float:
	var h := masse * .5; var ti := minf(h.x, h.z) * .92; var m := 0.0; var inv := global_transform.affine_inverse(); var c := inv * a; var d := inv * b
	for i in 4:
		var kx := _kl[i].global_transform.affine_inverse(); var p := kx * a; var q := kx * b; var ax := 2 if i < 2 else 0; var an := 2 - ax; var sg := 1.0 if i % 2 == 0 else -1.0
		if p.y * q.y < 0.0:
			var z := p.lerp(q, p.y / (p.y - q.y)); var l := z[ax] * sg; var ln := h.z if i < 2 else ti
			if l > 0.0 and l < ln and absf(z[an]) < h[an]: m = maxf(m, minf(ln - l, h[an] - absf(z[an])) + .06)          # auch eine Beruehrung am Rand zaehlt, sonst weicht der Ellbogen ihr nicht aus
		var wo := -sg * h[ax]
		if (c[ax] - wo) * (d[ax] - wo) < 0.0:
			var z := c.lerp(d, (wo - c[ax]) / (d[ax] - c[ax])); if z.y > 0.0 and z.y < masse.y and absf(z[an]) < h[an]: m = maxf(m, masse.y - z.y + .06)
	return m
func innen() -> Vector3: return global_transform * Vector3(0, masse.y * .42, 0)
func papier_ab() -> MeshInstance3D:
	var p := _papier; if p == null: return null
	var x := p.global_transform; remove_child(p); get_parent().add_child(p); p.global_transform = x; p.visible = true; _papier = null
	return p
static func blatt(saat: int, g := Vector2(.24, .19)) -> MeshInstance3D: return _bausch(g, .045, saat)
