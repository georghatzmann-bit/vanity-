extends "res://dev/pruef_wheelie.gd"
## Kupplung, Schalten, Wheelie, Stoppie (ohne Grafik). Alle Eingaben sind wie auf der Tastatur nur 0 oder 1. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_wheelie.gd -- [--only=serie,teile] [--moped=s51,star] [--lang]
## Ohne --only laeuft liste() (gut 5 Minuten). Verlaeufe als Zahlenreihe und die Tabelle aller Mopeds: dev/pruef_wheelie.gd. Dort steht auch der nachgemachte Balancierer (Klasse Mensch) und LEITER (Umbau Teil fuer Teil)
func liste() -> Array: return ["serie", "teile", "kippt", "ueber90", "balance", "wtasten", "hilfe", "modus_e", "wlenken", "gas_allein", "grenze", "gas_schalter", "mitte", "rampe", "hang", "gedrosselt", "stoppie_alle", "scrape", "stoppie_halten", "gangwahl", "automatik", "modus", "echt", "dyno", "nach_ecke"]
func mopeds() -> Array: return Array(str(args.moped).split(",")) if args.has("moped") else game.catalog.bikes.keys()
func teile(bk: String, n: String) -> Array:
	for l: Array in leiter(bk): if str(l[0]).begins_with(n): return l[1]
	return []

## Ab Werk: Simson macht einen kurzen Hopser, die gedrosselte Beta nichts, die E Ride hebt schon mit Gas allein und wird dabei gefangen
func t_serie() -> void:
	for bk: String in mopeds():
		var a := 0.0; var z := 0.0; var g := 0.0; var s := false
		for v: float in [6.0, 12.0]:
			for h: float in [0.35, 0.6, 1.0]: await bau(bk, []); var r := await lauf({v0 = v, halten = h, dauer = 3.0, art = "gas" if game.elektrisch(bk) else "kupplung"}); a = maxf(a, r.max); z = maxf(z, r.lang); s = s or r.sturz
		if not game.elektrisch(bk): for v: float in [0.0, 12.0]: await bau(bk, []); var r := await lauf({v0 = v, art = "gas", dauer = 3.0}); g = maxf(g, r.max)
		if game.elektrisch(bk): ok("E Ride ab Werk: Gas allein hebt 20 bis 42 Grad, kippt nicht", a > 20.0 and a < 42.0 and z > 1.5 and not s, "%.0f°, %.1f s" % [a, z])
		elif bk in ["beta", "jet"]: ok("%s Serie: kein Wheelie, egal wie" % bk, a < 7.0 and g < 7.0 and z < 0.1 and not s, "%.0f°, %.1f s" % [a, z])
		elif bk == "r125": ok("R125 Serie: nur mit der Kupplung, kurz bis mittel", a > 15.0 and a < 50.0 and z > .8 and z < 4.8 and g < 5.0 and not s, "Kupplung %.0f°, %.1f s, nur Gas %.0f°" % [a, z, g])
		elif bk == "ninja": ok("Ninja Serie: nur mit der Kupplung, kurz bis mittel", a > 20.0 and a < 48.0 and z > 1.0 and z < 4.5 and g < 5.0 and not s, "Kupplung %.0f°, %.1f s, nur Gas %.0f°" % [a, z, g])          # 0.2.2: 15 PS und 149 kg, "mittel" (Vorgabe F und I): Gas allein hebt nie, ein Schnalzer bringt sie kurz bis mittel hoch
		else: ok("%s Serie: kurzer Hopser" % bk, a > 7.0 and a < 21.0 and z > 0.2 and z < 1.5 and g < 5.0 and not s, "Kupplung %.0f°, %.1f s, nur Gas %.0f°" % [a, z, g])

## S50, erstes Teil (27.12.): das 13er Ritzel zieht staerker (Rechenwert steigt), der Hopser mit der Kupplung wird aber kuerzer (1,1 -> 0,7 s, bei jedem Tempo und jedem Samen gleich). Das stimmt so: ihr erster Gang ist schon kurz, mit weniger Zaehnen dreht das Rad naeher an der Motordrehzahl, also gibt die Kurbelwelle beim Schnalzen weniger Schwung ab. Von 12,5 bis 15 Zaehnen geht das stetig. Es muss nur ein Hopser bleiben, laenger wird es ab dem 63er
## Jedes Teil bringt laenger Vorderrad. 70er mit Reso haelt schon im 1. und 2. Gang
func t_teile() -> void:
	for bk: String in mopeds():
		if game.elektrisch(bk) or game.stufenlos(bk): continue      # der Roller hat keine Kupplung zum Schnalzen, sein Wheelie steht in test_jet.gd wheelie_j
		var l := []; var h := []                                 # h = Rechenwert, der muss mit jedem Teil steigen. Die Sekunden streuen (Unruhe), deshalb dort Spiel
		for i in 4:
			var z := 0.0; for v: float in [6.0, 9.0, 12.0]: await bau(bk, leiter(bk)[i][1]); var r := await lauf({v0 = v, dann = "mensch", dauer = 9.0, samen = 3}); z += r.lang / 3.0
			l.append(z); h.append(Dyno.hebt(b.cfg))
		ok("%s: Serie < 1 < 2 < 3 Teile" % bk, (h[1] > h[0] or bk == "habicht") and h[2] > h[1] and h[3] > h[2] and l[1] > l[0] * (0.5 if bk == "s50" else 0.9) and l[2] > l[0] * 1.15 and l[3] > l[0] * 1.4 and l[3] > l[1] * 0.7, "%.1f  %.1f  %.1f  %.1f s" % l + ", hebt %.2f  %.2f  %.2f  %.2f" % h)
		var w := 0.0; var g := 1
		for i in 6:                                              # der beste von hoechstens sechs Versuchen
			await bau(bk, teile(bk, "70er" if not bk in ["ninja", "r125"] else "250" if bk == "ninja" else "183")); var r := await lauf({v0 = 8.0 + (i % 3) * 4.0, dann = "mensch", dauer = 20.0, samen = i + 1}); w = maxf(w, r.lang); g = maxi(g, r.gang)
			if w > 5.0: break
		ok("%s 70er: haelt mit Gefuehl" % bk, w > 5.0, "%.1f s, bis Gang %d" % [w, g])

## Wer auf einem starken Moped nur Gas haelt, kippt nach hinten
## 0.2.2: Dazwischen setzt erst das Heck auf (Scrape). Wer dort weiter Vollgas haelt, fliegt nach gut 1,2 s, mit viel Schwung sofort (Vorgabe Teil B, darum bis 4,2 s statt 3)
## Nacht-Vorgabe 2a: ueber 90 Grad stuetzt das Heck, erst bei rund 118 Grad liegt er. Das dauert laenger und man sieht es kommen, darum bis 6 s
func t_kippt() -> void:
	for x: Array in [["s51", "voll"], ["beta", "voll"], ["sr50", "voll"], ["eride", "serie"]]:
		var lo := 9.0; var hi := 0.0; var n := 0
		for v: float in [6.0, 12.0, 20.0]: await bau(x[0], teile(x[0], x[1])); var r := await lauf({v0 = v, dauer = 7.0}); lo = minf(lo, r.nach); hi = maxf(hi, r.nach); n += int(r.sturz and r.grund == "ueberschlag")
		ok("%s %s, nur W: nach hinten ueber" % x, n == 3 and lo > 1.8 and hi < 6.0, "%d/3, nach %.1f bis %.1f s" % [n, lo, hi])

