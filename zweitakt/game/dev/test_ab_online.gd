extends SceneTree
## KANN JEDER IN EINER ONLINE-RUNDE ABSTEIGEN? Das ganze Spiel (scenes/main.tscn) in mehreren Prozessen ohne Bild: einer macht auf, die anderen treten bei, alle druecken echte Tasten.
##   cd game && dev/test_ab_online.sh ORDNER [Zahl der Gaeste]          oder allein (ein Gast): godot --headless --path . --script res://dev/test_ab_online.gd
var gast_pid := 0
var a := {}; var o := ""; var g: Node; var main: Node; var net: Node; var ui: Node; var fehl := 0; var zahl := 0; var ich := ""; var meld: Array = []
func _initialize() -> void: _run.call_deferred()
func ok(was: String, gut: bool, dazu := "") -> void: zahl += 1; fehl += int(not gut); print("%s  %s  %s" % ["gut " if gut else "FEHLER", was, dazu])
func bis(f: Callable, s: float) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		if f.call(): return true
		await process_frame
	return bool(f.call())
func warte(s: float) -> void: await create_timer(s, true, false, true).timeout
func setze(k: String, v := "1") -> void: var d := FileAccess.open(o + k, FileAccess.WRITE); d.store_string(v); d.close()
func lies(k: String, s := 200.0) -> String: await bis(func() -> bool: return FileAccess.file_exists(o + k) and FileAccess.get_file_as_string(o + k) != "", s); return FileAccess.get_file_as_string(o + k) if FileAccess.file_exists(o + k) else ""
func taste(k: Key, s := .12) -> void:
	for an: bool in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = an; Input.parse_input_event(e); await warte(s)
