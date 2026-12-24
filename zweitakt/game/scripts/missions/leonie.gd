extends Node
## LEONIE. Steht als Figur am Marktplatz (oder dort, wo du sie abgesetzt hast), steigt mit [Benutzen] auf und ab, redet mit und bringt +50 % Trickgeld.
##   dabei -> bool · laune 0..1 · ort -> Vector2 (wo sie wartet) · sag(topf, werte := {}, sicher := false) -> bool · aufsteigen() · absteigen() · warte_bei(Vector2)
##   stumm = true: keine eigenen Kommentare (waehrend Geschichten-Dialogen) · Signale eingestiegen, ausgestiegen
## Sprueche stehen in sprueche.gd. Kein Spruch wiederholt sich, bevor sein Topf leer ist; dazwischen immer mindestens PAUSE Sekunden Ruhe.
signal eingestiegen
signal ausgestiegen
const S := preload("res://scripts/missions/sprueche.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const PAUSE := 7.0
const NAH := 4.2
const BONUS := 1.5
const TREFFS := [Vector2(9, 972.5), Vector2(612, 826)]          ## Marktplatz, vor der Feuerwehr
## Orte: Topf -> [x, z, Radius]
const ORTE := {schloss = [-102, 846, 42], kirche = [-52, 893, 34], mcdonalds = [489, -1190, 70], a8 = [470, -1690, 70], jva = [-150, -1490, 130], rathaus = [-88, 812, 22], feuerwehr = [622, 830, 45], edeka = [-205, 440, 38], lidl = [-222, 350, 34], dm = [-155, 505, 24],
	haendler = [-262, 1235, 40], esso = [412, -1200, 34], polizei = [-59, 972, 20], markt = [15, 975, 26], schule = [-313, 570, 45], stadthalle = [-405, 420, 45], wanne = [660, 290, 80], zehnt = [-40, 800, 24], kreisel = [480, -1137, 26]}
var m: Node                                ## missions.gd
var dabei := false
var laune := .6
var ort := TREFFS[0]
var stumm := false
var figur: Node3D
var _alt := {}; var _wann := {}; var _t := 0.0; var _letzt := -99.0; var _zone := false; var _taste := true; var _steigt := 0.0; var _da := {}; var _pruef := 0.0; var _still := 0.0; var _lahm := 0.0; var _wh := 0.0; var _wh_da := 0.0; var _v := 0.0; var _stuerze := []; var _gesucht := 0; var _nass := false; var _plaudern := 40.0; var _spielt := false; var _bonus_t := 0.0; var _stunde := -1.0; var _weg := Vector2.INF; var _rng := RandomNumberGenerator.new(); var _hup := false; var _knall := 0.0; var _wetter := ""

func _ready() -> void:
	_rng.randomize(); add_to_group("leonie")
	Events.crash.connect(_sturz); Events.stunt.connect(_stunt); Events.weather_changed.connect(_wetter_neu); Events.speed_camera.connect(func(_k: float, _l: float, _f: int) -> void: sag("blitzer")); Events.busted.connect(func(f: int) -> void: _gesucht = 0; sag("erwischt", {g = f}))
	Events.wanted_changed.connect(func(n: int) -> void:
		if n > _gesucht and _gesucht == 0: sag("flucht")
		elif n == 0 and _gesucht > 0: sag("entkommen")
		_gesucht = n)
	Events.police_seen.connect(func(a: float) -> void: if a > .3 and _gesucht == 0: sag("blick"))
	Events.money_changed.connect(func(_s: int, d: int) -> void: if d >= 120: sag("geld", {g = d}))
	Events.passenger_changed.connect(_wechsel)

func neu(an: bool) -> void:                                                     ## neues/geladenes Spiel
	dabei = an; ort = TREFFS[0]; laune = float(m.fach("leonie").get("laune", .6)); _figur_weg(); _aus_zone(); _da.clear(); _steigt = 0.0; _taste = true; _gesucht = 0; _t = 0.0; _letzt = -99.0; _wann.clear(); _stuerze.clear()
func _wechsel(an: bool) -> void:
	dabei = an; if not Game.in_menu and Game.state.has("passenger"): Game.state.passenger = an
	if an: _figur_weg(); _aus_zone()

# ------------------------------------------------------------------ Reden
func darf(topf: String) -> bool: return S.T.has(topf) and _t >= float(_wann.get(topf, -1.0))
func sag(topf: String, werte := {}, sicher := false) -> bool:
	if not S.T.has(topf) or Game.in_menu: return false
	var q: Array = S.T[topf]; var wichtig: int = q[1]; if dabei: laune = clampf(laune + float(q[2]) * (.35 if _t < float(_wann.get(topf, -1.0)) else 1.0), 0.0, 1.0)
	if not sicher and (not dabei and topf not in ["ab", "rufen"] or stumm or _t < float(_wann.get(topf, -1.0)) or _t - _letzt < PAUSE * [1.6, 1.0, .55, .25][wichtig]): return false
	var l: Array = q[3]; var weg: Array = _alt.get(topf, []); if weg.size() >= l.size(): weg = [weg[-1]] if l.size() > 1 else []
	var frei := range(l.size()).filter(func(i: int) -> bool: return not weg.has(i)); var i: int = frei[_rng.randi() % frei.size()]; weg.append(i); _alt[topf] = weg; _wann[topf] = _t + float(q[0]) * _rng.randf_range(.85, 1.3); _letzt = _t; _plaudern = _rng.randf_range(38.0, 80.0)
	var t := str(l[i]); for k: String in werte: t = t.replace("{" + k + "}", str(werte[k]))
	Events.say.emit("Leonie", t, 2.2 + t.length() * .05)
	if dabei and topf in ["wheelie100", "wheelie300", "flip", "sieg", "gold", "entkommen"]: _geste("jubel")
	return true
func _geste(n: String) -> void:
	var p: Variant = Game.player; if is_instance_valid(p) and p.get("passenger") and is_instance_valid(p.passenger) and p.passenger.has_method("emote"): p.passenger.emote(n)

# ------------------------------------------------------------------ Auf- und Absteigen
func aufsteigen(mit_spruch := true) -> void:
	var p: Variant = Game.player; if dabei or not is_instance_valid(p) or not p.has_method("set_passenger"): return
	_figur_weg(); _aus_zone(); p.set_passenger(true); dabei = true; _steigt = 1.2; var r: Variant = p.get("passenger"); if is_instance_valid(r) and r.has_method("aufsteigen"): r.aufsteigen(1.1)
	if mit_spruch: _wann.erase("auf"); sag("auf_regen" if _wetter in ["regen", "gewitter"] and _rng.randf() < .7 else ("auf_nacht" if _nacht() and _rng.randf() < .7 else "auf"), {}, true)
	eingestiegen.emit()
func absteigen(mit_spruch := true) -> void:
	var p: Variant = Game.player; if not dabei or not is_instance_valid(p) or _steigt > 0.0: return
	_steigt = 1.6; var r: Variant = p.get("passenger")
	if is_instance_valid(r) and r.has_method("absteigen") and r.has_signal("abgestiegen") and is_inside_tree(): r.absteigen(1.1); await get_tree().create_timer(1.15).timeout
	if not is_instance_valid(p): return
	var x: Transform3D = r.global_transform if is_instance_valid(r) and (r as Node).is_inside_tree() else p.global_transform * Transform3D(Basis(), Vector3(-1.0, 0, .3)); ort = Vector2(x.origin.x, x.origin.z); if ort.distance_to(Vector2(p.global_position.x, p.global_position.z)) > 3.0: ort = Vector2(p.global_position.x, p.global_position.z) + Vector2(1.0, 0)
	p.set_passenger(false); dabei = false; _figur_da(atan2(p.global_position.x - ort.x, p.global_position.z - ort.y) + PI); if mit_spruch: sag("ab", {}, true)
	_weg = ort; ausgestiegen.emit()
func warte_bei(q: Vector2) -> void: ort = q; _weg = Vector2.INF; _figur_weg(); _aus_zone()

func _figur_da(yaw := INF) -> void:
	_figur_weg(); if m.world == null or DisplayServer.get_name() == "headless" and not m.get("mit_modellen"): return
	figur = (load("res://scripts/bike/rider.gd") as GDScript).new(); m.world.add_child(figur); figur.setup("leonie", null); var y := Strecke.hoehe(ort); figur.global_position = Vector3(ort.x, y, ort.y); figur.rotation.y = yaw if yaw != INF else 2.3
	if figur.has_method("warte"): figur.warte(null)
func _figur_weg() -> void: if is_instance_valid(figur): figur.queue_free(); figur = null
func _aus_zone() -> void: if _zone: _zone = false; Events.zone_left.emit("leonie")

# ------------------------------------------------------------------ Takt
func _nacht() -> bool: var h := float(Game.state.get("hour", 12.0)); return h > 21.2 or h < 5.2
func takt(dt: float, p: Node3D) -> void:
	_t += dt; _steigt = maxf(0.0, _steigt - dt); var st: RefCounted = p.st; var hier := Vector2(p.global_position.x, p.global_position.z); var v := absf(float(st.speed)); var druck: bool = InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren"); var neu_ := druck and not _taste; _taste = druck
	if not dabei: _wartet(hier, v, neu_)
	else: _faehrt_mit(dt, st, hier, v, neu_)

func _wartet(hier: Vector2, v: float, taste: bool) -> void:
	var e := hier.distance_to(ort)
	if _weg != Vector2.INF and e > 130.0: _weg = Vector2.INF; ort = TREFFS[0] if hier.distance_to(TREFFS[0]) > 60.0 else TREFFS[1]; _figur_weg(); return
	if e < 110.0 and not is_instance_valid(figur): _figur_da()
	elif e > 150.0 and is_instance_valid(figur): _figur_weg()
	if e < 16.0 and e > NAH and v < 9.0 and _weg == Vector2.INF: sag("rufen")
	var da: bool = e < NAH and v < 2.2 and not m.gesperrt("leonie")
	if da != _zone:
		if da: _zone = true; Events.zone_entered.emit("leonie", {name = "Leonie", titel = "Leonie", text = "+50 % Trickgeld, solange sie mitfährt.", aktion = "Leonie mitnehmen", quelle = "missionen"})
		else: _aus_zone()
	if da and taste and _steigt <= 0.0: aufsteigen()

func _faehrt_mit(dt: float, st: RefCounted, hier: Vector2, v: float, taste: bool) -> void:
	# absteigen: langsam, nirgends sonst etwas zu tun
	if taste and v < .8 and _steigt <= 0.0 and not m.gesperrt("absteigen") and not m.zone_da(): absteigen(); return
	_bonus_t -= dt
	if _bonus_t <= 0.0:
		_bonus_t = 1.0; var e := get_tree().get_first_node_in_group("economy") if is_inside_tree() else null
		if e and e.has_method("bonus_an") and (float(e.bonus.rest) <= 0.0 or str(e.bonus.name) == "Leonie"): e.bonus_an(BONUS + maxf(0.0, laune - .7), 1.8, "Leonie")
	laune = move_toward(laune, .55, dt * .0016)
	# Wheelie
	if st.wheelie and v > 1.5:
		_wh += v * dt; _wh_da = .5; for g: Array in [[300.0, "wheelie300"], [100.0, "wheelie100"], [30.0, "wheelie30"], [10.0, "wheelie10"]]: if _wh >= g[0]: if _wh - v * dt < g[0]: sag(g[1], {m = int(_wh)})
	else: _wh_da -= dt; if _wh_da <= 0.0: _wh = 0.0
	var kn: float = st.get("clutch_kick") if st.get("clutch_kick") != null else 0.0
	if _knall > .3 and st.wheelie and st.get("wheelie_art") == "kupplung": sag("kupplung"); _knall = 0.0
	elif kn > .5: _knall = kn
	else: _knall = move_toward(_knall, 0.0, dt)
	if st.horn and not _hup: sag("hupe")
	_hup = st.horn
	if v < _v - 9.0 * dt * 1.3 and v > 3.0 and st.contact_f and not st.crashed: _still += dt * 6.0; if _still > 3.0: sag("bremse"); _still = 0.0
	_v = v
	_pruef -= dt; if _pruef > 0.0: return
	_pruef = .5; var k := v * 3.6
	if k > 108.0: sag("tempo110", {k = int(k)})
	elif k > 78.0: sag("tempo80", {k = int(k)})
	elif k > 59.0: sag("tempo60", {k = int(k)})
	_lahm = _lahm + .5 if k > 4.0 and k < 16.0 else maxf(0.0, _lahm - 1.0); if _lahm > 16.0: _lahm = 0.0; sag("langsam")
	_still = _still + .5 if k < 1.5 and not st.crashed else 0.0; if _still > 28.0: _still = 0.0; sag("steht")
	if float(st.speed) < -1.2: sag("rueckwaerts")
	if float(st.nitro) > .4: sag("nitro")
	if str(st.trick) != "" and st.airborne: sag("trick")
	if float(st.spin_r) > 5.0 and v < 2.5: sag("burnout")
	if not st.headlight and _nacht() and k > 12.0: sag("licht_aus")
	if str(st.surface_r) in ["grass", "dirt", "forest"] and k > 14.0: sag("offroad")
	var str_ := Geo.road_near(hier, 14.0)
	if not str_.is_empty():
		var ro: Dictionary = Geo.map.roads[str_.road]; if int(ro.get("b", 0)) == 1 and k > 10.0 and ro.k != "footway": sag("bruecke")
		if int(ro.get("s", 0)) > 0 and float(str_.dist) > float(ro.get("w", 5.0)) * .5 + .5 and float(str_.dist) < float(ro.get("w", 5.0)) * .5 + 2.2 and k > 9.0 and str(st.surface_r) in ["concrete", "cobble"]: sag("gehweg")
	var pan: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null; if is_instance_valid(pan) and pan.has_method("defekte") and pan.defekte().any(func(d: Dictionary) -> bool: return d.get("stufe", "") == "defekt"): sag("panne")
	for o: String in ORTE:
		var q: Array = ORTE[o]; var drin := hier.distance_to(Vector2(q[0], q[1])) < float(q[2])
		if drin and not _da.has(o):
			if sag(o): _da[o] = true
		elif not drin and _da.has(o) and hier.distance_to(Vector2(q[0], q[1])) > float(q[2]) + 60.0: _da.erase(o)
	var h := float(Game.state.get("hour", 12.0)); if _stunde >= 0.0: for g: Array in [[5.6, "morgen"], [19.6, "abend"], [21.8, "nacht"]]: if _stunde < g[0] and h >= g[0]: sag(g[1])
	_stunde = h
	if laune > .93: sag("laune_hoch")
	elif laune < .14: sag("laune_tief")
	_plaudern -= .5
	if _plaudern <= 0.0 and m.current.is_empty():
		_plaudern = 20.0; var gr := str(Geo.road_near(hier, 25.0).get("name", "")); var art := "plaudern"
		if k > 12.0 and gr == "" and Geo.street_name(hier) == "": art = "wald" if str(st.surface_r) == "forest" or _im_wald(hier) else "feld"
		elif _rng.randf() < .12: art = "bild"
		if not sag(art): sag("plaudern")
func _im_wald(q: Vector2) -> bool:
	for a: Array in Geo.map.areas:
		if a[0] != "F": continue
		var pl: Array = a[1]; if absf(pl[0][0] - q.x) > 700.0 or absf(pl[0][1] - q.y) > 700.0: continue
		var pg := PackedVector2Array(); for z: Array in pl: pg.append(Vector2(z[0], z[1]))
		if Geometry2D.is_point_in_polygon(q, pg): return true
	return false

func _sturz(impact: float, _p: Vector3) -> void:
	if not dabei: return
	_stuerze.append(_t); _stuerze = _stuerze.filter(func(x: float) -> bool: return _t - x < 90.0); var p: Variant = Game.player; var gr := str(p.crash.reason) if is_instance_valid(p) and p.get("crash") != null else ""
	if _stuerze.size() >= 3: _stuerze.clear(); sag("sturz_oft")
	elif gr == "ueberschlag" or _wh > 6.0: sag("ueberschlag")
	elif impact > 9.0: sag("sturz_hart")
	else: sag("sturz")
	_wh = 0.0
func _stunt(art: String, _p: int, _x: String) -> void:
	match art:
		"stoppie": sag("stoppie")
		"backflip", "frontflip": sag("flip")
		"air", "whip": sag("luft")
		"drift": sag("drift")
		"nearmiss": sag("knapp")
func _wetter_neu(k: String) -> void:
	var alt := _wetter; _wetter = k; if alt == k or alt == "": return
	if k in ["regen", "gewitter", "nebel"]: sag(k)
	elif alt in ["regen", "gewitter"]: sag("sonne")