## Ueber die Senkrechte hinaus und heil wieder herunter (Klasse Weit: Tasten, 250 ms Verzug, zielt auf 100 Grad), und wer mal nicht aufpasst (0,4 bis 0,9 s zu lange W), faellt bei Normal nicht
func t_ueber90() -> void:
	for x: Array in [["s51", "voll"], ["beta", "voll"], ["eride", "serie"], ["eride", "krass"], ["ninja", "voll"], ["r125", "voll"], ["jet", "voll"]]:      # krass = 60 kW, Ninja mit 450er, Jetforce mit 95er: auch das Verrueckteste bleibt fahrbar
		var gut := 0; var s := 0; var mx := 0.0
		for i in 4: await bau(x[0], teile(x[0], x[1])); await sim(0.3, func(_t): return false); var r := await ein_ueber(0.25, i + 1); gut += int(r.ueber90 >= 2.0 and r.unten); s += int(r.sturz != ""); mx = maxf(mx, r.max)
		ok("%s %s: ueber 90 Grad halten und wieder herunter" % x, gut >= 3 and s == 0 and mx > 95.0, "%d/4, %d Stuerze, bis %.0f°" % [gut, s, mx])

## Der nachgemachte Mensch: 200 ms Verzug haelt im Mittel 6 bis 15 s (streut stark, deshalb hier Spiel), 60 ms (fast) beliebig lange
func t_balance() -> void:
	for x: Array in [["s51", "voll"], ["beta", "voll"], ["eride", "serie"], ["s51", "70er"]]:
		var m := [0.0, 0.0]; var z := []
		for i in 4: await bau(x[0], teile(x[0], x[1])); var r := await lauf({v0 = 10.0 + i % 3 * 3.0, dann = "mensch", samen = i + 1, dauer = 20.0}); m[0] += r.lang / 4.0; z.append(snappedf(r.lang, 0.1))
		for i in 2:                                              # der beste von zwei Versuchen
			await bau(x[0], teile(x[0], x[1])); var r := await lauf({v0 = 12.0, dann = "mensch", tau = 0.06, samen = i + 1, dauer = 24.0}); m[1] = maxf(m[1], r.lang)
			if m[1] > 20.0: break
		# 0.2.2 (Vorgabe Teil B): Oben soll man lange schweben koennen, hinter dem Kipppunkt sinkt sie nur langsam aufs Heck. Darum keine Obergrenze mehr. Dass man dranbleiben muss, pruefen kippt (nur W) und wtasten (losgelassen)
		ok("%s %s: Balancierer" % x, m[0] > 6.0 and m[1] > (20.0 if x[1] != "70er" and x[0] != "beta" else 8.0), "200 ms im Mittel %.1f s %s, 60 ms %.1f s" % [m[0], z, m[1]])

## Loslassen setzt sanft auf, S antippen holt ein paar Grad, S halten holt es schnell runter, S rettet bis kurz vor Schluss
func t_wtasten() -> void:
	for x: Array in [["s51", "70er"], ["s51", "voll"], ["eride", "serie"]]:
		var o := {}
		for w: String in ["los", "tipp", "s", "rettung"]:
			await bau(x[0], teile(x[0], x[1])); b.drive = {gas = 0.0}; launch(12 / 3.6); b._rng.seed = 7; b.drive = {gas = 0.25}; await warte(0.2); var h := 0.12 if b.strom else 0.6; var q := {an = -1.0, p0 = 0.0, p5 = 9.0, unten = -1.0, hart = 0.0}
			await sim(h + 6.0, func(t: float):
				var n := t - h; var d := {gas = 0.0 if n < 0.0 and b.strom else 1.0, kupplung = 1.0 if n < 0.0 else 0.0, bremse = 0.0}; var kipp := rad_to_deg(-b.pitch_bal)
				if n > 0.1 and q.an < 0.0 and b.st.wheelie and kipp > (9.0 if w == "rettung" else -14.0): q.an = n; q.p0 = b.st.pitch
				if q.an >= 0.0:
					d.gas = 0.0; if w == "tipp": d.bremse = 1.0 if n - q.an < 0.12 else 0.0
					elif w != "los": d.bremse = 1.0
					if n - q.an < 0.5: q.p5 = b.st.pitch - q.p0
					if q.unten < 0.0 and b.st.pitch < 0.06: q.unten = n - q.an
				b.drive = d; return b.st.crashed or q.unten >= 0.0 and n - q.an > q.unten + 0.3)
			q.sturz = b.st.crashed; q.v = kmh(); o[w] = q
		ok("%s %s: loslassen setzt auf" % x, o.los.unten > 0.5 and o.los.unten < 4.0 and not o.los.sturz, "%.1f s" % o.los.unten)
		var h_ := deg(o.los.p5 - o.tipp.p5); ok("%s %s: S antippen holt ein paar Grad" % x, h_ > 2.0 and h_ < 15.0 and not o.tipp.sturz, "%.1f° tiefer als nur losgelassen (nach 0,5 s)" % h_)
		ok("%s %s: S halten: schnell unten" % x, o.s.unten > 0.15 and o.s.unten < 1.1 and not o.s.sturz, "%.2f s" % o.s.unten)
		ok("%s %s: S rettet noch 9° hinter dem Kipppunkt" % x, not o.rettung.sturz and o.rettung.unten > 0.0, "%.2f s" % o.rettung.unten)

## Leicht kippt nie, Normal schon, Echt noch schneller
func t_hilfe() -> void:
	for x: Array in [["s51", "voll"], ["eride", "serie"]]:
		var n := []
		for h: float in [1.0, 0.6, 0.1]: await bau(x[0], teile(x[0], x[1]), h); var r := await lauf({v0 = 12.0, dauer = 8.0}); n.append(r.nach if r.sturz else 99.0)
		ok("%s %s: Leicht kippt nie, Normal ja, Echt frueher" % x, n[0] > 90.0 and n[1] < 6.0 and n[2] < n[1] + 0.05, "Sturz nach %s s (99 = keiner)" % [n])
	await bau("s51", teile("s51", "voll"), 0.1); var r := await lauf({art = "gas", v0 = 5.0, dauer = 5.0}); ok("Echt: ein starkes Moped faengt keiner, Gas allein wirft ab", r.sturz, kurz_(r))

## E Ride: Umschalt tippen = Modus an/aus, S halten = Modus aus, Umschalt + S = Stoppie
func t_modus_e() -> void:
	await bau("eride", []); launch(15 / 3.6); var tipp := func(): b.drive.kupplung = 1.0; await warte(0.1); b.drive.kupplung = 0.0; await warte(0.1)
	b.drive = {gas = 0.0}; await tipp.call(); ok("Tippen: Modus an", b.wh_modus); await tipp.call(); ok("noch einmal: Modus aus", not b.wh_modus)
	await tipp.call(); b.drive = {gas = 1.0}; var t := await sim(2.0, func(_t): return b.st.wheelie and b.pitch_bal < 0.2); ok("Modus + Gas: sofort hoch", t < 1.0 and b.st.wheelie_art == "kupplung", "%.2f s, %s" % [t, b.st.wheelie_art])
	b.drive = {gas = 0.0}; await tipp.call(); t = await sim(3.0, func(_t): return b.st.pitch < 0.06); ok("Tippen im Wheelie: runter, Modus aus", not b.wh_modus and t < 1.6 and not b.st.crashed, "%.1f s" % t)
	await tipp.call(); b.drive = {gas = 1.0}; await sim(2.0, func(_t): return b.pitch_bal < 0.2); b.drive = {bremse = 1.0}; await warte(1.2); ok("S halten: runter, Modus aus", not b.wh_modus and b.st.pitch < 0.08 and not b.st.crashed)
	await place(0, 0); launch(45 / 3.6); var m := {s = false}; b.drive = {bremse = 1.0, kupplung = 1.0}; await sim(0.8, func(_t): m.s = m.s or b.st.stoppie; return false); b.drive = {}; await warte(0.3); ok("Umschalt + S: Stoppie, kein Modus", m.s and not b.wh_modus)

