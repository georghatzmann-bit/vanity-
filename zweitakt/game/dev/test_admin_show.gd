extends SceneTree
## ADMIN-SHOW ohne Bild: Geldregen nie ueber dem Wert, Mehr Geld nur fuer Verdientes, Paket passt immer und bleibt im Regal, Wetter und Uhrzeit kommen zurueck, Abbruch, Nachzuegler.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://dev/test_admin_show.gd [-- --only=regen,mal,paket,wetter,feuer,takt,abbruch --laut --lose=40]
var g: Node; var ev: Node; var args := {}; var zahl := 0; var fehl := 0; var w: Node3D; var sh: Node; var eco: Node; var jobs: Node; var Paket: GDScript; var U: GDScript; var mann: Puppe; var himmel: Himmelsfalle
class Boden extends Node3D:
	func ground_y(_x: float, _z: float, _h := INF) -> float: return 0.0
	func normal(_x: float, _z: float) -> Vector3: return Vector3.UP
class Puppe extends Node3D:
	var v := Vector3.ZERO; var st: RefCounted = (load("res://scripts/bike/bike_state.gd") as GDScript).new()
	func _process(dt: float) -> void: position += v * dt
	func set_input_enabled(_b: bool) -> void: pass
## Verhaelt sich wie world/sky.gd, ohne Texturen und Licht
class Himmelsfalle extends Node3D:
	signal blitz_schlag(e: float)
	const WETTER := {klar = {nass = 0.0, nebel = .1}, wolkig = {nass = 0.0, nebel = .1}, regen = {nass = 1.0, nebel = .2}, nebel = {nass = .3, nebel = 1.0}, gewitter = {nass = 1.0, nebel = .3}}
	var hour := 15.0; var weather := "klar"; var zeitraffer := 30.0; var _fest := ""; var _w := {nass = 0.0, nebel = .1}; var _wett_t := 600.0; var _bl_n := 0; var _bl_w := 0.0; var _last := 1.0; var nacht := 0.0; var wind := Vector3(1, 0, 0); var licht_himmel := Vector3.ONE; var licht_boden := Vector3.ONE; var ev: Node; var g: Node; var _ev := false; var spruenge := 0
	func _ready() -> void: add_to_group("himmel"); ev.time_changed.connect(_on_time)
	func _on_time(h: float) -> void: hour = h
	func setze(h: float) -> void: hour = h
	func sofort() -> void: pass
	func wetter_fest(k: String) -> void:
		_fest = ""; if k != "": weather = k; _wett_t = 500.0; if g.state.has("weather"): g.state.weather = k
		if k != "": ev.weather_changed.emit(k)
		_fest = k
	func _process(dt: float) -> void:
		if zeitraffer > 0.0: hour = fposmod(hour + dt * zeitraffer / 3600.0, 24.0); g.state.hour = hour
func _initialize() -> void: _run.call_deferred()
func ok(name: String, cond: bool, info := "") -> void: zahl += 1; fehl += int(not cond); if not cond or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])
func bis(sek: float, c := Callable()) -> bool:
	var e := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame; if c.is_valid() and c.call(): return true
	return false
func will(n: String) -> bool: return not args.has("only") or n in str(args.only).split(",")
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); g.settings = g.default_settings(); g.state = g.new_state(); g.in_menu = false; g.fluechtig = false
	Paket = load("res://scripts/fx/admin_paket.gd"); U = load("res://scripts/ui/umbau.gd")
	w = load("res://dev/admin_show_welt.gd").new(); root.add_child(w); var bo := Boden.new(); w.add_child(bo); himmel = Himmelsfalle.new(); himmel.ev = ev; himmel.g = g; w.add_child(himmel); w.sys = {ground = bo, sky = himmel}; g.world = w
	mann = Puppe.new(); w.add_child(mann); g.player = mann; eco = load("res://scripts/career/economy.gd").new(); w.add_child(eco); jobs = load("res://scripts/jobs/jobs.gd").new(); w.add_child(jobs); jobs.build(null); await bis(.3)
	sh = load("res://scripts/fx/admin_show.gd").new(); root.add_child(sh); await bis(.1); ok("Kontobuch da", get_first_node_in_group("konto") != null)
	for t: String in ["regen", "mal", "paket", "wetter", "feuer", "takt", "abbruch"]:
		if will(t): print(t.to_upper()); await call(t)
	print("%d Pruefungen, %d Fehler" % [zahl, fehl]); sh.queue_free(); await process_frame; quit(1 if fehl else 0)
