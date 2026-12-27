extends SceneTree
## HOERBUEHNE fuer die Welt: Autos, Orte, Wetter, Polizei, Menue. Nimmt den Ton auf, wie ihn der Spieler hoert (Busse, Hall, Echo), ohne Stadt und ohne Bild. Wenig Speicher.
##   tools/klang_welt_probe.sh <szene> <ziel.wav> [--schalter ...]        laeuft in Echtzeit (--headless), eine Szene von 30 s dauert 30 s
## Szenen: strasse ampel fahrt nass | ort (--ort=x,z --uhr=15 --sek=30 [--wetter=regen]) | glocke (--uhr=12) | polizei | menue | folge (--klaenge=name@s[@m],...)
var Sfx: GDScript                          ## erst zur Laufzeit laden: beim Start mit --script gibt es Events noch nicht
class Auto extends RefCounted:
	var p := Vector3.ZERO; var h := Vector2(1, 0); var v := 0.0; var a_ist := 0.0; var art := "kompakt"; var nr := 1; var zufall := .5; var ab := 999.0; var tot := false; var ab_t := 0.0; var los := 99999.0; var vmax := 0.0; var zug := 2.2; var sonder := false
var game: Node; var cam: Camera3D; var auto: Array = []; var fahr: Node; var t := 0.0; var dauer := 30.0; var o := Vector3.ZERO; var ohr_v := Vector3.ZERO; var plan: Array = []; var amb: Node; var horn: Node; var protokoll: Array[String] = []
func _wert(k: String, v: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + k + "="): return a.get_slice("=", 1)
	return v
func _initialize() -> void: _run.call_deferred()
var _st: Array = []
func _streife(nr: int, bahn: Callable) -> void:
	var w: Node3D = load("res://scripts/life/police_wagen.gd").new(); w.nr = nr; w.name = "Streife%d" % nr; root.add_child(w); w.set_process(false); w.set_physics_process(false); w.global_position = o + Vector3(200, -1.5, 0)
	var op: Node3D = load("res://scripts/life/police_optik.gd").new(); w.add_child(op); op.setup(w); _st.append([w, bahn])
func _streifen() -> void:
	for x: Array in _st:
		var a: Array = x[1].call(t); var w: Node3D = x[0]; w.global_position = o + a[0] + Vector3(0, -1.5, 0); w.v = a[1]; w.gas = a[2]; w.sonder = a[3] or a[4]; w.set_meta("ton", a[3]); w.set_meta("kelle", a[4]); w.parken = a[1] < .05 and not w.sonder
## Wagen, der zur Zeit t0 mit Abstand quer (m) vorbeikommt, v km/h, richtung +1 / -1
func _wagen(art: String, nr: int, t0: float, kmh: float, quer: float, richtung := 1.0) -> Auto:
	var a := Auto.new(); a.art = art; a.nr = nr; a.v = kmh / 3.6; a.vmax = a.v; a.h = Vector2(richtung, 0); a.zufall = fmod(nr * .37, 1.0); a.p = o + ohr_v * t0 + Vector3(-richtung * a.v * t0, -1.5, -quer); auto.append(a); return a
