extends Node
## KAMERA. follow(bike) · mode: verfolger | nah | tief | seite | lenker | helm | kino | frei · shake(0..1)
##
##   naechste()                     naechste Ansicht aus der Runde (Taste "kamera" kurz; lang gehalten = Blick nach hinten)
##   waehle(name)                   Ansicht direkt waehlen und merken (Tasten F1 bis F7)
##   foto(an)                       Fotomodus: Zeit steht, frei fliegen, Bild nach user://fotos · Signal foto_modus(an), foto_gemacht(pfad)
##   zeitlupe(faktor, sekunden)     weiche Zeitlupe (Game.settings.zeitlupe = false schaltet alle ab, online immer aus)
##   schnitt()                      ohne Nachziehen neu ansetzen (nach Teleport automatisch)
##   cam                            Camera3D (= Game.camera)
## Einstellungen (Game.settings): camera, kamera_ansichten (Runde), stuntkamera, ruhiger_horizont, fov (aussen), fov_innen (Lenker, Helm), ruhig, shake, motion_blur, zeitlupe, kamera_umkehren
signal foto_modus(an: bool)
signal foto_gemacht(pfad: String)
const MODI := ["verfolger", "nah", "tief", "seite", "lenker", "helm", "kino"]
const NAMEN := {verfolger = "Verfolger", nah = "Nah dran", tief = "Tief am Hinterrad", seite = "Von der Seite", lenker = "Am Lenker", helm = "Helmkamera", kino = "Kino", frei = "Fotomodus"}
## abst Abstand, hoehe ueber Boden, ziel Blickpunkt-Hoehe, fov Faktor, traeg Feder Drehen (1/s), gier Seitenwinkel (rad, + = rechts), vor Blick voraus, roll Mitlegen
## w = im Wheelie: [Abstand dazu, Hoehe, Blickpunkt dazu, Sichtfeld dazu, Schwenk zur freien Seite (rad): dann sieht man das Vorderrad am Fahrer vorbei]
const SITZ := {
	verfolger = {abst = 3.45, hoehe = 1.58, ziel = .90, fov = .78, traeg = 5.2, tempo = .95, gier = 0.0, vor = 1.0, roll = .17, luft = .30, w = [.40, .58, .06, 8.0, .54]},
	nah = {abst = 2.35, hoehe = 1.18, ziel = .80, fov = .86, traeg = 7.5, tempo = .55, gier = 0.0, vor = 1.0, roll = .26, luft = .30, w = [.55, .46, .08, 9.0, .64]},
	tief = {abst = 2.45, hoehe = .34, ziel = .58, fov = .86, traeg = 9.0, tempo = .40, gier = .62, vor = .34, roll = .30, luft = .16, w = [-.10, .20, .16, 6.0, .10]},
	seite = {abst = 3.30, hoehe = .86, ziel = .74, fov = .66, traeg = 6.5, tempo = .55, gier = 1.42, vor = .08, roll = 0.0, luft = .24, w = [.55, .72, .26, 2.0, .0]}}
const WEICH := .32                        ## Sekunden fuer den Uebergang zwischen zwei Ansichten
var mode := "verfolger": set = _setze_modus
var bike: Node3D; var cam: Camera3D
var _st: Variant; var _r := RandomNumberGenerator.new(); var _t := 0.0; var _neu := true
var _yaw := 0.0; var _yawv := 0.0; var _y := 0.0; var _roll := 0.0; var _fov := 60.0; var _zug := 0.0; var _zugv := 0.0; var _whe := 0.0; var _luft := 0.0; var _frei := Vector2.ZERO; var _frei_t := 0.0; var _wand := 1.0; var _v := Vector3.ZERO; var _acc := Vector3.ZERO; var _gier := 0.0; var _pos_alt := Vector3.ZERO; var _blick := Vector2.ZERO
var _taste_t := -1.0; var _rueck := 0.0; var _rueck_an := false; var _ueb := 0.0; var _ueb_x := Transform3D(); var _ueb_fov := 60.0; var _seit := -1.0; var _seit_w := -1.0; var _seit_t := 0.0; var _kick := 0.0; var _stunt_t := 0.0; var _stunt_zu := false; var _stunt := ""; var _pit := 0.0; var _pitv := 0.0; var _vorn := true; var _hoch_t := 0.0; var _k_erst := false; var _kickv := 0.0; var _eng := 0.0; var _platz := [4.2, 4.2, 4.2]; var _aus := 0.0; var _platz_t := 0.0; var _schw := false; var _bu: Array[Array] = []; var _bu_p := Vector3.INF; var _flach_y := 0.0; var _seit_v := 0.0; var _auge := Vector3.INF; var _skel: Skeleton3D; var _skel_k := -1; var _luftz := 0.0; var _fl := Vector2.ZERO; var _hoch := 0.0; var _heb := 0.0; var _rau := 0.0; var _trau := 0.0
var _trauma := 0.0; var _rausch := FastNoiseLite.new(); var _kopf := Vector3.ZERO; var _kopfv := Vector3.ZERO; var _hb := Basis()
var _zl := 1.0; var _zl_ziel := 1.0; var _zl_t := 0.0; var _zl_an := false; var _zl_gut := false
var _k := {}; var _kugel := SphereShape3D.new(); var _q := PhysicsShapeQueryParameters3D.new(); var _rq := PhysicsRayQueryParameters3D.new(); var _aq := PhysicsShapeQueryParameters3D.new(); var _akugel := SphereShape3D.new()
var _foto := false; var _f_pos := Vector3.ZERO; var _f_dreh := Vector3.ZERO; var _f_v := Vector3.ZERO; var _f_fov := 40.0; var _f_fokus := 4.0; var _f_blende := .0; var _f_auto := true; var _f_ui: CanvasLayer; var _f_text: Label; var _f_maus := Input.MOUSE_MODE_VISIBLE; var _f_pause := false; var _f_zeile: Label; var _f_weg := 0.0; var _f_hud := []

func _ready() -> void:
	name = "Kamera"; process_mode = Node.PROCESS_MODE_ALWAYS; process_priority = 60; _r.seed = 7; _rausch.frequency = .9; _rausch.fractal_octaves = 2; _kugel.radius = .20; _q.shape = _kugel; _q.collision_mask = 3; _rq.collision_mask = 3; _aq.shape = _akugel; _akugel.radius = .16
	cam = Camera3D.new(); cam.name = "Auge"; cam.near = .06; cam.far = 7000.0; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; cam.top_level = true; add_child(cam)
	mode = str(Game.settings.get("camera", "verfolger"))
	for s in [["crash", _auf_sturz], ["stunt", _auf_stunt]]: Events.connect(s[0], s[1])
	Events.respawned.connect(func() -> void: schnitt())
func follow(b: Node3D) -> void:
	bike = b; _st = b.get("st"); _neu = true; cam.make_current(); Game.camera = cam; _anmelden()
func _anmelden() -> void: var p := _post(); if p: p.moped = bike
func _sky() -> Node: return Game.world.sys.get("sky") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
func _post() -> Node: var s := _sky(); return s.get("post") if s else null
func schnitt() -> void: _neu = true; _ueb = 0.0
func shake(a: float) -> void: _trauma = clampf(_trauma + a, 0.0, 1.0)
func naechste() -> void:
	var an: Array = MODI.filter(func(m: String) -> bool: return m in (Game.settings.get("kamera_ansichten", MODI) as Array)); if an.is_empty(): an = MODI
	var i := MODI.find(_stunt if _stunt != "" else mode); for k in MODI.size(): i = (i + 1) % MODI.size(); if MODI[i] in an: break
	waehle(MODI[i])