func geld() -> int: return int(g.state.money)
## Nur was als Geldregen gebucht ist: Fuers Herumfahren gibt es nebenbei ein paar Euro Kilometergeld
var _nass := 0; var _anderes := {}
func _zaehle(_s: int, d: int) -> void:
	var t := str(get_first_node_in_group("konto").fach().liste[0].text)
	if t == "Geldregen": _nass += d
	else: _anderes[t] = int(_anderes.get(t, 0)) + d

func regen() -> void:
	ev.money_changed.connect(_zaehle)
	for q: Array in [["klein", 50, 6.0], ["mittel", 150, 0.0], ["gross", 500, 14.0]]:
		var v0 := _nass; mann.v = Vector3(q[2], 0, 0); sh.an("geldregen", {id = "geldregen", ziel = 0, wert = q[0], sek = 9.0, same = 7000 + int(q[1]), ort = mann.position})
		Engine.time_scale = 6.0; await bis(1.8); sh.aus("geldregen", 0); mann.v = Vector3.ZERO; await bis(2.9); Engine.time_scale = 1.0
		var n := _nass - v0; ok("Geldregen %s bei %d km/h" % [q[0], int(q[2] * 3.6)], (n > 0 or q[2] < 1.0) and n <= int(q[1]), "%d von %d €, %d Scheine" % [n, q[1], sh._regen.gefallen]); ok("nichts liegt mehr", not sh._regen.visible)
	# Wie im Spiel: Einer sieht den naechsten Schein und lenkt hin (30 km/h, hoechstens 1,4 rad/s). Wann hat er alles?
	var v1 := 0
	for q: Array in [["klein", 50], ["gross", 500], ["mittel", 150]]:
		v1 = _nass; sh.an("geldregen", {ziel = 0, wert = q[0], sek = 30.0, same = 91 if q[1] == 150 else 1000 + int(q[1])}); Engine.time_scale = 5.0; var r: Node3D = sh._regen; var a := 0.0; var t1: float = r.t; var voll := -1.0; var n0: int = r.gefallen
		while r.t - t1 < 40.0 and r.visible:
			var nah: Variant = null; var best := INF
			for x: Variant in r._s: if x != null and r.t - x.an > x.T * .5: var d: Vector3 = x.o - mann.position; var we := absf(angle_difference(a, atan2(d.z, d.x))); var ko := d.length() + we * 7.0; if d.length() > we * 5.0 and ko < best: best = ko; nah = x.o
			if nah != null: a += clampf(angle_difference(a, atan2(nah.z - mann.position.z, nah.x - mann.position.x)), -1.4 * root.get_process_delta_time(), 1.4 * root.get_process_delta_time())
			mann.v = Vector3(cos(a), 0, sin(a)) * 8.3; await process_frame; if voll < 0.0 and r.summe >= r.hoechstens: voll = r.t - t1
		Engine.time_scale = 1.0; mann.v = Vector3.ZERO; ok("wer hinlenkt, bekommt fast alles (%s)" % q[0], _nass - v1 >= int(q[1]) * .7 and _nass - v1 <= int(q[1]), "%d von %d €, %d Scheine gefallen, voll nach %.0f s" % [_nass - v1, q[1], r.gefallen - n0, voll]); sh.aus("geldregen", 0); if q[1] != 150: sh.alles_aus()
	ok("Beleg heisst Geldregen", get_first_node_in_group("konto").fach().liste.slice(0, 3).any(func(e: Dictionary) -> bool: return e.text == "Geldregen"))
	# derselbe Befehl noch einmal (Runde verlassen und wiedergekommen): es gibt nur den Rest
	var schon := _nass - v1; var v2 := _nass; sh.an("geldregen", {ziel = 0, wert = "mittel", sek = 20.0, same = 91, nach = true}); Engine.time_scale = 6.0; mann.v = Vector3(5, 0, 0); await bis(4.0); Engine.time_scale = 1.0; mann.v = Vector3.ZERO; ok("Nachzuegler: zusammen nie ueber dem Wert", schon + _nass - v2 <= 150, "%d + %d" % [schon, _nass - v2]); sh.alles_aus()
	var v3 := _nass; sh.an("geldregen", {ziel = 5, wert = "gross", sek = 20.0, same = 92}); Engine.time_scale = 6.0; mann.v = Vector3(5, 0, 0); await bis(2.0); Engine.time_scale = 1.0; mann.v = Vector3.ZERO; ok("nicht gemeint: kein Geld", _nass == v3); sh.alles_aus(); ev.money_changed.disconnect(_zaehle); print("   nebenbei verdient: ", _anderes)

