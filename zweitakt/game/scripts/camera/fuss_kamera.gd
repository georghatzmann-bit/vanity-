extends Node
## KAMERA ZU FUSS. Haengt unter camera_rig.gd und uebernimmt das Auge, solange der Spieler zu Fuss ist (Game.zu_fuss()).
## Im McDonald's (mcd.gd innen) haengt sie naeher. Sitzt er (zufuss_sitz.gd), dreht sie frei um den Tisch, am Anfang schraeg ueber die eigene Schulter; was ihr im Weg steht, umgeht sie nach oben, statt darin zu stecken.
##   bild(rig, dt) -> bool       true = dieses Bild gehoert der Fusskamera · eingabe(rig, e) -> bool · schnitt()
## Von aussen: ruhig, naeher als beim Fahren, ueber die rechte Schulter. Taste Kamera (kurz): durch die eigenen Augen und zurueck.
## Sie haengt an einer weichen Feder: beim Losrennen laeuft er ihr ein Stueck voraus, beim Anhalten holt sie auf. Schritte und Spruenge wackeln nicht mit.
## Maus und rechter Stick drehen frei. Ohne Maus dreht sie sich beim Laufen langsam von selbst hinter die Figur.
const Raeume := preload("res://scripts/shop/raeume.gd")
const ABST := 2.75; const HOCH := 1.48; const SCHULTER := .40
const RAUM_AB := 2.0                      ## Abstand in einem Raum
const ESS_AB := 1.12                      ## beim Bissen und kurz danach: Mund und Tablett im Bild
const TISCH_AB := 1.95; const TISCH_UEBER := .25          ## im Sitzen: Abstand zur Tischmitte, Punkt ueber der Platte
var ich := false                          ## durch die eigenen Augen
var _an := false; var _yaw := 0.0; var _nick := .10; var _ziel := Vector3.ZERO; var _ab := ABST; var _hand := 0.0; var _ueb := 0.0; var _ueb_d := .7; var _ueb_x := Transform3D(); var _ueb_f := 60.0; var _neu := false; var _kopf := Vector3.ZERO; var _kp := Vector3.INF; var _taste := -1.0; var _fov := 60.0; var _wipp := 0.0; var _zv := Vector3.ZERO; var _dw := 0.0
var _st := 0.0                            ## 0..1: er stuerzt, liegt oder steht gerade auf: Auge tiefer und weiter weg, damit man den ganzen Sturz sieht. Geht weich hinein und hinaus
var _q := PhysicsShapeQueryParameters3D.new();
var _ess := 0.0; var _ess_t := 0.0        ## 0..1 beim Essen naeher heran, bleibt 5 s nach dem Bissen
var _nah := 0.0; var _sk := 0.0; var _sm := Vector3.ZERO; var _hub := 0.0; var _saf := false; var _sg := 0.0; var _sn := .33; var _isst := false; var _dreht := 0.0; var _raum_t := 0.0; var _innen := false; var _weg := false          ## 0..1 im Raum, 0..1 am Tisch, Punkt ueber dem Tisch, so viel hoeher schaut sie ueber ein Hindernis
func _init() -> void:
	name = "FussKamera"; add_to_group("kamera_zufuss"); var k := SphereShape3D.new(); k.radius = .18; _q.shape = k; _q.collision_mask = 3
func schnitt() -> void: _neu = true; _ueb = 0.0
func eingabe(rig: Node, e: InputEvent) -> bool:
	if not _an: return false
	if e.is_action_pressed("kamera") and not e.is_echo(): _taste = 0.0; get_viewport().set_input_as_handled(); return true
	if e.is_action_released("kamera"):
		if _taste >= 0.0: _wechsel(rig)
		_taste = -1.0; get_viewport().set_input_as_handled(); return true
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or e.button_mask & MOUSE_BUTTON_MASK_RIGHT: var w: Vector2 = e.screen_relative * .0030 * rig._empf(); _drehe(-w.x, w.y * (-1.0 if bool(Game.settings.get("kamera_umkehren", false)) else 1.0)); _hand = 1.6; _dreht = 0.0
		return true
	if e is InputEventKey and e.pressed and e.physical_keycode >= KEY_F1 and e.physical_keycode <= KEY_F7 and not (e.alt_pressed or e.ctrl_pressed):
		if (e.physical_keycode - KEY_F1 in [4, 5]) != ich: _wechsel(rig)
		return true
	return false
