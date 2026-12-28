extends SceneTree
## Verkehrs-Dauertest ohne Bild: godot --headless --path game --script res://dev/test_leben.gd -- [--sek=180] [--ort=x,z] [--dichte=1] [--stunde=16] [--moped]
## Prueft: keine Durchdringungen, keine Dauerstaus, Rechenzeit. --fuss: Schein-Moped faehrt mit 45 km/h ueber die Gehwege, niemand darf naeher als 0,5 m kommen. --moped faehrt ein Schein-Moped mitten durch den Verkehr.
class Schein extends Node3D:
	class St:
		var transform := Transform3D()
		var velocity := Vector3.ZERO
		var crashed := false
		var headlight := true
		var steer := 0.0
	var st := St.new()
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var Life: Script = load("res://scripts/life/life.gd"); var game := root.get_node("Game"); game.settings.traffic = float(a.get("dichte", 1.0)); var w := Node3D.new(); root.add_child(w)
	var l: Node3D = Life.new(); l.bilder = a.has("voll"); l.nur = ["passanten", "parkend", "radar", "tiere"] if a.has("voll") else ["parkend"] if a.has("stoss") else ["passanten", "parkend", "radar"] if a.has("fuss") else ["nix"]; w.add_child(l); await l.build(null); var v = l.verkehr; v.bilder = a.has("voll"); v.set_process(false); l.set_process(false); v.set_physics_process(false); v.dichte = float(a.get("dichte", 1.0)); v._rng.seed = int(a.get("saat", 5)); v.stunde = float(a.get("stunde", 16))
	if FileAccess.file_exists("res://baked/props.json"): var pr := Ampel.new(); pr.a = JSON.parse_string(FileAccess.get_file_as_string("res://baked/props.json")).ampeln; root.add_child(pr); v.props = pr
	var o := str(a.get("ort", "15,900")).split(","); v.kamera = Vector3(float(o[0]), 40, float(o[1])); var m: Schein = null; var route := PackedVector3Array(); var rk := 0.0
	if a.has("moped"): m = Schein.new(); root.add_child(m); game.player = m; route = l.netz.linie(l.netz.route(Vector2(-86, 1180), Vector2(500, 870)), 0.0, 1.0); print("Moped-Strecke ", route.size())
	if a.has("voll"): _voll(l, v); quit(); return
	if a.has("stoss"): await _stoss(l, v); quit(); return
	if a.has("fuss"): await _fuss(l, v); quit(); return
	var dt := 1.0 / 60.0; var n := int(float(a.get("sek", 180)) / dt); var zeit := 0; var mx := 0; var ueb := {}; var stand := {}; var steht_max := 0.0; var kreuz := {}; var tempo := 0.0; var tn := 0; var sprung := 0; var letzt := {}; var amax := 0.0; var trf := 0; var wo := {}
	for f in n:
		if v.props: v.props.t += dt
		if m:
			rk = fmod(rk + dt * 9.0, route.size() - 2.0); var p := route[int(rk)]; var q := route[int(rk) + 1]; var d := (q - p).normalized(); var seite := sin(f * .004) * 3.2; m.st.transform = Transform3D(Basis.looking_at(d, Vector3.UP), p + Vector3(-d.z, 0, d.x) * -(1.6 + seite)); m.st.velocity = d * 9.0; m.global_transform = m.st.transform; v.kamera = p
		var t0 := Time.get_ticks_usec(); v.schritt(dt); var t := Time.get_ticks_usec() - t0; zeit += t; mx = maxi(mx, t if f > 60 else 0)
		if f % 6: continue
		for x in v.wagen:
			tempo += x.v; tn += 1; var p2 := Vector2(x.p.x, x.p.z)
			if letzt.has(x.nr) and letzt[x.nr].distance_to(p2) > x.v * .1 + 1.6 + (1.5 if x.ab > 160 else 0.0): sprung += 1
			letzt[x.nr] = p2; stand[x.nr] = float(stand.get(x.nr, 0.0)) + .1 if x.v < .3 else 0.0
			if stand[x.nr] > steht_max: steht_max = stand[x.nr]; wo = {nr = x.nr, art = x.art, wo = p2.round(), teil = x.teil(), warte = snappedf(x.warte, .1), block = snappedf(x.block, .1), frei = x.frei, l = snappedf(l.netz.l[x.teil()], .1), s = snappedf(x.s, .1)}
			amax = minf(amax, x.a_ist)
		for i in v.wagen.size():
			var x = v.wagen[i]
			for j in range(i + 1, v.wagen.size()):
				var y = v.wagen[j]
				if x.p.distance_squared_to(y.p) > 200.0 or absf(x.p.y - y.p.y) > 3.0: continue
				var bruecke: bool = x.p.x > 395 and x.p.x < 545 and x.p.z < -1640 and x.p.z > -1770 and l.netz._autobahn(x.teil()) != l.netz._autobahn(y.teil())      # ohne Gelaende liegt alles auf Hoehe 0
				if not bruecke and _ueber(x, y): var k := "%d-%d" % [x.nr, y.nr]; if not ueb.has(k): ueb[k] = [x.art, y.art, Vector2(x.p.x, x.p.z).round(), x.teil(), y.teil(), snappedf(x.v, .1), snappedf(y.v, .1), snappedf(f * dt, .1), snappedf(x.s, .1), snappedf(y.s, .1), snappedf(x.vers, .1), snappedf(y.vers, .1), x.ueber, y.ueber, snappedf(x.wunsch, .1), snappedf(y.wunsch, .1), snappedf(x.a, .1), snappedf(y.a, .1)]
		if m: for x in v.wagen: var e: Vector2 = Vector2(m.st.transform.origin.x, m.st.transform.origin.z) - Vector2(x.p.x, x.p.z); if absf(e.dot(x.h)) < x.bug and absf(e.dot(Vector2(-x.h.y, x.h.x))) < x.breit * .5 and not kreuz.has(x.nr): kreuz[x.nr] = snappedf(x.v, .1); trf += 1
	print("Wagen %d  Zeit/Schritt %.3f ms (hoechstens %.2f)  Tempo im Schnitt %.1f km/h" % [v.wagen.size(), zeit / 1000.0 / n, mx / 1000.0, tempo / maxi(tn, 1) * 3.6])
	print("Durchdringungen %d  Spruenge %d  laengster Stillstand %.0f s %s  Haenger %d  staerkste Bremsung %.1f" % [ueb.size(), sprung, steht_max, wo, v.statistik.haenger, amax]); print(v.statistik)
	var i := 0
	for k in ueb: print("  ", k, " ", ueb[k]); i += 1; if i > 14: break
	if m: print("Moped getroffen: ", kreuz)
	var arten := {}; for x in v.wagen: arten[x.art] = int(arten.get(x.art, 0)) + 1
	print(arten); quit()