func waehle(m: String) -> void:
	if not m in MODI: return
	_stunt = ""; _stunt_zu = true; mode = m; Game.settings.camera = mode; if Game.has_method("save_settings"): Game.save_settings()
	Events.toast.emit("Kamera", NAMEN[mode], "info")
func _setze_modus(m: String) -> void:
	if m == "frei": foto(true); return
	var alt := mode; mode = m if m in MODI else "verfolger"
	if mode != alt and bike and cam and not _neu:      # weich hinueber; nur in den Helm und an den Lenker (und heraus) wird geschnitten
		if alt in ["helm", "lenker"] or mode in ["helm", "lenker"]: _ueb = 0.0
		else: _ueb = 1.0; _ueb_x = _flach(bike.get_global_transform_interpolated() if bike.is_inside_tree() else bike.global_transform).affine_inverse() * cam.global_transform; _ueb_fov = cam.fov
	_neu = true; _k = {}; _k_erst = mode == "kino"; _kopf_weg(mode == "helm")
func _kopf_weg(an: bool) -> void:
	if bike and bike.get("rider") and bike.rider.has_method("first_person"): bike.rider.first_person(an)
func _exit_tree() -> void:
	if _zl_an: Engine.time_scale = 1.0
	_kopf_weg(false); if _foto: get_tree().paused = false; Input.mouse_mode = _f_maus
	var s := _sky(); if s and s.has_method("attribute"): _tiefe(0, 0, 0, 0, 0)
	var p := _post(); if p: p.moped = null; for k in ["nitro", "schock", "tempo", "tropfen", "scharf"]: p.setze(k, 0.0)

# ---------------------------------------------------------------- Zeitlupe
func zeitlupe(f: float, sek: float) -> void:
	if not bool(Game.settings.get("zeitlupe", true)) or _online(): return
	_zl_ziel = clampf(f, .15, 1.0); _zl_t = maxf(_zl_t, sek); _zl_an = true
func _online() -> bool: var n: Node = get_tree().get_first_node_in_group("net"); return n != null and n.get("online") == true
func _auf_sturz(impact: float, p: Vector3) -> void:
	if bike and p.distance_to(bike.global_position) < 6.0 and impact > 5.5: zeitlupe(.38, .75)
func _auf_stunt(_a: String, _p: int, _x: String) -> void: pass
func _zeit(dt: float) -> void:
	if not _zl_an: return
	_zl_t -= dt; if _zl_t <= 0.0: _zl_ziel = 1.0
	_zl = lerpf(_zl, _zl_ziel, 1.0 - exp(-dt * (9.0 if _zl_ziel < _zl else 3.2))); if _zl_ziel >= 1.0 and _zl > .985: _zl = 1.0; _zl_an = false
	Engine.time_scale = _zl

# ---------------------------------------------------------------- Eingabe
func _unhandled_input(e: InputEvent) -> void:
	if bike == null: return
	if _foto: _foto_eingabe(e); return
	if get_tree().paused: return
	if e.is_action_pressed("kamera") and not e.is_echo(): _taste_t = 0.0; get_viewport().set_input_as_handled()
	elif e.is_action_released("kamera"):
		if _taste_t >= 0.0 and not _rueck_an: naechste()
		_taste_t = -1.0; _rueck_an = false; get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.is_echo() and e.physical_keycode >= KEY_F1 and e.physical_keycode < KEY_F1 + MODI.size() and not (e.alt_pressed or e.ctrl_pressed or e.meta_pressed): waehle(MODI[e.physical_keycode - KEY_F1]); get_viewport().set_input_as_handled()
	elif e.is_action_pressed("foto") and not e.is_echo(): foto(true); get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or e.button_mask & MOUSE_BUTTON_MASK_RIGHT): _frei += Vector2(-e.relative.x, e.relative.y * (-1.0 if bool(Game.settings.get("kamera_umkehren", false)) else 1.0)) * .0042; _frei_t = 1.5
func _stick() -> Vector2: var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)); return v if v.length() > .16 else Vector2.ZERO

# ---------------------------------------------------------------- Laufend
func _process(dt_: float) -> void:
	if bike == null or not is_instance_valid(bike): return
	var dt := minf(dt_ / maxf(Engine.time_scale, .05), .1)
	if _foto: _foto_bild(dt); return
	if get_tree().paused: return
	_st = bike.get("st"); if _st == null: return
	_zeit(dt); _t += dt_; var x := bike.get_global_transform_interpolated() if bike.is_inside_tree() else bike.global_transform; var st: Variant = _st; var p := x.origin
	if _pos_alt.distance_to(p) > maxf(8.0, (st.velocity as Vector3).length() * .5 + 4.0): _neu = true
	_pos_alt = p; var v: Vector3 = st.velocity; var sp := v.length()
	if _neu: _v = v; _acc = Vector3.ZERO
	var g := maxf(dt_, .001); _acc = _acc.lerp((v - _v) / g, 1.0 - exp(-g * 9.0)); _v = v
	var s := _stick(); if s != Vector2.ZERO: _frei += Vector2(-s.x * 2.6, s.y * 1.5) * dt; _frei_t = .7
	_frei_t -= dt; _frei.y = clampf(_frei.y, -.75, .9); _frei.x = wrapf(_frei.x, -PI, PI); if _frei_t < 0.0 and (sp > 1.5 or mode in ["helm", "lenker"]): _frei *= exp(-dt * 3.4)
	_trauma = maxf(0.0, _trauma - dt * (.75 + _trauma * .7))
	if _taste_t >= 0.0 and not Input.is_action_pressed("kamera"): _taste_t = -1.0; _rueck_an = false      # Loslassen in der Pause verpasst
	if _taste_t >= 0.0: _taste_t += dt; _rueck_an = _taste_t > .30
	_rueck = move_toward(_rueck, 1.0 if _rueck_an else 0.0, dt * 5.5); _gefuehl(st, g, dt)
	if float(st.air_time) > .62 and not _zl_gut and not bool(st.crashed) and p.y - _boden(p) > 1.8 and v.y < 1.5: _zl_gut = true; zeitlupe(.5, .55)
	elif not bool(st.airborne): _zl_gut = false
	match mode:
		"helm": _helm(x, st, dt_, dt)
		"lenker": _lenker(x, st, dt_, dt)
		"kino": _kino(x, st, dt_, dt)
		_: _verfolger(x, st, dt_, dt)
	if _ueb > 0.0:                               # alter Blick, am Moped mitgefuehrt, blendet im Bogen um das Moped in den neuen
		_ueb = maxf(0.0, _ueb - dt / WEICH); var a := _flach(x) * _ueb_x; var w := smoothstep(0.0, 1.0, 1.0 - _ueb); var o := p + Vector3.UP * .8; var da := a.origin - o; var db := cam.global_position - o
		var ya := atan2(da.x, da.z); var gi := ya + wrapf(atan2(db.x, db.z) - ya, -PI, PI) * w; var ho := lerpf(da.y, db.y, w); var fl := lerpf(Vector2(da.x, da.z).length(), Vector2(db.x, db.z).length(), w); var pos := o + Vector3(sin(gi) * fl, ho, cos(gi) * fl)
		var raum := bike.get_world_3d(); if raum and raum.direct_space_state: _rq.from = o; _rq.to = pos; var tr := raum.direct_space_state.intersect_ray(_rq); if not tr.is_empty(): pos = o.lerp(tr.position, .92)
		cam.global_transform = Transform3D(Basis(Quaternion(a.basis.orthonormalized()).slerp(Quaternion(cam.global_basis.orthonormalized()), w)), pos); cam.fov = lerpf(_ueb_fov, cam.fov, w)
	_ruetteln(st, sp, dt); _neu = false
	var po := _post(); if po:
		po.moped = bike; var sprung := false; if bike.get("p") is Dictionary: sprung = float(bike.p.get("sprung_v", 0.0)) > 0.0
		po.setze("nitro", 0.0 if sprung else float(st.nitro) * (.55 if mode == "kino" else 1.0)); po.setze("schock", _trauma * _trauma * .8 if bool(st.crashed) else 0.0); po.setze("tempo", clampf(sp / 28.0, 0.0, 1.0)); po.setze("scharf", 0.0); po.setze("tropfen", {helm = 1.0, lenker = 1.0, kino = .4, seite = .25}.get(mode, .35))
