extends Node
## REGIE: eine Kamera fuer Szenen (Festnahme, Mission, Einbauen, Kasse). Immer nur einer hat sie, der Wichtigere nimmt sie dem anderen weg. Am Ende geht sie weich an die Spielkamera zurueck.
##   Regie.hole() -> Node · kamera_an(besitzer, {balken, sperre, vorrang}) -> bool · einstellung({von, nach, auf, mm, sek, hand, schaerfe}) · kamera_aus(besitzer, sek) · laeuft(nr) · genommen(besitzer)
##   von/nach = wo die Kamera steht, auf = wohin sie schaut: Transform3D | Vector3 | {an: Node3D, knochen: "", versatz: Vector3}. Ein Transform3D bei von/nach ohne auf gibt auch die Richtung vor.
##   Vorrang: Festnahme und Kontrolle 80, Mission 70, Kasse und Saeule 50, Einbauen und Garage 40. Gleich wichtig heisst: Der Erste behaelt sie.
## Verschwindet der Besitzer, kommt das Menue oder wird man weit versetzt, ist die Spielkamera sofort wieder da: nie ein schwarzes Bild, nie Balken ohne Szene
signal genommen(besitzer: Node)
const GRUPPE := &"regie"
var _wer: Node = null; var _opt := {}; var _kam: Camera3D; var _alt: Camera3D; var _alt_spiel: Camera3D
var _e := {}; var _t := 0.0; var _wahr := {}; var _zu := -1.0; var _zu_d := .35; var _zu_x := Transform3D(); var _zu_f := 60.0
var _ebene: CanvasLayer; var _ob: ColorRect; var _un: ColorRect; var _balken := 0.0; var _gesperrt: Node3D = null; var _uhr := 0.0; var _wand := 0.0

static func hole() -> Node:
	var b := Engine.get_main_loop() as SceneTree; var n := b.get_first_node_in_group(GRUPPE)
	if n == null or n.is_queued_for_deletion(): n = (load("res://scripts/szene/regie.gd") as GDScript).new(); n.name = "Regie"; n.add_to_group(GRUPPE); b.root.add_child(n)
	return n
func _ready() -> void: process_priority = 90          # nach Moped, Figur und Spielkamera
func laeuft(nr := 0) -> bool: return _wer != null and (nr <= 0 or int(_opt.get("vorrang", 50)) >= nr)
func besitzer() -> Node: return _wer
func kamera() -> Camera3D: return _kam

func kamera_an(wer: Node, opt := {}) -> bool:
	if not is_instance_valid(wer) or not wer.is_inside_tree() or Game.in_menu: return false
	var o := {balken = false, sperre = true, f_kurz = false, vorrang = 50}; o.merge(opt, true)
	if _wer != null and _wer != wer:
		if int(o.vorrang) <= int(_opt.vorrang): return false
		var weg := _wer; _loese(); _opt = o; _wer = wer; genommen.emit(weg)
	else: _wer = wer; _opt = o
	if not wer.tree_exiting.is_connected(_fort): wer.tree_exiting.connect(_fort.bind(wer))
	_zu = -1.0; if _kam == null: _baue()
	_sperren(bool(o.sperre)); return true
func _baue() -> void:
	_alt = get_viewport().get_camera_3d(); _alt_spiel = Game.camera
	_kam = Camera3D.new(); _kam.name = "RegieKamera"; _kam.top_level = true; _kam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _kam.near = .05
	if is_instance_valid(_alt): _kam.far = _alt.far; _kam.environment = _alt.environment; _kam.cull_mask = _alt.cull_mask; _kam.fov = _alt.fov; _kam.attributes = _alt.attributes
	add_child(_kam); _kam.global_transform = _alt.global_transform if is_instance_valid(_alt) else Transform3D(); _kam.make_current(); Game.camera = _kam; _e = {}; _wand = 0.0

## Neue Einstellung: ohne "von" faehrt die Kamera weich von da los, wo sie gerade ist, mit "von" ist es ein Schnitt
func einstellung(e: Dictionary) -> void:
	if _kam == null: return
	_e = e.duplicate(); _t = 0.0; _wahr = {x = _kam.global_transform, f = _kam.fov}
	if e.has("von"): _bild(0.0); _wand = 0.0
func fertig() -> bool: return _e.is_empty() or _t >= float(_e.get("sek", 2.0))