func _wechsel(rig: Node) -> void: ich = not ich; _weg = false; _ueb = 0.0; _kopf_weg(ich); if not ich: _ab = .8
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
	rig._zeit(dt); var cam: Camera3D = rig.cam; var s: Vector2 = rig._stick(); if s != Vector2.ZERO: _drehe(-s.x * 2.6 * s.length() * rig._empf() * dt, s.y * 1.7 * s.length() * rig._empf() * dt); _hand = 1.6; _dreht = 0.0
	_hand -= dt; if _taste >= 0.0: _taste += dt; if not Input.is_action_pressed("kamera"): _taste = -1.0
	var hoch_: bool = f.gang.r != null and f.gang.steht_auf(); var p: Vector3 = f.gang.ort if f.gang.r != null and f.zustand != f.Z.GESTUERZT else f.get_global_transform_interpolated().origin; var v := float(f.st.speed)
	if hoch_: var be: Vector3 = f.r.global_transform * (f.r.P[0] as Vector3); p = Vector3(be.x, p.y, be.z)          # steht auf: beim Koerper bleiben, nicht schon dort sein, wo er am Ende steht
	if _neu or _ziel.distance_to(p) > 5.0: _ziel = p; _ab = ABST; _ueb = 0.0; _yaw = f.gier if _neu else _yaw; _nick = .12 if _neu else _nick; _kopf = f.kopf(); _neu = false; _zv = Vector3.ZERO; _dw = 0.0          # versetzt: mit hin, der Blick bleibt, wie er war
	if _hand < 0.0 and v > .6 and not ich: var d := wrapf(float(f.gier) - _yaw, -PI, PI); _dw = lerpf(_dw, clampf(d * (.55 + .16 * v), -1.5, 1.5) if absf(d) < 2.5 else 0.0, 1.0 - exp(-dt * 3.5)); _yaw = wrapf(_yaw + _dw * dt, -PI, PI); _nick = lerpf(_nick, .13, 1.0 - exp(-dt * .5))
	else: _dw = lerpf(_dw, 0.0, 1.0 - exp(-dt * 6.0))
	if ich and f.zustand == f.Z.STEIGT_AUF and _hand < 0.0: _yaw = lerp_angle(_yaw, rig.bike.global_rotation.y, 1.0 - exp(-dt * 3.2)); _nick = lerpf(_nick, .30, 1.0 - exp(-dt * 3.0))          # beim Aufsitzen dreht sich der Blick mit nach vorn
	_sitzend(f, dt); _ruht = v < .3 or f.zustand == f.Z.SITZT
	var liegt: bool = f.zustand == f.Z.GESTUERZT or hoch_; _st = lerpf(_st, 0.0 if not liegt or hoch_ and f.gang.auf_dauer() < .9 else 1.0, 1.0 - exp(-dt * (4.0 if liegt and not hoch_ else 2.6))); var k: Vector3 = f.kopf(); var lz: bool = f.zustand in [f.Z.LAUFEN, f.Z.HIN, f.Z.SITZT]
	if lz and _kp != Vector3.INF: _kopf += Vector3(p.x - _kp.x, 0, p.z - _kp.z)          # der Weg geht ganz mit, nur das Wippen des Kopfes wird weicher: sonst haengt das Auge beim Rennen im Nacken
	_kp = p if lz else Vector3.INF; _kopf = k if _kopf.distance_to(k) > 1.5 else Vector3(lerpf(_kopf.x, k.x, 1.0 - exp(-dt * 16.0)), lerpf(_kopf.y, k.y, 1.0 - exp(-dt * (8.0 if absf(_kopf.y - k.y) < .07 else 16.0))), lerpf(_kopf.z, k.z, 1.0 - exp(-dt * 16.0))); var grund: float = clampf(rig._weit(ich), 50.0, 95.0)
	var ab := absf(wrapf(float(f.gang.gier if lz else f.gier) - _yaw, -PI, PI)); _arme(f, ich and lz and ab > (1.15 if _quer else 1.30) and _nick < (.80 if _quer else .70))
	if ich and not liegt:
		_folge(p, dt, float(f._luft) > 0.0, f.velocity.y, float(f._luft))                                                   # laeuft auch durch die eigenen Augen mit: sonst haelt sie ihn alle 5 m fuer versetzt
		cam.near = .05; var q := Basis.from_euler(Vector3(-_nick, _yaw, 0)); cam.global_transform = Transform3D(q, _kopf + Vector3.UP * .085 + Basis(Vector3.UP, _yaw) * Vector3(0, 0, -.13)); _fov = grund
	else:
		_folge(p, dt, float(f._luft) > 0.0 or f.zustand == f.Z.GESTUERZT, f.velocity.y, float(f._luft)); _wipp = lerpf(_wipp, clampf((v - 2.0) / 3.0, 0.0, 1.0), 1.0 - exp(-dt * 2.5)); var q := Basis.from_euler(Vector3(-_nick, _yaw, 0)); var ho := lerpf(HOCH, .70, _st); var mitte := (_ziel + Vector3.UP * ho).lerp(_sm, _sk); var auge := mitte + Basis(Vector3.UP, _yaw) * Vector3(SCHULTER * (1.0 - _st) * (1.0 - _sk) * (1.0 - .25 * _nah), 0, 0); var raum: PhysicsDirectSpaceState3D = rig.bike.get_world_3d().direct_space_state
		_q.transform = Transform3D(Basis(), mitte); _q.motion = auge - mitte; var ts := raum.cast_motion(_q); if ts.size() == 2: auge = mitte + (auge - mitte) * float(ts[0])          # die Kugel, nicht nur ein Strahl: sonst steckt sie dicht an der Wand schon drin und sieht hindurch
		var lang := lerpf(lerpf(ABST, RAUM_AB, _nah), lerpf(TISCH_AB, ESS_AB, _ess), _sk) + .55 * _wipp * (1.0 - _nah) + 1.55 * _st; lang = _hoeher(raum, auge, lang, dt); if _hub > .001: q = Basis.from_euler(Vector3(-minf(_nick + _hub, 1.25), _yaw, 0))
		var hin := q * Vector3(0, 0, lang); _q.transform = Transform3D(Basis(), auge); _q.motion = hin; var t := raum.cast_motion(_q); var frei := hin.length() * (float(t[0]) if t.size() == 2 else 1.0); frei = maxf(frei, .45 if _nah < .5 else .06); _dicht(f, auge + q * Vector3(0, 0, minf(_ab, frei))); _ab = frei if frei < _ab else lerpf(_ab, frei, 1.0 - exp(-dt * 4.0))
		var o := auge + q * Vector3(0, 0, _ab); var b: float = rig._boden(o); if o.y < b + .16 and o.y > b - 3.0: o.y = b + .16
		cam.near = .06; cam.global_transform = Transform3D(q, o); _fov = grund * lerpf(.80, .86, _wipp)
	cam.fov = _fov
	if _ueb > 0.0: _ueb = maxf(0.0, _ueb - dt / _ueb_d); var w := smoothstep(0.0, 1.0, 1.0 - _ueb); var z := cam.global_transform; cam.global_transform = Transform3D(Basis(Quaternion(_ueb_x.basis.orthonormalized()).slerp(Quaternion(z.basis.orthonormalized()), w)), _ueb_x.origin.lerp(z.origin, w)); cam.fov = lerpf(_ueb_f, _fov, w)
	rig._tiefe(0, 0, 0, 0, 0); var po: Node = rig._post(); if po: po.moped = rig.bike; for n in ["nitro", "schock", "tempo", "scharf"]: po.setze(n, 0.0)
	return true
