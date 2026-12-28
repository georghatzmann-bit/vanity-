extends "res://dev/test_verschleiss.gd"
## Einfahren und unfertiges Moped (scripts/bike/verschleiss.gd, bike/motorsatz.gd). Echte Fahrt mit Physik, dazu viele Fahrten nur gerechnet.
##   cd game && XDG_DATA_HOME=... godot --headless --fixed-fps 60 --path . --script res://dev/test_einfahren.gd -- [--only=start,normal,vollgas,kurz,teile,regeln,baustelle,mopeds,schaltart,alltag] [--mopeds=s51,habicht] [--alle=1]
var Um: GDScript                    ## umbau.gd braucht den Autoload Game, darum erst zur Laufzeit
var Sa: GDScript
var eco: Node
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Um = load("res://scripts/ui/umbau.gd"); Sa = load("res://scripts/bike/motorsatz.gd"); game = root.get_node("Game"); ev = root.get_node("Events"); game.state = game.new_state(); game.settings.verschleiss = "normal"; root.get_node("Geo").free()
	ev.toast.connect(func(a, t, k): rufe.append([a, t, k])); ev.say.connect(func(w, t, _s): sprueche.append([w, t]))
	Eingabe.setup(); world = Node3D.new(); root.add_child(world); _box(Vector3(6000, 2, 16000), Vector3(0, -1, 0)); await physics_frame
	eco = load("res://scripts/career/economy.gd").new(); root.add_child(eco)
	b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b; b.setup(game.config()); v = b.verschleiss; v.immer = true
	for n in (Array(str(args.only).split(",")) if args.has("only") else ["start", "normal", "vollgas", "kurz", "teile", "regeln", "baustelle", "mopeds", "schaltart", "alltag"]): print("\n== ", n); await call("t_" + n)
	print("\ntest_einfahren: %d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))

func _satz(bk := "s51", z := "zyl_70") -> void:
	await frisch(bk, [], 90000); var r: Dictionary = Um.montiere(eco, bk, [z]); if not r.ok: print("   montiere: ", r)
	b.setup(game.config()); v.umgebaut(); await sim(0.3)
func _titel() -> Array: return rufe.map(func(r: Array) -> String: return r[0])
## Fahrer haelt ein Tempo: Gas nach Abstand, sonst Rollen
func _tempo(kmh: float) -> Dictionary: var d: float = kmh / 3.6 - b.st.speed; return {gas = clampf(0.25 + d * 0.35, 0.0, 1.0), bremse = clampf(-d * 0.2 - 0.3, 0.0, 0.6)}
func _x() -> float: return b.motor.rpm() / float(b.p.n_welle)
func t_start() -> void:
	await frisch(); ok("Startmoped ist eingefahren", v.einfahren().is_empty() and is_equal_approx(v.faktor.leistung, 1.0), str(v.einfahren()))
	await _satz(); var e: Dictionary = v.einfahren(); ok("Neuer 70er: 10 Minuten", not e.is_empty() and is_equal_approx(e.rest, 600.0) and e.anteil == 0.0 and e.stufe == 0, str(e)); ok("Neu zieht er einen Hauch schwaecher", v.faktor.leistung > 0.95 and v.faktor.leistung < 0.98, str(v.faktor.leistung))
	await sim(5.0); ok("Stehen zaehlt nicht", v.einfahren().rest == 600.0, str(v.einfahren().rest))
## Stadtfahrt mit Ampeln, echte Physik; danach der Rest gerechnet
func t_normal() -> void:
	await _satz(); rufe.clear(); var xs := []; var gas0: float = v.einfahren().rest; var t := 0.0; var faehrt := 0.0; var mx := 0.0
	for runde in 3:
		for ab: Array in [[45.0, 14.0], [30.0, 5.0], [50.0, 14.0], [0.0, 5.0]]:
			var z := 0.0
			while z < ab[1]: b.drive = _tempo(ab[0]) if ab[0] > 0.0 else {bremse = 0.7}; await physics_frame; z += TICK; t += TICK; var x := _x() if b.motor.running else 0.0; mx = maxf(mx, x); faehrt += TICK if absf(b.st.speed) > 1.5 else 0.0; if int(t * 10.0) != int((t - TICK) * 10.0): xs.append(x if absf(b.st.speed) > 1.5 else -1.0)
	var weg: float = gas0 - v.einfahren().rest; ok("Zaehlt genau die Zeit, in der es rollt", absf(weg - faehrt) < 0.6, "%.1f s gezaehlt, %.1f s gerollt von %.1f" % [weg, faehrt, t]); ok("Stadtfahrt: nur der Hinweis am Anfang", _titel() == ["Neuer Kolben und Zylinder"], str(rufe)); print("   hoechste Drehzahl %.2f, Konto %.1f" % [mx, v._ein_zu])
	var i := 0; var n := 0.0; while not v.einfahren().is_empty() and n < 2000.0: v._ein_takt(0.1, xs[i] >= 0.0, maxf(xs[i], 0.0)); i = (i + 1) % xs.size(); n += 0.1
	ok("Nach 10 Minuten Fahrt eingefahren, ohne eine Warnung", _titel() == ["Neuer Kolben und Zylinder", "Eingefahren"] and v.einfahren().is_empty(), "%s nach %.0f s" % [_titel(), n + t]); ok("Danach zieht er voll", is_equal_approx(v.faktor.leistung, 1.0), str(v.faktor.leistung)); ok("Nichts kaputt", v.defekte().is_empty())
func t_vollgas() -> void:
	await _satz(); rufe.clear(); var t := 0.0; var wann := {}; var x0 := 0.0
	while t < 200.0 and not wann.has("Kolben geklemmt"):
		b.drive = {gas = 1.0}; await physics_frame; t += TICK; x0 = maxf(x0, _x()); if absf(b.global_position.z) > 6500.0: b.global_position.z = 0.0
		for r: String in _titel(): if not wann.has(r): wann[r] = snappedf(t, 0.1); print("   %5.1f s  %s  (%d km/h, Drehzahl %.2f)" % [t, r, b.st.speed * 3.6, _x()])
	ok("Dauervollgas: erst zwei Warnungen, dann klemmt er", wann.has("Nicht so hoch drehen") and wann.has("Gas weg!") and wann.get("Gas weg!", 0.0) - wann.get("Nicht so hoch drehen", 99.0) > 10.0 and wann.get("Kolben geklemmt", 999.0) - wann.get("Gas weg!", 0.0) > 15.0, "%s, hoechstens %.2f" % [wann, x0])
	if wann.has("Kolben geklemmt"): await sim(1.0); ok("Er steht fest und rollt aus", b.klemmer > 0.0); await sim(v.klemm_s() + 2.0, {gas = 0.4}); ok("... und laeuft danach wieder", v.fahrbereit() and b.klemmer <= 0.0 and v.defekte().any(func(d: Dictionary) -> bool: return str(d.id).begins_with("kolben_klemmer")), str(v.defekte().map(func(d: Dictionary) -> String: return d.id)))
	# viele Fahrten gerechnet: wann klemmt er bei Dauervollgas, und wer nach der Warnung vom Gas geht?
	var zeiten := []; var brav := 0
	for k in 60:
		await _satz_leise(); v._frng.seed = k; b.klemmer = 0.0; var s := 0.0; while s < 600.0 and b.klemmer <= 0.0: v._ein_takt(0.1, true, x0); s += 0.1
		zeiten.append(s); await _satz_leise(); b.klemmer = 0.0; s = 0.0; var ruhe := 0.0
		while s < 600.0 and b.klemmer <= 0.0: ruhe = 15.0 if v._ein_warn > 0 and ruhe <= 0.0 else maxf(0.0, ruhe - 0.1); v._ein_takt(0.1, true, 0.6 if ruhe > 0.0 else x0); s += 0.1
		brav += int(b.klemmer <= 0.0)
	b.klemmer = 0.0; zeiten.sort(); print("   Dauervollgas klemmt nach %.0f / %.0f / %.0f s (frueh, Mitte, spaet)" % [zeiten[0], zeiten[30], zeiten[-1]]); ok("Nie vor einer Minute", zeiten[0] > 60.0); ok("Wer bei der Warnung vom Gas geht, dem klemmt er nie", brav == 60, "%d von 60" % brav)
func _satz_leise() -> void: v._f.ein[str(v._conf.parts.kolben)] = 600.0; v._f.ein[str(v._conf.parts.zylinder)] = 600.0; v._ein_zu = 0.0; v._ein_warn = 0; v._f.liste.clear(); v._f.klemmt = 0.0
## Ueberholen: alle halbe Minute 10 s ausdrehen
func t_kurz() -> void:
	await _satz(); rufe.clear(); var s := 0.0; while s < 700.0: v._ein_takt(0.1, true, 0.95 if fmod(s, 30.0) < 10.0 else 0.62); s += 0.1
	ok("Kurz hochdrehen verzeiht er", _titel() == ["Neuer Kolben und Zylinder", "Eingefahren"], str(_titel()))
func t_teile() -> void:
	await _satz(); v._ein_takt(100.0, true, 0.5); ok("100 s gefahren", is_equal_approx(v.einfahren().rest, 500.0)); game.state = JSON.parse_string(JSON.stringify(game.state)); v._binde(game.state.bikes.s51); ok("Gespeichert und geladen", is_equal_approx(v.einfahren().rest, 500.0), str(v.einfahren()))
	Um.original(eco, "s51"); v.umgebaut(); ok("Alter Motor: nichts einzufahren", v.einfahren().is_empty()); Um.montiere(eco, "s51", ["zyl_70"]); v.umgebaut(); ok("Wieder der 70er: macht da weiter", is_equal_approx(v.einfahren().get("rest", 0.0), 500.0), str(v.einfahren()))
	Um.montiere(eco, "s51", ["kol_sport_45"]); v.umgebaut(); ok("Nur neuer Kolben: wieder 10 Minuten", is_equal_approx(v.einfahren().rest, 600.0)); rufe.clear(); v._ein_takt(0.1, true, 0.5); ok("Der Satz nennt, was neu ist", not _titel().is_empty() and str(_titel()[0]).begins_with("Neuer"), str(_titel()))
	await frisch(); v.bestrafe("kolben_fresser"); game.state.money = 3000; ok("Repariert mit neuem Kolben: einfahren", v.reparieren("kolben", "selbst") and v.einfahren().get("rest", 0.0) == 600.0, str(v.einfahren()))
	var c: Dictionary = game.stock_config("s51"); c.parts.merge({zylinder = "zyl_70", kolben = "kol_stock_45", kopf = "kpf_stock_45"}, true); c.pannen = {v = 2, last = {}, liste = [], saat = 5}; game.state = game.new_state(); game.state.bikes = {s51 = c}; game.state.owned = {s51 = {kol_sport_45 = true}}; b.setup(c); await sim(0.3); ok("Alter Stand mit 70er: schon eingefahren", v.einfahren().is_empty() and v.faktor.leistung == 1.0, str(v.einfahren()))
	Um.montiere(eco, "s51", ["kol_sport_45"]); v.umgebaut(); ok("... auch der Kolben aus dem alten Regal", v.einfahren().is_empty(), str(v.einfahren()))
func t_regeln() -> void:
	await _satz(); game.runden_regeln = game.eigene_regeln(); game.runden_regeln.verschleiss = "aus"; await sim(0.3); ok("Runde ohne Schaeden: kein Balken", v.einfahren().is_empty()); rufe.clear(); await sim(20.0, {gas = 1.0}); ok("... und kein Wort", rufe.is_empty() and b.motor.running, str(rufe)); game.runden_regeln = {}; await sim(0.3); ok("Danach geht es weiter wie vorher", v.einfahren().get("rest", 0.0) > 590.0, str(v.einfahren()))
	await frisch("eride", ["er_kra_44"]); await sim(3.0, {gas = 1.0}); ok("E Ride: nichts einzufahren", v.einfahren().is_empty())
func t_baustelle() -> void:
	for aus in [false, true]:
		await frisch("s51", [], 5000); eco.kaufen("zyl_70"); if aus: game.runden_regeln = game.eigene_regeln(); game.runden_regeln.verschleiss = "aus"
		var w := "ohne Schaeden: " if aus else ""; var r: Dictionary = Um.baue_ein(eco, "s51", ["zyl_70"]); ok(w + "Zylinder allein geht rein, es fehlen Kolben und Kopf", r.ok and r.fehlt.size() == 2, str(r).left(200)); b.setup(game.config()); await sim(0.5); rufe.clear(); await sim(4.0, {gas = 1.0}); ok(w + "Springt nicht an", not b.motor.running or b.motor.tot, "%s %.1f km/h" % [b.motor.running, b.st.speed * 3.6]); ok(w + "Es steht da, was fehlt", rufe.any(func(q: Array) -> bool: return q[0] == "Springt nicht an" and str(q[1]).contains("Kolben 45")), str(rufe)); ok(w + "Man kann es noch schieben", absf(b.st.speed) < 4.0)
		game.state = game._heile(JSON.parse_string(JSON.stringify(game.state))); ok(w + "Speichern und laden: immer noch unfertig, nichts geschenkt", Sa.baustelle(game.config()).size() == 2 and not eco.besitzt("kol_stock_45", "s51")); b.setup(game.config()); await sim(0.5)
		game.state.money = 0; r = Um.original(eco, "s51"); b.setup(game.config()); await sim(0.5); ok(w + "Zurueck auf Original geht ohne Geld", r.ok and r.preis == 0 and Sa.baustelle(game.config()).is_empty() and not game.config().has("baustelle"), str(r)); await sim(6.0, {gas = 1.0}); ok(w + "... und faehrt wieder", b.st.speed > 5.0, "%.1f km/h" % (b.st.speed * 3.6)); ok(w + "Zylinder liegt im Regal", eco.besitzt("zyl_70", "s51"))
		game.state.money = 500; b.teleport(Vector3.ZERO, 0.0); Um.baue_ein(eco, "s51", ["zyl_70"]); eco.kaufen("kol_stock_45"); r = Um.baue_ein(eco, "s51", ["kol_stock_45"]); ok(w + "Einer weniger", r.fehlt.size() == 1, str(r).left(160)); eco.kaufen("kpf_stock_45"); r = Um.baue_ein(eco, "s51", ["kpf_stock_45"]); b.setup(game.config()); await sim(0.5); ok(w + "Alles drin", r.fehlt.is_empty() and not game.config().has("baustelle")); await sim(6.0, {gas = 1.0}); ok(w + "... faehrt mit dem 70er", b.st.speed > 5.0 and game.config().parts.zylinder == "zyl_70", "%.1f km/h" % (b.st.speed * 3.6)); game.runden_regeln = {}
## Jedes Moped mit neuem Zylinder: 50 km/h im letzten Gang ist immer in Ordnung
func t_mopeds() -> void:
	for q: Array in [["s51", "zyl_70"], ["schwalbe", "zyl_70"], ["star", "zyl_70"], ["sr50", "zyl_70"], ["beta", "bt_zyl_70"], ["ninja", "ni_zyl_150"], ["r125", "yr_zyl_155"], ["jet", "jt_zyl_70"]]:
		if not game.catalog.bikes.has(q[0]): continue
		var z: String = q[1]; if not z in Um.passende("zylinder", q[0]): z = Um.passende("zylinder", q[0]).filter(func(i: String) -> bool: return int(Um.teil(i).price) > 0)[0]
		await _satz(q[0], z); rufe.clear(); var mx := 0.0; var t := 0.0; while t < 25.0: b.drive = _tempo(50.0); await physics_frame; t += TICK; if t > 12.0: mx = maxf(mx, _x())
		ok("%s mit %s: 50 km/h ohne Warnung" % [q[0], z], mx < v.EIN_HOCH + 0.04 and rufe.size() == 1 and v._ein_zu < 15.0, "Drehzahl %.2f bei %d km/h, Konto %.1f, %s" % [mx, b.st.speed * 3.6, v._ein_zu, _titel()])
## Die Warnung raet nur, was gerade geht: hochschalten nur bei Handschaltung und wenn noch ein Gang da ist. Der Pfeil am Tacho kommt dann rechtzeitig
func t_schaltart() -> void:
	for q: Array in [["Automatik, 3. Gang", true, 3, "Geh etwas vom Gas.", "Weniger Gas"], ["Hand, 3. Gang", false, 3, "Schalte einen Gang hoch.", "Schalte hoch"], ["Hand, letzter Gang", false, 4, "Geh etwas vom Gas.", "Weniger Gas"]]:
		await _satz("s51", "zyl_60"); rufe.clear(); b.motor.auto = q[1]; b.motor.gear = q[2]; var n := 0
		while v._ein_warn == 0 and n < 1000: v._ein_takt(0.1, true, 0.85); n += 1
		var e: Dictionary = v.einfahren(); ok(q[0] + ": " + q[3], str(rufe[-1][1]).ends_with(q[3]) and e.kurz == q[4] and str(e.text).ends_with(q[3]), "%s | %s" % [rufe[-1], e])
	await _satz("s51", "zyl_60"); b.motor.auto = false; var ab := 0.0; var t := 0.0; b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b.motor.gear = 1
	while t < 12.0 and ab == 0.0: b.drive = {gas = 1.0}; await physics_frame; t += TICK; if b.motor.hinweis() > 0.55 and b.st.speed > 1.0: ab = _x()
	ok("Hand: der Pfeil zum Hochschalten kommt, bevor es zu viel wird", ab > 0.6 and ab < v.EIN_HOCH + 0.03, "bei %.2f" % ab); b.motor.auto = true
## Alltag mit der echten Taste W und der Automatik wie ab Werk: im Ort zwischen 42 und 51 km/h. Ohne --alle nur die Zylinder, die hoch drehen (nur die waren knapp)
func t_alltag() -> void:
	var l: Array = Array(str(args.mopeds).split(",")) if args.has("mopeds") else game.catalog.bikes.keys()
	for bk: String in l:
		if not game.catalog.bikes[bk].stock.has("zylinder"): continue
		for z: String in Um.passende("zylinder", bk):
			if int(Um.teil(z).get("price", 0)) <= 0: continue
			await _satz(bk, z); var mo: RefCounted = b.motor; if not args.has("alle") and (mo.vario or float(mo._hoch[-2]) < 0.80 * float(b.p.n_welle)): continue
			rufe.clear(); b.drive = {}; mo.auto = true; v.sperre = true; var gas := true; Input.action_press("gas"); var t := 0.0; var xs := []; var gg := {}; var schnell := 0.0
			while t < 40.0:
				var kmh: float = b.st.speed * 3.6; var soll := false if kmh > 51.0 else true if kmh < 42.0 else gas; schnell = maxf(schnell, kmh)
				if soll != gas: gas = soll; (Input.action_press if gas else Input.action_release).call("gas")
				await physics_frame; t += TICK; if t > 14.0 and int(t * 10.0) != int((t - TICK) * 10.0): xs.append(_x()); gg[b.st.gear] = true
			Input.action_release("gas"); v.sperre = false; _satz_leise(); rufe.clear(); b.klemmer = 0.0; var n := 0.0; var i := 0
			while n < 900.0 and not v.einfahren().is_empty() and b.klemmer <= 0.0: v._ein_takt(0.1, true, xs[i]); i = (i + 1) % xs.size(); n += 0.1
			ok("%s mit %s: im Ort nur der Balken" % [bk, z], _titel() == ["Eingefahren"] and schnell > 44.0, "%s, bis %d km/h, Gaenge %s, Drehzahl bis %.2f" % [_titel(), schnell, gg.keys(), xs.max()])
