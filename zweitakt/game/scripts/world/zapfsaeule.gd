extends Node3D
## DIE ZAPFSAEULEN DER ESSO: 4 Inseln, je 2 Saeulen, je 2 Seiten = 16 Stellen mit echter Pistole, Schlauch und Anzeige. Das Haus (3616) laesst je Seite einen Halter frei (blender/wz_tank.py), dort haengt unsere Pistole.
##   LESEN  stelle(nr) · naechste(p, frei) -> nr | -1     (Gruppe "zapfsaeulen")
##   Stelle: x Weltlage (Ursprung Saeulenfuss, +Z zum Kunden, +X seine rechte Hand) · halter Lage der Pistole im Halter · pistole Node3D · auslass Schlauch oben · zeige(euro, liter, sorte, preis) · frei: true, solange niemand die Pistole hat
## Masse: Blender-Raum des Hauses, Drehung (.961, -.2754). Die Pistole: Ursprung im Griff, -Z zum Rohr, +Z zum Schlauch, Hebel unten (-Y).
const O := Vector3(412.82, 57.0, -1188.15); const HX := Vector3(.961286, 0, .275482); const HY := Vector3(.275482, 0, -.961286)
const INSELN := [[4.6, .0875], [12.9, .0506], [21.3, .0678], [29.6, .0871]]; const XM := 5.25
const KNICK := .698                          ## 40 Grad: so weit zeigt das Rohr nach unten
const SPITZE := Vector3(0, -.0964, -.2649); const TIEF := .080     ## Rohrende; so weit steckt es im Stutzen
const ENDE := Vector3(0, -.004, .150)        ## hier kommt der Schlauch heraus
var stellen: Array[Stelle] = []
static var _pist: ArrayMesh; static var _mat := {}

class Stelle:
	var nr := 0; var x := Transform3D.IDENTITY; var halter := Transform3D.IDENTITY; var auslass := Vector3.ZERO; var pistole: Node3D; var seil: Seil; var frei := true; var schild: Node3D; var boden := 0.0; var _tafel: Array[Label3D] = []
	func stand(rechts: bool) -> Transform3D: var s := .24 if rechts else .68; return Transform3D(x.basis, x * Vector3(s, 0, .84))          ## hier steht der Kunde, Blick zur Saeule (-Z)
	func zeige(euro: float, liter: float, sorte: String, preis: float) -> void:
		if schild == null: _bau()
		_tafel[0].text = ("%.2f" % euro).replace(".", ","); _tafel[1].text = ("%.2f" % liter).replace(".", ","); _tafel[2].text = ("%.3f" % preis).replace(".", ","); _tafel[3].text = sorte + "\n€ / l"
	func _bau() -> void:
		schild = Node3D.new(); pistole.get_parent().add_child(schild); schild.global_transform = Transform3D(x.basis, x * Vector3(0, 1.384, .2985))
		var q := MeshInstance3D.new(); var m := QuadMesh.new(); m.size = Vector2(.612, .416); q.mesh = m; var ma := StandardMaterial3D.new(); ma.albedo_color = Color(.045, .05, .055); ma.roughness = .35; ma.emission_enabled = true; ma.emission = Color(.03, .05, .06); q.material_override = ma; schild.add_child(q)
		for a: Array in [[.27, .135, 92], [.27, .005, 92], [.27, -.122, 70], [-.27, -.122, 30]]:
			var l := Label3D.new(); l.font_size = a[2]; l.pixel_size = .0012; l.position = Vector3(a[0], a[1], .004); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if a[0] > 0.0 else HORIZONTAL_ALIGNMENT_LEFT; l.modulate = Color(.93, .97, 1.0); l.outline_size = 0; l.shaded = false; l.double_sided = false; schild.add_child(l); _tafel.append(l)
		for a: Array in [["Betrag €", .135], ["Liter", .005]]:
			var l := Label3D.new(); l.text = a[0]; l.font_size = 30; l.pixel_size = .0012; l.position = Vector3(-.27, a[1], .004); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; l.modulate = Color(.62, .70, .76); l.outline_size = 0; l.shaded = false; l.double_sided = false; schild.add_child(l)