func mal() -> void:
	jobs.set_physics_process(false)
	var k := get_first_node_in_group("konto"); sh.an("geld_mal", {ziel = 0, wert = 2, sek = 300.0, same = 1}); var v := geld(); k.buche(40, "Tricks", "tricks"); await bis(.1); ok("doppelt", geld() - v == 80, str(geld() - v)); ok("Faktor", sh.geld_faktor() == 2 and sh.geld_rest() > 290.0)
	sh.aus("geld_mal", 0); sh.an("geld_mal", {ziel = 0, wert = 5, sek = 300.0, same = 2}); v = geld(); k.buche(40, "Auftrag", "auftrag"); k.buche(10, "Tricks", "tricks"); await bis(.1); ok("fuenffach, auch zwei auf einmal", geld() - v == 250, str(geld() - v))
	v = geld(); g.add_money(100); k.buche(70, "Verkauft: Vergaser", "markt"); k.buche(30, "Kundenteil zurückgegeben", "kunden"); k.buche(20, "Geldregen", "geschenk"); await bis(.1); ok("Verkauf, Erstattung und Geschenk zaehlen einfach", geld() - v == 220, str(geld() - v))
	v = geld(); k.buche(-20, "Tanken", "tanken"); await bis(.1); ok("Ausgaben bleiben einfach", geld() - v == -20); sh.aus("geld_mal", 0); v = geld(); k.buche(40, "Tricks", "tricks"); await bis(.1); ok("danach wieder einfach", geld() - v == 40)

