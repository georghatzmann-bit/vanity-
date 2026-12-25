extends "res://dev/test_physik.gd"
## Schneller Pruefstand fuer Lenken und Bremsen (ohne Grafik, unter 60 s). Tasten nur an/aus. Zeigt Verlaeufe als Zahlenreihen, je 50 ms ein Wert. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/pruef_lenken.gd -- [--only=halten,tipp,wechsel,radius,kurve_bremse,bremsen,boden,wand] [--moped=s51,eride]
const ALLE := ["s51", "sr50", "s50", "schwalbe", "star", "s51e", "habicht", "beta", "eride"]
## Soll aus der Vorgabe: Tempo km/h -> groesster erlaubter Radius (m) bei voll gehaltener Taste
const RADIUS := {10: 2.6, 20: 3.6, 30: 5.2, 40: 8.5, 50: 13.0, 70: 28.0, 100: 62.0}
func liste() -> Array: return ["halten", "tipp", "wechsel", "radius", "kurve_bremse", "bremsen", "boden", "wand"]
func mopeds(vorgabe: Array) -> Array: return Array(str(args.moped).split(",")) if args.has("moped") else vorgabe

func rein(id: String, teile := {}) -> void:
	var c: Dictionary = game.stock_config(id); for k in teile: c.parts[k] = teile[k]
	var hi := float(str(args.get("assist", "0.6"))); game.settings.assist = hi; game.settings.auto_shift = true; game.settings.kupplung_echt = false; b.setup(c); b.assist = hi; b.motor.auto = true
## Tempo festhalten, ohne dass Motor oder Bremse mitreden (nur Pruefstand): kein Gas, der Schub kommt von aussen
func fest(v: float, lenk := 0.0, mehr := {}) -> void:
	b.drive = {lenk = lenk, gas = 0.05}; b.drive.merge(mehr, true); var X: Vector3 = b._B.x; var f := Vector3.UP.cross(X).normalized()
	b._dv += f * clampf((v / 3.6 - b._v.dot(f)) * 0.25, -0.3, 0.3)
func los(v: float, x := 0.0, z := 0.0, yaw := 0.0) -> void:
	await place(x, z, yaw); launch(v / 3.6); await sim(0.6, func(_t): fest(v); return false)
func gier() -> float: var X: Vector3 = b._B.x; return -b._w.dot(X.cross(Vector3.UP.cross(X).normalized())) / maxf(cos(b.st.lean), 0.3)
func kurs() -> float: return atan2(b._v.x, -b._v.z)
func reihe(n: String, w: PackedFloat32Array, k := 1.0, form := "%5.1f") -> void:
	var s := ""; for i in range(0, w.size(), roundi(HZ * 0.05)): s += form % (w[i] * k) + " "
	print("      %-9s %s" % [n, s])

## Taste halten und wieder loslassen: Gierrate, Schraeglage, Befehl. Verzug = Takte bis zur ersten sichtbaren Aenderung (0,3 Grad)
func t_halten() -> void:
	for id: String in mopeds(["s51"]):
		for v: float in [20.0, 30.0, 50.0, 80.0]:
			rein(id); await los(v); var g := PackedFloat32Array(); var l := PackedFloat32Array(); var r := PackedFloat32Array(); var c := PackedFloat32Array(); var erst := [0]
			await sim(1.0, func(_t): fest(v, 1.0); g.append(gier()); l.append(b.st.lean); c.append(b._in_steer); if erst[0] == 0 and absf(deg(b.st.lean)) > 0.6: erst[0] = g.size(); return false)
			await sim(0.6, func(_t): fest(v); g.append(gier()); l.append(b.st.lean); c.append(b._in_steer); return false)
			var h := int(HZ); var voll := g[h - 1]; var t90 := 0; var l90 := 0
			for i in h: if t90 == 0 and g[i] > voll * 0.9: t90 = i
			for i in h: if l90 == 0 and l[i] > l[h - 1] * 0.9: l90 = i
			var weg := h; var lweg := h
			for i in range(h, g.size()): if absf(g[i]) > voll * 0.08: weg = i
			for i in range(h, g.size()): if absf(l[i]) > l[h - 1] * 0.08: lweg = i
			var ueber := 0.0; for i in h: ueber = maxf(ueber, l[i] / l[h - 1] - 1.0)
			var nach := 0.0; for i in range(h, g.size()): nach = minf(nach, l[i])
			ok("%s %.0f km/h" % [id, v], t90 / HZ < 0.36 and l90 / HZ < 0.36 and (weg - h) / HZ < 0.27 and ueber < 0.03 and deg(nach) > -1.0, "sichtbar nach %d Takten, Kurve 90 %% nach %.2f s, Schraeglage 90 %% nach %.2f s (%.0f°), gerade nach %.2f s, aufrecht %.2f s, schwingt %.1f %% / %.1f°" % [erst[0], t90 / HZ, l90 / HZ, deg(l[h - 1]), (weg - h) / HZ, (lweg - h) / HZ, ueber * 100, deg(nach)])
			reihe("Gier °/s", g, 57.2958, "%5.0f"); reihe("schraeg °", l, 57.2958, "%5.1f"); reihe("Befehl", c, 1.0, "%5.2f")

