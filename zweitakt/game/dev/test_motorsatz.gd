extends SceneTree
## Motorteile einzeln: Masse, Regal, Weg zurueck, alte Staende. Kein Bild noetig.
## XDG_DATA_HOME=... godot --headless --path game --script res://dev/test_motorsatz.gd
var gut := 0; var schlecht := 0; var g: Node; var eco: Node; var U: GDScript; var S: GDScript; var M: GDScript
func ok(was: String, x: bool, mehr := "") -> void:
	if x: gut += 1
	else: schlecht += 1; print("FEHLER ", was, "  ", mehr.left(220))
func _initialize() -> void: _los.call_deferred()
func _frisch(b: String, geld := 90000) -> Dictionary:
	g.state = g.new_state(); g.state.bikes = {b: g.stock_config(b)}; g.state.current = b; g.state.owned = {b: {}}; g.state.money = geld; return g.state.bikes[b]
func _los() -> void:
	await process_frame; await process_frame
	g = root.get_node("Game"); U = load("res://scripts/ui/umbau.gd"); S = load("res://scripts/bike/motorsatz.gd"); M = load("res://scripts/bike/engine.gd")
	eco = load("res://scripts/career/economy.gd").new(); root.add_child(eco); await process_frame
	var ids := {}; var doppelt := 0; for p: Dictionary in g.catalog.parts: doppelt += int(ids.has(p.id)); ids[p.id] = p
	ok("keine id doppelt", doppelt == 0, str(doppelt)); print("Katalog: ", ids.size(), " Teile, davon in weiteren Groessen: ", g.catalog.parts.filter(func(p: Dictionary) -> bool: return p.has("groesse_von")).size())
	for b: String in g.catalog.bikes: _moped(b)
	_geschichte(); _alt(); _baustelle()
	print("\ntest_motorsatz: ", gut, " gut, ", schlecht, " schlecht"); quit(1 if schlecht else 0)

## Jeder Zylinder mal jeder Kolben mal jeder Kopf mal jede Welle: faehrt es, oder sagt der Satz genau, was fehlt? Und kommt man immer zurueck?
func _moped(b: String) -> void:
	var n := 0; var offen := 0; var serie: Dictionary = g.stock_config(b).parts
	ok(b + ": Serie ist vollstaendig", S.fehlt(g.stock_config(b)).is_empty(), str(S.fehlt(g.stock_config(b))))
	var pl := ["zylinder", "kolben", "kopf", "kurbelwelle"].filter(func(s: String) -> bool: return serie.has(s)); var l := {}; for s: String in pl: l[s] = U.passende(s, b)
	for z: String in l.get("zylinder", []):
		var c0 := {bike = b, parts = serie.duplicate()}; for x: String in U.kette(c0, [z], func(_i: String) -> bool: return false): c0.parts[U.teil(x).slot] = x
		c0.parts.zylinder = z; ok("%s: %s mit allem, was dazugehoert, ist vollstaendig" % [b, z], S.fehlt(c0).is_empty(), str(S.fehlt(c0)).left(160))
		for s: String in pl.slice(1): for i: String in l[s]:                                                         # jedes Teil haengt nur am Zylinder: Paare reichen, um alle Kombinationen zu kennen
			var c: Dictionary = c0.duplicate(true); c.parts[s] = i; n += 1; var f: Array = S.fehlt(c)
			if f.is_empty(): ok("%s: %s + %s passt wirklich" % [b, z, i], S.passt(i, c)); continue
			offen += 1; ok("%s: %s + %s sagt genau, welches Teil fehlt" % [b, z, i], f.size() == 1 and (f[0].slot == s or f[0].id in M.missing(c, i).map(func(q: Dictionary) -> String: return q.id)), str(f).left(160))
			for lauf in 2: for q: Dictionary in S.fehlt(c): c.parts[q.slot] = q.id
			ok("%s: %s + %s: danach fehlt nichts mehr" % [b, z, i], S.fehlt(c).is_empty())
	print("%-9s %6d Kombinationen, %6d unvollstaendig, das fehlende Teil benannt" % [b, n, offen]); gut += 1
	var hab := func(id: String) -> bool: return eco.besitzt(id, b)
	for s: String in serie: for id: String in U.passende(s, b):
		if id == serie[s] or s == "ritzel": continue
		var c := _frisch(b); var noch: Array = U.braucht(c, id, hab); var r: Dictionary = U.montiere(eco, b, [id])
		ok("%s: %s einbauen geht" % [b, id], r.ok and c.parts[s] == id, str(r)); ok("%s: %s danach fehlt nichts" % [b, id], S.fehlt(c).is_empty(), str(S.fehlt(c).map(func(q: Dictionary) -> String: return q.id)))
		for i: String in noch: ok("%s: %s wurde vorher angekuendigt" % [b, i], i in r.get("teile", []))
		g.state.money = 0; r = U.montiere(eco, b, serie.values()); ok("%s: %s zurueck auf Original, kostenlos" % [b, id], S.fehlt(c).is_empty() and serie.keys().all(func(q: String) -> bool: return c.parts[q] == serie[q]), str(r))
		ok("%s: %s liegt noch im Regal" % [b, id], eco.besitzt(id, b)); r = U.montiere(eco, b, [id]); ok("%s: %s wieder an, kostenlos" % [b, id], r.ok and r.preis == 0 and c.parts[s] == id, str(r))
