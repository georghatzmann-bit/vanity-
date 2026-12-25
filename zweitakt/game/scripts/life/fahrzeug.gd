extends Node3D
## Ein sichtbares Fahrzeug: Karosserie in drei Stufen, drehende und lenkende Raeder, Fahrer, Leuchten. Keine Physik.
##   setup("kombi", farbe, kennzeichen, zufall, mit_fahrer) · bits = Lichtbits (Katalog.LICHT | ...) · rollen(meter, lenkwinkel) · scheinwerfer(an)
const Kat := preload("res://scripts/life/auto_katalog.gd")
const NAH := 34.0
const MITTEL := 120.0
const FERN := 700.0
var art := ""
var info := {}
var bits := 0: set = _setze_bits
var daten := Vector4(3, 0, 0, .3)
var koerper: Node3D                      ## neigt sich beim Bremsen und in Kurven (Raeder nicht)
var raeder: Array[MeshInstance3D] = []
var _teile: Array[GeometryInstance3D] = []
var _lenk: Array[bool] = []
var _dreh := 0.0
var _spots: Array[SpotLight3D] = []
var _r := PackedFloat32Array()
var _links: Array[bool] = []

## nur_nah = ohne Fernstufen (die zeichnet verkehr.gd gesammelt), Raeder und Karosserie immer sichtbar
func setup(name_: String, farbe := 3, kz := 0, zufall := 0.3, mit_fahrer := true, nur_nah := false) -> bool:
	var m := Kat.modell(name_)
	if m.is_empty(): return false
	art = name_; info = m.info; daten = Vector4(farbe, kz, bits, zufall); koerper = Node3D.new(); koerper.name = "koerper"; add_child(koerper)
	var bis := 0.0 if nur_nah else NAH
	_mesh(m.get("k0"), koerper, 0.0, bis, true)
	if not nur_nah: _mesh(m.get("k1"), koerper, NAH, MITTEL, true); _mesh(m.get("k2"), koerper, MITTEL, FERN, false)
	if mit_fahrer and m.has("fahrer"): _mesh(m.fahrer, koerper, 0.0, bis, false)
	var ax: Array = info.achsen
	for i in ax.size():
		var hi: bool = i > 0 and m.has("rad_h"); var r: float = info.rad[1 if hi else 0]; var br: float = info.breit[1 if hi else 0]
		for s: float in [1.0, -1.0]:
			var sp := float(info.spur[i]); var xs := [sp]
			if float(i) in (info.zwilling as Array): xs.append(sp - br * 1.1)
			for x: float in xs:
				var q := _mesh(m.rad_h if hi else m.rad, self, 0.0, bis, true); q.position = Vector3(s * x, r, ax[i]); raeder.append(q); _lenk.append(i == 0 and ax.size() < 3 and name_ != "auflieger"); _r.append(r); _links.append(s < 0.0)
	rollen(0.0, 0.0); _setze_bits(bits); return true

func _mesh(m: Mesh, p: Node3D, von: float, bis: float, schatten: bool) -> MeshInstance3D:
	if m == null: return null
	var q := MeshInstance3D.new(); q.mesh = m; q.visibility_range_begin = von; q.visibility_range_end = bis; q.visibility_range_begin_margin = 0.0; q.visibility_range_end_margin = 0.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schatten else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; p.add_child(q); _teile.append(q); return q

func _setze_bits(b: int) -> void:
	bits = b
	if daten.z == float(b) and _teile and _teile[0].get_instance_shader_parameter("daten") != null: return
	daten.z = b
	for t in _teile: if t: t.set_instance_shader_parameter("daten", daten)
func umfaerben(farbe: int, kz: int, zufall: float) -> void:
	daten.x = farbe; daten.y = kz; daten.w = zufall
	for t in _teile: if t: t.set_instance_shader_parameter("daten", daten)

## Nach einem Sprung an eine andere Stelle: Bild und Kantenglaettung sollen den Weg dorthin nicht als Bewegung verwischen
func versetzt() -> void:
	for t in _teile: if t: RenderingServer.instance_teleport(t.get_instance())

## Raeder: gefahrene Meter dazu, Lenkwinkel in rad (+ = rechts)
func rollen(meter: float, lenk: float) -> void:
	_dreh += meter
	for i in raeder.size():
		var b := Basis(Vector3.UP, -lenk if _lenk[i] else 0.0) * Basis(Vector3.RIGHT, -fmod(_dreh / _r[i], TAU))
		raeder[i].basis = b * Basis(Vector3.UP, PI) if _links[i] else b

func scheinwerfer(an: bool, kraft := 1.0) -> void:
	if an and _spots.is_empty() and info.get("licht", {}).has("schein"):
		var p: Array = info.licht.schein
		var l := SpotLight3D.new(); l.position = Vector3(0, p[1], p[2] - .15); l.rotation_degrees = Vector3(-3.2, 0, 0); l.spot_range = 46.0; l.spot_angle = 36.0; l.spot_angle_attenuation = 1.6; l.spot_attenuation = 1.25; l.light_color = Color(1.0, .93, .80); l.light_specular = .4; l.shadow_enabled = false; l.distance_fade_enabled = true; l.distance_fade_begin = 90.0; l.distance_fade_length = 40.0; koerper.add_child(l); _spots.append(l)
	for l in _spots: l.visible = an; l.light_energy = 9.0 * kraft
