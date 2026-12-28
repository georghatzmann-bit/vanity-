extends Node3D
## DIE AMPEL AM STRASSENRAND: ein Gestell mit zwei Reihen Lampen, links für die linke Spur, rechts für die rechte. Oben zwei kleine weiße (Vorstart, Start), dann dreimal Gelb, Grün und Rot.
##   stelle(ort)       aufbauen, ein paar Meter hinter der Startlinie am rechten Rand, dazu die Kreidelinien
##   zeige(l)          l = {vor = [links, rechts], steht = [..], gelb = 0..3, gruen = bool, rot = [..]}; baut nichts um, solange sich nichts ändert
const Strecken := preload("res://scripts/rennen/strecken.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Pylon := preload("res://scripts/jobs/pylon.gd")
const REIHEN := [["vor", 2.62, .045, Color(1, .95, .8)], ["steht", 2.48, .045, Color(1, .95, .8)], ["gelb0", 2.27, .085, Color(1, .55, .05)], ["gelb1", 2.05, .085, Color(1, .55, .05)], ["gelb2", 1.83, .085, Color(1, .55, .05)], ["gruen", 1.61, .085, Color(.08, 1, .3)], ["rot", 1.39, .085, Color(1, .06, .03)]]
const WEG := 7.0                             ## m hinter der Startlinie
var _m := {}; var _alt := {}; var _licht: OmniLight3D
func stelle(ort: String, lang: int) -> void:
	_kreide(ort, 0.0); _kreide(ort, float(lang)); if DisplayServer.get_name() == "headless": return
	var b: RefCounted = load("res://scripts/jobs/marker_formen.gd").new(); b.st.begin(Mesh.PRIMITIVE_TRIANGLES); var dkl := Color("#1f2226"); var alu := Color("#c3c7cb"); var g := Node3D.new(); g.name = "Gestell"; add_child(g)
	for k in 3: var w := TAU * k / 3.0 + .5; b.rohr(PackedVector3Array([Vector3(cos(w) * .46, .02, sin(w) * .46), Vector3(cos(w) * .05, .66, sin(w) * .05)]), .017, alu, .9)
	b.dreh([[.024, .5], [.024, 1.24]], alu, .9, 14); b.kiste(Vector3(0, 2.0, 0), Vector3(.52, 1.52, .16), dkl, .03, .35); b.kiste(Vector3(0, 2.0, -.085), Vector3(.62, 1.62, .02), dkl.lightened(.05), .01, .25)
	for r: Array in REIHEN:
		for sp in 2:
			var x := -.13 + sp * .26; var rad: float = r[2]; var o: Transform3D = b.x; b.x = Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(x, r[1], .08)); b.dreh([[rad + .008, .0], [rad + .012, .07], [rad + .006, .07], [rad, .0]], dkl, .3, 20); b.x = o
			var l := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = rad; s.height = rad * .7; s.radial_segments = 20; s.rings = 6; l.mesh = s; l.rotation.x = PI * .5; l.position = Vector3(x, r[1], .083)
			var mt := StandardMaterial3D.new(); mt.albedo_color = (r[3] as Color).darkened(.78); mt.roughness = .2; mt.emission_enabled = true; mt.emission = r[3]; mt.emission_energy_multiplier = 0.0; l.material_override = mt; l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.add_child(l); _m["%s_%d" % [r[0], sp]] = mt
	var k := MeshInstance3D.new(); k.mesh = b.st.commit(); k.material_override = load("res://scripts/jobs/fracht.gd").material(); g.add_child(k)
	_licht = OmniLight3D.new(); _licht.position = Vector3(0, 1.9, .6); _licht.omni_range = 7.0; _licht.light_energy = 0.0; _licht.visible = false; g.add_child(_licht)
	var d := Strecken.ri(ort, WEG); var q := Strecken.punkt(ort, WEG, Strecken.rand_breite(ort, WEG) + .55); g.global_position = Vector3(q.x, Strecke.hoehe(q), q.y); g.rotation.y = atan2(-d.x, -d.y) - .30          # die Vorderseite schaut zu den Fahrern, leicht zur Straße gedreht
func _kreide(ort: String, s: float) -> void: var w := Strecken.rand_breite(ort, s) - .25; Pylon.linie(self, Strecken.punkt(ort, s, -w), Strecken.punkt(ort, s, w), .22)
func zeige(l: Dictionary) -> void:
	if l == _alt or _m.is_empty(): return
	_alt = l.duplicate(true)
	for sp in 2:
		_an("vor", sp, l.vor[sp], 4.0); _an("steht", sp, l.steht[sp], 4.0); _an("rot", sp, l.rot[sp], 7.0); _an("gruen", sp, l.gruen and not l.rot[sp], 7.0)
		for k in 3: _an("gelb%d" % k, sp, not l.gruen and int(l.gelb) == k + 1, 6.0)
	var rot: bool = l.rot[0] or l.rot[1]; _licht.visible = l.gruen or rot or int(l.gelb) > 0; _licht.light_energy = 1.7 if _licht.visible else 0.0; _licht.light_color = Color(1, .1, .05) if rot else (Color(.1, 1, .35) if l.gruen else Color(1, .5, .05))
func _an(n: String, sp: int, an: bool, w: float) -> void: (_m["%s_%d" % [n, sp]] as StandardMaterial3D).emission_energy_multiplier = w if an else 0.0
