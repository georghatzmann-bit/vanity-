extends "res://dev/test_physik.gd"
## Lenkung auf dem Pruefstand (ohne Grafik). Eingaben wie auf der Tastatur: nur -1 / 0 / 1. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_lenkung.gd -- [--only=antwort,radius] [--moped=s51,star]
## Die Fahrt durch den echten Ort steht in dev/test_ort.gd (Fahrer: dev/fahrer_tastatur.gd).
const BIKES := ["s51", "schwalbe", "star", "habicht", "sr50", "s50", "s51e"]
var hang_y := {}

func liste() -> Array: return ["antwort", "radius", "tipper", "gerade10", "rangieren", "hang15", "gas_bremse", "schlaege", "kisten", "zappeln", "kosten"]
func satz() -> Array:
	var o := []; for id: String in (str(args.moped).split(",") if args.has("moped") else BIKES): o.append([id, "serie"])
	if not args.has("moped"): o.append(["s51", "neunz"])
	return o
func bau(x: Array) -> String: mount(x[1], x[0]); return x[0] if x[1] == "serie" else "%s %s" % x
func fahr(v: float, x := 0.0, z := 0.0, yaw := 0.0, y := 0.0) -> void:
	await place(x, z, yaw, y); launch(v / 3.6); if v < 16.0 and b.motor.gears.size() > 1: b.motor.gear = 1; b.motor.w = v / 3.6 / b.wr.R * b.motor.gears[1]
	halte(v); await sim(0.7, func(_t): halte(v); return false)
func halte(v: float, lenk := 0.0) -> void: b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.9 + 0.25, 0.0, 1.0), lenk = lenk}
func gier() -> float: var X: Vector3 = b._B.x; return -b._w.dot(X.cross(Vector3.UP.cross(X).normalized())) / maxf(cos(b.st.lean), 0.3)      ## so schnell dreht sich die Fahrtrichtung, rad/s, + = rechts herum
func kurs() -> float: return atan2(b._v.x, -b._v.z)

func t_antwort() -> void:
	for x: Array in satz():
		var n := bau(x)
		for v: float in [15.0, 30.0, 50.0, 80.0] if x[1] != "serie" else [15.0, 30.0, 50.0]:
			b.motor.auto = v > 15.0; await fahr(v); var r := PackedFloat32Array()      # bei 15 km/h bleibt der 1. Gang drin: hier geht es um die Lenkung, nicht um das Schalten
			await sim(1.6, func(_t): halte(v, 1.0); r.append(gier()); return b.st.crashed)
			var end := 0.0; for i in range(int(HZ * 0.9), int(HZ * 1.3)): end += r[i] / (int(HZ * 1.3) - int(HZ * 0.9))
			var t60 := 9.0; var t90 := 9.0; var hoch := 0.0; var falsch := 0.0
			for i in r.size():
				if t60 > 8.0 and r[i] >= end * 0.6: t60 = (i + 1) / HZ
				if t90 > 8.0 and r[i] >= end * 0.9: t90 = (i + 1) / HZ
				hoch = maxf(hoch, r[i] / end - 1.0); falsch = minf(falsch, r[i])
			# loslassen
			var tl := 0.0; var o := {t = 9.0, um = 0.0, lean = 0.0}
			await sim(1.4, func(t: float):
				halte(v, 0.0); var g := gier(); if absf(g) > end * 0.08 or absf(b.st.lean) > 0.06: o.t = 9.0
				elif o.t > 8.0: o.t = t + 1.0 / HZ
				if t > 0.4: o.um = maxf(o.um, absf(g)); o.lean = maxf(o.lean, absf(b.st.lean))
				return b.st.crashed)
			tl = o.t
			# Wechsel links -> rechts
			await sim(1.0, func(_t): halte(v, -1.0); return false); var tw := await sim(1.5, func(_t): halte(v, 1.0); return gier() > end * 0.9)
			ok("%s %.0f km/h" % [n, v], t60 <= 0.22 and t90 <= 0.45 and hoch <= (0.09 if v < 20.0 else 0.08) and falsch > -0.03 and tl <= 0.40 and o.um < end * 0.08 and tw <= 0.65 and not b.st.crashed,
				"60 %% nach %.2f s, 90 %% nach %.2f s, Ueberschwingen %.1f %%, gerade nach %.2f s (Rest %.1f %%, %.1f°), Wechsel %.2f s, %.0f°/s, Schraeglage %.0f°" % [t60, t90, hoch * 100, tl, o.um / end * 100, deg(o.lean), tw, deg(end), deg(b.st.lean)])

