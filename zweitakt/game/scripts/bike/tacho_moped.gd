extends RefCounted
## Tacho am Moped. Hier entsteht die Zahl, die ueberall steht: Zeiger, Displays, Tuning-Tachos und die Anzeige im Bild (ui/tacho.gd) lesen alle von hier.
##   tempo(st)         wahres Tempo ueber Grund in m/s, auch im Wheelie (bike_state.speed misst entlang des gekippten Rahmens und liest sich dort zu niedrig)
##   radtempo(st, v)   Tempo des Hinterrads. Simson: Tachowelle sitzt am Getriebe, E Ride: Drehzahl des Motors. Beta, Ninja und R125: Fuehler vorn, zeigt immer das Fahrtempo
##   skala(cfg, ..)    Ende der Skala, passend zur Hoechstgeschwindigkeit des umgebauten Mopeds, Lachgas und Fahrt bergab eingerechnet
##   blick             Ziel der Lenker- und Helmansicht, wenn sie den Tacho sonst nicht frei sieht (BLICK), abgefragt ueber bike_visual.marker("speedo")
## Neues Moped mit Display: ein Eintrag in DISPLAY genuegt, Material "tacho" im Modell (UV = ganzes Glas). Werte gehen nur bei Aenderung an die Grafikkarte.
const Dyno := preload("res://scripts/bike/dyno.gd")
const Motor := preload("res://scripts/bike/engine.gd")
const Verschleiss := preload("res://scripts/bike/verschleiss.gd")
const Strom := preload("res://scripts/bike/strom.gd")
const DISPLAY := {eride = "tft", beta = "lcd", fantic = "lcd", rieju = "lcd", ninja = "lcdn", r125 = "tftr"}
const HELL := ["schwalbe"]                                                  ## elfenbeinfarbenes Zifferblatt
const START_KM := {s51 = 7129.6, s50 = 18344.2, s51e = 5210.8, schwalbe = 23871.4, star = 31406.7, habicht = 27650.3, sr50 = 12093.5, eride = 1742.0, beta = 2310.0, ninja = 3180.0, r125 = 860.0, fantic = 4120.0, rieju = 240.0, jet = 14260.0}
const SKALEN := [60.0, 80.0, 100.0, 120.0, 140.0, 160.0, 200.0, 260.0, 320.0]
const MPH := .621371
const RESERVE := 1.3                                                        ## so viel weiter als das Hoechsttempo auf der Ebene geht das Blatt, damit die Nadel auch bergab nicht am Anschlag steht
## Moped__Lenker: so weit liegt das Kameraziel neben der Tachomitte (Meter, x rechts, y hoch, z nach hinten). camera_rig.gd setzt das Auge in festem Abstand dahinter, ein tieferes Ziel laesst es steiler von oben schauen.
## Zwei Gruende: Querstrebe des Enduro-Lenkers vor dem Blatt (S51 Enduro, S51) oder das Auge steckt in der Jacke, sobald der Fahrer sich nach vorn legt (alle anderen). Nachmessen mit dev/tacho_sicht.gd --lenker=alle --haltung=alle
const BLICK := {s51e__stock = Vector3(0, -.08, -.06), s51__enduro = Vector3(0, -.08, -.09), eride__stock = Vector3(0, -.04, -.11), beta__stock = Vector3(0, -.06, -.07), ninja__stock = Vector3(0, -.03, -.05), r125__stock = Vector3(0, -.03, -.05), r125__yr_len_hoch = Vector3(0, -.05, -.05), r125__yr_len_race = Vector3(0, -.03, -.05), s51__stummel = Vector3(0, 0, -.07), s51e__stummel = Vector3(0, 0, -.07), s50__stummel = Vector3(0, 0, -.06),
	jet__stock = Vector3(0, -.045, -.115), sr50__stock = Vector3(0, -.06, -.02), sr50__enduro = Vector3(0, -.06, -.02), sr50__stummel = Vector3(0, -.05, -.08),
	beta__bt_len_cross = Vector3(0, -.06, -.09), eride__er_len_70 = Vector3(0, -.05, -.14), eride__er_len_hoch = Vector3(0, -.04, -.11), jet__jt_len_nackt = Vector3(0, -.045, -.125), jet__jt_len_carbon = Vector3(0, -.045, -.125), s51e__enduro = Vector3(0, -.08, -.09),
	s51__len_enduro = Vector3(0, -.08, -.09), s51__len_polster = Vector3(0, -.07, -.12), s50__len_polster = Vector3(0, -.06, -.10), sr50__len_stummel = Vector3(0, -.05, -.08), s51__len_strebe = Vector3(0, -.08, -.09), s51e__len_strebe = Vector3(0, -.08, -.09), s51__len_stummel = Vector3(0, 0, -.07), s51e__len_stummel = Vector3(0, 0, -.07), s50__len_stummel = Vector3(0, 0, -.06), s51e__len_evo = Vector3(0, -.08, -.06), s51e__len_tief = Vector3(0, 0, -.07), s51__len_tief = Vector3(0, 0, -.07), s50__len_tief = Vector3(0, 0, -.06)}
