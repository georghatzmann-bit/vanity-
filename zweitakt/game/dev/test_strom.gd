extends "res://dev/test_physik.gd"
## E Ride und Beta 50: Abnahme des Pakets Strom (ohne Bild). Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_strom.gd -- [--only=schub,gas]
const Motor := preload("res://scripts/bike/engine.gd")

func liste() -> Array: return ["katalog_neu", "gas", "schub", "schub_kurz", "stoppie_e", "leer", "verbrauch", "fahrstufe", "bremsen_e", "texte", "beta", "beta_wheelie", "beta_stoppie", "zurueck"]

func aufbau(bk: String, teile := {}, hilfe := 1.0) -> void:
	game.settings.assist = hilfe; game.settings.auto_shift = true; game.state.current = bk
	var c: Dictionary = game.stock_config(bk); c.parts.merge(teile, true); if not game.state.bikes.has(bk): game.state.bikes[bk] = c
	game.state.bikes[bk].akku = 1.0; game.state.bikes[bk].fahrstufe = "race"; b.assist = hilfe; b.setup(c); b.assist = hilfe; b.motor.hilfe = hilfe > 0.15; await place(0, 0); await sim(0.5, func(_t): return false)

func t_katalog_neu() -> void:
	for bk in ["eride", "beta"]:
		for st in game.catalog.bikes[bk].start:
			var c: Dictionary = game.stock_config(bk); c.parts.merge(game.catalog.bikes[bk].start[st].parts, true); var s := Dyno.stats(c)
			print("     %s %s: %.1f PS, %.1f Nm, %d km/h, 0-50 %.1f s, %s kg, Wheelie %.2f, %s" % [bk, st, s.ps, s.nm, s.vmax, s.t50, s.gewicht, Dyno.hebt(c), Dyno.wheelie_art(c)])
			ok("%s %s Werte" % [bk, st], s.vmax > 40 and s.ps > 1.0)

## W allein aus dem Stand und aus der Fahrt: hoechstens 3 Grad
func t_gas() -> void:
	for h in [[1.0, "Leicht"], [0.6, "Normal"]]:
		for teile in [{}, {drossel = "er_dro_offen"}]:
			var m := 0.0; var sack := 0.0
			for v in [0, 15, 30, 45]:
				await aufbau("eride", teile, h[0]); if v > 0: launch(v / 3.6)
				b.drive = {gas = 0.0}; var r := [0.0, 0.0]
				await sim(4.0, func(t: float): b.drive = {gas = 1.0 if t > 0.2 else 0.0}; r[0] = maxf(r[0], 0.0 if b.st.contact_f else deg(b.st.pitch)); r[1] = maxf(r[1], deg(b.st.pitch)); return b.st.crashed)
				m = maxf(m, r[0]); sack = maxf(sack, r[1])
			ok("E Ride %s %s: W allein" % [h[1], teile.get("drossel", "Serie")], m <= 3.0, "Vorderrad ab: %.1f Grad, mit Einfedern hinten %.1f" % [m, sack])

## Umschalt + W, loslassen
func schub(v: float, halten: float, dauer := 2.0) -> Dictionary:
	launch(v / 3.6); b.drive = {gas = 0.0}; await sim(0.15, func(_t): return false); var r := {max = 0.0, t = 0.0, sturz = false, v = 0.0, bal = 9.0}
	await sim(halten + dauer, func(t: float):
		b.drive = {gas = 1.0, kupplung = 1.0 if t < halten else 0.0}
		if t < halten: r.v = kmh()
		if deg(b.st.pitch) > r.max: r.max = deg(b.st.pitch); r.t = t - halten
		if b.st.crashed: r.sturz = true; return true
		return false)
	return r
func t_schub() -> void:
	for h in [[1.0, "Leicht"], [0.6, "Normal"], [0.0, "Profi"]]:
		var gut := 0; var n := 0; var w := []; var sturz := 0; var tm := 0.0
		for v in [15, 30, 45]:
			for i in 7:
				if n >= 20: break
				await aufbau("eride", {} if i % 2 == 0 else {drossel = "er_dro_offen"}, h[0]); var r := await schub(v, [0.45, 0.6, 0.5, 0.8, 1.2, 0.7, 0.4][i]); n += 1; w.append(roundi(r.max)); tm = maxf(tm, r.t)
				if r.max >= 25.0 and r.max <= 40.0 and not r.sturz: gut += 1
				if r.sturz: sturz += 1
		if h[0] > 0.1: ok("E Ride %s: Umschalt + W, loslassen" % h[1], gut == n and sturz == 0, "%d von %d mit 25 bis 40 Grad, Stuerze %d, %s" % [gut, n, sturz, w])
		else: print("     Profi: %d von %d, Stuerze %d, %s" % [gut, n, sturz, w])