func _run() -> void:
	await process_frame; Sfx = load("res://scripts/audio/sfx.gd"); game = root.get_node("Game"); game.in_menu = false
	var sz := _wert("szene", "strasse"); dauer = float(_wert("sek", "30")); var stunde := float(_wert("uhr", "15")); var ort := _wert("ort", "-206,428").split_floats(",")
	if Sfx.inst == null: root.add_child(Sfx.new())
	for k: String in ["vol_music", "vol_engine"]: game.settings[k] = 0.0
	o = Vector3(ort[0], root.get_node("Geo").height(ort[0], ort[1]) + 1.65, ort[1]); cam = Camera3D.new(); root.add_child(cam); cam.global_position = o; cam.make_current(); fahr = load("res://scripts/audio/vorbeifahrt.gd").new(); root.add_child(fahr)
	if not sz in ["strasse_trocken", "menue", "folge"]: amb = load("res://scripts/audio/ambience.gd").new(); root.add_child(amb); amb.hour = stunde; amb.weather = _wert("wetter", "klar")
	var nass := 1.0 if amb and amb.weather != "klar" else 0.0
	match sz:
		"strasse", "strasse_trocken", "nass":
			_wagen("kompakt", 1, 6.0, 34, 4.0); _wagen("kombi", 3, 13.0, 50, 6.5, -1.0); _wagen("transporter", 5, 20.0, 45, 4.0); _wagen("suv", 7, 27.0, 52, 6.5, -1.0); _wagen("bus", 8, 34.5, 42, 4.5); _wagen("klein", 10, 42.0, 60, 4.0); if sz == "nass": nass = 1.0
			if _wert("sek", "") == "": dauer = 47.0
		"ampel":
			for i in 3: var a := _wagen(["kompakt", "transporter", "bus"][i], [1, 5, 8][i], 0.0, 0.0, 5.0); a.p = o + Vector3(-7.0 + i * 1.0, -1.5, -4.5); a.los = 5.0 + 11.0 * i; a.vmax = 13.9; a.zug = [2.4, 1.8, 1.1][i]; a.ab_t = 11.0 * i - 1.0
			if _wert("sek", "") == "": dauer = 38.0
		"fahrt":
			ohr_v = Vector3(12.5, 0, 0); _wagen("kompakt", 1, 5.0, 50, 3.4, -1.0); _wagen("kombi", 3, 10.0, 48, 3.4, -1.0); _wagen("transporter", 5, 15.0, 50, 3.4, -1.0); var v := _wagen("suv", 7, 0.0, 45, 0.2); v.p = o + Vector3(16, -1.5, 0); _wagen("zugmaschine", 9, 22.0, 45, 3.6, -1.0)
		"polizei":                                                              # echter police_optik.gd an einem Wagen, den die Buehne schiebt: faehrt mit Horn vorbei, ein zweiter kommt und haelt dich an
			_streife(0, func(z: float) -> Array: return [Vector3(-16.7 * (z - 7.5), 0, -4.5), 16.7, .7, z < 15.5, false])
			_streife(1, func(z: float) -> Array: var y := clampf(z - 13.0, 0.0, 99.0); var b := clampf(y - 6.0, 0.0, 3.6); return [Vector3(-108.0 + 13.9 * minf(y, 6.0) + 13.9 * b - 13.9 * b * b / 7.2, 0, -5.0), maxf(13.9 * (1.0 - b / 3.6), 0.0) if y > 0.0 else 0.0, .5 if y < 6.0 else 0.0, y > 0.0 and y < 8.6, y > 9.2 and y < 12.5])
			if _wert("sek", "") == "": dauer = 34.0
		"menue":
			var m := ["ui_hover", "ui_klick", "ui_hover", "ui_hover", "ui_klick", "ui_zurueck", "ui_auf", "ui_hover", "ui_klick", "ui_info", "ui_zu", "ui_erfolg", "ui_warnung", "ui_fehler", "ui_level"]; var z := 1.0
			for i in m.size(): var kn: String = m[i]; plan.append([z, func() -> void: Sfx.go(kn)]); z += .45 if kn == "ui_hover" else (.9 if i < 11 else 1.6)
			if _wert("sek", "") == "": dauer = z + 1.5
		"glocke": amb._on_time(stunde - .001); plan.append([1.0, func() -> void: amb.chime(int(round(stunde * 4.0)) % 96, true)])
	for k in _wert("klaenge", "").split(",", false):
		var x := k.split("@"); var weit := float(x[2]) if x.size() > 2 else 0.0; plan.append([float(x[1]), func() -> void: Sfx.go(x[0], o + Vector3(0, -.5, -weit) if weit > 0.0 else null)])
	plan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); var letzt := {}; Engine.max_fps = 60; var cap := AudioEffectCapture.new(); cap.buffer_length = 2.0; AudioServer.add_bus_effect(0, cap); var raus := FileAccess.open(_wert("out", "/tmp/klang_welt.f32"), FileAccess.WRITE); var uhr := Time.get_ticks_usec(); cap.clear_buffer(); var n := 0
	while t < dauer:
		await process_frame; var jetzt := Time.get_ticks_usec(); var dt := clampf((jetzt - uhr) * 1e-6, .0001, .5); uhr = jetzt; t += dt; o += ohr_v * dt; n = cap.get_frames_available()
		if n > 0: raus.store_buffer(cap.get_buffer(n).to_byte_array())
		cam.global_position = o; _streifen()
		for a: Auto in auto:
			if t > a.los: a.a_ist = a.zug * (1.0 - a.v / a.vmax) if a.v < a.vmax - .1 else 0.0; a.v = minf(a.v + a.a_ist * dt, a.vmax)
			a.p += Vector3(a.h.x, 0, a.h.y) * a.v * dt; a.ab = a.p.distance_to(o)
		fahr.takt(dt, auto.filter(func(a: Auto) -> bool: return t > a.ab_t and t < a.ab_t + 200.0), o, nass)
		for p in fahr._pl: if p.w and p.an and letzt.get(p.w, "") != str(p.satz[0]): letzt[p.w] = str(p.satz[0]); protokoll.append("%.2f %s %s" % [t, p.w.art, p.satz[0]])
		while not plan.is_empty() and plan[0][0] <= t: plan.pop_front()[1].call()
	for z in protokoll: print("[Buehne] ", z)
	print("[Buehne] %s verloren %d" % [fahr.statistik, cap.get_discarded_frames()]); raus.close(); quit()