func t_tipp() -> void:
	for id: String in mopeds(["s51", "eride"]):
		var o := ""; var gut := true
		for v: float in [20.0, 30.0, 50.0, 80.0]:
			for ms: float in [0.08, 0.15, 0.25]:
				rein(id); await los(v); var a := kurs(); await sim(1.0, func(t): fest(v, 1.0 if t < ms - 0.001 else 0.0); return false)
				var d := deg(kurs() - a); o += "%.0f/%.0f ms: %.1f°  " % [v, ms * 1000, d]; if v == 50.0 and ms == 0.08: gut = gut and d >= 2.0 and d <= 4.0
		ok(id + " Tipper", gut, o)

func t_wechsel() -> void:
	for id: String in mopeds(["s51", "schwalbe", "eride"]):
		for v: float in [30.0, 50.0, 80.0]:
			rein(id); await los(v); await sim(1.0, func(_t): fest(v, -1.0); return false); var l := PackedFloat32Array(); var g := PackedFloat32Array(); var o := {t = 0.0, luft = 0.0}; var ende: float = -b.st.lean
			await sim(0.8, func(t): fest(v, 1.0); l.append(b.st.lean); g.append(gier()); o.luft = maxf(o.luft, maxf(b._front_t, b._rear_t)); if o.t == 0.0 and b.st.lean > ende * 0.92: o.t = t; return false)
			var mx := 0.0; for x in l: mx = maxf(mx, x)
			ok("%s %.0f km/h" % [id, v], o.t > 0.0 and o.t < 0.56 and mx < ende * 1.04, "voll links nach voll rechts in %.2f s, groesste Schraeglage %.1f° (%.1f°), Rad in der Luft %.2f s" % [o.t, deg(mx), deg(ende), o.luft]); reihe("schraeg °", l, 57.2958, "%5.1f"); reihe("Gier °/s", g, 57.2958, "%5.0f")

func _kreis(v: float, sek := 0.7) -> Dictionary:                     ## fester Kreis: Radius aus Weg / Richtungsaenderung
	var s := {w = 0.0, a = 0.0, vs = 0.0, l = 0.0}; await sim(0.9, func(_t): fest(v, 1.0); return b.st.crashed); var k := [kurs()]
	await sim(sek, func(_t): fest(v, 1.0); s.w += Vector2(b._v.x, b._v.z).length() / HZ; s.a += gier() / HZ; s.vs = maxf(s.vs, absf(b.wr.vs)); return b.st.crashed)
	s.r = s.w / maxf(absf(s.a), 0.001); s.l = b.st.lean; s.v = s.w / sek * 3.6; return s
func t_radius() -> void:
	for id: String in mopeds(ALLE):
		var o := ""; var gut := true
		for v: int in RADIUS:
			rein(id); await los(v); var s := await _kreis(v); o += "%d: %.1f m (%.0f°)  " % [v, s.r, deg(s.l)]; if not (s.r <= RADIUS[v] * 1.02 and not b.st.crashed): gut = false; o += "ZU WEIT  "
		ok(id, gut, o)

