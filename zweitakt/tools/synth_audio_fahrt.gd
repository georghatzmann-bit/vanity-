extends "res://dev/test_physik.gd"
## Klangaufnahme mit dem ECHTEN Moped (bike.gd, engine.gd, verschleiss.gd) und dem echten Streifenwagen-Ton (police_optik.gd), ohne Bild.
## Laeuft in Echtzeit und nimmt den Master-Bus auf. Aufruf ueber tools/synth_audio.py fahrt[:name,...] oder von Hand:
##   godot --headless --path game --audio-driver Dummy --script <Pfad>/tools/synth_audio_fahrt.gd -- --out=/tmp/x.f32 --fall=serie [--ansicht=verfolger|lenker|helm] [--musik] [--ohne=FX]
class Rig extends Node3D:
	var mode := "verfolger"
class Wagen extends AnimatableBody3D:                          ## nur die Werte, die police_optik.gd liest
	var v := 0.0; var gas := .5; var bremse := 0.0; var schlupf := 0.0; var lenk := 0.0; var gier := 0.0; var aq := 0.0; var a := 0.0
	var netz: Variant = null; var nr := 0; var rad_dreh := 0.0; var rad_y := [0.0, 0.0, 0.0, 0.0]
	func mitte() -> Vector2: return Vector2(global_position.x, global_position.z)
	var y := 0.0; var blinker := 0; var sonder := false; var parken := false; var fern := false; var h := Vector2(0, -1); var p := Vector2.ZERO
class Uhr extends Node3D:                                      ## sitzt zwischen bike.gd und engine_audio.gd und misst nur die Zeit
	var ea: Node3D; var kost := 0.0; var kmax := 0.0; var n := 0; var wann := 0; var ueber := 0; var leer := 0.0; var lmax := 0.0; var lueber := 0
	func setup(i: String, c: Dictionary) -> void: ea.setup(i, c)
	func update_state(st: RefCounted, dt: float) -> void:
		var t := Time.get_ticks_usec(); ea.update_state(st, dt); var k := (Time.get_ticks_usec() - t) / 1000.0; kost += k; n += 1; if n > 60 and k > kmax: kmax = k; wann = n
		if n > 60 and k > 2.0: ueber += 1
		t = Time.get_ticks_usec(); var x := 0.0; for i in 1500: x += sqrt(float(i))                # Kontrolle: gleich lange reine Rechnung. Reisst sie auch aus, liegt es am Rechner
		k = (Time.get_ticks_usec() - t) / 1000.0; leer += k; if n > 60: lmax = maxf(lmax, k); lueber += int(k > 2.0)
