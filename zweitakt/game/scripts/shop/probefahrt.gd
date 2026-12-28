extends Node
## PROBEFAHRT beim Zweirad-Händler: 2 Minuten auf einem Leihmoped in Serie. Kostet nichts, Schäden zahlt der Händler, Spielstand und eigenes Moped bleiben unberührt.
## Läuft neben jedem Spielstand her: Game.state.current ändert sich nie, geliehen wird nur das Moped unter dem Fahrer (wie bei den Jobs).
##
##   start(id) -> bool     prüft, blendet um, setzt den Fahrer vor das Tor. Grund für ein Nein steht in `grund` und kommt als Meldung.
##   stop(grund := "abbruch")   sofort zurück zum Händler (zeit | abbruch | flucht | gewechselt | weg)
##   laeuft() -> bool      rest() -> float Sekunden      id_leih: String
##   signal gestartet(id) · tick(rest) · beendet(id, grund)
## HUD: Events.mission_started/updated/ended mit quelle = "probefahrt" (gleiche Felder wie bei den Jobs).
## showroom: Verkaufsraum (für den Startplatz und damit das Podest solange leer ist); ohne ihn zählt landmarks.spot("haendler").
signal gestartet(id: String)
signal tick(rest: float)
signal beendet(id: String, grund: String)
const DAUER := 120.0
const RUFWEITE := 750.0                              ## ab hier ruft der Händler an
const ENDE_WEIT := 1050.0                            ## ab hier wird gezählt, dann ist der Tank leer
const FRIST := 12.0
const NACHSPIEL := 90.0                              ## so lange wartet er höchstens, wenn die Polizei hinter dir her ist
const WER := "Händler"
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const LOS := ["Zwei Minuten. Und bitte nicht wheelen. Na gut, einmal.", "Schlüssel steckt. Der Sprit reicht genau für zwei Minuten.", "Bring es heil zurück. Oder wenigstens am Stück."]
const WEIT := ["Ich seh dich noch. Aber nur knapp.", "Die Probefahrt geht ums Dorf, nicht ans Meer.", "Du fährst in die falsche Richtung. Der Laden ist hinten."]
const HALBZEIT := ["Eine Minute noch. Gefällt es dir?", "Halbzeit. Ich hab die Rechnung schon mal gedruckt."]
const KNAPP := ["Zehn Sekunden. Ich hol dich gleich."]
const STURZ := ["Das war ein Vorführmoped. Jetzt ist es ein Unfallmoped.", "Alles gut, zahlt die Versicherung. Glaube ich.", "Den Kratzer hatte es schon. Den daneben auch."]
const LEER := ["Tank leer. Ich fülle bei Probefahrten nur einen halben Liter ein. Rate mal, warum.", "Schöner Fluchtversuch. Dein eigenes Moped steht übrigens noch bei mir.", "Du bist der Dritte heute. Der Anhänger ist schon unterwegs."]
const ZURUECK := {zeit = ["Und? Einpacken oder zum Mitnehmen?", "Zeit um. Das Grinsen darfst du behalten."], flucht = ["Der Anhänger kostet nichts. Die Blicke schon."], abbruch = ["Schon fertig? Na dann."]}
const FREMD := {werkstatt = "Finger weg vom Schraubenschlüssel. Das ist mein Moped.", mcdonalds = "Wehe, da kommt Ketchup auf den Sitz.", edeka = "Das Moped ist kein Einkaufswagen.", polizei = "Mit meinem Moped zur Polizei? Mutig."}
var showroom: Node3D
var grund := ""
var id_leih := ""
var _rest := 0.0
var _flucht := 0.0
var _nach := 0.0
var _gerufen := 0.0
var _gesagt := {}
var _eigen := ""
var _platz := Transform3D()
var _laden := Vector3.ZERO
var _parkt: Node3D
var _blende: CanvasLayer
var _wechselt := false
var _t := 0.0
var _rng := RandomNumberGenerator.new()

