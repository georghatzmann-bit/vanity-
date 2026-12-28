extends Node3D
## LADESAEULEN: genau dort, wo in Heimsheim in echt welche stehen (Kartendaten "charging_station", data/map.json). bike/laden.gd legt diesen Knoten an und fragt ihn.
##   naechste(p) -> [Nummer, Abstand] · orte() -> Array[Vector2] · kabel(von, nach, auto) Ladekabel von der Saeule (oder vom Garagentor) zum Anschluss · kabel_weg()
## Saeule: Blech, 1,55 m hoch, zwei Klappen, Bildschirm, Leuchtring gruen (frei) oder blau (laedt). Alles selbst gebaut, keine Firmenzeichen.
const R := 4.6                                ## so nah muss das Auto stehen: das Kabel ist fuenf Meter lang
const SICHT := 160.0
static var _o: Array[Vector2] = []
var _s: Array[Node3D] = []; var _ring: Array[StandardMaterial3D] = []; var _kabel: MeshInstance3D; var _anschluss := []; var _laedt := -1

static func orte() -> Array[Vector2]:
	if _o.is_empty(): for p: Array in Geo.map.get("pts", []): if p[0] == "charging_station": _o.append(Vector2(p[1], p[2]))
	return _o
static func naechste(p: Vector3) -> Array:
	var b := -1; var d := 1e9; var l := orte()
	for i in l.size(): var a := l[i].distance_to(Vector2(p.x, p.z)); if a < d: d = a; b = i
	return [b, d]
func _init() -> void: name = "ladesaeulen"
func _ready() -> void:
	var fuss := BoxMesh.new(); fuss.size = Vector3(.44, .10, .34); var k := BoxMesh.new(); k.size = Vector3(.36, 1.42, .24); var dach := BoxMesh.new(); dach.size = Vector3(.38, .03, .26)
	var klappe := BoxMesh.new(); klappe.size = Vector3(.12, .15, .012); var bild := BoxMesh.new(); bild.size = Vector3(.20, .12, .008); var ring := BoxMesh.new(); ring.size = Vector3(.365, .018, .245)
	var grau := _mat(Color(.52, .54, .55), .45); var dunkel := _mat(Color(.05, .055, .06), .5); var beton := _mat(Color(.42, .41, .39), .95); var hell := _mat(Color(.78, .79, .78), .4); var glas := _mat(Color(.02, .03, .035), .12)
	var l := orte()
	for i in l.size():
		var n := StaticBody3D.new(); n.collision_layer = 1; n.collision_mask = 0; var p := l[i]; add_child(n); n.global_transform = Transform3D(Basis(Vector3.UP, _blick(p)), Vector3(p.x, Geo.height(p.x, p.y) - .03, p.y))
		var f := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(.44, 1.6, .34); f.shape = b; f.position.y = .8; n.add_child(f)
		_teil(n, fuss, beton, Vector3(0, .05, 0)); _teil(n, k, hell, Vector3(0, .81, 0)); _teil(n, dach, dunkel, Vector3(0, 1.535, 0))
		var r := _mat(Color(.1, .5, .25), .4); r.emission_enabled = true; r.emission = Color(.12, .9, .4); r.emission_energy_multiplier = 1.4; _ring.append(r); _teil(n, ring, r, Vector3(0, 1.46, 0))
		_teil(n, bild, glas, Vector3(0, 1.30, .122)); _teil(n, klappe, dunkel, Vector3(-.085, .98, .125)); _teil(n, klappe, dunkel, Vector3(.085, .98, .125)); _teil(n, ring, grau, Vector3(0, .13, 0))
		for t: Array in [["Strom", .0011, Vector3(0, 1.32, .1275), Color(.8, .95, 1)], ["Kabel einstecken", .0005, Vector3(0, 1.275, .1275), Color(.7, .8, .85)], ["Typ 2", .0006, Vector3(-.085, .885, .1225), Color(.12, .13, .14)], ["Schuko", .0006, Vector3(.085, .885, .1225), Color(.12, .13, .14)]]:
			var s := Label3D.new(); s.text = t[0]; s.font_size = 48; s.pixel_size = t[1]; s.position = t[2]; s.modulate = t[3]; s.outline_size = 0; s.double_sided = false; s.shaded = true; s.visibility_range_end = 22.0; n.add_child(s)
		_s.append(n)
