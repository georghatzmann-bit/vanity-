extends Node3D
## MOPEDSCHAU: Kamera fuer Menue, Haendler und Werkstatt. Zeigt ein Moped (bike_visual oder irgendein Node3D) wie im Autohaus.
##
##   zeige(moped)            Ziel setzen und Kamera einschalten (Game.camera = cam). null = aus
##   film(an := true)        Werbefilm: ruhige Fahrten und Nahaufnahmen im Wechsel (Hauptmenue)
##   blick(name)             weich auf ein Teil fahren: "ganz" vorn hinten links rechts oder ein Slot aus dem Katalog (auspuff, reifen, lenker ...)
##   studio(an, kraft := 1)  eigenes Licht: Hauptlicht, Kante, Aufhellung (fuer Innenraeume und nachts)
##   eingabe                 true = Maus ziehen, Mausrad, rechter Stick drehen und zoomen
##   drehen                  Runden pro Minute im Leerlauf (0 = steht)
##   versatz                 Moped im Bild verschieben: x -1..1 (Platz fuer Menue-Spalten), y -1..1
##   fahrer                  true = es sitzt jemand drauf: weiter weg und hoeher zielen
##   cam                     Camera3D
signal angekommen(name: String)
## [Gier, Neigung, Abstand, Brennweite als Blickwinkel, Punkt (Moped-Koordinaten), Marker fuer den Punkt]
const BLICKE := {
	ganz = [.72, .17, 3.9, 30.0, Vector3(0, .56, .0), ""], vorn = [.20, .12, 3.6, 28.0, Vector3(0, .62, -.35), ""], hinten = [2.72, .16, 3.5, 28.0, Vector3(0, .58, .45), ""], links = [-1.5708, .08, 4.3, 28.0, Vector3(0, .54, 0), ""], rechts = [1.5708, .08, 4.3, 28.0, Vector3(0, .54, 0), ""],
	motor = [1.18, .16, 1.55, 32.0, Vector3(.05, .42, -.08), ""], kruemmer = [.92, .04, 1.45, 32.0, Vector3(.10, .40, -.20), "flansch"], auspuff = [2.10, .10, 1.75, 34.0, Vector3(.16, .36, .55), "fx_exhaust"], vorderrad = [.86, .06, 1.75, 32.0, Vector3(0, .34, -.62), "wheel_f"], hinterrad = [1.95, .08, 1.75, 32.0, Vector3(0, .34, .60), "wheel_r"],
	lenker = [2.75, .42, 1.55, 38.0, Vector3(0, .98, -.38), "speedo"], licht = [.32, .08, 1.45, 32.0, Vector3(0, .84, -.55), "light_head"], heck = [2.68, .20, 1.60, 32.0, Vector3(0, .62, .85), "light_tail"], sitz = [2.05, .42, 1.95, 34.0, Vector3(0, .78, .28), "ik_seat"], tank = [.98, .34, 1.80, 32.0, Vector3(0, .76, -.12), ""], unten = [1.05, -.02, 2.4, 34.0, Vector3(0, .30, 0), ""],
}
const SLOT := {
	zylinder = "motor", kolben = "motor", kurbelwelle = "motor", vergaser = "motor", luftfilter = "motor", zuendung = "motor", kupplung = "motor", getriebe = "motor", kruemmer = "kruemmer", auspuff = "auspuff", ritzel = "hinterrad", kette = "hinterrad", reifen = "hinterrad", felgen = "vorderrad", daempfer = "hinterrad", gabel = "vorderrad", bremsen = "vorderrad",
	lenker = "lenker", griffe = "lenker", tacho = "lenker", spiegel = "lenker", scheinwerfer = "licht", verkleidung = "vorn", hupe = "licht", kennzeichen = "heck", ruecklicht = "heck", blinker = "heck", gepaeck = "heck", spoiler = "heck", kotfluegel = "hinten", deko = "hinten", sitzbank = "sitz", fussrasten = "unten", unterlicht = "unten", buegel = "motor", extra = "hinten", design = "tank", lack = "tank", lack2 = "tank",
}
## Film: [Gier von, bis, Neigung von, bis, Abstand von, bis, Blickwinkel, Punkt, Sekunden]
const FILM := [
	[.35, .95, .07, .13, 3.7, 3.5, 30.0, Vector3(0, .56, -.05), 9.0], [.55, .30, .03, .10, 1.25, 1.05, 34.0, Vector3(0, .80, -.52), 6.0], [1.25, 1.62, .02, .06, 1.70, 1.45, 34.0, Vector3(.08, .40, -.05), 6.5], [2.35, 1.95, .06, .16, 1.55, 1.80, 34.0, Vector3(.12, .38, .50), 6.5], [2.85, 2.45, .30, .20, 3.4, 3.2, 30.0, Vector3(0, .60, .15), 8.0], [-.55, -1.15, .05, .09, 3.3, 3.6, 30.0, Vector3(0, .54, 0), 8.5],
]
var cam: Camera3D; var ziel: Node3D; var eingabe := true; var fahrer := false; var drehen := .9; var versatz := Vector2.ZERO
var _gier := .72; var _nei := .17; var _ab := 3.9; var _fov := 30.0; var _p := Vector3(0, .56, 0); var _zg := .72; var _zn := .17; var _za := 3.9; var _zf := 30.0; var _zp := Vector3(0, .56, 0); var _name := "ganz"; var _ruhe := 0.0; var _t := 0.0; var _da := true
var _film := false; var _fi := 0; var _ft := 0.0; var _licht: Node3D; var _versatz := Vector2.ZERO; var _boden := 0.0; var _wo := Vector3.INF; var _zieht := false; var _blende := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new(); cam.name = "Schauauge"; cam.near = .04; cam.far = 7000.0; cam.top_level = true; add_child(cam)
func zeige(m: Node3D) -> void:
	ziel = m; _wo = Vector3.INF; _ruhe = 9.0
	if m == null: _tiefe(0.0); set_process(false); return
	set_process(true); cam.make_current(); Game.camera = cam; _setze(1.0); _process(0.0)