func _init() -> void: name = "Probefahrt"; add_to_group("probefahrt"); process_mode = Node.PROCESS_MODE_PAUSABLE
func _ready() -> void:
	_rng.randomize(); set_physics_process(false)
	Events.crash.connect(func(stoss: float, _p: Vector3) -> void: if laeuft() and stoss > 4.0 and is_same(_moped(), Game.player): _sag(STURZ, 3.5, 6.0))
	Events.zone_entered.connect(func(z: String, _d: Dictionary) -> void: if laeuft() and FREMD.has(z) and not _gesagt.has(z): _gesagt[z] = true; Events.say.emit(WER, FREMD[z], 3.5))
	Events.bike_config_changed.connect(_gewechselt)
func laeuft() -> bool: return id_leih != ""
func rest() -> float: return maxf(0.0, _rest)
func _moped() -> Node3D: return Game.player if is_instance_valid(Game.player) and Game.player.is_inside_tree() and Game.player.has_method("setup") else null
func _nein(t: String) -> bool: grund = t; Events.toast.emit("Keine Probefahrt", t, "warn"); return false
func _sag(l: Array, sek := 3.5, sperre := 0.0) -> void:
	if sperre > 0.0 and _gerufen > 0.0: return
	_gerufen = maxf(_gerufen, sperre); Events.say.emit(WER, _strom(l[_rng.randi() % l.size()]), sek)
## Bei der E Ride ist nicht der Tank leer, sondern der Akku
func _strom(t: String) -> String:
	return t if not Game.elektrisch(id_leih) else t.replace("Der Sprit reicht", "Der Akku reicht").replace("Tank leer. Ich fülle bei Probefahrten nur einen halben Liter ein.", "Akku leer. Ich lade bei Probefahrten nur ein bisschen auf.").replace("der Tank leer", "der Akku leer").replace("s Sprit", "s Strom")

## Darf man gerade? Leerer Text = ja (fürs Menü, um den Knopf auszugrauen)
func geht(id: String) -> String:
	if not (Game.catalog.get("bikes", {}) as Dictionary).has(id): return "Dieses Moped gibt es nicht."
	if Fahrzeug.datei(id) == "": return "Das %s ist noch nicht geliefert." % Fahrzeug.wort(id)
	if laeuft() or _wechselt: return "Du fährst doch schon Probe."
	if _moped() == null: return "Du musst erst auf deinem Moped sitzen."
	if bool(Game.player.get("st").crashed) if Game.player.get("st") else false: return "Steh erst mal wieder auf."
	if Game.fuss and not Game.fuss.moped_da(): return "Dein eigenes Moped muss dabei sein. Hol es erst her."
	var j := get_tree().get_first_node_in_group("jobs"); if j and j.get("current") is Dictionary and not (j.current as Dictionary).is_empty(): return "Bring erst deinen Auftrag zu Ende."
	if _gesucht > 0: return "Mit Blaulicht im Rücken gibt es keine Probefahrt."
	return ""
var _gesucht := 0
func _enter_tree() -> void: if not Events.wanted_changed.is_connected(_wanted): Events.wanted_changed.connect(_wanted)
func _wanted(n: int) -> void: _gesucht = n

func start(id: String) -> bool:
	var g := geht(id); if g != "": return _nein(g)
	grund = ""; _wechselt = true; await _dunkel(true)
	var b := _moped(); if b == null: _wechselt = false; _dunkel(false); return _nein("Du musst erst auf deinem Moped sitzen.")
	id_leih = id; _eigen = str(Game.state.get("current", "")); _rest = DAUER; _flucht = 0.0; _nach = 0.0; _gerufen = 0.0; _gesagt.clear(); _t = 0.0
	_platz = _start_platz(); _laden = _platz.origin; _verschleiss(b, id); _parken(true)
	if showroom and showroom.has_method("verliehen"): showroom.verliehen(id, true)
	var c: Dictionary = Game.stock_config(id); c.kennzeichen = {text = "060 PRB", farbe = "schwarz"}; c.leihe = true
	b.setup(c); _setzen(b, _platz); Events.mission_started.emit(_daten()); gestartet.emit(id); set_physics_process(true); await get_tree().create_timer(.25).timeout
	_wechselt = false; _dunkel(false); _sag(LOS, 4.5); return true

