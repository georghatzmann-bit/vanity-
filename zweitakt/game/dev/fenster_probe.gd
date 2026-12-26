extends SceneTree
## FENSTERPROBE fuer echtes Windows: echte Oberflaeche, core/fokus.gd, core/startklar.gd (Vollbild), core/einmal.gd und core/schluss.gd, aber ohne Stadt und ohne grosse Dateien.
## tools/fenster_pruefung.ps1 startet sie, drueckt die Windows-Taste, schiebt die Maus und liest mit. Schalter hinter --:
##   --modus=voll|fenster|exklusiv   --freunde (online: keine Pause)   --zahl=N (kommt beim Schliessen in den Spielstand)   --router=stumm (Verabschiedung dauert ewig)   --einmal
## Zeile bei jeder Aenderung:  [P] <ms> vorn=1 maus=gefangen gas=0 schirm=pause bilder=120 fenster=voll hupe=0
class Netz extends Node:                    # ein Router, der sich nie meldet
	func abschied() -> void: pass
	func abschied_fertig() -> bool: return false
class Haupt extends Node:
	const Schluss := preload("res://scripts/core/schluss.gd")
	var ui: Node; var cam: Node; var mod := {}; var freunde := false; var bike: Node3D; var zahl := 0
	func _online() -> bool: return freunde
	func _remember() -> void: pass
	func _notification(w: int) -> void:
		if w == NOTIFICATION_WM_CLOSE_REQUEST: get_node("/root/Game").state.probe = zahl; print("[Ende] ab %d" % int(Time.get_unix_time_from_system() * 1000.0)); Schluss.los(self)
var h: Haupt; var S: GDScript; var g: Node; var _alt := ""; var _hupe := 0
func _init() -> void: _los.call_deferred()
func _w(n: String, def := "") -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return a.trim_prefix("--" + n + "=")
	return def
func _an(n: String) -> bool: return OS.get_cmdline_user_args().has("--" + n)
func _los() -> void:
	auto_accept_quit = false; S = load("res://scripts/core/startklar.gd"); g = root.get_node("Game"); print("[P] geladen %d" % int(g.state.get("probe", 0)))
	if _an("einmal"):
		var E: GDScript = load("res://scripts/core/einmal.gd"); if not E.erster(): quit(); return
		root.add_child(E.new())
	if not g.has_save(): g.start_new()
	g.settings.hilfe_gefragt = true; g.settings.fps_grenze = 120; g.settings.fullscreen = _w("modus", "voll") != "fenster"; g.settings.vollbild_exklusiv = _w("modus") == "exklusiv"; load("res://scripts/core/input_setup.gd").setup(); var k := InputEventMouseButton.new(); k.button_index = MOUSE_BUTTON_LEFT; InputMap.action_add_event("hupe", k)
	h = Haupt.new(); h.freunde = _an("freunde"); h.zahl = int(_w("zahl", "0")); root.add_child(h); if _w("router") == "stumm": h.mod.net = Netz.new(); h.add_child(h.mod.net)
	var fk: Node = (load("res://scripts/core/fokus.gd") as GDScript).new(); fk.main = h; h.add_child(fk); S.schirm(); S.fenster(g.settings.fullscreen); S.bildtakt(); S.ort("fahrt")
	var hg := ColorRect.new(); hg.color = Color(.13, .30, .20); hg.set_anchors_preset(Control.PRESET_FULL_RECT); var cl := CanvasLayer.new(); cl.layer = -5; cl.add_child(hg); root.add_child(cl); h.ui = load("res://scripts/ui/ui.gd").new(); h.ui.fokus = fk; h.add_child(h.ui)
	await process_frame; await process_frame; h.ui.start_game(); process_frame.connect(_schau); await create_timer(1.0, true, false, true).timeout
	print("[P] bereit pid=%d hwnd=%d groesse=%s schirm=%s treiber=%s" % [OS.get_process_id(), DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE), DisplayServer.window_get_size(), DisplayServer.screen_get_size(), RenderingServer.get_current_rendering_driver_name()])
func _schau() -> void:
	if Input.is_action_just_pressed("hupe"): _hupe += 1
	var o: Control = h.ui.oberster(); var z := "vorn=%d maus=%s gas=%d schirm=%s bilder=%d fenster=%s hupe=%d" % [int(DisplayServer.window_is_focused()), {Input.MOUSE_MODE_VISIBLE: "frei", Input.MOUSE_MODE_HIDDEN: "versteckt", Input.MOUSE_MODE_CAPTURED: "gefangen"}.get(Input.mouse_mode, "?"), int(Input.is_action_pressed("gas")), str(o.name) if o else "keiner", Engine.max_fps, ["frei", "klein", "gross", "voll", "exklusiv"][DisplayServer.window_get_mode()], _hupe]
	if z != _alt: _alt = z; print("[P] %d %s" % [Time.get_ticks_msec(), z])