func t_schub_kurz() -> void:
	await aufbau("eride"); var a := await schub(20, 0.12, 1.0); await aufbau("eride"); var c := await schub(20, 0.25, 1.0); await aufbau("eride"); var d := await schub(20, 0.5, 1.0)
	ok("Kuerzer gehalten = kleiner", a.max < c.max - 5.0 and c.max <= d.max + 1.0, "0,12 s %.0f, 0,25 s %.0f, 0,5 s %.0f Grad" % [a.max, c.max, d.max])

func t_stoppie_e() -> void: await _stoppie_probe("eride")
func t_beta_stoppie() -> void: await _stoppie_probe("beta")
func _stoppie_probe(bk: String) -> void:
	for h in [[1.0, "Leicht"], [0.6, "Normal"]]:
		for v in [30, 42]:
			await aufbau(bk, {}, h[0]); launch(v / 3.6); await sim(0.2, func(_t): return false); var r := [0.0, false]
			await sim(3.0, func(t: float): b.drive = {bremse = 1.0, kupplung = 1.0}; r[0] = minf(r[0], deg(b.st.pitch)); r[1] = b.st.crashed; return b.st.crashed)
			ok("%s %s Stoppie bei %d km/h" % [bk, h[1], v], r[0] < -10.0 and not r[1], "%.0f Grad" % r[0])

func t_leer() -> void:
	await aufbau("eride"); game.state.bikes.eride.akku = 0.0; b.setup(b.cfg); await place(0, 0); var r := [0.0]
	await sim(12.0, func(_t): b.drive = {gas = 1.0}; r[0] = kmh(); return false); ok("Akku leer: Notlauf", r[0] > 23.0 and r[0] < 27.0, "%.1f km/h" % r[0])
	await aufbau("eride"); game.state.bikes.eride.akku = 0.05; b.setup(b.cfg); await place(0, 0); await sim(6.0, func(_t): b.drive = {gas = 1.0}; r[0] = kmh(); return false); ok("5 Prozent: faehrt gedrosselt weiter", r[0] > 30.0, "%.1f km/h, Rest %.3f" % [r[0], b.st.akku])

func t_verbrauch() -> void:
	for s in ["eco", "sport", "race"]:
		await aufbau("eride", {drossel = "er_dro_offen"}); b.strom.stufe = s; b.strom._setze(b); game.state.bikes.eride.fahrstufe = s; var z0: float = b.global_position.z; var a0: float = b.st.akku
		await sim(30.0, func(_t): b.drive = {gas = 1.0}; return false); var m := absf(b.global_position.z - z0); var wh: float = (a0 - b.st.akku) * 3600.0 / (m / 1000.0)
		ok("Verbrauch %s" % s, absf(wh - float(b.strom.WH_KM[s])) < 6.0, "%.0f Wh/km, %.0f m, Ende %.0f km/h" % [wh, m, kmh()])
	var a1: float = b.st.akku; await sim(6.0, func(_t): b.drive = {gas = 0.0}; return false); ok("Gas weg laedt zurueck", b.st.akku > a1, "+%.4f %%, noch %.0f km/h" % [(b.st.akku - a1) * 100.0, kmh()])

func t_fahrstufe() -> void:
	await aufbau("eride", {drossel = "er_dro_offen"}); b.strom.schalten(b, -1); b.strom.schalten(b, -1); ok("Runter bis ECO", b.st.fahrstufe == "eco" and b.motor.gear == 1); b.strom.schalten(b, -1); ok("bleibt ECO", b.st.fahrstufe == "eco"); b.strom.schalten(b, 1); ok("SPORT", b.st.fahrstufe == "sport")
	await sim(1.3, func(_t): return false); ok("gemerkt", game.state.bikes.eride.fahrstufe == "sport")

func t_bremsen_e() -> void:
	await aufbau("eride"); launch(40 / 3.6); await sim(0.2, func(_t): return false); var z0: float = b.global_position.z; await sim(5.0, func(_t): b.drive = {bremse = 1.0}; return kmh() < 1.0)
	ok("S bremst sicher", not b.st.crashed and absf(b.global_position.z - z0) < 14.0, "%.1f m aus 40 km/h" % absf(b.global_position.z - z0))
	await aufbau("eride"); launch(40 / 3.6); await sim(3.0, func(_t): b.drive = {kupplung = 1.0}; return false); var frei := kmh(); await aufbau("eride"); launch(40 / 3.6); await sim(3.0, func(_t): b.drive = {}; return false)
	ok("Umschalt rollt frei, sonst Motorbremse", frei > kmh() + 5.0, "nach 3 s frei %.0f, sonst %.0f km/h" % [frei, kmh()])

