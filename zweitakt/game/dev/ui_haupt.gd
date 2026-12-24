extends SceneTree
## Echter Ablauf mit main.tscn: Laden -> Menue -> Neues Spiel -> Pause -> Karte -> Schnellreise -> Hauptmenue. Mit --out=/pfad/ auch Bilder.
##   headless: godot --headless --path . --script res://dev/ui_haupt.gd          Bilder: tools/run.sh 1280x720 --script res://dev/ui_haupt.gd -- --fenster --out=/pfad/
var alt := {}; var out := ""; var fails := 0; var ui: Node; var t0 := 0
func _initialize() -> void: _run.call_deferred()
func ok(n: String, c: bool, info := "") -> void:
	if not c: fails += 1
	print("   %s %s %s  (%.1f s)" % ["OK    " if c else "FEHLER", n, info, (Time.get_ticks_msec() - t0) * .001])
func warte(s: float) -> void: await create_timer(s, true, false, true).timeout
func bild(n: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless": return
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(out + n + ".png")
	print("   BILD %s  Grafikspeicher %d MB (Texturen %d, Puffer %d)  Dreiecke %.2f Mio  Zeichenaufrufe %d" % [n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) * 1e-6, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
func taste(k: Key) -> void:
	for an in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = an; Input.parse_input_event(e); await process_frame
	await process_frame
func _run() -> void:
	t0 = Time.get_ticks_msec(); for s in OS.get_cmdline_user_args(): if s.begins_with("--out="): out = s.trim_prefix("--out=")
	var g := root.get_node("Game"); for f: String in [g.SAVE, g.SETTINGS]: alt[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	g.leer(); g.settings = g.default_settings(); g.settings.fullscreen = false; for q in OS.get_cmdline_user_args(): if q.begins_with("--stufe="): g.settings.preset = q.trim_prefix("--stufe=")
	var m: Node = load("res://scenes/main.tscn").instantiate(); root.add_child(m); ui = m.ui; ok("Oberflaeche da", ui != null); if ui == null: quit(1); return
	await process_frame; await process_frame; await bild("h0"); while not ui.offen("menue"): await process_frame
	ok("Menue offen", true); while ui._laden: await process_frame
	await warte(1.2); await bild("h1"); ok("Kein Weiterspielen ohne Spielstand", ui.oberster()._liste.get_child(0).titel == "Neues Spiel"); await taste(KEY_ENTER); while not ui.im_spiel: await process_frame
	await warte(2.0); ok("Fahrt laeuft", is_instance_valid(g.player) and ui.hud.visible); await bild("h2"); var p: Node3D = g.player; ok("Moped steht", p.global_position.distance_to(Vector3(15, p.global_position.y, 975)) < 6.0, str(p.global_position)); Input.action_press("gas"); await warte(5.0); await bild("h3"); Input.action_release("gas"); ok("Tacho zeigt Tempo", ui.hud.tacho.kmh > 2.0, "%.1f km/h, Drehzahl %.2f" % [ui.hud.tacho.kmh, ui.hud.tacho._dreh])
	await taste(KEY_ESCAPE); await warte(.6); ok("Pause", ui.offen("pause") and paused); await bild("h4"); var o := p.global_position; await warte(.5); ok("Moped steht still", p.global_position.distance_to(o) < .01); await taste(KEY_ESCAPE); await warte(.4); ok("Weiter", not paused and not ui.offen())
	await taste(KEY_M); await warte(1.0); ok("Karte", ui.offen("karte")); g.state.money = 200; var k: Control = ui.oberster(); k._waehle(k._orte.filter(func(q: Dictionary) -> bool: return q.id == "mcdonalds")[0]); await bild("h5"); var grund: String = k.reise_grund(k._wahl); await taste(KEY_X); await warte(3.0); if grund != "": print("   HINWEIS Schnellreise gesperrt: ", grund)
	ok("Schnellreise", grund != "" or Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(489, -1212)) < 110.0, str(p.global_position)); ok("Nicht gestuerzt", not p.st.crashed); await bild("h6")
	if grund != "":                                   # Geschichte laeuft: abbrechen, dann muss die Schnellreise gehen
		if m.mod.missions: m.mod.missions.abort()
		await warte(.5); if not ui.offen("karte"): await taste(KEY_M); await warte(1.0)
		k = ui.oberster(); k._waehle(k._orte.filter(func(q: Dictionary) -> bool: return q.id == "mcdonalds")[0]); print("   Grund jetzt: '", k.reise_grund(k._wahl), "'"); await taste(KEY_X); await warte(3.0)
		ok("Schnellreise nach Abbruch", Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(489, -1212)) < 110.0, str(p.global_position))
	ui.los(ui.quit_to_menu); await warte(2.0); ok("Zurueck im Hauptmenue", ui.offen("menue") and not ui.hud.visible and not ui._schwarz.visible); ok("Weiterspielen steht da", ui.oberster()._liste.get_child(0).titel == "Weiterspielen"); await bild("h7")
	for f: String in alt:
		if alt[f] == null: DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		else: var d := FileAccess.open(f, FileAccess.WRITE); d.store_buffer(alt[f]); d.close()
	print("%d Fehler" % fails); quit(fails)