func t_radius() -> void:
	var soll := {10: 3.5, 20: 6.5, 30: 11.0, 45: 22.0, 60: 38.0, 80: 75.0}
	for x: Array in satz():
		var n := bau(x); var info := ""; var gut := true; var vor := 0.0
		for v: int in soll:
			if v > (80 if x[1] != "serie" else 60): continue
			await fahr(v); await sim(1.2, func(_t): halte(v, 1.0); return false); var s := {w = 0.0, r = 0.0}
			await sim(1.0, func(_t): halte(v, 1.0); s.w += Vector2(b._v.x, b._v.z).length() / HZ; s.r += gier() / HZ; return b.st.crashed)
			var r: float = s.w / maxf(s.r, 0.001) * pow(v / 3.6 * 1.0 / maxf(s.w, 0.1), 2.0 if v > 30 else 1.0); gut = gut and r <= soll[v] and r > vor and not b.st.crashed; vor = r; info += "%d: %.1f m  " % [v, r]
		ok(n + " engster Kreis", gut, info)

## Kurz antippen aendert die Richtung nur wenig, und zwar genau nach der Seite, die man drueckt
func t_tipper() -> void:
	for x: Array in satz():
		var n := bau(x); var info := ""; var gut := true
		for v: float in [20.0, 50.0, 80.0]:                         # Vorgabe 0.2.1: 80 ms antippen = 2 bis 4 Grad bei 50 km/h
			await fahr(v); var a := kurs(); await sim(1.5, func(t: float): halte(v, 1.0 if t < 0.079 else 0.0); return false)
			var d := deg(kurs() - a); info += "%.0f km/h %.1f°  " % [v, d]; gut = gut and d > 1.0 and d < 9.0 and (v != 50.0 or d >= 2.0 and d <= 4.0)
		ok(n + " tippt fein", gut, info)

func t_gerade10() -> void:
	for x: Array in satz():
		var n := bau(x); var info := ""; var gut := true
		for v: float in [20.0, 50.0, 90.0]:
			if v > 60.0 and x[1] == "serie": v = 60.0
			await fahr(v, 0.0, 3000.0); var p0 := Vector2(b._x.x, b._x.z); var dir := Vector2(b._v.x, b._v.z).normalized(); var m := [0.0]
			await sim(10.0, func(_t): halte(v); m[0] = maxf(m[0], absf((Vector2(b._x.x, b._x.z) - p0).cross(dir))); return b.st.crashed)
			info += "%.0f km/h %.3f m  " % [v, m[0]]; gut = gut and m[0] <= 0.25 and not b.st.crashed
		ok(n + " faehrt geradeaus", gut, info)

func t_rangieren() -> void:
	for x: Array in satz():
		var n := bau(x); await place(0, 0); var a := b.global_position; var g := [0.0]
		await sim(2.0, func(_t): b.drive = {lenk = 1.0}; g[0] += gier() / HZ; return false); var weg := a.distance_to(b.global_position)
		await place(0, 0); var s := [0.0, 0.0]; await sim(2.5, func(t: float): b.drive = {gas = 1.0 if t < 0.35 or b._v.length() < 1.6 else 0.0, lenk = -1.0}; s[0] += gier() / HZ; s[1] = maxf(s[1], absf(b.st.lean)); return false)
		await place(0, 0); var r := [0.0]; await sim(2.5, func(_t): b.drive = {bremse = 1.0, lenk = 1.0}; r[0] += gier() / HZ; return false)
		ok(n + " rangiert leicht", deg(g[0]) > 60.0 and weg < 1.0 and deg(s[0]) < -80.0 and not b.st.crashed and deg(r[0]) < -15.0, "im Stand %.0f° in 2 s (Versatz %.2f m), mit etwas Gas %.0f° in 2,5 s (Neigung %.0f°), rueckwaerts %.0f°" % [deg(g[0]), weg, deg(s[0]), deg(s[1]), deg(r[0])])

