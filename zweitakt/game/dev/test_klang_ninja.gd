extends SceneTree
## Klangtest der Ninja 125 ohne Bild. Ohne Angaben: Pruefung (Dateien, Naht, Lautstaerke gegen die Beta, Wegdruecken, Aufraeumen).
##   godot --headless --path game --audio-driver Dummy --script res://dev/test_klang_ninja.gd -- [--fall=probe|echt|fahrt|stufe|zug] [--bike=ninja|beta|...] [--n=7000] [--last=1] [--gang=3] [--abstand=100] [--motor=.5] [--fremd] [--kurve=datei.json] [--vorbei=22] [--haeuser=7] [--out=/tmp/x.f32]
## Auf einem vollen Rechner ruckelt die Tonhoehe. Gleichmaessig: xvfb-run godot --rendering-driver opengl3 --resolution 64x64 --write-movie x.png --fixed-fps 60 ... -- --film ...
## Laeuft auch, solange die Ninja noch nicht im Katalog steht (dann haengt ninja_audio.gd direkt am Pruefmoped).
const BState := preload("res://scripts/bike/bike_state.gd")
const Ninja := preload("res://scripts/audio/ninja_audio.gd")
const T := preload("res://scripts/audio/ninja_table.gd")
class Fake extends Node3D:
	var remote := false
	var st: RefCounted
## [s, Drehzahl, Last, Gas, Gang, 1 = von der vorigen Zeile hierher ziehen (0 = Sprung), m/s]
const ECHT := [[0, 1500, .03, 0, 0, 1, 0], [2.6, 1500, 1, 1, 0, 1, 0], [2.95, 5400, 0, 0, 0, 1, 0], [3.9, 1550, .03, 0, 0, 1, 0], [4.3, 1500, 1, 1, 0, 1, 0], [4.8, 8600, 0, 0, 0, 1, 0], [6.1, 1550, .03, 0, 0, 1, 0], [6.6, 1500, .6, .5, 1, 1, 0], [6.9, 4200, .7, .7, 1, 1, .5], [7.6, 4800, 1, 1, 1, 1, 3], [8.8, 10900, 0, 0, 1, 1, 9],
	[8.92, 7400, 1, 1, 2, 0, 9], [10.6, 10900, 0, 0, 2, 1, 14], [10.72, 8400, 1, 1, 3, 0, 14], [12.9, 10900, 0, 0, 3, 1, 18], [13.02, 9100, 1, 1, 4, 0, 18], [15.2, 10600, 0, 0, 4, 1, 22], [18.6, 4300, 0, 0, 4, 1, 8], [19.4, 1600, .03, 0, 0, 1, 0], [21.5, 1500, .03, 0, 0, 1, 0]]
var a := {}; var _kurve: Array = []; var fehler := 0; var game: Node; var cam: Camera3D; var cap: AudioEffectCapture
func _initialize() -> void: _run.call_deferred()
func ok(gut: bool, was: String) -> void: print(("ok      " if gut else "FEHLER  ") + was); if not gut: fehler += 1

