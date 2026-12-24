extends Node3D
## Kleine flache Buehne fuer die Kamera-Pruefung: Slalom, Kreisel, enge Kurve, Bordstein, enge Gasse, Huegel, Mauer, Pfosten.
## Jede Strecke liegt an ihrem eigenen Platz (x = Nummer * 200). Mit optik = true gibt es Strasse, Hauswaende und Rasen zum Anschauen.
## Steht hinter Game.world, damit die Kamera hier dieselben Fragen stellen kann wie in der Stadt (sys.ground.ground_y).
const ABSTAND := 200.0
const NAMEN := ["slalom", "kreisel", "kurve", "bordstein", "wheelie", "stoppie", "gasse", "landstrasse", "volllenken", "rueckwaerts", "huegel", "stand", "sturz", "mauer", "pfosten"]
## Kreisel: Mitte und Radius der Fahrspur
const KREIS := Vector2(200.0, -30.0)
const KREIS_R := 9.0
var sys := {}
var optik := false

class Boden extends Node:
	func ground_y(x: float, z: float, _y := 0.0) -> float:
		if absf(x - 2000.0) < 12.0 and z < -10.0: return .05 + 1.6 * (1.0 - cos((z + 10.0) / 46.0 * TAU))
		if absf(x - 600.0) < 8.0 and (z < -30.0 and z > -50.0 or z < -64.0 and z > -80.0): return .08
		return 0.0

static func ort(n: String) -> float: return NAMEN.find(n) * ABSTAND

func baue(mit_optik := false) -> void:
	optik = mit_optik; var bo := Boden.new(); add_child(bo); sys = {ground = bo}
	_kasten(Vector3(4600, 2, 1600), Vector3(1400, -1, 0), 1, Color(.20, .27, .12))
	var x := ort("bordstein"); _kasten(Vector3(12, .08, 20), Vector3(x, .04, -40), 1, Color(.52, .51, .49)); _kasten(Vector3(12, .08, 16), Vector3(x, .04, -72), 1, Color(.52, .51, .49))
	x = ort("gasse"); var h := 6.0; var w := 1.7
	for q: Array in [[-w - .5, 20.0, -30.0 - w - 1.0, 1], [w + .5, 20.0, -30.0 + w, 1]]:
		var l: float = q[1] - q[2]; _kasten(Vector3(1, h, l), Vector3(x + q[0], h * .5, (q[1] + q[2]) * .5), 2, Color(.78, .70, .56))
	_kasten(Vector3(20, h, 1), Vector3(x + 10 - w, h * .5, -30 - w - .5), 2, Color(.70, .62, .54)); _kasten(Vector3(20, h, 1), Vector3(x + 10 + w, h * .5, -30 + w + .5), 2, Color(.80, .76, .70))
	_kasten(Vector3(1, h, 40), Vector3(x + 20 + w + .5, h * .5, -30 + w - 20), 2, Color(.74, .72, .66)); _kasten(Vector3(1, h, 40), Vector3(x + 20 - w - .5, h * .5, -30 - w - 20), 2, Color(.66, .58, .50))
	x = ort("sturz"); _kasten(Vector3(10, 3, 1), Vector3(x, 1.5, -32), 2, Color(.6, .58, .55))
	x = ort("mauer"); _kasten(Vector3(12, 5, 1), Vector3(x, 2.5, 1.75), 2, Color(.72, .66, .58))
	x = ort("pfosten")
	for i in 9: _kasten(Vector3(.12, 3, .12), Vector3(x + (1.5 if i % 2 else -1.5), 1.5, -8.0 * i), 2, Color(.45, .47, .5))
	_huegel(ort("huegel"))
	if optik: _strassen()

func _kasten(g: Vector3, p: Vector3, ebene: int, farbe: Color) -> void:
	var b := StaticBody3D.new(); b.collision_layer = ebene; b.collision_mask = 0; b.set_meta("surface", "asphalt"); var c := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = g; c.shape = s; b.add_child(c); b.position = p; add_child(b)
	if optik: var m := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = g; m.mesh = q; m.material_override = _stoff(farbe, ebene == 2); b.add_child(m)

