extends "res://dev/test_physik.gd"
## Sonderfaelle der Lenkung als Zahlen (ohne Grafik, freie Flaeche, also ohne Strassenblick): godot --headless --fixed-fps 60 --path . --script res://dev/lenk_sonder.gd -- [--moped=s51,beta] [--only=stand,zittern]
const ALLE := ["s51", "schwalbe", "beta", "eride", "jet", "ninja", "r125"]
func liste() -> Array: return ["stand", "zittern", "gross", "gasbremse", "pad", "drift", "boden", "nass", "wheelie", "arten"]
func mopeds() -> Array: return Array(str(args.moped).split(",")) if args.has("moped") else ALLE
func rein(id: String, art := "normal") -> void: game.settings["lenkung"] = art; mount("serie", id)
func gier() -> float: var X: Vector3 = b._B.x; return -b._w.dot(X.cross(Vector3.UP.cross(X).normalized())) / maxf(cos(b.st.lean), 0.3)
func kurs() -> float: return atan2(b._v.x, -b._v.z)
func gasf(v: float) -> float: return clampf((v / 3.6 - b._v.length()) * 0.9 + 0.2, 0.0, 1.0)
func rauf(v: float, x := 0.0, z := 3000.0) -> void:
	await place(x, z); launch(v / 3.6)
	if v < 16.0 and b.motor.gears.size() > 1: b.motor.gear = 1; b.motor.w = v / 3.6 / b.wr.R * b.motor.gears[1]
	await sim(0.6, func(_t): b.drive = {gas = gasf(v)}; return false)
func p95(a: PackedFloat32Array) -> float:
	if a.is_empty(): return 0.0
	var s := PackedFloat32Array(); for x in a: s.append(absf(x))
	s.sort(); return s[int(0.95 * (s.size() - 1))]

## Im Stand dreht nur der Lenker
func t_stand() -> void:
	for id: String in mopeds():
		rein(id); await place(0, 3000); var y0 := kopf(); var o := {l = 0.0, s = 0.0, y = 0.0, w = 0.0}; var p0 := b.global_position
		await sim(3.0, func(t): b.drive = {lenk = 1.0 if t < 1.5 else -1.0}; o.l = maxf(o.l, absf(b.st.lean)); o.s = maxf(o.s, absf(b.st.steer)); o.y = maxf(o.y, absf(wrapf(kopf() - y0, -PI, PI))); return false)
		ok("%s Stand" % id, deg(o.y) < 1.0 and deg(o.s) > 12.0 and deg(o.l) < 7.0 and p0.distance_to(b.global_position) < 0.15, "Lenker %.0f°, dreht %.2f°, neigt %.1f°, rollt %.2f m" % [deg(o.s), deg(o.y), deg(o.l), p0.distance_to(b.global_position)])
func kopf() -> float: var f: Vector3 = -b.global_basis.z; return atan2(f.x, -f.z)

## Langsam: gerade und mit gehaltener Taste. Zittern = Drehrate, die nicht von der Taste kommt (Abweichung vom gleitenden Mittel)
func t_zittern() -> void:
	for id: String in mopeds():
		rein(id); var s := ""; var gut := true
		for v: float in [5.0, 8.0, 12.0, 18.0, 24.0]:
			for u: float in [0.0, 1.0]:
				await rauf(v); var g := PackedFloat32Array(); var l := PackedFloat32Array(); var o := {vm = 99.0}
				await sim(4.0, func(t): b.drive = {gas = gasf(v), lenk = u}; _merk(t > 2.0, g, l, o); return false)
				var zg := _zitter(g); var zl := _zitter(l); gut = gut and zg < 4.0 and zl < 0.6 and not b.st.crashed; s += "%.0f%s %.1f°/s %.2f° (min %.0f)  " % [v, "k" if u else "g", zg, zl, o.vm]
		ok("%s langsam (g gerade, k Kurve): zittert" % id, gut, s)
func _merk(ja: bool, g: PackedFloat32Array, l: PackedFloat32Array, o: Dictionary) -> void:
	if ja: g.append(deg(gier())); l.append(deg(b.st.lean)); o.vm = minf(o.vm, kmh())
func _zitter(a: PackedFloat32Array) -> float:
	var o := PackedFloat32Array()
	for i in range(6, a.size() - 6):
		var m := 0.0; for k in range(-6, 7): m += a[i + k]
		o.append(a[i] - m / 13.0)
	return p95(o)