## Zustand zur Zeit t: [Drehzahl, Last, Gas, Gang, Begrenzer, Motor an, m/s]. oben = Hoechstdrehzahl, leer = Leerlauf
func plan(fall: String, t: float, oben: float, leer: float) -> Array:
	if not _kurve.is_empty():                                                                    # eigene Kurve aus einer Datei: [[s, Drehzahl, Last, Gas, Gang, m/s, Begrenzer], ...], die letzten beiden duerfen fehlen
		var i := 0; while i < _kurve.size() - 2 and t >= float(_kurve[i + 1][0]): i += 1
		var p: Array = _kurve[i]; var n: Array = _kurve[i + 1]; return [lerpf(p[1], n[1], clampf((t - float(p[0])) / maxf(.001, float(n[0]) - float(p[0])), 0.0, 1.0)), p[2], p[3], int(p[4]), p.size() > 6 and p[6] > 0, true, float(p[5]) if p.size() > 5 else 14.0]
	match fall:
		"echt":                                                                                  # Hoerprobe 21 s: Leerlauf, Gasstoesse, anfahren, vier Gaenge, Gas weg mit Schuessen, auskuppeln
			var w: Array = ECHT[0]; for i in ECHT.size() - 1: if t >= float(ECHT[i][0]): w = ECHT[i]; var n: Array = ECHT[i + 1]; w = [w[0], lerpf(w[1], n[1] if n[5] == 1 else w[1], pow(clampf((t - float(w[0])) / (float(n[0]) - float(w[0])), 0.0, 1.0), .85)), w[2], w[3], w[4], w[5], w[6]]
			return [w[1], w[2], w[3], int(w[4]), false, true, w[6]]
		"zug": return [lerpf(leer, oben, clampf(t / 8.0, 0.0, 1.0)) if t < 8.0 else lerpf(oben, leer, clampf((t - 8.0) / 6.0, 0.0, 1.0)), 1.0 if t < 8.0 else 0.0, 1.0 if t < 8.0 else 0.0, 4, false, true, 14.0]      # langsam hoch unter Last, dann ohne Gas hinunter: hier hoert man Stufen und Uebergaenge
		"stufe": return [float(a.get("n", 7000)), float(a.get("last", 1)), float(a.get("last", 1)), int(a.get("gang", 3)), false, true, 14.0]
		"fahrt":                                                                                 # 3 s Leerlauf, 4 Gaenge voll, 4 s rollen, 3 s Schub
			if t < 3.0: return [leer, .03, 0.0, 0, false, true, 0.0]
			if t < 13.0: var q := fmod(t - 3.0, 2.5) / 2.5; return [lerpf(oben * .58, oben * .97, pow(q, .8)), 1.0, 1.0, 1 + int((t - 3.0) / 2.5), false, true, 4.0 + (t - 3.0) * 1.6]
			if t < 17.0: return [oben * .55, .35, .35, 4, false, true, 15.0]
			return [lerpf(oben * .9, oben * .4, (t - 17.0) / 3.0), 0.0, 0.0, 3, false, true, 14.0 - (t - 17.0) * 3.0]
	if t < .35 or t > 14.35: return [0.0 if t < .35 else leer, 0.0, 0.0, 0, false, false, 0.0]                                # Hoerprobe, 15 s
	if t < 4.5: return [leer, .03, 0.0, 0, false, true, 0.0]
	for h: Array in [[4.5, .55, .62], [5.7, .60, .95]]:                                          # zwei Gasstoesse im Stand
		var u: float = (t - h[0]) / h[1]
		if u >= 0.0 and u < 1.0: return [lerpf(leer, oben * h[2], minf(1.0, pow(u * 1.7, .8))) if u < .6 else oben * h[2], .75 if u < .7 else 0.0, 1.0 if u < .7 else 0.0, 0, false, true, 0.0]
		if u >= 1.0 and t < h[0] + 1.2: return [maxf(leer, oben * h[2] * exp(-(t - h[0] - h[1]) * 2.6)), 0.0, 0.0, 0, false, true, 0.0]
	if t < 7.4: return [leer * 1.1, .05, .05, 1, false, true, .3]
	for g: Array in [[7.4, 1.05, .33, 1], [8.45, 1.1, .66, 2], [9.55, .75, .76, 3]]:              # drei Gaenge
		if t < g[0] + g[1]: var u: float = (t - g[0]) / g[1]; return [lerpf(oben * g[2], oben, pow(u, .85)), 0.0 if u < .06 and g[3] > 1 else 1.0, 1.0, g[3], false, true, 3.0 + (t - 7.4) * 5.0]
	if t < 11.15: return [oben * (1.0 - .012 * absf(sin(t * 40.0))), 1.0, 1.0, 3, true, true, 18.0]
	if t < 13.5: return [maxf(leer, lerpf(oben * .97, oben * .28, (t - 11.15) / 2.35)), 0.0, 0.0, 3, false, true, 18.0 - (t - 11.15) * 7.0]
	return [leer, .03, 0.0, 0, false, true, 0.0]

