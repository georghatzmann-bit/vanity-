extends Node
## SELBSTTEST im fertigen Programm: spielt ohne Zutun vom Menue bis in die Stadt, faehrt mit den echten Tasten durch den Ort, oeffnet jeden Bildschirm und beendet sich.
##   ZweitaktHeimsheim.exe -- --selbsttest=180 [--stufe=mittel] [--moped=schwalbe] [--bilder=C:\ordner]        (auch mit --headless davor)
## Spielstand und Einstellungen bleiben unberuehrt. Rueckgabe 0 = alles gut, sonst Zahl der Beanstandungen. Ergebnis steht im Protokoll (Zeilen mit [Selbsttest]).
const Startklar := preload("res://scripts/core/startklar.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const ZIELE := [Vector2(-155, 499), Vector2(489, -1212), Vector2(-270, 1240), Vector2(632, 807), Vector2(15, 975)]
const SCHIRME := ["pause", "karte", "handy", "garage", "dealer", "rathaus", "lobby", "einstellungen", "quellen"]
var main: Node
var _ordner := ""; var _maengel := 0; var _pts := PackedVector2Array(); var _i := 0; var _ziel := 0; var _faehrt := false; var _steht := 0.0; var _stuerze := 0; var _hilfe := 0; var _km := 0.0; var _alt := Vector3.ZERO; var _bilder := 0; var _dt_max := 0.0; var _tempo := 0.0; var _zeit := 0.0; var _us := 0; var _zaeh := 0

func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS; Events.crash.connect(func(_i2: float, _p: Vector3) -> void: _stuerze += 1); _los()
func _sag(t: String) -> void: print("[Selbsttest] ", t)
func _pruefe(n: String, gut: bool, info := "") -> void:
	if not gut: _maengel += 1
	_sag("%s %s %s" % ["OK    " if gut else "FEHLER", n, info])
func _warte(s: float) -> void: await get_tree().create_timer(s, true, false, true).timeout
func _bis(c: Callable, s: float) -> bool:
	var e := Time.get_ticks_msec() + int(s * 1000.0)
	while not c.call():
		if Time.get_ticks_msec() > e: return false
		await get_tree().process_frame
	return true
func _taste(a: String) -> void: Input.action_press(a); await _warte(.12); Input.action_release(a)
func _bild(n: String) -> void:
	if _ordner == "" or Startklar.ohne_bild(): return
	for i in 8: await get_tree().process_frame                   # bei sehr langsamer Grafik: erst wenn Blenden und Schirme wirklich gezeichnet sind
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(_ordner.path_join(n + ".png"))
func _zahlen(n: String) -> void:
	var R := RenderingServer; var g := "ohne Bild" if Startklar.ohne_bild() else "%d Zeichenaufrufe, %.2f Mio Dreiecke, %d MB Grafikspeicher, %d Shader, Spiel selbst %d MB" % [R.get_rendering_info(R.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), R.get_rendering_info(R.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, R.get_rendering_info(R.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, Startklar.shader(), OS.get_static_memory_usage() / 1048576]
	_sag("%s: %.1f Bilder/s (laengstes Bild %d ms, %d ueber 50 ms), %s, Knoten %d, Physik %.1f ms" % [n, Engine.get_frames_per_second(), roundi(_dt_max), _zaeh, g, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]); _dt_max = 0.0; _zaeh = 0

func _los() -> void:
	var sek := float(Startklar.wert("--selbsttest", "60")); _ordner = Startklar.wert("--bilder"); if _ordner != "": DirAccess.make_dir_recursive_absolute(_ordner)
	var ui: Node = main.ui; _pruefe("Menue ist da", await _bis(func() -> bool: return ui.offen("menue") and ui._laden == null, 120.0), "nach %.1f s" % (Time.get_ticks_msec() * .001)); await _warte(1.0); _zahlen("Menue"); await _bild("0_menue")
	var mo := Startklar.wert("--moped")
	if mo == "": ui.los(ui.start_new)
	else:                                                                               # wie ein Spieler: "Welches Moped faehrst du in echt?" aufmachen, blaettern, nehmen
		Game.settings.hilfe_gefragt = true; ui.oeffne("startwahl", {weiter = "start_new"}); var w: Control = ui.oberster(); for i in w._l.size(): if w._l[i][0] == mo: w._reiter.setze(i)
		var da: bool = await _bis(func() -> bool: return w._steht == mo, 30.0); await _warte(1.5); _pruefe("Startmoped steht auf der Buehne", da and w.id == mo and w.raum.is_ancestor_of(get_viewport().get_camera_3d()), str(get_viewport().get_camera_3d().get_path())); await _bild("0_startwahl"); w._ja.pressed.emit()
	_pruefe("Neues Spiel startet", await _bis(func() -> bool: return ui.im_spiel and is_instance_valid(Game.player), 60.0)); await _warte(2.0); await _bild("1_start")
	if main.mod.get("missions"): main.mod.missions.abort()                    # freie Fahrt
	await _warte(1.0); if mo != "": _pruefe("Es ist das gewaehlte", Game.state.current == mo and Game.state.start.moped == mo and str(Game.player.cfg.bike) == mo, str(Game.state.current))
	var ka := get_viewport().get_camera_3d(); _pruefe("Kamera ist beim Moped", ka != null and main.cam != null and ka == main.cam.cam and Game.camera == ka and ka.global_position.distance_to(Game.player.global_position) < 15.0, "%s, %.1f m" % [ka.get_path() if ka else NodePath(), ka.global_position.distance_to(Game.player.global_position) if ka else -1.0])
	_pruefe("Moped steht", is_instance_valid(Game.player) and not Game.player.st.crashed); _alt = Game.player.global_position; _faehrt = true; _weiter()
	var ende := Time.get_ticks_msec() + int(sek * 1000.0); var t := 0
	while Time.get_ticks_msec() < ende:
		await _warte(minf(15.0, (ende - Time.get_ticks_msec()) * .001 + .05)); t += 1; var p: Vector3 = Game.player.global_position
		_zahlen("Fahrt %3d s, %5.0f m, %s bei (%.0f, %.0f)" % [t * 15, _km, "%.0f km/h" % (float(Game.player.st.speed) * 3.6), p.x, p.z]); if _ordner != "" and t % 2 == 1: _bilder += 1; await _bild("2_fahrt%02d" % _bilder)
	_faehrt = false; _loslassen(); _pruefe("Ist gefahren", _km > _zeit * 2.0, "%.0f m in %.0f s Spielzeit, Spitze %.0f km/h, %d Stuerze, %d mal zurueckgesetzt" % [_km, _zeit, _tempo * 3.6, _stuerze, _hilfe]); await _warte(3.0)
	for s: String in SCHIRME:
		if main.mod.get("missions") and not (main.mod.missions.current as Dictionary).is_empty(): main.mod.missions.abort()
		ui.schliesse_alle(); if Game.player.st.crashed: Game.player.reset_upright()
		await _warte(.4); ui.oeffne(s); var da: bool = await _bis(func() -> bool: return ui.offen(s), 8.0); await _warte(1.2); await _bild("3_" + s); ui.zurueck(); await _warte(.6)
		_pruefe("Bildschirm " + s, da and not ui.offen(s) and not get_tree().paused, "auf und wieder zu")
	ui.schliesse_alle(); await _warte(.5); var o: Vector3 = Game.player.global_position; Game.player.reset_upright(); await _warte(1.5); Input.action_press("gas", 1.0); await _warte(4.0); Input.action_release("gas"); _pruefe("Faehrt danach weiter", Game.player.global_position.distance_to(o) > 4.0, "%.0f m" % Game.player.global_position.distance_to(o))
	ui.los(ui.quit_to_menu); _pruefe("Zurueck ins Hauptmenue", await _bis(func() -> bool: return ui.offen("menue") and not ui._schwarz.visible, 40.0)); await _warte(1.0); await _bild("4_menue")
	var z: RefCounted = Startklar.zaehler; _pruefe("Keine Fehlermeldungen", z.fehler == 0, "%d Fehler, %d Warnungen" % [z.fehler, z.warnungen]); for k: String in z.liste: _sag("   %d mal: %s" % [z.liste[k], k])
	_sag("FERTIG mit %d Beanstandungen nach %.0f s" % [_maengel, Time.get_ticks_msec() * .001]); get_tree().quit(mini(_maengel, 100))

# ------------------------------------------------------------------ Autopilot: folgt der Wegsuche mit den echten Tasten
func _weiter() -> void:
	var p := Vector2(Game.player.global_position.x, Game.player.global_position.z); var z: Vector2 = ZIELE[_ziel % ZIELE.size()]; var h := Strecke.halt(z, 120.0); var r := Strecke.route(p, h.get("ort", z)); _ziel += 1; _pts = Strecke.gleich(r.pts, 2.0); _i = 0
	if _pts.size() > 4: var d := _pts[4] - p; var b := Game.player.global_basis; if absf(Vector2(-b.z.x, -b.z.z).angle_to(d)) > 1.3: Game.player.teleport(Game.player.global_position + Vector3.UP * .15, atan2(-d.x, -d.y))        # Weg geht nach hinten los: umdrehen statt rangieren
func _loslassen() -> void: for a in ["gas", "bremse", "links", "rechts"]: Input.action_release(a)
func _process(_dt: float) -> void: var u := Time.get_ticks_usec(); var d := (u - _us) * .001 if _us > 0 else 0.0; _us = u; _dt_max = maxf(_dt_max, d); _zaeh += 1 if d > 50.0 else 0
func _physics_process(dt: float) -> void:
	if not _faehrt or not is_instance_valid(Game.player) or _pts.size() < 3: return
	_zeit += dt; var b: Node3D = Game.player; var q := Vector2(b.global_position.x, b.global_position.z); var v: float = b.st.speed; var weg := b.global_position.distance_to(_alt); if weg < 30.0: _km += weg
	_alt = b.global_position; _tempo = maxf(_tempo, v); var best := INF
	for k in range(maxi(_i - 3, 0), mini(_i + 14, _pts.size())): var d := _pts[k].distance_squared_to(q); if d < best: best = d; _i = k
	if _i >= _pts.size() - 6: _weiter(); return
	var vor := _pts[mini(_i + int(2.5 + v * .28), _pts.size() - 1)] - q; var fwd := Vector2(-b.global_basis.z.x, -b.global_basis.z.z); var err := fwd.angle_to(vor)          # + = rechts (x Ost, z Sued)
	var knick := 0.0; for k in range(_i + 1, mini(_i + 5 + int(v * 1.1), _pts.size() - 2)): knick = maxf(knick, absf((_pts[k] - _pts[k - 1]).angle_to(_pts[mini(k + 2, _pts.size() - 1)] - _pts[k])))
	var soll := lerpf(12.5, 3.6, clampf(knick * 1.5 + maxf(absf(err) - .25, 0.0), 0.0, 1.0)); _druck("rechts", clampf(err * 1.5, 0.0, 1.0)); _druck("links", clampf(-err * 1.5, 0.0, 1.0)); _druck("gas", clampf((soll - v) * .35, 0.0, .75)); _druck("bremse", clampf((v - soll - 1.0) * .25, 0.0, .8) if v > 2.0 else 0.0)
	_steht = _steht + dt if absf(v) < .7 or b.st.crashed or best > 400.0 else 0.0
	if _steht > 6.0: _steht = 0.0; _hilfe += 1; b.reset_upright(); _weiter.call_deferred()
func _druck(a: String, s: float) -> void:
	if s > .02: Input.action_press(a, s)
	elif Input.is_action_pressed(a): Input.action_release(a)
