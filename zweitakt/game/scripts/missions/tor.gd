extends Node3D
## LICHTTOR fuer Rennen: zwei Lichtpfosten am Fahrbahnrand, Bogen darueber, Linie auf der Strasse, laufende Winkel in Fahrtrichtung.
##   var t := Tor.make(tor, farbe); add_child(t)     tor = Eintrag aus kurse.gd {pos, dir, halb, art}
##   t.kraft = 1 (dran) | .3 (kommt danach) · t.durchfahren() blitzt gruen auf und loescht sich
const Strecke := preload("res://scripts/jobs/strecke.gd")
const SHADER := preload("res://scripts/missions/tor.gdshader")
const HOCH := 3.7
var tor := {}
var farbe := Color("#ffb020")
var kraft := 1.0
var _m: ShaderMaterial; var _k := 0.0; var _blitz := -1.0

static func make(t: Dictionary, f: Color) -> Node3D:
	var n: Node3D = (load("res://scripts/missions/tor.gd") as GDScript).new(); n.tor = t; n.farbe = f; return n

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var p: Vector2 = tor.pos; var d: Vector2 = tor.dir; var h: float = tor.halb; var y := Strecke.hoehe(p); global_transform = Transform3D(Basis(), Vector3(p.x, y, p.y))
	var q := Vector2(-d.y, d.x); var ziel: bool = tor.get("art", "tor") == "ziel"; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boden := func(w: Vector2) -> Vector3: return Vector3(w.x, Strecke.hoehe(p + w) - y, w.y)
	var e := [boden.call(-q * h), boden.call(q * h)]; var vor := Vector3(d.x, 0, d.y); var seit := Vector3(q.x, 0, q.y)
	for s: Vector3 in e:                                                                             # Pfosten: zwei gekreuzte Lichtblaetter
		for r: Vector3 in [vor, seit, (vor + seit).normalized(), (vor - seit).normalized()]: _band(st, [s - Vector3.UP * .1, s + Vector3.UP * HOCH], [r * .17, r * .17], 0, 0.0, 1.0)
	var bogen := []; var quer := []; var N := 28; var dick := .30 if ziel else .055
	for i in N + 1:
		var x := float(i) / N; var b: Vector3 = (e[0] as Vector3).lerp(e[1], x) + Vector3.UP * (HOCH - .12 + sin(x * PI) * h * .14); bogen.append(b); quer.append(Vector3.UP * dick)
	_band(st, bogen, quer, 1, 0.0, 1.0)
	if not ziel: _band(st, bogen, quer.map(func(_v: Vector3) -> Vector3: return vor * dick), 1, 0.0, 1.0)
	var linie := []; var ql := []; var L := maxi(4, int(h * 2.0))
	for i in L + 1: linie.append((boden.call(q * lerpf(-h, h, float(i) / L)) as Vector3) + Vector3.UP * .045); ql.append(vor * (.5 if ziel else .16))
	_band(st, linie, ql, 2, 0.0, 1.0)
	if not ziel:
		for k in 3:                                                                                  # Winkel liegen auf der Fahrbahn vor dem Tor
			for s: float in [-1.0, 1.0]:
				var a: Vector2 = d * (-3.4 + k * 1.25); var w1: Vector3 = (boden.call(a + q * s * .75 - d * .5) as Vector3) + Vector3.UP * .04; var w2: Vector3 = (boden.call(a + d * .1) as Vector3) + Vector3.UP * .04
				_band(st, [w1, w2], [vor * .16, vor * .16], 3, k / 3.0, (k + .8) / 3.0)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); _m = ShaderMaterial.new(); _m.shader = SHADER; _m.set_shader_parameter("farbe", farbe); _m.set_shader_parameter("ziel", 1.0 if ziel else 0.0); _m.set_shader_parameter("kraft", 0.0)
	mi.material_override = _m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(mi)

func _band(st: SurfaceTool, p: Array, q: Array, art: int, v0: float, v1: float) -> void:
	for i in p.size() - 1:
		var a := float(i) / (p.size() - 1); var b := float(i + 1) / (p.size() - 1)
		var e := [[p[i] - q[i], 0.0, a], [p[i] + q[i], 1.0, a], [p[i + 1] + q[i + 1], 1.0, b], [p[i] - q[i], 0.0, a], [p[i + 1] + q[i + 1], 1.0, b], [p[i + 1] - q[i + 1], 0.0, b]]
		for x: Array in e: st.set_uv(Vector2(x[1], lerpf(v0, v1, x[2]))); st.set_uv2(Vector2(art, 0)); st.set_normal(Vector3.UP); st.add_vertex(x[0])

func durchfahren() -> void: if _blitz < 0.0: _blitz = 0.0
func _process(dt: float) -> void:
	_k = lerpf(_k, kraft, 1.0 - exp(-dt * 6.0)); _m.set_shader_parameter("kraft", _k)
	if _blitz >= 0.0:
		_blitz += dt * 2.4; _m.set_shader_parameter("durch", clampf(_blitz, 0.0, 1.0)); if _blitz >= 1.0: queue_free()
