extends SceneTree
## Lautstaerke wirklich nachmessen: jede Quelle abspielen, Pegel je Bus lesen, Regler mit nachgestellter Maus und Tasten bewegen, wieder messen.
##   Aufruf: godot --headless --path game --audio-driver Dummy --script res://dev/test_ton.gd      (eigener leerer Spielstand-Ordner: XDG_DATA_HOME=$(mktemp -d))
## Der Dummy-Treiber mischt wirklich, nur ohne Lautsprecher: get_bus_peak_volume_left_db liefert echte Pegel (nach der Buslautstaerke).
const BUSSE := {vol_master = "Master", vol_engine = "Motor", vol_music = "Musik", vol_fx = "FX", vol_umgebung = "Umgebung", vol_stimmen = "Stimmen", vol_ui = "UI"}
## Probe je Regler: Klang, der auf genau diesem Bus landen muss
const KLANG := {vol_fx = "reifen_quietschen", vol_umgebung = "auto_diesel", vol_stimmen = "ui_info", vol_ui = "ui_klick"}
var b: RefCounted; var g: Node; var sfx: Node; var mus: Node; var fehler := 0; var gut := 0; var ohr: AudioStreamPlayer
func _initialize() -> void: _run.call_deferred()
func ok(was: String, stimmt: bool, wert := "") -> void:
	if stimmt: gut += 1
	else: fehler += 1
	print(("  ok      " if stimmt else "  FEHLER  ") + was + ("" if wert == "" else "   " + wert))
func pegel(bus: String, s := .5) -> float:
	var i := AudioServer.get_bus_index(bus); var m := -99.0; var t := Time.get_ticks_msec() + int(s * 1000.0); await process_frame; await process_frame
	while Time.get_ticks_msec() < t: await process_frame; m = maxf(m, maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)))
	return m
## Kurze Klaenge: Der Menueklick ist seit 0.2.2 echt, sein Anschlag dauert 10 ms. Der Buspegel je Bild trifft bei langsamen Bildern nur den Ausklang, darum hier jeden Abtastwert mitlesen
func kurz_pegel(bus: String, tu: Callable) -> float:
	var i := AudioServer.get_bus_index(bus); var c := AudioEffectCapture.new(); c.buffer_length = 2.0; AudioServer.add_bus_effect(i, c); await b.warte(.25); c.clear_buffer(); tu.call(); await b.warte(.45); var m := .00001
	for v: Vector2 in c.get_buffer(c.get_frames_available()): m = maxf(m, maxf(absf(v.x), absf(v.y)))
	AudioServer.remove_bus_effect(i, AudioServer.get_bus_effect_count(i) - 1); return linear_to_db(m) + AudioServer.get_bus_volume_db(i)
func punkt(z: Control, f: float) -> Vector2: var r: Rect2 = z._schiene(); return root.get_final_transform() * (z.global_position + Vector2(r.position.x + r.size.x * f, z.size.y * .5) * z.get_global_transform().get_scale())
func maus(p: Vector2, knopf := 0, an := false, halten := false) -> void:
	if knopf > 0: var e := InputEventMouseButton.new(); e.button_index = knopf as MouseButton; e.pressed = an; e.position = p; e.global_position = p; e.button_mask = MOUSE_BUTTON_MASK_LEFT if an and knopf == 1 else 0; Input.parse_input_event(e)
	else: var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; m.relative = Vector2(4, 0); m.button_mask = MOUSE_BUTTON_MASK_LEFT if halten else 0; Input.parse_input_event(m)
	await b.bilder(2)
func taste(k: Key) -> void:
	for an: bool in [true, false]: var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = an; Input.parse_input_event(e); await b.bilder(2)
func zeile(s: Control, k: String) -> Control:
	for z: Node in s.find_children("*", "Button", true, false): if z.get("k") == k: return z
	return null
