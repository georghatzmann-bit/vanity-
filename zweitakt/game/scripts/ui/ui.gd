extends CanvasLayer
## OBERFLAECHE, Einstieg. main.gd legt genau einen Knoten davon an.
##   show_loading(world)   Ladeschirm (Zuendfunke = Fortschritt, hoert auf world.progress)
##   show_menu()           Hauptmenue ueber der laufenden Stadt (beim ersten Mal mit Zuendung)
##   start_game()          HUD an, alle Menues zu
##   pause() · open_map() · open_garage() · open_dealer() · open_phone() · open_rathaus() · open_lobby() · open_settings(reiter) · open_credits() · open_place(id)
##   oeffne(name, daten) -> Control|null   beliebigen Bildschirm aus SCHIRME auf den Stapel legen; zurueck() nimmt den obersten weg, schliesse_alle() raeumt auf
##   gibt(name) -> bool                    ist das Skript dafuer da? (garage, dealer, handy, rathaus, lobby kommen aus Teil 2)
##   frage(titel, text, [["Ja", "gefahr", Callable], ["Nein", "normal", Callable()]])        Rueckfrage, B/Esc = letzter Knopf
##   abblende(tu: Callable)                kurz schwarz, dazwischen tu() ausfuehren
## Neue Bildschirme: extends "res://scripts/ui/schirm.gd", Bausteine aus bausteine.gd, Karrierelogik aus career/economy.gd (Gruppe "economy").
signal start_new                                                                  ## mit {moped = "schwalbe"} aus startwahl.gd oder ohne alles (S51)
signal continue_game
signal start_multiplayer(mode: String, code: String, player_name: String)       ## mode: host | join
signal quit_to_menu
signal schirm_gewechselt(name: String)                                           ## "" = keiner offen
signal eingabe_gewechselt(gamepad: bool)
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const Bild := preload("res://scripts/ui/kartenbild.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Einst := preload("res://scripts/ui/einstellungen.gd")
const Fassung := preload("res://scripts/net/fassung.gd")
const P := "res://scripts/ui/%s.gd"
const SCHIRME := {menue = "menue", pause = "pause", einstellungen = "einstellungen", quellen = "quellen", karte = "karte", ort = "ort", garage = "garage", dealer = "dealer", handy = "handy", rathaus = "rathaus", lobby = "lobby", startwahl = "startwahl", hauswahl = "hauswahl", figur = "figur", neuversion = "neuversion"}
## Zone -> [Bildschirm, Text auf der Taste]. Der McDonald's hat keine Taste mehr: man geht hinein und bestellt an der Saeule
const ZONEN := {werkstatt = ["garage", "Werkstatt öffnen"], zuhause = ["garage", "Garage öffnen"], haendler = ["dealer", "Zum Händler"], rathaus = ["rathaus", "Zur Zulassung"], edeka = ["ort", "Einkaufen"], tankstelle = ["ort", "Zur Kasse"]}
const Fokus := preload("res://scripts/core/fokus.gd")
var fokus: Node                            ## core/fokus.gd, setzt main.gd
var im_spiel := false
var fremd: Node                            ## Bildschirm in der Welt, der gerade alle Tasten hat (ui/mcd_saeule.gd): Maus frei, Pause und Karte zu
var stapel: Array[Control] = []
var hud: Control
var meldungen: Control
var zone := ""; var zone_daten := {}; var _zonen := {}
var _wurzel := Control.new(); var _flaeche := Control.new(); var _vorhang := ColorRect.new(); var _mv := ShaderMaterial.new(); var _oben := Control.new(); var _schwarz := ColorRect.new(); var _laden: Control; var _dialog: Control
var _va := 0.0; var _vv := 0.0; var _angehalten := false; var _gesperrt := false; var _dialog_fokus: Control; var _erst := true

func _init() -> void: layer = 20; add_to_group("ui"); process_mode = Node.PROCESS_MODE_ALWAYS
func _ready() -> void:
	_menue_tasten(); Einst.ergaenzen(); Einst.anwenden(get_tree(), false); Bild.vorbereiten()
	for c: Control in [_wurzel, _vorhang, _flaeche, _oben, _schwarz]: c.set_anchors_preset(Control.PRESET_FULL_RECT); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wurzel); _wurzel.theme = Stil.thema(); hud = load(P % "hud").new(); hud.ui = self; _wurzel.add_child(hud); hud.visible = false; _mv.shader = load("res://shaders/ui_vorhang.gdshader"); _vorhang.material = _mv; _vorhang.visible = false
	for c: Control in [_vorhang, _flaeche]: _wurzel.add_child(c)
	meldungen = load(P % "meldungen").new(); meldungen.ui = self; _wurzel.add_child(meldungen); var tafel: Control = load(P % "admin_tafel").new(); tafel.ui = self; _wurzel.add_child(tafel); _wurzel.add_child(_oben); _schwarz.color = Color.BLACK; _schwarz.modulate.a = 0.0; _schwarz.visible = false; _wurzel.add_child(_schwarz)
	Events.net_status.connect(_netz); Events.zone_entered.connect(_zone_an); Events.zone_left.connect(_zone_aus); get_viewport().size_changed.connect(func() -> void: Einst.skala(get_tree())); Input.joy_connection_changed.connect(_pad)
	Events.mission_ended.connect(func(_d: Dictionary, _o: bool) -> void: _zone_wahl()); Events.mission_started.connect(func(_d: Dictionary) -> void: _zone_wahl())