func paket() -> void:
	var lose := int(args.get("lose", "14")); var art := {}
	for bike: String in g.catalog.bikes:
		var cfg: Dictionary = g.stock_config(bike); var kat: Array = Paket.katalog(bike, cfg); var schnitt := {}; var ms := 0
		for st: String in Paket.STUFEN:
			var w_ := []; var ids := {}
			for i in lose:
				var hat := {}; for s: String in cfg.parts: hat[cfg.parts[s]] = true
				var hab := func(id: String) -> bool: return hat.has(id)
				var t0 := Time.get_ticks_usec(); var p: Dictionary = Paket.waehle(bike, cfg, st, i * 7919 + 13, hab); ms = maxi(ms, Time.get_ticks_usec() - t0)
				if p.is_empty(): ok("%s %s: etwas gefunden" % [bike, st], false); continue
				var c: Dictionary = U.mit(cfg, U.kette(cfg, [p.id], func(id: String) -> bool: return hat.has(id) or id in p.dabei)); var gut: bool = c.parts.get(p.slot) == p.id and U._fehlt(c, p.id).is_empty() and p.id in U.passende(p.slot, bike)
				var alles: Array = U.kette(cfg, [p.id], func(id: String) -> bool: return hat.has(id) or id in p.dabei).filter(func(x: String) -> bool: return x != p.id and not hat.has(x) and not x in p.dabei)
				if not gut or not alles.is_empty() or p.id in cfg.parts.values() or str(p.name) == "": ok("%s %s: %s passt und ist baubar" % [bike, st, p.id], false, str(alles))
				w_.append(int(p.wert)); ids[p.id] = true; art[p.stufe] = int(art.get(p.stufe, 0)) + 1
			w_.sort(); schnitt[st] = [w_[w_.size() / 2] if w_.size() else 0, ids.size()]
		ok("%s: %d Teile" % [bike, kat.size()], schnitt.normal[0] < schnitt.selten[0] and schnitt.selten[0] < schnitt.legendaer[0], "Mitte normal %d € (%d versch.), selten %d € (%d), legendaer %d € (%d), laengste Wahl %.1f ms" % [schnitt.normal[0], schnitt.normal[1], schnitt.selten[0], schnitt.selten[1], schnitt.legendaer[0], schnitt.legendaer[1], ms / 1000.0])
	# echter Weg: Befehl kommt, Teil liegt im Regal und ist nach Speichern und Laden noch da
	var info := {}; sh.paket_offen.connect(func(i: Dictionary) -> void: info.merge(i, true)); var bike := str(g.state.current)
	for st: String in ["normal", "legendaer"]:
		info.clear(); sh.an("paket", {ziel = 0, wert = st, same = 100 + st.length()}); ok("%s: im Regal" % st, eco.besitzt(info.id, bike), "%s, %s, %d €%s" % [info.stufe_name, info.name, info.wert, (" mit " + str(info.dabei.size()) + " dazu") if info.dabei.size() else ""]); g.sichern_fertig() if g.has_method("sichern_fertig") else null
		var z: Dictionary = g._lade_stand(); ok("%s: nach dem Laden noch da" % st, z.get("owned", {}).get(bike, {}).has(info.id)); for x: String in info.dabei: ok("dazu %s auch" % x, z.owned[bike].has(x))
		var r: Dictionary = U.baue_ein(eco, bike, [info.id]) if st == "normal" else U.montiere(eco, bike, [info.id]); ok("%s: laesst sich anbauen" % st, g.config().parts.get(info.slot) == info.id, str(r.get("grund", r.get("text", ""))))
	var n0: int = (g.state.owned[bike] as Dictionary).size(); sh.an("paket", {ziel = 0, wert = "normal", same = 106}); ok("derselbe Befehl zweimal: nur ein Paket", (g.state.owned[bike] as Dictionary).size() == n0)
	sh.an("paket", {ziel = 3, wert = "normal", same = 555}); ok("nicht gemeint: kein Teil", (g.state.owned[bike] as Dictionary).size() == n0); await bis(1.0); sh.alles_aus()
	# zwei Pakete kurz nacheinander: das erste verschwindet, das zweite faellt, geht auf und zeigt das Teil
	sh.an("paket", {ziel = 0, wert = "normal", same = 901}); await bis(.4); sh.an("paket", {ziel = 0, wert = "selten", same = 902}); ok("nur die neue Kiste bleibt", sh._paket._l.size() == 1); var q2: Dictionary = sh._paket._l[0]
	ok("Kiste geht auf und zeigt das Teil", await bis(9.0, func() -> bool: return int(q2.ph) >= 3 and is_instance_valid(q2.teil) and q2.teil.visible), "nach Aufprall und Zittern, Phase %d" % int(q2.ph)); ok("Tafel ist da", is_instance_valid(sh._paket.karte)); ok("am Ende ist alles weg", await bis(12.0, func() -> bool: return not sh._paket.laeuft() and not is_instance_valid(sh._paket.karte)))
	var kat2: Array = Paket.katalog(bike, g.config()); for q: Array in kat2: g.state.owned[bike][q[1]] = true
	var v := geld(); info.clear(); sh.an("paket", {ziel = 0, wert = "selten", same = 777}); ok("hat schon alles: Geld statt Teil", info.get("geld", 0) > 0 and geld() - v == info.geld or info.get("id", "") != "", str(info.get("name", ""))); sh.alles_aus()

