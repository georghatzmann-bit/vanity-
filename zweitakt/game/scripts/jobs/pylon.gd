extends RefCounted
## Echte Dinge am Ort statt Leuchtzeichen: rot-weisse Verkehrskegel und Kreidelinien.
##   Pylon.stell(eltern, [Vector2, ...])                    Kegel auf den Boden stellen (Weltkoordinaten)
##   Pylon.linie(eltern, von, nach, breite)                 Kreidelinie auf der Fahrbahn
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Formen := preload("res://scripts/jobs/marker_formen.gd")
const Fracht := preload("res://scripts/jobs/fracht.gd")
static var _netz: ArrayMesh
static var _kreide: StandardMaterial3D

static func netz() -> ArrayMesh:
	if _netz: return _netz
	var b := Formen.new(); b.st.begin(Mesh.PRIMITIVE_TRIANGLES); var rot := Color("#d8431f"); var weiss := Color("#dedbd2")
	b.kiste(Vector3(0, .016, 0), Vector3(.29, .032, .29), Color("#2b2a29"), .012, .15)
	var r := func(y: float) -> float: return lerpf(.105, .022, (y - .03) / .47)
	for q: Array in [[.03, .17, rot], [.17, .27, weiss], [.27, .35, rot], [.35, .42, weiss], [.42, .50, rot]]: b.dreh([[r.call(q[0]), q[0]], [r.call(q[1]), q[1]]], q[2], .28, 20)
	b.dreh([[.022, .50], [.0, .503]], rot, .28, 20); _netz = b.st.commit(); return _netz

static func stell(eltern: Node3D, orte: Array) -> void:
	for i in orte.size():
		var o: Vector2 = orte[i]; var m := MeshInstance3D.new(); m.mesh = netz(); m.material_override = Fracht.material(); m.visibility_range_end = 190.0; eltern.add_child(m)
		var y := Strecke.hoehe(o); var nx := Strecke.hoehe(o + Vector2(.2, 0)) - Strecke.hoehe(o - Vector2(.2, 0)); var nz := Strecke.hoehe(o + Vector2(0, .2)) - Strecke.hoehe(o - Vector2(0, .2))
		m.global_transform = Transform3D(Basis(Vector3(0, 0, 1), atan(nx / .4)) * Basis(Vector3(1, 0, 0), -atan(nz / .4)) * Basis(Vector3.UP, i * 1.9), Vector3(o.x, y + .005, o.y))

static func linie(eltern: Node3D, von: Vector2, nach: Vector2, breite := .10) -> void:
	if _kreide == null:
		_kreide = StandardMaterial3D.new(); _kreide.albedo_color = Color(.86, .85, .81); _kreide.vertex_color_use_as_albedo = true; _kreide.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; _kreide.roughness = 1.0; _kreide.metallic_specular = .1
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var n := maxi(4, int(von.distance_to(nach) / .22)); var q := (nach - von).normalized().orthogonal() * breite * .5; var o := eltern.global_position; var w := RandomNumberGenerator.new(); w.seed = hash(von)
	for i in n + 1:                                                                                  # von Hand gezogen: nicht ganz gerade, nicht ueberall gleich dick
		var p := von.lerp(nach, float(i) / n) + q.normalized() * w.randf_range(-.012, .012); var c := Color(1, 1, 1, w.randf_range(.34, .72))
		for s: float in [-1.0, 1.0]: var e := p + q * s * w.randf_range(.8, 1.15); st.set_color(c); st.set_normal(Vector3.UP); st.add_vertex(Vector3(e.x, Strecke.hoehe(e) + .022, e.y) - o)
	for i in n: var a := i * 2; for k: int in [a, a + 1, a + 2, a + 1, a + 3, a + 2]: st.add_index(k)
	var m := MeshInstance3D.new(); m.mesh = st.commit(); m.material_override = _kreide; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.visibility_range_end = 140.0; eltern.add_child(m); m.global_transform = Transform3D(Basis(), o)