## Lenken auf dem Hinterrad: sanfte Schlangenlinie geht, dauernd voll eingeschlagen rutscht weg
func t_wlenken() -> void:
	for x: Array in [["s51", "voll"], ["eride", "serie"]]:
		var gut := 0; var gier := 0.0
		for i in 12:
			await bau(x[0], teile(x[0], x[1])); var r := await lauf({v0 = 14.0, dann = "mensch", tau = 0.06, samen = i + 1, dauer = 8.0, schlange = 3.5}); gut += int(not r.sturz and r.lang > 5.0)
		await bau(x[0], teile(x[0], x[1])); var w := await lauf({v0 = 25.0, dann = "mensch", tau = 0.06, dauer = 8.0, lenk = 1.0, lenk_ab = 1.0})      # unter 15 km/h darf er langsam im Kreis drehen
		ok("%s %s: Schlangenlinien gehen" % x, gut >= 6, "%d/12" % gut); ok("%s %s: D gehalten, ruhiger Bogen, kein Sturz" % x, not w.sturz and w.lang > 5.0, kurz_(w))      # frueher: nach 2 s "rutscher". Der Spieler verstand nicht, warum er liegt (Vorgabe Nacht: kein Zufalls-Sturz, Kurven wie in echt), also lehnt sie jetzt nur sanft

## Sehr starke Mopeds heben mit Gas allein (Normal: gefangen, nie ueber den Kipppunkt), auch in der Kurve. Halbes Gas und nach vorn gelehnt bleibt unten
func t_gas_allein() -> void:
	for bk: String in mopeds():
		if game.elektrisch(bk): continue
		var a := 0.0; var s := false; for v: float in [0.0, 12.0, 25.0]: await bau(bk, teile(bk, "voll")); var r := await lauf({art = "gas", v0 = v, dauer = 6.0}); a = maxf(a, r.max); s = s or r.sturz
		var h: float = Dyno.hebt(b.cfg)                          # im 1. Gang
		var allein: bool = h >= Motor.GAS_ALLEIN                 # 0.2.2 Teil F: ohne Kupplung erst ab 1,20 (engine.gd), darunter braucht es einen Schnalzer (Ninja mit 450er: 1,14). Der Roller hebt nur kurz im Drehzahlband
		ok("%s voll: Gas allein %s" % [bk, "hebt, kippt nicht" if allein else "reicht nicht, dafür braucht es die Kupplung"], (a > (10.0 if game.stufenlos(bk) else 18.0) if allein else a < 9.0) and a < 42.0 and not s, "%.0f°, hebt %.2f" % [a, h])
	await bau("s51", teile("s51", "voll")); var k := await lauf({art = "gas", v0 = 20.0, dauer = 6.0, lenk = 0.6}); ok("Vollgas in der Kurve: kein Sturz", not k.sturz, kurz_(k))
	await bau("s51", teile("s51", "voll")); b.drive = {gas = 0.45}; var f := {p = 0.0}; await sim(6.0, func(_t): f.p = maxf(f.p, b.st.pitch); return false); ok("halbes Gas ist harmlos", deg(f.p) < 14.0, "%.0f°" % deg(f.p))
	await bau("s51", teile("s51", "voll")); b.drive = {gas = 1.0, hinten = -0.6}; f.p = 0.0; await sim(4.0, func(_t): f.p = maxf(f.p, b.st.pitch); return false); ok("nach vorn gelehnt bleibt er unten", deg(f.p) < 14.0, "%.0f°" % deg(f.p))
	for st: String in ["sport", "eco"]: await bau("eride", [], NORMAL, st); var r := await lauf({art = "gas", v0 = 0.0, dauer = 4.0}); ok("E Ride %s: %s" % [st, "hebt weniger als RACE" if st == "sport" else "hebt nicht"], (r.max > 6.0 and r.max < 33.0) if st == "sport" else r.max < 7.0, "%.0f°" % r.max)

## Mittelstufen: Beta ohne Drossel hebt sichtbar, kippt aber noch nicht. 70er kommt auch im 2. Gang hoch, die Automatik nimmt ihn rechtzeitig
## Ob Gas allein reicht, sagt nur Zug gegen Gewicht (Motor.GAS_ALLEIN), nicht die PS: gleicher Motor, anderes Ritzel. Knapp darunter bleibt vorn unten, ohne Huepfen
func t_grenze() -> void:
	var Soll: GDScript = load("res://dev/echte_werte.gd")
	for x: Array in [["sr50", "110 Langhub, 5", ["rit_r15"]], ["sr50", "110 Langhub, Reso", ["rit_r15"]], ["sr50", "90 Membran", ["rit_r15"]], ["beta", "88er Straße", ["bt_rit_13"]],
			["sr50", "120 Langhub", ["rit_r20"]], ["beta", "77er Rennsatz", ["bt_rit_14"]], ["s51", "110 Langhub, Reso", []], ["schwalbe", "120 Langhub", ["kw_lang"]]]:
		var t := []; for u: Array in Soll.SOLL[x[0]]: if str(u[0]).begins_with(x[1]): t = u[1] + x[2]
		var a := 0.0; var z := 0.0; var s := false; for v: float in [0.0, 12.0]: await bau(x[0], t); var r := await lauf({art = "gas", v0 = v, dauer = 4.0}); a = maxf(a, r.max); z = maxf(z, r.lang); s = s or r.sturz
		var h: float = Dyno.hebt(b.cfg); var soll := h >= Motor.GAS_ALLEIN      # 0.2.2 Teil F: Benziner heben ohne Kupplung erst ab 1,20 (engine.gd), vorher ab 1,0. Dass es darueber geht, prueft gas_allein (Beta voll)
		ok("%s %s %s: %s" % [x[0], x[1], x[2], "Gas hebt" if soll else "bleibt unten"], not t.is_empty() and not s and (a > 9.0 and z > 0.4 if soll else a < 8.0), "Zug gegen Gewicht %.2f, %.0f°, %.1f s, %.1f PS" % [h, a, z, b.motor.ps_peak])

## Einstellung "Nur mit Shift": Vollgas laesst vorn unten, Shift geht wie immer
func t_gas_schalter() -> void:
	for bk: String in ["s51", "beta", "eride"]:
		var a := 0.0; for v: float in [0.0, 12.0, 25.0]: await bau(bk, teile(bk, "voll")); b.gas_hebt = false; var r := await lauf({art = "gas", v0 = v, dauer = 4.0}); a = maxf(a, r.max)
		await bau(bk, teile(bk, "voll")); b.gas_hebt = false; b.drive = {gas = 1.0}; var t := await sim(6.0, func(_t): return kmh() >= 50.0)
		await bau(bk, teile(bk, "voll")); b.gas_hebt = false; var k := await lauf({v0 = 10.0, dauer = 4.0})
		ok("%s nur mit Shift: Vollgas bleibt unten, Shift hebt" % bk, a < 12.0 and k.max > 40.0 and t < 4.6, "Gas %.0f°, Shift %.0f°, 0-50 in %.1f s" % [a, k.max, t])

