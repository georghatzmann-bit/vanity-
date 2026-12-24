extends "res://dev/test_physik.gd"
## Federung und Landung (ohne Grafik): Fall aus 1 m, 2,5 m und 5 m, im Stand und in Fahrt. Aufruf:
##   cd game && godot --headless --fixed-fps 120 --path . --script res://dev/test_federung.gd -- [--only=landung,ruhe] [--moped=s51,schwalbe] [--spur]
## Gemessen wird: Federweg gegen Anschlag, Rueckprall (wie hoch beide Raeder danach noch einmal abheben), Eindringen in den Boden, Zittern nach 1,5 s.

func liste() -> Array: return ["ruhe", "landung", "getunt", "schlaege"]
func mopeds() -> Array: return Array(str(args.get("moped", "s51,schwalbe,s50,s51e,star,habicht,sr50")).split(","))

## Abstand des tieferen Rads zum Boden (m). < 0: Reifen eingedrueckt
func unten() -> float:
	var u := INF
	for w in [b.wf, b.wr]: u = minf(u, (b._x + b._B * (w.hub + w.ax * w.s - b.com)).y - w.R)
	return u
## Aus der Hoehe h fallen lassen (Raeder h ueber dem Boden), v = Tempo in m/s
func fall_(h: float, v: float) -> Dictionary:
	await place(0.0, 0.0); b.teleport(Vector3.ZERO, 0.0); b._tele_x.origin.y = h; b.global_transform = b._tele_x; await physics_frame
	if v > 0.0: launch(v)
	var o := {sv = 0.0, sh = 0.0, tief = 9.0, hops = 0.0, luft2 = 0.0, vn = 0.0, hoch = 0.0, zit = 0.0, ende = 0.0, sturz = false, nz = 0, ruhig = -1.0}; var m := {unten = false, t = 0.0, alt = 0.0, y0 = 0.0, sp = []}
	await sim(4.0, func(t: float):
		b.drive = {gas = 0.12 if v > 0.0 else 0.0}
		if not m.unten:
			o.vn = maxf(o.vn, -b._v.y); if b.wf.contact or b.wr.contact: m.unten = true; m.t = t
			return b.st.crashed
		var n: float = t - m.t; o.sv = maxf(o.sv, b.wf.s / b.wf.trav); o.sh = maxf(o.sh, b.wr.s / b.wr.trav)
		var u := unten(); o.tief = minf(o.tief, u)
		if not b.wf.contact and not b.wr.contact: o.luft2 += 1 / 120.0; o.hops = maxf(o.hops, u)
		o.hoch = maxf(o.hoch, b._v.y)
		if absf(b._v.y) > 0.10 or absf(b.wf.sd) > 0.20 or absf(b.wr.sd) > 0.20: o.ruhig = n
		if n > 2.0: o.zit = maxf(o.zit, maxf(absf(b._v.y), maxf(absf(b.wf.sd), absf(b.wr.sd))))
		if args.has("spur") and int(t * 120.0) % 4 == 0: m.sp.append("%.2f s  y %.3f  vy %.2f  sv %.0f sh %.0f mm  N %.0f %.0f" % [n, b.global_position.y, b._v.y, b.wf.s * 1000, b.wr.s * 1000, b.wf.N, b.wr.N])
		return b.st.crashed)
	o.sturz = b.st.crashed; for z: String in m.sp.slice(0, 40): print("      ", z)
	return o
func zeile_(o: Dictionary) -> String: return "Aufprall %.1f m/s, Feder vorn %.0f %% hinten %.0f %%, Rueckprall %.2f m (%.2f s Luft, %.1f m/s hoch), tiefster Reifen %.0f mm, ruhig nach %.1f s, Zittern %.3f m/s%s" % [o.vn, o.sv * 100, o.sh * 100, o.hops, o.luft2, o.hoch, o.tief * 1000, o.ruhig, o.zit, ", STURZ " + b.crash.reason if o.sturz else ""]
## Rueckprall: hoechstens rund ein Zehntel der Fallhoehe. Aus 5 m flach auf die Strasse darf es dich auch hinwerfen (crash.gd "landung")
func gut(o: Dictionary, h: float) -> bool: return h >= 5.0 and o.sturz and b.crash.reason == "landung" or not o.sturz and o.sv <= 1.001 and o.sh <= 1.001 and o.hops < 0.08 + 0.085 * h and o.tief > -0.065 - 0.006 * h and o.zit < 0.18 and o.ruhig < 1.6

func t_ruhe() -> void:
	for id: String in mopeds():
		mount("serie", id); await place(0, 0); var o := {z = 0.0, y0 = 9.0, y1 = -9.0}
		await sim(3.0, func(t: float):
			if t > 2.0: o.z = maxf(o.z, maxf(absf(b._v.y), maxf(absf(b.wf.sd), absf(b.wr.sd)))); o.y0 = minf(o.y0, b.global_position.y); o.y1 = maxf(o.y1, b.global_position.y)
			return false)
		ok("Ruhe " + id, o.z < 0.01 and o.y1 - o.y0 < 0.002, "Zittern %.4f m/s, Hoehe schwankt %.2f mm, Federweg vorn %.0f %% hinten %.0f %%" % [o.z, (o.y1 - o.y0) * 1000, b.wf.s / b.wf.trav * 100, b.wr.s / b.wr.trav * 100])

func t_landung() -> void:
	for id: String in mopeds():
		for h: float in [1.0, 2.5, 5.0]:
			for v: float in [0.0, 11.0]: mount("serie", id); var o := await fall_(h, v); ok("%s %.1f m %s" % [id, h, "Stand" if v == 0.0 else "40 km/h"], gut(o, h), zeile_(o))

func t_getunt() -> void:
	for s: String in ["neunz", "ende"]:
		for h: float in [1.0, 2.5, 5.0]: mount(s); var o := await fall_(h, 14.0); ok("%s %.1f m, 50 km/h" % [s, h], gut(o, h), zeile_(o))
	mount("serie"); b.set_passenger(true)
	for h: float in [1.0, 2.5]: var o := await fall_(h, 11.0); ok("zu zweit %.1f m, 40 km/h" % h, gut(o, h), zeile_(o))
	b.set_passenger(false)

## Bordstein und Buckel in Fahrt: der Anschlag darf nicht wie ein Katapult wirken
func t_schlaege() -> void:
	for v: float in [20.0, 35.0, 50.0]:
		mount("serie"); await place(100, -30); launch(v / 3.6); var o := {l = 0.0, h = 0.0, s = 0.0}
		await sim(3.0, func(_t: float):
			b.drive = {gas = 0.3}; o.l = maxf(o.l, b.st.air_time); o.h = maxf(o.h, b.global_position.y); o.s = maxf(o.s, maxf(b.wf.s / b.wf.trav, b.wr.s / b.wr.trav)); return b.st.crashed or b.global_position.z < -78)
		ok("Bordstein 12 cm, %.0f km/h" % v, not b.st.crashed and o.h < 0.12 + 0.30, "hoechstens %.2f m hoch, %.2f s Luft, Feder %.0f %%" % [o.h, o.l, o.s * 100])
