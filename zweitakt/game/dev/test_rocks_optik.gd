extends SceneTree
## Pruefstand fuer das Bild des Rocks: godot --headless --path . --script res://dev/test_rocks_optik.gd   (ohne Fenster, wenige Sekunden)
const Optik := preload("res://scripts/bike/vierrad_optik.gd")
class Stand:
	var hub := [0.01, -.02, 0.0, 0.0]
	var dreh := [1.0, 1.0, 1.0, 1.0]
	var lenk_l := .3
	var lenk_r := .25
	var lenkrad := 1.5
	var handbremse := 1.0
	var throttle := 1.0
	var brake_f := 0.0
	var brake_light := false
	var headlight := true
	var speed := 12.5
	var akku := .5
	var gear := 1
	var rueckwaerts := false
var gut := 0; var schlecht := 0; var sig: Array[String] = []
func _pruefe(was: String, ok: bool, wert: Variant = "") -> void:
	if ok: gut += 1
	else: schlecht += 1
	print("%s %s %s" % ["  ok   " if ok else "FEHLER ", was, str(wert)])
static func _punkte(o: Node3D, n: String) -> PackedVector3Array:
	var r := PackedVector3Array(); var k := o.kn[n] as Node3D; var ms: Array = k.find_children("*", "MeshInstance3D", true, false); if k is MeshInstance3D: ms.append(k)
	for m: MeshInstance3D in ms:
		var x := Transform3D(); var e: Node3D = m
		while e != k: x = e.transform * x; e = e.get_parent()
		for i in m.mesh.get_surface_count():
			for v: Vector3 in m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]: r.append(x * v)
	return r
static func _spitze(o: Node3D, n: String) -> Vector3:
	var b := Vector3.ZERO
	for v in _punkte(o, n): if v.length() > b.length(): b = v
	return b
static func _oben(o: Node3D) -> Vector3:                      ## hoechster Punkt des Lenkrads
	var b := Vector3.ZERO; var h := -9.0
	for v in _punkte(o, "lenkrad"):
		var y := _wo(o, "lenkrad", v).y
		if y > h: h = y; b = v
	return b