func _geschichte() -> void:
	var c := _frisch("s51", 300); var hab := func(id: String) -> bool: return eco.besitzt(id, "s51")
	var l: Array = U.braucht(c, "zyl_70", hab); ok("70er braucht Kolben und Kopf 45", l.size() == 2 and "kol_stock_45" in l and "kpf_stock_45" in l, str(l)); print("70er braucht: ", l.map(func(i: String) -> String: return "%s (%d)" % [U.teil(i).name, U.teil(i).price]))
	ok("nur den Zylinder kaufen", eco.kaufen("zyl_70")); ok("allein geht er nicht fertig rein", not eco.einbauen("zyl_70"), eco.letzter_grund); print("Grund: ", eco.letzter_grund)
	ok("Kolben kaufen", eco.kaufen("kol_stock_45")); ok("Kolben allein passt nicht", not eco.einbauen("kol_stock_45")); print("Grund: ", eco.letzter_grund)
	g.state.money = 100; ok("Kopf kaufen", eco.kaufen("kpf_stock_45")); ok("jetzt geht der Zylinder, der Rest kommt mit", eco.einbauen("zyl_70") and c.parts.kolben == "kol_stock_45" and c.parts.kopf == "kpf_stock_45", str(c.parts))
	ok("Serienzylinder zurueck nimmt Kolben und Kopf mit", eco.serie("zylinder") and c.parts.kolben == "kol_stock" and c.parts.kopf == "kpf_stock", str(c.parts))
	ok("Kolben-Karten passen zum Zylinder", U.karten("kolben", "s51", {bike = "s51", parts = {zylinder = "zyl_77", kolben = "kol_stock_47"}}).all(func(i: String) -> bool: return U.teil(i).mass.kolben == 47.0) and U.karten("kolben", "s51").size() == 5, str(U.karten("kolben", "s51", {bike = "s51", parts = {zylinder = "zyl_77"}})))
	print("Karten bei 77: ", U.karten("kolben", "s51", {bike = "s51", parts = {zylinder = "zyl_77", kolben = "kol_stock_47"}}).map(func(i: String) -> String: return U.teil(i).name))
	for z: String in ["zyl_125gp", "zyl_m90"]: print(z, ": ", S.dabei(z), " ", (S.zum_zylinder(g.stock_config("s51" if z == "zyl_125gp" else "s50"), S.teil(z)) as Array).map(func(q: Dictionary) -> String: return "%s %d" % [q.name, q.price]))