func t_mitte() -> void:
	var a := 0.0; var z := 0.0; var s := false; for v: float in [6.0, 9.0, 12.0]: await bau("beta", teile("beta", "1")); var r := await lauf({v0 = v, dauer = 4.0}); a = maxf(a, r.max); z = maxf(z, r.lang); s = s or r.sturz
	ok("beta ohne Drossel: Mittelstufe, kein Ueberschlag", a > 20.0 and a < 42.0 and z > 0.8 and z < 4.0 and not s, "%.0f°, %.1f s" % [a, z])
	for bk: String in ["s51", "schwalbe", "sr50"]:
		var info := ""; var lo := 99.0
		for v: float in [22.0, 30.0]: await bau(bk, teile(bk, "70er")); var r := await lauf({v0 = v, dauer = 3.0}); lo = minf(lo, r.max); info += "%d km/h: %.0f°, Gang %d  " % [v, r.max, r.gang]
		ok("%s 70er: Automatik legt auch bei 30 km/h einen Gang ein, der hebt" % bk, lo > 12.0, info)      # mit echten Werten traegt der 2. Gang des 70ers das Vorderrad nur kurz

## Ueber eine Rampe mit Wheelie-Modus und Vollgas: normal fliegen und landen. Salto nur, wenn der Spieler sich selbst zuruecklehnt. Gas gibt er erst an der Rampe: wer schon vorher zwei Sekunden Vollgas haelt, kippt auch auf ebener Strasse nach hinten (t_kippt)
func t_rampe() -> void:
	_mesh(func(_x, z): var u: float = clampf(-z - 40.0, 0.0, 5.0); return 0.028 * u * u if -z < 45.0 else -0.5, 497, 503, -48, -36, 0.25, "asphalt"); await physics_frame
	for v: float in [35.0, 45.0, 60.0]:
		for g: float in [0.0, 1.0]:
			await bau("eride", []); await place(500.0, -22.0); b.wh_modus = true; launch(v / 3.6); var m := {d = 0.0, mx = 0.0}
			await sim(3.0, func(_t: float): b.drive = {gas = g if b.global_position.z < -38.0 else 0.0}; m.d = m.d + deg(b._w.dot(b._B.x)) / HZ if b.st.airborne else 0.0; m.mx = maxf(m.mx, m.d); return b.st.crashed)
			ok("E Ride im Modus ueber die Rampe, %d km/h, %s" % [v, "Vollgas" if g > 0.0 else "rollt"], not b.st.crashed and m.mx < 60.0, "dreht %.0f°%s" % [m.mx, ", STURZ " + b.crash.reason if b.st.crashed else ""])

## Steiler Berg: mit gehaltenem W bleibt sie nach dem Schnalzen nicht am Hang haengen
func t_hang() -> void:
	var st: float = tan(deg_to_rad(12.0)); _mesh(func(_x, z): return maxf(-z, 0.0) * st, 3000 - 4, 3000 + 4, -200, 30, 1.0, "asphalt"); await physics_frame
	for x: Array in [["s51", "70er"], ["s51", "voll"], ["eride", "serie"]]:
		await bau(x[0], teile(x[0], x[1])); await place(3000.0, -10.0, 0.0, 0.4 + 10.0 * st); var m := {steht = 0.0}
		await sim(5.5, func(t: float): b.drive = {gas = 1.0, kupplung = 1.0 if t < 0.5 else 0.0}; m.steht += float(t > 1.5 and kmh() < 3.0) / HZ; return b.st.crashed)
		ok("%s %s am 12-Grad-Berg: kommt voran" % x, m.steht < 1.5, "%.1f s fast im Stand, am Ende %.0f km/h%s" % [m.steht, kmh(), ", ueberschlagen" if b.st.crashed else ""])

## Gedrosselte Beta: Wheelie-Missionen sagen ehrlich, dass erst die Drossel raus muss. Kapitel 2 zeigt ihr den Stoppie
func t_gedrosselt() -> void:
	var Ge: GDScript = load("res://scripts/missions/geschichte.gd"); await bau("beta", []); var zu: bool = Ge.gedrosselt(b); await bau("beta", teile("beta", "1")); var auf: bool = Ge.gedrosselt(b); await bau("eride", []); var e: bool = Ge.gedrosselt(b)
	ok("Drossel erkannt", zu and not auf and not e, "Serie %s, Drossel raus %s, E Ride %s" % [zu, auf, e])
	await bau("beta", []); var o := await stoppie(32.0); ok("Serien-Beta: der Stoppie aus Kapitel 2 geht", o.t > 0.2 and o.sturz == "", "%.0f°, %.1f s" % [deg(o.a), o.t])

## Ein Tastatur-Ablauf. o: v0 km/h, halten s (0 = ohne Kupplung), gas_vor s (Gas so lange VOR der Kupplung, negativ = danach), hinten "nie|knall|immer|halten", dauer s nach dem Loslassen
## Danach faehrt der Spieler "vernuenftig" weiter: W bleibt gedrueckt, "hinten" wird mit 0,12 s Reaktionszeit an- und abgetippt, S nur kurz vor dem Ueberschlag.
func ablauf(o: Dictionary) -> Dictionary:
	var v0: float = o.get("v0", 0.0); var halten: float = o.get("halten", 0.4); var vor: float = o.get("gas_vor", 0.0); var weg: String = o.get("hinten", "halten"); var dauer: float = o.get("dauer", 4.0); var weiter: bool = o.get("weiter", true)
	b.drive = {gas = 0.0}
	if v0 > 0.0: launch(v0 / 3.6); b.drive = {gas = 0.3}; await sim(0.25, func(_t): return false)
	var start := maxf(vor, 0.0) if halten > 0.0 else 0.0; var los := start + halten if halten > 0.0 else 0.0
	var r := {max = 0.0, oben = 0.0, block = 0.0, bmax = 0.0, sturz = false, tmax = 0.0, rpm = 0.0, v = 0.0, v1 = 0.0, slip = 0.0, gang = 0, kipp = 9.0, art = "", kick = 0.0, spaet = 0.0}; var m := {zug = false, seit = 0.0, soll = false}
	await sim(los + dauer, func(t: float):
		var p: float = b.st.pitch; var d := {gas = 1.0 if t >= start - vor and (halten > 0.0 or t >= 0.0) else 0.0, kupplung = 1.0 if halten > 0.0 and t >= start and t < los else 0.0, hinten = 0.0, bremse = 0.0}
		var nach := t - los
		if weg == "immer": d.hinten = 1.0 if t >= maxf(0.0, los - 0.1) else 0.0
		elif weg == "knall": d.hinten = 1.0 if nach > -0.1 and nach < 0.5 else 0.0
		elif weg == "halten" and nach > -0.1:
			var soll: bool = p + b._w.dot(b._B.x) * 0.15 < (0.60 if m.zug else 0.45) and (nach < 0.5 or b.st.wheelie or r.oben < 0.2)
			if soll != m.soll: m.soll = soll; m.seit = t
			if t - m.seit > 0.12 or nach < 0.0: m.zug = soll
			d.hinten = 1.0 if m.zug else 0.0
		if weiter and weg != "immer" and b.pitch_bal - maxf(b._w.dot(b._B.x), 0.0) * 0.12 < -0.04 and b.st.wheelie: d.bremse = 1.0; d.gas = 0.0
		if t < los: r.rpm = b.st.rpm; r.v = kmh()
		b.drive = d; r.slip = maxf(r.slip, b.st.spin_r); r.gang = b.st.gear
		if nach < 0.6: r.kick = maxf(r.kick, float(b.st.get("clutch_kick") if b.st.get("clutch_kick") != null else 0.0))
		if p > r.max: r.max = p; r.tmax = nach
		if b.st.wheelie: r.oben += 1.0 / HZ; r.block += 1.0 / HZ; r.bmax = maxf(r.bmax, r.block); r.kipp = minf(r.kipp, b.pitch_bal); r.art = str(b.st.get("wheelie_art"))
		else: r.block = 0.0
		if b.st.crashed: r.sturz = true; return true
		return false)
	r.v1 = kmh(); return r