## S in der Kurve: engere Linie bei gleichem Tempo, dazu gute Verzoegerung. Vollgas: hoechstens 10 % weiter
func t_kurve_bremse() -> void:
	for id: String in mopeds(["s51", "eride", "beta"]):
		for v: float in [30.0, 50.0]:
			for w: Array in [["nur lenken", {}], ["S", {bremse = 1.0}], ["Vollgas", {gas = 1.0}]]:
				rein(id); await los(v); await sim(0.9, func(_t): fest(v, 1.0); return b.st.crashed); var k := PackedFloat32Array(); var ge := PackedFloat32Array(); var l := PackedFloat32Array(); var vor := [0.0]; vor[0] = b._v.length()
				await sim(0.8, func(_t):
					b.drive = {lenk = 1.0, gas = 0.05}; b.drive.merge(w[1], true)
					if w[0] == "nur lenken": fest(v, 1.0)
					var tv := Vector2(b._v.x, b._v.z).length(); ge.append(tv * 3.6); k.append(tv / maxf(gier(), 0.01)); l.append(b.st.lean); return b.st.crashed or tv < 1.5)
				# Radius, den dasselbe Tempo ohne Bremse/Gas haette: aus der Vorgabe-Kurve des Mopeds selbst
				if k.is_empty(): print("   ", id, " ", w[0], " leer ", b.crash.reason); continue
				var i := mini(int(HZ * 0.3), k.size() - 1); var ohne: float = ge[i] / 3.6 / b._gier_max(ge[i] / 3.6, minf(b.wf.mu, b.wr.mu), 0.0); print("   %-9s %.0f km/h %-10s nach 0,3 s: %.0f km/h, Radius %.1f m, ohne Taste waeren es %.1f m (%+.0f %%), Verzoegerung %.1f m/s²%s" % [id, v, w[0], ge[i], k[i], ohne, (k[i] / ohne - 1.0) * 100.0, (vor[0] - ge[i] / 3.6) / ((i + 1) / HZ), "  STURZ " + b.crash.reason if b.st.crashed else ""])
				if args.has("laut"): reihe("km/h", ge, 1.0, "%5.1f"); reihe("Radius m", k, 1.0, "%5.1f"); reihe("schraeg °", l, 57.2958, "%5.1f")

func t_bremsen() -> void:
	var nass := 1.0 if args.has("nass") else 0.0
	for id: String in mopeds(ALLE):
		var stufen := [""]; var st: String = game.stock_config(id).parts.get("bremsen", "")
		for p in game.catalog.parts: if p.slot == "bremsen" and id in p.fits and p.id != st: stufen.append(p.id)
		for s: String in stufen:
			rein(id, {bremsen = s} if s != "" else {}); await los(50.0); var a := b.global_position; var g := PackedFloat32Array(); var o := {n = 0.0, luft = 0.0}
			var v0: float = b._v.length(); await sim(6.0, func(_t): b.drive = {bremse = 1.0}; b.wet = nass; b._env_t = 1.0; g.append(b._v.length() * 3.6); o.n = minf(o.n, b.st.pitch); o.luft = maxf(o.luft, b._rear_t); return b._v.length() < 0.25)
			var d := b.global_position.distance_to(a) * pow(13.889 / v0, 2.0); var i0 := int(HZ * 0.15); var i1 := mini(i0 + int(HZ * 0.6), g.size() - 1); var ve := (g[i0] - g[i1]) / 3.6 / ((i1 - i0) / HZ)
			print("   %-9s %-14s Bremsweg aus 50: %5.1f m, %.2f s, packt mit %.1f m/s², Nase %.1f°, Hinterrad in der Luft %.2f s, seitlich %.2f m, Werkstatt sagt %.1f m%s" % [id, s if s != "" else "Serie", d, g.size() / HZ, ve, deg(o.n), o.luft, absf(b.global_position.x - a.x), float(load("res://scripts/bike/dyno.gd").stats(b.cfg).bremsweg50), "  STURZ" if b.st.crashed else ""]); if args.has("laut"): reihe("km/h", g, 1.0, "%5.1f")

## Anderer Untergrund: Radius bei 40 km/h im Verhaeltnis zu trockenem Asphalt
func t_boden() -> void:
	var platten := {cobble = 4000.0, gravel = 6000.0, grass = 8000.0}
	for s in platten: _box(Vector3(900, 2, 900), Vector3(platten[s], -1, 0), Vector3.ZERO, s)
	for id: String in mopeds(["s51", "eride"]):
		var basis_r := 0.0; var o := ""
		for s in ["asphalt", "nass", "cobble", "gravel", "grass"]:
			rein(id); await place(platten.get(s, 0.0), 0); b.wet = 1.0 if s == "nass" else 0.0; launch(40 / 3.6); var nass := func() -> void: if s == "nass": b.wet = 1.0; b._env_t = 1.0
			await sim(0.6, func(_t): nass.call(); fest(40.0); return false); await sim(0.9, func(_t): nass.call(); fest(40.0, 1.0); return b.st.crashed)
			var w := {w = 0.0, a = 0.0, vs = 0.0}; var k := [kurs()]; await sim(0.7, func(_t): nass.call(); fest(40.0, 1.0); w.w += b._v.length() / HZ; w.a += gier() / HZ; w.vs = maxf(w.vs, absf(b.wr.vs)); return b.st.crashed)
			var r: float = w.w / maxf(absf(w.a), 0.001); if s == "asphalt": basis_r = r
			o += "%s %.1f m (Halt %.0f %%, quer %.1f m/s)%s  " % [s, r, basis_r / r * 100.0, w.vs, " STURZ" if b.st.crashed else ""]
		print("   ", id, " ", o)