## Putz mit Fugen, damit man die eigene Bewegung sieht
var _sh := {}
func _stoff(f: Color, wand: bool, flach := false) -> ShaderMaterial:
	if _sh.has(flach): var fertig := ShaderMaterial.new(); fertig.shader = _sh[flach]; fertig.set_shader_parameter("farbe", f); fertig.set_shader_parameter("wand", 1.0 if wand else 0.0); return fertig
	var s := Shader.new(); _sh[flach] = s; s.code = """shader_type spatial;
uniform vec3 farbe : source_color; uniform float wand; varying vec3 w; varying vec3 n;
float h(vec2 p){ return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; n = NORMAL; }
void fragment(){
	vec2 p = abs(n.y) > .5 ? w.xz : (abs(n.x) > .5 ? w.zy : w.xy); vec3 c = farbe;
	if (wand > .5) { vec2 z = fract(p / vec2(2.6, 2.9)); float fe = step(.28, z.x) * step(z.x, .72) * step(.32, z.y) * step(z.y, .82); c = mix(c, vec3(.05, .07, .09), fe); c *= .92 + .08 * step(.03, fract(p.y / 2.9)); }
	else c *= .80 + .4 * h(floor(p * 3.0)) * .5 + .2 * h(floor(p * 17.0));
	ALBEDO = c; ROUGHNESS = .9; }"""
	if flach: s.code = s.code.replace("shader_type spatial;", "shader_type spatial; render_mode cull_disabled;")
	var m := ShaderMaterial.new(); m.shader = s; m.set_shader_parameter("farbe", f); m.set_shader_parameter("wand", 1.0 if wand else 0.0); return m

func _huegel(x: float) -> void:
	var f := PackedVector3Array(); var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var bo: Node = sys.ground
	for i in range(0, 250):
		var a := -10.0 - i; var b := a - 1.0; var ya: float = bo.ground_y(x, a - .001); var yb: float = bo.ground_y(x, b)
		for p: Vector3 in [Vector3(x - 10, ya, a), Vector3(x - 10, yb, b), Vector3(x + 10, yb, b), Vector3(x - 10, ya, a), Vector3(x + 10, yb, b), Vector3(x + 10, ya, a)]: f.append(p); st.add_vertex(p)
	var c := CollisionShape3D.new(); var s := ConcavePolygonShape3D.new(); s.set_faces(f); s.backface_collision = true; c.shape = s; var k := StaticBody3D.new(); k.collision_layer = 1; k.collision_mask = 0; k.set_meta("surface", "asphalt"); k.add_child(c); add_child(k)

## Strasse als flaches Band entlang eines Wegs, mit Mittellinie
func _band(weg: PackedVector2Array, breit: float, mitte := true) -> void:
	for s: Array in [[breit * .5, 0.0, .012, Color(.105, .108, .115)], [.16, -breit * .5 + .1, .02, Color(.75, .75, .72)], [.16, breit * .5 - .1, .02, Color(.75, .75, .72)]] + ([[.07, 0.0, .021, Color(.85, .85, .82)]] if mitte else []):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var strich: bool = s[0] == .07; var l := 0.0
		for i in weg.size() - 1:
			l += weg[i].distance_to(weg[i + 1]); if strich and fmod(l, 6.0) > 3.0: continue
			var d0 := (weg[mini(i + 1, weg.size() - 1)] - weg[maxi(i - 1, 0)]).normalized(); var d1 := (weg[mini(i + 2, weg.size() - 1)] - weg[i]).normalized(); var n0 := Vector2(-d0.y, d0.x); var n1 := Vector2(-d1.y, d1.x)
			var q := []; for e: Array in [[weg[i], n0], [weg[i + 1], n1]]: for r: float in [-1.0, 1.0]: var p: Vector2 = e[0] + e[1] * (float(s[1]) + r * float(s[0])); q.append(Vector3(p.x, float(s[2]), p.y))
			for k: int in [0, 2, 3, 0, 3, 1]: st.set_normal(Vector3.UP); st.add_vertex(q[k])
		var m := MeshInstance3D.new(); m.mesh = st.commit(); var mt := _stoff(s[3], false, true); m.material_override = mt; add_child(m)