func film(an := true) -> void: _film = an; _ft = 0.0; if not an: blick("ganz")
func blick(n: String) -> void:
	var eig: Array = ziel.blick(n) if is_instance_valid(ziel) and ziel.has_method("blick") else []          # das Auto bringt seine eigenen Blicke mit (vierrad_teile.gd)
	_film = false; _name = n if BLICKE.has(n) else str(SLOT.get(n, "ganz")); var b: Array = BLICKE[_name] if eig.is_empty() else eig + [""]; _zg = _gier + wrapf(float(b[0]) - _gier, -PI, PI); _zn = b[1]; _za = b[2]; _zf = b[3]; _zp = b[4]; _da = false; _ruhe = 0.0
	if fahrer and _name == "lenker": _zg = _gier + wrapf(.62 - _gier, -PI, PI); _zn = .30      # von hinten saesse der Fahrer im Bild
	if b[5] != "" and ziel and is_instance_valid(ziel):
		var m: Node3D = ziel.marker(b[5]) if ziel.has_method("marker") else null
		if m == null: m = ziel.find_child(b[5], true, false) as Node3D
		if m: _zp = (_basis().affine_inverse() * m.global_position).lerp(_zp, .25)
func studio(an: bool, kraft := 1.0) -> void:
	if _licht: _licht.queue_free(); _licht = null
	if not an: return
	_licht = Node3D.new(); add_child(_licht); var sky: Node = Game.world.sys.get("sky") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
	if sky: kraft *= .34 if float(sky.get("_innen")) > .5 else lerpf(.44, .15, float(sky.nacht))      # passend zur Belichtung: Tag, Nacht, Innenraum
	for l: Array in [[Vector3(2.6, 3.1, -2.4), Color(1, .955, .89), 5.2, 52.0, true, .30], [Vector3(-2.9, 2.2, 2.7), Color(.74, .85, 1), 6.4, 50.0, true, .18], [Vector3(-3.1, 1.3, -2.1), Color(.86, .92, 1), 1.5, 62.0, false, .5], [Vector3(.3, 3.7, .4), Color(1, .98, .95), 2.2, 60.0, false, .6]]:
		var s := SpotLight3D.new(); s.light_color = l[1]; s.light_energy = float(l[2]) * kraft; s.spot_angle = l[3]; s.spot_angle_attenuation = .7; s.spot_range = 9.0; s.spot_attenuation = .8; s.light_size = l[5]; s.shadow_enabled = l[4]; s.shadow_bias = .02; s.shadow_normal_bias = .8; s.light_volumetric_fog_energy = 0.0; _licht.add_child(s); s.look_at_from_position(l[0], Vector3(0, .45, 0))
func _basis() -> Transform3D:                      # Moped-Raum ohne Schraeglage
	var x := ziel.global_transform; return Transform3D(Basis(Vector3.UP, atan2(x.basis.z.x, x.basis.z.z)), x.origin)

func _unhandled_input(e: InputEvent) -> void:
	if not eingabe or ziel == null or not cam.current: return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:           # mehrzeilig lassen: sonst haengt das elif am inneren if
			_zieht = e.pressed
			if e.pressed: _greif()
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: _greif(); _za = maxf(_za * .9, .9)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _greif(); _za = minf(_za * 1.11, 6.0)
	elif e is InputEventMouseMotion and _zieht: _greif(); _zg += e.relative.x * .0065; _zn = clampf(_zn + e.relative.y * .0045, -.12, 1.25)
