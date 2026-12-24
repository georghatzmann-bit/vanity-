extends Node3D
## EFFEKTE (Game.world.sys.fx). Ein gemeinsamer Vorrat an Teilchen fuer alle: Mopeds, Autos, Unfaelle. Kein Nachladen im Spiel, feste Obergrenzen.
##
##   funken(ort, richtung, anzahl, tempo)          Metallfunken als Leuchtspuren, prallen vom Boden ab
##   rauch(ort, tempo, groesse, farbe, leben, wachstum := 3.0)       eine Schwade (farbe.a = Dichte)
##   staub(ort, tempo, belag, menge)               Staub/Erdklumpen/Gras passend zum Belag (grass gravel dirt forest ...)
##   wasser(ort, tempo, anzahl, nebel := .3)       Spritzwasser
##   scherben(ort, tempo, anzahl)                  Glas
##   impact(ort, tempo_ms, stoff)                  Aufprall: metal | wood | glass | stone | plastic
##   explosion(ort, staerke := 1.0)                Feuerball, Rauchpilz, Funken, Lichtblitz, Druckwelle auf die Kamera
##   feuer(ort, tempo, groesse, leben)             einzelne Flamme
##   spur(schluessel, ort, normale, richtung, breite, staerke, erde := false, farbe := Color())    Reifenspur weiterziehen; spur_ende(schluessel)
##   blitzlicht(ort, farbe, energie, reichweite, dauer)      kurzes Licht aus einem kleinen Vorrat
const LEBEN := 9.0
const ALLE := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM
## Farbe Staub, Farbe Brocken, Klumpen je Einheit, Halme je Einheit, Staubdichte
const BELAG := {
	gravel = [Color(.60, .54, .45), Color(.36, .33, .29), 1.0, 0.0, 1.0], dirt = [Color(.46, .36, .26), Color(.17, .115, .07), 1.0, .12, 1.0], grass = [Color(.44, .39, .29), Color(.13, .09, .055), .55, 1.0, .38],
	forest = [Color(.36, .28, .20), Color(.11, .075, .045), .7, .35, .55], asphalt = [Color(.52, .50, .47), Color(.2, .2, .2), .03, 0.0, .22], cobble = [Color(.55, .51, .45), Color(.3, .28, .25), .04, 0.0, .3], concrete = [Color(.62, .60, .56), Color(.4, .4, .38), .03, 0.0, .3], metal = [Color(.5, .5, .5), Color(.3, .3, .3), 0.0, 0.0, 0.0]}
var menge := 1.0                       ## aus der Qualitaetsstufe
var t := 0.0
var _q := {}; var _mat := {}; var _pm := {}; var _lampen: Array[OmniLight3D] = []; var _ld: Array[Vector3] = []; var _spur := {}; var _alt: Array[MeshInstance3D] = []; var _sm: ShaderMaterial; var _tick := 0.0; var _himmel: Node3D; var _rng := RandomNumberGenerator.new()

func build(world: Node) -> void:
	_himmel = world.sys.get("sky"); physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _rng.seed = 51
	var karte := QuadMesh.new(); karte.size = Vector2.ONE; var strich := QuadMesh.new(); strich.size = Vector2.ONE
	_art("rauch", 1100, karte, "fx_rauch", {bremse = 1.5, auftrieb = .10, wind_an = 1.0, wirbel = .22}, {ende = 48.0}, "rauch"); _art("staub", 700, karte, "fx_rauch", {bremse = 2.1, auftrieb = -.12, wind_an = 1.0, wirbel = .18}, {durchlicht = .9, weich = .5, ende = 52.0}, "rauch")
	_art("feuer", 90, karte, "fx_rauch", {bremse = 2.4, auftrieb = 2.2, wind_an = .6, wirbel = .5}, {feuer = 1.0, anfang = 0.0, ende = 21.0, weich = .6}, "feuer")
	_art("funken", 700, strich, "fx_funke", {bremse = .9, auftrieb = -9.81, prall = .42, form = 1, strich = .016}); _art("tropfen", 1100, strich, "fx_tropfen", {bremse = 1.1, auftrieb = -9.81, form = 1, strich = .013, prall = .0})
	_art("klumpen", 320, _klumpen(), "fx_brocken", {bremse = .35, auftrieb = -9.81, prall = .30, form = 2}, {art = 0}); _art("halme", 220, _halm(), "fx_brocken", {bremse = 2.6, auftrieb = -6.5, prall = .05, form = 2, wind_an = .5, wirbel = .3}, {art = 1}); _art("scherben", 200, _scherbe(), "fx_brocken", {bremse = .3, auftrieb = -9.81, prall = .38, form = 2}, {art = 2})
	for i in 4:
		var l := OmniLight3D.new(); l.visible = false; l.shadow_enabled = false; l.light_volumetric_fog_energy = 2.0; add_child(l); _lampen.append(l); _ld.append(Vector3.ZERO)
	_sm = ShaderMaterial.new(); _sm.shader = load("res://shaders/fx_spur.gdshader"); _sm.render_priority = -20
	Events.graphics_changed.connect(_stufe); _stufe(str(Game.settings.get("preset", "hoch"))); _licht()
