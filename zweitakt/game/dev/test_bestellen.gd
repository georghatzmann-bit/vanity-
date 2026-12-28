extends "res://dev/test_ui2.gd"
## Pruefstand fuer Bestellen, Lieferung, Auspacken, Anbauen, Pflegen (career/bestellung.gd, ui/garage.gd Seite Pflege, ui/handy.gd Seite Teile).
## Aufruf: cd game && nice -n 5 godot --headless --path . --script res://dev/test_bestellen.gd [-- --only=daten,geld,zeit,ruhe,speichern,verkauft,katalog,garage,szene,laden,korb,handy,aus,festsitzen,kosten] [--laut] [--stunden=200] [--stile=brav,normal,irre]
## Vorgabe (wunsch_127_128.md, schaden_soll.md): kaputt heisst neu kaufen oder bestellen, Lieferung 4 bis 6 Minuten Spielzeit, Versand 4 bis 6 Euro, nie festsitzen, die Nachricht stoert nicht im Auftrag und nicht in der Verfolgung.
var best: Node; var g: Node; var V: GDScript; var rufe: Array = []; var only: Array = []
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); for s in OS.get_cmdline_user_args(): if s.begins_with("--only="): only = Array(s.trim_prefix("--only=").split(","))
	U = load("res://scripts/ui/umbau.gd"); UB = load("res://dev/umbauten.gd"); V = load("res://scripts/bike/verschleiss.gd"); b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); await b.warte(1.0); await b.ui.show_menu(); await b.warte(.3); b.ui.start_game(); await b.warte(.5)
	g = b.g; best = (load("res://scripts/career/bestellung.gd") as GDScript).hol(); root.get_node("Events").toast.connect(func(t: String, x: String, a: String) -> void: rufe.append([t, x, a]))
	for n: String in ["daten", "geld", "zeit", "ruhe", "speichern", "verkauft", "katalog", "festsitzen", "garage", "szene", "laden", "korb", "handy", "sackgasse", "aus", "kosten"]:
		if not only.is_empty() and not n in only: continue
		print("== ", n); await _neu(); await call("_p_" + n); b.ui.schliesse_alle(); await b.warte(.3)
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
## Frischer Stand: eine S51 mit Heft, Geld, nichts unterwegs
func _neu(geld := 500) -> void:
	g.runden_regeln = {}; g.in_menu = false; g.state.bikes.s51 = g.stock_config("s51"); g.state.owned.s51 = {}; g.state.current = "s51"; g.state.money = geld; g.state.anschreiben = 0; g.state.erase("bestellung"); g.state.erase("schrott"); g.state.erase("mittel"); _heft("s51"); rufe.clear(); best._gesucht = 0; best._mission = false; best._post.clear(); await b.bilder(2)
func _heft(m: String) -> void: var v: Node = V.new(); v.stumm = true; v.process_mode = Node.PROCESS_MODE_DISABLED; root.add_child(v); v._binde(g.state.bikes[m]); v.queue_free()
func _kaputt(id: String, m := "s51", stufe := 2) -> void:
	var x: Dictionary = V.def(id); g.state.bikes[m].pannen.liste.append({id = id, stufe = stufe, rest = 0.0, start = 10.0, flick = 0}); g.state.bikes[m].zustand[x.slot] = .1
func _w(slot: String, guete := "normal") -> Dictionary: return {art = "ersatz", moped = "s51", slot = slot, guete = guete}
func _bis_da(nr: int) -> float:
	var s := 0.0; while not best.finde(nr).get("da", true) and s < 900.0: best.weiter(1.0); s += 1.0
	return s

func _p_daten() -> void:
	for sl: String in V.daten().teile: ok("Name fuer " + sl, best.neu_wort(sl) != "Neues Teil" or sl == "rahmen", best.neu_wort(sl)); ok("Groesse " + sl, best.VERSAND.has(best.groesse(sl)))
	for x: Dictionary in V.daten().defekte: if float(x.reparatur.teil) > 0.0 and float(x.reparatur.teil) < 1.0 and not x.id in ["luftfilter_zu", "daempfer_weich"]: ok("Stueck heisst richtig: " + x.id, best.STUECK.has(x.get("art_id", x.id)))      # Beta und Jetforce: kolben_klemmer_zylinder ist derselbe Schaden am anderen Platz
	for k: int in best.VERSAND.values(): ok("Versand 4 bis 6 Euro", k >= 4 and k <= 6)
	_kaputt("kupplung_belag"); var a: Dictionary = best.angebot(_w("kupplung")); ok("Kupplung kostet rund 40 Euro und Versand", a.ok and a.teil in range(30, 60) and a.versand == 4 and a.summe == a.teil + a.versand, str(a))
	_kaputt("platt_h"); a = best.angebot(_w("reifen")); ok("Plattfuss: nur der Schlauch, nicht der ganze Reifen", a.name == "Schlauch hinten" and a.teil < 20, str(a)); _kaputt("kolben_fresser"); a = best.angebot(_w("kolben")); ok("Kolbenfresser: Zylinder ist mit im Paket", a.dazu == ["zylinder"] and a.name == "Kolben und Zylinder" and a.teil > 120, str(a))
	ok("Unsinn wird abgelehnt", not best.angebot(_w("quatsch")).ok and not best.angebot({art = "teil", moped = "s51", id = "gibtsnicht"}).ok and not best.angebot({art = "ersatz", moped = "ninja", slot = "kette"}).ok and best.bestelle({}) == 0)
	ok("Riemen gibt es an der S51 nicht", not best.angebot(_w("riemen")).ok)

