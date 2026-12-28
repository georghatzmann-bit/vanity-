extends Node3D
## WEITERE SHOW-SACHEN aus dem Admin-Panel (fx/admin_show.gd ruft): farbe, regnet, ufo, beben, musik, countdown, licht.
##   an(id, d, sek) · aus(id) blendet aus · weg() sofort alles
## Alles ist nur Bild und Ton: Die Baelle, Donuts und Enten springen auf Strasse und Haeusern, gehen aber durch Fahrer und Mopeds durch. Nichts blitzt.
const Disco := preload("res://scripts/fx/admin_disco.gd"); const Stil := preload("res://scripts/ui/stil.gd"); const Sfx := preload("res://scripts/audio/sfx.gd")
const FARBE := {sw = 0, film = 1, nachtsicht = 2, bunt = 3, pixel = 4}; const MUSIK := {beats = "beats_2", elektro = "elektro_1", rock = "gitarre_2", jagd = "jagd_1"}
var show: Node; var t := 0.0
var _cl: CanvasLayer; var _fm: ShaderMaterial; var _fs := 0.0; var _fz := 0.0          ## Farbfilter
var _ding: Array[RigidBody3D] = []; var _dt := 0.0; var _da := ""; var _dr := RandomNumberGenerator.new(); var _dn := 0.0; static var _netz := {}
var _ufo: Node3D; var _um := Callable(); var _us := 0.0; var _uz := 0.0; var _uh := 0.0; var _ul: SpotLight3D
var _beben := 0.0; var _bt := 0.0
var _mu: AudioStreamPlayer; var _ms := 0.0; var _mz := 0.0
var _zahl: Zahl; var _ct := -1.0; var _cz := -1
var _li := {}; var _lz := {}                                                             ## Scheinwerfer: Ziel -> Restzeit, Spieler -> Knoten
func _ready() -> void: physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; top_level = true; global_transform = Transform3D.IDENTITY; set_process(false)
func an(id: String, d: Dictionary, sek: float) -> void:
	set_process(true); var w := str(d.get("wert", ""))
	match id:
		"farbe":
			if _cl == null:
				_cl = CanvasLayer.new(); _cl.layer = -39; add_child(_cl); var r := ColorRect.new(); r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; _fm = ShaderMaterial.new(); _fm.shader = load("res://shaders/admin_farbe.gdshader"); r.material = _fm; _cl.add_child(r)
			_fm.set_shader_parameter("art", int(FARBE.get(w, 0))); _fz = 1.0; _cl.visible = true
		"regnet": _da = w if w in ["baelle", "donuts", "enten"] else "baelle"; _dt = sek - 5.0; _dr.seed = int(d.get("same", 1)); _dn = 0.0
		"ufo": _ufo_bau(); _um = show._mitte.bind(d.ort if d.get("ort") is Vector3 else Vector3.INF); _uz = 1.0; _uh = float(int(d.get("same", 0)) % 628) * .01
		"beben": _beben = sek; _bt = 0.0
		"musik":
			_mz = 1.0; var p := "res://assets/audio/musik/%s.ogg" % MUSIK.get(w, "beats_2"); if DisplayServer.get_name() == "headless" or not ResourceLoader.exists(p) or AudioServer.get_bus_index(&"Musik") < 0: return
			if _mu == null: _mu = AudioStreamPlayer.new(); _mu.bus = &"Musik"; add_child(_mu)
			_mu.stream = load(p); _ms = 0.0; _mu.volume_db = -40.0; _mu.play()
		"countdown":
			_ct = maxf(sek - 2.0, .1); _cz = -1
			if _zahl == null: var c := CanvasLayer.new(); c.layer = 58; add_child(c); _zahl = Zahl.new(); c.add_child(_zahl)
			_zahl.visible = true
		"licht": _li[int(d.get("ziel", 0))] = sek
func aus(id: String, ziel := 0) -> void:
	match id:
		"farbe": _fz = 0.0
		"regnet": _dt = 0.0
		"ufo": _uz = 0.0
		"beben": _beben = 0.0
		"musik": _mz = 0.0
		"countdown": _ct = -1.0; if _zahl: _zahl.visible = false
		"licht": _li.erase(ziel)