## --stoss: 100-kg-Koerper (Ebene Moped) faehrt mit 43 km/h in echte Kollisionskoerper: 6 fahrende Wagen (Seite, Heck, Front) und 6 parkende. Er muss abprallen, der Wagen reagieren.
func _stoss(l, v) -> void:
	var m := Schein.new(); root.add_child(m); root.get_node("Game").player = m; v.set_process(false); v.set_physics_process(true); l.parkend.set_process(false); var gut := 0; var alle := 0
	for i in 60 * 20: v.schritt(1.0 / 60.0)
	for fall in 12:
		var park: bool = fall >= 6; var w = null; var ziel := Vector3.ZERO; var h := Vector2.ZERO; var pi := -1; var ve := Vector3.ZERO
		if park:
			for k in 40: l.parkend.stream(v.kamera)
			var frei: Array = range(l.parkend.n).filter(func(i): return l.parkend.da[i] == 1 and l.parkend.bereit[i] == 1); if frei.is_empty(): print("  keine Parkenden bereit"); break
			pi = frei[(fall * 37) % frei.size()]; ziel = l.parkend.ort[pi]; h = Vector2(-sin(l.parkend.gier[pi]), -cos(l.parkend.gier[pi]))
		else:
			var fahrend: Array = v.wagen.filter(func(x): return x.v > 6.0 and x.anh == null and x.schock <= 0.0); if fahrend.is_empty(): break
			w = fahrend[(fall * 7) % fahrend.size()]; ziel = w.p; h = w.h; ve = Vector3(h.x, 0, h.y) * w.v
		var seite: Vector2 = [Vector2(-h.y, h.x), -h, h][fall % 3]; var ab := 7.0
		var b := RigidBody3D.new(); b.mass = 100.0; b.gravity_scale = 0.0; b.collision_layer = 16; b.collision_mask = 10; b.continuous_cd = true; b.axis_lock_linear_y = true; var c := CollisionShape3D.new(); var f := CapsuleShape3D.new(); f.radius = .28; f.height = 1.1; c.shape = f; b.add_child(c); root.add_child(b)
		b.global_position = ziel + Vector3(seite.x, 0, seite.y) * ab + Vector3(0, .75, 0); var tr0: int = v.statistik.treffer; var ein := 0; var reagiert := false; var v0 := 0.0; var vmax := 0.0
		b.linear_velocity = ve - Vector3(seite.x, 0, seite.y) * 12.0; b.lock_rotation = true
		for t in 150:
			m.st.transform = b.global_transform; m.st.velocity = b.linear_velocity; v.kamera = b.global_position; v._spieler_lesen(1.0 / 120.0); if t % 2 == 0: v.schritt(1.0 / 60.0); l.parkend.stream(v.kamera)
			await physics_frame
			var p: Vector3 = l.parkend.ort[pi] if park else w.p; var hh: Vector2 = h if park else w.h; var e := Vector2(b.global_position.x - p.x, b.global_position.z - p.z); var inf: Dictionary = l.parkend.Kat.info(l.parkend.ARTEN[l.parkend.typ[pi]]) if park else w.info; var vor := e.dot(hh); var qu := absf(e.dot(Vector2(-hh.y, hh.x)))
			if vor < inf.bug - .15 and vor > -inf.heck + .15 and qu < inf.B * .5 - .15: ein += 1
			if (l.parkend.alarm.has(pi) if park else v.statistik.treffer > tr0): reagiert = true
			vmax = maxf(vmax, b.linear_velocity.length())
		var nb: Array = l.parkend.alarm.keys().filter(func(k): return k != pi and l.parkend.ort[k].distance_to(ziel) < 9.0) if park else []
		if not reagiert and not nb.is_empty(): print("  (Nachbar ", nb, " stand im Weg und hat reagiert, Abstand ", nb.map(func(k): return snappedf(l.parkend.ort[k].distance_to(ziel), .1)), " m)"); b.queue_free(); continue
		alle += 1; var ok := ein == 0 and reagiert; gut += int(ok); print("  ", "parkend" if park else "fahrend", " ", ["Seite", "Heck", "Front"][fall % 3], " ", l.parkend.ARTEN[l.parkend.typ[pi]] if park else w.art, ": drin ", ein, " Schritte, reagiert ", reagiert, ", hoechstes Tempo ", snappedf(vmax, .1), " m/s  ", "OK" if ok else "FEHLER"); b.queue_free()
	print("Stoss: ", gut, " von ", alle, " in Ordnung")
