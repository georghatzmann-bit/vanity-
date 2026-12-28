extends Node3D
## DER KNALL: alles, was man von einem Boeller sieht (shop/boeller.gd ruft). Nichts geht kaputt, es bleibt nur Papier und ein dunkler Fleck.
##   Knall.hole(world) -> Knoten              haengt an Game.world, einmal je Welt
##   zeig(ort, stufe)                          1 Kracher, 2 Dicker Boeller, 3 der 50er: Blitz, Funken, Rauch, Staubring, Papier, Druckwelle (Bild verzieht sich, Gras legt sich flach), Fenster gehen an
##   wecke(ort, umkreis)                       in ein paar Haeusern geht nach und nach das Licht an und nach ein bis zwei Minuten wieder aus (Schaltung in shaders/bld_lib.gdshaderinc)
## Teilchen kommen aus fx.gd. "papier" ist eine eigene Sorte und wird hier angelegt, das kostet nur, wer Boeller hat.
const FARBE_P := [Color(.50, .055, .045), Color(.44, .05, .04), Color(.62, .55, .44), Color(.30, .25, .21)]
const WELLE := 42.0                                   ## m/s: so schnell laeuft die Welle durchs Gras
var _w: Node; var _druck: Array[Dictionary] = []; var _welle := {}; var _weck := {}; var _wt := 0.0; var _rn := RandomNumberGenerator.new(); var _glut: OmniLight3D; var _gl := 0.0
static func hole(w: Node) -> Node3D:
	var k: Node3D = w.get_node_or_null("Knall") if is_instance_valid(w) else null; if k or not is_instance_valid(w): return k
	k = (load("res://scripts/fx/knall.gd") as GDScript).new(); k.name = "Knall"; k._w = w; w.add_child(k); return k
func _ready() -> void:
	_rn.randomize(); physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _glut = OmniLight3D.new(); _glut.visible = false; _glut.shadow_enabled = false; _glut.light_color = Color(1.0, .60, .28); add_child(_glut); _papier_da(_fx())
func _fx() -> Node: var f: Variant = _w.sys.get("fx") if is_instance_valid(_w) and _w.get("sys") is Dictionary else null; return f if is_instance_valid(f) else null
func _papier_da(fx: Node) -> bool:
	if fx == null: return false
	if not fx._q.has("papier"): fx._art("papier", 150, fx._scherbe(), "fx_brocken", {bremse = 2.8, auftrieb = -5.5, prall = .05, form = 2, wind_an = .5, wirbel = .5}, {art = 1})
	return true
func _r(s: float) -> Vector3: return Vector3(_rn.randfn(0, s), _rn.randfn(0, s), _rn.randfn(0, s))

func zeig(o: Vector3, stufe: int) -> void:
	var fx := _fx(); if not _papier_da(fx): return
	var m: float = fx.menge; var by: float = fx.boden(o); var q := o + Vector3.UP * .08
	match stufe:
		1: _satz(fx, q, by, 4, 1.8, 14, 14, 1.0, m); fx.blitzlicht(q + Vector3.UP * .3, Color(1, .88, .68), 12.0, 12.0, .09); _blitz(q, 1.1, .05)
		2: _satz(fx, q, by, 11, 3.2, 46, 34, 1.7, m); fx.blitzlicht(q + Vector3.UP * .35, Color(1, .88, .68), 34.0, 26.0, .13); _blitz(q, 3.0, .07); _schale(q, 7.0, .16); _ring(fx, q, by, 14, 6.0, .30, m)
		_:
			fx.blitzlicht(q + Vector3.UP * .6, Color(1, .94, .82), 150.0, 85.0, .16); _glut.position = q + Vector3.UP * 1.1; _glut.omni_range = 26.0; _gl = 1.0
			_blitz(q + Vector3.UP * .25, 9.5, .10); _schale(q, 17.0, .26); fx.funken(q, Vector3.UP * .7, int(120 * m), 17.0)
			for i in int(7 * m) + 2: var d := _r(.6) + Vector3.UP * .5; fx.feuer(q + d * .35, d * 5.5, _rn.randf_range(.7, 1.3), _rn.randf_range(.16, .34))
			_satz(fx, q, by, 9, 4.6, 0, 90, 4.6, m)
			for i in int(30 * m):                                                     # die grosse Wolke: schiesst raus, bremst, steht lange und zieht ab
				# begrenzt: ohne die Grenze flog in mehr als jedem zweiten Knall ein einzelner Ballen bis 14 m weit weg und stand dort allein im Laternenlicht
				var d := (_r(.75).limit_length(1.2) + Vector3.UP * .62) as Vector3; var g := _rn.randf_range(.46, .66); fx.rauch(q + d * .5, d * 4.3 + Vector3.UP * 1.3, _rn.randf_range(1.5, 2.7), Color(g, g, g * .98, .50), _rn.randf_range(4.2, 9.5), 2.6, by)
			_ring(fx, q, by, 40, 15.0, .55, m); fx.staub(q, Vector3.UP * 4.5, "gravel", 7.0); _welle = {o = Vector2(o.x, o.z), t = 0.0}; wecke(o, 170.0)