func _p_geld() -> void:
	_kaputt("kupplung_belag"); var a: Dictionary = best.angebot(_w("kupplung")); var nr: int = best.bestelle(_w("kupplung")); ok("Bestellt und bezahlt", nr > 0 and int(g.state.money) == 500 - a.summe, str(g.state.money)); ok("Zweimal dasselbe geht nicht", best.bestelle(_w("kupplung")) == 0 and best.letzter_grund == "Ist schon unterwegs.")
	ok("Abbestellt: ganzes Geld zurueck", best.abbestellen(nr) and int(g.state.money) == 500 and best.offene().is_empty()); ok("Zweimal abbestellen geht nicht", not best.abbestellen(nr) and int(g.state.money) == 500)
	nr = best.bestelle(_w("kupplung")); _bis_da(nr); ok("Was da ist, geht nicht mehr zurueck", not best.abbestellen(nr) and int(g.state.money) == 500 - a.summe)
	await _neu(3); _kaputt("kette_riss"); ok("Ohne Geld kein neues", best.bestelle(_w("kette")) == 0 and best.letzter_grund.begins_with("Dir fehlen") and int(g.state.money) == 3); var a2: Dictionary = best.angebot(_w("kette", "gebraucht")); nr = best.bestelle(_w("kette", "gebraucht")); ok("Gebraucht auf Kredit", nr > 0 and int(g.state.money) == 0 and int(g.state.anschreiben) == a2.summe - 3, "%s %s" % [a2.summe, g.state.anschreiben])
	ok("Abbestellt auf Kredit: Serviette leer, nur das eigene Geld zurueck", best.abbestellen(nr) and int(g.state.anschreiben) == 0 and int(g.state.money) == 3, "%s %s" % [g.state.money, g.state.anschreiben])
	nr = best.bestelle(_w("kette", "gebraucht")); g.state.anschreiben = 0; var vor := int(g.state.money); best.abbestellen(nr); ok("Schon abbezahlt: alles bar zurueck", int(g.state.money) == vor + a2.summe and int(g.state.anschreiben) == 0)
	await _neu(1000); for d: String in ["kupplung_belag", "kette_riss", "reifen_glatt"]: _kaputt(d)
	var l := [_w("kupplung"), _w("kette"), _w("reifen")]; var s: Dictionary = best.summe_alle(l); var einzeln := 0; for w: Dictionary in l: einzeln += best.angebot(w).teil
	var nrn: Array = best.bestelle_alle(l); ok("Alles auf einmal: ein Versand", nrn.size() == 3 and int(g.state.money) == 1000 - s.summe and s.summe == einzeln + 6, str(s)); _bis_da(nrn[0]); ok("... und kommt zusammen an", best.da().size() == 3)

func _p_zeit() -> void:
	var zeiten := []; for i in 40: await _neu(); _kaputt("kette_riss"); zeiten.append(_bis_da(best.bestelle(_w("kette"))))
	ok("Lieferung dauert 4 bis 6 Minuten", zeiten.min() >= 239.0 and zeiten.max() <= 362.0 and zeiten.max() - zeiten.min() > 30.0, "%s bis %s s" % [zeiten.min(), zeiten.max()])
	await _neu(); _kaputt("kette_riss"); var nr: int = best.bestelle(_w("kette")); var u0 := float(g.state.bestellung.uhr); await b.warte(1.0); ok("Beim Fahren laeuft die Zeit", float(g.state.bestellung.uhr) - u0 > .5, str(float(g.state.bestellung.uhr) - u0))
	g.in_menu = true; u0 = float(g.state.bestellung.uhr); await b.warte(.6); ok("Im Hauptmenue steht sie", float(g.state.bestellung.uhr) == u0); g.in_menu = false; b.ui.pause(); await b.warte(.3); paused = true; u0 = float(g.state.bestellung.uhr); await b.warte(.6); ok("In der Pause steht sie", float(g.state.bestellung.uhr) == u0); paused = false; b.ui.schliesse_alle(); await b.warte(.3)
	b.ui.oeffne("garage", {}); await b.warte(.3); paused = true; u0 = float(g.state.bestellung.uhr); await b.warte(.8); ok("In der Garage laeuft sie weiter", float(g.state.bestellung.uhr) > u0 + .2); paused = false; b.ui.schliesse_alle(); await b.warte(.3)
	ok("Wort: Kommt in ...", best.rest_wort(best.finde(nr)).begins_with("Kommt in "), best.rest_wort(best.finde(nr))); _bis_da(nr); u0 = float(g.state.bestellung.uhr); await b.warte(.5); ok("Nichts unterwegs: die Uhr ruht", float(g.state.bestellung.uhr) == u0)

func _nachricht() -> int: return rufe.filter(func(r: Array) -> bool: return r[2] == "nachricht" and "da" in r[0] and "Paket" in r[0]).size()
func _p_ruhe() -> void:
	_kaputt("kette_riss"); var nr: int = best.bestelle(_w("kette")); best._gesucht = 2; _bis_da(nr); for i in 20: best.weiter(1.0)
	ok("In der Verfolgung keine Nachricht, das Paket ist trotzdem da", _nachricht() == 0 and best.da().size() == 1); best._gesucht = 0; for i in 5: best.weiter(1.0)
	ok("Danach kommt sie, genau einmal", _nachricht() == 1, str(rufe)); for i in 30: best.weiter(1.0)
	ok("... und nicht noch einmal", _nachricht() == 1); ok("Text sagt, was es ist und wo", rufe.any(func(r: Array) -> bool: return r[0] == "Dein Paket ist da" and "Kette" in r[1] and "Garage" in r[1]), str(rufe))
	await _neu(); _kaputt("kette_riss"); _kaputt("kupplung_belag"); var n2: Array = best.bestelle_alle([_w("kette"), _w("kupplung")]); best._mission = true; _bis_da(n2[1]); for i in 9: best.weiter(1.0)
	ok("In der Mission keine Nachricht", _nachricht() == 0); best._mission = false; for i in 5: best.weiter(1.0)
	ok("Zwei Pakete: eine Nachricht", _nachricht() == 1 and rufe.any(func(r: Array) -> bool: return r[0] == "2 Pakete sind da"), str(rufe))

func _laden() -> void: g.state = g._heile(JSON.parse_string(JSON.stringify(g.state)))
func _p_speichern() -> void:
	_kaputt("kette_riss"); _kaputt("kolben_fresser"); var a: int = best.bestelle(_w("kette")); var k: int = best.bestelle(_w("kolben")); for i in 100: best.weiter(1.0)
	var r: float = best.rest(best.finde(a)); _laden(); ok("Nach dem Neustart geht es genau so weiter", absf(best.rest(best.finde(a)) - r) < .01 and best.offene().size() == 2, "%s %s" % [r, best.rest(best.finde(a))]); _bis_da(a); _bis_da(k); _laden(); ok("Da bleibt da", best.da().size() == 2); for i in 5: best.weiter(1.0)
	var n := _nachricht(); ok("Nachricht auch nach dem Laden, eine je Paket", n == 2, str(rufe)); _laden(); for i in 5: best.weiter(1.0)
	ok("Schon gemeldet: nach dem Laden nicht noch einmal", _nachricht() == n); ok("Auspacken nach dem Laden", best.ausgepackt(k) and best.ver().ersatzteile("kolben", "s51") == 1 and best.ver().ersatzteile("zylinder", "s51") == 1); ok("Paket ist weg", best.finde(k).is_empty() and not best.ausgepackt(k) and best.ver().ersatzteile("kolben", "s51") == 1)
	for muell: Variant in ["kaputt", [], {liste = "nein"}, {uhr = "x", nr = -4, liste = [1, {}, {nr = 1, art = "ersatz"}, {nr = "a", art = "teil"}, {nr = 3, art = "ersatz", moped = "s51", slot = "kette", kommt_um = 1e12}, {nr = 3, art = "mittel"}]}]: g.state.bestellung = muell; _laden(); for i in 700: best.weiter(1.0)
	ok("Beschaedigter Eintrag haelt nichts auf", best.offene().all(func(e: Dictionary) -> bool: return e.da)); g.state.erase("bestellung"); _laden(); ok("Alter Spielstand ohne Bestellungen", best.offene().is_empty() and best.unterwegs().is_empty())

