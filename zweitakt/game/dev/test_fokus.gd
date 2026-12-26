extends SceneTree
## PRUEFUNG FENSTERWECHSEL (core/fokus.gd) auf kleiner Buehne: echte Oberflaeche, keine Stadt. Unter Linux mit Xvfb wechselt dev/fokus_x11.py wirklich den Fokus und setzt die Maus:
##   cd game && XDG_DATA_HOME=$(mktemp -d) xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1000x600 --position 100,100 --script res://dev/test_fokus.gd -- --fenster
## Ohne Bild (--headless) laeuft alles, was keine Maus braucht. Unter Windows macht tools/fenster_pruefung.ps1 dasselbe mit der echten Windows-Taste.
class Haupt extends Node:
	var ui: Node; var cam: Node; var mod := {}; var mit_freunden := false; var bike: Node3D
	func _online() -> bool: return mit_freunden
	func _remember() -> void: pass
var _n := 0; var _f := 0; var h: Haupt; var ui: Node; var fk: Node; var F: GDScript; var S: GDScript; var g: Node; var kopf := false
func _init() -> void: _los.call_deferred()
func ok(t: String, gut: bool, info := "") -> void: _n += 1; _f += 0 if gut else 1; print("%s %s  %s" % ["ok    " if gut else "FEHLER", t, info])
func b(n := 3) -> void: for i in n: await process_frame
func x(a: Array) -> String: var o := []; OS.execute("python3", ["-I", ProjectSettings.globalize_path("res://dev/fokus_x11.py")] + a, o); return str(o[0]).strip_edges() if o.size() else ""
func taste(k: Key, an: bool) -> void: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = an; Input.parse_input_event(e)
func maus(an: bool, ort: Vector2) -> void: var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = an; e.position = ort; e.global_position = ort; Input.parse_input_event(e)
func gefangen() -> bool: return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
func weg() -> void:
	if kopf: root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	else: OS.create_process("python3", ["-I", ProjectSettings.globalize_path("res://dev/fokus_x11.py"), "fenster", "7"]); await _bis(func() -> bool: return F.weg)
	await b(6)
func hin(warte := 6) -> void:
	if kopf: root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	else: x(["hin", str(DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE))]); await _bis(func() -> bool: return not F.weg)
	await b(warte)
func _bis(c: Callable) -> void:
	var e := Time.get_ticks_msec() + 6000
	while not c.call() and Time.get_ticks_msec() < e: await process_frame