## Godots ui_*-Aktionen kennen ab Werk nicht jede Gamepad-Taste: A, B, Steuerkreuz und linken Stick sicherstellen
func _menue_tasten() -> void:
	for q: Array in [["ui_accept", JOY_BUTTON_A, -1, 0.0], ["ui_cancel", JOY_BUTTON_B, -1, 0.0], ["ui_left", JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0], ["ui_right", JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0], ["ui_up", JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0], ["ui_down", JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0]]:
		if not InputMap.has_action(q[0]): continue
		var k := InputEventJoypadButton.new(); k.button_index = q[1]; k.device = -1; if not InputMap.action_has_event(q[0], k): InputMap.action_add_event(q[0], k)
		if q[2] >= 0: var x := InputEventJoypadMotion.new(); x.axis = q[2]; x.axis_value = q[3]; x.device = -1; if not InputMap.action_has_event(q[0], x): InputMap.action_add_event(q[0], x)

# ------------------------------------------------------------------ Vertrag mit main.gd
func show_loading(w: Node) -> void:
	if _laden == null: _laden = load(P % "laden").new(); _oben.add_child(_laden)
	_laden.verbinde(w)
func show_menu() -> void:
	im_spiel = false; _zonen.clear(); zone = ""; hud.visible = false; meldungen.leeren(); schliesse_alle(); var m := oeffne("menue", {erst = _laden != null})
	if _laden:
		var l := _laden; _laden = null; await get_tree().process_frame; await get_tree().process_frame
		await l.oeffnen(m.logo_ort() if m else Rect2()); if m: m.logo_da()
		l.queue_free()
	elif _schwarz.visible: _hell()
func start_game() -> void:
	im_spiel = true; Game.in_menu = false; schliesse_alle(); hud.visible = true; hud.neu_start(_erst or float(Game.state.get("km", 0.0)) < .3); _erst = false; if _schwarz.visible: _hell()