## 15 % bergab, bergauf, quer: voller Einschlag, Bremse, Gas. Nie umfallen, nie Kurs verlieren
func t_hang15() -> void:
	var platte := _box(Vector3(400, 2, 1600), Vector3(2600, 300, 0), Vector3(atan(0.15), 0, 0)); var hy := func(z: float) -> float: return 300.0 - z * sin(atan(0.15)) / cos(atan(0.15)) + 1.0 / cos(atan(0.15))
	for x: Array in satz():
		var n := bau(x); var gut := true; var info := ""
		for f: Array in [["bergab", PI, -300.0], ["bergauf", 0.0, 300.0], ["quer", PI * 0.5, 0.0]]:
			var sch := 0.0; var g := true
			for v: float in [12.0, 30.0, 50.0]:
				await fahr(v, 2600.0, f[2], f[1], hy.call(f[2]))
				await sim(2.2, func(_t): halte(v, 1.0); return b.st.crashed); g = g and not b.st.crashed
				await sim(1.6, func(_t): b.drive = {lenk = -1.0, bremse = 1.0}; return b.st.crashed); g = g and not b.st.crashed
				await fahr(v, 2600.0, f[2], f[1], hy.call(f[2])); var p0 := Vector2(b._x.x, b._x.z); var dir := Vector2(b._v.x, b._v.z).normalized()
				await sim(4.0, func(_t): halte(v); return b.st.crashed); sch = maxf(sch, absf((Vector2(b._x.x, b._x.z) - p0).cross(dir)))
			gut = gut and g and sch < 0.35; info += "%s %s, geradeaus %.2f m  " % [f[0], "ok" if g else ("STURZ " + str(b.crash.reason)), sch]
		ok(n + " am Hang 15 %", gut, info)
	platte.queue_free()

## Vollgas, Bremse und Schalten mitten in der Kurve: Radius und Schraeglage aendern sich ruhig, kein Sturz
func t_gas_bremse() -> void:
	for x: Array in satz():
		var n := bau(x); var gut := true; var info := ""
		for w: Array in [["Vollgas", {gas = 1.0, lenk = 1.0}], ["Bremse", {bremse = 1.0, lenk = 1.0}], ["Vorderbremse", {vorn = 1.0, lenk = 1.0}], ["Gas weg", {gas = 0.0, lenk = 1.0}]]:
			await fahr(45.0); await sim(1.0, func(_t): halte(45.0, 1.0); return false); var o := {ruck = 0.0, l = b.st.lean, um = 0.0, z = 0.0}
			await sim(1.2, func(_t): b.drive = w[1]; o.ruck = maxf(o.ruck, absf(b.st.lean - o.l) * HZ if b.st.speed > 3.0 else 0.0); o.l = b.st.lean; o.um = minf(o.um, gier()); o.z = maxf(o.z, absf(b.wr.vs)); return b.st.crashed)
			gut = gut and not b.st.crashed and deg(o.ruck) < 140.0 and o.um > -0.05; info += "%s: rollt hoechstens %.0f°/s, quer %.1f m/s%s  " % [w[0], deg(o.ruck), o.z, " STURZ" if b.st.crashed else ""]
		ok(n, gut, info)

func t_schlaege() -> void:
	for x: Array in satz():
		var n := bau(x); var gut := true; var info := ""
		for v: float in [15.0, 30.0, 45.0]:                                                      # Bordstein schraeg, 20 Grad
			await place(94.5, -14, -0.35); launch(v / 3.6); var o := {l = 0.0}; await sim(2.2, func(_t): halte(v); o.l = maxf(o.l, absf(b.st.lean)); return b.st.crashed); gut = gut and not b.st.crashed and deg(o.l) < 16.0; info += "Kante %.0f km/h %.0f°%s  " % [v, deg(o.l), " STURZ" if b.st.crashed else ""]
		await fahr(40.0); b.add_impulse(Vector3(1.6, 0, 0)); b._dw += Vector3(0, 0.8, 2.0); var r := {l = 0.0}; await sim(1.5, func(_t): halte(40.0); r.l = maxf(r.l, absf(b.st.lean)); return b.st.crashed)
		gut = gut and not b.st.crashed and absf(b.st.lean) < 0.03; ok(n, gut, info + "Rempler %.0f°, danach %.1f°" % [deg(r.l), deg(b.st.lean)])