static func weg(n: String) -> PackedVector2Array:
	var p := PackedVector2Array(); var x := ort(n)
	match n:
		"slalom": for i in 200: p.append(Vector2(x + 1.7 * sin(maxf(i - 8, 0) / 26.0 * TAU) * smoothstep(8.0, 20.0, i), 10.0 - i))
		"kreisel":
			for i in 13: p.append(Vector2(x + 2.4, 24.0 - i * 3.0))
			for i in range(1, 6): p.append(Vector2(x + 2.4, -15.0).bezier_interpolate(Vector2(x + 2.4, -19.5), KREIS + KREIS_R * Vector2(sin(.7), cos(.7)) - Vector2(cos(.7), -sin(.7)) * 3.0, KREIS + KREIS_R * Vector2(sin(.7), cos(.7)), i / 5.0))
			for i in range(45, 440, 5): p.append(KREIS + KREIS_R * Vector2(sin(deg_to_rad(i)), cos(deg_to_rad(i))))
			var e := p[p.size() - 1]; for i in range(1, 6): p.append(e.bezier_interpolate(e + Vector2(cos(deg_to_rad(435)), -sin(deg_to_rad(435))) * 3.0, e + Vector2(4.0, -5.0), e + Vector2(8.0, -5.2), i / 5.0))
			for i in range(1, 25): p.append(e + Vector2(8.0 + i * 1.5, -5.2))
		"kurve", "gasse":
			var r := 6.0 if n == "kurve" else 2.6; var z := -30.0; var l := 26.0 if n == "kurve" else 20.0
			for i in range(24, int(z + r), -1): p.append(Vector2(x, i))
			for i in range(0, 91, 9): p.append(Vector2(x + r - r * cos(deg_to_rad(i)), z + r - r * sin(deg_to_rad(i))))
			for i in range(1, int(l - 2 * r)): p.append(Vector2(x + r + i, z))
			for i in range(0, 91, 9): p.append(Vector2(x + l - r + r * sin(deg_to_rad(i)), z - r + r * cos(deg_to_rad(i))))
			for i in 50: p.append(Vector2(x + l, z - r - 1 - i))
		"bordstein": for i in 120: p.append(Vector2(x, 6.0 - i))
		"landstrasse": for i in 400: p.append(Vector2(x + 14.0 * (1.0 - cos(maxf(i - 30, 0) / 150.0 * TAU)), 10.0 - i))
		"pfosten": for i in 100: p.append(Vector2(x + .25 * sin(i / 16.0 * TAU), 12.0 - i))
		_: for i in 340: p.append(Vector2(x, 20.0 - i))
	return p

func _strassen() -> void:
	for n: String in ["slalom", "kurve", "wheelie", "stoppie", "landstrasse", "pfosten", "stand", "bordstein"]: _band(weg(n) if n in ["kurve", "landstrasse"] else PackedVector2Array(_reihe(Vector2(ort(n), 40), Vector2(ort(n), -300))), 6.5)
	_band(weg("gasse"), 3.2, false); var k := PackedVector2Array(); for i in 73: k.append(KREIS + KREIS_R * Vector2(sin(deg_to_rad(i * 5)), cos(deg_to_rad(i * 5))))
	_band(k, 6.0, false); _band(PackedVector2Array(_reihe(Vector2(KREIS.x, 40), Vector2(KREIS.x, KREIS.y + KREIS_R + 2.0))), 7.0); _band(PackedVector2Array(_reihe(Vector2(KREIS.x + KREIS_R + 2.0, KREIS.y), Vector2(KREIS.x + 60, KREIS.y))), 7.0)
	var m := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 5.2; c.bottom_radius = 5.6; c.height = .5; m.mesh = c; m.position = Vector3(KREIS.x, .25, KREIS.y); m.material_override = _stoff(Color(.25, .38, .14), false); add_child(m)
	# Haeuser am Rand, damit man sieht, wie sich das Bild dreht
	for q: Array in [[KREIS + Vector2(22, -22), 9.0], [KREIS + Vector2(-20, -18), 8.0], [KREIS + Vector2(-24, 8), 7.0], [KREIS + Vector2(24, 20), 8.0], [Vector2(400 - 9, -10), 7.0], [Vector2(400 + 11, -44), 8.0], [Vector2(400 - 8, -46), 8.0], [Vector2(400 + 12, -14), 8.0], [Vector2(400 + 38, -40), 7.0], [Vector2(400 + 14, -70), 8.0], [Vector2(800 - 11, -20), 8.0], [Vector2(800 + 11, -40), 8.0], [Vector2(800 - 11, -62), 8.0], [Vector2(800 + 11, -84), 8.0], [Vector2(1000 - 11, -40), 8.0], [Vector2(1000 + 11, -70), 8.0]]:
		_kasten(Vector3(q[1], 7, q[1]), Vector3(q[0].x, 3.5, q[0].y), 2, Color.from_hsv(fmod(q[0].x * .013 + q[0].y * .031, .12) + .03, .25, .72))
func _reihe(a: Vector2, b: Vector2) -> Array:
	var l := []; var k := maxi(2, int(a.distance_to(b)))
	for i in k + 1: l.append(a.lerp(b, float(i) / k))
	return l
