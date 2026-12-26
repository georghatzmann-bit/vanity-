extends Node3D
## So klingt ein krankes Moped. Liest nur bike.verschleiss (Defekte und Zustand je Teil) und bike.hitze, setzt nichts am Fahrverhalten.
## Vorwarnung = leise, kaputt = laut, notduerftig geflickt = noch zu ahnen. Wird von engine_audio.gd angelegt (nur eigenes Moped).
##   leck       loser oder gerissener Kruemmer, undichte Dichtung: puffert bei jeder Umdrehung      klingeln  Klopfen, Kolben wird zu heiss
##   lager      Kurbelwelle mahlt      scheppern  Auspuff schlaegt am Halter      pfeifen  Falschluft      heulen  Kupplung rutscht
##   knallen    Zuendung stimmt nicht: Unverbranntes knallt im Auspuff      heult   trockenes Radlager
##   kette      Kette rasselt      quietschen/mahlen  Bremse ohne Belag      eiern  krumme Felge streift      walken  platter Reifen
const Sfx := preload("res://scripts/audio/sfx.gd")
const TON := {
	kolben_klemmer = {klingeln = 1.0}, kolben_fresser = {klingeln = .8, lager = .6}, kolbenring = {leck = .15}, kw_lager = {lager = 1.0}, simmerring = {pfeifen = .8},
	fussdichtung = {leck = .55, pfeifen = .3}, kopfdichtung = {leck = .7, pfeifen = .5}, luftfilter_zu = {}, schwimmer = {}, vergaser_zu = {pfeifen = .25},
	kruemmer_lose = {leck = .9, scheppern = .45}, kruemmer_riss = {leck = 1.0, scheppern = .25}, auspuff_halter = {scheppern = 1.0, schleift = 1.0},
	kupplung_belag = {heulen = .6}, kette_lang = {kette = .9}, ritzel_zaehne = {kette = .6}, kette_riss = {}, platt_h = {walken_h = 1.0}, platt_v = {walken_v = 1.0},
	speichen_lose = {ticken = 1.0}, felge_krumm = {eiern = 1.0, ticken = .3}, bremsbelag = {quietschen = 1.0, mahlen = .9},
	kerze_veroelt = {knallen = .5}, unterbrecher = {knallen = 1.0}, zuendspule = {knallen = .8}, ziehkeil = {lager = .3},
	kolben_loch = {klingeln = 1.0, leck = .8}, membran_bruch = {knallen = .6, pfeifen = .3}, kette_ab = {kette = 1.0}, radlager = {heult = .9}, riemen_rutscht = {heulen = .8}, riemen_riss = {kette = .7, scheppern = .4}, rollen_platt = {lager = .25},
	kuehler_leck = {pfeifen = .5}, oel_niedrig = {lager = .4}, nockenwelle = {lager = .45}, motorlager = {kette = .7}, bremse_luft = {}, gabel_krumm = {eiern = .7},
}
const STAERKE := {warnung = .42, defekt = 1.0, geflickt = .25}
var _ea: Node3D; var _v: Node; var _soll := {}; var _ist := {}; var _bremse := 0.0; var _lager := 0.0; var _t := 0.0; var _tick := 0.0; var _heiss := 0.0; var _patsch := 1.0

func setup(ea: Node3D) -> void: _ea = ea; name = "Defekte"

func _anschluss(bike: Node) -> void:
	var v: Variant = bike.get("verschleiss") if bike else null; v = v if v is Node and is_instance_valid(v) else null
	if v == _v: return
	_v = v; _soll = {}
	if _v == null: return
	for s: String in ["warnung", "defekt", "geflickt"]: if _v.has_signal(s): _v.connect(s, func(_d: Dictionary) -> void: _lesen())
	if _v.has_signal("defekt"): _v.connect("defekt", _passiert)
	if _v.has_signal("geaendert"): _v.connect("geaendert", _lesen)
	_lesen()

## Welche Krankheiten gibt es gerade, und wie laut?
func _lesen() -> void:
	_soll = {}; if not is_instance_valid(_v): return
	for d: Dictionary in _v.defekte():
		var x := float(STAERKE.get(str(d.get("stufe", "defekt")), 1.0)); var t: Dictionary = TON.get(str(d.get("art_id", d.id)), {})
		for k: String in t: _soll[k] = maxf(float(_soll.get(k, 0.0)), float(t[k]) * x)
	if _v.has_method("pflege_laut"): var pf: Dictionary = _v.pflege_laut(); for k: String in pf: _soll[k] = maxf(float(_soll.get(k, 0.0)), float(pf[k]))      # lange nicht gepflegt: die Kette rasselt, die Bremse quietscht
	_bremse = smoothstep(.45, .12, float(_v.zustand("bremsen"))); _lager = smoothstep(.40, .08, float(_v.zustand("felgen")))

func _passiert(d: Dictionary) -> void:
	if d.id in ["kolben_fresser", "kw_lager"]: _ea.klemm_stumm = 1.5                      # den Schlag selbst spielt verschleiss.gd

func _hol(k: String, dt: float) -> float: var x := move_toward(float(_ist.get(k, 0.0)), float(_soll.get(k, 0.0)), dt * 1.4); _ist[k] = x; return x
static func _db(x: float) -> float: return linear_to_db(x) if x > .004 else -60.0

