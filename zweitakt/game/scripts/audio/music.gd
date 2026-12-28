extends Node
## Musik und Radio. Echte Stuecke von echten Musikern (CC BY, Liste in docs/QUELLEN.md, gebaut mit tools/klang_musik.py). Laeuft von selbst: Menue -> Fahrt -> Werkstatt, bei einer Verfolgung Spannung.
##   Jeder Sender hat mehrere Stuecke, am Ende eines Stuecks kommt das naechste. Nach der Verfolgung laeuft das Radio dort weiter, wo es war
##   set_mode("menue"|"fahrt"|"werkstatt"|"aus"), next_station(), station_name(), duck(db, sekunden), set_intensity(0..1) (ohne Aufruf: aus dem Fahrzustand)
##   Taste "musik" (K) schaltet stumm, ueberall: Ladeschirm, Menue, Fahrt, Pause. Taste "radio" (B) wechselt den Sender. radio(false) = Radio aus
signal station_changed(name: String)
const Sfx := preload("res://scripts/audio/sfx.gd")
const TRACKS := {
	gitarre_1 = {file = "gitarre_1", title = "Green Daze", von = "Audionautix"}, gitarre_2 = {file = "gitarre_2", title = "Periscope", von = "Audionautix"}, gitarre_3 = {file = "gitarre_3", title = "What's It To Ya Punk", von = "Audionautix"},
	beats_1 = {file = "beats_1", title = "Night Owl", von = "Broke For Free"}, beats_2 = {file = "beats_2", title = "Day Bird", von = "Broke For Free"},
	elektro_1 = {file = "elektro_1", title = "Blueshift", von = "Airglow"}, elektro_2 = {file = "elektro_2", title = "Memory Bank", von = "Airglow"},
	werkstatt_1 = {file = "werkstatt_1", title = "Funky Junky", von = "Jason Shaw"}, werkstatt_2 = {file = "werkstatt_2", title = "Acoustic Blues", von = "Jason Shaw"},
	menue_1 = {file = "menue_1", title = "Running Waters", von = "Jason Shaw"}, menue_2 = {file = "menue_2", title = "Autumn Sunset", von = "Jason Shaw"},
	jagd_1 = {file = "jagd_1", title = "Fight Scene", von = "Audionautix"}, jagd_2 = {file = "jagd_2", title = "Line Of Fire", von = "Audionautix"},
}
const MENUE := ["menue_1", "menue_2"]; const WERKSTATT := ["werkstatt_1", "werkstatt_2"]; const JAGD := ["jagd_1", "jagd_2"]
const FAHRT := ["gitarre_1", "beats_1", "elektro_1", "gitarre_2", "beats_2", "gitarre_3", "elektro_2"]                    ## Automatik beim Fahren: alles gemischt
const STATIONS := [["Automatik", []], ["Radio Vollgas", ["gitarre_1", "gitarre_2", "gitarre_3"]], ["Kreisel Beats", ["beats_1", "beats_2"]], ["Reso Elektro", ["elektro_1", "elektro_2"]], ["Werkstattradio", WERKSTATT], ["Radio aus", ["-"]]]
const AUS := 5                             ## Index von "Radio aus"
const ENDE := 1.1                          ## so viele Sekunden vor dem Ende eines Stuecks kommt das naechste
const JAGD_NACH := 7.0                     ## so lange klingt die Spannung nach, wenn die Polizei weg ist
const FAHRT_DB := -2.0                     ## beim Fahren noch etwas zurueck: der Motor fuehrt
var mode := "menue"; var station := 0; var current := ""
var intensity := 0.0
var _p: Array[AudioStreamPlayer] = []; var _a := 0; var _fade := [0.0, 0.0]; var _want := [0.0, 0.0]; var _fspeed := 1.2
var _manual := -1.0; var _duck := 0.0; var _duck_t := 0.0; var _duck_db := 0.0; var _bus := -1; var _cut := 20500.0; var _played := 0.0; var _crash_t := 0.0; var _garage := false
var _dran := {}; var _stelle := {}; var _stufe := 0; var _jagd_t := 0.0      ## Liste -> Nummer des Stuecks; Stueck -> Sekunde, an der es unterbrochen wurde; Fahndungsstufe
var _laedt := ""; var _ab := 0.0                                           ## Datei, die gerade im Hintergrund geladen wird (sonst ruckelt es beim Fahren); Sekunde, an der sie anfaengt
var _klar := 0; var _schild: CanvasLayer; var _schild_t := 0.0                ## Hoerprobe bis (ms); kleine Anzeige "Musik aus"

