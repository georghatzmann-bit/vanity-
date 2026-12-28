extends "res://dev/test_klang_ninja.gd"
## Klangtest der Yamaha R125 ohne Bild: eigener Satz (tools/synth_audio_r125.py), Serie leise, mit jedem Auspuff passend lauter, nie so laut wie die Ninja, drueckt die Welt nicht weg.
##   godot --headless --path game --audio-driver Dummy --script res://dev/test_klang_r125.gd [-- --fall=echt|zug|fahrt|probe --teile=yr_aus_race --out=/tmp/x.f32]
func laden(teile: Dictionary) -> bool:
	var cfg: Dictionary = game.stock_config("r125"); cfg.parts.merge(teile, true); var ea: GDScript = load("res://scripts/audio/engine_audio.gd"); ea.vorladen(cfg); var topf: bool = ea._topf(cfg); var w := 0
	while w < 1200 and not Ninja.bereit(topf, "r125"): w += 1; await process_frame
	return topf
## 40-mal aus voller Fahrt vom Gas: Zahl der Flammen
func flammen(wer: String, l: float, k: float) -> int:
	var n := Ninja.new(); root.add_child(n); n.setup(false, wer, l, k); n._bauen_spieler(&"Motor"); var st := BState.new(); st.engine_on = true; st.gear = 3; st.speed = 18.0; n._on = true; var z := [0]; n.backfire.connect(func(_x: float) -> void: z[0] += 1)
	for lauf in 40:
		for i in 60: st.rpm = 10500.0; st.load = 1.0; st.throttle = 1.0; n.rpm = st.rpm; n._t += 1.0 / 60.0; n._schuesse(st, 1.0 / 60.0)
		for i in 150: st.rpm = 10500.0 - i * 45.0; st.load = 0.0; st.throttle = 0.0; n.rpm = st.rpm; n._t += 1.0 / 60.0; n._schuesse(st, 1.0 / 60.0)
	n.aus(); n.queue_free(); return z[0]
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); game.in_menu = false; cam = Camera3D.new(); root.add_child(cam); cam.make_current(); cap = AudioEffectCapture.new(); cap.buffer_length = 4.0; AudioServer.add_bus_effect(0, cap)
	var sfx: Node = load("res://scripts/audio/sfx.gd").new(); root.add_child(sfx)
	for i in 3: await process_frame
	sfx.apply_volumes(true); var dauer := float(a.get("dur", 20.0))
	if a.has("flammen"): print(flammen("ninja", 5.0, .8), " ", flammen("r125", 3.6, .6), " ", flammen("r125", 1.7, .22)); quit(); return
	if a.has("fall"):
		var teile := {}; for p in str(a.get("teile", "")).split(",", false): teile[game.part(p).slot] = p
		await laden(teile); var r := await fahren("r125", str(a.fall), dauer, 10800.0, 1500.0, teile); print("r125 %s: Spitze %.1f dBFS, %.1f LUFS, lauteste 3 s %.1f, Schuesse %d, verworfen %d" % [a.fall, r.spitze, r.lufs, r.kurz, r.schuss, r.weg])
		if a.has("out"): var f := FileAccess.open(str(a.out), FileAccess.WRITE); f.store_buffer(r.roh); f.close()
		quit(); return
	var druck := [0.0]; var ub := AudioServer.get_bus_index("Umgebung"); var hoeren := func(_t: float) -> void:
		for i in AudioServer.get_bus_effect_count(ub): var e := AudioServer.get_bus_effect(ub, i); if e.resource_name == "NinjaDruck" and AudioServer.is_bus_effect_enabled(ub, i): druck[0] = minf(druck[0], e.volume_db)
	var alt := -99.0; var L := {}
	for id: String in ["", "yr_aus_furore", "yr_aus_evo_c", "yr_aus_race", "yr_aus_ohne"]:
		var teile := {} if id == "" else {auspuff = id}; var topf := await laden(teile); druck[0] = 0.0; var r := await fahren("r125", "fahrt", dauer, 10800.0, 1500.0, teile, hoeren); L[id] = r
		print("%-14s %s Spitze %.1f dBFS, %.1f LUFS, lauteste 3 s %.1f, Flammen %d, Umgebung %.1f dB, %.3f ms je Bild" % [id if id != "" else "Serie", "Topf " if topf else "Sport", r.spitze, r.lufs, r.kurz, r.schuss, druck[0], r.kost])
		ok(topf == (id == ""), "Satz passt zum Auspuff"); ok(r.spitze <= -.95, "Spitze hoechstens -1 dBFS"); ok(r.lufs > alt - .4, "lauter als der Auspuff davor (%.1f gegen %.1f)" % [r.lufs, alt]); alt = r.lufs
		if id == "": ok(r.schuss == 0, "Serie: keine Flamme"); ok(druck[0] > -.5, "Serie drueckt nichts weg")
	ok(L["yr_aus_ohne"].lufs > L[""].lufs + 3.0, "ohne Topf deutlich lauter als Serie"); ok(druck[0] > -6.0, "auch ohne Topf bleibt die Umgebung da (%.1f dB)" % druck[0])
	var nj := await fahren("ninja", "fahrt", dauer, 11000.0, 1500.0); print("Ninja: %.1f LUFS, lauteste 3 s %.1f, Flammen %d" % [nj.lufs, nj.kurz, nj.schuss]); ok(nj.lufs > L["yr_aus_ohne"].lufs + 1.0, "die Ninja bleibt die lauteste")
	var z1 := flammen("ninja", 5.0, .8); var z2 := flammen("r125", 3.6, .6); var z3 := flammen("r125", 1.7, .22); print("Flammen in 40 Schubphasen: Ninja %d, R125 ohne Topf %d, R125 Sporttopf %d" % [z1, z2, z3]); ok(z1 > z2 and z2 > z3, "je offener, desto mehr Flammen, die Ninja am meisten")
	for n: String in ["offen", "topf", "motor", "hall"]:
		var s: Array = Ninja._satz.get("r125_" + n, []); var d: Array = Ninja.DATEI["ninja_" + n]; ok(s.size() == int(d[0]) * Ninja.N + int(d[2]), "r125_%s: %d Schleifen" % [n, s.size()])
		var gleich := 0; for i in s.size(): if (s[i] as AudioStreamWAV).data == (Ninja._satz.get("ninja_" + n, s)[i] as AudioStreamWAV).data: gleich += 1
		if Ninja._satz.has("ninja_" + n): ok(gleich == 0, "r125_%s ist nicht der Klang der Ninja" % n)
	for k: String in ["r125_anlasser", "r125_ab"]: ok((Ninja._schlag.get(k, []) as Array).size() == 1, "Einzelklang " + k)
	print("Ergebnis: %d Fehler" % fehler); quit(mini(fehler, 1))
