extends SceneTree
## Tonwaechter (scripts/audio/waechter.gd) pruefen: godot --headless --path game --script res://dev/test_waechter.gd
var fehler := 0; var gut := 0; var fertig := 0
func _initialize() -> void: _run.call_deferred()
func ok(was: String, stimmt: bool, wert := "") -> void:
	if stimmt: gut += 1
	else: fehler += 1
	print(("  ok      " if stimmt else "  FEHLER  ") + was + ("" if wert == "" else "   " + wert))
func takte(n: int) -> void: for i in n: await physics_frame
func pegel(bus: String, s: float) -> float:
	var i := AudioServer.get_bus_index(bus); var m := -99.0; var t := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t: await process_frame; m = maxf(m, AudioServer.get_bus_peak_volume_left_db(i, 0))
	return m
func _run() -> void:
	Engine.max_fps = 144; var Sfx: GDScript = load("res://scripts/audio/sfx.gd"); var W: GDScript = load("res://scripts/audio/waechter.gd"); var g: Node = root.get_node("Game"); g.fluechtig = true; g.settings = g.default_settings()
	var sfx: Node = Sfx.new(); root.add_child(sfx); var c := Camera3D.new(); root.add_child(c); c.make_current(); var welt := Node3D.new(); root.add_child(welt); await takte(10)
	print("== Viele Orte"); var l: Array[AudioStreamPlayer3D] = []
	for i in 60: var p: AudioStreamPlayer3D = Sfx.loop("auto_diesel", welt); p.position = Vector3(3.0 + i * 4.0, 0, 0); l.append(p)
	await takte(60); var an := l.filter(func(p: AudioStreamPlayer3D) -> bool: return p.max_distance > 1.0); ok("hoechstens 24 klingen", an.size() == W.GRENZE, str(an.size())); ok("die naechsten", an.all(func(p: AudioStreamPlayer3D) -> bool: return p.position.x < 100.0)); ok("alle gelten als laufend", l.all(func(p: AudioStreamPlayer3D) -> bool: return p.playing))
	c.position.x = 243.0; await takte(80); an = l.filter(func(p: AudioStreamPlayer3D) -> bool: return p.max_distance > 1.0); ok("Ohr woanders: jetzt klingen die anderen", an.size() == W.GRENZE and an.all(func(p: AudioStreamPlayer3D) -> bool: return p.position.x > 140.0)); ok("Reichweite wieder echt", an.all(func(p: AudioStreamPlayer3D) -> bool: return is_equal_approx(p.max_distance, 240.0)), str(an[0].max_distance if an else 0))
	for p in l: p.queue_free()
	await takte(10); ok("Liste leer nach dem Loeschen", W._l.size() == sfx._p3.size(), "%d" % W._l.size())
	print("== Takt"); c.position = Vector3.ZERO; var q: AudioStreamPlayer3D = Sfx.loop("auto_diesel", welt); q.position.x = 5.0; await takte(30); var n := 0
	var wa: Node = sfx.find_children("Tonwaechter", "", false, false)[0] if sfx.find_children("Tonwaechter", "", false, false) else sfx.get_child(0)
	for i in 60: await physics_frame; if q.is_physics_processing_internal() and wa._k == 0: n += 1          # vor dem Takt an, und der Waechter schaltet in diesem Takt (1) nicht aus
	ok("20 von 60 Takten", n >= 19 and n <= 21, str(n)); q.set_meta("schnell", true); await takte(30); n = 0
	for i in 60: await physics_frame; if q.is_physics_processing_internal(): n += 1
	ok("eigener Motor jeder Takt", n >= 58, str(n)); q.stop(); await takte(3); q.play(); await takte(3); ok("Stop und Start gehen", q.playing); q.queue_free()
	print("== Schranke gegen den Tonabsturz"); paused = true; var s0: int = wa._soll; for i in 30: await process_frame
	ok("jedes Bild, auch in der Pause", wa._soll - s0 >= 29, str(wa._soll - s0)); ok("Hilfsfaden kommt nach", wa._soll - wa._ist <= 1); paused = false; ok("laeuft als Letzter im Bild", wa.process_priority == 1 << 30 and wa.process_mode == Node.PROCESS_MODE_ALWAYS)
	sfx.remove_child(wa); ok("beendet sich sauber", wa._faden == null); sfx.add_child(wa); s0 = wa._soll; for i in 10: await process_frame
	ok("startet wieder", wa._soll - s0 >= 9 and wa._soll - wa._ist <= 1); await takte(10)
	print("== Einzelklaenge"); var z := AudioStreamPlayer3D.new(); z.stream = Sfx.stream("glas"); welt.add_child(z); z.finished.connect(func() -> void: fertig += 1); z.play(); await takte(int(z.stream.get_length() * 60.0) + 30); ok("Ende wird gemeldet, danach frei", fertig == 1 and not z.playing, str(fertig))
	print("== Pegel"); g.settings.vol_fx = 1.0; sfx.apply_volumes(true); var t: AudioStreamPlayer3D = Sfx.loop("rollen_asphalt", welt); t.bus = "FX"; t.position.x = 6.0; await takte(20); var a := await pegel("FX", 1.0); W.neu(t); t.position.x = 60.0; await takte(20); var b := await pegel("FX", 1.0); ok("weiter weg leiser", b < a - 12.0 and b > a - 40.0, "%.1f -> %.1f dB" % [a, b])
	t.position.x = 239.5; await takte(60); var e := await pegel("FX", .5); ok("ausser Hoerweite: still, laeuft weiter", e < -70.0 and t.playing and t.max_distance == W.STUMM, "%.1f dB" % e); t.position.x = 6.0; await takte(30); var f := await pegel("FX", 1.0); ok("wieder da, gleich laut", absf(f - a) < 2.5, "%.1f dB" % f); t.stop(); await takte(3); ok("gestoppt: Reichweite zurueck", t.max_distance > 1.0)
	print("== Ohne Ort"); var u := AudioStreamPlayer.new(); u.stream = Sfx.stream("fahrtwind"); root.add_child(u); u.volume_db = -30.0; u.play(); await process_frame; var alt := u.volume_db; var m := 0; var ende := Time.get_ticks_msec() + 1000; var k := 0
	while Time.get_ticks_msec() < ende: k += 1; Sfx.pegel(u, -20.0 + 10.0 * sin(k * .1)); if u.volume_db != alt: m += 1; alt = u.volume_db
	ok("hoechstens 20 Aenderungen je Sekunde", m <= 20 and m >= 10, "%d aus %d Wuenschen" % [m, k]); Sfx.pegel(u, -10.0); await create_timer(.1).timeout; Sfx.pegel(u, -10.0); alt = u.volume_db; await create_timer(.1).timeout; Sfx.pegel(u, -10.1); ok("kleine Aenderung aendert nichts", u.volume_db == alt)
	print("\nWAECHTER: %d gut, %d Fehler" % [gut, fehler]); quit(1 if fehler else 0)