## Stoppie = Kupplung + Bremse. o: v km/h, k = Kupplung mit, lang = so lange bremsen (s)
func stoppie(v: float, k := true, lang := 9.0, gas_danach := false) -> Dictionary:
	launch(v / 3.6); b.drive = {gas = 0.3}; await warte(0.4); var o := {a = 0.0, ab = 9.0, t = 0.0, setzt = 0.0, sturz = "", hoch = 0.0}
	await sim(6.0, func(t):
		var an: bool = t < lang and b._v.length() > 0.3
		b.drive = {bremse = 1.0 if an else 0.0, kupplung = 1.0 if k and t < lang else 0.0, gas = 1.0 if gas_danach and not an else 0.0}
		o.a = minf(o.a, b.st.pitch); if b.st.stoppie: o.ab = minf(o.ab, t); o.t += 1.0 / HZ
		if o.t > 0.1 and b.wr.contact: o.setzt = maxf(o.setzt, b.wr.pen)
		if not an: o.hoch = maxf(o.hoch, b.st.pitch)
		if b.st.crashed: o.sturz = b.crash.reason
		return b.st.crashed or b._v.length() < 0.2 and not gas_danach)
	return o
## Stoppie ab 0.2.2 zum Selberhalten: hier kurz angehoben (0,7 s) und losgelassen. Das Balancieren selbst: stoppie_halten
func t_stoppie_alle() -> void:
	for x in ["serie", "ende"]:
		for bk in (game.catalog.bikes if x == "serie" else ["s51"]):
			var gut := true; var info := ""
			for v in [22, 35, 50]:
				mount(x, bk); await place(0, 0); var o := await stoppie(v, true, 0.7); gut = gut and o.sturz == "" and o.ab <= 0.5 and deg(o.a) < -20.0 and deg(o.a) > -80.0
				info += "%d km/h: %.0f°, oben nach %.2f s, %.1f s lang%s  " % [v, deg(o.a), o.ab, o.t, " STURZ " + o.sturz if o.sturz else ""]
			ok("%s %s Stoppie" % [bk, x], gut, info)
	mount("serie"); await place(0, 0); var nur := await stoppie(50, false); ok("Bremse allein: kein Stoppie, kein Sturz", nur.sturz == "" and deg(nur.a) > -8.0 and nur.t < 0.05, "%.0f°" % deg(nur.a))
	mount("serie", "s51", 1.0); await place(0, 0); var le := await stoppie(60); ok("Leicht: nie ueber den Lenker", le.sturz == "", "%.0f°" % deg(le.a))
	mount("serie"); await place(0, 0); var zu := await stoppie(60); ok("Normal: wer nur haelt, geht ueber den Lenker (0.2.2, Teil C)", zu.sturz == "lenker" and zu.t > 1.2, "%.0f°, nach %.1f s" % [deg(zu.a), zu.t])
	mount("serie", "s51", 0.0); await place(0, 0); var ohne := await stoppie(60); ok("Ohne Fahrhilfe: wer nicht loslaesst, fliegt ueber den Lenker", ohne.sturz != "", "%.0f°, %s" % [deg(ohne.a), ohne.sturz])
	mount("serie", "s51", 0.0); await place(0, 0); ohne = await stoppie(45, true, 0.45); ok("Ohne Fahrhilfe: rechtzeitig losgelassen geht gut", ohne.sturz == "" and deg(ohne.a) < -8.0, "%.0f°" % deg(ohne.a))
	for lang in [0.5, 1.0]: mount("serie"); await place(0, 0); var o := await stoppie(45, true, lang, true); ok("Nach %.1f s Stoppie sofort Vollgas: kein ungewollter Wheelie" % lang, o.sturz == "" and deg(o.hoch) < 14.0, "%.0f° vorn hoch" % deg(o.hoch))

## Automatik legt bei jedem Tempo den richtigen Gang fuer den Kupplungs-Wheelie ein: der Motor darf danach weder ueberdrehen noch absaufen
func t_gangwahl() -> void:
	for x: Array in [["s51", "70er"], ["star", "70er"], ["sr50", "70er"], ["beta", "70er"]]:
		var lo := 99.0; var info := ""
		for v in range(9, 25, 5):                                # ab etwa 18 km/h ist der 1. Gang ausgedreht. (Beta: 13), der 2. traegt eine 70er in echt nicht: dort nur ein Hopser
			await bau(x[0], teile(x[0], x[1])); launch(v / 3.6); b.drive = {gas = 0.6}; await warte(0.4); var r := await ablauf({halten = 0.35, hinten = "nie", dauer = 1.6, gas_vor = 0.1}); if v < (12 if x[0] == "beta" else 18): lo = minf(lo, deg(r.max))
			info += "%d:%.0f°(%d) " % [v, deg(r.max), r.gang]
		ok("%s 70er, Popp von 9 bis 24 km/h" % x[0], lo >= 14.0, info)

func warte(sec: float) -> void: await sim(sec, func(_t): return false)
func rufe() -> Array: return events.filter(func(e): return e[0] == "toast")
func horche() -> void: events.clear(); if not has_meta("horcht"): set_meta("horcht", true); root.get_node("Events").toast.connect(func(a, c = "", d = ""): events.append(["toast", str(a), str(c), str(d)]))
func taste(a: String, an: bool) -> void:
	if an: Input.action_press(a)
	else: Input.action_release(a)