func _p_verkauft() -> void:
	g.state.bikes.schwalbe = g.stock_config("schwalbe"); g.state.owned.schwalbe = {}; _heft("schwalbe"); _kaputt("kette_riss", "schwalbe"); var w := {art = "ersatz", moped = "schwalbe", slot = "kette", guete = "normal"}; var p: Dictionary = best.angebot(w); best.bestelle(w); g.state.bikes.erase("schwalbe"); for i in 3: best.weiter(1.0)
	ok("Moped verkauft, Paket unterwegs: alles zurueck", int(g.state.money) == 500 and best.offene().is_empty(), str(g.state.money)); ok("... und es wird gesagt", rufe.any(func(r: Array) -> bool: return r[0] == "Bestellung storniert"))
	g.state.bikes.schwalbe = g.stock_config("schwalbe"); _heft("schwalbe"); _kaputt("kette_riss", "schwalbe"); var nr: int = best.bestelle(w); _bis_da(nr); g.state.bikes.erase("schwalbe"); for i in 3: best.weiter(1.0)
	ok("Moped verkauft, Paket schon da: Teil zurueck, Versand nicht", int(g.state.money) == 500 - p.versand and best.offene().is_empty(), str(g.state.money))

func _p_katalog() -> void:
	g.state.money = 3000; var w := {art = "teil", moped = "s51", id = "zyl_70"}; var a: Dictionary = best.angebot(w); ok("Katalogteil: Preis und Versand", a.ok and a.teil == _pr("zyl_70") and a.versand == 5, str(a)); var nr: int = best.bestelle(w); ok("Gehoert mir erst nach dem Auspacken", nr > 0 and not g.state.owned.s51.has("zyl_70")); _bis_da(nr); ok("Ausgepackt: liegt im Regal", best.ausgepackt(nr) and g.state.owned.s51.has("zyl_70")); ok("Noch einmal bestellen geht nicht", not best.angebot(w).ok)
	var n := 0; var schlecht := []; for id: String in g.catalog.bikes:
		if not g.state.bikes.has(id): g.state.bikes[id] = g.stock_config(id); g.state.owned[id] = {}
		for s: Dictionary in g.catalog.slots: for t: String in U.passende(s.id, id):
			if int(U.teil(t).get("price", 0)) <= 0 or best._besitzt(t, id): continue
			n += 1; g.state.money = 99999; var x: Dictionary = best.angebot({art = "teil", moped = id, id = t}); if not x.ok or x.versand < 4 or x.versand > 6 or x.name == "": schlecht.append(id + "/" + t)
	ok("Jedes Teil des Katalogs laesst sich bestellen", schlecht.is_empty() and n > 500, "%d Teile, schlecht: %s" % [n, schlecht.slice(0, 5)])
	var m0: int = best.ver().mittel("kettenspray"); g.state.money = 50; nr = best.bestelle({art = "mittel", id = "kettenspray"}); _bis_da(nr); ok("Kettenspray bestellen", best.ausgepackt(nr) and best.ver().mittel("kettenspray") == m0 + int(V.daten().mittel.kettenspray[2]) and int(g.state.money) == 50 - 13, "%d %d" % [best.ver().mittel("kettenspray"), g.state.money])

## Kein Geld, alles kaputt: es gibt immer einen Knopf, der weiterhilft
func _p_festsitzen() -> void:
	var s: Control = null; var schlecht := []; for m: String in g.catalog.bikes:
		g.state.bikes[m] = g.stock_config(m); g.state.owned[m] = {}; _heft(m)
	s = b.ui.oeffne("garage", {seite = "Pflege"}); await _voll(s); for m: String in g.catalog.bikes:
		s.moped = m; for x: Dictionary in V.daten().defekte:
			if not V._passt(x, m): continue
			g.state.money = 0; g.state.anschreiben = 0; g.state.bikes[m].pannen.liste = []; g.state.bikes[m].pannen.ersatz = {}; g.state.bikes[m].zustand = {}; g.state.erase("bestellung"); _kaputt(x.id, m); var i := 0; var weg := []
			while i < 6 and not s._pan().teile(m).filter(func(t: Dictionary) -> bool: return t.slot == x.slot and not t.defekt.is_empty()).is_empty():
				i += 1; var t: Dictionary = s._pan().teile(m).filter(func(q: Dictionary) -> bool: return q.slot == x.slot)[0]; var sch: Dictionary = s._schritt(t); weg.append(sch.art)
				match sch.art:
					"bestellen": best.bestelle(s._rep_wunsch(x.slot, "gebraucht"))
					"warten": _bis_da(best.offene()[0].nr)
					"paket": best.ausgepackt(best.da()[0].nr)
					"bauen", "machen": s._pan().reparieren(x.slot, "selbst", m)
					"lassen": s._pan().reparieren(x.slot, "werkstatt", m)
					_: break
			if s._pan().defekte(m).any(func(d: Dictionary) -> bool: return d.id == x.id): schlecht.append("%s/%s %s" % [m, x.id, weg])
	ok("Ohne einen Cent: jeder Schaden an jedem Moped laesst sich beheben", schlecht.is_empty(), str(schlecht.slice(0, 6)))