## bike, Teile, Dauer, Fahrplan: [ab Sekunde, drive]. Fehlt etwas, faehrt das Moped mit Automatik.
const FAELLE := {
	serie = {teile = [], dauer = 19.0, plan = [[0, {gas = 0.0}], [2.5, {gas = 1.0}], [15.0, {gas = 0.0}], [16.5, {gas = 0.0, bremse = .7}]]},
	s50 = {bike = "s50", teile = [], dauer = 17.0, plan = [[0, {gas = 0.0}], [2.5, {gas = 1.0}], [13.5, {gas = 0.0}], [15.0, {gas = 0.0, bremse = .6}]]},
	turbo125 = {teile = ["zyl_125", "ver_28", "luf_race", "aus_reso2", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "get_5r", "rit_18", "ket_race", "bre_race", "krm_ti40", "ext_turbo2"], dauer = 19.0,
		plan = [[0, {gas = 0.0}], [2.0, {gas = .8, hinten = -.6}], [7.0, {gas = 0.0}], [8.0, {gas = 1.0, hinten = -.6}], [12.5, {gas = 0.0}], [13.3, {gas = 1.0, hinten = -.6}], [16.0, {gas = 0.0, bremse = .5}]]},
	duese = {teile = ["zyl_70", "ver_21", "luf_sport", "aus_reso", "zue_vape", "kol_einring", "kup_4", "kw_fein", "rit_16", "ket_race", "bre_race", "ext_duese"], dauer = 18.0, plan = [[0, {gas = 0.0}], [2.0, {gas = 1.0}], [6.0, {gas = 1.0, nitro = true, hinten = -.6}], [11.0, {gas = .6}], [14.5, {gas = 0.0, bremse = .6}]]},
	kupplung = {teile = ["zyl_90", "ver_21m", "luf_race", "aus_reso2", "zue_vape", "kol_einring", "kup_5", "kw_verst", "get_5", "rit_17", "bre_scheibe", "rei_sport", "mem_gfk"], dauer = 13.0,
		plan = [[0, {gas = 0.0}], [1.5, {gas = 1.0, kupplung = 1.0}], [2.3, {gas = 1.0, hinten = 1.0}], [4.6, {gas = 0.0}], [6.5, {gas = 1.0, kupplung = 1.0}], [7.2, {gas = 1.0, hinten = 1.0}], [10.5, {gas = 0.0, bremse = .3}]]},
	krank = {teile = ["zyl_70", "ver_21", "aus_sport"], dauer = 20.0, heiss = .95, defekte = [["kolben_klemmer", 1], ["auspuff_halter", 2], ["kruemmer_lose", 1]], plan = [[0, {gas = 0.0}], [3.0, {gas = 1.0}], [11.0, {gas = .35}], [13.0, {gas = 1.0, lenk = .5}], [16.0, {gas = 0.0, bremse = .4}]]},
	kette = {teile = [], dauer = 16.0, defekte = [["kette_lang", 2], ["bremsbelag", 2], ["felge_krumm", 2]], plan = [[0, {gas = 0.0}], [1.5, {gas = 1.0}], [8.0, {gas = .3}], [10.0, {gas = 0.0, bremse = .4}], [12.5, {gas = .8}], [14.0, {gas = 0.0, bremse = .6}]]},
	jagd = {teile = ["zyl_70", "ver_21", "luf_sport", "aus_reso", "zue_vape", "kup_4", "rit_16"], dauer = 20.0, tempo = 58.0, wagen = 118.0, abstand = 120.0, plan = [[0, {gas = .55}]]},
	flammen = {teile = ["zyl_125", "ver_28", "luf_race", "aus_flammen", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "get_5r", "rit_18", "ket_race", "bre_race", "ext_nitro2"], dauer = 18.0, plan = [[0, {gas = 0.0}], [2.0, {gas = 1.0, hinten = -.8}], [7.0, {gas = 1.0, nitro = true, hinten = -.8}], [10.0, {gas = 0.0}], [11.5, {gas = 1.0, hinten = -.8}], [14.5, {gas = 0.0, bremse = .5}]]},
	gesund70 = {teile = ["zyl_70", "ver_21", "aus_sport"], dauer = 12.0, plan = [[0, {gas = 0.0}], [1.5, {gas = 1.0}], [11.0, {gas = 0.0}]]},
	lose70 = {teile = ["zyl_70", "ver_21", "aus_sport"], dauer = 12.0, defekte = [["auspuff_halter", 2], ["kruemmer_lose", 2]], plan = [[0, {gas = 0.0}], [1.5, {gas = 1.0}], [11.0, {gas = 0.0}]]},
	klopfen70 = {teile = ["zyl_70", "ver_21", "aus_sport"], dauer = 12.0, heiss = .95, defekte = [["kolben_klemmer", 1]], plan = [[0, {gas = 0.0}], [1.5, {gas = 1.0}], [11.0, {gas = 0.0}]]},
	gasse = {teile = [], dauer = 14.0, gasse = true, plan = [[0, {gas = 0.0}], [1.5, {gas = 1.0}], [10.0, {gas = 0.0, bremse = .5}]]},
	schieben = {teile = [], dauer = 9.0, aus = true, plan = [[0, {gas = 0.0}], [1.0, {gas = 1.0}], [7.0, {gas = 0.0}]]},
	# Hoerproben (0.2.2): ankicken, Stand, anfahren, schalten, Vollgas, Gas weg. kick = mit Kickstarter statt schon laufend
	probe_s51 = {kick = true, teile = [], dauer = 18.0, plan = [[0, {gas = 0.0}], [4.0, {gas = 1.0}], [14.5, {gas = 0.0}], [16.0, {gas = 0.0, bremse = .5}]]},
	probe_getunt = {kick = true, teile = ["zyl_70", "ver_21", "luf_sport", "aus_reso", "zue_vape", "kol_einring", "kup_4", "rit_16"], dauer = 18.0, plan = [[0, {gas = 0.0}], [4.0, {gas = 1.0, hinten = -.6}], [13.0, {gas = 0.0}], [14.0, {gas = 1.0, hinten = -.6}], [15.5, {gas = 0.0, bremse = .4}]]},
	probe_start = {kick = true, teile = [], dauer = 19.0, plan = [[0, {gas = 0.0}]], motor = [[8.0, false], [11.0, true], [16.0, false]]},                                    # kalt antreten, Stand, aus, warm antreten, aus
	probe_start_beta = {bike = "beta", kick = true, teile = [], dauer = 12.0, plan = [[0, {gas = 0.0}]], motor = [[9.0, false]]},
	probe_schwalbe = {bike = "schwalbe", kick = true, teile = [], dauer = 18.0, plan = [[0, {gas = 0.0}], [4.0, {gas = 1.0}], [14.5, {gas = 0.0}], [16.0, {gas = 0.0, bremse = .5}]]},
	probe_beta_renn = {bike = "beta", kick = true, teile = ["bt_aus_renn"], dauer = 18.0, plan = [[0, {gas = 0.0}], [4.0, {gas = 1.0}], [13.0, {gas = 0.0}], [14.0, {gas = 1.0}], [15.5, {gas = 0.0, bremse = .4}]]},
	probe_eride = {bike = "eride", teile = [], dauer = 18.0, plan = [[0, {gas = 0.0}], [2.0, {gas = .5}], [6.0, {gas = 1.0}], [12.5, {gas = 0.0}], [14.5, {gas = 0.0, bremse = .4}]]},
	probe_beta = {bike = "beta", kick = true, teile = [], dauer = 16.0, plan = [[0, {gas = 0.0}], [4.0, {gas = 1.0}], [13.0, {gas = 0.0, bremse = .3}]]},
	probe_jet = {bike = "jet", kick = true, teile = ["jt_dro_offen", "jt_zyl_70", "jt_ver_21", "jt_aus_renn", "jt_kup_sport", "jt_gew_29", "jt_rie_aramid"], dauer = 16.0, plan = [[0, {gas = 0.0}], [4.0, {gas = 1.0}], [12.5, {gas = 0.0}], [13.5, {gas = 0.0, bremse = .5}]]},
	probe_jet_serie = {bike = "jet", teile = [], dauer = 14.0, plan = [[0, {gas = 0.0}], [2.0, {gas = 1.0}], [11.0, {gas = 0.0}]]},
	probe_jet_sport = {bike = "jet", kick = true, teile = ["jt_aus_street"], dauer = 14.0, plan = [[0, {gas = 0.0}], [4.0, {gas = 1.0}], [11.0, {gas = 0.0}], [12.0, {gas = 0.0, bremse = .5}]]},
	jet_frueh = {bike = "jet", kick = true, teile = ["jt_aus_renn"], dauer = 5.0, plan = [[0, {gas = 0.0}], [.7, {gas = 1.0}]]},                     # Gas, bevor der Anlasser fertig ist
	hoer_jet = {bike = "jet", kick = true, teile = ["jt_dro_offen", "jt_zyl_70", "jt_ver_21", "jt_aus_renn", "jt_kup_sport", "jt_gew_29", "jt_rie_aramid"], dauer = 20.5, plan = [[0, {gas = 0.0}], [4.4, {gas = .7}], [4.62, {gas = 0.0}], [5.3, {gas = .8}], [5.58, {gas = 0.0}], [6.3, {gas = 1.0}], [6.66, {gas = 0.0}], [8.6, {gas = 1.0}], [16.4, {gas = 0.0}], [18.0, {gas = 0.0, bremse = .45}]]},
	probe_ninja = {bike = "ninja", kick = true, teile = ["ni_aus_ohne"], dauer = 17.0, plan = [[0, {gas = 0.0}], [4.0, {gas = 1.0}], [13.0, {gas = 0.0}], [14.5, {gas = 0.0, bremse = .5}]]},
	umbau = {teile = [], dauer = 14.0, plan = [[0, {gas = 0.0}], [1.5, {gas = .7}], [11.5, {gas = 0.0}]], umbau = [[4.0, ["zyl_70", "aus_reso"]], [8.0, ["zyl_125", "aus_titan"]]]},
}
var _an := {}
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var F: Dictionary = FAELLE[args.get("fall", "serie")]; var dauer := float(args.get("dur", F.dauer)); Engine.max_fps = 60; Engine.max_physics_steps_per_frame = 16
	game = root.get_node("Game"); game.state = game.new_state(); game.in_menu = false; game.settings.pannen = true
	Eingabe.setup(); _terrain(); await physics_frame
	var sfx: Node = load("res://scripts/audio/sfx.gd").new(); root.add_child(sfx); var raum: Node = load("res://scripts/audio/raum.gd").new(); root.add_child(raum)
	if args.has("musik"): root.add_child(load("res://scripts/audio/music.gd").new())
	var rig := Rig.new(); rig.mode = args.get("ansicht", "verfolger"); root.add_child(rig); var cam := Camera3D.new(); rig.add_child(cam); cam.make_current(); game.camera = cam
	b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b
	var ea: Node3D = load("res://scripts/audio/engine_audio.gd").new(); b.add_child(ea); var uhr := Uhr.new(); uhr.ea = ea; b.add_child(uhr); b.audio = uhr; ea.set_meta("sofort", not F.has("kick")); var pops := [0]; ea.backfire.connect(func(_s: float) -> void: pops[0] += 1)
	var c: Dictionary = game.stock_config(F.get("bike", "s51")); for id: String in F.teile: c.parts[game.part(id).slot] = id
	game.settings.assist = .6; game.settings.auto_shift = true; game.settings.kupplung_echt = false; game.state.bikes[c.bike] = c; game.state.bike = c.bike; var u0 := Time.get_ticks_usec(); b.setup(c); print("setup %.1f ms, Satz %s" % [(Time.get_ticks_usec() - u0) / 1000.0, ea._will]); b.assist = .6; b.motor.auto = true
	await place(0, 3800); var warten := 0
	while ea.strom == null and not (ea.bereit(ea._will[0]) and ea.bereit(ea._will[1])) and warten < 600: warten += 1; await process_frame
	print("Satz bereit nach %d Bildern, laeuft: %s" % [warten, ea._ready_ok])
	if F.has("defekte"):
		b.verschleiss.immer = true; for i in 30: await physics_frame
		for d: Array in F.defekte: print("Defekt ", d[0], " gesetzt: ", b.verschleiss.bestrafe(d[0], d[1]))
	if F.has("tempo"): launch(float(F.tempo) / 3.6)
	var w: Wagen = null
	if F.has("wagen"):
		w = Wagen.new(); w.sync_to_physics = false; root.add_child(w); w.position = b.position + Vector3(3.2, 0, float(F.abstand)); w.sonder = true; w.set_meta("ton", true); w.set_meta("sieht", true)
		var o: Node3D = load("res://scripts/life/police_optik.gd").new(); w.add_child(o); o.setup(w); w.set_meta("optik", o)
	if F.has("gasse"):                                                                  # Haeuserzeilen links und rechts, ab 60 m ein Tunnel
		for x: float in [-5.0, 5.0]: _box(Vector3(1, 9, 160), Vector3(x, 4.5, 3710), Vector3.ZERO, "concrete")
		_box(Vector3(11, 1, 90), Vector3(0, 6.0, 3695), Vector3.ZERO, "concrete")
	if args.has("motorstumm"): var sb := AudioServer.bus_count; AudioServer.add_bus(sb); AudioServer.set_bus_name(sb, "Stumm"); AudioServer.set_bus_mute(sb, true); ea._ex.bus = &"Stumm"; ea._mo.bus = &"Stumm"      # nur Turbo, Reifen, Extras
	if F.has("aus"): b.st.engine_on = false; b.motor.running = false
	for n in str(args.get("ohne", "")).split(",", false): AudioServer.set_bus_mute(AudioServer.get_bus_index(n), true)
	if args.has("musik"): for i in 240: await process_frame
	var cap := AudioEffectCapture.new(); cap.buffer_length = 4.0; AudioServer.add_bus_effect(0, cap); await process_frame; cap.clear_buffer()
	var t := 0.0; var last := Time.get_ticks_usec(); var out := PackedByteArray(); var log_ := []; var frames := 0; var nr := 0; var bild := 0.0; var bild_t := 0.0; var ereignis := []; var kk := 0.0; var war := {}; var hall := [0.0, 0.0]; var bw := AudioServer.get_bus_index("Welt")
	while t < dauer:
		await process_frame
		var now := Time.get_ticks_usec(); var dt := (now - last) / 1e6; last = now; t += dt; frames += 1; if frames > 5 and dt * 1000.0 > bild: bild = dt * 1000.0; bild_t = t
		for p: Array in F.plan: if t >= float(p[0]): b.drive = p[1]
		if F.has("motor"): for p: Array in F.motor: if t >= float(p[0]): b.motor.running = p[1]
		if F.has("umbau") and nr < F.umbau.size() and t >= float(F.umbau[nr][0]):
			for id: String in F.umbau[nr][1]: c.parts[game.part(id).slot] = id
			nr += 1; var u := Time.get_ticks_usec(); ea.setup(c.bike, c); ereignis.append("%.1f s: Umbau auf %s, setup %.2f ms" % [t, ea._will[0], (Time.get_ticks_usec() - u) / 1000.0])
		if w: w.v = float(F.wagen) / 3.6 if t < 14.0 else maxf(0.0, w.v - 9.0 * dt); w.position.z -= w.v * dt; w.p = Vector2(w.position.x, w.position.z); w.rad_dreh += w.v * dt / .32; w.set_meta("kelle", t > 13.0); if t > 17.0: w.set_meta("ton", false)
		if F.has("heiss"): b.hitze = float(F.heiss)                                           # sonst kuehlt er ab und die Vorwarnung verschwindet (so gewollt)
		if b.st.clutch_kick > kk + .08: ereignis.append("%.2f s: Kupplungsschlag %.2f" % [t, b.st.clutch_kick])
		kk = b.st.clutch_kick
		for z: Array in [["Wheelie", b.st.wheelie], ["Klemmer", b.klemmer > 0.0], ["Sturz", b.st.crashed], ["Nitro/Extra", b.st.nitro > .1]]:
			if z[1] and not war.get(z[0], false): ereignis.append("%.2f s: %s" % [t, z[0]])
			war[z[0]] = z[1]
		var hin: Vector3 = -b.global_basis.z; hin.y = 0.0; hin = hin.normalized() if hin.length() > .1 else Vector3.FORWARD
		if rig.mode in ["helm", "lenker"]: cam.global_position = b.global_position + Vector3(0, 1.45, 0) + hin * .05
		else: cam.global_position = b.global_position + Vector3(0, 1.7, 0) - hin * 4.2
		cam.look_at(b.global_position + Vector3(0, .8, 0) + hin * 4.0)
		if args.has("sonde") and frames % 60 == 0:                                        # was klingt gerade? Zusatzschleifen, Reifen- und Defektklaenge mit Pegel
			var z: Array = []; for k: String in ea._zu: if ea._zu[k].p.playing: z.append("%s %.0f dB" % [k, ea._zu[k].p.volume_db])
			for k: String in ea.roll._p: if ea.roll._p[k].playing: z.append("%s %.0f dB" % [k, ea.roll._p[k].volume_db])
			print("  %5.1f s  Motor %.0f dB  Last %.2f  %s  Defekte %s  Liste %s" % [t, ea._ex.volume_db, b.st.load, ", ".join(z), ea.krank._soll if ea.krank else {}, b.verschleiss.defekte().map(func(d: Dictionary) -> String: return d.id + ":" + str(d.stufe))])
		if args.has("alle"):                                                              # wer spielt neu los? (Suche nach fremden Toenen)
			var jetzt := {}
			for q: Node in root.find_children("*", "AudioStreamPlayer", true, false) + root.find_children("*", "AudioStreamPlayer3D", true, false):
				if q.playing: jetzt[str(q.get_path()) + " " + str(q.bus) + " " + (q.stream.resource_path.get_file() if q.stream else "")] = true
			for k: String in jetzt: if not _an.has(k): print("  AN %.2f s  %s" % [t, k])
			_an = jetzt
		if args.has("lader") and frames % 15 == 0: var tp: AudioStreamPlayer3D = ea._tur; print("  LADER %.2f %.3f %.0f %.1f" % [t, ea._lad, 5400.0 * tp.pitch_scale if tp and tp.playing else 0.0, tp.volume_db if tp else -99.0])
		log_.append([t, b.st.rpm, ea.rpm, b.st.gear, b.st.load, b.st.speed])
		if AudioServer.is_bus_effect_enabled(bw, 0): hall[0] = maxf(hall[0], db_to_linear((AudioServer.get_bus_effect(bw, 0) as AudioEffectDelay).tap1_level_db))
		if AudioServer.is_bus_effect_enabled(bw, 1): hall[1] = maxf(hall[1], (AudioServer.get_bus_effect(bw, 1) as AudioEffectReverb).wet)
		var av := cap.get_frames_available(); if av > 0: out.append_array(cap.get_buffer(av).to_byte_array())
	var f := FileAccess.open(str(args.get("out", "/tmp/audio.f32")), FileAccess.WRITE); f.store_buffer(out); f.close()
	f = FileAccess.open(str(args.get("out", "/tmp/audio.f32")) + ".json", FileAccess.WRITE); f.store_string(JSON.stringify({rate = AudioServer.get_mix_rate(), log = log_, ereignis = ereignis})); f.close()
	for e: String in ereignis.slice(0, 14): print("  ", e)
	print("Echo hoechstens %.2f, Hall hoechstens %.2f, Tunnel zuletzt %.2f" % [hall[0], hall[1], float(raum.tunnel)])
	print("%d Bilder, laengstes %.1f ms bei %.1f s, Ton je Bild %.3f ms (max %.2f im %d. Aufruf, ueber 2 ms: %d; Kontrolle Mittel %.3f max %.2f, ueber 2 ms: %d), Knaller %d, Aufnahme %.1f s, verworfen %d" % [frames, bild, bild_t, uhr.kost / maxi(uhr.n, 1), uhr.kmax, uhr.wann, uhr.ueber, uhr.leer / maxi(uhr.n, 1), uhr.lmax, uhr.lueber, pops[0], out.size() / 8.0 / AudioServer.get_mix_rate(), cap.get_discarded_frames()]); quit()