## Schlauch: Punkte mit Schwerkraft und fester Laenge, haengt zwischen Auslass und Pistole, liegt auf dem Boden, geht um Fahrer und Moped herum
class Seil extends MeshInstance3D:
	const N := 26; const R := .0135; const SEITEN := 7
	var p := PackedVector3Array(); var alt := PackedVector3Array(); var a := Vector3.ZERO; var ende := Transform3D.IDENTITY; var boden := 0.0; var insel := {}; var laenge := 2.6; var koerper: Array = []; var moped := Transform3D.IDENTITY; var hat_moped := false; var _am := ArrayMesh.new(); var ruht := false; var wach := 0.0          ## ruht: haengt still und kostet nichts. wach: so lange haengt die Pistole schon wieder im Halter
	func start() -> void:
		p.resize(N); var e := ende * ENDE
		for i in N: var u := float(i) / (N - 1); p[i] = a.lerp(e, u) - Vector3.UP * sin(PI * u) * .55
		alt = p.duplicate(); mesh = _am; laenge = weite(); for i in 240: rechne(1.0 / 60.0)
		male(); ruht = true
	func weite() -> float: return clampf(a.distance_to(ende * ENDE) * 1.16 + .55, 2.35, 5.2)
	func rechne(dt: float) -> void:
		dt = minf(dt, .034); laenge = move_toward(laenge, weite(), dt * 2.2); var l := laenge / (N - 1); var e := ende * ENDE; var ez := ende.basis.z.normalized(); var g := 9.81 * dt * dt
		for i in N: var v := (p[i] - alt[i]) * .955; alt[i] = p[i]; p[i] += v.limit_length(.25) - Vector3.UP * g
		for k in 14:
			p[0] = a; p[1] = a - Vector3.UP * l; p[N - 1] = e; p[N - 2] = e + ez * l * .9 - Vector3.UP * l * .12
			for i in N - 1:
				var d := p[i + 1] - p[i]; var w := d.length(); if w < 1e-5: continue
				d *= (w - l) / w * .5; p[i] += d; p[i + 1] -= d
			for i in range(2, N - 3): var m := (p[i - 1] + p[i + 1]) * .5; p[i] = p[i].lerp(m, .10)
			for i in N - 4:          # Gummi knickt nicht: enge Boegen werden rund
				var d := p[i + 4] - p[i]; var w := d.length(); if w > l * 2.9 or w < 1e-5: continue
				d *= (l * 2.9 - w) / w * .12; p[i] -= d; p[i + 4] += d
			if k % 3 == 2: _hindernis()
		p[0] = a; p[N - 1] = e
	func _hindernis() -> void:
		var inv := moped.affine_inverse()
		for i in range(2, N - 1):
			var q := p[i]; var y := boden
			if not insel.is_empty(): var li: Vector3 = (insel.inv as Transform3D) * q; if absf(li.x) < 2.7 and li.z < .86: y = insel.y
			if q.y < y + R: q.y = y + R; alt[i] = alt[i].lerp(q, .5)
			for c: Vector3 in koerper:
				var h := Vector2(q.x - c.x, q.z - c.z); var w := h.length(); if w < .20 and w > .001 and q.y < c.y + 1.35 and i < N - 3: h *= .20 / w; q.x = c.x + h.x; q.z = c.z + h.y
			if hat_moped and i < N - 4:
				var m := inv * q; if absf(m.x) < .22 and absf(m.z) < .9 and m.y < .80 and m.y > -.2: m.x = signf(m.x) * .22 if m.y < .62 else m.x; m.y = maxf(m.y, .80) if absf(m.x) < .22 else m.y; q = moped * m
			p[i] = q
	func glatt() -> PackedVector3Array:          ## fuer das Bild: Zacken der Rechnung weg, die Enden bleiben genau
		var a1 := p.duplicate()
		for k in 6:
			var b := a1.duplicate()
			for i in range(1, N - 1): b[i] = a1[i] * .5 + (a1[i - 1] + a1[i + 1]) * .25
			a1 = b
		return a1
	func knick() -> float:          ## Pruefstand: groesster Winkel zwischen zwei Stuecken, Grad
		var g := glatt(); var m := 0.0
		for i in range(1, N - 1): m = maxf(m, rad_to_deg((g[i] - g[i - 1]).angle_to(g[i + 1] - g[i])))
		return m
	func male() -> void:
		var p := glatt(); var q := PackedVector3Array()
		for i in N - 1:
			for k in 2: var t := k * .5; q.append(p[i].cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, N - 1)], t))
		q.append(p[N - 1]); var v := PackedVector3Array(); var no := PackedVector3Array(); var ix := PackedInt32Array(); var u := Vector3.RIGHT; var inv := global_transform.affine_inverse()
		for i in q.size():
			var d := (q[mini(i + 1, q.size() - 1)] - q[maxi(i - 1, 0)]).normalized(); u = (u - d * u.dot(d)).normalized() if absf(u.dot(d)) < .98 else d.cross(Vector3.FORWARD).normalized(); var w := d.cross(u)
			for s in SEITEN: var c := TAU * s / SEITEN; var n := u * cos(c) + w * sin(c); v.append(inv * (q[i] + n * R)); no.append(inv.basis * n)
			if i > 0: for s in SEITEN: var b := (i - 1) * SEITEN + s; var c2 := (i - 1) * SEITEN + (s + 1) % SEITEN; ix.append_array([b, b + SEITEN, c2, c2, b + SEITEN, c2 + SEITEN])
		var ar := []; ar.resize(Mesh.ARRAY_MAX); ar[Mesh.ARRAY_VERTEX] = v; ar[Mesh.ARRAY_NORMAL] = no; ar[Mesh.ARRAY_INDEX] = ix; _am.clear_surfaces(); _am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)