func pause() -> void: if im_spiel and stapel.is_empty(): oeffne("pause")
func open_map() -> void: oeffne("karte")
func open_garage() -> void: _teil2("garage", "Die Werkstatt ist gerade zu.")
func open_dealer() -> void: _teil2("dealer", "Der Händler hat gerade zu.")
func open_phone(app := "") -> void: _teil2("handy", "Dein Akku ist leer.", {app = app})
func open_rathaus() -> void: _teil2("rathaus", "Die Zulassung hat gerade zu.")
func open_lobby() -> void:
	var n := get_tree().get_first_node_in_group("net"); if Fassung.veraltet() and not (n and n.online): oeffne("neuversion", {online = true})          # alte Version: online erst nach dem Update
	else: _teil2("lobby", "Online geht gerade nicht.")
func open_settings(reiter := 0) -> void: oeffne("einstellungen", {reiter = reiter})
func open_credits() -> void: oeffne("quellen")
func open_place(id: String) -> void: oeffne("ort", {id = id})
func gibt(n: String) -> bool: return ResourceLoader.exists(P % SCHIRME.get(n, n))
func _teil2(n: String, sonst: String, d := {}) -> void:
	if gibt(n): oeffne(n, d)
	else: Events.toast.emit("Geschlossen", sonst, "warn")
## Menue-Aktionen, die main.gd ausfuehrt: erst schwarz, dann Signal
func los(sig: Signal, werte := []) -> void:
	if _gesperrt: return
	abblende(func() -> void: sig.emit.callv(werte), true); await get_tree().create_timer(25.0, true, false, true).timeout
	if _schwarz.visible and not _gesperrt and not im_spiel: _hell()                             # nichts passiert? Dann nicht im Dunkeln sitzen lassen
func _netz(text: String, gut: bool) -> void:
	if gut: return
	if not (oberster() and oberster().has_method("zeigt_netz")): Events.toast.emit("Online", text, "warn")          # die Lobby sagt es selbst
	if _schwarz.visible and not _gesperrt: _hell()

# ------------------------------------------------------------------ Stapel
func oberster() -> Control: return stapel.back() if not stapel.is_empty() else null
func offen(n := "") -> bool: return not stapel.is_empty() if n == "" else stapel.any(func(s: Control) -> bool: return s.name == n)
func oeffne(n: String, daten := {}) -> Control:
	if not gibt(n): push_warning("Bildschirm fehlt: " + n); return null
	if oberster() and oberster().name == n: return oberster()
	var alt := oberster(); if alt: alt.fokus_alt = get_viewport().gui_get_focus_owner(); alt.visible = false
	var s: Control = load(P % SCHIRME.get(n, n)).new(); s.name = n; s.ui = self; stapel.append(s); _flaeche.add_child(s); s.bauen(); s.auf(daten); _zustand(); _fokus.call_deferred(s, null)
	Stil.herein(s, Vector2(0, 16), 0.0, Stil.MITTEL); if n != "menue": Stil.ton("ui_auf")
	schirm_gewechselt.emit(n); return s
func zurueck() -> void:
	var s := oberster(); if s == null or s.zurueck(): return
	if s.name == "menue": return
	_weg(s); Stil.ton("ui_zurueck"); var u := oberster(); if u: u.visible = true; Stil.herein(u, Vector2(0, -8), 0.0, Stil.KURZ); u.wieder(); _fokus.call_deferred(u, u.fokus_alt)
	_zustand(); schirm_gewechselt.emit(str(u.name) if u else "")
func _weg(s: Control) -> void: stapel.erase(s); s.zu(); s.name = "weg"; s.process_mode = Node.PROCESS_MODE_DISABLED if Stil.ruhig else s.process_mode; Stil.hinaus(s)
func schliesse_alle() -> void:
	if _dialog: _dialog_weg()
	if stapel.is_empty(): _zustand(); return
	while not stapel.is_empty(): _weg(stapel.back())
	_zustand(); schirm_gewechselt.emit("")
func _fokus(s: Control, w: Variant) -> void:                                       # w kann inzwischen weggeraeumt sein (Lobby baut sich neu)
	if not is_instance_valid(s) or s != oberster() or _dialog: return
	if w == null or not is_instance_valid(w) or not w.is_visible_in_tree(): w = s.fokus_start()
	if w == null: w = s.erster()
	if w: w.grab_focus()