func _ready() -> void:
	name = "music"; process_mode = Node.PROCESS_MODE_ALWAYS; add_to_group("music"); _bus = AudioServer.get_bus_index("Musik"); station = clampi(int(Game.settings.get("radio", 0)), 0, STATIONS.size() - 1);
	for i in 2: var p := AudioStreamPlayer.new(); p.bus = &"Musik" if _bus >= 0 else &"Master"; p.volume_db = -80.0; add_child(p); _p.append(p)
	Events.say.connect(func(_w, _t, s): duck(-7.0, float(s) + .3)); Events.crash.connect(func(i, _p): _crash_t = clampf(float(i) * .12, .3, 1.6)); Events.wanted_changed.connect(func(n: int): _stufe = n)
	Events.toast.connect(func(_a1, _b, k): if k == "epic": duck(-5.0, 1.6)); Events.mission_ended.connect(func(_d, _ok): duck(-6.0, 2.0))
	Events.zone_entered.connect(func(id: String, _d): _garage = _garage or "werkstatt" in id or "garage" in id); Events.zone_left.connect(func(id: String): if "werkstatt" in id or "garage" in id: _garage = false)

func set_mode(m: String) -> void: mode = m
## vom Werkstatt-Bildschirm aufrufbar
func set_garage(on: bool) -> void: _garage = on
func station_name() -> String: return STATIONS[station][0]
func title() -> String: return TRACKS[current].title if TRACKS.has(current) else ""
func von() -> String: return TRACKS[current].von if TRACKS.has(current) else ""
## Eine Polizeijagd laeuft (Stufe 1 ist nur das Anhalten)
func verfolgt() -> bool: return _jagd_t > 0.0
func set_intensity(x: float) -> void: _manual = x                          ## -1 = wieder automatisch
func duck(db: float, secs: float) -> void: _duck_db = minf(db, _duck_db) if _duck_t > 0.0 else db; _duck_t = maxf(_duck_t, secs)

func next_station(d := 1) -> String:
	station = posmod(station + d, STATIONS.size()); waehle(station); var n := station_name()
	Events.toast.emit(n, "%s von %s" % [title(), von()] if title() != "" else "Stille. Nur dein Zweitakter.", "info"); return n

func radio_an() -> bool: return station != AUS
## Radio an oder aus. Merkt sich den Sender, der vorher lief
func radio(an: bool) -> void:
	if an == radio_an(): return
	if not an: Game.settings["radio_vor"] = station
	waehle(clampi(int(Game.settings.get("radio_vor", 0)), 0, AUS - 1) if an else AUS)
func waehle(i: int) -> void: station = clampi(i, 0, STATIONS.size() - 1); Game.settings["radio"] = station; Game.save_settings(); _update_track(true); station_changed.emit(station_name()); get_tree().call_group("zt_ton", "ton_neu")
## Solange am Regler gedreht wird, spielt die Musik klar und voll, wie beim Fahren (sonst ist sie in der Pause gedaempft)
func hoerprobe(sek: float) -> void: _klar = maxi(_klar, Time.get_ticks_msec() + int(sek * 1000.0))
## Musik vom Admin (Live-Event, Musik fuer alle): Das eigene Radio wird solange stumm und laeuft leise weiter. Jedes Bild neu rufen
var _fremd := 0; var _fremd_x := 1.0
func fremd(sek: float) -> void: _fremd = maxi(_fremd, Time.get_ticks_msec() + int(sek * 1000.0)); hoerprobe(sek)
func stumm_wechseln() -> void:
	var an := Sfx.stumm("vol_music") or not Game.in_menu and not radio_an(); if an: radio(true)
	if an and float(Game.settings.get("vol_music", .45)) < .05: Game.settings.vol_music = .45                    # Regler stand auf 0: sonst bliebe es still
	Sfx.setze_stumm("vol_music", not an); get_tree().call_group("zt_ton", "ton_neu"); _zeige_schild(1.6)