func weg() -> void:
	_fz = 0.0; _fs = 0.0; _uz = 0.0; _us = 0.0; _mz = 0.0; _ms = 0.0; _beben = 0.0; _dt = 0.0; _ct = -1.0; _li.clear()
	if _cl: _cl.visible = false
	if _mu: _mu.stop()
	if _ufo: _ufo.visible = false
	if _zahl: _zahl.visible = false
	for r in _ding: if is_instance_valid(r): r.queue_free()
	for k: Node3D in _lz.values(): if is_instance_valid(k): k.queue_free()
	_ding.clear(); _lz.clear(); set_process(false)
func _process(dt: float) -> void:
	t += dt; var tut := _fs > 0.0 or _fz > 0.0 or _us > 0.0 or _uz > 0.0 or _ms > 0.0 or _mz > 0.0 or _beben > 0.0 or _dt > 0.0 or not _ding.is_empty() or _ct >= 0.0 or not _li.is_empty() or not _lz.is_empty()
	if not tut: weg(); return
	if _cl: _fs = move_toward(_fs, _fz, dt / .8); _cl.visible = _fs > 0.0; _fm.set_shader_parameter("stark", _fs); _fm.set_shader_parameter("jetzt", t)
	if _mu and _mu.playing: get_tree().call_group(&"music", &"fremd", .4); _ms = move_toward(_ms, _mz, dt / 1.2); _mu.volume_db = linear_to_db(maxf(_ms, .01)) - 8.0
	else: _ms = 0.0; _mz = 0.0
	if _mu and _mu.playing and _ms <= 0.0 and _mz <= 0.0: _mu.stop()
	if _beben > 0.0:
		_beben -= dt; _bt -= dt; show.ruck(.10 + .10 * absf(sin(t * 2.3)))
		if _bt <= 0.0: _bt = randf_range(.8, 1.5); var o: Dictionary = show._mein_ort(); if not o.is_empty(): show.schall("boeller_echo", o.o + Vector3(randf_range(-60, 60), -6, randf_range(-60, 60)), 0.0, 60.0, 0.0, .38, 2.4)
	_regnen(dt); _fliegen(dt); _leuchten(dt); _zaehlen(dt)
# ---------------------------------------------------------------- Es regnet Baelle, Donuts oder Enten
static func _form(was: String) -> Mesh:
	if _netz.has(was): return _netz[was]
	var m: Mesh
	if was == "donuts": var q := TorusMesh.new(); q.inner_radius = .16; q.outer_radius = .44; q.rings = 24; q.ring_segments = 12; m = q
	elif was == "enten":
		var st := SurfaceTool.new(); var k := SphereMesh.new(); k.radius = .5; k.height = 1.0; k.radial_segments = 20; k.rings = 10; var sch := CylinderMesh.new(); sch.top_radius = .02; sch.bottom_radius = .10; sch.height = .22; sch.radial_segments = 10
		st.append_from(k, 0, Transform3D(Basis().scaled(Vector3(.62, .46, .82)), Vector3.ZERO)); st.append_from(k, 0, Transform3D(Basis().scaled(Vector3(.40, .40, .40)), Vector3(0, .34, -.24))); st.append_from(k, 0, Transform3D(Basis(Vector3.RIGHT, .7).scaled(Vector3(.26, .16, .36)), Vector3(0, .12, .40))); m = st.commit()
		var s2 := SurfaceTool.new(); s2.append_from(sch, 0, Transform3D(Basis(Vector3.RIGHT, -PI * .5) * Basis().scaled(Vector3(1.0, 1.0, .5)), Vector3(0, .31, -.50))); m = s2.commit(m)
		var a := StandardMaterial3D.new(); a.albedo_color = Color("#f6c514"); a.roughness = .32; var b := a.duplicate() as StandardMaterial3D; b.albedo_color = Color("#e4650f"); m.surface_set_material(0, a); m.surface_set_material(1, b)
	else: var q := SphereMesh.new(); q.radius = .42; q.height = .84; q.radial_segments = 28; q.rings = 14; m = q
	_netz[was] = m; return m