static func _wo(o: Node3D, n: String, p: Vector3) -> Vector3:
	var e: Node3D = o.kn[n]; var x := Transform3D()
	while e != o: x = e.transform * x; e = e.get_parent()
	return x * p
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	var o: Node3D = Optik.new(); root.add_child(o); o.setup("rocks", {}); o.tuer_bewegt.connect(func(s: String, w: String) -> void: sig.append(s + w)); var st := Stand.new()
	_pruefe("Modell geladen", o.kn.has("karosse") and o.kn.has("fern"))
	for n: String in ["rahmen", "tuer_l", "tuer_r", "fenster_l", "fenster_r", "lenkrad", "handbremse", "pedal_gas", "pedal_bremse", "wischer", "tacho", "feder_vl", "steer_vr", "wheel_hl", "sitz_fahrer", "sitz_beifahrer", "augen", "cam_fp", "ik_hand_l", "ik_hand_r", "ik_fuss_l", "ik_fuss_r", "aus_l", "aus_r", "anb_kennzeichen", "laden", "speedo", "licht_vl", "licht_hr"]:
		if o.marker(n) == null: _pruefe("Knoten " + n, false)
	var ohne := 0; var n_fl := 0; var tri := 0
	for m: Node in o.model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			n_fl += 1; if mi.get_surface_override_material(i) == null: ohne += 1; print("      ohne Material: ", mi.name, " ", mi.mesh.surface_get_material(i).resource_name)
			if mi.is_visible_in_tree() and mi.name != "fern": tri += mi.mesh.surface_get_array_index_len(i) / 3
	_pruefe("alle Flaechen haben ein Material", ohne == 0, n_fl); _pruefe("hoechstens 260 000 Dreiecke sichtbar", tri > 100000 and tri <= 260000, tri)
	_pruefe("Zubehoer ab Werk unsichtbar", not (o.kn.get("dekor__streifen") as Node3D).visible and not (o.kn.get("extra__buegel") as Node3D).visible and (o.kn.get("scheiben__stock") as Node3D).visible)
	o.zeige("scheiben", "toenung"); _pruefe("Toenung zeigen", (o.kn.scheiben__toenung as Node3D).visible and not (o.kn.scheiben__stock as Node3D).visible); o.zeige("scheiben", "gibtsnicht"); _pruefe("unbekanntes Teil -> Serie", (o.kn.scheiben__stock as Node3D).visible)
	# Tuer: Verlauf
	var t0: Node3D = o.kn.tuer_l; var ruhe := t0.transform; var ecke := Vector3(0, 0, -1.0); o.tuer("l", 1.0); var t := 0.0; var v_max := 0.0; var alt := 0.0; var auf := 0.0
	while t < 4.0 and o.tuer_offen("l") < 1.0: o.update_state(st, 1.0 / 60.0); t += 1.0 / 60.0; v_max = maxf(v_max, (o.tuer_offen("l") - alt) * 60.0 * 75.0); alt = o.tuer_offen("l")
	auf = t; var q := t0.transform * ecke; _pruefe("Fahrertuer geht nach aussen auf (m)", q.x < -1.4 and absf(q.y - ruhe.origin.y) < .01, q); _pruefe("Dauer auf", auf > .6 and auf < 2.2, "%.2f s, hoechstens %.0f Grad/s" % [auf, v_max])
	o.tuer("l", 0.0); t = 0.0
	while t < 4.0 and o.tuer_offen("l") > 0.0: o.update_state(st, 1.0 / 60.0); t += 1.0 / 60.0
	_pruefe("Dauer zu", t > .4 and t < 2.0, "%.2f s" % t); _pruefe("Tuer sitzt wieder genau", t0.transform.is_equal_approx(ruhe)); _pruefe("Signale", sig == ["lauf", "lzu"], sig)
	o.tuer("r", 1.0, true); q = (o.kn.tuer_r as Node3D).transform * Vector3(0, 0, 1.0); _pruefe("Beifahrertuer geht nach aussen auf", q.x > 1.4, q); o.tuer("r", 0.0, true)
	o.fenster("r", 1.0, true); q = (o.kn.fenster_r as Node3D).transform * Vector3(0, -.2, 0); _pruefe("Klappfenster geht nach aussen", q.x > (o.kn.fenster_r as Node3D).position.x + .15, q); o.fenster("r", 0.0, true)
	# Leuchten: jede geht an und wieder aus
	var hell := func(k: String) -> float: return float((o.mats[k] as ShaderMaterial).get_shader_parameter("hell"))
	st.headlight = true; st.brake_light = true
	for i in 60: o.update_state(st, 1.0 / 60.0)
	var an: Array = [hell.call("stand"), hell.call("abblend"), hell.call("rueck"), hell.call("brems")]; st.headlight = false; st.brake_light = false
	for i in 60: o.update_state(st, 1.0 / 60.0)
	var aus: Array = [hell.call("stand"), hell.call("abblend"), hell.call("rueck"), hell.call("brems")]
	_pruefe("Leuchten gehen an und aus", an.min() > .5 and aus.max() < .01, [an, aus]); st.headlight = true
	# Richtungen: fernster Punkt des Teils vom Drehpunkt, vorher und nachher (Fahrzeugkoordinaten)
	var leer := Stand.new(); leer.lenkrad = 0.0; leer.lenk_l = 0.0; leer.lenk_r = 0.0; leer.handbremse = 0.0; leer.throttle = 0.0; leer.headlight = false
	var voll := Stand.new(); voll.lenkrad = .6; voll.lenk_l = 0.0; voll.lenk_r = 0.0; voll.brake_f = 1.0
	for i in 60: o.update_state(leer, 1.0 / 30.0)
	var teile := {pedal_gas = _spitze(o, "pedal_gas"), pedal_bremse = _spitze(o, "pedal_bremse"), handbremse = _spitze(o, "handbremse"), lenkrad = _oben(o)}; var ort := {}; for n: String in teile: ort[n] = _wo(o, n, teile[n])
	for i in 60: o.update_state(voll, 1.0 / 30.0)
	for n: String in teile:
		var d: Vector3 = _wo(o, n, teile[n]) - ort[n]; var ok := false
		match n:
			"pedal_gas", "pedal_bremse": ok = d.z < -.02 and d.y <= .02
			"handbremse": ok = d.y > .05
			"lenkrad": ok = d.x > .05
		_pruefe("Richtung " + n, ok, d.snapped(Vector3.ONE * .001))
	var ws := _spitze(o, "wischer"); var w0 := _wo(o, "wischer", ws); o.wischen(true); var hoch := 0.0
	for i in 60: o.update_state(leer, 1.0 / 60.0); hoch = maxf(hoch, _wo(o, "wischer", ws).y - w0.y)
	o.wischen(false); _pruefe("Wischer wischt nach oben ueber die Scheibe", hoch > .15, "%.2f m" % hoch)
	for i in 120: o.update_state(st, 1.0 / 60.0)
	# Lenkung, Pedal, Wischer
	o.update_state(st, 1.0); q = (o.kn.steer_vl as Node3D).basis * Vector3(0, 0, -1); _pruefe("Rad lenkt nach rechts", q.x > .2, q); _pruefe("Federweg", absf((o.kn.feder_vl as Node3D).position.y - .278) < .001)
	o.wischen(true); var weit := 0.0; var r0: Basis = o._ruhe["wischer"].basis
	for i in 200: o.update_state(st, 1.0 / 60.0); weit = maxf(weit, rad_to_deg((r0.inverse() * (o.kn.wischer as Node3D).basis).get_rotation_quaternion().get_angle()))
	o.wischen(false)
	for i in 90: o.update_state(st, 1.0 / 60.0)
	_pruefe("Wischer laeuft und bleibt unten stehen", weit > 80.0 and (o.kn.wischer as Node3D).basis.is_equal_approx(r0), "%.0f Grad" % weit)
	o.blinken(1); var wechsel := 0; var war := -1
	for i in 600:
		o.update_state(st, 1.0 / 60.0); if o._blink_an != war: war = o._blink_an; wechsel += 1
	_pruefe("Blinker 1,5 mal je Sekunde", wechsel >= 28 and wechsel <= 31, wechsel); _pruefe("Anzeige", o._zeigt.tempo == 45 and o._zeigt.stufe == 2 and o._zeigt.rest == 38, o._zeigt)
	print("[Rocks] %d gut, %d schlecht" % [gut, schlecht]); quit(1 if schlecht else 0)