func _p_garage() -> void:
	_kaputt("kupplung_belag"); var s: Control = b.ui.oeffne("garage", {seite = "Pflege"}); await _voll(s); var z: Control = s._finde("z:kupplung"); ok("Kupplung steht als kaputt da", z != null and z.unter == "Kaputt" and z.rot, str(z.unter if z else "")); ok("Kopfzeile", s._unter.text == "Ein Teil ist kaputt.", s._unter.text)
	await _druecke(s, "z:kupplung"); ok("Ein Knopf: Bestellen, mit Preis", _knopf_wort(s) == "Bestellen" and s._t_preis.text.begins_with(str(best.angebot(_w("kupplung")).summe)), _knopf_wort(s) + s._t_preis.text); await _seite(s, "Pflege kaputt", true); await _knopf_an(s); ok("Bestellt", best.unterwegs().size() == 1); await _druecke(s, "z:kupplung")
	ok("Unterwegs: kein Knopf, aber wann es kommt", _knopf_wort(s) == "" and _satz_da(s, "Kommt in"), _knopf_wort(s)); z = s._finde("z:kupplung"); ok("... auch in der Zeile", "kommt in" in z.unter, z.unter); await _seite(s, "Pflege unterwegs", true)
	_bis_da(best.unterwegs()[0].nr); await b.warte(.3); await _voll(s); ok("Paket kommt an, waehrend die Garage offen ist", s._finde("k:%d" % best.da()[0].nr) != null); await _druecke(s, "z:kupplung"); ok("Knopf: Auspacken", _knopf_wort(s) == "Auspacken", _knopf_wort(s)); await _seite(s, "Pflege Paket da", true); await _knopf_an(s); await _handgriff_zu_ende(s)
	ok("Ausgepackt, liegt im Regal", best.offene().is_empty() and s._pan().ersatzteile("kupplung", "s51") == 1); await _druecke(s, "z:kupplung"); ok("Knopf: Anbauen, kostet nichts", _knopf_wort(s) == "Anbauen" and s._t_preis.text == "", _knopf_wort(s) + s._t_preis.text); var geld := int(g.state.money); await _knopf_an(s); await _handgriff_zu_ende(s)
	ok("Kupplung ist neu", s._pan().defekte("s51").is_empty() and s._pan().zustand("kupplung", "s51") == 1.0 and int(g.state.money) == geld); ok("Alles in Ordnung", s._unter.text == "Alles in Ordnung.", s._unter.text); ok("Altteil liegt in der Kiste", s._finde("schrott") != null)
	# --- Pflege
	for k: String in g.state.bikes.s51.pannen.pflege: g.state.bikes.s51.pannen.pflege[k] = 1.5
	s._alles_neu(); await _voll(s); var p: Array = s._ll.get_children().filter(func(c: Node) -> bool: return str(c.get("schluessel")).begins_with("p:")); ok("Ueberfaellig steht da", p.size() >= 5 and p.all(func(c: Control) -> bool: return c.unter == "Überfällig" and c.rot)); await _druecke(s, "p:kette"); ok("Knopf: Machen", _knopf_wort(s) == "Machen"); await _seite(s, "Pflege ueberfaellig", true); await _knopf_an(s); ok("Es dauert einen Moment", s._pflegt >= 0.0 or s._szene_da()); await _handgriff_zu_ende(s); ok("Kette ist geschmiert", s._finde("p:kette").unter == "Gut")
	g.state.mittel.reiniger = 0; s._alles_neu(); await _voll(s); await _druecke(s, "p:filter"); ok("Mittel leer: Knopf heisst Kaufen", _knopf_wort(s) == "Kaufen"); await _knopf_an(s); await _druecke(s, "p:filter"); ok("... danach Machen", _knopf_wort(s) == "Machen" and s._pan().mittel("reiniger") == int(V.daten().mittel.reiniger[2]))
	# --- mehrere kaputt, Sturzschaeden
	await _neu(); _kaputt("kette_riss"); _kaputt("reifen_glatt"); g.state.bikes.s51.zustand.merge({lenker = .3, rahmen = .2, fussrasten = .3}, true); s._alles_neu(); await _voll(s); ok("Alles bestellen als eine Zeile", s._finde("alles") != null); ok("Kratzer und Krummes als eine Zeile", s._finde("klein2") != null and s._finde("z:lenker") == null); await _seite(s, "Pflege viel kaputt", true); await _druecke(s, "alles"); await _knopf_an(s); ok("Beides unterwegs", best.unterwegs().size() == 2); ok("Zeile Alles ist weg", s._finde("alles") == null)
	await _druecke(s, "klein2"); await _knopf_an(s); await _handgriff_zu_ende(s); ok("Wieder gerade", s._pan().zustand("lenker", "s51") >= .9 and s._pan().zustand("rahmen", "s51") >= .9, str(g.state.bikes.s51.zustand))
	# --- Motor auseinander: Werkstatt
	await _neu(20); _kaputt("kw_lager"); s._alles_neu(); await _voll(s); await _druecke(s, "z:kurbelwelle"); ok("Knopf: Machen lassen, auch mit wenig Geld", _knopf_wort(s) == "Machen lassen" and not s._tun_.disabled and _satz_da(s, "angeschrieben"), _knopf_wort(s)); await _knopf_an(s); ok("Gemacht, der Rest ist angeschrieben", s._pan().defekte("s51").is_empty() and int(g.state.anschreiben) > 0)
	# --- ohne Geld
	await _neu(0); _kaputt("kette_riss"); s._alles_neu(); await _voll(s); await _druecke(s, "z:kette"); ok("Ohne Geld: gebraucht auf Kredit, Knopf geht", _knopf_wort(s) == "Bestellen" and not s._tun_.disabled and _satz_da(s, "angeschrieben")); await _knopf_an(s); ok("Bestellt auf Kredit", best.unterwegs().size() == 1 and best.unterwegs()[0].guete == "gebraucht")
	await _druecke(s, "z:kette"); var ab: Array = s._t_zeilen.find_children("*", "", true, false).filter(func(c: Node) -> bool: return c.get("titel") == "Abbestellen"); ok("Abbestellen ist da", ab.size() == 1); if ab.size() == 1: ab[0].pressed.emit(); await _voll(s); ok("Abbestellt", best.offene().is_empty() and int(g.state.anschreiben) == 0)