func _greif() -> void: _ruhe = 0.0; if _film: _film = false; _zg = _gier; _zn = _nei; _za = _ab; _zf = 32.0; _zp = Vector3(0, .56, 0) if not is_instance_valid(ziel) or not ziel.has_method("blick") else ziel.blick("ganz")[4]

func _process(dt: float) -> void:
	if ziel == null or not is_instance_valid(ziel) or not ziel.is_inside_tree() or not cam.current: return
	dt = minf(dt, .1) / maxf(Engine.time_scale, .05); _t += dt; _ruhe += dt
	if eingabe:
		var s := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)); if s.length() > .18: _greif(); _zg -= s.x * dt * 2.4; _zn = clampf(_zn + s.y * dt * 1.4, -.12, 1.25)
	if _film:
		_ft += dt; var f: Array = FILM[_fi]; if _ft > float(f[8]): _ft = 0.0; _fi = (_fi + 1) % FILM.size(); f = FILM[_fi]
		var k := smoothstep(-.25, 1.25, _ft / float(f[8])); k = (k - .104) / .792; _zg = lerpf(f[0], f[1], k); _zn = lerpf(f[2], f[3], k); _za = lerpf(f[4], f[5], k); _zf = f[6]; _zp = f[7]; _setze(1.0)
	else:
		if _ruhe > 5.0 and drehen != 0.0: _zg += (drehen * TAU / 60.0 * dt) if _name == "ganz" else cos((_ruhe - 5.0) * .35) * .05 * dt
		_setze(1.0 - exp(-dt * 4.2)); if not _da and absf(_gier - _zg) < .03 and absf(_ab - _za) < .04: _da = true; angekommen.emit(_name)
	_versatz = _versatz.lerp(versatz, 1.0 - exp(-dt * 4.0)) if dt > 0.0 else versatz
	var b := _basis(); if _wo.distance_to(b.origin) > .3: _wo = b.origin; _boden = _bo(b.origin)
	if _licht: _licht.global_transform = Transform3D(Basis(b.basis.get_rotation_quaternion()), Vector3(b.origin.x, _boden, b.origin.z))
	var gz := clampf((_ab - 2.4) / .9, 0.0, 1.0) if fahrer else 0.0; var ab := _ab * (1.0 + .28 * gz); var p := b * (_p + Vector3.UP * .30 * gz); var a := p + b.basis * (Basis.from_euler(Vector3(-_nei, PI - _gier, 0)) * Vector3(0, 0, 1)) * ab; a.y = maxf(a.y, maxf(_boden, _bo(a)) + .14); var h := Vector3(sin(_t * .31), sin(_t * .43 + 1.0), 0) * .004 * _ab
	cam.global_transform = Transform3D(Basis.looking_at(p - a, Vector3.UP), a) * Transform3D(Basis(), h); cam.fov = _fov
	var br := tan(deg_to_rad(_fov) * .5) * _ab; var gr := cam.get_viewport().get_visible_rect().size; cam.h_offset = -_versatz.x * br * gr.x / maxf(gr.y, 1.0); cam.v_offset = -_versatz.y * br; _tiefe(clampf(2.6 / _ab, .25, 1.6))
func _setze(k: float) -> void: _gier = lerpf(_gier, _zg, k); _nei = lerpf(_nei, _zn, k); _ab = lerpf(_ab, _za, k); _fov = lerpf(_fov, _zf, k); _p = _p.lerp(_zp, k)
func _bo(p: Vector3) -> float:
	if p.y < -30.0: return ziel.global_position.y                  # Innenraum unter der Karte
	var g: Node = Game.world.sys.get("ground") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; var y: float = g.ground_y(p.x, p.z, ziel.global_position.y + .5) if g and g.has_method("ground_y") else ziel.global_position.y; return y if absf(y - ziel.global_position.y) < 1.5 else ziel.global_position.y
func _tiefe(s: float) -> void:
	var h: Node = Game.world.sys.get("sky") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; if h == null or not h.has_method("attribute"): return
	var a: CameraAttributesPractical = h.attribute(); var an := s > .01 and str(h.preset) != "niedrig"; a.dof_blur_far_enabled = an; a.dof_blur_near_enabled = false; if an: a.dof_blur_far_distance = _ab + 1.1; a.dof_blur_far_transition = 2.5 + _ab * 1.4; a.dof_blur_amount = .045 * s
func _exit_tree() -> void: _tiefe(0.0)