func stop(warum := "abbruch") -> void:
	if not laeuft() or _wechselt: return
	_wechselt = true; set_physics_process(false); var id := id_leih; var b := _moped()
	if warum != "gewechselt" and b: b.set_input_enabled(false); await _dunkel(true); b = _moped()
	id_leih = ""; _parken(false)
	if showroom and is_instance_valid(showroom) and showroom.has_method("verliehen"): showroom.verliehen(id, false)
	if b:
		_verschleiss(b, ""); b.set_input_enabled(true)
		if warum != "gewechselt": b.setup(Game.config()); _setzen(b, _platz)
	var d := _daten(); d.zeit_rest = 0.0; Events.mission_ended.emit(d, warum != "flucht"); beendet.emit(id, warum)
	if warum != "gewechselt": await get_tree().create_timer(.2).timeout
	_wechselt = false; _dunkel(false); if ZURUECK.has(warum): _sag(ZURUECK[warum], 4.0)

func _setzen(b: Node3D, x: Transform3D) -> void:
	if b.has_method("reset_upright") and b.get("st") and b.st.crashed: b.reset_upright()
	b.teleport(x.origin, x.basis.get_euler().y); if is_instance_valid(Game.camera) and Game.camera.has_method("reset_physics_interpolation"): Game.camera.reset_physics_interpolation()
func _start_platz() -> Transform3D:
	if is_instance_valid(showroom) and showroom.has_method("start_platz"): return showroom.start_platz()
	var lm: Node = Game.world.sys.get("landmarks") if is_instance_valid(Game.world) and "sys" in Game.world else null
	if lm and lm.has_method("ort") and not (lm.ort("haendler") as Dictionary).is_empty(): return lm.spot("haendler_probe" if not (lm.ort("haendler_probe") as Dictionary).is_empty() else "haendler")
	return Game.player.global_transform

## Das eigene Moped wartet solange beim Händler
func _parken(an: bool) -> void:
	if is_instance_valid(_parkt): _parkt.queue_free()
	_parkt = null
	if not an or DisplayServer.get_name() == "headless": return
	var x := Transform3D(); if is_instance_valid(showroom) and showroom.has_method("warte_platz"): x = showroom.warte_platz()
	else: x = _platz.translated_local(Vector3(2.4, 0, 1.5))
	_parkt = Fahrzeug.sicht(str(Game.config().get("bike", "s51"))); get_tree().root.add_child(_parkt); _parkt.setup(str(Game.config().get("bike", "s51")), Game.config()); _parkt.global_transform = x; if _parkt.has_method("parken"): _parkt.parken(true)

## Verschleiss rechnet solange auf einem losen Zettel: am eigenen Moped geht nichts kaputt und nichts wird heimlich heil
func _verschleiss(b: Node3D, id: String) -> void:
	var v: Node = null
	for n in get_tree().get_nodes_in_group("verschleiss"): if n.get_parent() == b: v = n
	if v == null or not v.has_method("an"): return
	if id != "":
		if b.has_method("faktoren") and v.get("NEUTRAL") is Dictionary: b.faktoren((v.get("NEUTRAL") as Dictionary).duplicate())
		v.an(Game.stock_config(id)); v.set("sperre", true)
	else: v.set("sperre", false); v.set("_von_hand", false); v.set("_an_war", false)

func _gewechselt() -> void:                          ## in der Garage umgebaut oder Moped gekauft: dann ist die Probefahrt vorbei (bike.gd hat schon umgestellt)
	if laeuft() and not _wechselt: stop.call_deferred("gewechselt")

