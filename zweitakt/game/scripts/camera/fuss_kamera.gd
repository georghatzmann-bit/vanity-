extends Node
## KAMERA ZU FUSS. Haengt unter camera_rig.gd und uebernimmt das Auge, solange der Spieler zu Fuss ist (Game.zu_fuss()).
##   bild(rig, dt) -> bool       true = dieses Bild gehoert der Fusskamera · eingabe(rig, e) -> bool · schnitt()
## Von aussen: ruhig, naeher als beim Fahren, ueber die rechte Schulter. Taste Kamera (kurz): durch die eigenen Augen und zurueck.
## Sie haengt an einer weichen Feder: beim Losrennen laeuft er ihr ein Stueck voraus, beim Anhalten holt sie auf. Schritte und Spruenge wackeln nicht mit.
## Maus und rechter Stick drehen frei. Ohne Maus dreht sie sich beim Laufen langsam von selbst hinter die Figur.
const ABST := 2.75; const HOCH := 1.48; const SCHULTER := .40
var ich := false                          ## durch die eigenen Augen
var _an := false; var _yaw := 0.0; var _nick := .10; var _ziel := Vector3.ZERO; var _ab := ABST; var _hand := 0.0; var _ueb := 0.0; var _ueb_d := .7; var _ueb_x := Transform3D(); var _ueb_f := 60.0; var _neu := false; var _kopf := Vector3.ZERO; var _kp := Vector3.INF; var _taste := -1.0; var _fov := 60.0; var _wipp := 0.0; var _zv := Vector3.ZERO; var _dw := 0.0
var _st := 0.0                            ## 0..1: er stuerzt, liegt oder steht gerade auf: Auge tiefer und weiter weg, damit man den ganzen Sturz sieht. Geht weich hinein und hinaus
var _q := PhysicsShapeQueryParameters3D.new(); var _rq := PhysicsRayQueryParameters3D.new()
func _init() -> void:
	name = "FussKamera"; add_to_group("kamera_zufuss"); var k := SphereShape3D.new(); k.radius = .18; _q.shape = k; _q.collision_mask = 3; _rq.collision_mask = 3
func schnitt() -> void: _neu = true; _ueb = 0.0
func eingabe(rig: Node, e: InputEvent) -> bool:
	if not _an: return false
	if e.is_action_pressed("kamera") and not e.is_echo(): _taste = 0.0; get_viewport().set_input_as_handled(); return true
	if e.is_action_released("kamera"):
		if _taste >= 0.0: _wechsel(rig)
		_taste = -1.0; get_viewport().set_input_as_handled(); return true
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or e.button_mask & MOUSE_BUTTON_MASK_RIGHT: var w: Vector2 = e.screen_relative * .0030 * rig._empf(); _drehe(-w.x, w.y * (-1.0 if bool(Game.settings.get("kamera_umkehren", false)) else 1.0)); _hand = 1.6
		return true
	if e is InputEventKey and e.pressed and e.physical_keycode >= KEY_F1 and e.physical_keycode <= KEY_F7 and not (e.alt_pressed or e.ctrl_pressed):
		if (e.physical_keycode - KEY_F1 in [4, 5]) != ich: _wechsel(rig)
		return true
	return false
func _wechsel(rig: Node) -> void: ich = not ich; _ueb = 0.0; _kopf_weg(ich); if not ich: _ab = .8
func _drehe(a: float, h: float) -> void: _yaw = wrapf(_yaw + a, -PI, PI); _nick = clampf(_nick + h, -1.15, 1.25)
func _kopf_weg(an: bool) -> void: _quer = false; var f := Game.fuss; if is_instance_valid(f) and is_instance_valid(f.r): f.r.first_person(an); f.r.arme_weg(false)
## Laeuft er weiter als 75 Grad neben dem Blick (A, D, S), waeren Schulter und Ellbogen von oben im Bild. Wer nach unten schaut, sieht seinen Koerper ganz
var _quer := false
func _arme(f: Node3D, an: bool) -> void:
	if an != _quer and is_instance_valid(f.r): _quer = an; f.r.arme_weg(an)