func _stufe(p: String) -> void: menge = {niedrig = .45, mittel = .75, hoch = 1.0, ultra = 1.25}.get(p, 1.0)
func _art(n: String, anzahl: int, netz: Mesh, sh: String, bew: Dictionary, zei := {}, bild := "") -> void:
	var g := GPUParticles3D.new(); g.name = n; g.amount = anzahl; g.lifetime = LEBEN; g.emitting = false; g.local_coords = false; g.fixed_fps = 0; g.interpolate = false; g.visibility_aabb = AABB(Vector3.ONE * -9000, Vector3.ONE * 18000); g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if bild != "": g.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var pm := ShaderMaterial.new(); pm.shader = load("res://shaders/fx_teilchen.gdshader"); for k: String in bew: pm.set_shader_parameter(k, bew[k])
	g.process_material = pm; g.draw_pass_1 = netz; var m := ShaderMaterial.new(); m.shader = load("res://shaders/%s.gdshader" % sh); for k: String in zei: m.set_shader_parameter(k, zei[k])
	if bild != "": for a in ["a", "b"]: if ResourceLoader.exists("res://baked/fx_%s_%s.res" % [bild, a]): m.set_shader_parameter("bild_" + a, load("res://baked/fx_%s_%s.res" % [bild, a]))
	m.render_priority = {rauch = 2, staub = 2, feuer = 3, funken = 4, tropfen = 1}.get(n, 0); g.material_override = m; add_child(g); _q[n] = g; _mat[n] = m; _pm[n] = pm
func _netz(v: PackedVector3Array, no: PackedVector3Array) -> ArrayMesh:
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = no; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m
func _klumpen() -> Mesh:
	var s := SphereMesh.new(); s.radius = .5; s.height = 1.0; s.radial_segments = 6; s.rings = 3; var a := s.get_mesh_arrays(); var v: PackedVector3Array = a[0]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var o := PackedVector3Array(); var no := PackedVector3Array(); var h := {}
	for i in range(0, ix.size(), 3):
		var p: Array[Vector3] = []
		for k in 3:
			var q := v[ix[i + k]]; var key := q.snapped(Vector3.ONE * .02)
			if not h.has(key): h[key] = .72 + .45 * _rng.randf()
			p.append(q * float(h[key]))
		var n := (p[2] - p[0]).cross(p[1] - p[0]); if n.length() < 1e-5: continue
		for k in 3: o.append(p[k]); no.append(n.normalized().lerp(p[k].normalized(), .35).normalized())
	return _netz(o, no)
func _halm() -> Mesh:
	var v := PackedVector3Array(); var no := PackedVector3Array()
	for i in 3:
		var y0 := -.5 + i / 3.0; var y1 := y0 + 1.0 / 3.0; var w0 := .055 * (1.0 - .3 * i); var w1 := .055 * (1.0 - .3 * (i + 1)); for q: Vector3 in [Vector3(-w0, y0, 0), Vector3(-w1, y1, 0), Vector3(w0, y0, 0), Vector3(w0, y0, 0), Vector3(-w1, y1, 0), Vector3(w1, y1, 0)]: v.append(q); no.append(Vector3(q.x * 5.0, 0, 1).normalized())
	return _netz(v, no)