## Die Bewegung (ui/schraub_szene.gd) ohne Ueberspringen: gebucht wird genau einmal und erst am Ende. Abbrechen bucht nichts
func _p_szene() -> void:
	_kaputt("kupplung_belag"); _bis_da(best.bestelle(_w("kupplung"))); var s: Control = b.ui.oeffne("garage", {seite = "Pflege"}); await _voll(s); await _druecke(s, "z:kupplung"); await _knopf_an(s); ok("Auspacken laeuft, noch nichts gebucht", s._szene_da() and best.da().size() == 1 and s._pan().ersatzteile("kupplung", "s51") == 0)
	await b.warte(1.0); ok("Esc bricht nur die Bewegung ab", s.zurueck()); await _voll(s); ok("Paket steht noch da", not s._szene_da() and best.da().size() == 1 and s._pan().ersatzteile("kupplung", "s51") == 0 and s._tafel.visible and s._lr.visible); await _druecke(s, "z:kupplung"); ok("Derselbe Knopf geht wieder", _knopf_wort(s) == "Auspacken", _knopf_wort(s))
	for wort: String in ["Auspacken", "Anbauen"]:
		await _druecke(s, "z:kupplung"); ok("Knopf " + wort, _knopf_wort(s) == wort, _knopf_wort(s)); await _knopf_an(s); var t0 := Time.get_ticks_msec(); while s._szene_da() and Time.get_ticks_msec() - t0 < 60000: await process_frame
		var sek := (Time.get_ticks_msec() - t0) / 1000.0; print("      %s dauert %.1f s" % [wort, sek]); ok("%s laeuft von selbst zu Ende" % wort, not s._szene_da() and sek > 3.0 and sek < 40.0, "%.1f s" % sek); await _voll(s); ok("Danach ist die Garage wieder bedienbar", s._tafel.visible and s._ll.visible and s._reiter.visible and s._lr.modulate.a > .9)
	ok("Kupplung ist neu, Paket weg, Regal leer", s._pan().defekte("s51").is_empty() and best.offene().is_empty() and s._pan().ersatzteile("kupplung", "s51") == 0); g.state.bikes.s51.pannen.pflege.kette = 1.5; s._alles_neu(); await _voll(s); await _druecke(s, "p:kette"); await _knopf_an(s); ok("Pflege als Bewegung", s._szene_da())
	b.ui.schliesse_alle(); await b.warte(.5); ok("Bildschirm zu: abgebrochen, Kette bleibt trocken", float(g.state.bikes.s51.pannen.pflege.kette) > 1.0 and get_nodes_in_group("schraub_szene").is_empty())
func _p_laden() -> void:
	g.state.money = 3000; var s: Control = b.ui.oeffne("garage", {seite = "Laden"}); await _voll(s); var Zul: GDScript = load("res://scripts/law/zulassung.gd"); g.state.lager = {tag = Zul.tag(), weg = {zyl_70 = 99}}
	await _hin(s, "zylinder", "zyl_70"); ok("Zylinder nicht auf Lager: wird bestellt, Kolben und Kopf dazu gibt es gleich (0.2.3)", _knopf_wort(s) == "Alles kaufen" and _satz_da(s, "ist heute nicht im Laden") and _satz_da(s, "Versand"), _knopf_wort(s)); ok("Zeile sagt es auch", "nur bestellen" in s._finde("t:zyl_70").unter, s._finde("t:zyl_70").unter); await _seite(s, "Laden bestellen", true); await _knopf_an(s); ok("Unterwegs", best.unterwegs().size() == 1 and int(g.state.money) == 3000 - _pr("zyl_70") - 5 - _pr("kol_stock_45") - _pr("kpf_stock_45"), str(g.state.money)); await _druecke(s, "t:zyl_70"); ok("Dann kein Knopf mehr", _knopf_wort(s) == "", _knopf_wort(s))
	_bis_da(best.unterwegs()[0].nr); await b.warte(.3); await _voll(s); await _druecke(s, "t:zyl_70"); ok("Auspacken geht auch hier", _knopf_wort(s) == "Auspacken", _knopf_wort(s)); s._reiter.setze(0, false); _oben(s, 0); await _voll(s); var k: Control = s._finde("k:%d" % best.da()[0].nr); ok("Werkstatt: Paket steht ganz oben", k != null and k.titel == "Paket auspacken"); await _druecke(s, "k:%d" % best.da()[0].nr); await _knopf_an(s); await _handgriff_zu_ende(s); ok("Danach gleich beim Teil: Einbauen", s.teil == "zyl_70" and _knopf_wort(s) == "Einbauen", "%s %s" % [s.teil, _knopf_wort(s)])
	# --- Ersatzteile: heute da oder bestellen
	_kaputt("kupplung_belag"); s._ersatz_laden("kupplung"); var d0: int = Zul._kalender().tag; var da := 0; var weg := 0; for i in 400:
		Zul._kalender().tag = d0 + i; if best.auf_lager("ersatz", "kupplung", "s51"): da += 1
		else: weg += 1
	ok("Kupplung ist rund jeden zweiten Tag da", da > 150 and weg > 120, "%d da, %d nicht" % [da, weg]); for i in 400: Zul._kalender().tag = d0 + i; if best.auf_lager("ersatz", "kupplung", "s51"): break
	await _voll(s); s._ersatz_laden("kupplung"); await _voll(s); await _druecke(s, "e:kupplung"); ok("Heute da: Kaufen ohne Versand", _knopf_wort(s) == "Kaufen", _knopf_wort(s)); await _seite(s, "Laden Ersatz", true); await _knopf_an(s); ok("Liegt gleich im Regal", s._pan().ersatzteile("kupplung", "s51") == 1)
	for i in 400: Zul._kalender().tag = d0 + i; if not best.auf_lager("ersatz", "kupplung", "s51"): break
	g.state.bikes.s51.pannen.ersatz = {}; s._ersatz_laden("kupplung"); await _voll(s); await _druecke(s, "e:kupplung"); ok("Heute nicht da: Bestellen mit Versand", _knopf_wort(s) == "Bestellen" and _satz_da(s, "Versand"), _knopf_wort(s)); Zul._kalender().tag = d0

func _p_handy() -> void:
	_kaputt("kupplung_belag"); g.state.bikes.schwalbe = g.stock_config("schwalbe"); g.state.owned.schwalbe = {}; _heft("schwalbe"); _kaputt("kette_riss", "schwalbe"); var s: Control = b.ui.oeffne("handy", {app = "teile"}); await b.bilder(6); ok("Seite Teile gibt es", s.app == "teile")
	var z: Control = s._finde("t:s51:kupplung"); ok("Kaputte Kupplung steht da", z != null); ok("Auch die Kette der Schwalbe", s._finde("t:schwalbe:kette") != null); if z == null: return
	_kaputt("spiegel_ab"); g.state.bikes.s51.zustand.rahmen = .2; s._zeige("teile"); await b.bilder(4); ok("Abgebrochener Spiegel steht da, Kratzer nicht", s._finde("t:s51:spiegel") != null and s._finde("t:s51:rahmen") == null); z = s._finde("t:s51:kupplung")
	z.grab_focus(); await b.bilder(4); var kn: Array = s._du.get_children().filter(func(c: Node) -> bool: return c is Button and not c.disabled); ok("Knopf: Neue Kupplung bestellen", not kn.is_empty() and kn[0].titel == "Neue Kupplung bestellen", str(kn.map(func(k: Node) -> String: return k.titel))); _lage(s, "Handy Teile"); if kn.is_empty(): return
	kn[0].pressed.emit(); await b.bilder(6); ok("Bestellt am Handy", best.unterwegs().size() == 1 and best.unterwegs()[0].slot == "kupplung"); _bis_da(best.unterwegs()[0].nr); await b.bilder(6); ok("Rote Zahl auf der App", int(load("res://scripts/jobs/handy_api.gd").zahlen().get("teile", 0)) == 1)
	g.runden_regeln = g.eigene_regeln(); g.runden_regeln.verschleiss = "aus"; s._zeige("teile"); await b.bilder(4); ok("Regel Aus: nichts Kaputtes in der Liste", s._finde("t:s51:kupplung") == null and s._finde("t:schwalbe:kette") == null); _lage(s, "Handy Teile, Regel aus")