## --voll: ganze Rechenarbeit je Bild samt Zeichenvorbereitung, Kamera faehrt mit 50 km/h durch die Stadt
func _voll(l, v) -> void:
	var cam := Camera3D.new(); root.add_child(cam); cam.make_current(); var m := Schein.new(); root.add_child(m); root.get_node("Game").player = m; var z := {}; var w: PackedVector3Array = l.netz.linie(l.netz.route(Vector2(-300, 948), Vector2(500, 870)), 0.0, 1.0); var n := 0; var dt := 1.0 / 60.0; var alle := PackedFloat32Array()
	for k in [v, l.passanten, l.tiere, l.radar, l.parkend]: k.set_process(false); k.set_physics_process(false)
	for f in 60 * 60:
		var u := fmod(f * dt * 14.0, w.size() - 2.0); var p := w[int(u)]; var d := (w[int(u) + 1] - p).normalized(); cam.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), p + Vector3(0, 2, 0) - d * 5.0); m.st.transform = Transform3D(Basis.looking_at(d, Vector3.UP), p); m.st.velocity = d * 14.0; var su := 0
		for k in [["Verkehr", v._process, dt], ["Leute", l.passanten._process, dt], ["Tiere", l.tiere._process, dt], ["Parkend", l.parkend.stream, cam.global_position], ["Koerper", v._physics_process, dt * .5], ["Parkkoerper", l.parkend._physics_process, dt * .5]]:
			var t0 := Time.get_ticks_usec(); k[1].call(k[2]); if k[0].ends_with("rper"): k[1].call(k[2])
			var t := Time.get_ticks_usec() - t0; su += t
			if f > 60: z[k[0]] = int(z.get(k[0], 0)) + t
		if f > 60: n += 1; alle.append(su / 1000.0)
	alle.sort(); var g := 0.0
	for k in z: g += z[k] / 1000.0 / n; print("  %-12s %.3f ms" % [k, z[k] / 1000.0 / n])
	print("zusammen %.3f ms je Bild, 95 %% unter %.2f, 99 %% unter %.2f, hoechstens %.1f | Wagen %d Leute %d Koerper %d" % [g, alle[int(alle.size() * .95)], alle[int(alle.size() * .99)], alle[-1], v.wagen.size(), l.passanten.leute.size(), l.parkend._koerper.size()])