func _scherbe() -> Mesh:
	var v := PackedVector3Array([Vector3(-.5, -.35, 0), Vector3(.1, .5, 0), Vector3(.45, -.4, 0), Vector3(-.5, -.35, 0), Vector3(-.45, .2, 0), Vector3(.1, .5, 0)]); var no := PackedVector3Array(); for i in 6: no.append(Vector3(0, 0, 1))
	return _netz(v, no)

# ---------------------------------------------------------------- Ausstoss
func boden(p: Vector3) -> float:
	var g: Node = Game.world.sys.get("ground") if Game.world else null; return g.ground_y(p.x, p.z, p.y) if g and g.has_method("ground_y") else Geo.height(p.x, p.z)
func _wirf(n: String, p: Vector3, v: Vector3, g: float, c: Color, leben: float, wachs := 0.0, by := -1e6) -> void:
	(_q[n] as GPUParticles3D).emit_particle(Transform3D(Basis.from_scale(Vector3.ONE * g), p), v, c, Color(minf(leben, LEBEN - .2), _rng.randf(), wachs, by), ALLE)
func _streu(r: float) -> Vector3: return Vector3(_rng.randfn(0, r), _rng.randfn(0, r), _rng.randfn(0, r))
func _zahl(x: float) -> int: var y := x * menge; return int(y) + (1 if _rng.randf() < y - floorf(y) else 0)
func rauch(p: Vector3, v: Vector3, g: float, c: Color, leben := 1.6, wachs := 3.0, by := -1e6) -> void: _wirf("rauch", p, v, g, c, leben, wachs, by)
func feuer(p: Vector3, v: Vector3, g: float, leben := .8) -> void: _wirf("feuer", p, v, g, Color.WHITE, leben, 1.6)
func funken(p: Vector3, d: Vector3, n: int, tempo := 6.0) -> void:
	var by := boden(p) + .008
	for i in _zahl(n): _wirf("funken", p + _streu(.02), (d + _streu(.38)).normalized() * tempo * _rng.randf_range(.25, 1.15), _rng.randf_range(.0022, .0048), Color(1, 1, 1, 1), _rng.randf_range(.18, .85), 0.0, by)
func staub(p: Vector3, v: Vector3, belag: String, m: float) -> void:
	var b: Array = BELAG.get(belag, BELAG.asphalt); var nass: float = _himmel.naesse if _himmel else 0.0; var by := boden(p) + .015; var tr := 1.0 - .92 * nass
	for i in _zahl(m * 1.5 * tr * float(b[4])): var c: Color = b[0]; c = c * _rng.randf_range(.86, 1.08); c.a = clampf(.40 * float(b[4]) + .1, 0.0, .55); _wirf("staub", p + _streu(.05), v * _rng.randf_range(.25, .7) + _streu(.35) + Vector3.UP * .35, _rng.randf_range(.20, .40), c, _rng.randf_range(1.4, 3.4), 5.4, by)
	for i in _zahl(m * 2.2 * float(b[2])): _wirf("klumpen", p + _streu(.03), v * _rng.randf_range(.5, 1.15) + _streu(.7), _rng.randf_range(.007, .034) * (1.0 + .5 * nass), (b[1] as Color) * _rng.randf_range(.8, 1.25), _rng.randf_range(1.6, 3.5), 0.0, by)
	for i in _zahl(m * 1.6 * float(b[3])): _wirf("halme", p + _streu(.04), v * _rng.randf_range(.4, .95) + _streu(.8), _rng.randf_range(.05, .13), Color(.15, .22, .055).lerp(Color(.34, .31, .12), _rng.randf() * .7), _rng.randf_range(1.2, 2.6), 0.0, by)
