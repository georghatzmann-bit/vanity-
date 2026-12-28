extends RefCounted
## Fahrzeugmodelle laden (einmal) und mit den Fahrzeug-Shadern versehen.
##   modell("kombi") -> {info, k0, k1, k2, rad, rad_h, fahrer}      Meshes fuer einzelne Wagen
##   viele("kombi")  -> dasselbe, aber mit Shadern fuer MultiMesh (Daten in INSTANCE_CUSTOM)
##   daten(farbe, kennzeichen, lichtbits, zufall) -> Vector4
const ORT := "res://assets/models/autos/"
const PKW := ["klein", "kompakt", "kombi", "suv", "limo", "transporter", "oldie"]
const LICHT := 1
const BREMSE := 2
const BLINK_L := 4
const BLINK_R := 8
const RUECK := 16
const BLAU := 32
const ANZEIGE := 64
const BLITZ := 128
const MOTOR := 256
const FARBEN := 24
## Farbverteilung wie auf deutschen Strassen (Kraftfahrt-Bundesamt, Bestand: Grau/Silber rund 30 %, Schwarz 25 %, Weiss 23 %, Blau 11 %, Rot 6 %, alles andere selten). Index in LACK, siehe auto_basis.gdshaderinc
const FARBE_PKW := [0, 0, 0, 0, 0, 0, 0, 0, 0, 8, 8, 8, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 5, 5, 5, 7, 7, 7, 6, 6, 14, 9]
const FARBE_OLDIE := [16, 16, 17, 17, 12, 22, 23]
const FARBE_TRANSPORTER := [0, 0, 0, 0, 0, 0, 0, 3, 3, 2, 1, 5]
const FARBE_LKW := [0, 0, 19, 5, 21, 1, 11, 2]
const POLIZEI_SILBER := 18
static var _info := {}
static var _einzeln := {}
static var _viele := {}
static var _mat := {}

static func info(name: String) -> Dictionary:
	if _info.is_empty() and FileAccess.file_exists(ORT + "autos.json"): _info = JSON.parse_string(FileAccess.get_file_as_string(ORT + "autos.json"))
	return _info.get(name, {})
static func da(name: String) -> bool: return not info(name).is_empty() and ResourceLoader.exists(ORT + name + ".glb")
static func daten(farbe: int, kz: int, bits: int, zufall: float) -> Vector4: return Vector4(farbe, kz, bits, zufall)
static func farbe(name: String, z: int) -> int:
	var l: Array = FARBE_PKW
	match name:
		"oldie": l = FARBE_OLDIE
		"transporter": l = FARBE_TRANSPORTER
		"zugmaschine", "auflieger": l = FARBE_LKW
		"streife": return POLIZEI_SILBER
		"bus": return 19
		"traktor", "anhaenger": return 20
	return l[posmod(z, l.size())]

static func material(art: String, viele_: bool) -> ShaderMaterial:
	var k := art + ("_mm" if viele_ else "")
	if not _mat.has(k):
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/%s%s.gdshader" % ["auto_glas" if art == "auto_glas" else "auto_haut", "_mm" if viele_ else ""])
		if art != "auto_glas": m.set_shader_parameter("kennz", load(ORT + "kennzeichen.png")); m.set_shader_parameter("folie", load(ORT + "folie.png"))
		_mat[k] = m
	return _mat[k]

static func modell(name: String) -> Dictionary: return _laden(name, false)
## Grafikstufe: auf "niedrig" bleiben die Scheiben dunkel (dahinter sitzt nur die einfache Puppe)
static func guete(stufe: String) -> void: for v in [false, true]: material("auto_glas", v).set_shader_parameter("klar", 0.0 if stufe == "niedrig" else 1.0)
static func viele(name: String) -> Dictionary: return _laden(name, true)
static func _laden(name: String, mm: bool) -> Dictionary:
	var c := _viele if mm else _einzeln
	if c.has(name): return c[name]
	if not da(name): return {}
	var w: Node = (load(ORT + name + ".glb") as PackedScene).instantiate(); var o := {info = info(name)}
	for p: Array in [["koerper_0", "k0"], ["koerper_1", "k1"], ["koerper_2", "k2"], ["rad_0", "rad"], ["rad_h", "rad_h"], ["fahrer", "fahrer"]]:
		var n := w.find_child(p[0], true, false) as MeshInstance3D
		if n == null: continue
		var m := n.mesh.duplicate() as ArrayMesh
		for i in m.get_surface_count():
			var alt := n.mesh.surface_get_material(i); m.surface_set_material(i, material("auto_glas" if alt and alt.resource_name == "auto_glas" else "auto", mm))
		o[p[1]] = m
	w.free(); c[name] = o; return o