func _init() -> void: name = "zapfsaeulen"; add_to_group("zapfsaeulen"); process_priority = 20          # nach den Figuren, sonst haengt der Schlauch ein Bild hinterher
func _ready() -> void:
	var nr := 0
	for i: Array in INSELN:
		for s: float in [-1.0, 1.0]:
			for f: float in [1.0, -1.0]:
				_stelle(nr, Transform3D(Basis(HY * f, Vector3.UP, HX * f), O + HX * XM + HY * (float(i[0]) + s * 1.12) + Vector3.UP * (float(i[1]) + .17))); nr += 1
func _stelle(nr: int, x: Transform3D) -> void:
	var s := Stelle.new(); s.nr = nr; s.x = x; s.boden = x.origin.y - .17; var z := Vector3(0, -.80, .60); var y := Vector3(0, .60, .80); s.halter = x * Transform3D(Basis(y.cross(z), y, z), Vector3(.46, 1.02, .475)); s.auslass = x * Vector3(.66, 1.70, .02)
	s.pistole = MeshInstance3D.new(); (s.pistole as MeshInstance3D).mesh = pistole_netz(); s.pistole.name = "pistole_%d" % nr; (s.pistole as MeshInstance3D).visibility_range_end = 70.0; add_child(s.pistole); s.pistole.global_transform = s.halter
	s.seil = Seil.new(); s.seil.material_override = stoff("gummi"); s.seil.visibility_range_end = 70.0; add_child(s.seil); s.seil.global_position = x.origin; s.seil.custom_aabb = AABB(Vector3(-7, -2, -7), Vector3(14, 6, 14)); s.seil.a = s.auslass; s.seil.ende = s.halter; s.seil.boden = s.boden; s.seil.insel = {inv = x.affine_inverse(), y = x.origin.y}
	s.seil.start(); stellen.append(s)
func stelle(nr: int) -> Stelle: return stellen[nr] if nr >= 0 and nr < stellen.size() else null
## Welche Stelle gehoert zu diesem Moped (steht davor, Schlauch reicht)
func naechste(p: Vector3, nur_frei := true) -> int:
	var gut := -1; var best := INF
	for s in stellen:
		var l := s.x.affine_inverse() * p; if l.z < .95 or l.z > 3.7 or absf(l.x) > 2.7 or absf(l.y) > 1.5 or nur_frei and not s.frei: continue
		var w := absf(l.x - .3) + l.z * .8; if w < best: best = w; gut = s.nr
	return gut
