extends "res://dev/test_physik.gd"
## ROLLER (Jetforce): Riemenantrieb, Fliehkraftkupplung, Fahrwerte gegen das Maßblatt (ohne Bild). Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_jet.gd -- [--only=spitze,anfahren] [--verlauf]
const Vario := preload("res://scripts/bike/vario.gd")
const OFFEN := {drossel = "jt_dro_offen"}
func liste() -> Array: return ["werte", "stand", "anfahren", "spitze", "gasweg", "berg", "bremsen_j", "stoppie_j", "kein_gang", "wheelie_j", "zurueck_j"]

func aufbau(teile := {}, hilfe := 0.6) -> void:
	game.settings.assist = hilfe; game.settings.auto_shift = true; game.settings.kupplung_echt = false; game.state.current = "jet"
	var c: Dictionary = game.stock_config("jet"); c.parts.merge(teile, true); game.state.bikes.jet = c
	b.assist = hilfe; b.setup(c); b.assist = hilfe; b.motor.hilfe = hilfe > 0.15; await place(0, 1900); await sim(0.5, func(_t): return false)
func start() -> Dictionary: return game.catalog.bikes.jet.start.klein.parts

## Maßblatt jet_soll.md Abschnitt 6: 45 km/h ab Werk, 78 offen, 107 mit 70 cm³ und 15 PS (je ±4 %)
func t_werte() -> void:
	for x: Array in [["ab Werk", {}, 4.9, 45.0], ["offen", OFFEN, 6.3, 78.0], ["70 cm³", start(), 15.0, 107.0]]:
		var c: Dictionary = game.stock_config("jet"); c.parts.merge(x[1], true); var s := Dyno.stats(c)
		ok("Pruefstand " + str(x[0]), absf(s.ps - x[2]) < 0.35 and absf(s.vmax / x[3] - 1.0) < 0.04 and s.gaenge == 0 and s.stufenlos, "%.1f PS, %.1f Nm, %d km/h, 0-50 %.1f s, %s, %s" % [s.ps, s.nm, s.vmax, s.t50, s.gewicht, Dyno.wheelie_art(c)])

func t_stand() -> void:
	await aufbau(start()); var m := 0.0; for i in 120: await physics_frame; m = maxf(m, kmh())
	ok("steht im Leerlauf ruhig", m < 0.4 and b.motor.running and absf(b.st.rpm - 1700.0) < 250.0, "%.2f km/h, %d/min" % [m, b.st.rpm])
	await sim(3.0, func(_t): b.drive = {bremse = 1.0, gas = 0.0}; return false); ok("geht mit gezogener Bremse nicht aus", b.motor.running and not b.motor.aus)

## Vollgas aus dem Stand: Der Motor springt hoch, die Kupplung greift weich, danach steht die Drehzahl fast still, waehrend das Tempo waechst
func t_anfahren() -> void:
	for x: Array in [["offen", OFFEN, 6300.0, 7500.0, 12.0], ["70 cm³", start(), 9300.0, 10900.0, 5.6]]:
		await aufbau(x[1]); var d := []; var t50 := [99.0]; var ruck := [0.0, 0.0]; var hoch := [0.0]
		await sim(14.0, func(t: float):
			b.drive = {gas = 1.0}; var v := kmh(); hoch[0] = maxf(hoch[0], deg(b.st.pitch))
			if v > 35.0 and v < 60.0: d.append(b.st.rpm)
			if v >= 50.0 and t50[0] > 90.0: t50[0] = t
			ruck[1] = maxf(ruck[1], ruck[0] - v); ruck[0] = maxf(ruck[0], v)
			if args.has("verlauf") and int(t * 60.0) % 15 == 0: print("      %.2f s  %5.1f km/h  %5d/min  i %.2f  nick %.0f" % [t, v, b.st.rpm, b.motor._i, deg(b.st.pitch)])
			return v > 72.0)
		ok("%s: Drehzahl steht fast still von 35 bis 60 km/h" % x[0], d.size() > 5 and d.min() > x[2] and d.max() < x[3], "%d bis %d/min" % [d.min(), d.max()] if d.size() > 0 else "nie so schnell")
		ok("%s: 0 bis 50" % x[0], t50[0] < x[4], "%.1f s, Vorderrad %.0f Grad" % [t50[0], hoch[0]]); ok("%s: kein Ruck, wird nie langsamer" % x[0], ruck[1] < 0.6, "%.2f km/h" % ruck[1])

func t_spitze() -> void:
	for x: Array in [["ab Werk", {}, 45.0], ["offen", OFFEN, 78.0], ["70 cm³", start(), 107.0]]:
		await aufbau(x[1]); await sim(55.0, func(_t): b.drive = {gas = 1.0}; return false); ok("gefahrene Spitze " + str(x[0]), absf(kmh() / x[2] - 1.0) < 0.04, "%.1f km/h (Soll %d), %d/min" % [kmh(), x[2], b.st.rpm])