## Ort in der Welt. Knochen: Figuren mit P/bi (bike/rider.gd) oder ein Skeleton3D darunter
static func _punkt(v: Variant) -> Vector3:
	if v is Vector3: return v
	if v is Transform3D: return v.origin
	if v is Dictionary:
		var n: Variant = v.get("an"); var ver: Vector3 = v.get("versatz", Vector3.ZERO); if not is_instance_valid(n) or not n is Node3D or not (n as Node3D).is_inside_tree(): return Vector3.INF
		var x: Transform3D = (n as Node3D).get_global_transform_interpolated() if (n as Node3D).is_physics_interpolated_and_enabled() else (n as Node3D).global_transform; var k := str(v.get("knochen", ""))
		if k != "":
			var bi: Variant = n.get("bi"); var p: Variant = n.get("P")
			if bi is Dictionary and bi.has(k) and p is PackedVector3Array and int(bi[k]) < (p as PackedVector3Array).size(): return x * ((p as PackedVector3Array)[int(bi[k])]) + x.basis.orthonormalized() * ver
			var s: Variant = (n as Node3D).find_child("Skeleton3D", true, false); if s is Skeleton3D and (s as Skeleton3D).find_bone(k) >= 0: return (s as Skeleton3D).global_transform * (s as Skeleton3D).get_bone_global_pose((s as Skeleton3D).find_bone(k)).origin + x.basis.orthonormalized() * ver
		return x.origin + x.basis.orthonormalized() * ver
	return Vector3.INF
static func _mm(mm: float) -> float: return rad_to_deg(2.0 * atan(12.0 / maxf(mm, 8.0)))
func _bild(dt: float) -> void:
	if _e.is_empty(): return
	_t += dt; var u := clampf(_t / maxf(float(_e.get("sek", 2.0)), .001), 0.0, 1.0); u = u * u * (3.0 - 2.0 * u); var a := _punkt(_e.get("von")); var b := _punkt(_e.get("nach", _e.get("von"))); var war: Transform3D = _wahr.x
	var schnitt := _e.has("von"); if not a.is_finite(): a = war.origin
	if not b.is_finite(): b = a
	var o := a.lerp(b, u); var z := _punkt(_e.get("auf")); var q: Quaternion
	if z.is_finite() and z.distance_to(o) > .05: q = Basis.looking_at(z - o, Vector3.UP if absf((z - o).normalized().y) < .985 else Vector3.FORWARD).get_rotation_quaternion()
	else:
		var qa: Quaternion = (_e.von as Transform3D).basis.get_rotation_quaternion() if _e.get("von") is Transform3D else war.basis.orthonormalized().get_rotation_quaternion(); q = qa.slerp((_e.nach as Transform3D).basis.get_rotation_quaternion(), u) if _e.get("nach") is Transform3D else qa
	if not schnitt: q = war.basis.orthonormalized().get_rotation_quaternion().slerp(q, u)
	if z.is_finite() and bool(_e.get("wand", true)): o = _frei(z, o, dt)
	var ha := float(_e.get("hand", 0.0)); if ha > 0.0: _uhr += dt; q = q * Quaternion.from_euler(Vector3(sin(_uhr * 1.7) + .6 * sin(_uhr * 3.1 + 1.0), sin(_uhr * 1.3 + 2.0) + .5 * sin(_uhr * 2.7), .6 * sin(_uhr * .9)) * .006 * ha)
	_kam.global_transform = Transform3D(Basis(q), o); var f := _mm(float(_e.get("mm", 35.0))); _kam.fov = f if schnitt else lerpf(float(_wahr.f), f, u); _tiefe(float(_e.get("schaerfe", 0.0)))
## Steht eine Wand zwischen Kamera und Ziel, rueckt die Kamera davor
func _frei(z: Vector3, o: Vector3, dt: float) -> Vector3:
	var w := _kam.get_world_3d(); if w == null: return o
	var f := PhysicsRayQueryParameters3D.create(z, o, 3); f.hit_from_inside = false; var h := w.direct_space_state.intersect_ray(f); var weg := 0.0
	if h.size(): weg = clampf(1.0 - ((h.position as Vector3).distance_to(z) - .18) / maxf(o.distance_to(z), .01), 0.0, .92)
	_wand = weg if weg > _wand or dt <= 0.0 else lerpf(_wand, weg, 1.0 - exp(-dt * 4.0)); return o.lerp(z, _wand)