func _mat(c: Color, r: float) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = r; return m
func _teil(n: Node3D, m: Mesh, a: Material, p: Vector3) -> void: var i := MeshInstance3D.new(); i.mesh = m; i.material_override = a; i.position = p; i.visibility_range_end = SICHT; n.add_child(i)
## Zur naechsten Strasse oder zum naechsten Parkplatz schauen
func _blick(p: Vector2) -> float:
	var z := Vector2.INF; var d := 1e9
	for c: Array in Geo.map.get("cars", []): var q := Vector2(c[0], c[1]); var a := q.distance_to(p); if a < d: d = a; z = q
	return atan2(z.x - p.x, z.y - p.y) if z != Vector2.INF else 0.0
## Hier kommt das Kabel aus der Saeule
func dose(i: int) -> Vector3: return _s[i].global_transform * Vector3(-.085, .97, .15) if i >= 0 and i < _s.size() else Vector3.INF
func kabel(von: Vector3, nach: Vector3, i := -1) -> void:
	var neu := [von, nach]; if _kabel != null and _kabel.visible and _anschluss.size() == 2 and (_anschluss[0] as Vector3).distance_to(von) < .02 and (_anschluss[1] as Vector3).distance_to(nach) < .02: return
	_anschluss = neu
	if _kabel == null: _kabel = MeshInstance3D.new(); _kabel.material_override = _mat(Color(.02, .02, .022), .55); _kabel.top_level = true; add_child(_kabel); _kabel.global_transform = Transform3D.IDENTITY
	_kabel.mesh = schlauch(von, nach); _kabel.visible = true; _licht(i)
func kabel_weg() -> void:
	if _kabel: _kabel.visible = false
	_licht(-1)
func _licht(i: int) -> void:
	if _laedt >= 0 and _laedt < _ring.size(): _ring[_laedt].emission = Color(.12, .9, .4)
	_laedt = i; if i >= 0 and i < _ring.size(): _ring[i].emission = Color(.15, .45, 1.0)
## Kabel: faellt an beiden Enden herunter und liegt dazwischen in einem lockeren Bogen auf dem Boden
static func schlauch(a: Vector3, e: Vector3) -> ArrayMesh:
	const N := 44; const RR := .011; const K := 7; var p := PackedVector3Array(); var w := Vector3(e.x - a.x, 0, e.z - a.z); var q := Vector3(-w.z, 0, w.x).normalized() * minf(w.length() * .16, .45)
	for i in N + 1:
		var u := float(i) / N; var s := smoothstep(0.0, 1.0, u); var v := a.lerp(e, lerpf(u, s, .55)) + q * sin(u * TAU) * .7 * sin(u * PI); var b := Geo.height(v.x, v.z) + .015
		var l := minf(w.length() * u, 9.0); var r := minf(w.length() * (1.0 - u), 9.0); var ha := maxf(a.y - b, 0.0); var he := maxf(e.y - b, 0.0)
		v.y = b + ha * exp(-pow(l / .34, 1.5)) + he * exp(-pow(r / .30, 1.5)); if i == 0: v = a
		if i == N: v = e
		p.append(v)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in N + 1:
		var t := (p[mini(i + 1, N)] - p[maxi(i - 1, 0)]).normalized(); var x := t.cross(Vector3.UP if absf(t.y) < .95 else Vector3.RIGHT).normalized(); var y := x.cross(t)
		for k in K + 1: var g := TAU * k / K; var n := x * cos(g) + y * sin(g); st.set_normal(n); st.add_vertex(p[i] + n * RR)
	for i in N:
		for k in K: var o := i * (K + 1) + k; for z: int in [o, o + K + 1, o + 1, o + 1, o + K + 1, o + K + 2]: st.add_index(z)
	return st.commit()
