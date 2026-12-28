extends RefCounted
## Zeichendaten fuer Minikarte, grosse Karte und Ladeschirm: Gelaende-Textur, Flaechen, Haeuser und Strassen als fertige 2D-Netze (einmal gebaut, danach nur noch Transform).
## Koordinaten wie im Spiel: x = Ost, y = Sued (Meter). vorbereiten() baut im Hintergrund, holen() liefert die Netze (wartet, wenn noetig).
const Faeden := preload("res://scripts/core/faeden.gd")
const FLAECHE := {F = Color("#2f4236"), A = Color("#3a3f36"), M = Color("#434f3a"), O = Color("#4c5939"), P = Color("#4d4f4d"), W = Color("#3f6a80"), Y = Color("#4d4f4d"), J = Color("#4f4c42"), C = Color("#45543e"), S = Color("#48634a")}
## Farbe je Strassenklasse; alpha < .7 = Nebenweg (verschwindet, wenn man weit herauszoomt)
const STRASSE := {motorway = Color("#f5f3ec"), motorway_link = Color("#d9d6cb"), secondary = Color("#f5f3ec"), tertiary = Color("#f5f3ec"), residential = Color("#c9c6ba"), living_street = Color("#c9c6ba"), busway = Color("#9d9b90"), service = Color("#8d8b80", .6), track = Color("#6f7361", .6), footway = Color("#76766b", .5), path = Color("#6f7361", .5), steps = Color("#76766b", .5)}
const RANG := ["steps", "path", "footway", "track", "service", "busway", "living_street", "residential", "tertiary", "secondary", "motorway_link", "motorway"]
static var _hoehe: ImageTexture
static var _netze := {}
static var _aufgabe := -1

static func hoehen_textur() -> Texture2D:
	if _hoehe == null: var i := Image.create_from_data(1537, 2049, false, Image.FORMAT_RF, Geo.heights.to_byte_array()); i.convert(Image.FORMAT_RH); _hoehe = ImageTexture.create_from_image(i)
	return _hoehe
static func grund_material(linien := 1.0) -> ShaderMaterial: var m := ShaderMaterial.new(); m.shader = load("res://shaders/ui_grund.gdshader"); m.set_shader_parameter("hoehen", hoehen_textur()); m.set_shader_parameter("linien", linien); return m
static func strassen_material(kontur := 0.0, farbe := Color(0, 0, 0, 0), mindest := .9) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/ui_strasse.gdshader"); m.set_shader_parameter("kontur", kontur); m.set_shader_parameter("farbe", farbe); m.set_shader_parameter("mindest", mindest); return m

static func vorbereiten() -> void: if _aufgabe < 0 and _netze.is_empty(): _aufgabe = WorkerThreadPool.add_task(_bauen, false, "Kartenbild")
static func holen() -> Dictionary:
	if _aufgabe >= 0: Faeden.warte(_aufgabe); _aufgabe = -1
	if _netze.is_empty(): _bauen()
	for k: String in ["flaechen", "haeuser", "strassen"]: if _netze[k] is Array: _netze[k] = _mesh(_netze[k])
	return _netze
static func fertig() -> bool: return not _netze.is_empty() or _aufgabe >= 0 and WorkerThreadPool.is_task_completed(_aufgabe)
static func _mesh(a: Array) -> ArrayMesh: var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a[0], [], {}, a[1]); return m