func _regnen(dt: float) -> void:
	_ding = _ding.filter(func(r: RigidBody3D) -> bool: return is_instance_valid(r))
	if _dt <= 0.0:
		for r in _ding: var s := r.get_child(0) as Node3D; s.scale = s.scale.move_toward(Vector3.ONE * .01, dt * .8); if s.scale.x <= .02: r.queue_free()
		return
	_dt -= dt; _dn -= dt; var me: Dictionary = show._mein_ort(); var voll := {niedrig = 26, mittel = 48}.get(show.stufe(), 80) as int
	if _dn > 0.0 or me.is_empty() or show._hindernis() != "" and Game.in_menu: return
	_dn = .10
	for r in _ding.duplicate(): if r.global_position.distance_squared_to(me.o) > 4900.0 or r.global_position.y < me.o.y - 30.0: _ding.erase(r); r.queue_free()
	if _ding.size() >= voll: var alt: RigidBody3D = _ding.pop_front(); alt.queue_free()
	var k := RigidBody3D.new(); k.collision_layer = 0; k.collision_mask = 3; k.mass = 1.0; k.gravity_scale = .9; var pm := PhysicsMaterial.new(); pm.bounce = .72 if _da == "baelle" else .38; pm.friction = .7; k.physics_material_override = pm; var cs := CollisionShape3D.new(); var ks := SphereShape3D.new(); ks.radius = .42 if _da == "baelle" else .30; cs.shape = ks
	var mi := MeshInstance3D.new(); mi.mesh = _form(_da); if _da != "enten": var ma := StandardMaterial3D.new(); ma.roughness = .38; ma.albedo_color = Color.from_hsv(_dr.randf(), .78, .95) if _da == "baelle" else [Color("#e77aa8"), Color("#6b3a1e"), Color("#f2e3c8"), Color("#79c6d8")][_dr.randi() % 4]; mi.material_override = ma
	k.add_child(mi); k.add_child(cs); add_child(k); var w := _dr.randf() * TAU; var r0 := sqrt(_dr.randf()) * 20.0 + 2.0; k.global_position = me.o + Vector3(cos(w) * r0, _dr.randf_range(16.0, 26.0), sin(w) * r0) + (me.v as Vector3) * 1.6; k.rotation = Vector3(_dr.randf(), _dr.randf(), _dr.randf()) * TAU; k.angular_velocity = Vector3(_dr.randf_range(-4, 4), _dr.randf_range(-4, 4), _dr.randf_range(-4, 4)); _ding.append(k)
# ---------------------------------------------------------------- Ufo
func _ufo_bau() -> void:
	if _ufo: return
	_ufo = Node3D.new(); add_child(_ufo); var metall := StandardMaterial3D.new(); metall.albedo_color = Color(.55, .57, .60); metall.metallic = .9; metall.roughness = .26
	var teil := func(m: Mesh, ma: Material, x: Transform3D) -> MeshInstance3D: var i := MeshInstance3D.new(); i.mesh = m; i.material_override = ma; i.transform = x; _ufo.add_child(i); return i
	for q: Array in [[6.0, 1.5, -.45], [6.0, 1.9, .45]]: var c := CylinderMesh.new(); c.bottom_radius = q[0] if q[2] > 0 else 2.2; c.top_radius = 1.9 if q[2] > 0 else q[0]; c.height = .9; c.radial_segments = 48; teil.call(c, metall, Transform3D(Basis(), Vector3(0, q[2], 0)))
	var ku := SphereMesh.new(); ku.radius = 1.9; ku.height = 3.0; var gl := StandardMaterial3D.new(); gl.albedo_color = Color(.30, .62, .58); gl.metallic = .3; gl.roughness = .08; gl.emission_enabled = true; gl.emission = Color(.15, .55, .42); gl.emission_energy_multiplier = .7; teil.call(ku, gl, Transform3D(Basis(), Vector3(0, .9, 0)))
	for i in 14: var lk := SphereMesh.new(); lk.radius = .24; lk.height = .48; lk.radial_segments = 10; lk.rings = 6; var lm := StandardMaterial3D.new(); lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; lm.albedo_color = [Color(1.0, .75, .25), Color(.35, 1.0, .65)][i % 2] * 1.6; teil.call(lk, lm, Transform3D(Basis(), Vector3(cos(TAU * i / 14.0) * 5.7, 0, sin(TAU * i / 14.0) * 5.7)))
	var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/admin_strahl.gdshader"); sm.set_shader_parameter("farbe", Color(.45, 1.0, .72)); sm.set_shader_parameter("hell", .5); var st := teil.call(Disco._kegel(1.4, 7.0, 42.0), sm, Transform3D(Basis(), Vector3(0, -.8, 0))) as MeshInstance3D; st.name = "Strahl"; st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ul = SpotLight3D.new(); _ul.rotation.x = -PI * .5; _ul.spot_range = 52.0; _ul.spot_angle = 11.0; _ul.light_color = Color(.5, 1.0, .75); _ul.light_energy = 0.0; _ufo.add_child(_ul)