## Hauswand flach getroffen, Bordstein flach getroffen: abprallen und weiterfahren
func t_wand() -> void:
	var wand := _box(Vector3(0.6, 4, 400), Vector3(1000.3, 2, 0)); var kante := _box(Vector3(60, 0.12, 400), Vector3(1230, 0.06, 0))
	for id: String in mopeds(["s51", "eride"]):
		for x: Array in [["Wand", 1000.0], ["Bordstein", 1200.0]]:
			for v: float in [30.0, 50.0]:
				var o := "%s %s %.0f km/h: " % [id, x[0], v]
				for gr: float in [5.0, 10.0, 20.0, 30.0, 45.0]:
					rein(id); var y := -deg_to_rad(gr); await place(float(x[1]) - 0.6 - v / 3.6 * 0.5 * sin(-y), 30.0, y); launch(v / 3.6); var m := {v = 99.0, l = 0.0, g = 0.0, alt = v}
					# Taste zeigt erst 0,4 s auf die Wand, dann 0,3 s von ihr weg
					await sim(1.6, func(t): b.drive = {gas = 0.35, lenk = 0.0 if t < 0.2 or t > 0.9 else (1.0 if t < 0.6 else -1.0)}; var tv := Vector2(b._v.x, b._v.z).length() * 3.6; m.g = maxf(m.g, m.alt - tv); m.alt = tv; m.v = minf(m.v, tv); m.l = maxf(m.l, absf(b.st.lean)); if args.has("laut"): print("   %.2f  %.1f km/h  x %+.2f hoch %.2f  zeigt %.0f° faehrt %.0f°  schraeg %.0f° (%s) ob %d Nv %.0f" % [t, tv, b.global_position.x - x[1], b.global_position.y, -deg(b.global_rotation.y), deg(kurs()), deg(b.st.lean), b.crash._touch > 0.14, b.wf.ob, b.wf.N]); return b.st.crashed)
					o += "%.0f° -> %s  " % [gr, "STURZ (%s)" % b.crash.reason if b.st.crashed else "weiter, langsamstens %.0f, am Ende %.0f km/h, x %+.1f m, zeigt %.0f°" % [m.v, m.alt, b.global_position.x - x[1], -deg(b.global_rotation.y)]]
				print("   ", o)
	for w: Node in [wand, kante]: w.queue_free()

## Nur zum Nachsehen: --only=langsam --v=10
func t_langsam() -> void:
	var v := float(str(args.get("v", "10"))); var id: String = mopeds(["s51"])[0]; rein(id); await los(v)
	var r := {gier = PackedFloat32Array(), soll = PackedFloat32Array(), schraeg = PackedFloat32Array(), v = PackedFloat32Array(), quer_h = PackedFloat32Array(), quer_v = PackedFloat32Array(), lenker = PackedFloat32Array(), schwimm = PackedFloat32Array(), nv = PackedFloat32Array(), nh = PackedFloat32Array(), fyv = PackedFloat32Array(), fyh = PackedFloat32Array(), kurs = PackedFloat32Array()}
	await sim(1.6, func(t): fest(v, 1.0 if t < 1.0 else 0.0); r.gier.append(deg(gier())); r.soll.append(deg(b._rz)); r.schraeg.append(deg(b.st.lean)); r.v.append(kmh()); r.quer_h.append(b.wr.vs); r.quer_v.append(b.wf.vs); r.lenker.append(deg(b._steer)); r.nv.append(b.wf.N); r.nh.append(b.wr.N); r.fyv.append(b.wf.Fy); r.fyh.append(b.wr.Fy); r.kurs.append(deg(kurs())); var fl: Vector3 = -b._B.z; r.schwimm.append(deg(wrapf(kurs() - atan2(fl.x, -fl.z), -PI, PI))); return false)
	for k: String in r: reihe(k, r[k], 1.0, "%5.0f" if k in ["nv", "nh", "fyv", "fyh", "gier", "soll"] else ("%5.1f" if not k.begins_with("quer") else "%5.2f"))