## Funde vom 27.12.: Werkstatt > Baugruppe > kaputtes Teil war eine Tafel ohne Knopf. Und wer ein kaputtes Teil ausbaut, hat es auch im Regal kaputt liegen
func _p_sackgasse() -> void:
	for x: Array in [["s51", "kupplung_belag", "Bestellen"], ["beta", "kolben_fresser_zylinder" if not V.hat_slot("beta", "kolben") else "kolben_fresser", "Bestellen"], ["eride", "regler_durch_controller" if V.hat_slot("eride", "controller") else "regler_durch", "Bestellen"], ["s51", "kette_lang", "Machen"], ["s51", "kw_lager", "Machen lassen"]]:
		await _neu(2000); var m: String = x[0]; g.state.bikes[m] = g.stock_config(m); g.state.owned[m] = {}; g.state.current = m; _heft(m); _kaputt(x[1], m); var slot: String = V.def(x[1]).slot; var s: Control = b.ui.oeffne("garage", {seite = "Werkstatt"}); await _voll(s); s.gruppe = s._gruppe_von(slot); s._platz_an(slot); await _voll(s)
		var id: String = s._drin(slot); await _druecke(s, "t:" + id); var z: Control = s._finde("t:" + id); ok("%s %s: Zeile sagt kaputt" % [m, x[1]], z != null and z.unter == "Drin, kaputt" and z.rot, str(z.unter) if z else ""); ok("%s %s: Tafel hat den naechsten Knopf" % [m, x[1]], _knopf_wort(s) == x[2] and s._haupt.is_valid() and not _satz_da(s, "Bald kaputt"), _knopf_wort(s))
		if x[1] == "kupplung_belag": await _seite(s, "Werkstatt kaputte Kupplung", true)
		if x[2] != "Bestellen": b.ui.schliesse_alle(); await b.warte(.3); continue
		await _knopf_an(s); ok("... bestellt, und man bleibt am Teil", best.unterwegs().size() == 1 and s.seite == "Werkstatt" and s.offen == slot); _bis_da(best.unterwegs()[0].nr); s._alles_neu(); await _voll(s); await _druecke(s, "t:" + id); ok("... Auspacken", _knopf_wort(s) == "Auspacken", _knopf_wort(s)); await _knopf_an(s); await _handgriff_zu_ende(s)
		await _druecke(s, "t:" + id); ok("... Anbauen", _knopf_wort(s) == "Anbauen", _knopf_wort(s)); await _knopf_an(s); await _handgriff_zu_ende(s); ok("... heil", s._pan().defekte(m).is_empty() and s.seite == "Werkstatt", str(s._pan().defekte(m).map(func(d: Dictionary) -> String: return d.id))); b.ui.schliesse_alle(); await b.warte(.3)
	# Fund 1: die Meldung waehrend der Fahrt sagt, wo das neue Teil herkommt, und passt ganz auf den Balken
	var M: GDScript = load("res://scripts/ui/meldungen.gd"); var karte: Control; var kurz := 0
	for m: String in ["s51", "beta", "jet", "ninja", "r125", "eride"]:
		g.state.bikes[m] = g.stock_config(m); g.state.current = m; var v: Node = V.new(); v.process_mode = Node.PROCESS_MODE_DISABLED; root.add_child(v); v._binde(g.state.bikes[m])
		for x: Dictionary in v._meine:
			if float(x.reparatur.teil) <= 0.0 or int(x.schwere) != 2: continue
			var wo: String = v._woher(x.slot); if v.braucht_teil(x.slot): ok("%s: sagt wo das Teil herkommt" % x.id, "Handy" in wo and "Garage" in wo, wo)
			for t: Array in [[V.fuer(x, m).vorwarnung.text, v._tipp(x) + " " + wo.replace("Handy ", "Handy [H] ")], ["Notdürftig geflickt", "%s. Hält ungefähr 28 km. %s" % [V.fuer(x, m).name, wo.replace("Handy ", "Handy [H] ")]], ["Geflickt hält nicht ewig", "%s: noch etwa 4,2 km. %s" % [V.fuer(x, m).name, wo.replace("Handy ", "Handy [H] ")]]]:
				karte = M.ToastKarte.new(t[0], t[1], "warn"); karte.form(0, b.ui.meldungen._breit()); ok("Meldung passt ganz: %s %s" % [m, x.id], " ".join(karte._z) == t[1].strip_edges(), " / ".join(karte._z)); karte.free(); kurz += 1
		v.queue_free()
	ok("genug Meldungen geprueft", kurz > 60, str(kurz))
	# Kaputtes ausbauen, anderes einbauen: der Schaden liegt mit im Regal und kommt wieder mit
	await _neu(2000); g.state.current = "s51"; var neu := ""; for t: Dictionary in g.catalog.parts: if t.slot == "kette" and "s51" in t.get("fits", ["s51"]) and int(t.get("price", 0)) > 0: neu = t.id; break
	g.state.owned.s51[neu] = true; g.state.bikes.s51.parts.kette = neu; _heft("s51"); _kaputt("kette_riss"); var s2: Control = b.ui.oeffne("garage", {seite = "Werkstatt"}); await _voll(s2); var serie: String = g.stock_config("s51").parts.kette; s2.gruppe = s2._gruppe_von("kette"); s2._platz_an("kette"); await _voll(s2); await _druecke(s2, "t:" + serie); ok("Serienkette einbauen", _knopf_wort(s2) == "Einbauen", _knopf_wort(s2)); await _knopf_an(s2)
	ok("Moped ist heil, die gerissene Kette liegt im Regal", s2._pan().defekte("s51").is_empty() and s2._pan().regal_schaden("s51", neu).get("id", "") == "kette_riss"); var z2: Control = s2._finde("t:" + neu); ok("Regal zeigt: kaputt", z2 != null and z2.unter == "Kaputt, liegt im Regal" and z2.rot, str(z2.unter) if z2 else ""); await _druecke(s2, "t:" + neu); ok("Die Tafel sagt es vor dem Einbauen", _satz_da(s2, "Das Teil ist kaputt")); await _seite(s2, "Werkstatt kaputt im Regal", true); await _knopf_an(s2)
	ok("Wieder eingebaut: immer noch gerissen", s2._pan().defekte("s51").map(func(d: Dictionary) -> String: return d.id) == ["kette_riss"] and int(g.state.money) == 2000)