func wasser(p: Vector3, v: Vector3, n: int, nebel := .3) -> void:
	var by := boden(p)
	for i in _zahl(n): _wirf("tropfen", p + _streu(.03), v * _rng.randf_range(.45, 1.1) + _streu(.55), _rng.randf_range(.0035, .011), Color(1, 1, 1, .9), _rng.randf_range(.25, .75), 0.0, by)
	if nebel > 0.0: for i in _zahl(nebel): _wirf("staub", p + _streu(.05), v * .45 + _streu(.3), _rng.randf_range(.16, .28), Color(.90, .93, .96, .16), _rng.randf_range(.6, 1.3), 4.0, by)
func scherben(p: Vector3, v: Vector3, n: int) -> void:
	var by := boden(p) + .004
	for i in _zahl(n): _wirf("scherben", p + _streu(.08), v * _rng.randf_range(.3, 1.0) + _streu(1.6) + Vector3.UP, _rng.randf_range(.006, .030), Color(.75, .85, .85), _rng.randf_range(4.0, 8.0), 0.0, by)
func impact(p: Vector3, tempo: float, stoff := "metal") -> void:
	var k := clampf(tempo / 12.0, .1, 1.6); var up := Vector3.UP * (1.2 + tempo * .12)
	match stoff:
		"metal": funken(p, Vector3.UP * .6, int(10 + 46 * k), 3.0 + tempo * .55); staub(p, up, "asphalt", 2.0 * k)
		"glass": scherben(p, up, int(18 + 50 * k)); staub(p, up, "asphalt", 1.2 * k)
		"wood":
			staub(p, up, "gravel", 1.6 * k)
			for i in _zahl(8 + 22 * k): _wirf("halme", p + _streu(.1), _streu(1.0 + tempo * .22) + up, _rng.randf_range(.05, .16), Color(.40, .29, .17) * _rng.randf_range(.7, 1.2), _rng.randf_range(2.0, 4.5), 0.0, boden(p) + .01)
		_: staub(p, up, "concrete", 4.0 * k); staub(p, up, "gravel", 1.6 * k)
func explosion(p: Vector3, s := 1.0) -> void:
	for i in int(13 * s): var d := _streu(.55) + Vector3.UP * .55; _wirf("feuer", p + d * .5 * s, d * 5.0 * s, _rng.randf_range(.9, 1.7) * s, Color.WHITE, _rng.randf_range(.7, 1.5), 1.7)
	for i in int(16 * s): var d := _streu(.6) + Vector3.UP * .9; var g := _rng.randf_range(.10, .22); _wirf("rauch", p + d * .6 * s, d * 3.4 * s + Vector3.UP * 1.5, _rng.randf_range(.8, 1.3) * s, Color(g, g * .96, g * .92, .82), _rng.randf_range(2.8, 6.5), 3.0)
	for i in int(12 * s): var w := i * TAU / 12.0; _wirf("staub", p, Vector3(cos(w), .06, sin(w)) * 9.0 * s, .5 * s, Color(.5, .46, .4, .34), _rng.randf_range(1.0, 2.2), 4.0)
	funken(p, Vector3.UP * .5, int(90 * s), 13.0); staub(p, Vector3.UP * 6.0, "dirt", 9.0 * s); scherben(p, Vector3.UP * 4.0, int(16 * s)); blitzlicht(p + Vector3.UP * .8, Color(1, .62, .28), 34.0 * s, 26.0 * s, .75)
	var c: Node3D = Game.camera
	if c and is_instance_valid(c):
		var a := clampf(1.3 * s - c.global_position.distance_to(p) / 45.0, 0.0, 1.0)
		for n: Node in [c, c.get_parent()]: if n and n.has_method("shake"): n.shake(a); break
func blitzlicht(p: Vector3, c: Color, e: float, r: float, dauer := .1) -> void:
	var b := 0
	for i in 4: if _ld[i].x < _ld[b].x: b = i
	var l := _lampen[b]; l.position = p; l.light_color = c; l.omni_range = r; l.light_energy = e; l.visible = true; _ld[b] = Vector3(dauer, dauer, e)