## Faehrt den Plan ab und nimmt den Master auf. Rueckgabe: Zahlen
func fahren(bike: String, fall: String, dauer: float, oben: float, leer: float, teile := {}, bild := Callable()) -> Dictionary:
	var b := Fake.new(); var st := BState.new(); b.st = st; root.add_child(b); game.player = b; var ea: Node3D; var direkt: bool = bike == "ninja" and (teile.has("topf") or not game.catalog.bikes.has("ninja")); var schuss := [0]
	if direkt: ea = Ninja.new(); b.add_child(ea); ea.setup(teile.has("topf"))
	else: ea = load("res://scripts/audio/engine_audio.gd").new(); b.add_child(ea); var cfg: Dictionary = game.start_config(bike) if bike == "ninja" else game.stock_config(bike); cfg.parts.merge(teile, true); ea.setup(bike, cfg)          # seit sie im Katalog steht: so, wie man sie bekommt, also ohne Topf
	if fall != "probe": ea.set_meta("sofort", true); b.set_meta("sofort", true)
	ea.backfire.connect(func(_x: float) -> void: schuss[0] += 1); var w := 0; b.remote = a.has("fremd"); cam.position = Vector3(0, 1.7, float(a.get("abstand", 4.2))); cam.look_at(Vector3(0, .8, 0))
	while w < 900 and not (Ninja.bereit(teile.has("topf")) if bike == "ninja" else ea._will.is_empty() or (ea.bereit(ea._will[0]) and ea.bereit(ea._will[1]))): w += 1; await process_frame
	for i in 20: await process_frame
	var t := 0.0; var last := Time.get_ticks_usec(); var roh := PackedByteArray(); var n := 0; var kost := 0; var film := a.has("film"); cap.clear_buffer(); var vorher := cap.get_discarded_frames()
	while t < dauer:
		await process_frame
		while not film and Time.get_ticks_usec() - last < 12000: OS.delay_usec(500)
		var jetzt := Time.get_ticks_usec(); var dt := 1.0 / 60.0 if film else (jetzt - last) / 1e6; last = jetzt; t += dt; n += 1; var q := plan(fall, t, oben, leer)
		st.rpm = q[0]; st.load = q[1]; st.throttle = q[2]; st.gear = q[3]; st.limiter = q[4]; st.engine_on = q[5]; st.speed = q[6]; st.contact_f = true; st.contact_r = true
		var c := Time.get_ticks_usec()
		if direkt: ea.takt(st, dt, 1.0, not b.remote, &"Motor" if b.remote else &"MotorIch")
		else: ea.update_state(st, dt)
		kost += Time.get_ticks_usec() - c
		if bild.is_valid(): bild.call(t)
		if a.has("vorbei"): var v := float(a.vorbei); b.position = Vector3(5, 0, -v * (dauer * .55 - t))      # faehrt an der Kamera vorbei, m/s
		var da := cap.get_frames_available(); if da > 0: roh.append_array(cap.get_buffer(da).to_byte_array())
	var weg := cap.get_discarded_frames() - vorher; if direkt: ea.aus()
	b.queue_free(); await process_frame; await process_frame
	var r := {roh = roh, schuss = schuss[0], kost = kost / 1000.0 / maxi(n, 1), bilder = n, weg = weg}; r.merge(messen(roh.to_float32_array())); return r