const TAKT := 1.0 / 15.0                                                    ## so oft wechselt eine Ziffer hoechstens
static var _merk := {}                                                      ## Hoechsttempo je Aufbau (die Rechnung dauert)

var v: Node3D; var art := ""; var zahl := 0                                 ## zahl = Fahrtempo in der eingestellten Einheit, genau so steht es auch im Bild
var zahl_rad := 0; var ende := 100.0; var km := 0.0; var _km0 := 0.0; var _cfg := {}; var _mph := false; var _gesetzt := {}; var _t := 0.0; var _seit := 9.0; var _zeiger := 0.0; var _kraft := 0.0; var _merker := 0.0; var _eigen: Variant = null; var blick: Node3D; var _n_deckel: MeshInstance3D; var _drossel := false      ## _drossel: haengt ab Werk im Begrenzer, dann blinkt nichts

# ---------------------------------------------------------------- Rechnung (auch fuer die Anzeige im Bild)
static func _spiel() -> Node: var l := Engine.get_main_loop(); return (l as SceneTree).root.get_node_or_null("Game") if l is SceneTree else null
static func metrisch() -> bool: var g := _spiel(); return g == null or bool((g.get("settings") as Dictionary).get("metric", true))
static func faktor() -> float: return 3.6 if metrisch() else 3.6 * MPH
static func tempo(st: Variant) -> float:
	var w := absf(float(st.speed)); if absf(float(st.pitch)) < .04 or bool(st.crashed) or not (bool(st.contact_r) or bool(st.contact_f)): return w
	var q: Vector3 = st.velocity; var x := (st.transform as Transform3D).basis.x.normalized(); return maxf(w, (q - x * q.dot(x)).length())
static func radtempo(st: Variant, fahrt: float) -> float:
	var s := float(st.spin_r); return fahrt if not bool(st.contact_r) else maxf(0.0, fahrt + s * smoothstep(1.0, 2.2, absf(s)))
## Ganze Zahl, die an der Grenze zwischen zwei Werten nicht flackert
static func ruhig(alt: int, x: float) -> int: return alt if absf(x - alt) < .58 else roundi(x)
static func skala(cfg: Dictionary, mindest := 100.0) -> float:
	var k := str(cfg.get("bike", "s51")) + str(cfg.get("parts", {})) + str(cfg.get("setup", {})); if not _merk.has(k):
		if _merk.size() > 200: _merk.clear()
		_merk[k] = Dyno.vmax(Motor.params(cfg), 1.0) * 3.6            # 1.0 = mit Lachgas, ohne Flasche dasselbe
	var w: float = _merk[k] * (1.0 if metrisch() else MPH) * RESERVE; for s: float in SKALEN: if s >= mindest and w <= s: return s
	return SKALEN[-1]
static func material(bike: String, laden: Callable) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = laden.call("res://shaders/moped_%s.gdshader" % DISPLAY.get(bike, "zeigertacho")); m.set_shader_parameter("zeichen", laden.call("res://assets/models/mopeds/tex/tacho_zeichen.png"))
	if bike in ["ninja", "r125"]: m.set_shader_parameter("grund", laden.call("res://assets/models/mopeds/tex/tacho_%s.png" % bike))
	if not DISPLAY.has(bike): m.set_shader_parameter("hellblatt", bike in HELL); m.set_shader_parameter("schein", Color(.95, .74, .44) if bike in HELL else Color(1.0, .80, .50))
	return m