func stelle(k: String, w: float) -> void: g.settings[k] = w; sfx.apply_volumes(); await b.warte(.3)
## Dauerton direkt auf einen Bus legen, um die Kurve zu messen (Klaenge schwanken, ein Ton nicht)
func dauerton(bus: String) -> void:
	if ohr == null:
		ohr = AudioStreamPlayer.new(); root.add_child(ohr); ohr.process_mode = Node.PROCESS_MODE_ALWAYS; var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = 44100; var d := PackedByteArray(); d.resize(882)
		for i in 441: d.encode_s16(i * 2, int(sin(TAU * i * 10.0 / 441.0) * 3000.0))
		w.data = d; w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = 441; ohr.stream = w
	ohr.stop(); ohr.bus = bus; ohr.play()

func _run() -> void:
	b = load("res://dev/ui_buehne.gd").new(self); g = b.g; g.fluechtig = false; root.size = Vector2i(1280, 720)
	sfx = load("res://scripts/audio/sfx.gd").new(); root.add_child(sfx); mus = load("res://scripts/audio/music.gd").new(); root.add_child(mus); mus.set_mode("menue"); await b.warte(1.0)
	print("== Busse"); for k: String in BUSSE: ok(BUSSE[k], AudioServer.get_bus_index(BUSSE[k]) >= 0, "-> " + str(AudioServer.get_bus_send(AudioServer.get_bus_index(BUSSE[k]))))
	print("== Jede Quelle landet auf ihrem Bus")
	for k: String in KLANG:
		mus.set_mode("aus"); await b.warte(.5); var p := await kurz_pegel(BUSSE[k], sfx.play.bind(KLANG[k]))
		ok("%s  %s" % [KLANG[k], BUSSE[k]], p > -60.0, "%.1f dB" % p); await b.warte(.5)
	print("== Kurve je Bus: 100, 50, 25, 5, 0 %  und stumm")
	for k: String in BUSSE:
		var alt: float = g.settings[k]; dauerton(BUSSE[k]); var l := []; for w: float in [1.0, .5, .25, .05, 0.0]: await stelle(k, w); l.append(await pegel(BUSSE[k], .16))
		await stelle(k, 1.0); sfx.setze_stumm(k, true); await b.warte(.3); var st := await pegel(BUSSE[k], .16); sfx.setze_stumm(k, false); await stelle(k, alt)
		ok(BUSSE[k], l[1] < l[0] - 8.0 and l[2] < l[1] - 7.0 and l[4] < -90.0 and st < -90.0, "%.1f  %.1f  %.1f  %.1f  %.1f  stumm %.1f dB" % [l[0], l[1], l[2], l[3], l[4], st])
	ohr.stop(); print("== Bedienen: Maus, Rad, Tasten (im Spiel, angehalten)")
	b.ui.start_game(); g.in_menu = false; mus.set_mode("fahrt"); await b.bilder(3); var s: Control = b.ui.oeffne("einstellungen", {reiter = 1}); s.mehr(true); await b.warte(1.2); ok("Spiel ist angehalten", paused)
	for k: String in BUSSE:
		var z := zeile(s, k); g.settings[k] = .5; z.ton_neu(); await b.bilder(2); s._rolle.ensure_control_visible(z); await b.bilder(2)
		await maus(punkt(z, .9)); await maus(punkt(z, .9), 1, true); await maus(punkt(z, .9), 1, false); var kl: float = g.settings[k]
		await maus(punkt(z, .9), 1, true); for i in 5: await maus(punkt(z, .9 - .14 * (i + 1)) + Vector2(0, 7 * i), 0, false, true)
		await maus(punkt(z, .2) + Vector2(0, 40), 1, false); var zi: float = g.settings[k]
		await b.warte(.5); await maus(punkt(z, .5)); for i in 2: await maus(punkt(z, .5), MOUSE_BUTTON_WHEEL_UP, true); await maus(punkt(z, .5), MOUSE_BUTTON_WHEEL_UP, false)
		var ra: float = g.settings[k]; z.grab_focus(); await taste(KEY_LEFT); var ta: float = g.settings[k]; await taste(KEY_ENTER); var st: bool = sfx.stumm(k); await b.bilder(16); var still := AudioServer.is_bus_mute(AudioServer.get_bus_index(BUSSE[k])); await taste(KEY_ENTER)
		var f: Vector2 = root.get_final_transform() * (z.global_position + (z._tonfeld() as Rect2).get_center() * z.get_global_transform().get_scale()); await maus(f); await maus(f, 1, true); await maus(f, 1, false); var st2: bool = sfx.stumm(k); await maus(f, 1, true); await maus(f, 1, false)
		ok(z.titel, absf(kl - .9) < .03 and absf(zi - .2) < .03 and absf(ra - .3) < .03 and absf(ta - .25) < .03 and st and still and st2 and not sfx.stumm(k), "Klick %.2f  Ziehen %.2f  Rad %.2f  Pfeil %.2f  Enter stumm %s  Symbol stumm %s" % [kl, zi, ra, ta, st, st2]); g.settings[k] = g.default_settings()[k]; z.ton_neu(); sfx.apply_volumes()
	print("== Hoerprobe, waehrend das Spiel steht"); load("res://scripts/audio/engine_audio.gd").vorladen(g.config()); await b.warte(3.0); g.settings.stumm = {"vol_music": true}; sfx.apply_volumes()
	for k: String in ["vol_engine", "vol_master", "vol_umgebung", "vol_fx", "vol_stimmen", "vol_ui"]: await b.warte(1.5); var z := zeile(s, k); z.aendere(-1); var p := await pegel(BUSSE[k], .6); p = (await kurz_pegel("UI", z.aendere.bind(1))) if k == "vol_ui" else p; ok("Probe " + z.titel, p > -45.0, "%.1f dB" % p)
	g.settings.stumm = {}; sfx.apply_volumes(); await b.warte(1.2)
	print("== Musik im Reiter Ton klar, Weiterfahren aendert nichts mehr"); var m1 := await pegel("Musik", 5.0); var c1: float = mus._cut; b.ui.schliesse_alle(); mus.set_intensity(1.0); await b.warte(.5); mus.set_intensity(1.0); var m2 := await pegel("Musik", 5.0); ok("gleich laut, kein dumpfer Filter", absf(m1 - m2) < 5.0 and c1 > 15000.0, "Einstellungen %.1f dB, Fahrt bei Vollgas %.1f dB" % [m1, m2])
	print("== Taste Musik aus"); await taste(KEY_K); await b.warte(.15); var aus := await pegel("Musik", .4); ok("K beim Fahren", sfx.stumm("vol_music") and aus < -90.0, "%.1f dB" % aus); b.ui.pause(); await b.bilder(6); ok("Pause laesst die Musik stumm", sfx.stumm("vol_music")); await taste(KEY_K); await b.bilder(4); ok("K in der Pause wieder an", not sfx.stumm("vol_music"))      # die neue Pause (0.2.2) hat keinen Musikregler mehr, nur den Tastenhinweis: geprueft wird der Zustand selbst
	mus.radio(false); ok("Radio aus", not mus.radio_an() and mus.station == mus.AUS); mus.radio(true); ok("Radio an, alter Sender", mus.station == 0); await taste(KEY_B); ok("B wechselt den Sender in der Pause", mus.station == 1, mus.station_name()); b.ui.schliesse_alle(); await b.bilder(3); await taste(KEY_B); ok("und beim Fahren", mus.station == 2, mus.station_name())
	print("== Bleibt nach Neustart"); g.settings.vol_music = .15; sfx.setze_stumm("vol_fx", true); await b.warte(1.0); var neu: Dictionary = g._einstellungen(); ok("Datei hat die Werte ohne Verlassen des Menues", absf(neu.vol_music - .15) < .001 and neu.stumm.get("vol_fx", false) and neu.radio == 2, str(neu.vol_music))
	g._store(g.SETTINGS, {vol_music = .55, vol_fx = .3, vol_ui = .2, assist = .6, traffic = .4}); neu = g._einstellungen(); ok("Datei aus 0.1 zieht um", is_equal_approx(neu.vol_music, .45) and is_equal_approx(neu.vol_umgebung, .3) and is_equal_approx(neu.vol_stimmen, .2) and neu.assist == .6 and neu.fassung == g.FASSUNG)
	await _regeln(); print("\nTON: %d gut, %d Fehler" % [gut, fehler]); b.zurueck(); quit(1 if fehler else 0)