func _zustand() -> void:
	var halt := false; var vh := -1.0; for s in stapel: halt = halt or s.haelt_an
	if oberster(): vh = oberster().vorhang
	_va = 1.0 if vh >= 0.0 else 0.0; if vh >= 0.0: _vv = vh
	hud.visible = im_spiel and (stapel.is_empty() and not is_instance_valid(fremd) or oberster() != null and oberster().hud_an)
	if im_spiel:
		if halt != _angehalten: _angehalten = halt; Events.request_pause.emit(halt)
		if is_instance_valid(Game.player) and Game.player.has_method("set_input_enabled"): Game.player.set_input_enabled(stapel.is_empty() and not is_instance_valid(fremd))
	else: _angehalten = false
	_maus()
func _maus() -> void:
	if DisplayServer.get_name() == "headless": return
	var frei := not im_spiel or not stapel.is_empty() or _dialog != null or is_instance_valid(fremd); if frei: Fokus.frei = false          # Menue offen: Maus frei, sie darf auch auf den zweiten Bildschirm (core/fokus.gd)
	Input.mouse_mode = (Input.MOUSE_MODE_HIDDEN if Z.gamepad else Input.MOUSE_MODE_VISIBLE) if frei or not Fokus.darf_fangen() else Input.MOUSE_MODE_CAPTURED
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05); var a: float = _mv.get_meta("a", 0.0); var v: float = _mv.get_meta("v", _vv); var n := move_toward(a, _va, dt / Stil.LANG)
	if a < .01: v = _vv
	v = move_toward(v, _vv, dt / Stil.LANG); _vorhang.visible = n > .001
	if n != a or v != float(_mv.get_meta("v", -1.0)): _mv.set_meta("a", n); _mv.set_meta("v", v); _mv.set_shader_parameter("a", Stil.sanft(n)); _mv.set_shader_parameter("voll", smoothstep(0.0, 1.0, v))

# ------------------------------------------------------------------ Eingabe
func _pad(_i: int, an: bool) -> void:
	if im_spiel and not an and stapel.is_empty() and Z.gamepad: pause(); Events.toast.emit("Gamepad getrennt", "Das Spiel macht kurz Pause.", "warn")
func _geraet(e: InputEvent) -> void:
	var g := Z.gamepad
	if e is InputEventJoypadButton and e.pressed or e is InputEventJoypadMotion and absf(e.axis_value) > .5: g = true
	elif e is InputEventKey and e.pressed or e is InputEventMouseButton or e is InputEventMouseMotion and e.relative.length() > 3.0: g = false
	if g != Z.gamepad: Z.gamepad = g; get_tree().call_group("zt_tasten", "neu"); hud.queue_redraw(); _maus(); eingabe_gewechselt.emit(g)
func _input(e: InputEvent) -> void:
	if fokus and fokus.klick(e): get_viewport().set_input_as_handled(); return          # der Klick, der das Spiel wieder nach vorn holt
	_geraet(e); if _laden or _gesperrt: return
	if _dialog:
		if e.is_action_pressed("ui_cancel"): (_dialog.get_meta("letzter") as Button).pressed.emit(); get_viewport().set_input_as_handled()
		return
	var s := oberster(); if s == null or get_viewport().gui_get_focus_owner() is LineEdit and not e.is_action_pressed("ui_cancel"): return
	if s.taste(e): get_viewport().set_input_as_handled(); return
	var d := 0
	if e is InputEventKey and e.pressed and not e.echo: d = {KEY_Q: -1, KEY_E: 1, KEY_PAGEUP: -1, KEY_PAGEDOWN: 1}.get(e.physical_keycode, 0)
	elif e is InputEventJoypadButton and e.pressed: d = {JOY_BUTTON_LEFT_SHOULDER: -1, JOY_BUTTON_RIGHT_SHOULDER: 1}.get(e.button_index, 0)
	if d != 0: s.blaettern(d); get_viewport().set_input_as_handled(); return
	var gleich: bool = s.name == "karte" and _druck(e, "karte") or s.name == "handy" and _druck(e, "handy") or s.name == "pause" and _druck(e, "pause")
	if e.is_action_pressed("ui_cancel") or gleich: zurueck(); get_viewport().set_input_as_handled(); return
	# Fokus verloren (Mausklick ins Leere)? Naechste Richtungstaste holt ihn zurueck
	if get_viewport().gui_get_focus_owner() == null: for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]: if e.is_action_pressed(a): _fokus(s, null); get_viewport().set_input_as_handled(); return