func _satz(fx: Node, q: Vector3, by: float, rauch: int, tempo: float, fu: int, pa: int, gr: float, m: float) -> void:
	if fu > 0: fx.funken(q, Vector3.UP * .5, int(fu * m), 6.0 + 3.0 * gr)
	for i in rauch: var r := Vector3(_rn.randfn(0, .5), _rn.randf_range(.1, .9), _rn.randfn(0, .5)); var g := _rn.randf_range(.62, .80); fx.rauch(q + r * .12, r * tempo, _rn.randf_range(.16, .34) * gr, Color(g, g, g * .97, .60), _rn.randf_range(1.8, 4.2) * (.6 if gr < 1.2 else 1.0), 4.2)
	for i in int(pa * m): var c: Color = FARBE_P[_rn.randi() % 4]; fx._wirf("papier", q + _r(.04), (_r(.55) + Vector3.UP * .75) * (3.4 + 2.2 * minf(gr, 2.4)) * _rn.randf_range(.3, 1.2), _rn.randf_range(.014, .046), c, _rn.randf_range(2.5, 7.0), 0.0, by)
## Staub, den der Druck flach ueber den Boden treibt
func _ring(fx: Node, q: Vector3, by: float, n: int, v: float, a: float, m: float) -> void:
	var z := int(n * m) + 4; for i in z: var w := (i + _rn.randf()) * TAU / z; var d := Vector3(cos(w), 0, sin(w)); fx.rauch(Vector3(q.x, by + .14, q.z) + d * .5, d * v * _rn.randf_range(.7, 1.15) + Vector3.UP * .25, _rn.randf_range(.022, .040) * v + .12, Color(.50, .47, .42, a * .50), _rn.randf_range(1.2, 2.8), 3.6, by)
func _blitz(o: Vector3, g: float, sek: float) -> void:
	var mi := MeshInstance3D.new(); var n := QuadMesh.new(); n.size = Vector2.ONE; mi.mesh = n; var ma := ShaderMaterial.new(); ma.shader = load("res://shaders/fx_knallblitz.gdshader"); ma.set_shader_parameter("saat", _rn.randf()); ma.render_priority = 6; mi.material_override = ma; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.extra_cull_margin = g; add_child(mi); mi.position = o; mi.scale = Vector3.ONE * g
	_druck.append({k = mi, m = ma, t = 0.0, s = sek, r0 = g, r1 = g * 1.25})
func _schale(o: Vector3, r: float, sek: float) -> void:
	var mi := MeshInstance3D.new(); var n := SphereMesh.new(); n.radius = 1.0; n.height = 2.0; n.radial_segments = 40; n.rings = 20; mi.mesh = n; var ma := ShaderMaterial.new(); ma.shader = load("res://shaders/fx_druck.gdshader"); ma.render_priority = 5; mi.material_override = ma; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(mi); mi.position = o; mi.scale = Vector3.ONE * .5
	_druck.append({k = mi, m = ma, t = 0.0, s = sek, r0 = .6, r1 = r})
func wecke(o: Vector3, r: float) -> void: _weck = {o = Vector2(o.x, o.z), r = r, t = 0.0}
func _process(dt: float) -> void:
	for i in range(_druck.size() - 1, -1, -1):
		var d := _druck[i]; d.t = float(d.t) + dt; var k := float(d.t) / float(d.s)
		if k >= 1.0: d.k.queue_free(); _druck.remove_at(i); continue
		d.k.scale = Vector3.ONE * lerpf(d.r0, d.r1, 1.0 - (1.0 - k) * (1.0 - k)); (d.m as ShaderMaterial).set_shader_parameter("k", k)
	if _gl > 0.0: _gl = maxf(0.0, _gl - dt / .9); _glut.visible = _gl > 0.0; _glut.light_energy = 14.0 * _gl * _gl
	if not _welle.is_empty():
		_welle.t = float(_welle.t) + dt; var r: float = WELLE * float(_welle.t); var st := maxf(0.0, 1.0 - r / 48.0); _gras(Vector4(_welle.o.x, _welle.o.y, r, st)); if st <= 0.0: _welle = {}; _gras(Vector4.ZERO)
	if not _weck.is_empty():
		_weck.t = float(_weck.t) + dt; _wt += dt
		if _wt > .12: _wt = 0.0; _haeuser(Vector4(_weck.o.x, _weck.o.y, _weck.r, _weck.t)); if float(_weck.t) > 135.0: _weck = {}; _haeuser(Vector4.ZERO)
func _gras(v: Vector4) -> void: var n: Variant = _w.sys.get("nature"); if is_instance_valid(n) and n.get("_flur_mats") is Array: for m: ShaderMaterial in n._flur_mats: m.set_shader_parameter("welle", v)
func _haeuser(v: Vector4) -> void:
	var h: Variant = _w.sys.get("buildings"); if not is_instance_valid(h): return
	for n: String in ["m_teil", "m_fern"]: var m: Variant = h.get(n); if m is ShaderMaterial: m.set_shader_parameter("weckt", v)