static func _bauen() -> void:
	var n := {}; var f := [PackedVector3Array(), PackedColorArray(), PackedInt32Array()]; var reih := {A = 0, M = 1, F = 2, S = 3, C = 3, J = 3, O = 4, P = 5, Y = 5, W = 6}
	var fl: Array = Geo.map.areas.duplicate(); fl.sort_custom(func(a: Array, b: Array) -> bool: return int(reih.get(str(a[0]).left(1), 0)) < int(reih.get(str(b[0]).left(1), 0)))
	for a: Array in fl: _vieleck(f, a[1], FLAECHE.get(str(a[0]).left(1), FLAECHE.M))
	n.flaechen = _felder(f); f = [PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	for g: Dictionary in Geo.buildings:
		var fk := int(g.get("f", 0)); var c := Color("#5f5f57"); if g.get("poi", null) and str(g.poi) != "": c = Color("#8a8779")
		elif fk in [2463, 2723, 2721]: c = Color("#54544c")
		_vieleck(f, g.p, c)
	n.haeuser = _felder(f)
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var co := PackedColorArray(); var cu := PackedFloat32Array(); var ix := PackedInt32Array(); var r: Array = range(Geo.map.roads.size()); r.sort_custom(func(a: int, b: int) -> bool: return RANG.find(Geo.map.roads[a].k) < RANG.find(Geo.map.roads[b].k))
	for i: int in r:
		var s: Dictionary = Geo.map.roads[i]; if s.get("t", 0): continue
		var c: Color = STRASSE.get(s.k, STRASSE.service); var hb := float(s.w) * .5; if s.k in ["footway", "path", "steps"]: hb = minf(hb, 1.1)
		for k in s.p.size() - 1:
			var a := Geo.node_pos(s.p[k]); var b := Geo.node_pos(s.p[k + 1]); var l := a.distance_to(b); if l < .05: continue
			var m := (a + b) * .5; var d := (b - a) / l; var o := v.size()
			for e: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: v.append(Vector3(m.x, m.y, 0)); uv.append(e); co.append(c); cu.append_array([d.x, d.y, l * .5, hb])
			ix.append_array([o, o + 1, o + 2, o, o + 2, o + 3])
	var z := []; z.resize(Mesh.ARRAY_MAX); z[Mesh.ARRAY_VERTEX] = v; z[Mesh.ARRAY_TEX_UV] = uv; z[Mesh.ARRAY_COLOR] = co; z[Mesh.ARRAY_CUSTOM0] = cu; z[Mesh.ARRAY_INDEX] = ix; n.strassen = [z, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT]; _netze = n
static func _felder(f: Array) -> Array: var z := []; z.resize(Mesh.ARRAY_MAX); z[Mesh.ARRAY_VERTEX] = f[0]; z[Mesh.ARRAY_COLOR] = f[1]; z[Mesh.ARRAY_INDEX] = f[2]; return [z, 0]
static func _vieleck(f: Array, pts: Array, c: Color) -> void:
	var p := PackedVector2Array(); for q: Array in pts: var w := Vector2(q[0], q[1]); if p.is_empty() or p[-1].distance_squared_to(w) > .0004: p.append(w)
	if p.size() > 2 and p[0].distance_squared_to(p[-1]) < .0004: p.remove_at(p.size() - 1)
	if p.size() < 3: return
	var t := Geometry2D.triangulate_polygon(p); if t.is_empty(): return
	var v: PackedVector3Array = f[0]; var co: PackedColorArray = f[1]; var ix: PackedInt32Array = f[2]; var o := v.size()
	for w in p: v.append(Vector3(w.x, w.y, 0)); co.append(c)
	for i in t: ix.append(o + i)
	f[0] = v; f[1] = co; f[2] = ix

## Baut die Kartenebenen unter einen Knoten2D (Weltmeter). Rueckgabe: Materialien, deren "px" (Meter je Punkt) der Nutzer nachfuehrt.
static func ebenen(eltern: Node2D, mit_grund := true, mindest := .9) -> Array[ShaderMaterial]:
	var n := holen(); var o: Array[ShaderMaterial] = []
	if mit_grund: var g := Polygon2D.new(); g.polygon = PackedVector2Array([Vector2(-1536, -2048), Vector2(1536, -2048), Vector2(1536, 2048), Vector2(-1536, 2048)]); g.uv = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]); g.texture = _weiss(); g.material = grund_material(); eltern.add_child(g)
	for q: Array in [["flaechen", null, .72 if mit_grund else 1.0], ["haeuser", null, 1.0], ["strassen", strassen_material(1.6, Color("#1d2420"), mindest), 1.0], ["strassen", strassen_material(0.0, Color(0, 0, 0, 0), mindest), 1.0]]:
		var m := MeshInstance2D.new(); m.mesh = n[q[0]]; m.modulate.a = q[2]; m.name = q[0]; if q[1]: m.material = q[1]; o.append(q[1])
		eltern.add_child(m)
	return o
static var _w: ImageTexture
static func _weiss() -> Texture2D:
	if _w == null: var i := Image.create(1, 1, false, Image.FORMAT_RGBA8); i.fill(Color.WHITE); _w = ImageTexture.create_from_image(i)
	return _w
