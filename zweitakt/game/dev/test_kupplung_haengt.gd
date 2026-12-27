extends SceneTree
## 0.2.3: Umschalt bleibt nicht haengen, auch wenn das Loslassen verloren ging (core/fokus.gd _loesen)
##   godot --headless --path . --script res://dev/test_kupplung_haengt.gd
var Fokus: GDScript
var fehler := 0
func ok(n: String, w: bool, mehr := "") -> void:
	if not w: fehler += 1
	print("   %s %s  %s" % ["OK    " if w else "FEHLER", n, mehr])
func taste(k: Key, ab: bool, um := false, echo := false) -> InputEventKey: var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = ab; e.echo = echo; e.shift_pressed = um; return e
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	Fokus = load("res://scripts/core/fokus.gd"); load("res://scripts/core/input_setup.gd").setup(); var f: Node = Fokus.new()
	Input.parse_input_event(taste(KEY_SHIFT, true, true)); await process_frame; await process_frame
	ok("Umschalt gedrueckt ist Kupplung", Input.is_action_pressed(&"kupplung"))
	f._loesen(taste(KEY_W, true, true)); await process_frame; await process_frame
	ok("W mit gehaltener Umschalt laesst sie gedrueckt", Input.is_action_pressed(&"kupplung"))
	f._loesen(taste(KEY_W, true, false, true)); await process_frame; await process_frame
	ok("Loslassen verloren, W wiederholt: Kupplung kommt frei", not Input.is_action_pressed(&"kupplung"))
	Input.parse_input_event(taste(KEY_SHIFT, true, true)); await process_frame; await process_frame
	ok("Danach geht sie ganz normal wieder", Input.is_action_pressed(&"kupplung"))
	Input.parse_input_event(taste(KEY_SHIFT, false)); await process_frame; await process_frame
	ok("Und normal loslassen auch", not Input.is_action_pressed(&"kupplung"))
	ok("Umschalt selbst loest sich nicht auf", Fokus.haengt(taste(KEY_SHIFT, true, false)).is_empty())
	f.free(); print("KUPPLUNG: %d Fehler" % fehler); quit(1 if fehler else 0)