func _tiefe(m: float) -> void:
	if m <= 0.0 or str(Game.settings.get("preset", "hoch")) == "niedrig":
		if _kam.has_meta("tiefe"): _kam.attributes = _alt.attributes if is_instance_valid(_alt) else null; _kam.remove_meta("tiefe")
		return
	var at: CameraAttributesPractical = _kam.attributes if _kam.has_meta("tiefe") else CameraAttributesPractical.new(); at.dof_blur_far_enabled = true; at.dof_blur_far_distance = m; at.dof_blur_far_transition = m * .8; at.dof_blur_amount = .05; _kam.attributes = at; _kam.set_meta("tiefe", true)

func kamera_aus(wer: Node, sek := .35) -> void:
	if wer != _wer or _wer == null: return
	_loese(); if _kam == null: return
	_zu_d = maxf(sek, .001); _zu = 0.0; _zu_x = _kam.global_transform; _zu_f = _kam.fov; if sek <= 0.0: _ende()
func _loese() -> void:
	if is_instance_valid(_wer) and _wer.tree_exiting.is_connected(_fort): _wer.tree_exiting.disconnect(_fort)
	_wer = null; _opt = {}; _e = {}; _sperren(false)
func _fort(wer: Node) -> void: if wer == _wer: _loese(); _zu = 0.0; _zu_d = .35; if _kam and _kam.is_inside_tree(): _zu_x = _kam.global_transform; _zu_f = _kam.fov
func _ende() -> void:
	_zu = -1.0; if _kam == null: return
	var ziel := _spielkamera(); if _kam.current and is_instance_valid(ziel): ziel.make_current()
	if Game.camera == _kam: Game.camera = _alt_spiel if is_instance_valid(_alt_spiel) else ziel
	_kam.queue_free(); _kam = null; _alt = null; _alt_spiel = null
func _spielkamera() -> Camera3D: return _alt if is_instance_valid(_alt) and _alt.is_inside_tree() else null
## Tasten des Mopeds sperren. War schon jemand anders dran, bleibt es dessen Sache
func _sperren(an: bool) -> void:
	if an and _gesperrt == null and is_instance_valid(Game.player) and Game.player.get("input_enabled") == true: _gesperrt = Game.player; _gesperrt.set_input_enabled(false)
	elif not an and is_instance_valid(_gesperrt): _gesperrt.set_input_enabled(true)
	if not an: _gesperrt = null
func _process(dt: float) -> void:
	if _wer != null and not is_instance_valid(_wer): _wer = null; _loese(); _zu = 0.0
	if Game.in_menu and _wer: var w := _wer; _loese(); genommen.emit(w)
	if Game.in_menu and _kam: _balken = 0.0; _streifen(); _ende(); return
	if _kam and not is_instance_valid(_spielkamera()) and _wer == null: _ende()
	if _kam:
		if _wer:
			_bild(dt)
			if not _kam.current: _kam.make_current()
		elif _zu >= 0.0:
			_zu += dt / _zu_d; var z := _spielkamera(); if _zu >= 1.0 or z == null or z.global_position.distance_to(_zu_x.origin) > 40.0: _ende()
			else: var u := _zu * _zu * (3.0 - 2.0 * _zu); _kam.global_transform = Transform3D(Basis(_zu_x.basis.orthonormalized().get_rotation_quaternion().slerp(z.global_basis.orthonormalized().get_rotation_quaternion(), u)), _zu_x.origin.lerp(z.global_position, u)); _kam.fov = lerpf(_zu_f, z.fov, u)
	var soll := 1.0 if _wer != null and bool(_opt.get("balken", false)) else 0.0
	if _balken != soll: _balken = move_toward(_balken, soll, dt * 3.2); _streifen()
func _streifen() -> void:
	if _balken <= 0.0:
		if _ebene: _ebene.queue_free(); _ebene = null
		return
	if _ebene == null:
		_ebene = CanvasLayer.new(); _ebene.layer = 40; add_child(_ebene)
		_ob = _leiste(Control.PRESET_TOP_WIDE); _un = _leiste(Control.PRESET_BOTTOM_WIDE)
	var h := get_viewport().get_visible_rect().size.y * .105 * smoothstep(0.0, 1.0, _balken); _ob.offset_bottom = h; _un.offset_top = -h
func _leiste(wo: int) -> ColorRect: var c := ColorRect.new(); c.color = Color(.012, .012, .014); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.set_anchors_preset(wo); _ebene.add_child(c); return c
func _exit_tree() -> void: _sperren(false)