## Taste halten: kleinster Kreis, Schraeglage, wie lang bis dahin, Nachlauf. 5 bis 100 km/h
func t_gross() -> void:
	for id: String in mopeds():
		rein(id); var s := ""; var gut := true
		for v: float in [10.0, 25.0, 45.0, 70.0, 100.0]:
			await rauf(v); if kmh() < v * 0.85: continue
			var o := {l = 0.0, g = 0.0, r = 0.0}; var l0: float = 0.0
			await sim(2.4, func(_t): b.drive = {gas = 0.15, lenk = 1.0}; b._dv += b._v.normalized() * clampf((v / 3.6 - b._v.length()) * 0.25, -0.3, 0.3); o.r = maxf(o.r, absf(b.st.lean - l0) * HZ); l0 = b.st.lean; return b.st.crashed)
			var k := kurs(); var ge := gier(); var la: float = b.st.lean; var vv: float = b._v.length()
			await sim(1.5, func(_t): b.drive = {gas = 0.15}; b._dv += b._v.normalized() * clampf((v / 3.6 - b._v.length()) * 0.25, -0.3, 0.3); o.g = minf(o.g, b.st.lean); return b.st.crashed)
			gut = gut and not b.st.crashed and deg(o.g) > -1.5; s += "%.0f: %.0f° %.0f°/s R%.1f nach %.0f° gegen %.1f°%s | " % [v, deg(la), deg(ge), vv / maxf(ge, 0.01), deg(wrapf(kurs() - k, -PI, PI)), deg(o.g), " STURZ" if b.st.crashed else ""]
		ok("%s halten" % id, gut, s)

## Gas und Bremse mitten in der Kurve
func t_gasbremse() -> void:
	for id: String in mopeds():
		rein(id); var s := ""; var gut := true
		for v: float in [30.0, 50.0]:
			for was: String in ["gas", "bremse", "zu"]:
				await rauf(v); await sim(0.8, func(_t): b.drive = {gas = gasf(v), lenk = 1.0}; return false)
				var o := {l0 = b.st.lean, lx = 0.0, ln = 9.0, rl = 0.0, g = gier(), k = kurs(), kp = kopf()}; var l0 := {x = b.st.lean}
				await sim(1.2, func(_t): b.drive = {gas = 1.0 if was == "gas" else 0.0, bremse = 1.0 if was == "bremse" else 0.0, lenk = 1.0}; o.lx = maxf(o.lx, b.st.lean); o.ln = minf(o.ln, b.st.lean); o.rl = maxf(o.rl, absf(b.st.lean - l0.x) * HZ); l0.x = b.st.lean; return b.st.crashed)
				gut = gut and not b.st.crashed and deg(o.rl) < 75.0; s += "%.0f %s: %.0f>%.0f..%.0f° roll %.0f, dreht %.0f° bei %.0f km/h%s | " % [v, was, deg(o.l0), deg(o.ln), deg(o.lx), deg(o.rl), deg(wrapf(kopf() - o.kp, -PI, PI)), kmh(), " STURZ" if b.st.crashed else ""]
		ok("%s Kurve" % id, gut, s)

## Stick halb: halbe Kurve, bleibt stehen
func t_pad() -> void:
	for id: String in mopeds().slice(0, 2):
		rein(id); var s := ""; var gut := true
		for v: float in [20.0, 45.0]:
			var r := []
			for u: float in [0.25, 0.5, 0.75, 1.0]:
				await rauf(v); await sim(2.5, func(_t): b.drive = {gas = gasf(v), lenk = u}; return false); r.append(deg(b.st.lean)); s += "%.0f/%.2f %.0f° %.0f°/s  " % [v, u, deg(b.st.lean), deg(gier())]
			gut = gut and r[0] > 1.5 and r[1] > r[0] * 1.3 and r[2] > r[1] * 1.15 and r[3] > r[2] * 1.05
		ok("%s Stick" % id, gut, s)

## Handbremse in der Kurve
func t_drift() -> void:
	for id: String in mopeds():
		rein(id); var s := ""; var gut := true
		for v: float in [30.0, 45.0]:
			await rauf(v); await sim(0.9, func(_t): b.drive = {gas = gasf(v), lenk = 1.0}; return false); var g0 := gier(); var o := {g = 0.0, q = 0.0, k = kopf()}
			await sim(0.8, func(_t): b.drive = {lenk = 1.0, hand = 1.0}; o.g = maxf(o.g, gier()); o.q = maxf(o.q, absf(b.wr.vs)); return b.st.crashed)
			var dreh := deg(wrapf(kopf() - o.k, -PI, PI)); await sim(1.6, func(_t): b.drive = {gas = 0.3}; return b.st.crashed)
			gut = gut and not b.st.crashed and (absf(deg(b.st.lean)) < 3.0 or kmh() < 4.0 and absf(deg(b.st.lean)) < 5.0) and o.g > g0; s += "%.0f: %.0f>%.0f°/s, Heck %.1f m/s, dreht %.0f°, danach %.1f°%s | " % [v, deg(g0), deg(o.g), o.q, dreh, deg(b.st.lean), " STURZ" if b.st.crashed else ""]
		ok("%s Handbremse" % id, gut, s)