## Automatik: schaltet beim Wheelie und bei gezogener Kupplung nie, pendelt nicht, schaltet bei Bedarf runter
func t_automatik() -> void:
	for k in ["serie", "neunz", "ende"]:
		mount(k); await place(0, 0); var m := {n = 0, ab = 0, g = 0, war = false}
		var f := func():
			if b.st.wheelie and m.war and b.motor.gear != m.g: m.n += 1; m.ab += int(b.motor.gear < m.g)
			m.war = b.st.wheelie; m.g = b.motor.gear
		physics_frame.connect(f); var r := await ablauf({v0 = 15.0, halten = 0.5, dauer = 4.0}); physics_frame.disconnect(f); ok("%s: im Wheelie schaltet er hoechstens hoch, wenn der Motor ausgedreht ist" % k, m.n <= 1 and m.ab == 0 and not (k == "serie" and r.sturz), "%d-mal, %s" % [m.n, zeile(r)])
		mount(k); await place(0, 0); launch(30 / 3.6); b.drive = {gas = 0.4}; await warte(1.0); b.drive = {gas = 0.6, kupplung = 1.0}; await warte(0.3); var g0: int = b.motor.gear; var n := [0]
		await sim(1.2, func(_t): n[0] += int(b.motor.gear != g0); return false); ok("%s: gezogene Kupplung, Gang bleibt" % k, n[0] == 0, "Gang %d" % g0)
		for gas in [0.35, 0.6, 1.0]:
			mount(k); await place(0, 3900); b.drive = {gas = gas, hinten = -0.5}; var o := {auf = 0, ab = 0, g = 1}
			await sim(28.0, func(_t):
				var g: int = b.motor.gear; o.auf += int(g > o.g); o.ab += int(g < o.g); o.g = g
				return false)
			ok("%s: Gas %.0f %%, kein Pendeln" % [k, gas * 100], o.ab == 0 and o.auf <= 4, "%d hoch, %d runter, Gang %d, %.0f km/h" % [o.auf, o.ab, o.g, kmh()])
	mount("siebz"); await place(0, 0); launch(40 / 3.6); b.drive = {gas = 0.3}; await warte(3.0); var g1: int = b.motor.gear; b.drive = {gas = 1.0}; await warte(0.8); var g2: int = b.motor.gear; b.drive = {gas = 1.0, hinten = 1.0}; await warte(0.6)
	ok("Kickdown", g2 <= g1 and b.motor.gear <= g2 and (g2 < g1 or b.motor.gear < g1), "Gang %d -> %d (Vollgas) -> %d (Gewicht hinten)" % [g1, g2, b.motor.gear])
	mount("serie"); await place(450, -44, 0.0, 1.5); b.drive = {gas = 1.0}; var h := {n = 0, g = 1}; var z: float = b.global_position.z
	await sim(5.0, func(_t): h.n += int(b.motor.gear != h.g); h.g = b.motor.gear; return b.global_position.z < -76.0); ok("Anfahren am Berg ohne Pendeln", h.n <= 1 and z - b.global_position.z > 6.0, "%.0f m, %d Schaltvorgaenge" % [z - b.global_position.z, h.n])
	mount("serie"); await place(0, 0); b.motor.seit_knall = 99.0; await sim(1.2, func(t): b.drive = {gas = 1.0, kupplung = 1.0 if t < 0.6 else 0.0}; return b.motor.seit_knall < 0.02); var k0: float = b.st.clutch_kick; await warte(0.45); ok("clutch_kick klingt ab", k0 > 0.4 and b.st.clutch_kick <= 0.01, "%.2f -> %.2f" % [k0, b.st.clutch_kick])

## Handschaltung, echte Kupplung, Abwuergen, Umschalten per Taste, Lernhinweis
func t_modus() -> void:
	horche(); var datei: String = game.SETTINGS; var alt := FileAccess.get_file_as_string(datei) if FileAccess.file_exists(datei) else ""; crash_frei()
	mount("serie", "s51", 0.6, false); b.motor.echt = false; await place(0, 0); b.drive = {gas = 1.0}; var hint := {frueh = 0.0, max = 0.0}
	await sim(7.0, func(_t):
		hint.max = maxf(hint.max, b.st.shift_hint)
		if b.st.rpm < b.motor.n_peak * 0.85: hint.frueh = maxf(hint.frueh, b.st.shift_hint)
		return false)
	ok("Hand: Gang bleibt, Blitz kommt", b.motor.gear == 1 and hint.max > 0.9 and hint.frueh < 0.01, "Gang %d, Blitz %.2f, vorher %.2f, %.0f km/h" % [b.motor.gear, hint.max, hint.frueh, kmh()])
	b.motor.shift(1); await warte(0.6); ok("Hand: schalten ohne Kupplung geht (Halbautomatik)", b.motor.gear == 2 and b.st.shift_hint < 0.5)
	var gut := 0; for v in [6, 9, 12]: mount("siebz", "s51", 0.6, false); await place(0, 0); var r := await ablauf({v0 = v, halten = 0.5, hinten = "nie", dauer = 1.5}); gut += int(deg(r.max) > 20.0)
	ok("Hand: Kupplungs-Wheelie geht genauso", gut == 3, "%d/3" % gut)
	# echte Kupplung
	mount("serie", "s51", 0.6, false); b.motor.echt = true; await place(0, 0); b.motor.gear = 1; launch(25 / 3.6); b.drive = {gas = 0.5}; await warte(0.6); var g: int = b.motor.gear; b.motor.shift(1); await warte(0.4)
	var ohne: bool = b.motor.gear == g; b.drive = {gas = 0.2, kupplung = 1.0}; await warte(0.2); b.motor.shift(1); await warte(0.4); ok("Echt: nur mit Kupplung", ohne and b.motor.gear == g + 1, "Gang %d -> %d" % [g, b.motor.gear])
	await place(0, 0); b.motor.echt = true; b.drive = {kupplung = 1.0}; await warte(0.4); b.motor.gear = 1; events.clear(); b.drive = {gas = 0.0}; await warte(0.8)
	ok("Echt: ohne Gas einkuppeln wuergt ab", b.motor.aus and not b.st.engine_on and rufe().size() == 1, str(rufe())); b.drive = {gas = 0.6}; await warte(1.5); ok("bleibt aus ohne Kupplung", b.motor.aus and kmh() < 5.0)
	b.drive = {kupplung = 1.0, gas = 0.6}; var t := await sim(3.0, func(_t): return not b.motor.aus); await warte(0.3); ok("Antreten mit Kupplung + Gas", t < 1.2 and b.st.engine_on and b.st.rpm > 1200, "%.2f s, %d U/min" % [t, b.st.rpm])
	b.drive = {gas = 0.8}; await warte(3.0); ok("Echt: faehrt danach los", kmh() > 8.0 and not b.motor.aus and not b.st.crashed, "%.0f km/h" % kmh())
	await place(0, 0); b.motor.echt = true; b.motor.gear = 1; b.drive = {kupplung = 1.0}; await warte(1.0); b.drive = {gas = 0.0}; await warte(1.2); var aus: bool = b.motor.aus; b.motor.auto = true; b.drive = {gas = 0.6}; await warte(1.6); ok("Automatik an: springt von selbst wieder an", aus and not b.motor.aus and kmh() > 2.0, "vorher aus %s, danach aus %s, %.1f km/h" % [aus, b.motor.aus, kmh()])
	# Tasten
	mount("serie"); await place(0, 0); b.drive = {}; b.input_enabled = true; game.settings.kupplung_echt = false; game.settings.auto_shift = true; await warte(0.6); events.clear(); var auto0: bool = b.motor.auto
	taste("schaltmodus", true); await warte(0.05); taste("schaltmodus", false); await warte(0.3); ok("Taste schaltmodus", auto0 and not b.motor.auto and not game.settings.auto_shift and rufe().size() == 1, str(rufe()))
	b.motor.gear = 2; await warte(0.3); events.clear(); taste("hoch", true); await warte(0.05); taste("hoch", false); taste("runter", true); await warte(0.05); taste("runter", false); await warte(0.6); ok("Tastatur: schnell hoch und runter schaltet nur", not b.motor.auto and rufe().is_empty() and b.motor.gear == 2, "Gang %d" % b.motor.gear)
	pad(13, true); await warte(0.05); pad(14, true); await warte(0.05); pad(13, false); pad(14, false); await warte(0.6); ok("Pad: runter + hoch zusammen = umschalten, Gang bleibt", b.motor.auto and rufe().size() == 1, "%s, Gang %d" % [rufe(), b.motor.gear])
	# Automatik an: Hoch und Runter schalten nicht, der Hinweis kommt einmal
	b.set("_auto_gesagt", false); b.motor.gear = 2; events.clear(); var gaenge := {}
	for i in 3:
		for x: String in ["hoch", "runter"]: b.motor.gear = 2; b.motor._wait = 9.0; taste(x, true); await warte(0.05); taste(x, false); await warte(0.3); gaenge[b.motor.gear] = true
	ok("Automatik: Tasten schalten nicht, ein Hinweis je Sitzung", b.motor.auto and gaenge.keys() == [2] and rufe().size() == 1 and "Einstellungen > Fahren" in str(rufe()), "Gaenge %s %s" % [gaenge.keys(), rufe()])
	# Lernhinweis: hoechstens dreimal, nur schwaches Moped, nicht im Alltag
	await bau("s51", leiter("s51")[-1][1]); game.state.erase("lern"); await place(0, 0); events.clear(); b.drive = {gas = 1.0, hinten = 1.0}; await sim(2.0, func(_t): return b.st.crashed); var stark := rufe().size()
	mount("serie"); await place(0, 0); events.clear(); b.drive = {gas = 1.0}; await warte(3.0); var normal := rufe().size()
	for i in 5: await place(0, 0); b._lern_pause = 0.0; b.drive = {gas = 1.0, hinten = 1.0}; await warte(2.5); if args.has("lang"): print("     ", game.state.get("lern"), " ", rufe().size(), " t ", b._lern_t, " pause ", b._lern_pause, " seit ", b.motor.seit_knall, " kraft ", b.kraft, " held ", b._held, " v ", b.st.speed, " art ", b.st.wheelie_art)
	ok("Lernhinweis dreimal", stark == 0 and normal == 0 and rufe().size() == 3, "%d stark, %d normal, %d-mal, %s" % [stark, normal, rufe().size(), rufe().slice(0, 1)])
	game.state.erase("lern"); b._kann = ""; await place(0, 0); events.clear(); await ablauf({halten = 0.4, dauer = 3.0}); b._lern_pause = 0.0; await place(0, 0); b.drive = {gas = 1.0, hinten = 1.0}; await warte(2.5); ok("Wer es kann, bekommt keinen Hinweis", not "Zu wenig Kraft" in str(rufe()), str(rufe()))
	if alt != "": var fa := FileAccess.open(datei, FileAccess.WRITE); fa.store_string(alt); fa.close()
	elif FileAccess.file_exists(datei): DirAccess.remove_absolute(datei)
