extends "res://dev/test_ui2.gd"
## 0.2.2.1: Werkstatt direkt aus dem Pausenmenue (auch online, niemand fliegt raus) und Enter nach einem Mausklick
##   godot --headless --path . --script res://dev/test_werkstatt_pause.gd
func _run() -> void:
	laut = true; U = load("res://scripts/ui/umbau.gd"); UB = load("res://dev/umbauten.gd"); b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); await b.warte(1.0); await b.ui.show_menu(); await b.warte(.3); b.ui.start_game(); await b.warte(.5); root.size = Vector2i(1920, 1080)
	if has_method("_enter_nach_maus"): await call("_enter_nach_maus")
	b.ui.schliesse_alle(); await b.warte(.4); b.ui.pause(); await b.warte(.5); var p: Control = b.ui.oberster(); var l: Array = p.sp_zeilen.get_children().map(func(z: Node) -> String: return str(z.accessibility_name)); print(l)
	var w: Control = null; for z: Control in p.sp_zeilen.get_children(): if str(z.accessibility_name) == "Werkstatt": w = z
	ok("Werkstatt steht im Pausenmenue", w != null)
	if w:
		b.p.st.airborne = true; w.pressed.emit(); await b.warte(.3); ok("Im Sprung nicht", b.ui.oberster().name == "pause"); b.p.st.airborne = false; b.p.st.speed = 9.0; b.p.ziel = Vector3.INF; w.pressed.emit(); await b.warte(.8); ok("In Fahrt: wird hingestellt und geht auf", b.ui.oberster().name == "garage" and b.p.ziel != Vector3.INF); b.ui.zurueck(); await b.warte(.5)
		b.p.st.speed = 0.0; w.pressed.emit(); await b.warte(.8); ok("Im Stand geht sie auf", b.ui.oberster().name == "garage"); ok("Das Spiel laeuft weiter (nicht im Hauptmenue)", b.ui.im_spiel); b.ui.zurueck(); await b.warte(.5); ok("Zurueck fuehrt ins Pausenmenue", b.ui.oberster().name == "pause")
	b.zurueck(); quit()