func _physics_process(dt: float) -> void:
	var b := _moped()
	if b == null or Game.in_menu: _abbruch_ohne_moped(); return
	_gerufen = maxf(0.0, _gerufen - dt); var a := Vector2(b.global_position.x - _laden.x, b.global_position.z - _laden.z).length()
	_rest -= dt
	if a > ENDE_WEIT:
		if _flucht <= 0.0: Events.toast.emit("Dreh um!", _strom("Noch %d Sekunden, dann ist der Tank leer." % int(FRIST)), "warn")
		_flucht += dt
	else:
		if _flucht > 0.0: _gerufen = 0.0; _sag(["Na also. Geht doch."], 3.0)
		_flucht = 0.0
	if a > RUFWEITE and _flucht <= 0.0: _sag(WEIT, 3.5, 14.0)
	if _rest < DAUER * .5 and not _gesagt.has("halb"): _gesagt.halb = true; _sag(HALBZEIT)
	if _rest < 10.0 and not _gesagt.has("knapp"): _gesagt.knapp = true; _sag(KNAPP, 3.0)
	if _flucht > FRIST: _tank_leer(b); return
	if _rest <= 0.0:
		if _gesucht > 0 and _nach < NACHSPIEL:
			_nach += dt; if not _gesagt.has("blau"): _gesagt.blau = true; Events.say.emit(WER, "Ist das Blaulicht? Dann komm erst zurück, wenn es aus ist.", 4.0)
		elif bool(b.st.crashed) and _nach < 4.0: _nach += dt
		else: stop("zeit"); return
	_t += dt; if _t >= .1: _t = 0.0; tick.emit(rest()); Events.mission_updated.emit(_daten(a))

func _tank_leer(b: Node3D) -> void:
	set_physics_process(false); var id := id_leih; b.set_input_enabled(false); if b.get("motor"): b.motor.running = false
	_gerufen = 0.0; _sag(LEER, 5.0); await get_tree().create_timer(4.2, false).timeout
	if id_leih == id and not _wechselt: stop("flucht")

## Hauptmenü oder Moped weg: leise beenden, nichts versetzen
func _abbruch_ohne_moped() -> void:
	set_physics_process(false); var id := id_leih; id_leih = ""; _wechselt = false; _parken(false); _dunkel(false)
	if is_instance_valid(showroom) and showroom.has_method("verliehen"): showroom.verliehen(id, false)
	var d := _daten(); Events.mission_ended.emit(d, false); beendet.emit(id, "weg")

func _daten(a := 0.0) -> Dictionary:
	var n := str((Game.catalog.bikes.get(id_leih, {}) as Dictionary).get("name", "Moped")); var hin := "Fahr eine Runde ums Dorf"
	if _flucht > 0.0: hin = _strom("Dreh um! Noch %d s Sprit" % ceili(FRIST - _flucht))
	elif _rest <= 0.0: hin = "Häng die Polizei ab"
	elif a > RUFWEITE: hin = "Zurück Richtung Laden"
	return {id = "probefahrt", quelle = "probefahrt", titel = "Probefahrt: " + n, name = "Probefahrt: " + n, text = "Zwei Minuten, dann holt dich der Händler zurück. Schäden kosten nichts.", hinweis = hin, zeit_rest = rest(), zeit = DAUER, symbol = "moped", farbe = Color("#ff6a1a"),
		ziel = Vector2(_laden.x, _laden.z), ziel_name = "Zweirad-Händler", rest_m = a, lohn = 0, sterne = 0, bike = id_leih}

func _dunkel(an: bool) -> void:
	if DisplayServer.get_name() == "headless": return
	if _blende == null: _blende = CanvasLayer.new(); _blende.layer = 90; _blende.process_mode = Node.PROCESS_MODE_ALWAYS; var r := ColorRect.new(); r.name = "r"; r.color = Color(.02, .02, .025, 0); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; _blende.add_child(r); add_child(_blende)
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS); tw.tween_property(_blende.get_node("r"), "color:a", 1.0 if an else 0.0, .28 if an else .45); await tw.finished
func _exit_tree() -> void:
	if is_instance_valid(_parkt): _parkt.queue_free()