## Was der Koerper spuert: Kupplungsschlag, Aufsetzen nach dem Wheelie, eigene Stuntkamera
func _gefuehl(st: Variant, g: float, dt: float) -> void:
	var ki := _feder(_kick, _kickv, float(st.clutch_kick) * (.35 if bool(Game.settings.get("ruhig", false)) else 1.0), 3.4, .85, g); _kick = ki.x; _kickv = ki.y; var pit := float(st.pitch); _pitv = lerpf(_pitv, (pit - _pit) / g, 1.0 - exp(-g * 20.0)); _pit = pit; if _neu: _pitv = 0.0
	if bool(st.wheelie) and not bool(st.contact_f): _hoch_t += g
	elif bool(st.contact_f):
		if _hoch_t > .22 and not _vorn: var s := clampf(-_pitv / 2.4, .12, 1.0); _kopfv += Vector3(0, -1.15, -.55) * s * clampf(float(Game.settings.get("shake", .7)) / .7, 0.0, 1.3); _trauma = clampf(_trauma + .20 * s, 0.0, 1.0)      # Vorderrad schlaegt auf
		_hoch_t = 0.0
	_vorn = bool(st.contact_f)
	# Stuntkamera. Waehlt der Spieler waehrend eines Wheelies selbst eine Ansicht, gilt seine Wahl, bis dieser Wheelie vorbei ist (_stunt_zu)
	if not bool(Game.settings.get("stuntkamera", false)):
		if _stunt != "": var alt := _stunt; _stunt = ""; mode = alt                  # mitten im Wheelie abgeschaltet: zurueck zur eigenen Ansicht
		_stunt_t = 0.0; return
	if mode == "kino" and _stunt == "": return
	if bool(st.wheelie) and not bool(st.crashed): _stunt_t = maxf(_stunt_t, 0.0) + dt
	else: _stunt_t = minf(_stunt_t, 0.0) - dt
	if _stunt_t < -.3: _stunt_zu = false
	if _stunt == "" and not _stunt_zu and _stunt_t > 1.0 and not mode in ["seite", "tief"]: _stunt = mode; mode = "seite" if _r.randf() < .65 else "tief"
	elif _stunt != "" and _stunt_t < -.7: var z := _stunt; _stunt = ""; mode = z
func _boden(p: Vector3) -> float:
	var g: Node = Game.world.sys.get("ground") if Game.world and is_instance_valid(Game.world) else null; return g.ground_y(p.x, p.z, p.y) if g and g.has_method("ground_y") else Geo.height(p.x, p.z)
## Lage ohne Nicken und Rollen (nur Ort und Fahrtrichtung)
func _flach(x: Transform3D) -> Transform3D:
	var f := -x.basis.z; if Vector2(f.x, f.z).length() > .25: _flach_y = atan2(-f.x, -f.z)
	return Transform3D(Basis(Vector3.UP, _flach_y), x.origin)
func _weit(innen: bool) -> float: var a := float(Game.settings.get("fov", 72.0)); return float(Game.settings.get("fov_innen", a)) if innen else a
static func _feder(x: float, v: float, ziel: float, f: float, d: float, dt: float) -> Vector2:      # gedaempfte Feder, stabil bei jeder Bildrate
	var n := maxi(1, ceili(dt / .008)); var h := dt / n; var w := TAU * f
	for i in n: v += ((ziel - x) * w * w - v * 2.0 * d * w) * h; x += v * h
	return Vector2(x, v)