# ---------------------------------------------------------------- Reifenspuren
class Band extends RefCounted:
	var v := PackedVector3Array(); var n := PackedVector3Array(); var u := PackedVector2Array(); var u2 := PackedVector2Array(); var c := PackedColorArray(); var ort := Vector3.ZERO; var weg := 0.0; var mi: MeshInstance3D; var seit := 0.0; var art := false; var ur := Vector3.ZERO
func spur(key: Variant, p: Vector3, no: Vector3, d: Vector3, br: float, st: float, erde := false, farbe := Color(.016, .016, .018)) -> void:
	if st < .03: spur_ende(key); return
	var b: Band = _spur.get(key)
	if b and (b.art != erde or b.ort.distance_to(p) > 1.6 or t - b.seit > .4): spur_ende(key); b = null
	if b == null:
		b = Band.new(); b.art = erde; b.ort = p; b.ur = p; b.mi = _band_neu(); b.mi.position = p; _spur[key] = b; _punkt(b, p, no, d, br, 0.0, farbe); b.seit = t; return
	b.seit = t; if b.ort.distance_to(p) < (.16 if b.v.size() < 8 else .24): return
	b.weg += b.ort.distance_to(p); b.ort = p; _punkt(b, p, no, d, br, st, farbe); _zeichne(b)
	if b.v.size() >= 56: var k := b; spur_ende(key, false); var q := Band.new(); q.art = erde; q.ur = p; q.ort = p; q.weg = k.weg; q.seit = t; q.mi = _band_neu(); q.mi.position = p; _spur[key] = q; _punkt(q, p, no, d, br, st, farbe)
func spur_ende(key: Variant, aus := true) -> void:
	var b: Band = _spur.get(key); if b == null: return
	if aus and b.u2.size() > 3: b.u2[-1].y = 0.0; b.u2[-2].y = 0.0; _zeichne(b)
	_spur.erase(key)
func _punkt(b: Band, p: Vector3, no: Vector3, d: Vector3, br: float, st: float, f: Color) -> void:
	var s := d.cross(no); s = s.normalized() * br * .5 if s.length() > .01 else Vector3.RIGHT * br * .5; f.a = 1.0 if b.art else 0.0
	for k: float in [-1.0, 1.0]: b.v.append(p - b.ur + s * k + no * .004); b.n.append(no); b.u.append(Vector2(k * .5 + .5, b.weg)); b.u2.append(Vector2(t, st)); b.c.append(f)
func _zeichne(b: Band) -> void:
	if b.v.size() < 4: return
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = b.v; a[Mesh.ARRAY_NORMAL] = b.n; a[Mesh.ARRAY_TEX_UV] = b.u; a[Mesh.ARRAY_TEX_UV2] = b.u2; a[Mesh.ARRAY_COLOR] = b.c; var m: ArrayMesh = b.mi.mesh; m.clear_surfaces(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, a)
func _band_neu() -> MeshInstance3D:
	var m: MeshInstance3D
	if _alt.size() >= int(110 * menge) + 20: m = _alt.pop_front(); (m.mesh as ArrayMesh).clear_surfaces()
	else: m = MeshInstance3D.new(); m.mesh = ArrayMesh.new(); m.material_override = _sm; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; m.visibility_range_end = 160.0; add_child(m)
	_alt.append(m); return m

func _process(dt: float) -> void:
	t += dt; _tick += dt
	for i in 4:
		if _ld[i].x > 0.0: _ld[i].x -= dt; var k := maxf(_ld[i].x / _ld[i].y, 0.0); _lampen[i].light_energy = _ld[i].z * k * k; _lampen[i].visible = _ld[i].x > 0.0
	if _tick > .2: _tick = 0.0; _licht()
	_sm.set_shader_parameter("jetzt", t)
func _licht() -> void:
	var h := Vector3(.3, .34, .42); var e := Vector3(.12, .11, .09); if _himmel and "licht_himmel" in _himmel: h = _himmel.licht_himmel; e = _himmel.licht_boden
	for n: String in ["rauch", "staub", "feuer", "tropfen"]: _mat[n].set_shader_parameter("himmel", h)
	for n: String in ["rauch", "staub"]: _mat[n].set_shader_parameter("erde", e)