func lage() -> String:
	var f: Node3D = g.fuss; if f == null: return "kein ZuFuss"
	var b: Node3D = f.b; return "zustand %d · geht_ab '%s' · input %s · drive %s · freeze %s · tempo %.2f · lean %.2f · halt %s · menue %s · offen %s · dialog %s · pause %s · f_vergeben %s · zone '%s'" % [f.zustand, f.geht_ab(), b.input_enabled, b.drive, b.freeze, b.st.speed, b.st.lean, f.halt, g.in_menu, ui.offen(), ui.dialog_offen(), paused, f._f_vergeben(), ui.get("zone")]
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("rolle"):          # allein gestartet (tools/ci_tests.sh): selbst der Gastgeber, der Gast kommt als zweites Spiel mit eigenem Spielstand-Ordner dazu
		a.merge({rolle = "wirt", nr = "0", zahl = "1", ordner = OS.get_user_data_dir() + "/ab_online"}); DirAccess.make_dir_recursive_absolute(a.ordner); for q in DirAccess.get_files_at(a.ordner): DirAccess.remove_absolute(a.ordner + "/" + q)
		var x := OS.get_environment("XDG_DATA_HOME"); OS.set_environment("XDG_DATA_HOME", a.ordner + "/gast"); gast_pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ".", "--script", "res://dev/test_ab_online.gd", "--", "--rolle=gast1", "--nr=1", "--zahl=1", "--ordner=" + str(a.ordner)])
		if x == "": OS.unset_environment("XDG_DATA_HOME")
		else: OS.set_environment("XDG_DATA_HOME", x)
	o = a.ordner + "/"; ich = a.rolle; g = root.get_node("Game"); root.get_node("Events").toast.connect(func(t: String, x: String, _k: String) -> void: print("   [Meldung] ", t, " / ", x))
	change_scene_to_file("res://scenes/main.tscn"); await bis(func() -> bool: return current_scene != null and current_scene.get("ui") != null and current_scene.ui.offen("menue") and current_scene.ui._laden == null, 260.0); main = current_scene; ui = main.ui; net = main.mod.net; net.upnp_an = false; net.treff_an = false
	g.settings.name = ich; if not g.has_save(): g.start_new({moped = a.get("moped", "s51")})
	if a.has("regeln"): g.settings["runde"] = {name = "Test", max = 8, privat = false, regeln = JSON.parse_string(a.regeln)}
	var nr := int(a.get("nr", "0")); load("res://scripts/bike/figur_daten.gd").nimm({}); var zh: GDScript = load("res://scripts/shop/zuhause.gd"); if not a.has("ohnehaus"): zh.setze(int(zh.liste()[nr * 7][0]))
	if ich == "wirt": ok("Runde offen", await net.host(24731)); setze("offen")
	else: await lies("offen"); await warte(nr * 1.5); ok("Dabei", await net.join("127.0.0.1:24731"))
	ui.los(ui.start_multiplayer, ["host" if net.gastgeber else "join", str(net.my_code()), ich]); ok("Faehrt", await bis(func() -> bool: return ui.im_spiel and is_instance_valid(g.player) and g.fuss != null, 40)); await warte(4.0)
	setze("da_" + ich); for k in int(a.zahl) + 1: await lies("da_" + ("wirt" if k == 0 else "gast%d" % k))
	await warte(2.0); print("   ", lage()); var f: Node3D = g.fuss
	var y := func(q: Vector2) -> float: return main.ground_y(q.x, q.y) + .05
	# Start vor der eigenen Garage: kurz F = Garage, F halten = absteigen, U auch
	print("   Start: ", lage()); ok("%s: Hinweis zum Absteigen steht da" % ich, str(f.hinweis_ab().get("text", "")) == "Halten: absteigen", str(f.hinweis_ab()))
	await taste(KEY_F); await warte(.8); ok("%s: F kurz oeffnet die Garage" % ich, ui.offen() and ui.oberster().name == "garage" and f.zustand == f.Z.FAHREN, lage()); ui.schliesse_alle(); await warte(1.2)
	await _runter("F halten vor der Garage", taste.bind(KEY_F, .7)); await _runter("U vor der Garage", taste.bind(KEY_U)); await _runter("Y halten am Pad vor der Garage", knopf.bind(JOY_BUTTON_Y, .7))
	# Auf der Strasse, abseits von allem: F und Y kurz
	var frei := Vector2(15 + nr * 2.2, 985); g.player.teleport(Vector3(frei.x, y.call(frei), frei.y), -.6); await warte(2.0); print("   Strasse: ", lage())
	await _runter("F auf der Strasse", taste.bind(KEY_F)); await _runter("Y am Pad auf der Strasse", knopf.bind(JOY_BUTTON_Y, .12))
	# noch im Ausrollen gedrueckt: er merkt es sich
	Input.action_press("gas"); await warte(1.6); Input.action_release("gas"); Input.action_press("bremse"); await bis(func() -> bool: return (g.player.st.velocity as Vector3).length() < 4.0, 6.0); await _runter("F noch im Rollen", taste.bind(KEY_F), true); Input.action_release("bremse")
	# Auftrag mit F-Marke: kurz startet ihn (missions.gd fragt die Taste selbst ab), halten steigt ab
	var mi: Node = root.get_tree().get_first_node_in_group("missions"); var mp := Vector2(15 + nr * 1.2, 975); g.player.teleport(Vector3(mp.x, y.call(mp), mp.y), -.6); await bis(func() -> bool: return str(ui.zone) == "mission", 5.0); await warte(.8)
	if str(ui.zone) == "mission":
		await _runter("F halten an einer Mission", taste.bind(KEY_F, .7)); await bis(func() -> bool: return str(ui.zone) == "mission", 4.0); ok("%s: Mission nicht nebenbei gestartet" % ich, mi.current.is_empty() and not is_instance_valid(mi.lauf)); await warte(.6)
		await taste(KEY_F); ok("%s: F kurz startet die Mission" % ich, await bis(func() -> bool: return not mi.current.is_empty() or is_instance_valid(mi.lauf), 3.0), lage()); mi.abort(); await warte(1.0)
	else: ok("%s: Missionsmarke gefunden" % ich, false, str(ui.zone))
	# Panne: F halten schraubt, F kurz steigt ab
	var pq := Vector2(15 + nr * 2.2, 1012); g.player.teleport(Vector3(pq.x, y.call(pq), pq.y), -.6); await warte(1.5); g.player.verschleiss.bestrafe("auspuff_halter", 2); await warte(1.5); ok("%s: Panne da" % ich, not g.player.verschleiss.aktion().is_empty() and str(f.hinweis_ab().get("text", "")) == "Kurz: absteigen", str(f.hinweis_ab()) + lage()); await _runter("F kurz bei einer Panne", taste.bind(KEY_F))
	setze("fertig_" + ich, str(fehl)); for k in int(a.zahl) + 1: var wer := "wirt" if k == 0 else "gast%d" % k; var e := await lies("fertig_" + wer, 120.0); if ich == "wirt" and k > 0: ok("%s ist fertig, ohne Fehler" % wer, e == "0", e + " Fehler" if e != "" else "kam nicht")
	print("%s: %d Pruefungen, %d Fehler" % [ich, zahl, fehl]); net.leave(); await warte(.5); if gast_pid > 0: await bis(func() -> bool: return not OS.is_process_running(gast_pid), 20.0); if OS.is_process_running(gast_pid): OS.kill(gast_pid)
	quit(mini(fehl, 100))
## Druecken, ist er unten? Sehen es die anderen? Bleibt er unten? Wieder drauf
func _runter(wie: String, druck: Callable, _roll := false) -> void:
	var f: Node3D = g.fuss; var vor := lage(); await druck.call(); var ging: bool = await bis(func() -> bool: return f.zustand == f.Z.LAUFEN, 6.0); ok("%s: %s" % [ich, wie], ging, "" if ging else "vorher %s\n      jetzt %s" % [vor, lage()])
	if not ging: ui.schliesse_alle(); await warte(1.0); return
	Input.action_release("bremse"); nummer += 1; setze("unten%d_%s" % [nummer, ich]); await warte(1.5); ok("%s: bleibt unten" % ich, f.zustand == f.Z.LAUFEN)
	for i: int in net.players: var k: Variant = net.players[i].knoten; if is_instance_valid(k): print("   ich sehe: %s %s" % [net.players[i].name, "zu Fuss" if k.fuss != null and k.fuss.an else "auf dem Moped"])
	f.aufsteigen(); ok("%s: wieder drauf" % ich, await bis(func() -> bool: return f.zustand == f.Z.FAHREN, 9.0)); await warte(1.5)
var nummer := 0
func knopf(k: JoyButton, s := .12) -> void:
	for an: bool in [true, false]: var e := InputEventJoypadButton.new(); e.button_index = k; e.pressed = an; e.pressure = 1.0 if an else 0.0; Input.parse_input_event(e); await warte(s)
