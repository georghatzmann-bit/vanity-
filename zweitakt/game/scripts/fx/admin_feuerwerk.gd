extends Node3D
## FEUERWERK am Himmel (fx/admin_show.gd ruft). Raketen steigen mit Schweif und gehen auf: Kugel, Weide, Ring, Goldregen, Palme, Herz.
##   los(mitte: Callable, same, sek)      mitte() -> Vector3, ueber wem es steigt. Derselbe Zufall ergibt auf jedem Rechner denselben Himmel. Gerechnet wird vom ENDE her, darum sieht ein Nachzuegler dasselbe
##   halt()                                nichts Neues mehr, was fliegt, verglueht · weg() sofort alles aus
##   rakete(von, nach, art, saat)          eine einzelne · spruehe(ort, farbe, n, tempo, leben) kleiner Funkenregen (Kiste)
## Jeder Stern ist EIN Eintrag in einem Vorrat fester Groesse, die Bahn rechnet shaders/admin_stern.gdshader. Es gibt keine Teilchen, die das Spiel bewegt.
## Augen: Das Licht am Boden wird hoechstens TAKT-mal je Sekunde heller und klingt weich ab. Es blitzt nie das ganze Bild.
const ARTEN := ["kugel", "weide", "ring", "gold", "palme", "kugel", "doppel", "herz"]
const PAARE := [[Color(1.0, .16, .10), Color(1.0, .62, .12)], [Color(.12, .42, 1.0), Color(.85, .90, 1.0)], [Color(.12, 1.0, .30), Color(1.0, .85, .25)], [Color(1.0, .20, .75), Color(.45, .35, 1.0)], [Color(1.0, .55, .10), Color(1.0, .12, .06)], [Color(.62, .22, 1.0), Color(.20, .85, 1.0)], [Color(1.0, .92, .72), Color(1.0, .30, .16)]]
const GOLD := [Color(1.0, .66, .22), Color(1.0, .40, .08)]
const TAKT := .40                                    ## s zwischen zwei hellen Augenblicken: 2,5 je Sekunde
const STERNE := {niedrig = 900, mittel = 1700, hoch = 2400, ultra = 2800}; const DICHT := {niedrig = .45, mittel = .85, hoch = 1.0, ultra = 1.15}
var show: Node                                       ## admin_show.gd: schall(), himmel(), stufe()
var t := 0.0; var gezuendet := 0; var letztes_licht: Array[float] = []          ## fuer den Pruefstand
var _mm: MultiMesh; var _wm: MultiMesh; var _sm: ShaderMaterial; var _wo: ShaderMaterial; var _n := 0; var _wn := 0; var _plan: Array[Dictionary] = []; var _offen: Array[Dictionary] = []; var _mitte := Callable(); var _licht: OmniLight3D; var _le := 0.0; var _lt := -9.0; var _ls := 0.0; var _lz := 0.0; var _dicht := 1.0; var _ruhe := 0.0

static func _streifen() -> ArrayMesh:
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var n := 9
	for i in n: var u := pow(float(i) / (n - 1), 1.35); for s: float in [0.0, 1.0]: v.append(Vector3(s - .5, u, 0)); uv.append(Vector2(s, u))
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = uv; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, a); return m
func _vorrat(netz: Mesh, sh: String, n: int, rang: int) -> Array:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; mm.mesh = netz; mm.instance_count = n
	for i in n: mm.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3(-99, 1, 0), Vector3.ZERO), Vector3.ZERO))
	mm.custom_aabb = AABB(Vector3.ONE * -6000, Vector3.ONE * 12000); var ma := ShaderMaterial.new(); ma.shader = load("res://shaders/%s.gdshader" % sh); ma.render_priority = rang
	var k := MultiMeshInstance3D.new(); k.multimesh = mm; k.material_override = ma; k.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; k.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; k.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(k); return [mm, ma, k]
func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; top_level = true; global_transform = Transform3D.IDENTITY; var st: String = show.stufe() if show else "hoch"; _dicht = DICHT.get(st, 1.0)
	var a := _vorrat(_streifen(), "admin_stern", int(STERNE.get(st, 1900)), 7); _mm = a[0]; _sm = a[1]; var q := QuadMesh.new(); q.size = Vector2.ONE; var b := _vorrat(q, "admin_wolke", 90 if st == "niedrig" else 220, 6); _wm = b[0]; _wo = b[1]
	_licht = OmniLight3D.new(); _licht.shadow_enabled = false; _licht.visible = false; _licht.omni_range = 260.0; _licht.omni_attenuation = .7; _licht.light_volumetric_fog_energy = .3; _licht.light_specular = .4; add_child(_licht); set_process(false)