func pad(i: int, an: bool) -> void: var e := InputEventJoypadButton.new(); e.button_index = i as JoyButton; e.device = 0; e.pressed = an; Input.parse_input_event(e)
## Echte Kupplung: Anfahren mit gehaltenem Gewicht, im Stand einschalten, Gas im Leerlauf. Dazu: Der Wheelie aus dem Stand zaehlt ohne Luecke
func t_echt() -> void:
	horche(); crash_frei(); game.player = b
	for bk in ["s51", "star", "schwalbe", "sr50"]:                # 0.2.2 Teil F: Serie braucht rund 0,6 s gezogene Kupplung, bis die Drehzahl reicht (vorher 0,5 s, dem Star mit 3,4 PS fehlte das letzte Stueck)
		for halt in [0.5, 4.0]:
			mount("serie", bk, 0.6, false); b.motor.echt = true; await place(0, 0); b.motor.echt = true; b.motor.gear = 1; b.drive = {kupplung = 1.0}; await warte(0.3); var m := {p = 0.0, sturz = false, luecken = 0, an = false, boden = 0.0}
			await sim(4.5, func(t):
				b.drive = {gas = 1.0, kupplung = 1.0 if t < 0.65 else 0.0, hinten = 1.0 if t >= 0.65 and t < 0.65 + halt else 0.0}; m.p = maxf(m.p, b.st.pitch); m.sturz = m.sturz or b.st.crashed
				if b.wf.contact: m.boden = t
				if m.an and not b.st.wheelie and t - m.boden > 0.12 and b.st.pitch > 0.15: m.luecken += 1
				m.an = b.st.wheelie; return b.st.crashed)
			ok("%s echte Kupplung, Gewicht %.1f s gehalten" % [bk, halt], not m.sturz and deg(m.p) > 6.0 and deg(m.p) < 40.0 and m.luecken == 0, "%.0f°, Anzeige setzt %d-mal aus" % [deg(m.p), m.luecken])
	# im Stand einschalten: Leerlauf statt abwuergen. Gas im Leerlauf: Hinweis
	mount("serie", "s51", 0.6, false); await place(0, 0); b.drive = {}; b.input_enabled = true; await warte(0.4); events.clear(); game.settings.kupplung_echt = true; await warte(1.2)
	ok("Echt im Stand eingeschaltet: laeuft weiter im Leerlauf", b.motor.gear == 0 and not b.motor.aus and rufe().is_empty(), "Gang %d %s" % [b.motor.gear, rufe()])
	taste("gas", true); await warte(1.6); taste("gas", false); ok("Gas im Leerlauf: Hinweis, Moped steht", rufe().size() == 1 and str(rufe()[0][1]) == "Leerlauf" and kmh() < 1.5, "%s %.1f km/h" % [rufe(), kmh()]); game.settings.kupplung_echt = false
	# Kupplung nur am Pad belegt: im Hinweis steht der Pad-Knopf, nie ein Strich
	var Eingabe: GDScript = load("res://scripts/core/input_setup.gd"); game.settings.keys = {kupplung = ["joy:9"]}; Eingabe.setup(); var n: String = Eingabe.label("kupplung"); var leer: String = Eingabe.belegt("kupplung"); game.settings.keys = {}; Eingabe.setup()
	ok("Hinweis nennt immer eine Taste", n == "LB" and leer == "–" and Eingabe.label("kupplung") == "Shift" and Eingabe.label("gewicht_hinten") == "Strg" and Eingabe.label("gewicht_vorn") == "C", "%s / %s" % [n, leer])
func crash_frei() -> void: b.drive = {gas = 0.0}; game.player = b

## Dyno sagt dasselbe wie die Fahrphysik: 0 nur Kupplung, 1 Gas + Gewicht, 2 Gas allein
func t_dyno() -> void:
	for bk: String in ["s51", "schwalbe", "sr50", "beta"]:
		for n: String in ["serie", "3", "70er", "voll"]:
			var a := []; var c := {}
			for h: float in [0.0, 1.0]: await bau(bk, teile(bk, n)); c = game.state.bikes[bk]; launch(4 / 3.6); var m := {p = 0.0}; b.drive = {gas = 1.0, hinten = h}; await sim(3.0, func(_t): m.p = maxf(m.p, b.st.pitch); return b.st.crashed); a.append(deg(m.p))
			var ist := 2 if a[0] > 9.0 else (1 if a[1] > 15.0 else 0); var st: int = Dyno.wheelie_stufe(c); var knapp: bool = Dyno._hebt(Motor.params(c)).any(func(x): return absf(x / Motor.GAS_REICHT - 1.0) < 0.05); ok("%s %s: %s" % [bk, n, Dyno.wheelie_art(c)], ist == st or knapp, "Kennzahl %.2f, nur Gas %.0f°, mit Gewicht %.0f°, gemessen Stufe %d, Pruefstand %d" % [Dyno.hebt(c), a[0], a[1], ist, st])
	for bk: String in game.catalog.bikes: ok("%s Serie" % bk, Dyno.wheelie_stufe(game.stock_config(bk)) == (2 if game.elektrisch(bk) else 0), Dyno.wheelie_art(game.stock_config(bk)))

func zeile(r: Dictionary) -> String: return "max %3.0f° nach %.2f s, am Stueck %.1f s, Drehzahl %5d, %2.0f -> %2.0f km/h, Gang %d, Schlupf %.1f%s" % [deg(r.max), r.tmax, r.bmax, r.rpm, r.v, r.v1, r.gang, r.slip, "  STURZ " + b.crash.reason if r.sturz else ""]