func _fuss(l, v) -> void:
	var m := Schein.new(); root.add_child(m); root.get_node("Game").player = m; var ps = l.passanten; ps.set_process(false); ps.bilder = false; l.radar.set_physics_process(false); var nah := 9.0; var unter := 0; var dt := 1.0 / 60.0; var zeit := 0; var zp := 0; var gz := 0; var n := 0; var zmax := 0; var seh := {}; var blitz := [0]; l.radar.geblitzt.connect(func(_a, _b, _c, d): blitz[0] += 1; print("  geblitzt ", roundi(_a), " statt ", _b, " ", d, " ", _c, " Euro"))
	for ort: Vector2 in [Vector2(-56, 893), Vector2(489, -1212), Vector2(15, 1080)]:
		var w := -1; var bd := 1e9
		for i in l.netz.wege.size(): var d: float = ps._mitte[i].distance_to(ort); if d < bd and ps._lang[i] > 40.0: bd = d; w = i
		var s := 0.0; var ri := 1.0
		for f in 60 * 40:
			s += ri * 12.5 * dt
			if s > ps._lang[w] or s < 0.0: ri = -ri; s = clampf(s, 0.0, ps._lang[w])
			var o: Array = ps._ort(w, s); var r: Vector2 = o[1] * ri; m.st.transform = Transform3D(Basis.looking_at(Vector3(r.x, 0, r.y), Vector3.UP), Vector3(o[0].x, 0, o[0].y)); m.st.velocity = Vector3(r.x, 0, r.y) * 12.5; v.kamera = m.st.transform.origin; v.blick = Vector3(r.x, 0, r.y)
			var t0 := Time.get_ticks_usec(); v.schritt(dt); var t1 := Time.get_ticks_usec(); ps.schritt(dt, v.kamera, v.blick); var t2 := Time.get_ticks_usec(); l.parkend.stream(v.kamera); var t3 := Time.get_ticks_usec(); l.radar._physics_process(dt)
			if f > 30: zeit += t1 - t0; zp += t2 - t1; gz += t3 - t2; n += 1; zmax = maxi(zmax, t3 - t0)
			for x in ps.leute:
				var d := Vector2(x.p.x, x.p.z).distance_to(o[0])
				if d < nah: nah = d
				if d < .5 and not seh.has(x): seh[x] = 1; unter += 1; if unter < 6: print("  zu nah ", snappedf(d, .01), " ", x.f.art, " Zustand ", x.st, " fahrbahn ", x.fahrbahn, " t ", snappedf(x.t, .01))
			if f % 600 == 0: await process_frame
		print("Ort ", ort, " Leute ", ps.leute.size())
	print("Fussgaenger: Spruenge %d, kleinster Abstand %.2f m, unter 0,5 m: %d" % [ps.statistik.spruenge, nah, unter]); print("ms je Bild: Verkehr %.3f  Leute %.3f  Parkend %.3f  hoechstens %.2f" % [zeit / 1000.0 / n, zp / 1000.0 / n, gz / 1000.0 / n, zmax / 1000.0])
	var selten := 0; for q in 2000: selten += int(l.radar.dran(q, 6) >= 0)
	print("Blitzer steht in %d von 100 Abschnitten" % (selten / 20)); l.radar._uhr = 1e9
	for nr in l.radar.stellen.size():            # Blitzer: an jeder Stelle einmal aufbauen und mit 30 km/h zu viel vorbei
		l.radar.stelle_auf(nr); var b: Dictionary = l.radar.kaesten[0]
		var k: Vector2 = b.pos - b.d * 30.0 + Vector2(-b.d.y, b.d.x) * -4.0; var ve: Vector2 = b.d * (b.limit + 30.0) / 3.6; l.radar._pause = 0.0
		for f in 120: k += ve * dt; m.st.transform.origin = Vector3(k.x, 0, k.y); m.st.velocity = Vector3(ve.x, 0, ve.y); v._spieler_lesen(dt); l.radar._physics_process(dt)
	print("Blitzer ausgeloest: ", blitz[0], " von ", l.radar.stellen.size())