func los(mitte: Callable, same: int, sek: float) -> void:
	_mitte = mitte; _plan.clear(); var r := RandomNumberGenerator.new(); r.seed = same; var e := 2.6; var i := 0
	while e < sek - .2 and i < 160:                             # e = Sekunden vor dem Ende, zu denen sie AUFGEHT. Immer mehrere in verschiedene Richtungen: Einer schaut nur in eine
		var ende := e < 6.5; var zahl := 3 if ende else 2
		for k in zahl: _plan.append({auf = sek - e + k * .21, art = ("weide" if (i + k) % 2 == 0 else "gold") if ende else ARTEN[r.randi() % ARTEN.size()], w = float(i) * 2.39996 + k * TAU / zahl + r.randf() * .5, weit = r.randf_range(95, 185), hoch = r.randf_range(58, 92) + (10.0 if ende else 0.0), saat = r.randi(), dauer = r.randf_range(1.5, 2.1)})
		e += r.randf_range(.78, 1.0) if ende else r.randf_range(.75, 1.2); i += 1
	for p in _plan: p.auf += t
	_an()
func _an() -> void: set_process(true); visible = true; _ruhe = 8.0
func halt() -> void: _plan.clear()
func weg() -> void: _plan.clear(); _offen.clear(); _le = 0.0; if _licht: _licht.visible = false; visible = false; set_process(false); t += 60.0; if _sm: _sm.set_shader_parameter("jetzt", t); _wo.set_shader_parameter("jetzt", t)
func laeuft() -> bool: return not _plan.is_empty() or not _offen.is_empty()

func _stern(o: Vector3, v: Vector3, start: float, leben: float, zuf: float, bremse: float, schwer: float, schweif: float, f1: Color, f2: Color, dick: float, art := 0.0) -> void:
	_mm.set_instance_transform(_n, Transform3D(Basis(v, Vector3(start, leben, zuf), Vector3(bremse, schwer, schweif)), o)); f1.a = dick; f2.a = art; _mm.set_instance_color(_n, f1); _mm.set_instance_custom_data(_n, f2); _n = (_n + 1) % _mm.instance_count
func _ballen(o: Vector3, v: Vector3, start: float, leben: float, g0: float, g1: float, f: Color) -> void:
	_wm.set_instance_transform(_wn, Transform3D(Basis(v, Vector3(start, leben, randf()), Vector3(g0, g1, 0)), o)); _wm.set_instance_color(_wn, f); _wm.set_instance_custom_data(_wn, Color()); _wn = (_wn + 1) % _wm.instance_count

## Steigt von "von" und ist nach "dauer" oben bei "nach", dort fast ohne Tempo
func rakete(von: Vector3, nach: Vector3, art: String, saat: int, dauer := 1.8) -> void:
	_an(); var r := RandomNumberGenerator.new(); r.seed = saat; var g := 2.0 * (nach.y - von.y) / (dauer * dauer) * .92; var v := (nach - von) / dauer; v.y += .5 * g * dauer
	_stern(von, v, t, dauer, r.randf(), 0.0, g, .34, Color(1.0, .78, .42), Color(1.0, .52, .18), .26, 1.0)
	var n := int(26 * _dicht) + 6
	for i in n:                                                 # was der Treibsatz unterwegs verliert
		var s := dauer * (float(i) + r.randf()) / n * .96; var o := von + v * s - Vector3(0, .5 * g * s * s, 0); var vo := v - Vector3(0, g * s, 0); _stern(o, vo * .12 + Vector3(r.randfn(0, 1.1), r.randf_range(-3.0, -.6), r.randfn(0, 1.1)), t + s, r.randf_range(.35, .95), r.randf(), 1.2, 5.0, .10, GOLD[0], GOLD[1], .10)
	for i in int(7 * _dicht) + 2: var s := dauer * (float(i) + .3) / (int(7 * _dicht) + 2); var o := von + v * s - Vector3(0, .5 * g * s * s, 0); _ballen(o, Vector3(0, -1.5, 0), t + s + .05, r.randf_range(2.2, 3.6), .8, 4.2, Color(.72, .70, .68, .20))
	_offen.append({auf = t + dauer, o = nach, art = art, saat = saat}); if show: show.schall("sprung_zisch", von.lerp(nach, .15), 4.0, 26.0, 0.0, r.randf_range(.62, .80))