# ---------------------------------------------------------------- am Moped
func neu(bild: Node3D, cfg: Dictionary) -> void:
	if v == null or art != str(bild.bike): v = bild; art = str(bild.bike); _gesetzt.clear(); km = float(START_KM.get(art, 4000.0)); _km0 = km; _eigen = null
	_cfg = cfg; _drossel = art != "eride" and Verschleiss.werksdrossel(Motor.params(cfg)); _skala_setzen(); _seit = 9.0; _kilometer(); _blick_setzen()
func _blick_setzen() -> void:
	if is_instance_valid(blick): blick.queue_free()
	blick = null; var s := v.kn.get("speedo") as Node3D; var k := "%s__%s" % [art, v.varianten.get("lenker", "stock")]; if s == null or not BLICK.has(k): return
	blick = Node3D.new(); blick.name = "speedo_blick"; s.add_child(blick); blick.position = v._ruhe_im_modell(s).basis.inverse() * (BLICK[k] as Vector3)
func _mat() -> ShaderMaterial: return v.mats.get("tacho") as ShaderMaterial
func _setz(m: ShaderMaterial, n: String, w: Variant) -> void:
	if m == null: return
	var k := str(m.get_instance_id()) + n; if _gesetzt.get(k) == w and _gesetzt.has(k): return
	_gesetzt[k] = w; m.set_shader_parameter(n, w)
func _skala_setzen() -> void:
	_mph = not metrisch(); var m := _mat(); if DISPLAY.has(art): _setz(m, "meilen", _mph); return
	ende = skala(_cfg, 60.0 if _mph else 100.0)
	for q: Array in [["skala", ende], ["haupt", 10.0 if ende <= 100.0 else (20.0 if ende <= 200.0 else 40.0)], ["fein", 2.0 if ende <= 100.0 else (5.0 if ende <= 200.0 else 10.0)], ["ortsgrenze", 30.0 if _mph else 50.0], ["meilen", _mph]]: _setz(m, q[0], q[1])
## Zeigerstellung in Grad, 0 = senkrecht nach oben, + = links herum (wie Drehung um die Achse des Zifferblatts)
func winkel(x: float) -> float: return 130.0 - 260.0 * clampf(x / ende, 0.0, 1.03)

func update(st: Variant, dt: float) -> void:
	if v == null: return
	_t += dt; _seit += dt; var f := faktor(); var fahrt := tempo(st); var rad := fahrt if art in ["beta", "ninja", "r125", "fantic", "rieju"] else radtempo(st, fahrt); km += fahrt * dt * .001
	if not DISPLAY.has(art) and v.kn.has("speedo_nadel"):
		var x := rad * f; _zeiger = lerpf(_zeiger, x + (sin(_t * 31.0) * .30 + sin(_t * 17.0) * .25) * clampf(x * .05, 0.0, 1.0), 1.0 - exp(-dt * 13.0)); v._dreh("speedo_nadel", Vector3.UP, deg_to_rad(winkel(_zeiger)))
		var eigen := "tacho__%s__nadel_v" % v.varianten.get("tacho", "stock"); if v.kn.has(eigen): v._dreh(eigen, Vector3.UP, deg_to_rad(winkel(_zeiger)))      # Uhr aus dem Zubehoer
	if absf(fahrt * f - zahl) > 2.0: _seit = 9.0                             # grosser Sprung: sofort zeigen
	var nah := true; var ka := v.get_viewport().get_camera_3d() if v.is_inside_tree() else null; if ka: nah = ka.global_position.distance_squared_to(v.global_position) < 500.0
	if nah and art == "eride": _leistung(st, dt)
	if _seit < TAKT: return
	_seit = 0.0; zahl = ruhig(zahl, fahrt * f); zahl_rad = zahl if rad == fahrt else ruhig(zahl_rad, rad * f); _kilometer_merken()
	if not nah: return
	if _mph == metrisch(): _skala_setzen()
	var m := _mat(); var g := _spiel(); var std := fposmod(float((g.get("state") as Dictionary).get("hour", 12.0)), 24.0) if g else 12.0; var dunkel := _dunkel(g); var e := 1.0 if _mph == false else MPH
	match str(DISPLAY.get(art, "")):
		"tft": _tft(m, st, std, e)
		"lcd": _lcd(m, st, std, e, dunkel)
		"lcdn": _lcdn(m, st, std, e)
		"tftr": _tftr(m, st, std, e)
		_: var z := km * 10.0 * e; _setz(m, "zehntel", int(z) % 1000000); _setz(m, "rolle", snappedf(fposmod(z, 1.0), .04)); _setz(m, "fern", 1.0 if bool(st.headlight) and dunkel else 0.0)
	_tuning(st, e)