func _fliegen(dt: float) -> void:
	if _ufo == null: return
	_us = move_toward(_us, _uz, dt / 3.5); _ufo.visible = _us > 0.0; if _us <= 0.0: return
	var m: Vector3 = _um.call(); var w := _uh + t * .22; var e := _us * _us * (3.0 - 2.0 * _us); var r := 26.0 + 9.0 * sin(t * .37); _ufo.global_position = m + Vector3(cos(w) * r, 34.0 + 2.0 * sin(t * .8) + (1.0 - e) * 260.0, sin(w) * r) + Vector3(420.0, 0, 90.0) * (1.0 - e); _ufo.rotation = Vector3(sin(w) * .10, t * .9, -cos(w) * .10); _ul.light_energy = 14.0 * e
# ---------------------------------------------------------------- Scheinwerfer auf Spieler
func _leuchten(dt: float) -> void:
	for z: int in _li.keys(): _li[z] -= dt; if _li[z] <= 0.0: _li.erase(z)
	var da := {}
	for p: Dictionary in show.spieler(): if _li.has(0) or _li.has(int(p.nr)): da[int(p.nr)] = p
	for nr: int in _lz.keys(): if not da.has(nr): (_lz[nr] as Node3D).queue_free(); _lz.erase(nr)
	for nr: int in da:
		if not _lz.has(nr):
			var n := Node3D.new(); add_child(n); var c := MeshInstance3D.new(); c.mesh = Disco._kegel(.12, 2.1, 15.0); c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/admin_strahl.gdshader"); sm.set_shader_parameter("farbe", Color(1.0, .93, .78)); sm.set_shader_parameter("hell", .75); c.material_override = sm; n.add_child(c)
			if _lz.size() < 3: var s := SpotLight3D.new(); s.rotation.x = -PI * .5; s.spot_range = 19.0; s.spot_angle = 9.0; s.light_energy = 30.0; s.light_color = Color(1.0, .93, .80); n.add_child(s)
			_lz[nr] = n; n.global_position = da[nr].o + Vector3(0, 14.6, 0)
		var k: Node3D = _lz[nr]; k.global_position = k.global_position.lerp(da[nr].o + Vector3(0, 14.6, 0) + (da[nr].v as Vector3) * .05, 1.0 - exp(-dt * 12.0)); k.rotation = Vector3(sin(t * 1.1 + nr) * .05, 0, cos(t * .9 + nr) * .05); ((k.get_child(0) as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("jetzt", t); ((k.get_child(0) as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("boden", da[nr].o.y)
# ---------------------------------------------------------------- Countdown
func _zaehlen(dt: float) -> void:
	if _ct < 0.0 and _cz != 0: return
	_ct -= dt; var n := maxi(ceili(_ct), 0); _zahl.n = n; _zahl.f = clampf(float(n) - _ct if _ct > 0.0 else -_ct, 0.0, 9.0); _zahl.queue_redraw()
	if n != _cz:
		_cz = n; if n > 0 and n <= 10: Sfx.go("ui_level", null, -6.0, .7 if n > 3 else 1.0)
		if n == 0: Sfx.go("jubel", null, -4.0); var o: Dictionary = show._mein_ort(); if not o.is_empty(): show.salut(o.o)
	if _ct < -1.9: _zahl.visible = false; _cz = -1; _ct = -1.0
class Zahl extends Control:
	var n := 0; var f := 0.0
	func _ready() -> void: set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var k := size.y / 1080.0; var s := "LOS!" if n == 0 else str(n) if n < 60 else "%d:%02d" % [n / 60, n % 60]; var gross := n <= 10; var g := roundi((230.0 if gross else 96.0) * k * (1.0 + .18 * pow(1.0 - minf(f * 3.0, 1.0), 2.0) if gross else 1.0)); var ti: Font = Stil.titel(); var b := ti.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, g).x; var a := clampf((1.9 - f) / .5, 0.0, 1.0) if n == 0 else 1.0
		var y := size.y * (.40 if gross else .20); var h := g * .98; draw_rect(Rect2((size.x - b) * .5 - 34.0 * k, y - h * .83, b + 68.0 * k, h * 1.02), Color(Stil.SCHILD, .96 * a)); draw_string(ti, Vector2((size.x - b) * .5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, g, Color(Stil.RUSS, a))