## Gerechnet wird nur ein Schlauch, dessen Pistole jemand in der Hand hat, und noch 3 s danach. Von selbst zur Ruhe (_still) kam die Rechnung nie: Alle 16 liefen immer und ueberall mit (0.2.4: ueber die Haelfte der Skriptzeit je Bild)
func _process(dt: float) -> void:
	for s in stellen:
		if s.frei and s.seil.ruht: continue
		s.seil.wach = s.seil.wach + dt if s.frei else 0.0; s.seil.ende = s.pistole.global_transform; s.seil.rechne(dt); s.seil.male(); s.seil.ruht = s.frei and (s.seil.wach > 3.0 or _still(s.seil))
func _still(q: Seil) -> bool:
	if absf(q.laenge - q.weite()) > .01: return false
	for i in Seil.N: if q.p[i].distance_squared_to(q.alt[i]) > 4e-7: return false
	return true

# ================================================================ Netze
static func stoff(n: String) -> StandardMaterial3D:
	if _mat.has(n): return _mat[n]
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
	match n:
		"gummi": m.albedo_color = Color(.028, .028, .030); m.vertex_color_use_as_albedo = false; m.roughness = .62
		"plast": m.roughness = .48
		"metall": m.metallic = .9; m.roughness = .30
		"loch": m.albedo_color = Color(.004, .004, .005); m.vertex_color_use_as_albedo = false; m.roughness = 1.0; m.metallic_specular = 0.0
	_mat[n] = m; return m
## Schlauchhaut ueber Querschnitte: [Mitte, Halbmasse (x, y), Kante 2 = rund, 4 = Kasten]; die Querschnitte stehen quer zum Weg
static func haut(st: SurfaceTool, r: Array, farbe: Color, sei := 14, deckel := true) -> void:
	var ringe: Array[PackedVector3Array] = []; var n := r.size()
	for i in n:
		var d := ((r[mini(i + 1, n - 1)][0] as Vector3) - (r[maxi(i - 1, 0)][0] as Vector3)).normalized(); var u := Vector3.RIGHT if absf(d.x) < .9 else Vector3.UP; u = (u - d * u.dot(d)).normalized(); var w := u.cross(d); if w.y < 0.0 and absf(d.y) < .9: w = -w
		var k := PackedVector3Array(); var h: Vector2 = r[i][1]; var e := 2.0 / float(r[i][2])
		for s in sei: var a := TAU * s / sei; var c := cos(a); var t := sin(a); k.append((r[i][0] as Vector3) + u * h.x * signf(c) * pow(absf(c), e) + w * h.y * signf(t) * pow(absf(t), e))
		ringe.append(k)
	st.set_color(farbe)
	for i in n - 1:
		var m: Vector3 = ((r[i][0] as Vector3) + (r[i + 1][0] as Vector3)) * .5
		for s in sei: var t := (s + 1) % sei; _vier(st, ringe[i][s], ringe[i][t], ringe[i + 1][t], ringe[i + 1][s], m)
	if deckel:
		for j: Array in [[0, 1], [n - 1, n - 2]]:
			var c: Vector3 = r[j[0]][0]; var aus: Vector3 = (c - (r[j[1]][0] as Vector3)); for s in sei: _drei(st, c, ringe[j[0]][s], ringe[j[0]][(s + 1) % sei], aus)
static func _drei(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, aus: Vector3) -> void:
	if (b - a).cross(c - a).dot(aus) > 0.0: var t := b; b = c; c = t          # Godot: Vorderseite im Uhrzeigersinn
	for v in [a, b, c]: st.add_vertex(v)
static func _vier(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, mitte: Vector3) -> void: var aus := (a + b + c + d) * .25 - mitte; _drei(st, a, b, c, aus); _drei(st, a, c, d, aus)
static func fertig(st: SurfaceTool, am: ArrayMesh, m: String) -> void: st.index(); st.generate_normals(); st.commit(am); am.surface_set_material(am.get_surface_count() - 1, stoff(m))
static func neu(glatt := 1) -> SurfaceTool: var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(glatt); return st

