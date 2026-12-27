extends Node
## FENSTERWECHSEL: Windows-Taste, Alt+Tab, Klick auf den zweiten Bildschirm, Overlay. main.gd legt den Knoten an.
##   raus    Maus sofort los, alle Tasten gelten als losgelassen, Ton leiser, hoechstens 30 Bilder je Sekunde (nicht beim Laden). Allein geht die Pause auf, online rollt das Moped aus
##   rein    Ton und Bildrate wie vorher. Die Maus faengt erst ein Klick ins Bild wieder ein (oder eine Fahrtaste), und nur, wenn kein Menue offen ist. Dieser Klick loest nichts aus
## Wer die Maus faengt, fragt vorher darf_fangen() (ui.gd _maus, Fotomodus in camera_rig.gd). klick() bekommt jede Eingabe zuerst (ui.gd _input).
## Godot 4.7 unter Windows laesst beim Fokusverlust die Tasten selbst los, den Mausfang (ClipCursor) aber nicht: das macht erst MOUSE_MODE_VISIBLE.
const Startklar := preload("res://scripts/core/startklar.gd")
const LEISER := 14.0                       ## dB
const ECHO := 250                          ## ms, mindestens aber 3 Bilder: So kurz nach dem Zurueckkommen gehoert ein Klick noch zum Fensterwechsel und drueckt keinen Knopf
static var weg := false                    ## das Spiel ist nicht vorn
static var frei := false                   ## die Maus wurde losgelassen und wartet auf den Klick ins Bild
var main: Node
var _seit := -9999; var _bild := -9; var _schluck := -1; var _gleich := false; var _vorn := false

static func darf_fangen() -> bool:
	if weg: frei = true                    # kein Menue mehr offen, aber der Spieler ist woanders: erst sein Klick holt die Maus
	return not frei

func _init() -> void: name = "fokus"; process_mode = Node.PROCESS_MODE_ALWAYS; weg = false; frei = false; Startklar.hinten = false; Input.set_ignore_joypad_on_unfocused_application(true)
func _notification(was: int) -> void:
	match was:
		NOTIFICATION_APPLICATION_FOCUS_OUT: raus()
		NOTIFICATION_APPLICATION_FOCUS_IN: rein()
		NOTIFICATION_WM_WINDOW_FOCUS_OUT: _pruefe.call_deferred()
		NOTIFICATION_WM_WINDOW_FOCUS_IN: _pruefe.call_deferred()
## Auch ohne Meldung (Sperrbildschirm, Rechte-Abfrage): Das Betriebssystem weiss, wer vorn ist
func _pruefe() -> void:
	if Startklar.ohne_bild(): return
	var v := DisplayServer.window_is_focused()
	if v: _vorn = true; rein()
	elif _vorn: raus()
## Wartet das Spiel auf den Klick ins Bild, sind Maustasten, die der Spieler belegt hat (Hupe auf der linken), so lange stumm: Godot merkt sich einen Druck auch dann als "gerade gedrueckt", wenn ihn hier jemand verschluckt
var _stumm := []; var _ist_stumm := false
func _knoepfe(aus: bool) -> void:
	if aus == _ist_stumm: return
	_ist_stumm = aus
	if aus:
		for a in InputMap.get_actions():
			for e in InputMap.action_get_events(a): if e is InputEventMouseButton: _stumm.append([a, e]); InputMap.action_erase_event(a, e)
		return
	for q: Array in _stumm: if InputMap.has_action(q[0]) and not InputMap.action_has_event(q[0], q[1]): InputMap.action_add_event(q[0], q[1])
	_stumm.clear()
func _exit_tree() -> void: _knoepfe(false)
func _process(_d: float) -> void:
	_knoepfe(_schluck >= 0 or _will())
	if not weg:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Startklar.ohne_bild() and not DisplayServer.window_is_focused(): _pruefe()
		return
	Startklar.bildtakt_weg(_laedt()); var ui: Node = main.ui
	if ui and ui.im_spiel and ui.stapel.is_empty() and not ui._gesperrt and not ui.dialog_offen() and not main._online() and not _foto(): ui.pause()