func _druck(e: InputEvent, a: String) -> bool: return InputMap.has_action(a) and e.is_action_pressed(a)
func _unhandled_input(e: InputEvent) -> void:
	if not im_spiel or _laden or _gesperrt or _dialog or not stapel.is_empty() or is_instance_valid(fremd): return
	if _druck(e, "pause"): pause()
	elif _druck(e, "karte"): open_map()
	elif _druck(e, "handy"): open_phone()
	elif _druck(e, "admin") and _admin(): oeffne("admin_panel")
	elif _druck(e, "interagieren") and zone != "" and zone_frei(): _zone_los()
	else: return
	get_viewport().set_input_as_handled()

func _admin() -> bool: var a := get_tree().get_first_node_in_group("admin"); return a != null and a.darf()          ## net/admin.gd
# ------------------------------------------------------------------ Orte
func _zone_an(id: String, d: Dictionary) -> void: _zonen[id] = d; _zone_wahl()
func _zone_aus(id: String) -> void: _zonen.erase(id); _zone_wahl()
func _zone_wahl() -> void:
	zone = ""; zone_daten = {}; for id: String in _zonen: if ZONEN.has(id) or _zonen[id].has("aktion"): zone = id; zone_daten = _zonen[id]
	hud.zone_neu()
func zone_text() -> String: return str(zone_daten.get("aktion", ZONEN[zone][1] if ZONEN.has(zone) else "")) if zone != "" else ""
func zone_frei() -> bool: var p: Node3D = Game.ich(); return is_instance_valid(p) and not Game.f_belegt() and p.get("st") != null and absf(p.st.speed) < 4.0 and not p.st.crashed
func _zone_los() -> void:
	if zone_daten.has("aktion") and zone_daten.get("quelle", "") != "ui": return                 # das Modul reagiert selbst auf die Taste
	var z: Array = ZONEN[zone]; var n: String = z[0]
	if n == "ort": open_place(zone)
	elif n == "garage" and Game.fuss != null and not Game.fuss.mit_moped(): return                # in die Werkstatt nur mit Moped
	elif n == "garage": open_garage()
	elif n == "dealer": open_dealer()
	else: open_rathaus()