## Loses Zeug auf der Strasse (3 bis 15 kg, 25 bis 70 cm hoch): fliegt weg, das Moped faehrt geradeaus weiter
func t_kisten() -> void:
	for x: Array in satz().slice(0, 2):
		var n := bau(x); var gut := true; var nick := 0.0; var lang := 0.0; var kurz := 99.0
		for masse: float in [3.0, 6.0, 15.0]:
			for hoch: float in [0.25, 0.4, 0.7]:
				for v: float in [15.0, 35.0, 60.0]:
					var k := RigidBody3D.new(); var c := CollisionShape3D.new(); var q := BoxShape3D.new(); q.size = Vector3(0.4, hoch, 0.4); c.shape = q; k.add_child(c); k.mass = masse; k.collision_layer = 4; k.position = Vector3(20.1, hoch * 0.5 + 0.01, -7); world.add_child(k)
					await place(20, 0); launch(v / 3.6); await sim(2.0, func(_t): b.drive = {gas = 0.4}; nick = maxf(nick, maxf(absf(b.st.pitch), absf(b.st.lean))); return b.st.crashed)
					gut = gut and not b.st.crashed; lang = maxf(lang, absf(b.global_position.x - 20.0)); kurz = minf(kurz, k.position.distance_to(Vector3(20.1, 0.2, -7))); k.queue_free()
		ok(n, gut and deg(nick) < 8.0 and kurz > 2.0 and lang < 0.6, "27 Kisten: kippt hoechstens %.0f°, Kiste fliegt mindestens %.0f m, Moped weicht %.2f m ab" % [deg(nick), kurz, lang])

## Wild links-rechts druecken (0,05 bis 0,6 s je Taste): das Moped folgt, hebt nicht ab, wird nicht schneller, faellt nicht
func t_zappeln() -> void:      ## Der 90er hebt im 1. Gang schon mit Gas allein: da darf das Vorderrad einen Moment laenger oben sein
	for x: Array in satz():
		var n := bau(x); var gut := true; var info := ""; var zufall := RandomNumberGenerator.new(); zufall.seed = 7
		for v: float in [15.0, 30.0, 45.0, 60.0]:
			await fahr(v, 0.0, 3000.0); var o := {l = 0.0, bis = 0.0, luft = 0.0, vmax = 0.0, lean = 0.0}
			await sim(12.0, func(t: float):
				if t >= o.bis: o.bis = t + zufall.randf_range(0.05, 0.6); o.l = [-1.0, 0.0, 1.0][zufall.randi_range(0, 2)]
				halte(v, o.l); o.luft = maxf(o.luft, maxf(b._front_t, b._rear_t)); o.vmax = maxf(o.vmax, b.st.speed * 3.6); o.lean = maxf(o.lean, absf(b.st.lean)); return b.st.crashed)
			gut = gut and not b.st.crashed and o.luft < (0.15 if str(x[1]) != "serie" and v < 20.0 else 0.10) and o.vmax < v + 5.0; info += "%.0f km/h: Rad hoechstens %.2f s in der Luft, bis %.0f km/h, %.0f°%s  " % [v, o.luft, o.vmax, deg(o.lean), " STURZ" if b.st.crashed else ""]
		ok(n, gut, info)

## Rechenzeit des Mopeds je Physik-Takt (nur bike.gd + engine.gd + crash.gd), kleinster von fuenf Bloecken
func t_kosten() -> void:
	for x: Array in [["s51", "serie"], ["s51", "ende"]]:
		var n := bau(x); await fahr(45.0); var best := 1e9
		for k in 5:
			b.messen = true; b.mess_us = 0; b.mess_n = 0; await sim(2.0, func(t: float): halte(45.0, signf(sin(t * 3.0))); return false); best = minf(best, float(b.mess_us) / maxi(b.mess_n, 1)); b.messen = false
		ok("%s Rechenzeit" % n, best < 450.0, "%.0f µs je Takt, %d Takte/s = %.1f ms je Sekunde" % [best, int(HZ), best * HZ / 1000.0])