func _los() -> void:
	kopf = DisplayServer.get_name() == "headless"; F = load("res://scripts/core/fokus.gd"); S = load("res://scripts/core/startklar.gd"); g = root.get_node("Game"); g.fluechtig = true; g.leer(); g.settings = g.default_settings(); g.settings.hilfe_gefragt = true; g.settings.fps_grenze = 120; g.start_new()
	load("res://scripts/core/input_setup.gd").setup(); InputMap.action_add_event("hupe", _mausknopf()); h = Haupt.new(); root.add_child(h); fk = F.new(); fk.main = h; h.add_child(fk); var sfx: Node = load("res://scripts/audio/sfx.gd").new(); h.add_child(sfx); h.mod.sfx = sfx; ui = load("res://scripts/ui/ui.gd").new(); ui.fokus = fk; h.ui = ui; h.add_child(ui); S.bildtakt(); await b(10)
	ui.start_game(); await create_timer(.6, true, false, true).timeout; if not kopf: await hin(); ok("Fahren faengt die Maus", gefangen()); x(["setze", "1450", "700"]); await b(4); ok("solange kommt sie nicht aus dem Fenster", x(["maus"]) != "1450 700", x(["maus"]))
	var laut := AudioServer.get_bus_volume_db(0)
	# allein: Alt+Tab
	taste(KEY_W, true); await b(); ok("Gas gedrueckt", Input.is_action_pressed("gas")); await weg()
	ok("allein: Gas losgelassen", not Input.is_action_pressed("gas")); ok("allein: Pause ist auf", ui.offen("pause")); ok("Maus frei", not gefangen()); ok("Ton leiser", AudioServer.get_bus_volume_db(0) < laut - 10.0, "%.1f statt %.1f dB" % [AudioServer.get_bus_volume_db(0), laut]); ok("30 Bilder", Engine.max_fps == 30, str(Engine.max_fps))
	if not kopf: x(["setze", "1450", "700"]); await b(4); ok("Maus auf dem anderen Bildschirm", x(["maus"]) == "1450 700", x(["maus"])); ok("Fenster nicht minimiert", DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_MINIMIZED)
	taste(KEY_W, false); await hin(); ok("zurueck: Pause bleibt auf", ui.offen("pause") and not gefangen()); ok("Ton wieder da", absf(AudioServer.get_bus_volume_db(0) - laut) < .1); ok("Bildrate wieder da", Engine.max_fps == 120, str(Engine.max_fps))
	await create_timer(.4, true, false, true).timeout; ui.zurueck(); await b(4); ok("Weiterfahren faengt die Maus", gefangen() or kopf)
	# im Menue: Maus frei, Fokuswechsel laesst das Menue stehen
	ui.open_phone(); await b(4); ok("Handy: Maus frei", not gefangen()); await weg(); ok("Handy bleibt offen", ui.oberster() != null and ui.oberster().name == "handy"); await hin(); ui.schliesse_alle(); await b(4); ok("danach wieder gefangen", gefangen() or kopf)
	# Klick, der das Fenster nach vorn holt, drueckt keinen Knopf
	ui.pause(); await create_timer(.5, true, false, true).timeout; var kn: Control = ui.oberster().fokus_start(); var mitte := root.get_final_transform() * kn.get_global_transform_with_canvas() * (kn.size * .5); await weg(); await hin(0); maus(true, mitte); await b(); maus(false, mitte); await b(4); ok("Klick beim Zurueckkommen drueckt nichts", ui.offen("pause"))
	await create_timer(.4, true, false, true).timeout; maus(true, mitte); await b(); maus(false, mitte); await b(4); ok("der naechste Klick schon", not ui.offen("pause"), str(mitte)); ui.schliesse_alle(); await b(4)
	# online: keine Pause, Klick faengt wieder ein
	h.mit_freunden = true; taste(KEY_W, true); await b(); await weg(); ok("online: keine Pause", ui.stapel.is_empty()); ok("online: Gas los, Moped rollt aus", not Input.is_action_pressed("gas")); ok("online: Maus frei", not gefangen()); taste(KEY_W, false)
	await hin(); await create_timer(.4, true, false, true).timeout; ok("online zurueck: Maus noch frei", not gefangen()); var gehupt := [false]; var hoer := func() -> void: if Input.is_action_pressed("hupe") or Input.is_action_just_pressed("hupe"): gehupt[0] = true
	process_frame.connect(hoer); maus(true, Vector2(300, 300)); await b(); maus(false, Vector2(300, 300)); await b(4); ok("Klick ins Bild faengt sie", gefangen() or kopf and not F.frei); ok("und loest nichts aus", not gehupt[0] or kopf); maus(true, Vector2(300, 300)); await b(); maus(false, Vector2(300, 300)); await b(4); process_frame.disconnect(hoer); ok("der naechste Klick zaehlt wieder", gehupt[0])
	await weg(); await hin(); await create_timer(.3, true, false, true).timeout; taste(KEY_W, true); await b(4); ok("oder eine Fahrtaste", gefangen() or kopf and not F.frei); taste(KEY_W, false); await b()
	ok("Gamepad im Hintergrund still", Input.is_ignoring_joypad_on_unfocused_application())
	# Bildschirmwahl
	var zwei := [Rect2i(0, 0, 2560, 1440), Rect2i(2560, 200, 1920, 1080)]; ok("zuletzt rechts: rechts", S.schirm_wahl([2560, 200, 1920, 1080], zwei, 0) == 1); ok("rechter weg: Hauptschirm", S.schirm_wahl([2560, 200, 1920, 1080], [zwei[0]], 0) == 0); ok("nichts gemerkt: Hauptschirm", S.schirm_wahl(null, zwei, 1) == 1); ok("andere Aufloesung", S.schirm_wahl([2560, 200, 1280, 720], zwei, 0) == 1); ok("Unsinn gemerkt", S.schirm_wahl(["a"], zwei, 0) == 0)
	print("ERGEBNIS test_fokus: %d Pruefungen, %d Fehler" % [_n, _f]); quit(mini(_f, 100))
func _mausknopf() -> InputEvent: var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; return e