func _auf(q: Dictionary) -> void:
	gezuendet += 1; var r := RandomNumberGenerator.new(); r.seed = int(q.saat) + 7; var o: Vector3 = q.o; var pa: Array = PAARE[r.randi() % PAARE.size()]; var c1: Color = pa[0]; var c2: Color = pa[1]; var d := _dicht; var hauch := c1; var ton := r.randf_range(.78, .96)
	match str(q.art):
		"weide":
			c1 = GOLD[0]; for i in int(88 * d): _stern(o, _kugel(i, int(88 * d), r) * r.randf_range(29.0, 36.0), t, r.randf_range(4.0, 5.0), r.randf(), .82, 4.6, 1.35, GOLD[0], Color(1.0, .34, .06), .22)
			hauch = GOLD[0]; ton = .70
		"ring":
			var a := Basis(Vector3(r.randfn(0, 1), r.randfn(0, .4), r.randfn(0, 1)).normalized(), r.randf_range(.3, 1.2)); var n := int(46 * d)
			for i in n: var w := TAU * i / n; _stern(o, a * Vector3(cos(w), 0, sin(w)) * 50.0, t, r.randf_range(2.6, 3.0), r.randf(), 1.15, 4.6, .30, c1, c1.lightened(.15), .30)
			for i in int(36 * d): _stern(o, _kugel(i, int(36 * d), r) * r.randf_range(14.0, 20.0), t, r.randf_range(2.2, 2.8), r.randf(), 1.1, 4.0, .22, c2, c2, .25)
		"gold":
			for i in int(110 * d): _stern(o, _kugel(i, int(110 * d), r) * r.randf_range(16.0, 38.0), t, r.randf_range(3.4, 4.8), r.randf(), .95, 6.4, .70, GOLD[0], Color(1.0, .74, .36), .18, 2.0)
			hauch = GOLD[0]; if show: show.schall("lunte", o, 13.0, 60.0, .55, 1.35, 1.9)
		"palme":
			for i in 13: var w := TAU * i / 13.0 + r.randf() * .2; var v := Vector3(cos(w), r.randf_range(.35, .85), sin(w)).normalized() * r.randf_range(36, 45); for k in 4: _stern(o, v * (1.0 - .06 * k) + _streu(r, .7), t, 3.4 - .25 * k, r.randf(), .95, 6.6, 1.0, c1 if k > 1 else GOLD[0], GOLD[1], .34 - .04 * k)
			if d > .6: for i in int(30 * d): _stern(o, _kugel(i, int(30 * d), r) * 14.0, t, 2.2, r.randf(), 1.1, 4.0, .2, c2, c2, .24)
		"herz":
			var zu: Vector3 = (_ort() - o) * Vector3(1, 0, 1); var re := zu.normalized().cross(Vector3.UP) if zu.length() > 1.0 else Vector3.RIGHT; var n := int(96 * d) + 16; c1 = PAARE[0][0]; hauch = c1
			for i in n: var w := TAU * i / n; _stern(o, (re * pow(sin(w), 3) * 16.0 + Vector3.UP * (13.0 * cos(w) - 5.0 * cos(2 * w) - 2.0 * cos(3 * w) - cos(4 * w))) * 2.5, t, r.randf_range(2.8, 3.2), r.randf(), 1.15, 2.6, .34, c1, Color(1.0, .22, .45), .70)
		_:
			var n := int((118 if q.art == "kugel" else 78) * d); var v := r.randf_range(42.0, 54.0)
			for i in n: _stern(o, _kugel(i, n, r) * v * r.randf_range(.94, 1.04), t, r.randf_range(2.7, 3.4), r.randf(), 1.12, 4.8, .36, c1, c2, .28, 2.0 if q.art == "doppel" and i % 3 == 0 else 0.0)
			if q.art == "doppel": for i in int(46 * d): _stern(o, _kugel(i, int(46 * d), r) * v * .46, t, r.randf_range(2.3, 2.8), r.randf(), 1.12, 4.0, .28, GOLD[0], GOLD[0], .26)
	var tag := 1.0 - _nacht(); var rauch := Color(.80, .79, .78).lerp(hauch, .10 + .42 * tag)          # am Tag gibt der bunte Rauch das Bild, in der Nacht sieht man ihn kaum
	for i in int(13 * d) + 3: _ballen(o + _streu(r, 2.0), _kugel(i, int(13 * d) + 3, r) * r.randf_range(6.0, 24.0), t + .04, r.randf_range(4.0, 7.5), 4.0, r.randf_range(15.0, 26.0), Color(rauch, .06 + .30 * tag))
	if t - _lt >= TAKT and (show == null or not show.has_method("hell_frei") or show.hell_frei()): _lt = t; letztes_licht.append(t); _licht.position = o; _licht.light_color = c1.lerp(Color.WHITE, .25); _lz = 1.0
	if show: show.schall("boeller_dick", o, 7.0, 95.0, 0.0, ton); show.schall("boeller_echo", o, -1.0, 130.0, .12, ton + .1)