## SCRAPE (0.2.2, Teil B): Der nachgemachte Tastatur-Fahrer (250 ms Reaktion) geht ueber den Kipppunkt, kratzt mit kurzen Gas-Tippern, holt sie mit S wieder in den Wheelie und setzt ab
func t_scrape() -> void:
	for x: Array in [["s51", "voll"], ["beta", "voll"], ["eride", "serie"]]:
		var gut := 0; var wieder := 0; var z := []
		for i in 10:
			await bau(x[0], teile(x[0], x[1])); await warte(0.4); var r := await ein_scrape(0.25, i + 1); gut += int(r.sc >= 2.0 and r.sturz == ""); wieder += int(r.wieder); z.append("%.1f%s" % [r.sc, "x" if r.sturz != "" else ""])
		ok("%s %s: kratzt 2 s und kommt heil herunter" % x, gut >= 6, "%d/10 %s" % [gut, " ".join(z)]); ok("%s %s: S holt sie zurueck in den Wheelie" % x, wieder >= 6, "%d/10" % wieder)
		await bau(x[0], teile(x[0], x[1])); await warte(0.4); var v := await ein_scrape(0.25, 1, false, true); ok("%s %s: nur Vollgas fliegt nach hinten" % x, v.sturz == "ueberschlag" and v.sc < 4.5, "%.1f s gekratzt" % v.sc)      # Nacht 0.2.2 Teil 2a: bis weit ueber 90 Grad bleibt sie fahrbar, erst Dauer-Vollgas wirft ihn ab. Das Heck setzt bei der S51 schon mit 54 Grad auf, darum mehr als die alten 1,6 s
	var arten := []; var horch := func(k: String, p: int, txt: String) -> void: arten.append([k, p, txt])
	root.get_node("Events").stunt.connect(horch); await bau("s51", teile("s51", "voll")); await warte(0.4); await ein_scrape(0.25, 2); b.drive = {gas = 0.2}; await warte(2.5); root.get_node("Events").stunt.disconnect(horch)
	ok("Scrape zaehlt als eigener Trick", arten.any(func(q: Array) -> bool: return q[0] == "scrape" and q[1] > 100 and str(q[2]).begins_with("Scrape ")), str(arten))
	await bau("s51", teile("s51", "voll"), 1.0); await warte(0.4); var l := await ein_scrape(0.25, 1, false, true); ok("Leicht: Kratzen geht, Ueberschlag nie", l.sturz == "" and l.sc > 3.0, "%.1f s" % l.sc)
	for bk: String in game.catalog.bikes: await bau(bk, []); await warte(0.4); ok("%s: Heck gemessen" % bk, b.heck.fertig and b.heck.teil != "" and b.heck.th > b.heck._kipp + 0.05 and b.heck.th < 1.7, "%.0f° mit %s" % [deg(b.heck.th), b.heck.teil])

## STOPPIE zum Selberhalten (0.2.2, Teil C): 250 ms Reaktion, tippt S nach. Jedes Moped, auch E Ride und Handschaltung
func t_stoppie_halten() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else game.catalog.bikes.keys()):
		var gut := 0; var z := []
		for i in 6: await bau(bk, []); var r := await ein_stoppie([45.0, 52.0, 60.0][i % 3], 0.25, i + 1); gut += int(r.t >= 2.0 and r.sturz == ""); z.append("%.1f%s" % [r.t, "x" if r.sturz != "" else ""])
		ok("%s: Stoppie 2 s halten" % bk, gut >= 5, "%d/6 %s" % [gut, " ".join(z)])
	await bau("s51", []); var h := await ein_stoppie(50.0, 0.25, 1, false, true); ok("nur halten: ueber den Lenker, mit Vorwarnung", h.sturz == "lenker" and h.warn >= 0.5, "Vorwarnung %.2f s" % h.warn)

## Nach der Ecke W: jeder volle Umbau muss sofort schneller werden (27.12.: S51, Schwalbe, SR50 und Jetforce hingen eine Sekunde lang bei 20 km/h, die staerkste S51 kam schlechter weg als die Serie). Die Serien-S51 ist der Massstab
func t_nach_ecke() -> void:
	mount("serie", "s51"); var serie: Array = await _aus_ecke(); ok("s51 serie zieht nach der Ecke", serie[1] - serie[0] > 3.0, "nach 1 s +%.1f km/h" % (serie[1] - serie[0]))
	for bk: String in ["s51", "schwalbe", "sr50", "jet", "ninja", "r125", "beta"]:
		await bau(bk, leiter(bk)[-1][1]); var o: Array = await _aus_ecke()
		ok(bk + " voll umgebaut zieht nach der Ecke sofort", o[2] - o[0] > 1.0 and o[1] - o[0] > maxf(6.0, serie[1] - serie[0]), "nach 0,5 s +%.1f, nach 1 s +%.1f km/h (Serien-S51 +%.1f), Tempo alle 0,25 s: %s" % [o[2] - o[0], o[1] - o[0], serie[1] - serie[0], o[3]])
	# E Ride: richtige Ecke = die Kraft kommt weich, aber nach gut einer Sekunde ist sie da. Kurze Korrektur auf der Geraden = sie zieht einfach weiter
	mount("serie", "eride"); var e: Array = await _aus_ecke(); ok("eride zieht nach der Ecke weich an und ist dann da", e[1] - e[0] > 7.0 and e[4] < 1.5, "nach 1 s +%.1f km/h, +20 nach %.2f s: %s" % [e[1] - e[0], e[4], e[3]])
	for v: float in [18.0, 28.0]:
		b.motor.auto = true; await place(0, 0); launch(v / 3.6); await sim(0.7, func(_t): _rolle(v); return false); await sim(0.35, func(_t): b.drive = {gas = 1.0}; return false)
		var v0: float = b._v.length(); await sim(1.0, func(t: float): b.drive = {gas = 1.0, lenk = 1.0 if t < 0.4 else 0.0}; return b.st.crashed); var d: float = (b._v.length() - v0) * 3.6
		ok("eride %.0f km/h Vollgas, 0,4 s korrigiert: kein Aussetzer" % v, d > 28.0, "nach 1 s +%.0f km/h (vorher +20, ohne Bremse +34)" % d)
func _rolle(v: float, lenk := 0.0) -> void: b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.9 + 0.25, 0.0, 1.0), lenk = lenk}
## 1,5 s mit 22 km/h durch die Ecke, die letzten 0,4 s schon W, dann nur W. Zurueck: Tempo am Ausgang, nach 1 s, nach 0,5 s, Verlauf, s bis +20 km/h
func _aus_ecke() -> Array:
	b.motor.auto = true; await place(0, 0); launch(22.0 / 3.6); await sim(0.7, func(_t): _rolle(22.0); return false); await sim(1.1, func(_t): _rolle(22.0, 1.0); return false); await sim(0.4, func(_t): b.drive = {gas = 1.0, lenk = 1.0}; return false)
	var v0: float = b._v.length() * 3.6; var o := {v5 = v0, v10 = v0, z = "", t20 = 9.0, n = 0}
	await sim(2.0, func(t: float):
		b.drive = {gas = 1.0}; var v: float = b._v.length() * 3.6; if t <= 0.5: o.v5 = v
		if t <= 1.0: o.v10 = v
		if v > v0 + 20.0 and o.t20 > 8.0: o.t20 = t
		if o.n % 15 == 0: o.z += "%.0f " % v
		o.n += 1; return b.st.crashed)
	return [v0, o.v10, o.v5, o.z, o.t20]