func _tippt() -> bool: var f := get_viewport().gui_get_focus_owner(); return f is LineEdit or f is TextEdit
## In den Einstellungen wird gerade eine neue Taste gewaehlt
func _belegt() -> bool: var ui := get_tree().get_first_node_in_group("ui"); var o: Variant = ui.oberster() if ui and ui.has_method("oberster") else null; var w: Variant = o.get("_wartet") if o is Object else null; return w is Array and not w.is_empty()
## Stumm geht immer, auch im Ladeschirm: darum _input statt _unhandled_input
func _input(e: InputEvent) -> void:
	if not e.is_pressed() or e.is_echo() or not InputMap.has_action("musik") or not e.is_action_pressed("musik") or _tippt() or _belegt(): return
	stumm_wechseln(); get_viewport().set_input_as_handled()
func _unhandled_input(e: InputEvent) -> void:
	if not Game.in_menu and InputMap.has_action("radio") and e.is_action_pressed("radio"): next_station(-1 if e is InputEventKey and e.shift_pressed else 1)

## Kleine Anzeige oben in der Mitte (liegt ueber allem, auch ueber dem Ladeschirm). Im Ladeschirm steht sie dauerhaft da: dort kommt man an keinen Regler
func _zeige_schild(sek: float) -> void:
	const B := preload("res://scripts/ui/bausteine.gd")
	if _schild: _schild.queue_free()
	_schild = CanvasLayer.new(); _schild.layer = 60; add_child(_schild); _schild_t = sek; var w := Control.new(); w.theme = B.Stil.thema(); w.set_anchors_preset(Control.PRESET_FULL_RECT); w.mouse_filter = Control.MOUSE_FILTER_IGNORE; _schild.add_child(w)
	var k := B.Flaeche.new(0, B.Stil.RUSS); k.innen_rand(18, 10); k.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP); k.grow_horizontal = Control.GROW_DIRECTION_BOTH; k.offset_top = 28; w.add_child(k); var r := B.reihe(12); k.add_child(r)
	var aus := Sfx.stumm("vol_music"); r.add_child(B.Lautsprecher.new(aus)); r.add_child(B.Stil.label("Musik aus" if aus else "Musik an", "fett")); r.add_child(B.Taste.new("musik", "anschalten" if aus else "ausschalten", 26))
func _schild_lauf(dt: float) -> void:
	var ui := get_tree().get_first_node_in_group("ui"); var laedt: bool = ui != null and ui.get("_laden") != null and is_instance_valid(ui._laden) and not ui._laden.fertig
	if laedt and _schild == null: _zeige_schild(.4)
	if _schild == null: return
	if not laedt: _schild_t -= dt
	(_schild.get_child(0) as Control).modulate.a = clampf(_schild_t / .3, 0.0, .6 if laedt and _schild_t < .5 else 1.0); if _schild_t <= 0.0: _schild.queue_free(); _schild = null

## Die Stuecke, die gerade passen. ["-"] = Stille
func _liste() -> Array:
	if mode == "aus": return ["-"]
	if Game.in_menu or mode == "menue" and Game.player == null: return MENUE
	if not radio_an(): return ["-"]
	if verfolgt(): return JAGD
	var l: Array = STATIONS[station][1]
	if not l.is_empty(): return l
	return WERKSTATT if _garage or mode == "werkstatt" else FAHRT
## Sekunden, bis das laufende Stueck zu Ende ist
func _rest() -> float:
	var p := _p[_a]
	if p.stream == null or not TRACKS.has(current): return 99.0
	if p.playing: return p.stream.get_length() - p.get_playback_position()
	return 0.0 if _played > .5 else 99.0

func _update_track(fast := false) -> void:
	var l := _liste(); var weiter := l.has(current) and _rest() < ENDE
	if l.has(current) and not weiter: return
	var k := str(l[0]); if not _dran.has(k): _dran[k] = randi() % l.size()                                         # nicht jedes Mal dasselbe Stueck zuerst
	if weiter: _dran[k] = l.find(current) + 1; _stelle.erase(current)
	elif current in JAGD: _dran[str(JAGD[0])] = JAGD.find(current) + 1                                              # die naechste Verfolgung faengt mit dem anderen Stueck an
	elif _laedt != "": _stelle[current] = _ab
	elif _p[_a].playing and TRACKS.has(current) and _rest() > 20.0: _stelle[current] = _p[_a].get_playback_position()        # unterbrochen: spaeter hier weiter
	_laedt = ""; var t := str(l[int(_dran[k]) % l.size()]); current = t; _played = 0.0; _fspeed = 2.5 if fast or t in JAGD else .8; _want[_a] = 0.0
	if t == "-": return
	_a = 1 - _a; var f := "res://assets/audio/musik/%s.ogg" % TRACKS[t].file; var p := _p[_a]
	p.stop(); p.stream = null; if not ResourceLoader.exists(f): return
	_laedt = f; _ab = float(_stelle.get(t, 0.0)); _stelle.erase(t); _want[_a] = 1.0; _fade[_a] = 0.0; ResourceLoader.load_threaded_request(f)