func _verfolger(x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var c: Dictionary = SITZ.get(mode, SITZ.verfolger); var cw: Array = c.w; var p := x.origin; var v: Vector3 = st.velocity; var h := Vector2(v.x, v.z); var sp := h.length(); var vor := -x.basis.z; var fl := Vector2(vor.x, vor.z)
	if fl.length() < .25: fl = Vector2(-sin(_yaw), -cos(_yaw))               # steht senkrecht (Looping, Wheelie am Limit)
	fl = fl.normalized(); var k := clampf((sp - 2.5) / 7.0, 0.0, .72); if h.dot(fl) < 0.0 and not bool(st.airborne) and not bool(st.crashed): k = 0.0
	if bool(st.airborne) or bool(st.crashed): k = 1.0 if sp > 2.0 else 0.0
	var ri := fl.lerp(h.normalized() if sp > .1 else fl, k).normalized(); var ziel := atan2(-ri.x, -ri.y); if bool(st.crashed) and sp < 2.0: ziel = _yaw
	var d := wrapf(ziel - _yaw, -PI, PI)
	if _neu: _yaw = ziel; _yawv = 0.0; _y = p.y; _roll = 0.0; _zug = 0.0; _zugv = 0.0; _wand = 1.0; _fov = _weit(false) * float(c.fov); d = 0.0; _frei = Vector2.ZERO
	var f: float = c.traeg / TAU * (1.0 + sp * .022); var r := _feder(0.0, _yawv, d, f * 1.35, 1.05, g); _yaw = wrapf(_yaw + r.x, -PI, PI); _yawv = r.y; _gier = lerpf(_gier, _yawv, 1.0 - exp(-g * 4.0))
	# Hoehe: Schlagloecher nicht mitmachen, Kuppen schon
	_y += v.y * g * .9; _y = lerpf(_y, p.y, 1.0 - exp(-g * 11.0)); _y = clampf(_y, p.y - .35, p.y + .35)
	var laengs := clampf(_acc.dot(Vector3(fl.x, 0, fl.y)), -11.0, 9.0); var z := _feder(_zug, _zugv, laengs * .055, 1.25, .8, g); _zug = z.x; _zugv = z.y
	_whe = lerpf(_whe, smoothstep(.22, .8, float(st.pitch)) if bool(st.wheelie) else 0.0, 1.0 - exp(-g * 2.6)); _luftz = lerpf(_luftz, 1.0 if bool(st.airborne) and float(st.air_time) > .25 else 0.0, 1.0 - exp(-g * 7.0)); _luft = lerpf(_luft, _luftz, 1.0 - exp(-g * 4.0)); var t01 := clampf(sp / 28.0, 0.0, 1.15); var ni := float(st.nitro)
	var ab := float(c.abst) + float(c.tempo) * t01 * t01 + _zug * (.35 if mode in ["tief", "seite"] else 1.0) + _luft * .9 + ni * .35 + .16 * _kick + float(cw[0]) * _whe; var ho := lerpf(float(c.hoehe), cw[1], _whe * .88) + _luft * .15 - .12 * t01 * minf(1.0, float(c.hoehe)); var zh := float(c.ziel) + _whe * float(cw[2])
	var gi := float(c.gier); var sw := float(cw[4]) * _whe; var neig := _whe > .03 and sw > 0.0
	_seite_waehlen(p, g, 1.0 if mode == "tief" else 0.0, gi == 0.0 and _aus < .02 and (neig and not _schw or float(_platz[2]) < 2.4))
	var az := 1.0 - smoothstep(1.3, 2.4, float(_platz[2])); _aus = az if _neu else lerpf(_aus, az, 1.0 - exp(-g * 3.5))
	_schw = neig; gi = (lerpf(gi, .30 + .6 * _aus, _eng) if gi > 1.0 else gi + sw * (1.0 - _eng) + maxf(1.05 - gi, 0.0) * _aus) * _seit_w
	var fx := _frei.x + PI * smoothstep(0.0, 1.0, _rueck) * (1.0 if gi >= 0.0 else -1.0); if gi != 0.0 and _rueck > 0.0: fx -= gi * smoothstep(0.0, 1.0, _rueck)
	var y := _yaw + gi + fx - _gier * .10; var ne := atan2(ho - zh, ab) + _frei.y; ne = clampf(ne, -.5, 1.35); var auge := Vector3(p.x, _y + zh, p.z); var ri3 := Basis.from_euler(Vector3(-ne, y, 0)) * Vector3(0, 0, 1); var pos := auge + ri3 * ab
	_kugel.radius = .11 if mode == "tief" else .20; pos = _frei_stellen(auge, _ueber_boden(auge, pos, float(c.luft), g), g); var bo := _boden(pos) + float(c.luft); if pos.y < bo and bo - pos.y < 3.0: pos.y = bo
	# Kein Platz (Hauswand im Ruecken): nicht in den Fahrer hinein, sondern ueber ihn hinauf
	var rest := pos.distance_to(auge); _hoch = lerpf(_hoch, smoothstep(1.75, .55, rest), 1.0 - exp(-g * 12.0)) if not _neu else smoothstep(1.75, .55, rest)
	if _hoch > .01: pos += Vector3.UP * _hoch_frei(pos, 1.55 * _hoch)
	# Blick: leicht in die Kurve hinein und nach vorn, Moped steht im unteren Drittel
	_fl = fl if _neu else _fl.lerp(fl, 1.0 - exp(-g * 9.0)).normalized(); fl = _fl      # ein Schlag am Bordstein darf den Blick nicht herumreissen
	var schau := auge + Vector3(fl.x, 0, fl.y) * (1.2 + 3.2 * t01) * float(c.vor) * clampf(cos(fx), 0.0, 1.0) + Vector3(-fl.y, 0, fl.x) * clampf(-_gier * .55, -1.1, 1.1) * float(c.vor) * clampf(cos(fx), 0.0, 1.0) + Vector3.UP * (.06 + .16 * t01) * float(c.vor)
	_roll = lerpf(_roll, clampf(float(st.lean), -.9, .9) * float(c.roll) * cos(fx) if not bool(st.crashed) else 0.0, 1.0 - exp(-g * 5.0)); cam.global_transform = Transform3D(Basis.looking_at(schau.lerp(auge - Vector3.UP * .30, _hoch) - pos, Vector3.UP) * Basis(Vector3.BACK, -_roll), pos)
	var base := _weit(false) * float(c.fov); _fov = lerpf(_fov, base + 11.0 * t01 * minf(1.0, .35 + float(c.vor)) + 9.0 * ni + float(cw[3]) * _whe, 1.0 - exp(-dt * (5.0 if ni > .1 else 2.6))); cam.fov = clampf(_fov + 4.5 * _kick + 16.0 * _hoch, 30.0, 105.0); cam.near = .06; _tiefe(0, 0, 0, 0, 0)
## Welche Strassenseite? Misst alle .12 s den Platz links und rechts (auch ein Stueck voraus), bleibt so lange es geht und wechselt hinten herum.
## Ist es auf beiden Seiten eng, rueckt die Kamera nach hinten (_eng 0..1). lieb = Lieblingsseite, sofort = ohne Schwenk uebernehmen
func _seite_waehlen(p: Vector3, g: float, lieb := 0.0, sofort := false) -> void:
	_platz_t -= g; var jetzt := _neu or sofort
	if jetzt or _platz_t <= 0.0:
		_platz_t = .12; var w := bike.get_world_3d(); var b := Basis(Vector3.UP, _yaw); var v := Vector3(_v.x, 0, _v.z)
		for i in 2:
			var s := -1.0 if i == 0 else 1.0; var m := 4.2
			for vor: float in [0.0, .45]:
				var a := p + Vector3.UP * .9 + v * vor; var e := a + b.x * s * 4.2; if w == null or w.direct_space_state == null: continue
				_rq.from = a; _rq.to = e; _rq.collision_mask = 2; var h := w.direct_space_state.intersect_ray(_rq); _rq.collision_mask = 3; if not h.is_empty(): m = minf(m, a.distance_to(h.position))
				m = minf(m, _busch(a, e) * 4.2)
			_platz[i] = m if jetzt else lerpf(_platz[i], m, .5)
	if _platz_t == .12:
		var w2 := bike.get_world_3d(); var a2 := p + Vector3.UP * .9; var e2 := a2 + Basis(Vector3.UP, _yaw).z * 4.2; var m2 := 4.2
		if w2 and w2.direct_space_state: _rq.from = a2; _rq.to = e2; _rq.collision_mask = 2; var h2 := w2.direct_space_state.intersect_ray(_rq); _rq.collision_mask = 3; m2 = minf(a2.distance_to(h2.position) if not h2.is_empty() else 4.2, _busch(a2, e2) * 4.2)
		_platz[2] = m2 if jetzt else lerpf(_platz[2], m2, .5)
	var hier: float = _platz[0] if _seit < 0.0 else _platz[1]; var dort: float = _platz[1] if _seit < 0.0 else _platz[0]; _seit_t = _seit_t + g if hier < 3.1 and dort > hier + .5 or _seit_t < 0.0 else 0.0
	if jetzt:
		if lieb != 0.0 and float(_platz[1 if lieb > 0.0 else 0]) > 2.9: _seit = lieb
		elif dort > hier + .5: _seit = -_seit
		_seit_w = _seit; _seit_v = 0.0; _seit_t = 0.0
	elif _seit_t > .25: _seit = -_seit; _seit_t = -1.4      # frisch gewechselt: erst mal bleiben
	var best := maxf(_platz[0], _platz[1]) if signf(_seit_w) == _seit else dort; var ziel := 1.0 - smoothstep(1.7, 2.9, best); _eng = ziel if jetzt else lerpf(_eng, ziel, 1.0 - exp(-g * 4.0))
	var z := _feder(_seit_w, _seit_v, _seit, .5, 1.0, g); _seit_w = z.x; _seit_v = z.y
## Boeschung oder Kuppe zwischen Moped und Kamera: anheben, bevor man dort ist (schaut .35 s voraus)
func _ueber_boden(a: Vector3, b: Vector3, luft: float, g: float) -> Vector3:
	var v := Vector3(_v.x, 0, _v.z) * .35; var steigt := _boden(a + v) - _boden(a); if absf(steigt) > 3.0: steigt = 0.0
	var fest := 0.0; var bald := 0.0
	for k: float in [.4, .7, 1.0]:
		var q := a.lerp(b, k); var h := (_boden(q) + luft + .04 - q.y) / k; if h > 0.0 and h < 3.0: fest = maxf(fest, h)
		q += v; h = (_boden(q) + luft + .04 - q.y - steigt) / k; if h > 0.0 and h < 3.0: bald = maxf(bald, h)
	bald = maxf(bald, fest); _heb = fest if _neu else lerpf(_heb, bald, 1.0 - exp(-g * (7.0 if bald > _heb else 2.4))); _heb = maxf(_heb, fest - .03); return b + Vector3.UP * _heb
## Wand, Hecke oder Auto zwischen Moped und Kamera: rechtzeitig heran (schaut .3 s voraus), langsam zurueck. Drei Fuehler, damit es an Ecken nicht springt
func _frei_stellen(a: Vector3, b: Vector3, g: float) -> Vector3:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return b
	var r3 := w.direct_space_state; _q.exclude = [bike.get_rid()] if bike is CollisionObject3D else []; var f := minf(_wurf(r3, a, b), _busch(a, b)); var v := Vector3(_v.x, 0, _v.z) * .3; var bald := f
	if v.length() > .4: bald = minf(_wurf(r3, a + v, b + v), _busch(a + v, b + v))
	var q := (b - a).cross(Vector3.UP).normalized() * .55
	_rq.collision_mask = 2
	for s: float in [-1.0, 1.0]: _rq.from = a; _rq.to = b + q * s; var r := r3.intersect_ray(_rq); if not r.is_empty(): bald = minf(bald, lerpf(1.0, a.distance_to(r.position) / a.distance_to(_rq.to), .55))
	_rq.collision_mask = 3; if _im_auto(r3, b): f = minf(f, .35)
	f = clampf(f, .14, 1.0); bald = clampf(minf(bald, f), .14, 1.0); _wand = f if _neu else lerpf(_wand, bald, 1.0 - exp(-g * (9.0 if bald < _wand else 2.2))); _wand = minf(_wand, f); return a + (b - a) * _wand
func _wurf(r3: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> float:
	_q.collision_mask = 2; _q.transform = Transform3D(Basis(), a); _q.motion = b - a; var h := r3.cast_motion(_q); var f: float = h[0] if h.size() > 0 else 1.0
	_rq.collision_mask = 1; _rq.from = a; _rq.to = b; var r := r3.intersect_ray(_rq); _rq.collision_mask = 3      # Boden nur, wenn er steil wie eine Mauer ist; Boeschungen erledigt _ueber_boden
	return f if r.is_empty() or (r.normal as Vector3).y > .35 else minf(f, a.distance_to(r.position) / maxf(a.distance_to(b), .01) - .06)
func _im_auto(r3: PhysicsDirectSpaceState3D, p: Vector3) -> bool: _aq.collision_mask = 8; _aq.transform = Transform3D(Basis(), p); return not r3.intersect_shape(_aq, 1).is_empty()
func _hoch_frei(p: Vector3, h: float) -> float:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return h
	_rq.from = p; _rq.to = p + Vector3.UP * (h + .2); var r := w.direct_space_state.intersect_ray(_rq); return h if r.is_empty() else maxf(p.distance_to(r.position) - .2, 0.0)
## Hecken und Buesche haben keine Kollision: Kaesten der nahen Pflanzen aus nature.gd merken (nur lesen) und wie eine Wand behandeln. Anteil 0..1 des freien Wegs
func _busch(a: Vector3, b: Vector3) -> float:
	if _bu_p.distance_squared_to(bike.global_position) > 9.0: _buesche_lesen(bike.global_position)
	var f := 1.0; var mi := (a + b) * .5; var weit := a.distance_to(b) * .5 + 1.6
	for q: Array in _bu:
		if (q[2] as Vector3).distance_squared_to(mi) > weit * weit: continue
		var i: Transform3D = q[0]; var k: AABB = q[1]; var la := i * a; if k.has_point(la): continue
		var lb := i * b; var h: Variant = k.intersects_segment(la, lb); if h != null: f = minf(f, la.distance_to(h) / maxf(la.distance_to(lb), .01) - .05)
	return maxf(f, 0.0)
func _buesche_lesen(p: Vector3) -> void:
	_bu_p = p; _bu.clear(); var n: Node = Game.world.sys.get("nature") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
	if n == null or n.get("ok") != true or not (n.get("_nah") is PackedFloat32Array and n.get("_idx") is PackedInt32Array and n.get("_start") is PackedInt32Array and n.get("_netz") is Array): return
	var d: PackedFloat32Array = n._nah; var ix: PackedInt32Array = n._idx; var st: PackedInt32Array = n._start; var weit := 9.5
	for z in range(clampi(int((p.z - weit + 2048.0) / 32.0), 0, 127), clampi(int((p.z + weit + 2048.0) / 32.0), 0, 127) + 1):
		for x in range(clampi(int((p.x - weit + 1536.0) / 32.0), 0, 95), clampi(int((p.x + weit + 1536.0) / 32.0), 0, 95) + 1):
			var c := z * 96 + x
			for e in range(st[c], st[c + 1]):
				var art := ix[e * 4 + 1]; var na := str(n._arten[art].name); if not (na.begins_with("hecke") or na.begins_with("busch")): continue
				var k: AABB = (n._netz[art][0] as Mesh).get_aabb(); k = AABB(k.position + k.size * Vector3(.06, 0, .06), k.size * Vector3(.88, .97, .88))
				for i in range(ix[e * 4 + 2], ix[e * 4 + 2] + ix[e * 4 + 3]):
					var o := i * 16; if absf(d[o + 3] - p.x) > weit or absf(d[o + 11] - p.z) > weit: continue
					var t := Transform3D(Vector3(d[o], d[o + 4], d[o + 8]), Vector3(d[o + 1], d[o + 5], d[o + 9]), Vector3(d[o + 2], d[o + 6], d[o + 10]), Vector3(d[o + 3], d[o + 7], d[o + 11])); _bu.append([t.affine_inverse(), k, t * k.get_center()])

# ---------------------------------------------------------------- Helm
## Augenhoehe im Moped: folgt dem Kopf des Fahrers (lehnt sich im Wheelie zurueck, duckt sich bei Tempo), aber traege, damit nichts zittert
var _tacho_n := 0.0
func _augen(ersatz: Vector3, g: float) -> Vector3:
	var ri: Variant = bike.get("rider")
	if not is_instance_valid(_skel) and is_instance_valid(ri): var l: Array = (ri as Node).find_children("*", "Skeleton3D", true, false); _skel = l[0] if not l.is_empty() else null; _skel_k = _skel.find_bone("head") if _skel else -1
	var ziel := ersatz; if is_instance_valid(_skel) and _skel_k >= 0 and _skel.is_inside_tree(): ziel = bike.global_transform.affine_inverse() * (_skel.global_transform * _skel.get_bone_global_pose(_skel_k)).origin + Vector3(0, .045, -.105)
	var neben: float = ri.schieben_k if is_instance_valid(ri) and ri.get("schieben_k") != null else 0.0      # schiebt das Moped: die Augen laufen links daneben mit
	if not ziel.is_finite() or ziel.distance_to(ersatz) > .6 + neben: ziel = ersatz
	ziel.x *= smoothstep(0.0, 1.0, neben); _auge = ziel if _neu or not _auge.is_finite() else _auge.lerp(ziel, 1.0 - exp(-g * 7.0)); return _auge
## So viel muss der Blick tiefer, damit der Tacho unten ins Bild kommt (haengt von Moped, Kopfhoehe und Sichtfeld ab)
func _tacho_nick(auge: Vector3, g: float) -> float:
	var m: Node3D = null; if bike.get("visual") and bike.visual.has_method("marker"): m = bike.visual.marker("speedo")
	var soll := 0.0; if m: var t: Vector3 = bike.global_transform.affine_inverse() * m.global_position; soll = clampf(atan2(auge.y - t.y, maxf(auge.z - t.z, .05)) - .285 - atan(.86 * tan(deg_to_rad(_fov * .5))), 0.0, .16)
	_tacho_n = soll if _neu else lerpf(_tacho_n, soll, 1.0 - exp(-g * 2.0)); return _tacho_n
func _helm(x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var m: Node3D = null; if bike.get("visual") and bike.visual.has_method("marker"): m = bike.visual.marker("cam_fp")
	var lo := _augen(bike.global_transform.affine_inverse() * m.global_position + Vector3(0, .13, -.08) if m else Vector3(0, 1.51, .11), g); var a := x.basis.inverse() * _acc; var ziel := Vector3(clampf(-a.x * .0035, -.05, .05), clampf(-a.y * .0030, -.055, .055), clampf(-a.z * .0060, -.08, .08)); if _neu: _kopf = ziel; _kopfv = Vector3.ZERO; _hb = x.basis.orthonormalized(); _fov = _weit(true)
	for i in 3: var r := _feder(_kopf[i], _kopfv[i], ziel[i], 2.6, .55, g); _kopf[i] = clampf(r.x, -.11, .11); _kopfv[i] = r.y
	# Blick haelt den Horizont halb, schaut in die Kurve
	var e := x.basis.orthonormalized().get_euler(EULER_ORDER_YXZ); var ruhig := bool(Game.settings.get("ruhiger_horizont", false)); var nick := e.x * (.30 if ruhig else .58) if absf(e.x) < 1.2 else e.x * .9; var roll := e.z * (.08 if ruhig else .5); if bool(st.airborne) and absf(e.x) > .6 or bool(st.crashed): nick = e.x; roll = e.z
	var sp := absf(float(st.speed)); var kurve := clampf(-float(st.lean) * .34 - float(st.steer) * .5 * clampf(1.0 - sp / 12.0, 0.0, 1.0), -.55, .55); var b := Basis.from_euler(Vector3(nick - .285 - _tacho_nick(lo, g) * (1.0 - _whe) + .11 * _whe + _kopfv.y * .02, e.y + kurve, roll), EULER_ORDER_YXZ); _hb = Basis(Quaternion(_hb.orthonormalized()).slerp(Quaternion(b), 1.0 - exp(-g * 14.0)))
	var dreh := clampf(_frei.x, -2.2, 2.2) * (1.0 - _rueck) + 2.75 * smoothstep(0.0, 1.0, _rueck); lo += Vector3(-.38 * signf(dreh), .07, -.06) * smoothstep(1.1, 2.3, absf(dreh)); if bike.get("has_passenger"): lo.z -= .03      # nach hinten: Kopf zur Seite, sonst schaut man in Jacke und Mitfahrerin
	cam.global_transform = Transform3D(_hb * Basis(Vector3.UP, dreh) * Basis(Vector3.RIGHT, -_frei.y * .8), x * (lo + _kopf + Vector3(0, .012, .05) * _kick)); _fov = lerpf(_fov, _weit(true) + 6.0 * clampf(sp / 28.0, 0.0, 1.0) + 8.0 * float(st.nitro), 1.0 - exp(-dt * 3.0)); cam.fov = _fov + 3.5 * _kick; cam.near = .035; _tiefe(0, 0, 0, 0, 0)

## Kamera am Lenker festgeschraubt: Tacho und Vorderrad im Bild, legt sich voll mit in die Kurve. Sitzt der Tacho tief hinter dem Lenker (Schwalbe, Star, Habicht), schaut sie von weiter oben darueber
func _lenker(x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var m: Node3D = null; if bike.get("visual") and bike.visual.has_method("marker"): m = bike.visual.marker("speedo")
	var lo := bike.global_transform.affine_inverse() * m.global_position if m else Vector3(0, .98, -.36); var tief := clampf((.955 - lo.y) / .065, 0.0, 1.0); lo = Vector3(0, lo.y + .20 + .09 * tief, lo.z + .33 - .06 * tief); var a := x.basis.inverse() * _acc; var ziel := Vector3(0, clampf(-a.y * .0011, -.022, .022), clampf(-a.z * .0016, -.02, .02)); if _neu: _kopf = ziel; _kopfv = Vector3.ZERO; _hb = x.basis.orthonormalized(); _fov = _weit(true) + 4.0
	for i in 3: var r := _feder(_kopf[i], _kopfv[i], ziel[i], 5.5, .42, g); _kopf[i] = clampf(r.x, -.04, .04); _kopfv[i] = r.y
	var b := x.basis.orthonormalized() * Basis.from_euler(Vector3(-.20 - .13 * tief + _kopfv.y * .035, -float(st.steer) * .42, 0)); _hb = Basis(Quaternion(_hb.orthonormalized()).slerp(Quaternion(b.orthonormalized()), 1.0 - exp(-g * 13.0))); var sp := absf(float(st.speed)); var hh := _hb
	if bool(Game.settings.get("ruhiger_horizont", false)) and not bool(st.airborne) and not bool(st.crashed): var e := _hb.get_euler(EULER_ORDER_YXZ); hh = Basis.from_euler(Vector3(e.x, e.y, e.z * .22), EULER_ORDER_YXZ)
	var dreh := _frei.x * (1.0 - _rueck) + PI * smoothstep(0.0, 1.0, _rueck); lo += Vector3(0, .15, -.36) * smoothstep(.7, 2.0, absf(wrapf(dreh, -PI, PI)))      # beim Umschauen vor den Lenker, sonst steckt die Kamera im Fahrer
	cam.global_transform = Transform3D(hh * Basis(Vector3.UP, dreh) * Basis(Vector3.RIGHT, -_frei.y * .8), x * (lo + _kopf)); _fov = lerpf(_fov, _weit(true) + 4.0 + 9.0 * clampf(sp / 28.0, 0.0, 1.0) + 8.0 * float(st.nitro), 1.0 - exp(-dt * 3.0)); cam.fov = _fov + 3.0 * _kick; cam.near = .035; _tiefe(0, 0, 0, 0, 0)

# ---------------------------------------------------------------- Kino: Streckenkameras, Mitfahrt, Umkreisen bei Tricks
func _kino(x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var p := x.origin + Vector3.UP * .75; var v: Vector3 = st.velocity; var sp := Vector2(v.x, v.z).length(); var trick := bool(st.airborne) and float(st.air_time) > .3 or bool(st.crashed); var neu := _k.is_empty() or _neu; var war := not _k.is_empty() and str(_k.art) == "hinten"
	if not neu and _k.art == "hinten":                # kein Platz fuer Kino: so lange von hinten zuschauen
		_k.t += dt; if _k.t < 3.0 or sp < 1.5 and _k.t < 12.0: _verfolger(x, st, g, dt); return
		neu = true
	if not neu:
		_k.t += dt; var d := cam.global_position.distance_to(p); if _k.art == "strecke": neu = d > float(_k.max) and _k.t > 1.2 or _k.t > 9.0 or (_verdeckt(cam.global_position, p) and _zaehle(g)) or (sp < 1.5 and _k.t > 4.0)
		else: neu = _k.t > float(_k.dauer) or (_k.art == "seite" and _verdeckt(cam.global_position, p) and _zaehle(g))
		if trick and _k.art == "strecke" and d > 14.0 and _k.t > .8: neu = true
	if neu: _kino_neu(p, x, v, sp, trick)
	if _k.art == "hinten": _neu = _neu or not war; _verfolger(x, st, g, dt); return
	var pos: Vector3 = _k.pos; var ziel := p + v * .06; var d2 := 5.0; var fz := 40.0
	match _k.art:
		"strecke": pos += (_k.fahrt as Vector3) * float(_k.t); fz = rad_to_deg(2.0 * atan(float(_k.gross) / maxf(pos.distance_to(p), .5)))
		"kreis": _k.w += dt * float(_k.tempo); pos = p + Vector3(cos(_k.w) * _k.r, float(_k.h), sin(_k.w) * _k.r); fz = 46.0
		"seite": _k.gier = lerp_angle(float(_k.get("gier", _flach(x).basis.get_euler().y)), atan2(-v.x, -v.z) if sp > 2.5 else _flach(x).basis.get_euler().y, 1.0 - exp(-g * 5.0)); var b := Basis(Vector3.UP, float(_k.gier)); pos = p + b * (_k.weg as Vector3) + b * Vector3(0, 0, -1.0) * sin(_k.t * .5) * .5; fz = float(_k.fov)
	var bo := _boden(pos) + .22; pos.y = maxf(pos.y, bo) if bo - pos.y < 6.0 else pos.y; if _k.art != "strecke": _k.weich = pos - p if neu or not _k.has("weich") else (_k.weich as Vector3).lerp(pos - p, 1.0 - exp(-g * 12.0)); pos = _frei_stellen(p, p + (_k.weich as Vector3), g); if _wand < .62: _k.zeng = float(_k.get("zeng", 0.0)) + g; if float(_k.zeng) > .5 or _wand < .3: _k = {art = "hinten", t = 0.0, pos = p}; _neu = true; _verfolger(x, st, g, dt); return
	var u := Vector2(_rausch.get_noise_2d(_t * .55, 3.0), _rausch.get_noise_2d(_t * .55, 91.0)) * .018; _blick = _blick.lerp(u, .2); var bs := Basis.looking_at(ziel - pos, Vector3.UP) * Basis.from_euler(Vector3(_blick.y, _blick.x, _blick.x * .5)); if not neu and _k.art == "strecke": bs = Basis(Quaternion(cam.global_basis.orthonormalized()).slerp(Quaternion(bs.orthonormalized()), 1.0 - exp(-g * 13.0)))
	cam.global_transform = Transform3D(bs, pos); cam.near = .06; fz = clampf(fz, 9.0, 58.0); _fov = fz if neu else lerpf(_fov, fz, 1.0 - exp(-dt * 4.0)); cam.fov = _fov; d2 = pos.distance_to(p); var tele := clampf(1.0 - _fov / 58.0, 0.0, 1.0); _tiefe(d2 + 2.0 + d2 * .12, 6.0 + d2 * 1.6, maxf(d2 * .55 - .8, 0.0), d2 * .35, .015 + .055 * tele)
func _zaehle(g: float) -> bool: _k.zu = float(_k.get("zu", 0.0)) + g; return _k.zu > .55
func _verdeckt(a: Vector3, b: Vector3) -> bool:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return false
	_rq.from = a; _rq.to = b; var r := not w.direct_space_state.intersect_ray(_rq).is_empty() or _busch(b, a) < .97 or _im_auto(w.direct_space_state, a); if not r: _k.zu = 0.0
	return r
func _kino_neu(p: Vector3, x: Transform3D, v: Vector3, sp: float, trick: bool) -> void:
	if trick or sp < 1.5:
		_k = {art = "kreis", t = 0.0, w = _r.randf() * TAU, tempo = (.9 if trick else .22) * (1.0 if _r.randf() > .5 else -1.0), r = _r.randf_range(3.4, 4.8), h = _r.randf_range(-.35, .8), dauer = 2.2 if trick else 11.0, pos = p}
		if not trick and not _rundum(p, 3.0): _k = {art = "hinten", t = 0.0, pos = p}
		return
	var vor := v.normalized(); var sei := vor.cross(Vector3.UP).normalized(); var erst := _k_erst; _k_erst = false      # nach dem Umschalten zuerst eine Mitfahrt: kein harter Sprung
	if erst or _r.randf() < .36:
		var s := 1.0 if _r.randf() > .5 else -1.0; if erst and cam: var q := _flach(x).affine_inverse() * cam.global_position; s = signf(q.x) if absf(q.x) > .4 else s      # auf der Seite bleiben, auf der die Kamera schon ist
		var wahl: Array = [[Vector3(s * 2.3, -.25, -.7), 44.0], [Vector3(s * 1.5, -.42, 1.7), 50.0], [Vector3(s * .9, .1, -2.6), 42.0], [Vector3(s * 3.4, .9, .6), 38.0]][_r.randi() % 4]; _k = {art = "seite", t = 0.0, weg = wahl[0], fov = wahl[1], dauer = _r.randf_range(3.5, 6.0), pos = p}
		if not _verdeckt(p + Basis(Vector3.UP, atan2(-v.x, -v.z)) * (wahl[0] as Vector3), p): return
		if erst: _k = {art = "hinten", t = 0.0, pos = p}; return
	for i in 14:
		var w := clampf(sp * _r.randf_range(1.1, 2.1), 9.0, 46.0); var q := p + vor * w; var ri := Geo.road_near(Vector2(q.x, q.z), 26.0); var br := 3.2
		if not ri.is_empty(): q = Vector3(ri.pos.x, q.y, ri.pos.y); br = 3.4
		var s := 1.0 if _r.randf() > .5 else -1.0; var ho: float = [.28, .55, 1.5, 3.8][_r.randi() % 4]; q += sei * s * (br + _r.randf_range(.3, 4.5)); q.y = _boden(q) + ho; if absf(q.y - p.y) > 14.0: continue
		_k = {art = "strecke", t = 0.0, pos = q, max = maxf(w * 1.35, 24.0), gross = _r.randf_range(1.2, 2.5), fahrt = vor * _r.randf_range(-.4, .8) + Vector3.UP * _r.randf_range(-.03, .10)}; if _platz_da(q) and not _verdeckt(q, p): return
	_k = {art = "hinten", t = 0.0, pos = p}

## Ist ringsum so viel Platz?
func _rundum(p: Vector3, m: float) -> bool:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return true
	for i in 6: _rq.from = p; _rq.to = p + Basis(Vector3.UP, i * TAU / 6.0).z * m; if not w.direct_space_state.intersect_ray(_rq).is_empty(): return false
	return true
func _platz_da(p: Vector3) -> bool:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return true
	_aq.collision_mask = 11; _aq.transform = Transform3D(Basis(), p); return w.direct_space_state.intersect_shape(_aq, 1).is_empty()

# ---------------------------------------------------------------- Ruetteln
func _ruetteln(st: Variant, sp: float, dt: float) -> void:
	var stark := float(Game.settings.get("shake", .7)); if stark <= .01: return
	var rau: float = {cobble = .55, gravel = .42, dirt = .34, forest = .42, grass = .30, asphalt = .07, concrete = .09}.get(str(st.surface_r), .1) if bool(st.contact_r) else 0.0
	_rau = lerpf(_rau, rau, 1.0 - exp(-dt * 6.0)); rau = _rau; _trau = lerpf(_trau, _trauma, 1.0 - exp(-dt * (24.0 if _trauma > _trau else 60.0)))
	var k := {helm = .55, lenker = 1.25, kino = .12, nah = .8, tief = .95, seite = .22}.get(mode, .62) as float; var s := (_trau * _trau + rau * clampf(sp / 16.0, 0.0, 1.0) * .10 + pow(clampf(sp / 30.0, 0.0, 1.2), 3.0) * .035 + float(st.nitro) * .05) * stark * k; if s < .0008: return
	var t := _t * 13.0; var n := func(i: float) -> float: return _rausch.get_noise_2d(t, i * 57.0) * 1.6
	cam.global_transform = Transform3D(cam.global_basis * Basis.from_euler(Vector3(n.call(1.0) * .060, n.call(2.0) * .045, n.call(3.0) * .060) * s), cam.global_position + cam.global_basis * Vector3(n.call(4.0), n.call(5.0), 0.0) * s * .11); if dt < 0.0: pass

## Schaerfentiefe ueber die gemeinsame Belichtung. staerke 0 = aus
func _tiefe(fern: float, fern_weich: float, nah: float, nah_weich: float, staerke: float) -> void:
	var s := _sky(); if s == null or not s.has_method("attribute"): return
	var a: CameraAttributesPractical = s.attribute(); var an := staerke > .002 and str(s.preset) != "niedrig"; if a.dof_blur_far_enabled != an: a.dof_blur_far_enabled = an; a.dof_blur_near_enabled = an
	if an: a.dof_blur_far_distance = fern; a.dof_blur_far_transition = fern_weich; a.dof_blur_near_distance = nah; a.dof_blur_near_transition = maxf(nah_weich, .05); a.dof_blur_amount = staerke

# ---------------------------------------------------------------- Fotomodus
func foto(an: bool) -> void:
	if an == _foto or bike == null: return
	_foto = an; var p := _post(); var s := _sky()
	if an:
		_f_pause = get_tree().paused; if not _online(): get_tree().paused = true
		_f_maus = Input.mouse_mode; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; _kopf_weg(false); _f_pos = cam.global_position; _f_dreh = cam.global_basis.get_euler(EULER_ORDER_YXZ); _f_fov = clampf(cam.fov, 14.0, 80.0); _f_v = Vector3.ZERO; _f_blende = .35; _f_auto = true; _f_weg = 6.0; if p: p.setze("scharf", 1.0)
		if s: RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true); RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
		_f_hud = []; for n in get_tree().get_nodes_in_group("hud"): if n.get("visible") == true: n.visible = false; _f_hud.append(n)
		_ui_bauen()
	else:
		if not _online(): get_tree().paused = _f_pause
		Input.mouse_mode = _f_maus; _kopf_weg(mode == "helm"); _neu = true; if p: p.setze("scharf", 0.0)
		RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_MEDIUM, false); if _f_ui: _f_ui.queue_free(); _f_ui = null
		for n in _f_hud: if is_instance_valid(n): n.visible = true
	foto_modus.emit(an)
func _foto_eingabe(e: InputEvent) -> void:
	var e2 := false
	if e is InputEventMouseMotion: _f_dreh.y -= e.relative.x * .0022 * _f_fov / 55.0; _f_dreh.x = clampf(_f_dreh.x - e.relative.y * .0022 * _f_fov / 55.0, -1.5, 1.5); e2 = true
	elif e is InputEventMouseButton and e.pressed:
		e2 = true
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: _f_fov = maxf(_f_fov * .94, 8.0)
			MOUSE_BUTTON_WHEEL_DOWN: _f_fov = minf(_f_fov * 1.06, 100.0)
			MOUSE_BUTTON_LEFT: _bild_speichern()
			MOUSE_BUTTON_RIGHT: _f_auto = not _f_auto
			_: e2 = false
	elif e.is_action_pressed("foto") or e.is_action_pressed("pause"): foto(false); e2 = true
	elif e is InputEventKey and e.pressed:
		e2 = true
		match e.physical_keycode:
			KEY_ENTER, KEY_SPACE: _bild_speichern()
			KEY_F: _f_blende = 0.0 if _f_blende > .9 else _f_blende + .25
			KEY_TAB: _f_weg = 0.0 if _f_weg > 0.0 else 9999.0
			_: e2 = false
	elif e is InputEventJoypadButton and e.pressed:
		e2 = true
		match e.button_index:
			JOY_BUTTON_A: _bild_speichern()
			JOY_BUTTON_X: _f_blende = 0.0 if _f_blende > .9 else _f_blende + .25
			JOY_BUTTON_B: foto(false)
			_: e2 = false
	if e2: get_viewport().set_input_as_handled()
func _taste(k: Key) -> float: return 1.0 if Input.is_physical_key_pressed(k) else 0.0
func _foto_bild(dt: float) -> void:
	var w := Vector3(_taste(KEY_D) - _taste(KEY_A), _taste(KEY_E) - _taste(KEY_Q), _taste(KEY_S) - _taste(KEY_W)) + Vector3(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)); if w.length() < .2: w = Vector3.ZERO
	var r := _stick(); _f_dreh.y -= r.x * dt * 1.6; _f_dreh.x = clampf(_f_dreh.x - r.y * dt * 1.2, -1.5, 1.5); _f_dreh.z = clampf(_f_dreh.z + (_taste(KEY_X) - _taste(KEY_Y) - _taste(KEY_Z)) * dt * .6, -1.2, 1.2)
	var b := Basis.from_euler(_f_dreh, EULER_ORDER_YXZ); _f_v = _f_v.lerp(b * w * (9.0 if Input.is_physical_key_pressed(KEY_SHIFT) else (.5 if Input.is_physical_key_pressed(KEY_CTRL) else 2.4)), 1.0 - exp(-dt * 7.0)); _f_pos += _f_v * dt
	var o := bike.global_position; if _f_pos.distance_to(o) > 60.0: _f_pos = o + (_f_pos - o).normalized() * 60.0
	_f_pos.y = maxf(_f_pos.y, _boden(_f_pos) + .06) if absf(_boden(_f_pos) - _f_pos.y) < 6.0 else _f_pos.y; cam.global_transform = Transform3D(b, _f_pos); cam.fov = _f_fov; cam.near = .03; _f_fokus = _fokus() if _f_auto else _f_fokus; _tiefe(_f_fokus + .5 + _f_fokus * .08, .6 + _f_fokus * 1.1, maxf(_f_fokus * .72 - .35, .02), _f_fokus * .3, _f_blende * .16)
	_f_weg -= dt; if _f_ui: _f_ui.visible = _f_weg > 0.0; _f_zeile.text = "Blickwinkel %d°    Unschärfe %d %%    Schärfe %s m%s" % [roundi(_f_fov), roundi(_f_blende * 100.0), ("%.1f" % _f_fokus).replace(".", ","), "" if _f_auto else "  (fest)"]
func _fokus() -> float:
	var a := bike.global_position + Vector3.UP * .75; var l := (a - _f_pos); var d := l.normalized().dot(-cam.global_basis.z); if d > cos(deg_to_rad(_f_fov * .55)): return maxf(l.length(), .3)
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return _f_fokus
	_rq.from = _f_pos; _rq.to = _f_pos - cam.global_basis.z * 200.0; var r := w.direct_space_state.intersect_ray(_rq); return _f_pos.distance_to(r.position) if not r.is_empty() else 60.0
func _bild_speichern() -> void:
	var an := _f_ui.visible if _f_ui else false; if _f_ui: _f_ui.visible = false
	await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw; DirAccess.make_dir_recursive_absolute("user://fotos"); var z := Time.get_datetime_dict_from_system(); var pf := "user://fotos/heimsheim_%04d%02d%02d_%02d%02d%02d.png" % [z.year, z.month, z.day, z.hour, z.minute, z.second]; var im := get_viewport().get_texture().get_image(); if im: im.save_png(pf)
	if _f_ui: _f_ui.visible = an
	foto_gemacht.emit(pf); Events.toast.emit("Foto gespeichert", ProjectSettings.globalize_path(pf), "ok")
func _ui_bauen() -> void:
	_f_ui = CanvasLayer.new(); _f_ui.layer = 40; add_child(_f_ui); var pa := PanelContainer.new(); var sb := StyleBoxFlat.new(); sb.bg_color = Color(.055, .06, .07, .82); sb.set_corner_radius_all(14); sb.content_margin_left = 22; sb.content_margin_right = 22; sb.content_margin_top = 14; sb.content_margin_bottom = 14; sb.border_color = Color(1, 1, 1, .08); sb.set_border_width_all(1); pa.add_theme_stylebox_override("panel", sb)
	pa.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 28); pa.grow_horizontal = Control.GROW_DIRECTION_BOTH; pa.grow_vertical = Control.GROW_DIRECTION_BEGIN; _f_ui.add_child(pa); var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 6); pa.add_child(v)
	for z: Array in [["Fotomodus", 20, Color(1, 1, 1)], ["", 14, Color(1, .74, .30)], ["Maus: umsehen   ·   W A S D: fliegen   ·   E / Q: hoch, runter   ·   Umschalt: schneller   ·   X / Y: kippen", 14, Color(.80, .82, .86)], ["Mausrad: Zoom   ·   F: Unschärfe   ·   Rechtsklick: Schärfe festhalten   ·   Linksklick: Foto   ·   Tab: Hilfe aus   ·   P: zurück", 14, Color(.80, .82, .86)]]:
		var l := Label.new(); l.text = z[0]; l.add_theme_font_size_override("font_size", z[1]); l.add_theme_color_override("font_color", z[2]); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(l); if z[1] == 14 and z[0] == "": _f_zeile = l
	_f_weg = 8.0