func update_state(st: RefCounted, dt: float, bike: Node) -> void:
	_t -= dt; if _t <= 0.0: _t = .5; _anschluss(bike); if is_instance_valid(_v): _lesen()
	var r: Node3D = _ea.roll; if r == null: return
	var v := absf(st.speed); var last: float = st.load; var rpm: float = _ea.rpm; var u := clampf(rpm / 7000.0, 0.0, 1.4); var rollt: bool = not st.crashed and v > .6
	# --- Motor. Klopfen kommt auch ganz ohne Defekt, wenn er zu heiss laeuft (magere Duese, zu viel Vorzuendung)
	var h := float(bike.get("hitze")) if bike and bike.get("hitze") != null else 0.0; var strom: bool = bike != null and bike.get("motor") != null and bike.motor.elektro; if strom: _ea.klemm_stumm = 1.0      # E Ride: der Regler schaltet lautlos ab, da klemmt kein Kolben
	_heiss = lerpf(_heiss, 0.0 if strom else smoothstep(.87, .97, h), 1.0 - exp(-dt * 3.0))
	var kl := maxf(_hol("klingeln", dt), _heiss) * smoothstep(.20, .70, last) * smoothstep(1800.0, 4200.0, rpm); _ea.zusatz("klingeln", _db(kl) + 5.0)
	_ea.zusatz("leck", _db(_hol("leck", dt) * (.35 + .65 * last)) + 3.0); _ea.zusatz("lager", _db(_hol("lager", dt) * (.45 + .55 * u)) - 5.0)
	var an: bool = _ea._on and _ea._gain > .3
	r.lv("falschluft", _hol("pfeifen", dt) * (1.0 - .75 * last) if an else 0.0, .80 + .30 * u, dt, 5.0, 8.0, Vector3(0, .5, -.05))
	var sch := _hol("scheppern", dt); var ruettel := clampf(1.25 - rpm / 6500.0, .30, 1.0)                                 # im Standgas klappert er am schlimmsten
	r.lv("blech_scheppert", sch * ruettel if an else sch * clampf(v / 12.0, 0.0, .6) * float(rollt), clampf(.55 + rpm / 7000.0, .6, 1.7) if an else .7, dt, 10.0, 10.0, Vector3(.2, .3, .5))
	var neig := _hol("schleift", dt) * smoothstep(.12, .42, float(st.lean))      # der Auspuff haengt rechts herunter
	r.schleift = neig * clampf(v / 6.0, 0.0, 1.0) * float(rollt and st.contact_r)
	var kn := _hol("knallen", dt)
	if kn > .1 and an and rpm > 2400.0:
		_patsch -= dt * (.4 + last)
		if _patsch <= 0.0: _patsch = randf_range(.5, 3.2) / kn; _ea._pop(randf_range(.25, .5 + .5 * kn))
	var mo: Variant = bike.get("motor") if bike else null; var kup_heiss := float(mo.rutscht) * float(st.engine_on) if mo is RefCounted else 0.0      # zu oft geschnalzt: sie schabt trocken, bis sie abgekuehlt ist
	var rutscht := maxf(_hol("heulen", dt), kup_heiss * .8) * last * clampf((rpm - 3000.0) / 4000.0, 0.0, 1.0); r.lv("radlager", maxf(rutscht * .8, maxf(_lager, _hol("heult", dt)) * clampf(v / 9.0, 0.0, 1.0) * .7 * float(rollt)), clampf(.7 + rpm / 9000.0, .6, 1.8) if rutscht > .05 else clampf(v / 10.0, .3, 2.2), dt, 6.0, 6.0)
	# --- Antrieb und Raeder. Alle Radgeraeusche laufen mit der echten Raddrehung (Bezug 6 m/s)
	r.lv("kette_rasselt", _hol("kette", dt) * clampf(v / 7.0, .25, 1.2) * (1.15 - .55 * last) if rollt and st.contact_r else 0.0, clampf(.45 + v / 14.0, .5, 2.0), dt, 9.0, 9.0, Vector3(0, .3, .35))
	var dreh := clampf(v / 6.0, .2, 3.2)
	r.lv("rad_eiert", _hol("eiern", dt) * clampf(v / 5.0, 0.0, 1.0) if rollt and st.contact_f else 0.0, dreh, dt, 8.0, 10.0, Vector3(0, .3, -.6))
	var pl := maxf(_hol("walken_h", dt) * float(st.contact_r), _hol("walken_v", dt) * float(st.contact_f)); r.lv("platt_walkt", pl * clampf(v / 5.0, .15, 1.0) if rollt else 0.0, dreh, dt, 10.0, 10.0)
	var tick := _hol("ticken", dt)
	if tick > .05 and rollt and v > 1.2: _tick -= dt * v; if _tick <= 0.0: _tick += 1.83 if v < 9.0 else 3.66; Sfx.go("schalt_klack", st.pos_f, -9.0 + 5.0 * tick, 1.7)
	# --- Bremse: ohne Belag quietscht sie beim Anhalten und mahlt Metall auf Metall. Duenne Belaege quietschen schon vorher leise
	var br := maxf(st.brake_f, st.brake_r) if rollt else 0.0; var q := maxf(_hol("quietschen", dt), _bremse * .4); var m := _hol("mahlen", dt)
	r.lv("bremse_quietscht", q * smoothstep(.1, .5, br) * clampf((13.0 - v) / 9.0, .12, 1.0), .92 + v * .006 + .05 * br, dt, 14.0, 16.0, Vector3(0, .3, -.4))
	r.lv("bremse_schleift", m * smoothstep(.05, .5, br) + m * .12 * float(rollt), dreh, dt, 14.0, 14.0, Vector3(0, .3, .4))