func _p_aus() -> void:
	_kaputt("kupplung_belag"); var nr: int = best.bestelle(_w("kupplung")); _bis_da(nr); g.runden_regeln = g.eigene_regeln(); g.runden_regeln.verschleiss = "aus"; var s: Control = b.ui.oeffne("garage", {seite = "Pflege"}); await _voll(s); ok("Lobby-Regel Aus: keine Seite Pflege", not "Pflege" in s._reiter.namen and s.seite == "Werkstatt", str(s._reiter.namen))
	ok("Das Paket kann man trotzdem auspacken", s._finde("k:%d" % nr) != null); await _druecke(s, "k:%d" % nr); await _knopf_an(s); await _handgriff_zu_ende(s); ok("... und es liegt im Regal", int(g.state.bikes.s51.pannen.ersatz.get("kupplung", 0)) == 1); s._reiter.setze(1); await _voll(s); ok("Laden ohne Ersatzteile", s._finde("g:ersatz") == null)
	g.runden_regeln = {}; g.regeln_neu.emit(); await _voll(s); ok("Regel wieder an: Pflege ist zurueck", "Pflege" in s._reiter.namen and s.seite == "Laden", str(s._reiter.namen))

## Was kosten Ersatzteile (mit Versand) und Pflege zusammen, gemessen an den Einnahmen? Vorgabe (schaden_soll.md): ein Durchschnittsspieler rund 10 bis 15 %, nicht mehr.
## Gemessen am 27.12. (30 h, S51 Serie | Sport | Ende): normal gepflegt 2,7 | 2,4 | 2,8 %, normal nie gepflegt 3,3 | 3,1 | 2,9 %, Quaeler 42 | 27 | 53 %. Wer ruhig faehrt, bei dem geht wie gewuenscht fast nichts kaputt, darum bleibt er unter der Spanne
## Fahrstile und Ausbau wie in test_verschleiss.gd "balance". Einnahmen je Stunde aus test_jobs.gd "wirtschaft" (Stand 0.2.2, legal, Ruf-Stufe 1, 3 und 5). Der Spieler ist alle 15 Minuten daheim: Kaputtes und Ueberfaelliges wird bestellt, Faelliges gepflegt, Altteile werden verkauft
const EIN := {serie = 707.0, sport = 1156.0, ende = 1772.0}
func _p_kosten() -> void:
	var TV: GDScript = load("res://dev/test_verschleiss.gd"); var std := 12; var stile := ["normal"]; for x in OS.get_cmdline_user_args():
		if x.begins_with("--stunden="): std = int(x.trim_prefix("--stunden="))
		if x.begins_with("--stile="): stile = Array(x.trim_prefix("--stile=").split(","))
	print("      Stil    Ausbau  gepflegt   Teile/h  Versand/h  Werkstatt/h  Pflege/h  Altteile/h   Summe/h   Anteil   Teile je h"); for stil: String in stile: for stufe: String in EIN: for pf: bool in [true, false]: await _rechne(TV, stil, stufe, pf, std)
func _rechne(TV: GDScript, stil: String, stufe: String, gepflegt: bool, std: int) -> void:
	await _neu(1000000); var c: Dictionary = g.state.bikes.s51; for id: String in TV.STUFEN[stufe]: var kt: Dictionary = V.katalogteil(id); if not kt.is_empty(): c.parts[kt.slot] = id
	var w: Node = V.new(); w.stumm = true; w.process_mode = Node.PROCESS_MODE_DISABLED; root.add_child(w); w.b = null; V.pflege_seite = true; w.an(c); var s: Dictionary = TV.STIL[stil]; var r := RandomNumberGenerator.new(); r.seed = hash(stil + stufe); var a := {teile = 0.0, versand = 0.0, werkstatt = 0.0, pflege = 0.0, alt = 0.0}; var n := 0; var arten := {}; var dt := 10.0
	var Motor: GDScript = TV.Motor; var p: Variant = Motor.params(c); var m: Object = Motor.new(); m.setup(c, p); var nm: float = m.nm_peak * float(s.last); var ges: float = float(m.gears[mini(2, m.gears.size() - 1)])
	for i in std * 360:
		var u := {fahrt = dt}; var wild := r.randf_range(.3, 1.7); for k: String in s: if not k in ["sturz", "stuerze", "last", "landung", "holper", "klemmer"]: u[k] = float(s[k]) * dt / 3600.0 * wild
		if r.randf() < float(s.stuerze) * dt / 3600.0: w.sturz(r.randf_range(1.5, 9.0) if r.randf() < .9 else 16.0)
		if r.randf() < float(s.landung) * 2.5 * dt / 3600.0: u.landung = .4 * r.randf_range(.3, 1.7)
		if r.randf() < float(s.holper) * dt / 3600.0: u.holper = r.randf_range(.5, 1.5)
		if r.randf() < float(s.get("klemmer", 0.0)) * dt / 3600.0 and w.fahrbereit(): w._klemmer_vorbei()
		var mi := dt / 60.0 * float(s.vollgas) / 40.0; u.last_welle = mi * maxf(0.0, nm / float(p.nm_welle) - 1.0); u.last_motor = mi * maxf(0.0, nm / 11.0 - 1.0) * .5; u.last_kupplung = mi * maxf(0.0, nm / float(p.kupplung_nm) - .85); u.last_kette = mi * maxf(0.0, nm * ges / float(p.kette_nm) - .8)
		w._pruef = 1.0; w.takt(dt, u); for d: Dictionary in (w.defekte() if not w._f.liste.is_empty() else []):
			if d.liegenbleiber and d.geht: w.notreparatur(d.id)
			elif d.liegenbleiber: a.werkstatt += w.kosten(d.slot, "werkstatt") + 60; w.reparieren(d.slot, "werkstatt")
		if i % 90 != 89: continue
		if gepflegt: for q: Dictionary in w.pflege("s51"):
			if int(q.stand) == 0: continue
			if q.mittel != "" and w.mittel(q.mittel) <= 0: a.pflege += float(V.daten().mittel[q.mittel][1]); g.state.mittel[q.mittel] = int(V.daten().mittel[q.mittel][2])
			w.pflegen(q.id, "s51")
		var erst := true; for t: Dictionary in w.teile("s51"):
			if not best.wort(t) in ["Kaputt", "Überfällig"] or t.schoenheit and i % 360 != 359: continue
			var x: int = w.kosten(t.slot, "werkstatt", "s51"); if not t.geht_selbst: a.werkstatt += x; n += 1; w.reparieren(t.slot, "werkstatt", "s51"); continue
			if w.braucht_teil(t.slot, "s51"):
				var o: Dictionary = best.angebot(_w(t.slot)); a.teile += o.teil; a.versand += o.versand if erst else 0; erst = false; n += 1; var wie := "%s %s %s" % [t.slot, best.wort(t), t.defekt.get("art_id", "")]; arten[wie] = int(arten.get(wie, 0)) + 1; for sl: String in best.fehlende(t.slot, "s51"): w.ins_regal(sl, "s51")
			else: a.teile += w.kosten(t.slot, "selbst", "s51")
			w.reparieren(t.slot, "selbst", "s51")
	a.alt = -float(w.schrott().wert); var ein: float = EIN[stufe] * float(TV.ARBEIT[stil]); var ganz := 0.0; for k: String in a: a[k] /= std; ganz += a[k]
	var anteil := ganz / ein * 100.0; print("      %-7s %-7s %-8s  %8.1f  %9.1f  %11.1f  %8.1f  %10.1f  %8.1f  %6.1f %%   %.2f" % [stil, stufe, "ja" if gepflegt else "nie", a.teile, a.versand, a.werkstatt, a.pflege, a.alt, ganz, anteil, float(n) / std]); w.queue_free()
	if laut: var al: Array = arten.keys(); al.sort_custom(func(q: String, y: String) -> bool: return arten[q] > arten[y]); print("         ", ", ".join(al.slice(0, 14).map(func(q: String) -> String: return "%s %d" % [q.strip_edges(), arten[q]])))
	if stil == "irre": ok("Quaeler, %s: behaelt trotzdem genug, um weiterzumachen" % stufe, anteil <= 60.0, "%.1f %%" % anteil)
	if stil == "normal": ok("Durchschnittsspieler, %s, %s: Ersatz und Pflege zusammen hoechstens 15 %% der Einnahmen" % [stufe, "gepflegt" if gepflegt else "nie gepflegt"], anteil <= 15.0, "%.1f %%" % anteil)