func _regeln() -> void:
	print("== Regeln der Runde"); g.settings = g.default_settings(); g.setze_regel("polizei", "hart"); ok("allein: eigene Werte", g.regel("polizei") == "hart" and is_equal_approx(g.regel("assist"), .6) and g.regel("zeitraffer") == 30.0)
	g.setze_regel("tageszeit", "nacht"); ok("Immer Nacht: Uhr steht auf 23", g.regel("zeitraffer") == 0.0 and absf(float(g.state.hour) - 23.0) < .01); g.setze_regel("tageszeit", "laeuft"); g.setze_regel("verschleiss", "aus"); ok("Allein gibt es kein Aus (0.2.2, schaden_soll.md)", g.regel("verschleiss") == "locker" and g.regel("pannen") == true); g.setze_regel("verschleiss", "normal")
	g.setze_runde({polizei = "aus", verschleiss = "quatsch", traffic = 1.0, assist_max = .6, wetter = "regen", boese = 5})
	ok("Gast: Werte des Gastgebers", g.regel("polizei") == "aus" and g.regel("verschleiss") == "normal" and g.regel("traffic") == 1.0 and is_equal_approx(g.regel("assist"), .6) and g.regel("wetter") == "regen" and not g.runden_regeln.has("boese")); ok("Gast darf nichts umstellen", not g.setze_regel("polizei", "hart") and g.regel("polizei") == "aus")
	b.ui.start_game(); var s: Control = b.ui.oeffne("einstellungen", {reiter = 3}); await b.bilder(4); var zu: Array = s._liste.get_children().filter(func(z: Node) -> bool: return z.has_meta("regel")); ok("Zeilen gesperrt mit Grund", zu.size() == 5 and zu.all(func(z: Node) -> bool: return z.gesperrt == "Das legt der Gastgeber fest."))
	var vor: String = g.settings.polizei; zu[0].aendere(1); zu[0].pressed.emit(); ok("Gesperrte Zeile aendert nichts", g.settings.polizei == vor); var fh: Array = s._liste.get_children().filter(func(z: Node) -> bool: return z.get("titel") == "Fahrhilfe")      # seit 0.2.2 eine Zeile statt dreier Karten: was der Gastgeber nicht erlaubt, steht gar nicht erst da
	ok("Leicht fehlt, Normal gewaehlt", fh.size() == 1 and fh[0].optionen.size() == 2 and fh[0].optionen.all(func(q: Array) -> bool: return q[1] != "Leicht") and is_equal_approx(fh[0].wert, .6), str(fh[0].optionen) if fh.size() == 1 else "Zeile fehlt")
	var mo: RigidBody3D = load("res://scripts/bike/bike.gd").new(); mo.set_meta("no_rider", true); root.add_child(mo); mo.setup(g.stock_config("s51")); g.settings.assist = 1.0; mo._env(); ok("Moped liest die Hilfe des Gastgebers (bike.gd _regel)", is_equal_approx(mo.assist, .6), "%.2f" % mo.assist)
	g.setze_runde({verschleiss = "aus", assist_max = .1}); mo._env(); ok("und ob etwas kaputtgeht", is_equal_approx(mo.assist, .1) and not mo._pannen, "%.2f %s" % [mo.assist, mo._pannen]); mo.free()
	g.setze_runde({}); await b.bilder(3); zu = s._liste.get_children().filter(func(z: Node) -> bool: return z.has_meta("regel") and not z.is_queued_for_deletion()); ok("Runde verlassen: wieder die eigenen, Zeilen offen", g.regel("polizei") == "hart" and zu.size() == 5 and zu.all(func(z: Node) -> bool: return z.gesperrt == "")); b.ui.schliesse_alle()