## Wiese und Feldweg
func t_boden() -> void:
	for id: String in mopeds():
		rein(id); await place(370, -4, 0.0, 0.3); var o := {v = 0.0, l = 0.0}; var l := PackedFloat32Array(); var l0 := {x = 0.0}
		await sim(9.0, func(t): b.drive = {gas = 0.5, lenk = [0.0, 1.0, 0.0, -1.0][int(t / 0.8) % 4]}; o.v = maxf(o.v, kmh()); l.append(deg(b.st.lean - l0.x) * HZ); l0.x = b.st.lean; return b.st.crashed or b.global_position.z < -235)
		ok("%s Wiese" % id, not b.st.crashed, "bis %.0f km/h, Roll 95 %% %.0f°/s, Boden %s" % [o.v, p95(l), b.st.surface_r])

func t_nass() -> void:
	for id: String in mopeds():
		rein(id); var s := ""; var gut := true
		for v: float in [25.0, 45.0]:
			await rauf(v); b.wet = 1.0; var o := {l = 0.0, q = 0.0}
			await sim(2.5, func(_t): b.wet = 1.0; b.drive = {gas = gasf(v), lenk = 1.0}; o.l = maxf(o.l, b.st.lean); o.q = maxf(o.q, absf(b.wr.vs)); return b.st.crashed)
			var g := gier(); var vv: float = b._v.length(); await sim(0.8, func(_t): b.wet = 1.0; b.drive = {bremse = 1.0, lenk = 1.0}; return b.st.crashed)
			gut = gut and not b.st.crashed; s += "%.0f: %.0f° R%.1f, rutscht %.1f m/s%s | " % [v, deg(o.l), vv / maxf(g, 0.01), o.q, " STURZ" if b.st.crashed else ""]
		b.wet = 0.0; ok("%s nass" % id, gut, s)

## Auf dem Hinterrad lenken: ein weiter Bogen, das Rad bleibt oben
func t_wheelie() -> void:
	for id: String in mopeds():
		rein(id); game.settings.assist = 0.6; await place(0, 3000); b.wh_modus = true if "wh_modus" in b else false; launch(20 / 3.6); var o := {t = 0.0, l = 0.0, k = 0.0, p = 0.0}; var an := {t = -1.0}
		await sim(6.0, func(t):
			var oben: bool = b.st.wheelie and deg(b.st.pitch) > 15.0
			if oben and an.t < 0.0: an.t = t; o.k = kurs()
			b.drive = {gas = 1.0, hinten = 1.0, lenk = 1.0 if an.t >= 0.0 and t - an.t > 0.5 else 0.0}
			if an.t >= 0.0: o.l = maxf(o.l, absf(b.st.lean)); o.p = maxf(o.p, b.st.pitch)
			if oben: o.t += 1.0 / HZ
			return b.st.crashed)
		ok("%s Wheelie lenken" % id, not b.st.crashed or b.crash.reason == "ueberschlag", "oben %.1f s, bis %.0f°, schraeg %.0f°, dreht %.0f°%s" % [o.t, deg(o.p), deg(o.l), deg(wrapf(kurs() - o.k, -PI, PI)), " " + str(b.crash.reason) if b.st.crashed else ""])

func t_arten() -> void:
	for art: String in ["ruhig", "normal", "direkt"]:
		rein("s51", art); var s := ""
		for v: float in [25.0, 45.0]:
			for ms: float in [0.1, 0.2, 0.35, 1.0]:
				await rauf(v); var k := kurs(); var o := {l = 0.0}
				await sim(2.4, func(t): b.drive = {gas = gasf(v), lenk = 1.0 if t < ms else 0.0}; o.l = maxf(o.l, b.st.lean); return false); s += "%.0f/%.2fs %.1f° (schraeg %.0f°)  " % [v, ms, deg(wrapf(kurs() - k, -PI, PI)), deg(o.l)]
		ok("Tipper %s" % art, true, s)
	game.settings["lenkung"] = "normal"