## Warenkorb im Laden (0.2.3): alles sammeln, auf einmal holen, ein Versand
func _korbknopf(s: Control, wort: String) -> BaseButton:
	for k: Node in s._t_zeilen.get_children(): if k is BaseButton and str(k.get("titel") if k.get("titel") != null else k.get("text")) == wort: return k
	return null
func _p_korb() -> void:
	g.state.money = 3000; g.state.erase("korb"); var s: Control = b.ui.oeffne("garage", {seite = "Laden"}); await b.warte(.6)
	ok("Leerer Korb: keine Zeile", s._finde("g:korb") == null)
	s._zum_teil("zyl_60"); await b.warte(.3); var k := _korbknopf(s, "In den Warenkorb"); ok("Am Teil steht der Knopf", k != null, str(s._t_zeilen.get_children().map(func(x: Node) -> String: return str(x.get("titel")) + str(x.get("text")))))
	if k == null: return
	k.pressed.emit(); await b.warte(.3); var l: Array = s._korb(); ok("Zylinder liegt im Korb, mit allem, was er braucht", l.size() >= 1 and l[0] == "zyl_60" and U.braucht(s._cfg(), "zyl_60", func(i: String) -> bool: return s._habe(i) or i in l).is_empty(), str(l))
	ok("... und der Knopf nimmt ihn wieder raus", _korbknopf(s, "Aus dem Warenkorb") != null); _korbknopf(s, "Aus dem Warenkorb").pressed.emit(); await b.warte(.2); ok("Raus, und Kolben und Kopf gehen mit", s._korb().is_empty(), str(s._korb()))
	for id: String in ["aus_sport", "ver_19", "zyl_60", "luf_sport"]: if not id in s._korb(): s._zum_teil(id); await b.warte(.1); s._in_korb(id); await b.warte(.1)
	l = s._korb(); ok("Vier Teile gesammelt, keins doppelt", ["aus_sport", "ver_19", "zyl_60", "luf_sport"].all(func(i: String) -> bool: return l.count(i) == 1), str(l))
	var h: Dictionary = s._holen(l); var einzeln := 0; for i: String in l: einzeln += s._preis_von(i)
	ok("Preis: Teile und hoechstens ein Versand", h.summe == einzeln + h.versand and h.versand <= 6, "%d = %d + %d" % [h.summe, einzeln, h.versand])
	s.gruppe = ""; s.offen = ""; s._seite("Laden"); await b.warte(.2); var z: Control = s._finde("g:korb"); ok("Im Laden steht der Warenkorb mit Summe", z != null and z.rechts != "", str(z.rechts) if z else "")
	z.pressed.emit(); await b.warte(.3); ok("Seite Warenkorb: eine Zeile je Teil", l.all(func(i: String) -> bool: return s._finde("k:" + i) != null) and s._finde("korb") != null and s._finde("leeren") != null)
	s._korb_info(); await b.warte(.2); ok("Grosser Knopf holt alles", s._haupt.is_valid() and s._t_preis.text != "", s._tun_.titel + " " + s._t_preis.text); var geld := int(g.state.money); s._tu_es(); await b.warte(.4)
	ok("Bezahlt wird genau die Summe", geld - int(g.state.money) == h.summe, "%d" % (geld - int(g.state.money))); ok("Alles gehoert dir oder ist unterwegs", l.all(func(i: String) -> bool: return s._habe(i) or not best.fuer("teil", "s51", i).is_empty())); ok("Der Korb ist leer", s._korb().is_empty() and s.gruppe == "")
	var weg: Array = best.offene("s51"); if not weg.is_empty(): _bis_da(weg[0].nr); ok("Alles kommt zusammen an", best.unterwegs().is_empty(), str(weg.size()))
	# zu wenig Geld: nichts wird gekauft
	g.state.money = 5; s._besitz_.clear(); s._in_korb("rei_slick" if "rei_slick" in U.passende("reifen", "s51") else U.passende("reifen", "s51")[-1]); await b.warte(.1); var n: int = s._korb().size(); s._gruppe_an("korb"); s._korb_info(); await b.warte(.2); ok("Zu wenig Geld: Knopf ist aus, Grund steht da", n > 0 and not s._haupt.is_valid(), str(n))
	s.zurueck(); await b.warte(.1); ok("Zurueck fuehrt in den Laden", s.gruppe == "" and s.seite == "Laden"); g.state.korb = {s51 = ["quatsch", 7, null], sr50 = 3}; ok("Unsinn im Spielstand stoert nicht", s._korb().is_empty())