## Im Raum: naeher heran. Am Tisch: Punkt ueber der Platte statt ueber der Schulter
func _sitzend(f: Node3D, dt: float) -> void:
	_raum_t -= dt
	if _raum_t <= 0.0:
		_raum_t = .2; _innen = Raeume.bei(f.global_position) != null
		var durch: Array[RID] = []; for g: Node in get_tree().get_nodes_in_group("kamera_durch"): durch.append(g.get_rid())
		_q.exclude = durch          # Glasfluegel neben der Tuer
	_nah = lerpf(_nah, 1.0 if _innen else 0.0, 1.0 - exp(-dt * 2.2)); var s: Node = f.sitz; var am: bool = f.zustand == f.Z.SITZT and s != null and s.phase in ["setzt", "sitzt"] and s.p.has("tisch_ort")
	if am:
		var t: Vector3 = s.p.tisch_ort; var z := Vector3(t.x, float(s.p.ort.y) + float(s.p.get("tisch_hoch", .75)) + TISCH_UEBER, t.z); var o: Vector3 = s.p.ort; var weit := Vector2(z.x - o.x, z.z - o.z); if weit.length() > .62: weit = weit.normalized() * .62
		z.x = o.x + weit.x; z.z = o.z + weit.y; var bei: bool = s.mahl != null and is_instance_valid(s.mahl) and s.isst(); _ess_t = 5.0 if bei else _ess_t - dt; _ess = lerpf(_ess, 1.0 if _ess_t > 0.0 else 0.0, 1.0 - exp(-dt * 1.9)); z = z.lerp(f.kopf() + Vector3(0, -.10, 0), .5 * _ess); _sm = z if _sk < .01 else _sm.lerp(z, 1.0 - exp(-dt * 6.0))
		if not _saf: _dreht = 1.6; _sn = .33; var r := wrapf(_yaw - float(s.p.gier), -PI, PI); _sg = wrapf(float(s.p.gier) + (0.0 if ich else .52 if r >= 0.0 else -.52), -PI, PI)          # durch die eigenen Augen dreht der Blick mit zum Tisch
	else: _ess = lerpf(_ess, 0.0, 1.0 - exp(-dt * 3.0)); _ess_t = 0.0
	var isst: bool = am and s.mahl != null and is_instance_valid(s.mahl); if isst and not _isst and ich and _hand < 0.0: _dreht = 1.8; _sn = .80          # das Tablett ist da: durch die eigenen Augen schaut er einmal hin
	if isst and not _isst and not ich: _vorn_t = 1.1          # von aussen: gleich, wenn die Bedienung wieder aufrecht steht, einmal schraeg nach vorn, damit man ihn essen sieht
	if not isst: _vorn_t = -1.0
	elif _vorn_t > 0.0:
		_vorn_t -= dt; if _vorn_t <= 0.0 and _hand < 0.0 and not ich: var v := _vorn(f, s); if v != INF: _sg = v; _dreht = 3.2; _sn = .27
	_isst = isst; _saf = am; _sk = lerpf(_sk, 1.0 if am else 0.0, 1.0 - exp(-dt * (2.6 if am else 3.4)))
	if _dreht > 0.0 and am: _dreht -= dt; _yaw = lerp_angle(_yaw, _sg, 1.0 - exp(-dt * 2.4)); _nick = lerpf(_nick, _sn, 1.0 - exp(-dt * 2.4)); _hand = maxf(_hand, .1)