## Nur zum Nachsehen: --only=halt --moped=eride --teil=er_bre_260: jeder Takt der Bremsung
func t_halt() -> void:
	var id: String = mopeds(["eride"])[0]; rein(id, {bremsen = args.teil} if args.has("teil") else {}); await los(float(str(args.get("v", "50"))))
	await sim(3.2, func(t): b.drive = {bremse = 1.0}; var fl: Vector3 = Vector3.UP.cross(b._B.x).normalized(); print("%.3f  vor %6.2f km/h  hoch %5.2f m/s  Nase %5.1f°  Nv %5.0f Nh %5.0f  Fx %6.0f %6.0f  tb %4.0f %4.0f  Rad %6.2f %6.2f  sv %.3f sh %.3f bk %5.0f" % [t, b._v.dot(fl) * 3.6, b._v.y, deg(b.st.pitch), b.wf.N, b.wr.N, b.wf.Fx, b.wr.Fx, b.wf.tb, b.wr.tb, b.wf.w * b.wf.R * 3.6, b.wr.w * b.wr.R * 3.6, b.wf.s, b.wr.s, b._bk]); return false)
## Nur zum Nachsehen: --only=anstoss --wo=Bordstein --v=50 --gr=20 --moped=eride: jeder Takt der Anfahrt aus t_wand
func t_anstoss() -> void:
	var wx := 1200.0 if args.get("wo", "Bordstein") == "Bordstein" else 1000.0; _box(Vector3(0.6, 4, 400), Vector3(1000.3, 2, 0)); _box(Vector3(60, 0.12, 400), Vector3(1230, 0.06, 0)); var v := float(str(args.get("v", "50"))); var id: String = mopeds(["eride"])[0]
	rein(id); var y := -deg_to_rad(float(str(args.get("gr", "20")))); await place(wx - 0.6 - v / 3.6 * 0.5 * sin(-y), 30.0, y); launch(v / 3.6)
	await sim(1.6, func(t):
		b.drive = {gas = 0.35, lenk = 0.0 if args.has("gerade") or t < 0.2 or t > 0.9 else (1.0 if t < 0.6 else -1.0)}
		print("%.3f x %.2f %.0f km/h hoch %.2f vy %.2f | Lean %.0f Nase %.0f Roll %.1f Gier %.1f | Rad ob %d%s %d%s N %.0f %.0f s %.3f %.3f quer %.1f %.1f | trifft %s Schlag %.1f %s" % [t, b.global_position.x - wx, b.st.speed * 3.6, b.global_position.y, b._v.y, deg(b.st.lean), deg(b.st.pitch), b._w.dot(Vector3.UP.cross(b._B.x).normalized()), b._w.y, b.wf.ob, "S" if b.wf.stufe else "", b.wr.ob, "S" if b.wr.stufe else "", b.wf.N, b.wr.N, b.wf.s, b.wr.s, b.wf.vs, b.wr.vs, b.get_contact_count(), b.crash.last_impact, b.crash.reason if b.st.crashed else ""]); return b.st.crashed)

## Zum Nachsehen: voll in der Kurve voll bremsen, jeder Takt einzeln (--only=kbremse --moped=eride --v=45)
func t_kbremse() -> void:
	for id: String in mopeds(ALLE):
		var v := float(str(args.get("v", "45"))); rein(id); await los(v); await sim(1.0, func(_t): fest(v, 1.0); return false)
		await sim(1.6, func(t):
			b.drive = {vorn = 1.0, lenk = 1.0} if args.has("vorn") else {bremse = 1.0, lenk = 1.0}
			print("   %.3f %5.1f km/h Lean %5.1f soll %5.1f Roll %6.1f Gier %5.2f soll %5.2f Lenk %5.1f | N %5.0f %5.0f quer %5.2f %5.2f schlupf %5.2f %5.2f gef %.2f hoch %.3f vy %.2f" % [t, b.st.speed * 3.6, deg(b.st.lean), deg(b._phi_t), deg(b._phi_td), gier(), b._rz, deg(b.st.steer), b.wf.N, b.wr.N, b.wf.vs, b.wr.vs, b.wf.slip, b.wr.slip, b._fuehrt, b.global_position.y, b._v.y]); return b.st.crashed)