## Jeder Zylinder jedes Mopeds allein eingebaut, ohne den Rest: steht, sagt was fehlt, der Rest macht es fertig, und ohne Geld geht es immer zurueck
func _baustelle() -> void:
	for b: String in g.catalog.bikes:
		if not g.stock_config(b).parts.has("zylinder"): ok(b + ": hat keinen Zylinder, also auch keinen Knopf", U.motor_plaetze(b).is_empty() or b != "eride"); continue
		var hab := func(id: String) -> bool: return eco.besitzt(id, b)
		for z: String in U.passende("zylinder", b):
			if int(U.teil(z).get("price", 0)) <= 0: continue
			var c := _frisch(b, 0); var noch: Array = U.braucht(c, z, hab); g.state.owned[b][z] = true; ok("%s: vorher ist der Motor original" % b, U.motor_original(c)); var r: Dictionary = U.baue_ein(eco, b, [z]); var f: Array = S.baustelle(c)
			ok("%s: %s allein drin" % [b, z], r.ok and c.parts.zylinder == z, str(r).left(160)); ok("%s: %s: unfertig genau dann, wenn vorher etwas angekuendigt war" % [b, z], f.is_empty() == noch.is_empty() and c.has("baustelle") == not f.is_empty(), "%s / %s" % [noch, f.map(func(q: Dictionary) -> String: return q.id)])
			for i: String in [z]: if not f.is_empty(): r = U.original(eco, b); ok("%s: %s: zurueck auf Original ohne Geld" % [b, z], r.ok and r.preis == 0 and U.motor_original(c) and S.fehlt(c).is_empty() and not c.has("baustelle") and eco.besitzt(i, b), str(r).left(160)); U.baue_ein(eco, b, [i])
			for q: Dictionary in S.baustelle(c): g.state.owned[b][q.id] = true; U.baue_ein(eco, b, [q.id])
			for q: Dictionary in S.baustelle(c): g.state.owned[b][q.id] = true; U.baue_ein(eco, b, [q.id])
			ok("%s: %s: mit allen genannten Teilen fertig" % [b, z], S.fehlt(c).is_empty() and not c.has("baustelle") and c.parts.zylinder == z, str(S.fehlt(c).map(func(q: Dictionary) -> String: return q.id)))
func _alt() -> void:
	var s: Dictionary = g.new_state(); s.erase("motorsatz"); s.money = 5; s.bikes = {s51 = g.stock_config("s51"), beta = g.stock_config("beta")}; s.current = "s51"
	s.bikes.s51.parts.merge({zylinder = "zyl_110", kolben = "kol_schmiede", kopf = "kpf_renn", kurbelwelle = "kw_verst", kupplung = "kup_4"}, true); s.bikes.beta.parts.merge({zylinder = "bt_zyl_88", kolben = "bt_kol_renn", kupplung = "bt_kup_verst"}, true)
	s.owned = {s51 = {zyl_70 = true, kol_sport = true}, beta = {}}; s.bikes.s51.pannen = {teile = {kolben = "kol_schmiede"}, last = {}}; s.jobs = {x = [{moped = {bike = "s51", parts = {zylinder = "zyl_77", kolben = "kol_stock", kopf = "kpf_sport", kurbelwelle = "kw_verst"}}}]}
	s = g._heile(JSON.parse_string(JSON.stringify(s))); var c: Dictionary = s.bikes.s51
	ok("alter Stand: Zylinder bleibt", c.parts.zylinder == "zyl_110" and s.bikes.beta.parts.zylinder == "bt_zyl_88"); ok("alter Stand: Sorte bleibt, Groesse passt", c.parts.kolben == "kol_schmiede_54" and c.parts.kopf == "kpf_renn_54" and c.parts.kurbelwelle == "kw_verst_48" and s.bikes.beta.parts.kolben == "bt_kol_renn_50" and s.bikes.beta.parts.kurbelwelle == "bt_kw_voll_45", str([c.parts, s.bikes.beta.parts]).left(200))
	ok("alter Stand: es fehlt nichts", S.fehlt(c).is_empty() and S.fehlt(s.bikes.beta).is_empty(), str(S.fehlt(c))); ok("alter Stand: Regal passt zum 70er", s.owned.s51.has("kol_sport_45") and s.owned.s51.has("kpf_stock_45") and s.owned.s51.has("kol_sport") and s.owned.s51.has("kol_schmiede"), str(s.owned.s51.keys()))
	ok("alter Stand: Verschleiss bleibt am Kolben", c.pannen.teile.kolben == "kol_schmiede_54"); ok("alter Stand: Kundenmoped passt", s.jobs.x[0].moped.parts.kopf == "kpf_sport_47", str(s.jobs)); ok("nur einmal", s.motorsatz == 1)
	print("Geschenkt: ", s.owned.s51.keys()); var n: int = s.owned.s51.size(); s = g._heile(s); ok("zweites Laden schenkt nichts mehr", s.owned.s51.size() == n)