## Von wo man ihn am besten essen sieht: schraeg von vorn, sonst von der Seite. Nur wohin genug Platz ist; INF = bleib, wo du bist
var _vorn_t := -1.0
func _vorn(f: Node3D, s: Node) -> float:
	var raum := f.get_world_3d().direct_space_state; var best := INF; var gut := .80; var jetzt := wrapf(_yaw - float(s.p.gier), -PI, PI); _q.transform = Transform3D(Basis(), _sm)
	for w: float in [2.05, -2.05, 1.75, -1.75, 2.40, -2.40, 1.45, -1.45]:
		var g := float(s.p.gier) + w; var platz := minf(_frei_bis(raum, .27, g, 1.5), minf(_frei_bis(raum, .27, g + .22, 1.5), _frei_bis(raum, .27, g - .22, 1.5)))
		var wert := platz - absf(absf(w) - 2.05) * .45 + (.12 if signf(w) == signf(jetzt) else 0.0); if platz >= .80 and wert > gut: gut = wert; best = wrapf(g, -PI, PI)
	return best
## Steht etwas zwischen Auge und Figur (Lehne, Lampe, Wand, Gast), schaut sie von weiter oben darueber. Nur drinnen, draussen bleibt alles wie es war
## Fuehler links und rechts merken es vorher, dadurch rueckt sie weich heran und springt nicht. Gibt den Abstand zurueck
func _hoeher(raum: PhysicsDirectSpaceState3D, auge: Vector3, lang: float, dt: float) -> float:
	if _nah <= .3 or _st >= .1: _hub = 0.0; _kurz = lang; return lang
	var soll := 0.0; _q.transform = Transform3D(Basis(), auge)
	for y: float in FUEHLER:
		var best := 0.0; var gut := 0.0
		for h: float in [0.0, .22, .44, .66]:
			if h < soll: continue
			if _nick + h > 1.20 and h > 0.0: break
			var w := _frei_bis(raum, _nick + h, _yaw + y, lang); if w > best + .15: best = w; gut = h
			if w > lang * .74: break
		soll = maxf(soll, gut)
	_hub = lerpf(_hub, soll, 1.0 - exp(-dt * 3.2)); var kurz := lang
	for y: float in FUEHLER: kurz = minf(kurz, _frei_bis(raum, minf(_nick + _hub, 1.25), _yaw + y, lang) + absf(y) * 1.2)
	if kurz < .95 and _hand <= 0.0 and _ruht:          # Ruecken an der Wand und niemand bewegt die Maus: langsam dorthin schwenken, wo Platz ist
		var li := _frei_bis(raum, minf(_nick + _hub, 1.25), _yaw + .55, lang); var re := _frei_bis(raum, minf(_nick + _hub, 1.25), _yaw - .55, lang); if absf(li - re) > .05: _wohin = 1.0 if li > re else -1.0
		_yaw = wrapf(_yaw + _wohin * dt * .9 * smoothstep(.95, .55, kurz), -PI, PI)
	_kurz = lerpf(minf(_kurz, lang + .5), kurz, 1.0 - exp(-dt * (7.0 if kurz < _kurz else 2.2))); return minf(lang, _kurz)