func _start(rig: Node, f: Node3D) -> void:
	_an = true; var x: Transform3D = rig.cam.global_transform; ich = rig.mode in ["helm", "lenker"]; _ab = ABST; var d := f.global_position - x.origin; var v := -x.basis.z; if Vector2(v.x, v.z).length() < .1: v = Basis(Vector3.UP, f.gier) * Vector3.FORWARD
	_yaw = atan2(-v.x, -v.z) if not ich else float(f.gier); _nick = clampf(-asin(clampf(v.y, -1.0, 1.0)), -.1, .35); _ziel = f.global_position; _kopf = f.kopf(); _fov = rig.cam.fov; _hand = 0.0; _neu = false; _st = 1.0 if f.gang.steht_auf() else 0.0
	_ueb_d = .35 if ich else .7; if d.length() < (14.0 if not ich else 3.0): _ueb = 1.0; _ueb_x = x; _ueb_f = rig.cam.fov
	else: _ueb = 0.0
	rig._kopf_weg(false); if ich: _kopf_weg(true)
func _ende(rig: Node) -> void:
	_an = false; _taste = -1.0; _kopf_weg(false); if is_instance_valid(rig.bike) and rig.bike.is_inside_tree() and (not rig.mode in ["helm", "lenker"] or ich) and not _neu and rig.cam.global_position.distance_to(rig.bike.global_position) < 14.0:
		rig._neu = true; rig._ueb = 1.0; rig._ueb_x = rig._flach(rig.bike.get_global_transform_interpolated()).affine_inverse() * rig.cam.global_transform; rig._ueb_fov = rig.cam.fov; rig._ueb_kurz = ich and rig.mode in ["helm", "lenker"]          # Augen -> Helm: kurz und gerade hinueber
	else: rig._neu = true
	rig._pos_alt = rig.bike.get_global_transform_interpolated().origin if is_instance_valid(rig.bike) and rig.bike.is_inside_tree() else rig._pos_alt; rig._kopf_weg(rig.mode == "helm")