func raus() -> void:
	if weg: return
	weg = true; Startklar.hinten = true; _schluck = -1; _gleich = false
	for a in InputMap.get_actions(): if Input.is_action_pressed(a): Input.action_release(a)
	if Input.mouse_mode in [Input.MOUSE_MODE_CAPTURED, Input.MOUSE_MODE_CONFINED, Input.MOUSE_MODE_CONFINED_HIDDEN]: frei = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; AudioServer.set_bus_volume_db(0, AudioServer.get_bus_volume_db(0) - LEISER); Startklar.schirm_merken(); _process(0.0)
func rein() -> void:
	if not weg: return
	weg = false; Startklar.hinten = false; _seit = Time.get_ticks_msec(); _bild = Engine.get_process_frames(); Startklar.bildtakt(); var s: Node = main.mod.get("sfx")
	if s and s.has_method("apply_volumes"): s.apply_volumes(true)
	else: AudioServer.set_bus_volume_db(0, AudioServer.get_bus_volume_db(0) + LEISER)
	if _gleich and _will(): _fang()
	_gleich = false
func _laedt() -> bool: return main.ui == null or main.ui._laden != null
func _foto() -> bool: return is_instance_valid(main.cam) and main.cam.get("_foto") == true
func _will() -> bool: return frei and (_foto() or main.ui != null and main.ui.im_spiel and not main.ui.offen() and not main.ui.dialog_offen())
func _fang() -> void:
	frei = false
	if _foto(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else: main.ui._maus()
## Umschalt haengt nicht mehr (27.12.: "Shift mit Kupplung ist manchmal stuck"): Geht das Loslassen von Umschalt, Strg oder Alt verloren (Einrastfunktion, zwei Umschalttasten, Overlay), glaubt das Spiel, sie sei noch gedrueckt.
## Windows schreibt aber an jede andere Taste dazu, ob sie wirklich unten ist, auch an die Wiederholungen einer gehaltenen W-Taste. Sagt es nein, lassen wir los
const UMSCHALTER := [KEY_SHIFT, KEY_CTRL, KEY_ALT]
static func haengt(e: InputEventKey) -> Array:
	var aus := []; if e.keycode in UMSCHALTER or e.physical_keycode in UMSCHALTER: return aus
	for k: int in UMSCHALTER:
		if Input.is_physical_key_pressed(k) and not {KEY_SHIFT: e.shift_pressed, KEY_CTRL: e.ctrl_pressed, KEY_ALT: e.alt_pressed}[k]: aus.append(k)
	return aus
func _loesen(e: InputEventKey) -> void:
	for k: int in haengt(e): var l := InputEventKey.new(); l.keycode = k; l.physical_keycode = k; l.pressed = false; Input.parse_input_event(l)
## true = diese Eingabe ist verbraucht
func klick(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed: _loesen(e)
	if e is InputEventMouseButton:
		if not e.pressed:
			var war: bool = _schluck == e.button_index; if war: _schluck = -1
			return war
		var hol := _will(); if not (hol or weg or Time.get_ticks_msec() - _seit < ECHO or Engine.get_process_frames() - _bild < 3): return false
		_schluck = e.button_index; for a in InputMap.get_actions(): if e.is_action(a): Input.action_release(a)
		if weg: _gleich = hol
		elif hol: _fang()
		return true
	# Wer nach Alt+Tab gleich weiterfaehrt, will die Maus auch wieder im Spiel haben
	if frei and not weg and e is InputEventKey and e.pressed and not e.echo and not (e.alt_pressed or e.meta_pressed) and _will():
		for a: String in ["gas", "bremse", "links", "rechts"]: if e.is_action(a): _fang(); break
	return false