class Ampel extends Node:
	var a: Array; var t := 0.0
	func signal_state(i: int, _d = null) -> int:      # 0 Rot, 1 Rot-Gelb, 2 Gruen, 3 Gelb (wie props.gd)
		var g := int(a[i].g); var u := fposmod(t + float(a[i].get("k", 0)) * 21.0, 62.0)
		if g == 2: u = fposmod(t, 11.0); return 2 if u < 5.0 else (3 if u < 6.5 else 0)
		if g == 3: return 2 if u < 45.0 else (3 if u < 48.0 else 0)
		if g == 0: return 2 if u < 31.0 else (3 if u < 34.0 else 0)
		return 0 if u < 37.0 else (2 if u < 55.0 else (3 if u < 58.0 else 0))
func _ueber(x, y) -> bool:                       # zwei Rechtecke, Trennachsen; 12 cm Nachsicht
	var a := _eck(x); var b := _eck(y)
	for h: Vector2 in [x.h, Vector2(-x.h.y, x.h.x), y.h, Vector2(-y.h.y, y.h.x)]:
		var a0 := 1e9; var a1 := -1e9; var b0 := 1e9; var b1 := -1e9
		for p: Vector2 in a: a0 = minf(a0, p.dot(h)); a1 = maxf(a1, p.dot(h))
		for p: Vector2 in b: b0 = minf(b0, p.dot(h)); b1 = maxf(b1, p.dot(h))
		if a1 < b0 + .12 or b1 < a0 + .12: return false
	return true
func _eck(x) -> Array:
	var p := Vector2(x.p.x, x.p.z); var r: Vector2 = Vector2(-x.h.y, x.h.x) * float(x.breit) * .5; return [p + x.h * x.bug + r, p + x.h * x.bug - r, p - x.h * x.heck - r, p - x.h * x.heck + r]