static func _kugel(i: int, n: int, r: RandomNumberGenerator) -> Vector3: var y := 1.0 - 2.0 * (i + .5) / maxf(n, 1.0); var w := i * 2.399963 + r.randf() * .25; var q := sqrt(maxf(0.0, 1.0 - y * y)); return Vector3(cos(w) * q, y, sin(w) * q)
static func _streu(r: RandomNumberGenerator, s: float) -> Vector3: return Vector3(r.randfn(0, s), r.randfn(0, s), r.randfn(0, s))
func _ort() -> Vector3: return _mitte.call() if _mitte.is_valid() else Vector3.ZERO
func _nacht() -> float: return show.nacht() if show else 1.0
func spruehe(o: Vector3, f: Color, n: int, tempo: float, leben: float) -> void:
	_an(); var r := RandomNumberGenerator.new(); r.randomize()
	for i in int(n * _dicht): _stern(o, Vector3(r.randfn(0, .34), r.randf_range(.45, 1.0), r.randfn(0, .34)) * tempo * r.randf_range(.4, 1.0), t + r.randf() * .12, leben * r.randf_range(.5, 1.0), r.randf(), .8, 9.0, .07, f.lerp(Color(1, .95, .8), .5), f, .012, 2.0)

func _process(dt: float) -> void:
	t += dt; _ruhe -= dt; var h: Node3D = show.himmel() if show else null; var na := _nacht(); var wi: Vector3 = h.wind if h else Vector3(1.5, 0, .5)
	for m: ShaderMaterial in [_sm, _wo]: m.set_shader_parameter("jetzt", t); m.set_shader_parameter("luft", wi * .55)
	_sm.set_shader_parameter("hell", lerpf(5.0, 2.3, na)); _sm.set_shader_parameter("deck", 1.0 - .85 * na); if h: _wo.set_shader_parameter("licht", h.licht_himmel * 1.5 + h.licht_boden * .7 + Vector3(.02, .018, .02) * na)
	for i in range(_plan.size() - 1, -1, -1):
		var p := _plan[i]; if t < float(p.auf) - float(p.dauer): continue
		_plan.remove_at(i); var m := _ort(); var o := m + Vector3(cos(p.w), 0, sin(p.w)) * float(p.weit); var von := Vector3(o.x, Geo.height(o.x, o.z) + 3.0, o.z) + Vector3(sin(p.w * 3.0), 0, cos(p.w * 2.0)) * 9.0; rakete(von, Vector3(o.x, m.y + float(p.hoch), o.z), str(p.art), int(p.saat), maxf(.6, float(p.auf) - t))
	for i in range(_offen.size() - 1, -1, -1): if t >= float(_offen[i].auf): var q := _offen[i]; _offen.remove_at(i); _auf(q)
	if _lz > 0.0 or _le > 0.0:                                 # weich herauf in 0,1 s, weich herunter in rund 0,8 s
		_le = move_toward(_le, 1.0, dt * 10.0) if _lz > 0.0 else maxf(0.0, _le - dt * (1.5 * _le + .25)); if _le >= 1.0: _lz = 0.0
		_licht.visible = _le > .01 and na > .15; _licht.light_energy = 7.0 * _le * na
	if laeuft(): _ruhe = 8.0
	elif _ruhe <= 0.0: visible = false; set_process(false)
