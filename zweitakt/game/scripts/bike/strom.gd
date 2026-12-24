extends RefCounted
## AKKU UND FAHRSTUFE der E Ride. bike.gd legt es nur fuer elektrische Mopeds an und ruft je Physik-Takt takt().
## Gespeichert im Spielstand: bikes.<id>.akku 0..1, fahrstufe "eco|sport|race". Laden: bike/laden.gd
const STUFEN := ["eco", "sport", "race"]
const NAME := {eco = "ECO", sport = "SPORT", race = "RACE"}
const FARBE := {eco = Color("#57c96b"), sport = Color("#ff9f2e"), race = Color("#ff5147")}
const WH_KM := {eco = 45.0, sport = 60.0, race = 85.0}
const KRAFT := {eco = 0.45, sport = 0.75, race = 1.0}
const TEMPO := {eco = 45.0, sport = 80.0, race = 0.0}                       ## km/h, 0 = keine eigene Grenze
const HALB := 0.10                          ## darunter halbe Kraft
const NOT_KMH := 25.0                       ## leer: so schnell kommt sie immer noch heim
const FREI := ["rennen", "wette", "netz", "zeit", "duell"]                  ## hier kostet Fahren keinen Strom
var id := ""; var akku := 1.0; var stufe := "sport"; var frei := false; var eigen := false
var _wh := 3600.0; var _grenze := 0.0; var _merk := 0.0; var _warn := 1.0; var _lern := 0.0; var _alt := -1.0; var _satt := false

func _init() -> void:
	var e := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Events"); if e == null: return
	e.mission_started.connect(func(d: Dictionary) -> void: frei = str(d.get("typ", "")) in FREI); e.mission_ended.connect(func(_d: Dictionary, _o: bool) -> void: frei = false)

static func eintrag(id_: String) -> Dictionary:
	var g := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game"); if g == null: return {}
	var b: Variant = g.state.get("bikes", {}); return b.get(id_, {}) if b is Dictionary else {}
static func prozent(x: float) -> int: return clampi(ceili(x * 100.0 - 0.01), 0, 100)

func setup(b: Node) -> void:
	id = str(b.cfg.get("bike", "")); _wh = maxf(float(b.p.akku_wh), 100.0); _grenze = float(b.p.v_grenze); eigen = not bool(b.cfg.get("leihe", false)) and not b.remote and not eintrag(id).is_empty()
	var e := eintrag(id) if eigen else b.cfg as Dictionary; akku = clampf(float(e.get("akku", 1.0)), 0.0, 1.0); stufe = str(e.get("fahrstufe", "sport")); if not stufe in STUFEN: stufe = "sport"
	_warn = 1.0 if akku > 0.2 else akku; _alt = akku; _setze(b)

## Kraft und Tempogrenze an den Motor: die kleinste Grenze zaehlt
func _setze(b: Node) -> void:
	var t := float(TEMPO[stufe]); if _grenze > 0.0: t = _grenze if t <= 0.0 else minf(t, _grenze)
	var k := float(KRAFT[stufe]); if akku < HALB: k = minf(k, 0.5)
	if akku <= 0.0: k = 0.25; t = NOT_KMH
	b.motor.kraft_x = k; b.motor.tempo = t / 3.6; b.motor.leer = akku <= 0.0; b.st.akku = akku; b.st.fahrstufe = stufe

func takt(b: Node, dt: float) -> void:
	var m: RefCounted = b.motor; var ds: float = maxf(absf(b.st.speed), absf(b.wr.w) * b.wr.R) * dt; var alt := akku
	if not frei and eigen and ds > 0.0:
		var je := ds * 0.001 * float(WH_KM[stufe]) / _wh
		if m.throttle > 0.05: akku -= je * maxf(m.throttle, 0.35)
		elif b.wr.contact and m.reku > 0.2: akku += je * (0.45 if b.st.brake_light else 0.15)
		akku = clampf(akku, 0.0, 1.0)
	if akku != alt: _setze(b)
	m.halt += ((clampf((0.056 - b.st.pitch - 0.10 * b._w.dot(b._B.x)) / 0.016, 0.25, 1.0) if m.hilfe and b._wh == 0 else 1.0) - m.halt) * 0.4
	_merk += dt
	if _merk > 1.0:
		_merk = 0.0; if not eigen: return
		var e := eintrag(id); if e.is_empty(): return
		if absf(float(e.get("akku", 1.0)) - _alt) > 0.0005: akku = clampf(float(e.akku), 0.0, 1.0); _setze(b)      # laden.gd oder die Garage hat inzwischen geladen
		e.akku = akku; e.fahrstufe = stufe; _alt = akku; _warnen(b)

func _warnen(b: Node) -> void:
	if akku > 0.25: _warn = 1.0
	if not b.crash.mine(b): return
	if akku <= 0.0 and _warn > 0.0: _warn = 0.0; b._emit("toast", ["Akku leer", "Sie fährt noch 25 km/h. In der Werkstatt, beim Händler und an der Tankstelle lädt sie von selbst.", "bad"])
	elif akku > 0.0 and akku <= HALB and _warn > HALB: _warn = HALB; b._emit("toast", ["Noch %d %%" % prozent(akku), "Sie hat nur noch die halbe Kraft. Bald laden!", "warn"])
	elif akku > HALB and akku <= 0.2 and _warn > 0.2: _warn = 0.2; b._emit("toast", ["Akku wird schwach", "Reicht noch rund %d Kilometer." % maxi(1, roundi(akku * _wh / float(WH_KM[stufe]))), "warn"])

func schalten(b: Node, d: int) -> void:
	var i := clampi(STUFEN.find(stufe) + d, 0, 2); if STUFEN[i] == stufe: return
	stufe = STUFEN[i]; _setze(b); var e := eintrag(id); if eigen and not e.is_empty(): e.fahrstufe = stufe
	if b.crash.mine(b) and DisplayServer.get_name() != "headless": load("res://scripts/audio/sfx.gd").go("ui_klick", null, -5.0, 0.9 + 0.12 * STUFEN.find(stufe))

## Die ersten zwei Male: wie das Vorderrad hochkommt
func lernen(b: Node, dt: float) -> void:
	if b.st.wheelie: _lern = -1.0e9; return
	if b._gas > 0.8 and b.st.speed > 3.0: _lern += dt
	if _lern > 9.0: _lern = -40.0; var k: String = b._taste("kupplung"); b._hinweis("schub", 2, "Vorderrad hoch", "Halte [%s], gib Gas und lass [%s] los." % [k, k])