func t_texte() -> void:
	var wort := RegEx.create_from_string("(?i)\\bg[aä]nge?\\b|\\d+-gang|kuppl|zündk|vergaser|auspuff|kolben"); var fund := []
	for x: Dictionary in game.catalog.parts:
		if "eride" in x.fits: for k in ["name", "desc", "warum"]: if wort.search(str(x.get(k, ""))): fund.append(x.id + ": " + str(x[k]))
	var bk: Dictionary = game.catalog.bikes.eride; for t in [bk.desc, bk.daten.motor] + bk.plus + bk.minus: if wort.search(str(t)): fund.append(t)
	for st in bk.start: var c: Dictionary = game.stock_config("eride"); c.parts.merge(bk.start[st].parts, true); for q in Dyno.hinweise(c): if wort.search(q.text): fund.append(q.text)
	ok("E Ride: kein Gang, keine Kupplung in Texten", fund.is_empty(), str(fund))

const BETA := [["Drossel", {}, 2.9, 44], ["offen", {drossel = "bt_dro_offen"}, 4.2, 57], ["Rennauspuff", {drossel = "bt_dro_offen", auspuff = "bt_aus_renn"}, 5.5, 57], ["+ 13/53", {drossel = "bt_dro_offen", auspuff = "bt_aus_renn", ritzel = "bt_rit_13"}, 5.5, 64],
	["+ 19er, 14/53", {drossel = "bt_dro_offen", auspuff = "bt_aus_renn", ritzel = "bt_rit_14", vergaser = "bt_ver_19"}, 6.2, 69], ["70er, 21er, 14/53", {drossel = "bt_dro_offen", auspuff = "bt_aus_renn", ritzel = "bt_rit_14", vergaser = "bt_ver_21", zylinder = "bt_zyl_70"}, 11.8, 80]]
func t_beta() -> void:
	for z in BETA:
		var c: Dictionary = game.stock_config("beta"); c.parts.merge(z[1], true); var s := Dyno.stats(c)
		ok("Beta %s" % z[0], absf(s.ps - z[2]) <= 0.35 + z[2] * 0.05 and absf(s.vmax - z[3]) <= 4.0, "%.1f PS (Ziel %.1f) bei %d, %.1f Nm, %d km/h (Ziel %d), Wheelie %.2f" % [s.ps, z[2], s.n_ps, s.nm, s.vmax, z[3], Dyno.hebt(c)])
	await aufbau("beta"); var r := [0.0, 0]; await sim(16.0, func(_t): b.drive = {gas = 1.0}; r[0] = maxf(r[0], kmh()); r[1] = maxi(r[1], b.st.gear); return false); ok("Beta Serie faehrt", r[0] > 40.0 and r[0] < 49.0, "%.0f km/h, Gang %d" % r)
func t_beta_wheelie() -> void:
	for teile in [{}, {drossel = "bt_dro_offen", auspuff = "bt_aus_renn"}]:
		var w := []; var gut := 0
		for v in [0, 10, 15, 25]: await aufbau("beta", teile); var r := await schub(v, 0.6); w.append(roundi(r.max)); if r.max > 22.0 and not r.sturz: gut += 1
		ok("Beta: Umschalt + W, loslassen", gut >= 3, str(w))
## Wechsel zurueck auf die S51: wieder der Zweitakter
func t_zurueck() -> void: await aufbau("eride"); await aufbau("s51"); ok("S51 hat wieder Zweitakter", not b.motor.elektro and b.strom == null and not b.st.elektro); await sim(4.0, func(_t): b.drive = {gas = 1.0}; return false); ok("und faehrt", kmh() > 25.0, "%.0f km/h, Gang %d" % [kmh(), b.st.gear])
func t_spur() -> void:
	for v in [0, 15]:
		await aufbau("eride", {}, 1.0); if v > 0: launch(v / 3.6)
		await sim(1.6, func(t: float): b.drive = {gas = 1.0 if t > 0.2 else 0.0}; if int(t * 60) % 6 == 0: print("  t %.2f v %.0f pitch %.1f vorn %s Nf %.0f Fx %.0f wh %d wz %.2f sr %.3f sf %.3f m %.1f T %.0f" % [t, kmh(), deg(b.st.pitch), b.st.contact_f, b.wf.Nf, b.wr.Fx, b._wh, b._wh_z, b.wr.s, b.wf.s, b.motor._m, b._T.length()]))