func _tft(m: ShaderMaterial, st: Variant, std: float, e: float) -> void:
	var p := Strom.prozent(float(st.akku)); _setz(m, "zahl", zahl_rad); _setz(m, "prozent", p); _setz(m, "akku", p * .01); _setz(m, "stufe", maxi(0, ["eco", "sport", "race"].find(str(st.fahrstufe)))); _setz(m, "laedt", bool(st.laedt)); _setz(m, "minute", int(std * 60.0))
	_setz(m, "rueck", 1.0 if bool(st.laedt) or float(st.throttle) < .03 and absf(float(st.speed)) > 1.5 and bool(st.contact_r) else 0.0)
	_setz(m, "trip_a", int((km - _km0) * 10.0 * e) % 10000); _setz(m, "trip_b", int(fposmod(km * e, 1000.0) * 10.0)); _setz(m, "odo", int(km * e))
## Leistungsbogen: haengt fluessig am Gas, Spannen vor dem Schub fuellt ihn ganz
func _leistung(st: Variant, dt: float) -> void:
	var z := float(st.spann) if float(st.spann) > .02 else clampf(float(st.load), 0.0, 1.0) * .7; _kraft = lerpf(_kraft, z, 1.0 - exp(-dt * 20.0)); _setz(_mat(), "kraft", snappedf(_kraft, .008))
func _lcd(m: ShaderMaterial, st: Variant, std: float, e: float, dunkel: bool) -> void:
	var lauf := bool(st.engine_on); var zuend := lauf or bool(st.headlight); var bl: Array = v.anbau._faden if v.anbau and v.anbau.get("_faden") is Array else [0.0, 0.0]; var warn := bool(st.crashed) and float(v._blk_alt) > .5
	_setz(m, "zahl", zahl); _setz(m, "an", 1.0 if zuend else 0.0); _setz(m, "licht", 1.0 if bool(st.headlight) else 0.0); _setz(m, "drehzahl", snappedf((float(st.rpm) if lauf else 0.0) / 12000.0, 1.0 / 60.0)); _setz(m, "gang", maxi(0, int(st.gear))); _setz(m, "minute", int(std * 60.0))
	_setz(m, "rot_ab", snappedf(float(st.rpm_max) / 12000.0, .01)); _setz(m, "blitz", 1.0 if bool(st.limiter) and not _drossel and fmod(_t, .16) < .08 else 0.0); _setz(m, "leer", 1.0 if int(st.gear) == 0 else 0.0); _setz(m, "oel", 0.0 if lauf else 1.0); _setz(m, "fern", 1.0 if bool(st.headlight) and dunkel else 0.0)
	_setz(m, "blink_l", 1.0 if warn or float(bl[0]) > .4 else 0.0); _setz(m, "blink_r", 1.0 if warn or float(bl[1]) > .4 else 0.0); _setz(m, "odo", int(km * e) % 100000); _setz(m, "trip", int((km - _km0) * 10.0 * e) % 10000)
## Ninja: helles Display, Drehzahlband bis 12 000 (Balken je 500), Kilometer sechsstellig
func _lcdn(m: ShaderMaterial, st: Variant, std: float, e: float) -> void:
	var lauf := bool(st.engine_on); _setz(m, "zahl", zahl); _setz(m, "an", 1.0 if lauf or bool(st.headlight) else 0.0); _setz(m, "licht", 1.0 if bool(st.headlight) else 0.0); _setz(m, "drehzahl", snappedf((float(st.rpm) if lauf else 0.0) / 12000.0, 1.0 / 48.0)); _setz(m, "minute", int(std * 60.0))
	_setz(m, "rot_ab", snappedf(float(st.rpm_max) / 12000.0, .01)); _setz(m, "blitz", 1.0 if bool(st.limiter) and not _drossel and fmod(_t, .16) < .08 else 0.0); _setz(m, "odo", int(km * e) % 1000000)
	_n_lampe(lauf and int(st.gear) == 0)