# ------------------------------------------------------------------ Rueckfrage und Schwarzblende
func frage(titel: String, text: String, knoepfe: Array) -> void:
	if _dialog: _dialog_weg()
	_dialog_fokus = get_viewport().gui_get_focus_owner(); _dialog = Control.new(); _dialog.set_anchors_preset(Control.PRESET_FULL_RECT); _dialog.mouse_filter = Control.MOUSE_FILTER_STOP; _oben.add_child(_dialog); var dk := ColorRect.new(); dk.color = Color(Stil.RUSS, .62); dk.set_anchors_preset(Control.PRESET_FULL_RECT); _dialog.add_child(dk)
	var m := VBoxContainer.new(); m.alignment = BoxContainer.ALIGNMENT_CENTER; m.set_anchors_preset(Control.PRESET_FULL_RECT); m.mouse_filter = Control.MOUSE_FILTER_IGNORE; _dialog.add_child(m); var g := B.Glas.new(48); m.add_child(g); var ce := CenterContainer.new(); ce.mouse_filter = Control.MOUSE_FILTER_IGNORE; g.add_child(ce); var v := B.spalte(14); v.custom_minimum_size.x = 980; ce.add_child(v); var ti := Stil.label(titel, "titel", null, true); ti.custom_minimum_size.x = 980; v.add_child(ti); if text != "": var te := Stil.label(text, "satz", null, true); te.custom_minimum_size.x = 980; v.add_child(te)
	v.add_child(B.luft(10)); var r := B.reihe(14); v.add_child(r); var erster: Button = null
	for k: Array in knoepfe:
		var b := B.Knopf.new(k[0], k[1]); b.hoehe = 62.0; b.messen(); r.add_child(b); b.pressed.connect(func() -> void: _dialog_weg(); if (k[2] as Callable).is_valid(): k[2].call()); if erster == null: erster = b
		_dialog.set_meta("letzter", b)
	Stil.herein(v, Vector2(-40, 0)); Stil.ton("ui_auf"); (_dialog.get_meta("letzter") as Button).grab_focus.call_deferred(); _maus()
func _dialog_weg() -> void:
	if _dialog == null: return
	_dialog.queue_free(); _dialog = null; if is_instance_valid(_dialog_fokus) and _dialog_fokus.is_visible_in_tree(): _dialog_fokus.grab_focus.call_deferred()
	_maus()
func dialog_offen() -> bool: return _dialog != null
## Bild kurz schwarz, dazwischen tu(). bleibt = true: bleibt dunkel, bis start_game()/show_menu() wieder aufblendet
func abblende(tu: Callable, bleibt := false) -> void:
	_gesperrt = true; _schwarz.visible = true; var t := Stil.zug(_schwarz); t.tween_property(_schwarz, "modulate:a", 1.0, .22); await t.finished; await get_tree().process_frame; await get_tree().process_frame
	_gesperrt = false; if tu.is_valid(): await tu.call()
	if not bleibt: _hell()
## Schnellreise: Moped an den Strassenrand stellen (waehrend es dunkel ist)
func reise(ort: Vector2, richtung: Vector2) -> void:
	schliesse_alle(); var p: Node3D = Game.player; if not is_instance_valid(p): return
	# steht am Halt eine Schranke, ein Zaun oder ein Auto, rueckt das Moped auf derselben Strasse ein Stueck weiter (sonst haengt es fest)
	var q := ort; var r := richtung
	for w: float in [0.0, 4.0, 8.0, -4.0, -8.0, 13.0, -13.0, 19.0, -19.0]:
		if w != 0.0:
			var h: Dictionary = Strecke.halt(ort + richtung * w, 12.0); if h.is_empty(): continue
			q = h.ort; r = h.dir if (h.dir as Vector2).dot(richtung) >= 0.0 else -h.dir
		p.teleport(Vector3(q.x, Strecke.hoehe(q) + .35, q.y), atan2(-r.x, -r.y)); for i in 12: await get_tree().physics_frame
		if not is_instance_valid(p) or _platz_frei(p, q, r): return
static func _platz_frei(p: Node3D, ort: Vector2, richtung: Vector2) -> bool:
	var k := BoxShape3D.new(); k.size = Vector3(.9, .9, 3.4); var f := PhysicsShapeQueryParameters3D.new(); f.shape = k; f.collision_mask = 2 | 8; if p is CollisionObject3D: f.exclude = [p.get_rid()]
	f.transform = Transform3D(Basis(Vector3.UP, atan2(-richtung.x, -richtung.y)), Vector3(ort.x, Strecke.hoehe(ort) + .85, ort.y)); return p.get_world_3d().direct_space_state.intersect_shape(f, 1).is_empty()
func _hell() -> void: var t := Stil.zug(_schwarz); t.tween_property(_schwarz, "modulate:a", 0.0, .45).set_delay(.12); t.chain().tween_callback(_schwarz.hide)