## Gas weg: Drehzahl faellt weich, schwache Motorbremse, unten trennt die Kupplung und er rollt frei
func t_gasweg() -> void:
	await aufbau(start()); launch(60 / 3.6); await sim(1.0, func(_t): b.drive = {gas = 1.0}; return false); var v0 := kmh(); var n0: float = b.st.rpm; var r := [0.0, 0.0, n0, 0.0]
	await sim(4.0, func(t: float):
		b.drive = {gas = 0.0}; if t < 0.7: r[0] = b.st.rpm
		r[1] = kmh(); r[3] = maxf(r[3], b.st.rpm - r[2]); r[2] = b.st.rpm; return false)
	ok("Gas weg: Ton faellt in 0,6 s", r[0] < n0 * 0.80, "%d -> %d/min" % [n0, r[0]]); ok("Gas weg: rollt aus, statt zu bremsen", v0 - r[1] > 4.0 and v0 - r[1] < 26.0, "%.0f -> %.0f km/h in 4 s" % [v0, r[1]])
	await sim(1.2, func(_t): b.drive = {gas = 1.0}; return false); ok("Gas wieder auf: ist sofort da", b.st.rpm > 8500.0, "%d/min" % b.st.rpm)

## Hang 12 Grad: Auch der Serienroller muss hoch (zur Not mit den Fuessen)
func t_berg() -> void:
	for x: Array in [["ab Werk", {}, 8.0], ["70 cm³", start(), 25.0]]:
		await aufbau(x[1]); await place(450.0, -40.0, 0.0, 0.6); var z0: float = b.global_position.y
		await sim(5.0, func(_t): b.drive = {gas = 1.0}; return b.global_position.z < -76.0); ok("Berg 12 Grad " + str(x[0]), b.global_position.y > z0 + 1.0, "%.1f m hoeher, %.0f km/h" % [b.global_position.y - z0, kmh()])

func t_bremsen_j() -> void:
	await aufbau(start()); launch(50 / 3.6); await sim(0.3, func(_t): b.drive = {}; return false); var p0: Vector3 = b.global_position; var v0 := kmh(); await sim(5.0, func(_t): b.drive = {bremse = 1.0}; return kmh() < 1.0)
	ok("Bremsweg aus 50", p0.distance_to(b.global_position) < 15.0 and not b.st.crashed, "%.1f m aus %.0f km/h" % [p0.distance_to(b.global_position), v0])
func t_stoppie_j() -> void:
	for h in [[1.0, "Leicht"], [0.6, "Normal"]]:
		await aufbau(start(), h[0]); launch(40 / 3.6); await sim(0.2, func(_t): return false); var r := [0.0, false]
		await sim(1.6, func(_t): b.drive = {bremse = 1.0, kupplung = 1.0}; r[0] = minf(r[0], deg(b.st.pitch)); r[1] = b.st.crashed; return b.st.crashed); ok("Stoppie (Umschalt + S) " + str(h[1]), r[0] < -10.0 and not r[1], "%.0f Grad" % r[0])

## Schalten gibt es nicht: Gangtasten und Schaltmodus tun nichts, Umschalt halten trennt nichts
func t_kein_gang() -> void:
	await aufbau(start()); launch(40 / 3.6); b.motor.auto = false; b.motor.echt = true; b._gangtaste(1); b.schaltmodus(); await sim(0.5, func(_t): b.drive = {gas = 1.0}; return false)
	ok("kein Gang", b.st.gear == 1 and b.motor.auto and b.st.shift_hint == 0.0 and b.st.stufenlos and not b.st.elektro)
	var v0 := kmh(); await sim(1.0, func(_t): b.drive = {gas = 1.0, kupplung = 1.0}; return false); ok("Umschalt halten nimmt keine Kraft weg", kmh() > v0 + 5.0 and b.st.rpm < 11500.0, "%.0f -> %.0f km/h, %d/min" % [v0, kmh(), b.st.rpm])

## Ohne Modus bleibt das Vorderrad unten. Mit Modus so weit, wie die Kraft reicht: ab Werk gar nicht
func t_wheelie_j() -> void:
	for x: Array in [["ab Werk", {}, false, 0.0, 6.0], ["70 cm³ ohne Modus", start(), false, 0.0, 6.0], ["ab Werk, Modus", {}, true, 0.0, 6.0], ["70 cm³, Modus", start(), true, 8.0, 90.0]]:
		var w := []; for v: float in [0.0, 12.0, 25.0]:
			await aufbau(x[1]); if v > 0.0: launch(v / 3.6)
			b.wh_modus = x[2]; var r := [0.0]; await sim(4.0, func(t: float): b.drive = {gas = 1.0 if t > 0.2 else 0.0}; r[0] = maxf(r[0], deg(b.st.pitch)); return b.st.crashed); w.append(roundi(r[0]))
		ok("Wheelie " + str(x[0]), w.max() >= x[3] and w.max() <= x[4], "bis %s Grad (aus 0, 12, 25 km/h)" % [w])

func t_zurueck_j() -> void:
	await aufbau(start()); mount("serie"); await place(0, 0); ok("S51 hat wieder Gaenge", not b.motor.vario and b.motor.gears.size() == 5 and not b.st.stufenlos)
	await sim(4.0, func(_t): b.drive = {gas = 1.0}; return false); ok("S51 faehrt", kmh() > 25.0, "%.0f km/h" % kmh()); mount("serie", "eride"); ok("E Ride hat Strom", b.motor.elektro and b.strom != null and not b.motor.vario); await aufbau(); ok("und wieder Roller", b.motor.vario and b.strom == null)