func bild(rig: Node, dt: float) -> bool:
	var f := Game.fuss; var soll: bool = Game.zu_fuss() and rig.bike == Game.player and (f.zustand != f.Z.STEIGT_AUF or ich and _an)          # von aussen uebernimmt beim Aufsteigen gleich die Fahrkamera, durch die eigenen Augen bleibt sie am Kopf, bis er sitzt
	if soll != _an:
		if soll: _start(rig, f)
		else: _ende(rig)
	if not _an: return false
	rig._zeit(dt); var cam: Camera3D = rig.cam; var s: Vector2 = rig._stick(); if s != Vector2.ZERO: _drehe(-s.x * 2.6 * s.length() * rig._empf() * dt, s.y * 1.7 * s.length() * rig._empf() * dt); _hand = 1.6
	_hand -= dt; if _taste >= 0.0: _taste += dt; if not Input.is_action_pressed("kamera"): _taste = -1.0
	var hoch_: bool = f.gang.r != null and f.gang.steht_auf(); var p: Vector3 = f.gang.ort if f.gang.r != null and f.zustand != f.Z.GESTUERZT else f.get_global_transform_interpolated().origin; var v := float(f.st.speed)
	if hoch_: var be: Vector3 = f.r.global_transform * (f.r.P[0] as Vector3); p = Vector3(be.x, p.y, be.z)          # steht auf: beim Koerper bleiben, nicht schon dort sein, wo er am Ende steht
	if _neu or _ziel.distance_to(p) > 5.0: _ziel = p; _ab = ABST; _ueb = 0.0; _yaw = f.gier if _neu else _yaw; _nick = .12 if _neu else _nick; _kopf = f.kopf(); _neu = false; _zv = Vector3.ZERO; _dw = 0.0          # versetzt: mit hin, der Blick bleibt, wie er war
	if _hand < 0.0 and v > .6 and not ich: var d := wrapf(float(f.gier) - _yaw, -PI, PI); _dw = lerpf(_dw, clampf(d * (.55 + .16 * v), -1.5, 1.5) if absf(d) < 2.5 else 0.0, 1.0 - exp(-dt * 3.5)); _yaw = wrapf(_yaw + _dw * dt, -PI, PI); _nick = lerpf(_nick, .13, 1.0 - exp(-dt * .5))
	else: _dw = lerpf(_dw, 0.0, 1.0 - exp(-dt * 6.0))
	if ich and f.zustand == f.Z.STEIGT_AUF and _hand < 0.0: _yaw = lerp_angle(_yaw, rig.bike.global_rotation.y, 1.0 - exp(-dt * 3.2)); _nick = lerpf(_nick, .30, 1.0 - exp(-dt * 3.0))          # beim Aufsitzen dreht sich der Blick mit nach vorn
	var liegt: bool = f.zustand == f.Z.GESTUERZT or hoch_; _st = lerpf(_st, 0.0 if not liegt or hoch_ and f.gang.auf_dauer() < .9 else 1.0, 1.0 - exp(-dt * (4.0 if liegt and not hoch_ else 2.6))); var k: Vector3 = f.kopf(); var lz: bool = f.zustand in [f.Z.LAUFEN, f.Z.HIN]
	if lz and _kp != Vector3.INF: _kopf += Vector3(p.x - _kp.x, 0, p.z - _kp.z)          # der Weg geht ganz mit, nur das Wippen des Kopfes wird weicher: sonst haengt das Auge beim Rennen im Nacken
	_kp = p if lz else Vector3.INF; _kopf = k if _kopf.distance_to(k) > 1.5 else Vector3(lerpf(_kopf.x, k.x, 1.0 - exp(-dt * 16.0)), lerpf(_kopf.y, k.y, 1.0 - exp(-dt * (8.0 if absf(_kopf.y - k.y) < .07 else 16.0))), lerpf(_kopf.z, k.z, 1.0 - exp(-dt * 16.0))); var grund: float = clampf(rig._weit(ich), 50.0, 95.0)
	var ab := absf(wrapf(float(f.gang.gier if lz else f.gier) - _yaw, -PI, PI)); _arme(f, ich and lz and ab > (1.15 if _quer else 1.30) and _nick < (.80 if _quer else .70))
	if ich and not liegt:
		_folge(p, dt, float(f._luft) > 0.0)                                                   # laeuft auch durch die eigenen Augen mit: sonst haelt sie ihn alle 5 m fuer versetzt
		cam.near = .05; var q := Basis.from_euler(Vector3(-_nick, _yaw, 0)); cam.global_transform = Transform3D(q, _kopf + Vector3.UP * .085 + Basis(Vector3.UP, _yaw) * Vector3(0, 0, -.13)); _fov = grund
	else:
		_folge(p, dt, float(f._luft) > 0.0 or f.zustand == f.Z.GESTUERZT); _wipp = lerpf(_wipp, clampf((v - 2.0) / 3.0, 0.0, 1.0), 1.0 - exp(-dt * 2.5)); var q := Basis.from_euler(Vector3(-_nick, _yaw, 0)); var ho := lerpf(HOCH, .70, _st); var mitte := _ziel + Vector3.UP * ho; var auge := mitte + Basis(Vector3.UP, _yaw) * Vector3(SCHULTER * (1.0 - _st), 0, 0); var raum: PhysicsDirectSpaceState3D = rig.bike.get_world_3d().direct_space_state
		_rq.from = mitte; _rq.to = auge; if not raum.intersect_ray(_rq).is_empty(): auge = mitte
		var hin := q * Vector3(0, 0, ABST + .55 * _wipp + 1.55 * _st); _q.transform = Transform3D(Basis(), auge); _q.motion = hin; var t := raum.cast_motion(_q); var frei := hin.length() * (float(t[0]) if t.size() == 2 else 1.0); frei = maxf(frei, .45); _ab = frei if frei < _ab else lerpf(_ab, frei, 1.0 - exp(-dt * 4.0))
		var o := auge + q * Vector3(0, 0, _ab); var b: float = rig._boden(o); if o.y < b + .16 and o.y > b - 3.0: o.y = b + .16
		cam.near = .06; cam.global_transform = Transform3D(q, o); _fov = grund * lerpf(.80, .86, _wipp)
	cam.fov = _fov
	if _ueb > 0.0: _ueb = maxf(0.0, _ueb - dt / _ueb_d); var w := smoothstep(0.0, 1.0, 1.0 - _ueb); var z := cam.global_transform; cam.global_transform = Transform3D(Basis(Quaternion(_ueb_x.basis.orthonormalized()).slerp(Quaternion(z.basis.orthonormalized()), w)), _ueb_x.origin.lerp(z.origin, w)); cam.fov = lerpf(_ueb_f, _fov, w)
	rig._tiefe(0, 0, 0, 0, 0); var po: Node = rig._post(); if po: po.moped = rig.bike; for n in ["nitro", "schock", "tempo", "scharf"]: po.setze(n, 0.0)
	return true
## Weiche Feder ohne Nachschwingen (genau geloest, haelt auch bei wenigen Bildern je Sekunde). In der Luft folgt sie der Hoehe nur halb
func _folge(p: Vector3, dt: float, luft: bool) -> void:
	for a in 3:
		var w := 13.0 if a != 1 else (4.5 if luft else 9.0); var x := _ziel[a] - p[a]; var c := _zv[a] + w * x; var k := exp(-w * dt); _ziel[a] = p[a] + (x + c * dt) * k; _zv[a] = (_zv[a] - w * c * dt) * k