## Spitze (dBFS) und Lautheit nach BS.1770 (mit Schwelle), dazu das lauteste 3-s-Fenster
func messen(x: PackedFloat32Array) -> Dictionary:
	var fs := AudioServer.get_mix_rate(); var sp := 0.0; for v in x: sp = maxf(sp, absf(v))
	var bl := int(fs * .1); var e := PackedFloat32Array(); var n := x.size() / 2; e.resize(n / bl)
	for ch in 2:                                                                                # K-Filter: Hochtonanhebung + Hochpass
		var k := tan(PI * 1681.974 / fs); var vh := pow(10.0, 3.99984 / 20.0); var vb := pow(vh, .4996667); var q := .7071752; var a0 := 1.0 + k / q + k * k; var f1 := [(vh + vb * k / q + k * k) / a0, 2.0 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0]
		k = tan(PI * 38.13547 / fs); q = .5003270; a0 = 1.0 + k / q + k * k; var c1 := 2.0 * (k * k - 1.0) / a0; var c2 := (1.0 - k / q + k * k) / a0; var b0: float = f1[0]; var b1: float = f1[1]; var b2: float = f1[2]; var a1: float = f1[3]; var a2: float = f1[4]
		var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0; var z1 := 0.0; var z2 := 0.0
		for i in e.size() * bl:
			var v := x[i * 2 + ch]; var y := b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2; x2 = x1; x1 = v; var z := y - 2.0 * y1 + y2 - c1 * z1 - c2 * z2; y2 = y1; y1 = y; z2 = z1; z1 = z; e[i / bl] += z * z / bl
	var l := func(p: float) -> float: return -.691 + 10.0 * log(maxf(p, 1e-12)) / log(10.0)
	var bk: Array[float] = []; var kurz := -99.0
	for i in maxi(0, e.size() - 3): bk.append((e[i] + e[i + 1] + e[i + 2] + e[i + 3]) / 4.0)
	for i in maxi(0, e.size() - 29):
		var s := 0.0; for j in 30: s += e[i + j] / 30.0
		kurz = maxf(kurz, l.call(s))
	var m := func(gr: float) -> float:
		var s := 0.0; var c := 0
		for v in bk: if l.call(v) > gr: s += v; c += 1
		return l.call(s / maxi(c, 1))
	return {spitze = linear_to_db(maxf(sp, 1e-9)), lufs = m.call(m.call(-70.0) - 10.0), kurz = kurz}

## Pops und Bangs: im Schub knallt es unregelmaessig, nie zweimal kurz hintereinander dieselbe Aufnahme, in der Gasse antworten die Haeuser lauter, mit Topf keine Flamme
func knallen() -> void:
	var n := Ninja.new(); root.add_child(n); n.setup(); n._bauen_spieler(&"Motor"); var st := BState.new(); st.engine_on = true; var am := []; n.backfire.connect(func(x: float) -> void: am.append([n._t, x])); var folgen := []; var je := []
	for lauf in 12:
		for i in 60: st.rpm = 10500.0; st.load = 1.0; st.throttle = 1.0; st.gear = 3; st.speed = 18.0; n.rpm = st.rpm; n._on = true; n._t += 1.0 / 60.0; n._schuesse(st, 1.0 / 60.0)
		am.clear()
		for i in 150: st.rpm = 10500.0 - i * 45.0; st.load = 0.0; st.throttle = 0.0; n.rpm = st.rpm; n._t += 1.0 / 60.0; n._schuesse(st, 1.0 / 60.0)
		je.append(am.size())
		for i in range(1, am.size()): folgen.append(float(am[i][0]) - float(am[i - 1][0]))
	var viele := je.filter(func(x: int) -> bool: return x >= 6).size(); ok(viele >= 7, "im Schub aus voller Fahrt knallt es meist kraeftig, nicht jedes Mal gleich: %s" % [je])
	# Alle Abstaende statt nur der ersten zwei je Lauf: Mit 24 Werten auf ganze Bilder gerundet fiel der Test ab und zu zufaellig durch. Ein Maschinengewehr haette Streuung 0, reiner Zufall 1
	var mw := 0.0; var qs := 0.0; for f: float in folgen: mw += f / maxi(1, folgen.size())
	for f: float in folgen: qs += (f - mw) * (f - mw) / maxi(1, folgen.size())
	ok(folgen.size() > 40 and sqrt(qs) / maxf(mw, .001) > .45, "Abstaende unregelmaessig (Streuung %.2f vom Mittel %.0f ms, %d Werte)" % [sqrt(qs) / maxf(mw, .001), mw * 1000.0, folgen.size()])
	for k: String in ["ninja_patsch", "ninja_knall", "ninja_schuss"]:
		var doppelt := 0; var vor := -1
		for i in 60: n.schlag(k); var z: Array = n._zuletzt[k]; doppelt += int(z.back() == vor); vor = z.back()
		ok(doppelt == 0, "%s: nie zweimal hintereinander dieselbe Aufnahme (%d Stueck)" % [k, (Ninja._schlag[k] as Array).size()])
	am.clear(); n.offen = false; n.knall(.9); ok(am.is_empty(), "mit Serientopf keine Flamme"); n.aus(); n.queue_free(); await process_frame