func himmel_stand() -> Array: return [himmel._fest, himmel.weather, g.state.weather]
func wetter() -> void:
	var tag0: int = int(jobs.tag); var hoert := []; var f := func(h: float) -> void: hoert.append(h)
	for fall: Array in [["", "wolkig"], ["regen", "regen"]]:
		himmel._fest = fall[0]; himmel.weather = fall[1]; g.state.weather = fall[1]; var st := himmel_stand(); sh.an("wetter", {ziel = 0, wert = "gewitter", sek = 180.0, same = 1}); ok("Gewitter", himmel.weather == "gewitter" and himmel._fest == "gewitter"); ok("im Spielstand bleibt das alte Wetter", g.state.weather == fall[1])
		himmel._bl_n = 3; himmel.blitz_schlag.emit(900.0); ok("Blitz flackert nicht", himmel._bl_n <= 1 and himmel._bl_w >= .3); sh.aus("wetter", 0); sh.an("wetter", {ziel = 0, wert = "sonne", sek = 180.0, same = 2}); ok("Sonne", himmel.weather == "klar"); sh.aus("wetter", 0); ok("danach genau wie vorher", himmel_stand() == st, str(st))
	himmel._fest = ""; himmel.weather = "klar"; g.state.weather = "klar"; sh.an("wetter", {wert = "regen", same = 3}); himmel.wetter_fest("nebel"); sh.aus("wetter", 0); ok("andere Regel mittendrin gewinnt", himmel.weather == "nebel"); himmel.wetter_fest("klar"); himmel._fest = ""
	himmel.hour = 15.0; g.state.hour = 15.0; ev.time_changed.connect(f); var n0: int = ev.time_changed.get_connections().size()
	for z: Array in [["nacht", 23.0], ["morgen", 7.6], ["mittag", 13.0], ["abend", 19.4]]:
		sh.an("zeit", {ziel = 0, wert = z[0], sek = 180.0, same = 1}); Engine.time_scale = 4.0; await bis(1.3); Engine.time_scale = 1.0; ok("%s: Himmel" % z[0], absf(himmel.hour - z[1]) < .05, "%.2f" % himmel.hour); ok("%s: wahre Uhr laeuft normal" % z[0], float(g.state.hour) > 14.99 and float(g.state.hour) < 15.6, "%.2f" % g.state.hour); var hat := false; for x: float in hoert: hat = hat or absf(x - z[1]) < .1
		ok("%s: Laternen bekommen die gezeigte Zeit" % z[0], hat); hoert.clear(); g.save(); if g.has_method("sichern_fertig"): g.sichern_fertig()
		ok("%s: im Spielstand steht die wahre Uhr" % z[0], absf(float(g._lade_stand().get("hour", 0.0)) - float(g.state.hour)) < .05)
		sh.aus("zeit", 0); Engine.time_scale = 4.0; await bis(1.3); Engine.time_scale = 1.0; ok("%s: danach wieder die wahre Uhr" % z[0], absf(himmel.hour - float(g.state.hour)) < .06 and is_equal_approx(himmel.zeitraffer, float(g.regel("zeitraffer"))), "%.2f / %.2f" % [himmel.hour, g.state.hour])
	ok("kein neuer Tag gezaehlt", int(jobs.tag) == tag0, "Tag %d" % jobs.tag); ok("alle hoeren wieder auf die Uhr", ev.time_changed.get_connections().size() == n0); ev.time_changed.disconnect(f)
func feuer() -> void:
	var a := []; var alt := OS.get_static_memory_usage()
	for lauf in 2:
		sh.an("feuerwerk", {ziel = 0, sek = 12.0, same = 4711, ort = mann.position}); var f: Node3D = sh._feuer; var pl: Array = f._plan.map(func(q: Dictionary) -> Array: return [q.art, snappedf(q.weit, .01), snappedf(q.w, .01)]); a.append(pl); if lauf == 0: f.weg()
	ok("gleicher Zufall, gleicher Himmel", a[0] == a[1], "%d Raketen in 12 s" % a[0].size()); var f: Node3D = sh._feuer; f.letztes_licht.clear(); f.gezuendet = 0; Engine.time_scale = 3.0; var schlimm := 0
	for i in 400:
		var t0 := Time.get_ticks_usec(); f._process(.0); schlimm = maxi(schlimm, Time.get_ticks_usec() - t0); await process_frame; if not f.laeuft(): break
	await bis(2.0); Engine.time_scale = 1.0; ok("alle sind aufgegangen", f.gezuendet >= 8, "%d" % f.gezuendet); var eng := INF
	for i in range(1, f.letztes_licht.size()): eng = minf(eng, f.letztes_licht[i] - f.letztes_licht[i - 1])
	ok("hoechstens 2,5 helle Augenblicke je Sekunde", eng >= .40, "kleinster Abstand %.2f s" % eng)
	# Nachzuegler: kommt 20 s spaeter und sieht dasselbe Ende
	f.weg(); f.los(func() -> Vector3: return Vector3.ZERO, 99, 25.0); var ganz: Array = f._plan.filter(func(q: Dictionary) -> bool: return f.t + 25.0 - q.auf < 4.9).map(func(q: Dictionary) -> String: return str(q.art) + str(q.saat)); f.weg(); f.los(func() -> Vector3: return Vector3.ZERO, 99, 5.0); var rest: Array = f._plan.map(func(q: Dictionary) -> String: return str(q.art) + str(q.saat)); ok("Nachzuegler sieht dasselbe Ende", rest == ganz and rest.size() > 3, "%d Raketen" % rest.size()); f.weg()
	sh.an("boellerregen", {ziel = 0, sek = 6.0, same = 5}); var v := geld(); var b: Node3D = sh._knall; Engine.time_scale = 3.0; await bis(3.2, func() -> bool: return not b.laeuft()); Engine.time_scale = 1.0; ok("Boeller knallen und hoeren auf", b.geknallt > 12 and not b.laeuft(), "%d in 6 s" % b.geknallt); ok("kostet nichts", geld() == v)
	sh.an("disco", {ziel = 0, sek = 4.0, same = 5}); await bis(1.8); ok("Disco an", sh._disco.staerke > .9); sh.aus("disco", 0); await bis(2.0); ok("Disco weg", not sh._disco.visible and not sh._disco._cl.visible)
	var D: GDScript = load("res://scripts/fx/admin_disco.gd"); var spr := 0.0
	for i in 2400: spr = maxf(spr, absf(D.farbe(i / 60.0 / D.WECHSEL).get_luminance() - D.farbe((i + 6) / 60.0 / D.WECHSEL).get_luminance()))
	ok("Disco springt nie in der Helligkeit", spr < .12, "groesster Unterschied in 0,1 s: %.3f" % spr)
