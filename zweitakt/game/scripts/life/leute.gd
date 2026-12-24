extends RefCounted
## Netze, Farben und Bewegungen der Fussgaenger (assets/models/leute, gebaut von blender/passanten.py). Auch fuer Kunden, Zuschauer usw.
##   da() · namen() · person(name) -> {m0, m1 (Netze), clips, hoehe, frau} · bringe(name, eltern) -> Figur (Node3D)
##   Figur: clip("gehen", uebergang) · weiter(dt, tempo) · stoff(Color)
const ORT := "res://assets/models/leute/"
static var _js := {}                           ## Name -> Angaben (Menschen und Tiere)
static var _menschen: Array = []
static var _bis: Array = []
static var _fertig := {}

static func _lies() -> void:
	if not _js.is_empty(): return
	for q: String in ["leute", "tiere"]:
		if not FileAccess.file_exists(ORT + q + ".json") or not FileAccess.file_exists(ORT + q + ".bin"): continue
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ORT + q + ".json")).leute; _bis.append(FileAccess.get_file_as_bytes(ORT + q + ".bin"))
		for n: String in j: j[n].b = _bis.size() - 1; _js[n] = j[n]
		if q == "leute": _menschen = j.keys()
static func da() -> bool: _lies(); return not _menschen.is_empty()
static func hat(n: String) -> bool: _lies(); return _js.has(n)
static func namen() -> Array: _lies(); return _menschen
static func tiere() -> Array: _lies(); return _js.keys().filter(func(n: String) -> bool: return not n in _menschen)
static func person(n: String) -> Dictionary:
	if _fertig.has(n): return _fertig[n]
	_lies()
	if not _js.has(n): return {}
	var d: Dictionary = _js[n]; var _bi: PackedByteArray = _bis[int(d.b)]; var o := {hoehe = float(d.hoehe), frau = bool(d.frau), clips = d.clips}
	var kb: Array = d.bild; var im := Image.create_from_data(int(kb[2]), int(kb[3]), false, Image.FORMAT_RGBAH, _bi.slice(int(kb[0]), int(kb[0]) + int(kb[1]) * 2)); var kt := ImageTexture.create_from_image(im); var tx: Texture2D = load(ORT + n + ".png"); var mat: Array = []
	for s: String in ["leute", "leute_haar"]: var m := ShaderMaterial.new(); m.shader = load("res://shaders/" + s + ".gdshader"); m.set_shader_parameter("knochen", kt); m.set_shader_parameter("farbe", tx); mat.append(m)
	for k in 2:
		var s: Dictionary = d.stufen[k]; var p := _bi.slice(int(s.p[0]), int(s.p[0]) + int(s.p[1]) * 4).to_float32_array(); var q := _bi.slice(int(s.n[0]), int(s.n[0]) + int(s.n[1]) * 4).to_float32_array(); var u := _bi.slice(int(s.uv[0]), int(s.uv[0]) + int(s.uv[1]) * 4).to_float32_array(); var z := p.size() / 3; var pv := PackedVector3Array(); var nv := PackedVector3Array(); var uv := PackedVector2Array(); pv.resize(z); nv.resize(z); uv.resize(z)
		for i in z: pv[i] = Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]); nv[i] = Vector3(q[i * 3], q[i * 3 + 1], q[i * 3 + 2]); uv[i] = Vector2(u[i * 2], u[i * 2 + 1])
		var am := ArrayMesh.new(); var c0 := _bi.slice(int(s.kn[0]), int(s.kn[0]) + int(s.kn[1])); var c1 := _bi.slice(int(s.gw[0]), int(s.gw[0]) + int(s.gw[1]))
		for j in 2:
			var ix := _bi.slice(int(s["i%d" % j][0]), int(s["i%d" % j][0]) + int(s["i%d" % j][1]) * 4).to_int32_array()
			if ix.is_empty(): continue
			var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = pv; a[Mesh.ARRAY_NORMAL] = nv; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_CUSTOM0] = c0; a[Mesh.ARRAY_CUSTOM1] = c1; a[Mesh.ARRAY_INDEX] = ix
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)); am.surface_set_material(am.get_surface_count() - 1, mat[j])
		am.custom_aabb = AABB(Vector3(-1.1, -.4, -1.1), Vector3(2.2, 2.9, 2.2)); o["m%d" % k] = am
	_fertig[n] = o; return o
static func bringe(n: String, eltern: Node, nah := 26.0, fern := 190.0) -> Figur:
	var p := person(n)
	if p.is_empty(): return null
	var f := Figur.new(); f.art = n; f.p = p; eltern.add_child(f); f.bauen(nah, fern); return f

class Figur extends Node3D:
	var art := ""; var p := {}; var c := ""; var t := 0.0; var alt_z := 0.0; var misch := 0.0; var dauer := .25; var zufall := .5; var g0: MeshInstance3D; var g1: MeshInstance3D; var fertig := false      ## fertig = einmaliger Ablauf zu Ende
	var _alt := Vector4(-1, 0, 0, 0)
	func bauen(nah: float, fern: float) -> void:
		c = "stehen" if p.clips.has("stehen") else p.clips.keys()[-1]
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; zufall = randf(); t = randf()
		g0 = MeshInstance3D.new(); g0.mesh = p.m0; g0.visibility_range_end = nah; add_child(g0); g1 = MeshInstance3D.new(); g1.mesh = p.m1; g1.visibility_range_begin = nah; g1.visibility_range_end = fern; add_child(g1)
		for g: MeshInstance3D in [g0, g1]: g.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	func clip(n: String, ueber := .25) -> void:
		if n == c and not fertig: return
		alt_z = zeile(); misch = 1.0; dauer = maxf(ueber, .01); c = n; fertig = false; t = 0.0 if not p.clips[n].rund else randf() if n != "gehen" else 0.0
	func zeile() -> float: var k: Dictionary = p.clips[c]; return float(k.z) + clampf(t, 0.0, .9999) * float(k.n)
	## tempo in m/s fuer gehen/rennen; sonst laeuft die Bewegung mit fester Dauer (30 Bilder je Sekunde mal schnell)
	func weiter(dt: float, tempo := 0.0, schnell := 1.0) -> void:
		var k: Dictionary = p.clips[c]; var r: float = tempo / maxf(float(k.weg), .2) if c in ["gehen", "rennen"] else 30.0 / float(k.n) * (.55 if c in ["stehen", "handy"] else (.72 if c == "reden" else schnell)); t += dt * r
		if k.rund: t = fposmod(t, 1.0)
		elif t >= 1.0: t = 1.0; fertig = true
		misch = maxf(0.0, misch - dt / dauer); var x := Vector4(zeile(), alt_z, misch * misch * (3.0 - 2.0 * misch), zufall)
		if x != _alt: _alt = x; g0.set_instance_shader_parameter("gang", x); g1.set_instance_shader_parameter("gang", x)
	func stoff(f: Color) -> void: var v := Vector3(f.r, f.g, f.b); g0.set_instance_shader_parameter("stoff", v); g1.set_instance_shader_parameter("stoff", v)