func naht() -> void:
	for n: String in ["ninja_offen", "ninja_topf", "ninja_motor", "ninja_hall"]:
		var s: Array = Ninja._satz.get(n, []); var soll: int = int(Ninja.DATEI[n][0]) * Ninja.N + int(Ninja.DATEI[n][2]); ok(s.size() == soll, "%s: %d Schleifen" % [n, s.size()]); var schlecht := 0
		for w: AudioStreamWAV in s:
			var d := w.data; var e := w.loop_end; var ende := absf(d.decode_s16(0) - d.decode_s16((e - 1) * 2)); var g := 0.0
			for i in range(1, e): g = maxf(g, absf(d.decode_s16(i * 2) - d.decode_s16(i * 2 - 2)))
			if ende > g or d.size() < (e + 8) * 2: schlecht += 1
		ok(schlecht == 0, "%s: keine Sprungstelle an der Naht (%d schlecht)" % [n, schlecht])
	for k: String in Ninja.SCHLAEGE: ok((Ninja._schlag.get(k, []) as Array).size() == maxi(1, Ninja.SCHLAEGE[k]), "Einzelklang " + k)

func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if a.has("film"): root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED; root.min_size = Vector2i.ZERO; root.mode = Window.MODE_WINDOWED; root.size = Vector2i(64, 64)      # winziges Bild: der Film selbst wird weggeworfen
	game = root.get_node("Game"); game.in_menu = false; cam = Camera3D.new(); root.add_child(cam); cam.make_current(); cap = AudioEffectCapture.new(); cap.buffer_length = 4.0; AudioServer.add_bus_effect(0, cap)
	var sfx: Node = load("res://scripts/audio/sfx.gd").new(); root.add_child(sfx); if a.has("motor"): game.settings["vol_engine"] = float(a.motor)      # Regler wie im Spiel
	if a.has("haeuser"):                                                                        # enge Strasse: zwei Hauswaende und raum.gd
		root.add_child(load("res://scripts/audio/raum.gd").new())
		for sx: float in [-6.0, 6.0]: var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(1, 14, 400); cs.shape = bx; sb.add_child(cs); sb.position = Vector3(sx * float(a.haeuser) / 6.0, 5, 0); root.add_child(sb)
	for i in 3: await process_frame
	sfx.apply_volumes(true); print("Regler: ", ", ".join(range(AudioServer.bus_count).map(func(i: int) -> String: return "%s %.1f" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i)])))
	var bike := str(a.get("bike", "ninja")); var oben := 11000.0 if bike == "ninja" else float(a.get("oben", 9000)); var leer := 1500.0 if bike == "ninja" else 1400.0
	if a.has("kurve"): _kurve = JSON.parse_string(FileAccess.get_file_as_string(str(a.kurve)))
	if a.has("fall"):
		var fall := str(a.fall); var teile := {}; for p in str(a.get("teile", "")).split(",", false): teile[game.part(p).slot] = p
		var r := await fahren(bike, fall, float(a.get("dur", {probe = 15.0, echt = 21.0, zug = 14.0, fahrt = 20.0, stufe = 3.0}.get(fall, 15.0))), oben, leer, teile); print("%s %s: Spitze %.1f dBFS, %.1f LUFS, lauteste 3 s %.1f, Schuesse %d, %.3f ms je Bild, %d Bilder, verworfen %d" % [bike, fall, r.spitze, r.lufs, r.kurz, r.schuss, r.kost, r.bilder, r.weg])
		if a.has("out"): var f := FileAccess.open(str(a.out), FileAccess.WRITE); f.store_buffer(r.roh); f.close()
		quit(); return
	var druck := [0.0]; var ub := AudioServer.get_bus_index("Umgebung"); var regler := AudioServer.get_bus_volume_db(ub)
	var nj := await fahren("ninja", "fahrt", 20.0, 11000.0, 1500.0, {}, func(_t: float) -> void:
		for i in AudioServer.get_bus_effect_count(ub): var e := AudioServer.get_bus_effect(ub, i); if e.resource_name == "NinjaDruck" and AudioServer.is_bus_effect_enabled(ub, i): druck[0] = minf(druck[0], e.volume_db))
	print("Ninja: Spitze %.1f dBFS, %.1f LUFS, lauteste 3 s %.1f, Schuesse %d, %.3f ms je Bild" % [nj.spitze, nj.lufs, nj.kurz, nj.schuss, nj.kost])
	ok(nj.spitze <= -.95, "Spitze hoechstens -1 dBFS"); ok(nj.schuss >= 2, "schiesst beim Gaswegnehmen"); ok(druck[0] < -9.0, "Umgebung wird weggedrueckt (%.1f dB)" % druck[0]); ok(is_equal_approx(AudioServer.get_bus_volume_db(ub), regler), "Regler unveraendert")
	var an := false; for i in AudioServer.get_bus_effect_count(ub): if AudioServer.get_bus_effect(ub, i).resource_name == "NinjaDruck" and AudioServer.is_bus_effect_enabled(ub, i): an = true
	ub = AudioServer.get_bus_index("Welt"); for i in AudioServer.get_bus_effect_count(ub): if AudioServer.get_bus_effect(ub, i).resource_name == "NinjaLaut" and AudioServer.is_bus_effect_enabled(ub, i): an = true
	ok(not an, "Wegdruecken nach dem Absteigen wieder aus")
	var to := await fahren("ninja", "fahrt", 20.0, 11000.0, 1500.0, {topf = true}); naht(); print("Mit Serientopf: Spitze %.1f dBFS, %.1f LUFS" % [to.spitze, to.lufs]); ok(to.lufs < nj.lufs - 4.0, "Serientopf ist deutlich leiser")
	if game.catalog.bikes.has("beta"):
		var be := await fahren("beta", "fahrt", 20.0, 9000.0, 1400.0); print("Beta:  Spitze %.1f dBFS, %.1f LUFS, lauteste 3 s %.1f" % [be.spitze, be.lufs, be.kurz]); ok(nj.lufs > be.lufs + 5.0, "Dauerpegel %.1f dB ueber der Beta" % (nj.lufs - be.lufs))
		ok(nj.kurz - be.kurz >= 6.0 and nj.kurz <= -7.0, "lauteste 3 s: %.1f dB ueber der Beta (mindestens 6), %.1f LUFS (nicht plattgedrueckt)" % [nj.kurz - be.kurz, nj.kurz])      # frueher hoechstens 6: Der Auftraggeber will sie "ohrenbetaeubend", die Grenze ist jetzt die Spitze am Master
	await knallen(); print("Ergebnis: %d Fehler" % fehler); quit(mini(fehler, 1))