## Das Stueck ist geladen: losspielen
func _anspielen() -> void:
	var s := ResourceLoader.load_threaded_get(_laedt) as AudioStreamOggVorbis; _laedt = ""; if s == null: return
	s.loop = false; var p := _p[_a]; p.stream = s; p.volume_db = -66.0; p.play(_ab)

func _process(dt: float) -> void:
	var ts := maxf(Engine.time_scale, .05); dt = minf(dt / ts, .1)
	if mode == "menue" and not Game.in_menu and is_instance_valid(Game.player): mode = "fahrt"
	elif Game.in_menu and mode != "aus": mode = "menue"; _garage = false
	if Game.in_menu: _stufe = 0; _jagd_t = 0.0
	else: _jagd_t = JAGD_NACH if _stufe >= 2 else maxf(_jagd_t - dt, 0.0)
	if _laedt != "" and ResourceLoader.load_threaded_get_status(_laedt) != ResourceLoader.THREAD_LOAD_IN_PROGRESS: _anspielen()
	_update_track(); _played += dt; _schild_lauf(dt); var klar := Time.get_ticks_msec() < _klar
	_fremd_x = move_toward(_fremd_x, 0.0 if Time.get_ticks_msec() < _fremd else 1.0, dt / .5)
	for i in 2:
		if i != _a or _laedt == "": _fade[i] = move_toward(_fade[i], _want[i], dt * _fspeed)
		if _p[i].playing:
			if _fade[i] <= .001 and _want[i] == 0.0: _p[i].stop()
			else: Sfx.pegel(_p[i], linear_to_db(maxf(sin(_fade[i] * PI * .5) * _fremd_x, .0005)))
	# Intensitaet: im Stand gedaempft im Hintergrund, bei Tempo, Wheelie und Verfolgung offen
	var x := 1.0
	if mode == "fahrt" and not current in WERKSTATT and not current in JAGD and is_instance_valid(Game.player):
		var st: Variant = Game.player.get("st")
		x = _manual if _manual >= 0.0 else 1.0
		if _manual < 0.0 and st: x = clampf(.12 + absf(st.speed) / 17.0 + float(st.load) * .25 + (.5 if st.wheelie or st.airborne else 0.0), 0.0, 1.0)
	if klar: x = 1.0
	intensity = lerpf(intensity, x, 1.0 - exp(-dt * (12.0 if klar else (2.2 if x > intensity else .55))))
	_crash_t -= dt; _duck_t -= dt
	var pause := get_tree().paused and not Game.in_menu and not klar; var tgt := 700.0 if pause else (420.0 if _crash_t > 0.0 else 1100.0 * pow(18.6, intensity))
	_cut = exp(lerpf(log(_cut), log(tgt), 1.0 - exp(-dt * (14.0 if _crash_t > 0.0 or klar else 4.0)))); _duck = lerpf(_duck, _duck_db if _duck_t > 0.0 else 0.0, 1.0 - exp(-dt * (12.0 if _duck_t > 0.0 else 2.5)))
	if _bus >= 0 and AudioServer.get_bus_effect_count(_bus) >= 2:
		(AudioServer.get_bus_effect(_bus, 0) as AudioEffectLowPassFilter).cutoff_hz = _cut; AudioServer.set_bus_effect_enabled(_bus, 0, _cut < 18500.0)
		(AudioServer.get_bus_effect(_bus, 1) as AudioEffectAmplify).volume_db = _duck - (3.0 * (1.0 - intensity) - FAHRT_DB if mode == "fahrt" else 0.0) - (4.0 if pause else 0.0)