## Zapfpistole, wie sie ueberall haengt: Griff mit farbigem Ueberzug, Hebel im Buegel, Kopf mit Ueberwurf, geknicktes Rohr, Drehgelenk am Schlauch
static func pistole_netz() -> ArrayMesh:
	if _pist: return _pist
	var am := ArrayMesh.new(); var gr := Color("#1f7a3d"); var sw := Color("#17181a"); var st := neu()
	haut(st, [[Vector3(0, -.004, .112), Vector2(.012, .012), 2.2], [Vector3(0, -.004, .108), Vector2(.0165, .0175), 2.4], [Vector3(0, -.001, .075), Vector2(.0165, .0185), 2.6], [Vector3(0, .002, .02), Vector2(.0170, .0200), 2.6], [Vector3(0, .004, -.03), Vector2(.0185, .0225), 2.7], [Vector3(0, .002, -.055), Vector2(.0215, .0270), 2.8], [Vector3(0, .000, -.085), Vector2(.0215, .0275), 2.8], [Vector3(0, -.001, -.100), Vector2(.0185, .0215), 2.4], [Vector3(0, -.001, -.104), Vector2(.0150, .0165), 2.2]], gr, 18)
	fertig(st, am, "plast"); st = neu()
	haut(st, [[Vector3(0, -.024, -.070), Vector2(.0075, .006), 3.0], [Vector3(0, -.052, -.062), Vector2(.0075, .0045), 3.0], [Vector3(0, -.066, -.040), Vector2(.0075, .0040), 3.0], [Vector3(0, -.066, .020), Vector2(.0075, .0040), 3.0], [Vector3(0, -.058, .062), Vector2(.0075, .0040), 3.0], [Vector3(0, -.030, .088), Vector2(.0075, .0045), 3.0], [Vector3(0, -.012, .096), Vector2(.0075, .006), 3.0]], sw, 10)          # Buegel
	haut(st, [[Vector3(0, -.020, -.058), Vector2(.0060, .0045), 3.0], [Vector3(0, -.034, -.040), Vector2(.0070, .0040), 3.0], [Vector3(0, -.040, .000), Vector2(.0075, .0035), 3.0], [Vector3(0, -.038, .040), Vector2(.0075, .0035), 3.0], [Vector3(0, -.034, .066), Vector2(.0065, .0030), 3.0]], Color("#2a2c30"), 10)          # Hebel
	haut(st, [[Vector3(0, -.001, -.100), Vector2(.0165, .0165), 2.0], [Vector3(0, -.001, -.112), Vector2(.0175, .0175), 2.0], [Vector3(0, -.001, -.124), Vector2(.0150, .0150), 2.0]], sw, 12); fertig(st, am, "plast"); st = neu()
	var hell := Color("#b9bcc0"); var d := Vector3(0, -sin(KNICK), -cos(KNICK)); var k := SPITZE - d * .15
	haut(st, [[Vector3(0, -.001, -.112), Vector2(.0112, .0112), 2.0], [k + Vector3(0, .0, .016), Vector2(.0108, .0108), 2.0], [k + Vector3(0, -.0016, .004), Vector2(.0106, .0106), 2.0], [k + d * .012, Vector2(.0105, .0105), 2.0], [k + d * .10, Vector2(.0103, .0103), 2.0], [SPITZE, Vector2(.0100, .0100), 2.0]], hell, 14, false)
	haut(st, [[SPITZE, Vector2(.0100, .0100), 2.0], [SPITZE - d * .02, Vector2(.0082, .0082), 2.0]], Color("#33363a"), 14)
	haut(st, [[Vector3(0, -.004, .108), Vector2(.0125, .0125), 2.0], [Vector3(0, -.004, .122), Vector2(.0140, .0140), 2.0], [Vector3(0, -.004, .134), Vector2(.0140, .0140), 2.0], [Vector3(0, -.004, .152), Vector2(.0150, .0150), 2.0]], hell, 14); fertig(st, am, "metall"); _pist = am; return am