const FUEHLER := [0.0, .20, -.20, .42, -.42]; var _kurz := 2.0; var _wohin := 1.0; var _ruht := false
func _frei_bis(raum: PhysicsDirectSpaceState3D, nick: float, yaw: float, lang: float) -> float: _q.motion = Basis.from_euler(Vector3(-nick, yaw, 0)) * Vector3(0, 0, lang); var t := raum.cast_motion(_q); return maxf(.06, lang * float(t[0])) if t.size() == 2 else lang
## Ganz nah am eigenen Kopf: lieber gar kein Kopf als einer von innen
func _dicht(f: Node3D, o: Vector3) -> void:
	var w: bool = o.distance_to(f.kopf()) < (.50 if _weg else .42); if w == _weg or not is_instance_valid(f.r): return
	_weg = w; f.r.first_person(w)
## Weiche Feder ohne Nachschwingen (genau geloest, haelt auch bei wenigen Bildern je Sekunde). In der Luft folgt sie der Hoehe nur halb
func _folge(p: Vector3, dt: float, luft: bool, hoch: float, seit: float) -> void:       ## hoch = wie schnell er steigt oder faellt. Schneller als 4 m/s oder laenger als 1 s in der Luft (Rakete, Schirm und Ballon vom Admin, tiefer Fall): sie faehrt gleich mit, sonst bleibt sie zu weit zurueck und springt
	for a in 3:
		var w := 13.0 if a != 1 else (4.5 if luft else 9.0); var u := hoch * maxf(smoothstep(4.0, 6.0, absf(hoch)), smoothstep(1.0, 1.8, seit)) if a == 1 and luft else 0.0
		var x := _ziel[a] + u * dt - p[a]; var c := _zv[a] - u + w * x; var k := exp(-w * dt); _ziel[a] = p[a] + (x + c * dt) * k; _zv[a] = u + (_zv[a] - u - w * c * dt) * k