## Rechenzeit der Show im Spielfaden (ohne Grafikkarte), alles auf einmal, Stufe hoch
func takt() -> void:
	sh.alles_aus(); mann.v = Vector3(9, 0, 0); for id: String in ["geldregen", "feuerwerk", "boellerregen", "disco", "wetter", "zeit"]: sh.an(id, {id = id, ziel = 0, wert = {geldregen = "gross", wetter = "gewitter", zeit = "nacht"}.get(id), sek = 25.0, same = 77})
	var teile := {show = sh, geldregen = sh._regen, feuerwerk = sh._feuer, boeller = sh._knall, disco = sh._disco, himmel = sh._himmel}; var su := {}; var sp := {}; var ges := []
	for i in 420:
		await process_frame; var g_ := 0
		for k: String in teile: var n: Node = teile[k]; if n.is_processing(): var t0 := Time.get_ticks_usec(); n._process(1.0 / 60.0); var z := Time.get_ticks_usec() - t0; su[k] = int(su.get(k, 0)) + z; sp[k] = maxi(int(sp.get(k, 0)), z); g_ += z
		ges.append(g_)
	ges.sort(); var tx := ""; for k: String in su: tx += "%s %.2f (Spitze %.1f)  " % [k, su[k] / 420.0 / 1000.0, sp[k] / 1000.0]
	print("   ms je Bild: ", tx); ok("alles zusammen unter 2 ms", ges[210] < 2000, "Mitte %.2f, 95 %% %.2f, 99 %% %.2f ms" % [ges[210] / 1000.0, ges[399] / 1000.0, ges[415] / 1000.0]); mann.v = Vector3.ZERO; sh.alles_aus()
func abbruch() -> void:
	var st := himmel_stand(); var h := himmel.hour; var v: int = ev.time_changed.get_connections().size()
	for id: String in ["geldregen", "geld_mal", "feuerwerk", "boellerregen", "disco", "wetter", "zeit"]: sh.an(id, {id = id, ziel = 0, wert = {geldregen = "gross", geld_mal = 5, wetter = "gewitter", zeit = "nacht"}.get(id), sek = 60.0, same = 31})
	sh.an("paket", {ziel = 0, wert = "legendaer", same = 32}); await bis(1.2); sh.alles_aus(); await bis(.2); ok("Runde verlassen: alles aus", not sh._regen.visible and not sh._feuer.visible and not sh._disco.visible and not sh._paket.laeuft() and not sh._knall.laeuft() and sh.geld_faktor() == 1)
	ok("Wetter und Uhr wie vorher", himmel_stand() == st and absf(himmel.hour - h) < .05, "%s %.2f / %.2f" % [himmel_stand(), himmel.hour, h]); ok("alle hoeren wieder auf die Uhr", ev.time_changed.get_connections().size() == v)
	for id: String in ["geldregen", "geld_mal", "feuerwerk", "boellerregen", "disco", "wetter", "zeit", "quatsch"]: sh.aus(id, 0)          # aus ohne an darf nichts tun
	ok("aus ohne an schadet nicht", himmel_stand() == st); sh.an("quatsch", {}); sh.an("wetter", {wert = "schnee", same = 1}); ok("Unbekanntes tut nichts", himmel_stand() == st); sh.alles_aus()
	for i in 3: sh.vorholen(); await process_frame
	await bis(1.5); ok("Vorholen fertig", sh._vor == -1, str(sh._vor))