## R125: Farbdisplay mit Bogen bis 13 000, Gang, Tank und Uhr. TCS blinkt, wenn das Hinterrad unter Gas durchrutscht
func _tftr(m: ShaderMaterial, st: Variant, std: float, e: float) -> void:
	var lauf := bool(st.engine_on); _setz(m, "zahl", zahl); _setz(m, "an", 1.0 if lauf or bool(st.headlight) else 0.0); _setz(m, "drehzahl", snappedf((float(st.rpm) if lauf else 0.0) * .001, .1)); _setz(m, "gang", maxi(0, int(st.gear))); _setz(m, "minute", int(std * 60.0)); _setz(m, "odo", int(km * e) % 1000000)
	_setz(m, "blitz", 1.0 if bool(st.limiter) and not _drossel and fmod(_t, .16) < .08 else 0.0); _setz(m, "tank", snappedf(float(st.tank), .01) if float(st.tank) >= 0.0 else .8); _setz(m, "regelt", bool(st.contact_r) and float(st.spin_r) > 2.0 and fmod(_t, .3) < .15)
## Leerlauf-Lampe der Ninja: Das gruene N steht fest im Modell, mit eingelegtem Gang liegt ein dunkles Plaettchen darueber (Mass aus dem Modell)
func _n_lampe(an: bool) -> void:
	if not is_instance_valid(_n_deckel):
		var t := v.find_child("tacho__stock", true, false) as Node3D; if t == null: return
		var f := StandardMaterial3D.new(); f.albedo_color = Color(.055, .055, .06, .95); f.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; f.roughness = .8
		var q := PlaneMesh.new(); q.size = Vector2(.0072, .0086); q.material = f; _n_deckel = MeshInstance3D.new(); _n_deckel.name = "n_deckel"; _n_deckel.mesh = q; _n_deckel.position = Vector3(-.0723, -.0002, .00245); _n_deckel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _n_deckel.visibility_range_end = 6.0; t.add_child(_n_deckel)
	_n_deckel.visible = not an
## Digitaltacho aus dem Tuningteile-Regal: dieselbe Zahl, dieselbe Einheit
func _tuning(st: Variant, e: float) -> void:
	var m: Variant = v.anbau.mats.get("display") if v.anbau and v.anbau.get("mats") is Dictionary else null; if m is ShaderMaterial: _setz(m, "kmh", zahl_rad); _setz(m, "gang", maxi(0, int(st.gear))); _setz(m, "meilen", _mph); _setz(m, "km", snappedf((km - _km0) * e, .1))
func licht(vorn: float) -> void: if v and not DISPLAY.has(art): _mat().set_shader_parameter("an", vorn)

func _dunkel(g: Node) -> bool:
	var w: Variant = g.get("world") if g else null; var h: Variant = w.sys.get("sky") if w is Node and w.get("sys") is Dictionary else null; if h is Node and h.get("nacht") != null: return float(h.nacht) > .5
	var s := float((g.get("state") as Dictionary).get("hour", 12.0)) if g else 12.0; return s > 20.5 or s < 5.5
## Kilometerstand steht beim Moped im Spielstand, wie der Pflegezustand
func _kilometer() -> void:
	var c: Variant = v._eigener_eintrag(); if not c is Dictionary: return
	var d := c as Dictionary; if _eigen != null and is_same(_eigen, d): return
	_eigen = d; var s: Variant = d.get("km"); km = clampf(float(s), 0.0, 99999.0) if s is float or s is int else km; _km0 = km
func _kilometer_merken() -> void:
	_merker += 1.0; if _merker < 15.0: return
	_merker = 0.0; _kilometer(); if _eigen is Dictionary and is_same(_eigen, v._eigener_eintrag()): var n := snappedf(km, .001); if n != (_eigen as Dictionary).get("km"): (_eigen as Dictionary).km = n
