extends SceneTree
## Klangtest ohne Bild: faehrt den echten Motor (engine.gd) mit engine_audio.gd durch die Gaenge und nimmt den Master-Bus auf.
## godot --headless --path game --script <Pfad>/tools/synth_audio_test.gd -- --out=/tmp/x.wav [--teile=zyl_70,aus_reso,zue_vape,...] [--bike=s51] [--dur=20] [--mode=fahrt|leerlauf|vorbei|sfx] [--musik] [--umgebung] [--ort=x,z] [--stunde=16] [--wetter=regen] [--ohne=FX,Motor]
const BState := preload("res://scripts/bike/bike_state.gd")
class Fake extends Node3D:
	var remote := false
	var st: RefCounted
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var game := root.get_node("Game"); var mode := str(a.get("mode", "fahrt")); game.in_menu = false
	for i in AudioServer.bus_count: print("Bus %d %s -> %s  Effekte %d" % [i, AudioServer.get_bus_name(i), AudioServer.get_bus_send(i), AudioServer.get_bus_effect_count(i)])
	var cfg: Dictionary = game.stock_config(str(a.get("bike", "s51")))
	for t in str(a.get("teile", "")).split(",", false): cfg.parts[game.part(t).slot] = t
	var sfx: Node = load("res://scripts/audio/sfx.gd").new(); root.add_child(sfx); if a.has("musik"): root.add_child(load("res://scripts/audio/music.gd").new())
	if a.has("umgebung"): root.add_child(load("res://scripts/audio/ambience.gd").new())
	var cam := Camera3D.new(); root.add_child(cam); cam.make_current(); var b := Fake.new(); root.add_child(b); var st := BState.new(); b.st = st; game.player = b
	var cap := AudioEffectCapture.new(); cap.buffer_length = 4.0; AudioServer.add_bus_effect(0, cap)
	var ea: Node3D = load("res://scripts/audio/engine_audio.gd").new(); b.add_child(ea); ea.set_meta("sofort", mode != "start"); var t0 := Time.get_ticks_usec(); ea.setup(cfg.bike, cfg); print("setup %.1f ms  Satz %s_%s" % [(Time.get_ticks_usec() - t0) / 1000.0, ea.cc, ea.kind])
	var pops := [0]; ea.backfire.connect(func(_s): pops[0] += 1)
	var mo: RefCounted = load("res://scripts/bike/engine.gd").new(); mo.setup(cfg); mo.gear = 1; var p: Dictionary = mo.p; print("n_max %.0f  Spitze %.1f PS" % [p.n_max, mo.ps_peak])
	if a.has("ort"): var o := str(a.ort).split_floats(","); b.position = Vector3(o[0], root.get_node("Geo").height(o[0], o[1]), o[1])
	var ev := root.get_node("Events"); if a.has("wetter"): ev.weather_changed.emit(str(a.wetter))
	if a.has("stunde"): ev.time_changed.emit(float(a.stunde) - .02)
	var glock := false; var wheel := 0.0; var rad := float(p.rad_h); var mass := float(p.masse) + 75.0; var jr := mass * rad * rad; var dur := float(a.get("dur", 20)); var tt := 0.0; var last := Time.get_ticks_usec(); var out := PackedByteArray(); var log_ := []; var cost := 0; var frames := 0; var x := 0.0
	for n in str(a.get("ohne", "")).split(",", false): AudioServer.set_bus_mute(AudioServer.get_bus_index(n), true)
	cap.clear_buffer()
	while tt < dur:
		await process_frame
		while Time.get_ticks_usec() - last < 16000: OS.delay_usec(500)
		var now := Time.get_ticks_usec(); var dt := (now - last) / 1e6; last = now; tt += dt; frames += 1
		var gas := 0.0
		if a.has("stunde") and not glock and tt > 1.0: glock = true; ev.time_changed.emit(float(a.stunde))
		match mode:
			"fahrt": gas = 0.0 if tt < 2.5 else (1.0 if tt < dur - 4.5 else 0.0)
			"leerlauf": gas = 0.0 if fmod(tt, 4.0) < 2.6 else (1.0 if fmod(tt, 4.0) < 3.2 else 0.0)
			"start": gas = 1.0 if tt > 4.0 and tt < 4.7 else 0.0; st.engine_on = tt < dur - 2.0; mo.running = st.engine_on
			"teillast": gas = .38
			"vorbei": gas = 1.0; wheel = 62.0
		if mode in ["leerlauf", "start"]: mo.gear = 0
		var n := maxi(1, int(dt * 2000.0)); mo.control(dt, gas, 0.0, wheel, false, false)
		for i in n: var h := dt / n; var drag := .5 * 1.2 * float(p.cda) * pow(wheel * rad, 2.0) * rad + 14.0 * rad; var tq: float = mo.step(h, wheel, -drag, jr); wheel = maxf(0.0, wheel + (tq - drag) / jr * h)
		if mode == "fahrt" and tt > dur - 3.0: wheel = maxf(0.0, wheel - dt * 25.0)
		st.speed = wheel * rad; st.velocity = Vector3(0, 0, -st.speed); st.rpm = mo.rpm(); st.gear = mo.gear; st.load = clampf(mo.load_f, 0.0, 1.0); st.throttle = gas; st.clutch = mo.clutch_pos; st.limiter = mo.limiter; st.contact_f = true; st.contact_r = true
		st.nitro = 1.0 if a.has("nitro") and tt > dur * .4 and tt < dur * .6 else 0.0; st.horn = a.has("hupe") and fmod(tt, 3.0) < .7
		if mode == "vorbei": x += st.speed * dt; b.position = Vector3(0, 0, 90.0 - x); b.remote = true; cam.position = Vector3(5, 1.6, 0); cam.look_at(Vector3(0, .5, .01))
		else: cam.position = b.position + Vector3(0, 1.7, 4.2); cam.look_at(b.position + Vector3(0, .8, 0))
		var c0 := Time.get_ticks_usec(); ea.update_state(st, dt); cost += Time.get_ticks_usec() - c0; log_.append([tt, st.rpm, ea.rpm, st.gear, st.load, st.speed])
		if mode == "sfx" and frames % 60 == 0: sfx.play(str(a.get("klang", "aufprall_schwer")), b.position)
		var av := cap.get_frames_available()
		if av > 0: out.append_array(cap.get_buffer(av).to_byte_array())
	var f := FileAccess.open(str(a.get("out", "/tmp/audio.f32")), FileAccess.WRITE); f.store_buffer(out); f.close()
	f = FileAccess.open(str(a.get("out", "/tmp/audio.f32")) + ".json", FileAccess.WRITE); f.store_string(JSON.stringify({rate = AudioServer.get_mix_rate(), log = log_})); f.close()
	print("%d Bilder, update_state %.3f ms im Mittel, Knaller %d, Aufnahme %.1f s, verworfen %d" % [frames, cost / 1000.0 / frames, pops[0], out.size() / 8.0 / AudioServer.get_mix_rate(), cap.get_discarded_frames()]); quit()
