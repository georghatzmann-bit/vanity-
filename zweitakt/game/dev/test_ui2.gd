extends "res://dev/test_ui.gd"
## Pruefstand fuer Werkstatt, Haendler, Handy, Rathaus und Lobby: jede Unterseite in sechs Fenstergroessen, dazu die Ablaeufe (kaufen, einbauen, lackieren, reparieren, anmelden ...).
## Aufruf: cd game && nice -n 10 godot --headless --path . --script res://dev/test_ui2.gd [-- --laut] [--nur=garage,handy] [--kurz] [--kurz --ablauf = nur die Ablaeufe]
var nur := []
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); for s in OS.get_cmdline_user_args(): if s.begins_with("--nur="): nur = s.trim_prefix("--nur=").split(",")
	U = load("res://scripts/ui/umbau.gd"); UB = load("res://dev/umbauten.gd"); b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); await b.warte(1.0); await b.ui.show_menu(); await b.warte(.3); b.ui.start_game(); await b.warte(.5); b.g.state.money = 6000
	if "rat" in nur: root.size = GROESSEN[2]; var sr: Control = b.ui.oeffne("garage", {}); await _voll(sr); print("== Rat, zwei Teile zusammen"); await _rat_paar(sr); await _rat_wort(sr); b.ui.schliesse_alle(); await b.warte(.4)          # --nur=rat: nur der Ablauf mit Akku, Controller und Motor
	for n: String in ["garage", "dealer", "handy", "rathaus", "lobby"]:
		if not b.ui.gibt(n) or not (nur.is_empty() or n in nur): continue
		var vor := _knoten(root); for g: Vector2i in GROESSEN if not "--kurz" in OS.get_cmdline_user_args() else [] if "--ablauf" in OS.get_cmdline_user_args() else [GROESSEN[0], GROESSEN[2]]:
			root.size = g; await b.bilder(4); print("== %s %d x %d" % [n, g.x, g.y]); var s: Control = b.ui.oeffne(n, {}); await b.bilder(5); ok(n + " oeffnet", s != null); if s: await call("_t_" + n, s, "%s %dx%d" % [n, g.x, g.y], g == GROESSEN[0] or g == GROESSEN[2])
			b.ui.schliesse_alle(); await b.warte(.3); ok(n + " schliesst", not b.ui.offen(), str(b.ui.stapel))
		if has_method("_ablauf_" + n): root.size = GROESSEN[2]; await b.bilder(3); print("== %s Ablauf" % n); await call("_ablauf_" + n); b.ui.schliesse_alle(); await b.warte(.4)
		b.ui.meldungen.leeren(); await b.bilder(3)
		ok("%s laesst nichts liegen" % n, _knoten(root) <= vor + 6, "%d statt %d" % [_knoten(root), vor])
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func _knoten(n: Node) -> int:
	var x := 1; for c in n.get_children(): x += _knoten(c)
	return x
func _seite(s: Control, n: String, wege: bool) -> void:
	if s.get("_lr"): s._lr.follow_focus = true             # wie nach jedem Tastendruck (garage.gd _input): die Liste rollt dann mit
	await b.bilder(4); _lage(s, n); if wege: _wege(s, n)
# ------------------------------------------------------------------ Werkstatt
var U: GDScript; var UB: GDScript                ## umbau.gd und die Umbauten der Pruefstaende; erst nach dem Start laden: vorher gibt es "Game" noch nicht
## Einbauen zeigt seit 0.2.5 erst den Film (schraub_szene.gd) und bucht danach: hier gleich ueberspringen
func _film_zu(s: Control) -> void: if is_instance_valid(s) and s.get("_im_film") and s._szene_da(): s._szene.ueberspringen(); s._sperre = 0          # die Sperre gegen den Druck zu viel prueft test_einbaufilm.gd
func _voll(s: Control) -> void:
	await b.bilder(2); _film_zu(s); await b.bilder(1); var n := 0; while not s._warte.is_empty() and n < 200: n += 1; await process_frame
	await b.bilder(3)
## 0.2.2: Die Werkstatt ist neu (garage.gd). Vorgabe des Auftraggebers: Baugruppen statt Faecher, in der Werkstatt nur eigene Teile, gekauft wird im Laden und nur was auf Lager ist.
## Deshalb pruefen wir hier andere Wege als bis 0.2.1: Kaufen und Einbauen sind zwei Klicks (vorher einer), dafuer sieht man vorher, was es bringt. Vom Oeffnen bis eingebaut hoechstens 5 (Gruppe, Platz, Teil, Kaufen, Einbauen)
func _t_garage(s: Control, n: String, w: bool) -> void:
	for i in s.SEITEN.size(): _oben(s, i); await _voll(s); await _seite(s, "%s %s" % [n, s.SEITEN[i]], w)
	for seite in 2:
		_oben(s, seite); await _voll(s)
		for g: String in U.gruppen("s51").map(func(q: Dictionary) -> String: return q.id):
			if seite == 1 and g == "profi": continue
			s._gruppe_an(g); await _voll(s); await _seite(s, "%s %s %s" % [n, s.seite, g], w); if not w: continue
			var pl: Array = s.LACK_TEILE.map(func(q: Array) -> String: return q[0]) if g == "lack" and seite == 0 else s._slots()
			for sl: String in pl:
				if s._finde("s:" + sl) == null: continue
				s._platz_an(sl); await _voll(s); await _seite(s, "%s %s %s %s" % [n, s.seite, g, sl], false); if g != "lack": s._stufe_zurueck(); await _voll(s)
				elif sl in ["farbe", "design", "musterfarbe"]: s._stufe_zurueck(); await _voll(s)
	_oben(s, 1); s._such.text = "auspuff"; s._suche("auspuff"); await _voll(s); await _seite(s, n + " Suche", w); ok(n + ": Suche findet Auspuffe", s._finde("t:aus_sport") != null); s._such.text = ""; s._suche(""); s._reiter.setze(0); await _voll(s)
func _oben(s: Control, i: int) -> void: s.gruppe = ""; s.offen = ""; s.teil = ""; s._reiter.setze(i, false); s._seite(s.SEITEN[i])
func _druecke(s: Control, k: String) -> void:
	var z: Control = s._finde(k); ok("Zeile da: " + k, z != null); if z == null: return
	s._maus = true; z.grab_focus(); if z.folgt_maus: z.pressed.emit()
	else: s.klicks += 1
	await _voll(s)
## Von ganz vorn bis zum gewaehlten Teil: Baugruppe, Platz, Teil. Gibt die Klicks zurueck
func _hin(s: Control, sl: String, id: String, seite := 1) -> int:
	s.gruppe = ""; s.offen = ""; s.teil = ""; s._reiter.setze(seite, false); s._seite(s.SEITEN[seite]); await _voll(s); s.klicks = 0; await _druecke(s, "g:" + s._gruppe_von(sl)); if s.offen != sl: await _druecke(s, "s:" + sl)
	if s._finde("t:" + id): await _druecke(s, "t:" + id)
	return s.klicks
func _knopf_wort(s: Control) -> String: return s._tun_.titel if s._tun_.visible else ""
## Seit 0.2.2 rechnet der Laden vor dem Kauf, ob das Teil etwas bringt: Der Kauf wartet auf die Rechnung (hier unter Last auch mal laenger). Bringt es nichts, steht danach "Doch kaufen" da: der zweite Klick kauft
func _knopf_an(s: Control) -> void:
	if not s._tun_.visible or s._tun_.disabled: return
	s._tun_.pressed.emit(); if s._kauf_dann == "": await _voll(s); return
	var t := Time.get_ticks_msec()
	while s._kauf_dann != "" and Time.get_ticks_msec() - t < 15000: await process_frame
	await _voll(s); if _knopf_wort(s) == "Doch kaufen": s._tun_.pressed.emit(); s.klicks -= 1; await _voll(s)          # der zweite zaehlt nicht: wer liest, was dasteht, sieht "Doch kaufen" schon vor dem ersten
func _satz_da(s: Control, t: String) -> bool: return s._t_zeilen.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return t in l.text)
## Spieltag suchen, an dem alles aus der Liste im Laden steht (die Regel selbst bleibt, wie sie ist)
func _lager_voll(l: Array) -> void:
	b.g.state.lager = {}; var Zul: GDScript = load("res://scripts/law/zulassung.gd"); var d0: int = Zul.tag()
	for i in 600: Zul._kalender().tag = d0 + i; if l.all(func(id: String) -> bool: return U.lager(id, Zul.tag()) > 0): return
	ok("Tag gefunden, an dem alles da ist", false, str(l))
## E Ride (0.2.2, Befund der Schlusspruefung): 8399 Euro fuer 0,1 PS ohne ein Wort. Jetzt steht es vor dem Kauf da, der Rat nennt das Paar, und wer ihm folgt, wird schneller
func _rat_paar(s: Control) -> void:
	var g: Node = b.g; var D: GDScript = load("res://scripts/bike/dyno.gd"); _frisch("eride"); s.moped = "eride"; s.gruppe = ""; s.offen = ""; s._besitz_.clear(); g.state.money = 60000; s._alles_neu(); await _voll(s); _lager_voll(["er_con_aetos"])
	await _hin(s, "motor", "er_mot_ryuga81"); await _ruhig(s); ok("Ryuga-Rennmotor allein: Warnung steht da", _satz_da(s, "Dazu brauchst du noch") and (_satz_da(s, "Zusammen mit") or _satz_da(s, "Bringt dir jetzt nichts")), str(s._fertig.get(s._schl("er_mot_ryuga81"), {}).get("nicht")))
	await _hin(s, "controller", "er_con_aetos"); await _ruhig(s); var w: Array = s._fertig.get(s._schl("er_con_aetos"), {}).get("rat", []); ok("Controller allein: sagt, was dazugehoert", _satz_da(s, "Zusammen mit") and not w.is_empty(), str(w))
	var c: Dictionary = g.state.bikes.eride; c.parts.kettenrad = "er_kra_44"; c.parts.bremsen = "er_bre_vier"; s._besitz_.clear(); g.state.money = 900000; s.gruppe = ""; s.offen = ""; s._alles_neu(); await _voll(s); _oben(s, 0); await _voll(s); await _ruhig(s); while s._rtask >= 0: await process_frame
	var r: Dictionary = s._rat; ok("E Ride: der Rat nennt mehrere Teile zusammen", not r.is_empty() and r.teile.size() > 1 and str(r.satz).begins_with("Zusammen"), str(r)); if r.is_empty(): return
	var v0 := float(D.stats(c).vmax); var geld := int(g.state.money); await _druecke(s, "rat"); ok("... und fuehrt zum ersten davon", s.teil == r.teil and _satz_da(s, "Gehört zusammen mit"), s.teil)
	for i: String in r.teile: U.montiere(s.eco, "eride", [i])
	ok("... alle zusammen: so viel schneller wie versprochen, zum genannten Preis", str(r.satz).contains("%d km/h schneller" % roundi(float(D.stats(c).vmax) - v0)) and geld - int(g.state.money) == int(r.preis), "%s, %.0f -> %.0f, %d statt %d Euro" % [r.satz, v0, D.stats(c).vmax, geld - int(g.state.money), r.preis])
	g.state.bikes.erase("eride"); g.state.owned.erase("eride"); s.moped = "s51"; s.gruppe = ""; s.offen = ""; s._besitz_.clear(); s._alles_neu(); await _voll(s)
## Pruefer 27.12.: Der Rat versprach 15 km/h, nach Kauf und Einbau waren es 3, der zweite Schritt hiess ploetzlich anders. Deshalb hier derselbe Weg wie ein Spieler: Rat, Kaufen, Einbauen, weiter mit dem, was dasteht
const Stil_ := preload("res://scripts/ui/stil.gd")
func _rat_wort(s: Control) -> void:
	var g: Node = b.g; var D: GDScript = load("res://scripts/bike/dyno.gd")
	for q: Array in [["s51", 150, true], ["s51", 5000, false], ["beta", 200, false], ["beta", 5000, true], ["jet", 400, true], ["ninja", 900, false], ["r125", 900, false]]:
		var m: String = q[0]; if not g.catalog.bikes.has(m): continue
		var n := "Rat %s, %d Euro" % [m, q[1]]; _frisch(m); s.moped = m; s.gruppe = ""; s.offen = ""; s._plan = {}; s._besitz_.clear(); g.state.money = q[1]; s._alles_neu(); await _voll(s); _oben(s, 0); await _voll(s); while s._rtask >= 0: await process_frame
		await _voll(s); var r: Dictionary = s._rat.duplicate(true); if r.is_empty() or r.art in ["sparen", "bestellen"]: print("   ", n, ": ", r.get("art", "nichts"), " ", r.get("titel", "")); continue
		var c: Dictionary = g.state.bikes[m]; var v0 := float(D.stats(c).vmax); var geld := int(g.state.money); var weg: Array[String] = [r.titel]; ok(n + ": Preis steht ganz da", s._finde("rat").rechts == (Stil_.geld(r.preis) if int(r.preis) > 0 else "")); await _druecke(s, "rat")
		for schritt in 24:
			if r.teile.all(func(i: String) -> bool: return U.drin(c, U.teil(i).slot) == i): break
			var wort := _knopf_wort(s); var t: String = s.teil; if s.offen == "einstellen": s._uebersetzen(r.teile[-1]); break
			if t != "" and s._habe(t) and U.drin(c, U.teil(t).slot) != t and s._zum_kaufen(s._plan_rest(t)).all(s._habe) or wort in ["Kaufen", "Doch kaufen"]: await _knopf_an(s); weg.append(wort)
			elif wort == "Im Laden": await _knopf_an(s); weg.append(wort); await _hin(s, U.teil(t).slot, t)
			elif q[2] and s._t_zeilen.get_children().any(func(k: Node) -> bool: return k.has_meta("zeig")): var k: Control = s._t_zeilen.get_children().filter(func(x: Node) -> bool: return x.has_meta("zeig"))[0]; weg.append(k.text if "text" in k else "zeig"); k.pressed.emit(); await _voll(s)
			else: _oben(s, 0); await _voll(s); weg.append(s._rat.get("titel", "?")); ok(n + ": vorn steht, was noch fehlt", s._rat.get("weiter", false) or r.teile.size() == 1, str(s._rat.get("titel", ""))); await _druecke(s, "rat")
			await _ruhig(s)
		var plus := roundi(float(D.stats(c).vmax) - v0); var tempo := "%d km/h schneller" % plus; print("   ", n, ": ", " > ".join(weg), " | ", r.satz, " | wirklich ", plus, " km/h, ", geld - int(g.state.money), " Euro | ", s._text.text)
		ok(n + ": haelt, was er versprach", (r.satz as String).contains(tempo) or not (r.satz as String).contains("km/h schneller"), "%s, wirklich %d" % [r.satz, plus]); ok(n + ": zum genannten Preis", geld - int(g.state.money) == int(r.preis), "%d statt %d" % [geld - int(g.state.money), r.preis])
		if plus >= 2 and r.teile.size() > 1: ok(n + ": zum Schluss steht der ganze Gewinn da", tempo in s._text.text, s._text.text)
		if m != "s51": g.state.bikes.erase(m); g.state.owned.erase(m)
	_frisch("s51"); s.moped = "s51"; s.gruppe = ""; s.offen = ""; s._plan = {}; s._besitz_.clear(); g.state.money = 6000; s._alles_neu(); await _voll(s)
func _ruhig(s: Control) -> void:
	var t := Time.get_ticks_msec()
	while not s.ruhig() and Time.get_ticks_msec() - t < 15000: await process_frame
func _ablauf_garage() -> void:
	var g: Node = b.g; var alle: Array = g.catalog.bikes.keys(); g.state.money = 3000; var s: Control = b.ui.oeffne("garage", {}); await _voll(s)
	ok("Hoechstens fuenf Reiter", s.SEITEN.size() <= 5); ok("Es geht mit den Baugruppen los", s.seite == "Werkstatt" and s.gruppe == "" and s._finde("g:motor") != null and s._finde("g:auspuff") != null and s._finde("rat") != null)
	# --- jedes Moped: Werkstatt zeigt nur eigene Teile, der Laden nur Teile, die passen und Geld kosten. Elektro hat Akku statt Vergaser
	for bi: String in alle:
		_frisch(bi); s.moped = bi; s.gruppe = ""; s.offen = ""; s._besitz_.clear(); U.bereit(bi); s._alles_neu(); await _voll(s); var gr: Array = U.gruppen(bi).map(func(q: Dictionary) -> String: return q.id); ok("Baugruppen: " + bi, ("akku" in gr) == g.elektrisch(bi) and ("auspuff" in gr) != g.elektrisch(bi), str(gr))
		for q: Dictionary in U.gruppen(bi): for sl: String in s._slots(q.id): ok("Laden %s %s: alles passt" % [bi, sl], s._ware(sl).all(func(id: String) -> bool: return id in U.passende(sl, bi) and int(U.teil(id).price) > 0))
	for bi: String in alle: if bi != "s51": g.state.bikes.erase(bi); g.state.owned.erase(bi)
	_frisch("s51"); s.moped = "s51"; s.gruppe = ""; s.offen = ""; s._alles_neu(); await _voll(s); _lager_voll(["aus_sport", "aus_kurz", "aus_reso", "zyl_70", "zyl_90", "kw_verst"])
	await _hin(s, "auspuff", "aus_stock", 0); ok("Werkstatt: nur was mir gehoert", s._finde("t:aus_stock") != null and s._finde("t:aus_sport") == null); ok("... und der Weg in den Laden", s._finde("laden") != null)
	# --- kaufen, einbauen, abnehmen
	var n := await _hin(s, "auspuff", "aus_sport"); ok("Laden: Knopf heisst Kaufen", _knopf_wort(s) == "Kaufen", _knopf_wort(s)); ok("Preis steht dabei", s._t_preis.text == load("res://scripts/ui/stil.gd").geld(_pr("aus_sport")), s._t_preis.text); await _knopf_an(s)
	ok("Gekauft und bezahlt, aber noch nicht dran", s.eco.besitzt("aus_sport") and int(g.state.money) == 3000 - _pr("aus_sport") and str(g.state.bikes.s51.parts.auspuff) == "aus_stock", str(g.state.money)); ok("Derselbe Knopf baut jetzt ein", _knopf_wort(s) == "Einbauen", _knopf_wort(s)); var t := Time.get_ticks_msec(); s._tun_.pressed.emit(); ok("Film laeuft, noch nicht gebucht", s._szene_da() and str(g.state.bikes.s51.parts.auspuff) == "aus_stock"); _film_zu(s); ok("Teil zaehlt nach dem Film", str(g.state.bikes.s51.parts.auspuff) == "aus_sport" and not s._szene_da()); ok("Hoechstens 5 Klicks", s.klicks <= 5, str(s.klicks))
	while s.raum.einbau_laeuft() and Time.get_ticks_msec() - t < 4000: await process_frame
	ok("Einbau dauert hoechstens 0,8 s", s.raum.EINBAU <= .8); await _voll(s); ok("Tafel sagt: Drin", s._t_preis.text == "Drin" and s.teil == "aus_sport", s._t_preis.text)
	n = await _hin(s, "auspuff", "aus_stock", 0); await _knopf_an(s); ok("Zurueck auf Serie kostet nichts", str(g.state.bikes.s51.parts.auspuff) == "aus_stock" and int(g.state.money) == 3000 - _pr("aus_sport")); await _hin(s, "auspuff", "aus_sport", 0); s._tun_.pressed.emit(); ok("Esc im Film: nichts passiert", s.zurueck() and not s._szene_da() and str(g.state.bikes.s51.parts.auspuff) == "aus_stock"); await _hin(s, "auspuff", "aus_sport", 0); s._tun_.pressed.emit(); _film_zu(s); ok("Eigenes Teil kostet nichts mehr", str(g.state.bikes.s51.parts.auspuff) == "aus_sport" and int(g.state.money) == 3000 - _pr("aus_sport"))
	await _voll(s); ok("Esc geht eine Stufe zurueck", s.zurueck() and s.offen == "" and s.gruppe == "auspuff"); await _voll(s); ok("... und noch eine", s.zurueck() and s.gruppe == ""); await _voll(s); ok("... und dann raus", not s.zurueck())
	# --- jedes Teil der S51 ueber die Oberflaeche
	g.state.money = 900000; var max_k := 0
	for q: Dictionary in U.gruppen("s51"):
		for sl: String in q.slots:
			if sl in ["design", "ritzel"]: continue
			var l: Array = U.karten(sl, "s51", g.state.bikes.s51).filter(func(i: String) -> bool: return int(U.teil(i).price) > 0 and U.drin(g.state.bikes.s51, sl) != i); if l.is_empty(): continue
			var id: String = l[-1]; _lager_voll([id]); var noetig: Array = U.braucht(g.state.bikes.s51, id, s._habe)
			if not noetig.is_empty():
				await _hin(s, sl, id); ok("%s: sagt mit Preis, was dazu gehoert, und holt alles zusammen" % id, _satz_da(s, "Dazu brauchst du noch") and _knopf_wort(s) in ["Alles kaufen", "Alles bestellen", "Trotzdem alles kaufen"] and s._t_preis.text != "", _knopf_wort(s)); var z: Array = s._t_zeilen.get_children().filter(func(c: Node) -> bool: return c.has_meta("zeig")); ok("%s: ein Knopf zeigt es" % id, z.size() == 1)
				if z.size() == 1: z[0].pressed.emit(); await _voll(s); ok("%s: %s ist jetzt gewaehlt" % [id, noetig[0]], s.teil == noetig[0] and s.offen == U.teil(noetig[0]).slot and U.drin(g.state.bikes.s51, sl) != id, s.teil)
				ok("... und nichts heimlich gekauft", noetig.all(func(i: String) -> bool: return not s._habe(i))); for i in 4: U.montiere(s.eco, "s51", U.braucht(g.state.bikes.s51, id, s._habe))
				s._alles_neu(); await _voll(s)
			await _hin(s, sl, id); await _knopf_an(s); await _knopf_an(s); max_k = maxi(max_k, s.klicks); ok("UI: %s an" % id, U.drin(g.state.bikes.s51, sl) == id, "%s statt %s, Knopf %s" % [U.drin(g.state.bikes.s51, sl), id, _knopf_wort(s)])
			if U.abnehmbar(g.state.bikes.s51, sl): ok("Knopf Abnehmen: " + id, _knopf_wort(s) == "Abnehmen", _knopf_wort(s)); await _knopf_an(s); ok("UI: %s ab" % id, U.drin(g.state.bikes.s51, sl).ends_with("_ohne"), U.drin(g.state.bikes.s51, sl))
	ok("Jedes Teil mit hoechstens 5 Klicks", max_k <= 5, str(max_k)); print("  Klicks vom Oeffnen bis gekauft und eingebaut: hoechstens ", max_k)
	await _motor_einzeln(s)
	# --- zu wenig Geld, nicht auf Lager, lohnt sich nicht
	_frisch("s51"); s._alles_neu(); g.state.money = 3; _lager_voll(["zyl_70"]); await _hin(s, "zylinder", "zyl_70"); ok("Ohne Geld geht der Knopf nicht", s._tun_.disabled and _satz_da(s, "Dir fehlen"), _knopf_wort(s)); s._tu_es(); ok("Ohne Geld kein Kauf", int(g.state.money) == 3 and not s.eco.besitzt("zyl_70"))
	g.state.money = 5000; g.state.lager = {tag = load("res://scripts/law/zulassung.gd").tag(), weg = {zyl_70 = 99}}; await _hin(s, "zylinder", "zyl_70"); ok("Heute nicht im Laden: nur auf Bestellung, mit Versand; Kolben und Kopf gibt es dazu im Laden", _satz_da(s, "70er Zylinder ist heute nicht im Laden") and _satz_da(s, "Versand") and _knopf_wort(s) == "Alles kaufen", _knopf_wort(s)); ok("... auch nicht ueber die Regel", not U.kaufe(s.eco, "s51", "zyl_70").ok and int(g.state.money) == 5000)
	_lager_voll(["zyl_70", "aus_reso"]); await _hin(s, "auspuff", "aus_reso"); var tw := Time.get_ticks_msec(); while not s.ruhig() and Time.get_ticks_msec() - tw < 9000: await process_frame
	var x: Dictionary = s._fertig.get(s._schl("aus_reso"), {}); ok("Werte sind gerechnet, nicht geschaetzt", x.has("b") and is_equal_approx(float(x.b.vmax), float(load("res://scripts/bike/dyno.gd").stats(U.mit(g.state.bikes.s51, U.kette(g.state.bikes.s51, ["aus_reso"], s._habe))).vmax)))
	if x.has("nicht") and not (x.nicht as Dictionary).is_empty(): ok("Lohnt sich nicht: steht vor dem Kauf da", _satz_da(s, str(x.nicht.satz)))
	# --- Vorschlag oben
	_oben(s, 0); await _voll(s); tw = Time.get_ticks_msec(); while s._rtask >= 0 and Time.get_ticks_msec() - tw < 20000: await process_frame
	ok("Als Naechstes sinnvoll: ein Teil mit Grund", not s._rat.is_empty() and str(s._rat.satz).length() > 15 and s._finde("rat").titel == s._rat.titel and (s._finde("rat").rechts == Stil_.geld(s._rat.preis) or int(s._rat.preis) == 0), str(s._rat)); if not s._rat.is_empty(): var rt: String = s._rat.teil; ok("... passt, ist da und braucht nichts anderes", rt in U.passende(U.teil(rt).slot, "s51") and (U.lager(rt) > 0 or s._rat.art == "bestellen") and U.braucht(g.state.bikes.s51, rt, s._habe).is_empty(), rt); await _druecke(s, "rat"); ok("... ein Klick zeigt es", s.teil == rt, s.teil); if s._rat.teile.size() > 1: ok("... und sagt, dass es nur zusammen etwas bringt", _satz_da(s, "Gehört zusammen mit") or _satz_da(s, "gleich mit umgestellt"))
	await _rat_paar(s); await _rat_wort(s)
	# --- Filter
	s.gruppe = "motor"; s.offen = "zylinder"; s.teil = ""; g.state.money = 200; s._reiter.setze(1); await _voll(s); var fw: Array = s._filter.get_children(); fw[0].pressed.emit(); await _voll(s); ok("Filter Bezahlbar", s._ware("zylinder").all(func(i: String) -> bool: return s._preis_von(i) <= 200) and s._finde("t:zyl_70r") == null); fw[0].pressed.emit(); fw[2].pressed.emit(); await _voll(s); ok("Filter Erlaubt", s._ware("zylinder").all(func(i: String) -> bool: return U.recht(i, "s51").stufe != "nie")); fw[2].pressed.emit(); fw[1].pressed.emit(); await _voll(s); ok("Filter Passt sofort", s._ware("zylinder").all(func(i: String) -> bool: return U.lager(i) > 0 and U.braucht(g.state.bikes.s51, i, s._habe).is_empty())); fw[1].pressed.emit(); await _voll(s)
	# --- Kleinteile
	g.state.money = 60000; _frisch("s51"); s._alles_neu(); s._reiter.setze(0); s._gruppe_an("aussehen"); await _voll(s); s._platz_an("klein"); await _voll(s); await _seite(s, "Kleinteile", true); await _druecke(s, "k:ab"); ok("Alles ab", U.KLEIN.all(func(q: String) -> bool: return U.drin(g.state.bikes.s51, q).ends_with("_ohne"))); s._klein(U.KLEIN, true); await _voll(s); ok("Alles dran", U.KLEIN.all(func(q: String) -> bool: return not U.drin(g.state.bikes.s51, q).ends_with("_ohne")))
	s._klein(["blinker"], false); await _voll(s); ok("Nur Blinker ab", U.drin(g.state.bikes.s51, "blinker") == "bli_ohne" and U.drin(g.state.bikes.s51, "spiegel") != "spi_ohne")
	# --- Feineinstellung
	s._gruppe_an("profi"); await _voll(s); var re: Array = s._rv.get_children().filter(func(c: Node) -> bool: return c.has_meta("profi")); ok("Drei Regler", re.size() == 3, str(re.size()))
	for r: Control in re: ok("Regler hat 3 bis 5 Stufen", int(r.bis - r.von) + 1 in [3, 4, 5], "%s %s" % [r.titel, r.bis - r.von + 1]); r.wert = r.bis; r.geaendert.emit(r.wert)
	ok("Regler wirken", float(g.state.bikes.s51.setup.duese) == 2.0 and str(g.state.bikes.s51.parts.ritzel) == "rit_18", str(g.state.bikes.s51.setup)); var ge := int(g.state.money); s._automatik(); ok("Automatik", (g.state.bikes.s51.setup as Dictionary).is_empty() and int(g.state.money) == ge)
	# --- Lack, Schild, Nummer, Looks
	g.state.money = 3000; s._gruppe_an("lack"); await _voll(s); s._platz_an("farbe"); await _voll(s); s._bereich_an("lack"); s._probier("colors", "lack", "#1f4f9c"); ok("Farbe erst nach Zahlung", str(g.state.bikes.s51.colors.lack) != "#1f4f9c" and _knopf_wort(s) == "Lackieren"); s._lackieren(); ok("Lackiert", str(g.state.bikes.s51.colors.lack) == "#1f4f9c" and int(g.state.money) == 2960, str(g.state.money)); await _voll(s); s._zufall(); ok("Zufall aendert", not s._vor.is_empty()); await _seite(s, "Lack mit Kasse", true); s.raum.einbau_ende(); ok("Esc verwirft die Probe", s.zurueck() and s._vor.is_empty() and str(g.state.bikes.s51.colors.lack) == "#1f4f9c"); await _voll(s)
	s._look_merken(); s._schild_an("123 QXB", "versicherung", "gruen"); ok("Kennzeichen", str(g.state.bikes.s51.kennzeichen.text) == "123 QXB"); s._platz_an("nummer"); await _voll(s); s._nummer(46); s._lackieren(); ok("Startnummer", str(g.state.bikes.s51.startnummer) == "46"); s._look_an(0); ok("Look geladen", str(g.state.bikes.s51.startnummer) == "" and str(g.state.bikes.s51.colors.lack) == "#1f4f9c"); await _voll(s); await _seite(s, "Looks mit Eintrag", true)
	# --- Pflege und kaputte Teile. Seit 0.2.2 (Vorgabe des Auftraggebers: "kaputt = neu kaufen oder bestellen") gibt es keinen Knopf "Reparieren" mehr: bestellen, Paket auspacken, anbauen.
	# Deshalb pruefen wir hier den neuen Weg: Ein muedes Teil kostet beim Bestellen, das Anbauen kostet nichts mehr. Jede Einzelheit dazu steht in dev/test_bestellen.gd
	var best: Node = (load("res://scripts/career/bestellung.gd") as GDScript).hol(); g.state.erase("bestellung"); g.state.money = 3000
	g.state.bikes.s51.zustand = {kette = .2, reifen = .4}; s._pannen = null; s._reiter.setze(2); await _voll(s); var alt := int(g.state.money); await _seite(s, "Pflege mit Verschleiss", true); await _druecke(s, "z:kette"); ok("Muedes Teil: Knopf heisst Bestellen", _knopf_wort(s) == "Bestellen", _knopf_wort(s)); await _knopf_an(s); ok("Kette bestellt, kostet Geld", best.unterwegs().size() == 1 and int(g.state.money) < alt, str(g.state.money))
	alt = int(g.state.money); for i in 400: best.weiter(1.0)
	await b.warte(.3); await _voll(s); await _druecke(s, "z:kette"); ok("Paket da: Knopf heisst Auspacken", _knopf_wort(s) == "Auspacken", _knopf_wort(s)); await _knopf_an(s); await _handgriff_zu_ende(s); await _druecke(s, "z:kette"); ok("Ausgepackt: Knopf heisst Anbauen", _knopf_wort(s) == "Anbauen", _knopf_wort(s)); await _knopf_an(s); await _handgriff_zu_ende(s)
	ok("Neue Kette ist dran, Anbauen kostet nichts", float(g.state.bikes.s51.zustand.get("kette", 1.0)) > .9 and int(g.state.money) == alt, str(g.state.bikes.s51.zustand)); g.state.bikes.s51.zustand = {kette = .1}; g.state.money = 0; s._alles_neu(); await _voll(s); await _druecke(s, "z:kette"); s._tu_es(); await _voll(s); ok("Ohne Geld: gebraucht bestellt und angeschrieben, am Moped aendert sich noch nichts", float(g.state.bikes.s51.zustand.kette) == .1 and best.unterwegs().size() == 1 and int(g.state.get("anschreiben", 0)) > 0)
	best.abbestellen(best.unterwegs()[0].nr); g.state.anschreiben = 0; g.state.bikes.s51.zustand = {}; g.state.money = 3000
	s._alles_neu(); await _voll(s); var pz: Array = s._ll.get_children().filter(func(c: Node) -> bool: return str(c.get("schluessel")).begins_with("p:")); ok("Pflegepunkte da", pz.size() >= 4, str(pz.size())); var pf: Array = s._pan().pflege("s51").filter(func(x_: Dictionary) -> bool: return x_.da); if not pf.is_empty(): await _druecke(s, "p:" + str(pf[0].id)); await _knopf_an(s); ok("Pflege dauert einen Moment", s._pflegt >= 0.0 or s._szene_da()); await _handgriff_zu_ende(s); ok("Pflege fertig", s._pflegt < 0.0 and int(s._pan().pflege("s51").filter(func(x_: Dictionary) -> bool: return x_.id == pf[0].id)[0].stand) == 0)
	s._ersatz_laden("kette"); await _voll(s); await _seite(s, "Ersatzteile", true); alt = int(g.state.money); await _druecke(s, "e:kette"); if _knopf_wort(s) == "Kaufen": await _knopf_an(s); ok("Ersatzteil gekauft, liegt im Regal", int(g.state.money) < alt and int(s._pan().ersatzteile("kette", "s51")) >= 1, str(g.state.money))
	else: ok("Heute nicht im Laden: Knopf heisst Bestellen", _knopf_wort(s) == "Bestellen", _knopf_wort(s))
	# --- grosse Schrift
	var Ein: GDScript = load("res://scripts/ui/einstellungen.gd")
	for gr: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]: root.size = gr; g.settings.ui_skala = 1.3; Ein.skala(self); await b.bilder(4); b.ui.schliesse_alle(); await b.warte(.4); s = b.ui.oeffne("garage", {}); await _voll(s); await _t_garage(s, "Grosse Schrift %d" % gr.x, true)
	g.settings.ui_skala = 1.0; root.size = GROESSEN[2]; Ein.skala(self); await b.bilder(4); b.ui.schliesse_alle(); await b.warte(.4); s = b.ui.oeffne("garage", {}); await _voll(s)
	# --- Pruefstand
	g.state.money = 3000; s._reiter.setze(3); await _voll(s); s._lauf_an(); await b.warte(8.0); ok("Prueflauf fertig", s._lauf < 0.0 and g.state.bikes.s51.has("pruefung"))
	await _bedienung_garage(); s = b.ui.oeffne("garage", {}); await _voll(s); await _kunden_garage(s); if not "--ohne-teile" in OS.get_cmdline_user_args(): _teile_garage(alle)
	await _alte_staende(s); b.ui.schliesse_alle(); await b.bilder(3); _frisch("s51"); g.state.current = "s51"; g.state.money = 3000; b.ui.oeffne("garage", {}); await b.bilder(3)
func _pr(id: String) -> int: return int(U.teil(id).price)
## Auspacken, Anbauen, Pflegen: Bewegung (ui/schraub_szene.gd) ueberspringen oder den einfachen Balken ablaufen lassen
func _handgriff_zu_ende(s: Control) -> void:
	for i in 6000:
		if not s._szene_da() and s._pflegt < 0.0: break
		if s._szene_da(): s._szene.ueberspringen(); s._sperre = 0          # die Sperre gegen den Druck zu viel prueft test_einbaufilm.gd
		await process_frame
	await _voll(s)
func _frisch(bike: String) -> void: b.g.state.bikes[bike] = b.g.stock_config(bike); b.g.state.owned[bike] = {}
## Mit echten Tasten, echtem Pad und echter Maus: vom Oeffnen bis zum angebauten Teil
func _maus(p: Vector2, an: bool) -> void: var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = an; e.button_mask = MOUSE_BUTTON_MASK_LEFT if an else 0; e.position = p; e.global_position = p; root.push_input(e, true)
func _zeig(p: Vector2, d := Vector2.ZERO, zieht := false) -> void: var e := InputEventMouseMotion.new(); e.position = p; e.global_position = p; e.relative = d; e.button_mask = MOUSE_BUTTON_MASK_LEFT if zieht else 0; root.push_input(e, true)
func _klick(c: Control) -> void: var p := c.get_global_rect().get_center(); _zeig(p); await b.bilder(2); _maus(p, true); await b.bilder(1); _maus(p, false); await b.bilder(1)
func _bedienung_garage() -> void:
	var g: Node = b.g; var g0 := int(g.state.money)
	for art: String in ["Tasten", "Pad"]:
		g.state.money = 5000; b.ui.schliesse_alle(); await b.warte(.4); _frisch("s51"); _lager_voll([U.karten("auspuff", "s51").filter(func(i: String) -> bool: return int(U.teil(i).price) > 0)[0]]); var s: Control = b.ui.oeffne("garage", {seite = "Laden"}); await _voll(s); var n := 0; var ja: Callable = taste.bind(KEY_ENTER) if art == "Tasten" else knopf.bind(JOY_BUTTON_A); var ab: Callable = taste.bind(KEY_DOWN) if art == "Tasten" else knopf.bind(JOY_BUTTON_DPAD_DOWN)
		while n < 12 and str(root.gui_get_focus_owner().get("schluessel")) != "g:auspuff": n += 1; await ab.call()
		ok(art + ": Gruppe Auspuff erreichbar", str(root.gui_get_focus_owner().get("schluessel")) == "g:auspuff", str(root.gui_get_focus_owner())); await ja.call(); await _voll(s); if s.offen == "": await ja.call(); await _voll(s)
		var f := root.gui_get_focus_owner(); ok(art + ": Fokus steht auf dem ersten Teil und es ist gewaehlt", f != null and s._ll.is_ancestor_of(f) and str(f.get("schluessel")) == "t:" + s.teil, "%s %s" % [f, s.teil]); var id: String = s.teil; g.state.money = 5000; await ja.call(); await _voll(s); ok(art + ": Enter kauft", s.eco.besitzt(id) and int(g.state.money) == 5000 - _pr(id), "%s %s" % [id, g.state.money]); await ja.call(); await _voll(s); ok(art + ": noch mal Enter baut ein", str(g.state.bikes.s51.parts[U.teil(id).slot]) == id, id)
		f = root.gui_get_focus_owner(); ok(art + ": Fokus bleibt an der Zeile", f != null and str(f.get("schluessel")) == "t:" + id, str(f))
	b.ui.schliesse_alle(); await b.warte(.4); _frisch("s51"); g.state.money = 5000; _lager_voll(["ver_19"]); var s: Control = b.ui.oeffne("garage", {seite = "Laden"}); await _voll(s); await b.warte(.5); await _klick(s._finde("g:motor")); await _voll(s); await b.warte(.3); ok("Maus: Gruppe", s.gruppe == "motor", s.gruppe); await _klick(s._finde("s:vergaser")); await _voll(s); ok("Maus: Platz", s.offen == "vergaser", s.offen); var z: Control = s._finde("t:ver_19"); if z: await _klick(z); await _voll(s)
	ok("Maus: Klick waehlt nur, kauft nicht", s.teil == "ver_19" and int(g.state.money) == 5000, "%s %s" % [s.teil, g.state.money]); await _klick(s._tun_); await _voll(s); ok("Maus: Kaufen", s.eco.besitzt("ver_19")); await _klick(s._tun_); await _voll(s); ok("Maus: Einbauen", str(g.state.bikes.s51.parts.vergaser) == "ver_19" and s.klicks <= 5, "%s nach %d" % [g.state.bikes.s51.parts.vergaser, s.klicks]); await b.warte(1.0)
	await _enter_nach_maus()
	b.ui.schliesse_alle(); await b.warte(.4); s = b.ui.oeffne("garage", {seite = "Laden"}); await _voll(s); await b.warte(.5)
	var mi: Vector2 = s._mitte(); var m := Vector2((mi.x + mi.y) * .5, s.size.y * .55) * (root.get_visible_rect().size / s.size); var w: float = s.raum.schau._zg; _zeig(m); _maus(m, true); for i in 8: _zeig(m + Vector2(12 * i, 0), Vector2(12, 0), true); await b.bilder(1)
	_maus(m + Vector2(96, 0), false); ok("Maus dreht das Moped", absf(s.raum.schau._zg - w) > .2, str(s.raum.schau._zg - w)); g.state.money = g0; _frisch("s51")
## 0.2.3 Motorteile einzeln: alles zusammen kaufen, halb einbauen, "Das fehlt noch" auf der Startseite, zurueck auf Original, ohne Geld nie eine Sackgasse
func _knopf_mit(s: Control, t: String) -> Button:
	for c: Node in s._t_zeilen.get_children(): if c is Button and str(c.get("titel")) == t: return c
	return null
func _motor_einzeln(s: Control) -> void:
	var g: Node = b.g; var satz: Array = ["zyl_70", "kol_stock_45", "kpf_stock_45"]; var c := func() -> Dictionary: return g.state.bikes.s51
	_frisch("s51"); s._alles_neu(); g.state.money = 1000; _lager_voll(satz); await _hin(s, "zylinder", "zyl_70"); ok("70er: Kolben und Kopf stehen mit Preis da", _satz_da(s, "Kolben 45") and _satz_da(s, "39") and _satz_da(s, "Zylinderkopf 45"), str(s._t_zeilen.get_children().size())); s._tun_.pressed.emit(); await _voll(s)
	ok("Ein Klick kauft alles drei", satz.all(func(i: String) -> bool: return s.eco.besitzt(i)) and int(g.state.money) == 1000 - satz.reduce(func(x: int, i: String) -> int: return x + _pr(i), 0), str(g.state.money)); ok("... danach heisst der Knopf Einbauen", _knopf_wort(s) == "Einbauen", _knopf_wort(s)); s._tun_.pressed.emit(); await _voll(s); ok("... und baut alles zusammen ein", satz.all(func(i: String) -> bool: return i in c.call().parts.values()) and not c.call().has("baustelle"), str(c.call().parts))
	s._gruppe_an("motor"); await _voll(s); if s.seite != "Werkstatt": s._reiter.setze(0); await _voll(s); s._gruppe_an("motor"); await _voll(s)
	ok("Zeile Zurueck auf Original", s._finde("original") != null); if s._finde("original"): s._finde("original").grab_focus(); await _voll(s); ok("... Knopf geht", _knopf_wort(s) == "Zurückbauen", _knopf_wort(s)); s._tun_.pressed.emit(); await _voll(s); ok("... alter Motor drin, Teile im Regal", U.motor_original(c.call()) and satz.all(func(i: String) -> bool: return s.eco.besitzt(i)))
	_frisch("s51"); g.state.owned.s51.zyl_70 = true; g.state.money = 60; _lager_voll(satz); s._alles_neu(); await _hin(s, "zylinder", "zyl_70", 0); ok("Zylinder im Regal, Geld reicht nicht fuer beides", s._tun_.disabled and _satz_da(s, "Dir fehlen"), _knopf_wort(s)); var k := _knopf_mit(s, "Schon mal einbauen"); ok("Schon mal einbauen", k != null); if k == null: return
	k.pressed.emit(); await _voll(s); ok("... unfertig", c.call().get("baustelle", false) and c.call().parts.zylinder == "zyl_70"); _oben(s, 0); await _voll(s); ok("Startseite sagt, was fehlt", s._finde("bau") != null and s._finde("rat") == null and _satz_da(s, "Kolben 45") and _satz_da(s, "Zylinderkopf 45")); await _seite(s, "Unfertig", false)
	s._reiter.setze(s._seiten.find("Prüfstand"), false); s._seite("Prüfstand"); await _voll(s); ok("Pruefstand unfertig: kein Lauf, sondern was fehlt", s._finde("lauf") == null and s._finde("rat") == null and s._finde("bau") != null and _satz_da(s, "Kolben 45") and _satz_da(s, "Zylinderkopf 45"), str(s._titel.text)); await _seite(s, "Unfertig Pruefstand", false); s._reiter.setze(0, false); s._seite("Werkstatt"); await _voll(s)
	g.state.money = 0; _oben(s, 0); await _voll(s); k = _knopf_mit(s, "Zurück auf Original"); ok("Ohne Geld geht Zurueck auf Original", k != null and not k.disabled); if k: k.pressed.emit(); await _voll(s); ok("... faehrt wieder", U.motor_original(c.call()) and not c.call().has("baustelle") and s._finde("bau") == null and s.eco.besitzt("zyl_70"))
	_frisch("s51"); g.state.money = 500; g.state.lager = {tag = load("res://scripts/law/zulassung.gd").tag(), weg = {zyl_70 = 99}}; s._alles_neu(); await _hin(s, "zylinder", "zyl_70"); s._tun_.pressed.emit(); await _voll(s); var best: Node = s.Best.hol(); ok("Zylinder nicht im Laden: bestellt, Kolben und Kopf gleich gekauft", best.unterwegs().size() == 1 and _satz_da(s, "unterwegs") and s.eco.besitzt("kol_stock_45") and s.eco.besitzt("kpf_stock_45") and not s.eco.besitzt("zyl_70"), str(best.unterwegs().size()))
	for q in 700: best.weiter(1.0)
	for e: Dictionary in best.da(): best.ausgepackt(e.nr)
	s._alles_neu(); await _hin(s, "zylinder", "zyl_70", 0); ok("... ausgepackt: Einbauen", _knopf_wort(s) == "Einbauen", _knopf_wort(s)); s._tun_.pressed.emit(); await _voll(s); ok("... fertig, der 70er laeuft", not c.call().has("baustelle") and satz.all(func(i: String) -> bool: return i in c.call().parts.values()) and s._finde("bau") == null)
	_frisch("s51"); g.state.owned.s51.zyl_70 = true; g.state.money = 500; _lager_voll(satz); U.baue_ein(s.eco, "s51", ["zyl_70"]); s._alles_neu(); s._reiter.setze(s._seiten.find("Prüfstand"), false); s._seite("Prüfstand"); await _voll(s); ok("Pruefstand: kaufen geht gleich dort", _knopf_wort(s) == "Alles kaufen", _knopf_wort(s)); s._tun_.pressed.emit(); await _voll(s); ok("... einbauen auch", s.seite == "Prüfstand" and _knopf_wort(s) == "Einbauen", _knopf_wort(s)); s._tun_.pressed.emit(); await _voll(s); ok("... danach laeuft er", s._finde("lauf") != null and s._finde("bau") == null and not c.call().has("baustelle"), str(s._titel.text)); s._reiter.setze(0, false); s._seite("Werkstatt"); await _voll(s)
## 27.12.: Mit der Maus waehlen und dann Enter druecken, wie es unten rechts steht. Dazwischen huscht die Maus ueber andere Knoepfe, und waehrend Enter gedrueckt ist, wackelt sie
func _enter_nach_maus() -> void:
	var g: Node = b.g
	for fall: String in ["ruhige Hand", "Maus huscht ueber die Reiter", "Maus wackelt beim Druecken", "Klick ins Leere"]:
		b.ui.schliesse_alle(); await b.warte(.4); _frisch("s51"); g.state.money = 5000; _lager_voll(["ver_19"]); var s: Control = b.ui.oeffne("garage", {seite = "Laden", slot = "vergaser"}); await _voll(s); await b.warte(.5)
		await _klick(s._finde("t:ver_19")); await _voll(s); await b.bilder(3); var vor := int(g.state.money)
		for schritt: String in ["kauft", "baut ein"]:
			if fall.begins_with("Maus huscht"): _zeig(s._reiter.get_global_rect().position + Vector2(40, 14)); await b.bilder(3); _zeig(Vector2(s.size.x * .5, s.size.y * .5)); await b.bilder(2)
			elif fall.begins_with("Klick"): root.gui_release_focus(); await b.bilder(2)
			var e := InputEventKey.new(); e.keycode = KEY_ENTER; e.physical_keycode = KEY_ENTER; e.pressed = true; root.push_input(e); await b.bilder(2)
			if fall.begins_with("Maus wackelt"): _zeig(s._finde("t:" + s.teil).get_global_rect().get_center() if s._finde("t:" + s.teil) else Vector2(300, 400), Vector2(2, 1)); await b.bilder(1)
			var l := e.duplicate(); l.pressed = false; root.push_input(l); await b.bilder(2); await _voll(s); await b.warte(.4)
			ok("Enter %s (%s)" % [schritt, fall], (s.eco.besitzt("ver_19") and int(g.state.money) < vor) if schritt == "kauft" else str(g.state.bikes.s51.parts.vergaser) == "ver_19", "%s, %s, %d Euro" % [s.teil, g.state.bikes.s51.parts.vergaser, g.state.money])
## Kundenmopeds: Teile an und ab, Lohn, Rueckgabe
func _kunden_garage(s: Control) -> void:
	s._reiter.setze(4); await _voll(s); var l: Array = b.j.kunden.orders(); ok("Kunden da", not l.is_empty()); b.g.state.money = 90000
	for o: Dictionary in l.slice(0, 3):
		s._kunde_auf(o.id); await _voll(s); await _seite(s, "Kunde " + str(o.typ), true); ok("Kunde offen: " + str(o.typ), s.kunde == o.id, str(b.j.kunden.meldung)); if s.kunde == "": continue
		for i in s._seiten.size(): s._reiter.setze(i); await _voll(s); await _seite(s, "Kunde Seite %d" % i, true)
		var eigen: Dictionary = (b.g.state.bikes as Dictionary).duplicate(true); s._reiter.setze(1); var bi: String = s._bike()
		if o.typ != "reparatur":
			for id: String in ["aus_sport", "aus_sport", "zyl_70"]:
				if not id in U.karten(U.teil(id).slot, bi): continue
				s._kunde_anbauen([id], id); await _voll(s); ok("Kunde: %s dran" % id, s._drin(U.teil(id).slot) == id, str(b.j.kunden.meldung))
			s._kunde_anbauen([s._anfang_von("auspuff")], ""); await _voll(s); ok("Kunde: zurueck auf vorher", s._drin("auspuff") == s._anfang_von("auspuff"))
		else: for v: Dictionary in b.j.kunden.verdacht(o.id): s._verdacht_info(v, ""); s._tauschen(v); await _voll(s); if b.j.kunden.check(o.id).ok: break
		ok("Eigene Mopeds unberuehrt", (b.g.state.bikes as Dictionary).hash() == eigen.hash()); if b.j.kunden.check(o.id).ok: var geld := int(b.g.state.money); s._reiter.setze(0); s._abgeben(); await _voll(s); ok("Lohn bekommen", int(b.g.state.money) > geld)
		if s.kunde != "": s._kunde_zu(); await _voll(s)
	ok("Kunde verlassen", s.kunde == "")
## Jedes Moped: jedes Teil an und wieder ab, vier ganze Umbauten, zu wenig Geld. Ohne Oberflaeche, darum fuer alle
func _teile_garage(alle: Array) -> void:
	var eco: Node = b.eco; var D: GDScript = load("res://scripts/bike/dyno.gd"); var g: Node = b.g; var zahl := 0
	for bike: String in alle:
		_frisch(bike); var st: Dictionary = D.stats(g.state.bikes[bike]); var hab: Callable = U.hat(eco, bike); var gr: Array = U.gruppen(bike); var in_gruppe := {}; for q: Dictionary in gr: for sl: String in q.slots: in_gruppe[sl] = true
		for sl: Dictionary in g.catalog.slots:
			var l: Array = U.passende(sl.id, bike); if l.size() > 1: ok("%s: %s hat eine Gruppe" % [bike, sl.id], in_gruppe.has(sl.id))
			for id: String in U.karten(sl.id, bike):
				if id == U.drin(g.state.bikes[bike], sl.id): continue
				g.state.money = 60000; var satz: String = U.satz(id); ok("%s: ein Satz" % id, satz.length() in range(4, 90) and not satz.contains("TODO"), satz); var r: Dictionary = U.montiere(eco, bike, [id]); zahl += 1; var c: Dictionary = g.state.bikes[bike]
				ok("%s an %s" % [id, bike], r.ok and U.drin(c, sl.id) == id, str(r)); ok("%s an %s: nichts fehlt" % [id, bike], (c.parts as Dictionary).values().all(func(i: String) -> bool: return U._fehlt(c, i).is_empty())); ok("%s: Preis stimmt" % id, int(g.state.money) == 60000 - int(r.preis), str(g.state.money))
				g.state.money = 0; var ab: String = U.ohne(sl.id, bike) if U.ohne(sl.id, bike) != "" else U.serienteil(sl.id, bike); if ab == "": continue
				if id != ab: r = U.montiere(eco, bike, [ab]); ok("%s ab von %s" % [id, bike], r.ok and U.drin(c, sl.id) == ab, str(r)); r = U.montiere(eco, bike, [id]); ok("%s wieder an, kostenlos" % id, r.ok and int(r.preis) == 0 or sl.id == "ritzel", str(r)); U.montiere(eco, bike, [U.serienteil(sl.id, bike)])
		_frisch(bike); g.state.money = 0; for sl: Dictionary in g.catalog.slots: for id: String in U.karten(sl.id, bike): if not hab.call(id) and int(U.teil(id).price) > 0 and sl.id != "ritzel": var vor: int = g.state.bikes[bike].parts.hash(); var r: Dictionary = U.montiere(eco, bike, [id]); ok("%s ohne Geld" % id, not r.ok and int(r.fehlt) > 0 and g.state.bikes[bike].parts.hash() == vor and not hab.call(id), str(r))
		var ps := {}; var he := {}; var vm := {}
		for art: String in UB.ARTEN:
			var teile: Array = UB.paket(bike, art); _frisch(bike); g.state.money = 200000; var preis: int = U.kosten(U.kette(g.state.bikes[bike], teile, hab), hab); if art == "serie": U.montiere(eco, bike, UB.paket(bike, "vollgas")); preis = 0; g.state.money = 200000
			var r: Dictionary = U.montiere(eco, bike, teile); var c: Dictionary = g.state.bikes[bike]; ok("%s Umbau %s" % [bike, art], r.ok and U.kette(c, teile, hab).is_empty() and int(g.state.money) == 200000 - preis, str(r)); ok("%s Umbau %s: passt zusammen" % [bike, art], D.hinweise(c).all(func(h: Dictionary) -> bool: return h.art != "bad"), str(D.hinweise(c))); var x: Dictionary = D.stats(c); ps[art] = x.ps; vm[art] = x.vmax; he[art] = D.hebt(c)
		var yr := bike == "r125"          # Yamaha: der groesste Zylinder hat 195 ccm, 141 kg. Wie in echt kommt sie auch getunt nur mit der Kupplung hoch. Wheelie und Vollgas haben denselben Zylinder und unterscheiden sich in der Uebersetzung
		ok(bike + ": Umbauten steigern sich", ps.serie == st.ps and (ps.schneller > ps.serie * 1.2 or g.elektrisch(bike)) and (ps.vollgas > ps.schneller + 2.0 if yr else ps.vollgas > ps.wheelie or g.elektrisch(bike) and vm.vollgas > vm.wheelie + 10) and vm.vollgas > vm.schneller + (5 if yr else 10), "%s %s" % [ps, vm])
		if load("res://scripts/bike/fahrzeug.gd").auto(bike): ok(bike + ": vier Raeder, vorn hebt nichts", he.wheelie == 0.0, str(he))
		else: ok(bike + ": Wheelie-Maschine hebt ab", he.wheelie > he.schneller * 1.2 and he.wheelie > he.vollgas and he.wheelie >= .7 if yr else (he.wheelie > he.schneller * 1.5 or g.elektrisch(bike) and he.wheelie > maxf(he.schneller, he.vollgas)) and he.wheelie >= .85, str(he))
		_frisch(bike)          # E Ride: ein Motor, die Umbauten unterscheiden sich in Uebersetzung und Freigabe
	print("  Teile an/ab geprueft: ", zahl, " an ", alle.size(), " Mopeds"); for bike: String in alle: if bike != "s51": g.state.bikes.erase(bike); g.state.owned.erase(bike)
## Spielstaende aus 0.1: verstellte Regler, abgenutzte Teile, Defekte, unbekannte und fehlende Eintraege
func _alte_staende(s: Control) -> void:
	var g: Node = b.g; g.state.money = 700; var c: Dictionary = g.stock_config("s51")
	c.setup = {duese = -3.0, zuendung = 3.5, druck_v = 1.1, druck_h = 2.9, feder_v = -4.0, feder_h = 5.0}; c.zustand = {kette = .05, reifen = .3, kerze = .0}; c.parts.auspuff = "aus_reso2"; c.parts.zuendung = "zue_vape"; c.parts.ritzel = "rit_16"; c.parts.deko = "gibt_es_nicht"; c.parts.erase("tacho"); c.parts.erase("hupe"); c.design = {farbe = "#123456"}; c.startnummer = "7"; c.pannen = {gut = 45.0}; g.state.bikes.s51 = c; g.state.owned.s51 = {aus_reso2 = true, zue_vape = true, rit_16 = true, alt_teil = true}; g.state.looks = {s51 = [null, {name = "Alt", colors = {lack = "#000000"}}]}; b.ev.bike_config_changed.emit(); s._alles_neu()
	for i in s.SEITEN.size(): s._reiter.setze(i); await _voll(s); await _seite(s, "Alter Stand %s" % s.SEITEN[i], true)
	s._reiter.setze(0); for q: Dictionary in U.gruppen("s51"): s._gruppe_an(q.id); await _voll(s); for sl: String in (s._slots() if q.id != "lack" else ["schild", "nummer", "looks", "farbe"]): s._platz_an(sl); await _voll(s)
	s._gruppe_an("profi"); await _voll(s); ok("Alter Stand: Regler da", s._rv.get_children().filter(func(x: Node) -> bool: return x.has_meta("profi")).size() == 3); ok("Alter Stand: eigenes Ritzel waehlbar", U.uebersetzungen("s51", g.state.bikes.s51).any(func(x: Array) -> bool: return x[0] == "rit_16"))
	_lager_voll(["ver_19"]); g.state.money = 700; ok("Nicht gekauft: laesst sich nicht einbauen", not s._habe("ver_19")); s._anbauen(["ver_19"], "ver_19"); ok("... und bleibt draussen", str(g.state.bikes.s51.parts.get("vergaser", "")) != "ver_19"); U.kaufe(s.eco, "s51", "ver_19"); s._alles_neu(); s._anbauen(["ver_19"], "ver_19"); await _voll(s); ok("Alter Stand: Teil anbauen geht", str(g.state.bikes.s51.parts.vergaser) == "ver_19"); ok("Teile stimmen sich selbst ab", not (g.state.bikes.s51.setup as Dictionary).has("duese")); U.montiere(s.eco, "s51", UB.paket("s51", "serie")); s._alles_neu(); await _voll(s); ok("Alter Stand: Serie geht", str(g.state.bikes.s51.parts.auspuff) == "aus_stock")
	for se: String in ["Umbauen", "Einstellen", "Lack", "Look", "Zustand", "Prüfstand", "Serie", "Kunden"]: b.ui.schliesse_alle(); await b.bilder(2); var x: Control = b.ui.oeffne("garage", {seite = se}); await _voll(x); ok("Alter Seitenname " + se, x.seite in x.SEITEN)
	b.ui.schliesse_alle(); await b.bilder(2); var x: Control = b.ui.oeffne("garage", {slot = "vergaser"}); await _voll(x); ok("Direkt zum Teil", x.seite == "Laden" and x.gruppe == "motor" and x.offen == "vergaser" and x._finde("t:ver_19") != null, "%s %s %s" % [x.seite, x.gruppe, x.offen])

# ------------------------------------------------------------------ Haendler
func _t_dealer(s: Control, n: String, w: bool) -> void:
	for i in s.SEITEN.size():
		s._reiter.setze(i); s._seite(s.SEITEN[i]); await _seite(s, "%s %s" % [n, s.SEITEN[i]], w)
		for c in s._ll.get_children(): if c is Button: c.grab_focus(); await _seite(s, "%s %s %s" % [n, s.SEITEN[i], c.titel], false)
func _ablauf_dealer() -> void:
	b.g.state.money = 5000; var s: Control = b.ui.oeffne("dealer", {}); await b.bilder(5); var k: Dictionary = b.g.catalog.bikes; ok("Sortiment nur mit Modell", s.sortiment().all(func(i: String) -> bool: return load("res://scripts/bike/fahrzeug.gd").datei(i) != ""))
	s._gekauft("schwalbe", int(k.schwalbe.price), 0, {lack = "#1f4f9c"}, "", {}); ok("Schwalbe gekauft", b.g.state.bikes.has("schwalbe") and int(b.g.state.money) == 5000 - int(k.schwalbe.price) and str(b.g.state.current) == "schwalbe" and str(b.g.state.bikes.schwalbe.colors.lack) == "#1f4f9c", str(b.g.state.money)); await b.bilder(3)
	var g0 := int(b.g.state.money); var w: int = int(b.j.markt.preis_moped("s51") * .92); s._gekauft("sr50", 1200, w, {}, "s51", {id = "sr50", zustand = .6, preis = 1200, farbe = "#151515"}); ok("Tausch: S51 weg, SR50 da", not b.g.state.bikes.has("s51") and b.g.state.bikes.has("sr50"), str(b.g.state.bikes.keys())); ok("Tausch: Geld stimmt", int(b.g.state.money) == g0 - maxi(0, 1200 - w) + maxi(0, w - 1200), "%d -> %d, Wert %d" % [g0, b.g.state.money, w]); ok("Zustand gemerkt", is_equal_approx(b.j.markt.fach().zustand["moped/sr50"], .6))
	s._seite("Verkaufen"); await _seite(s, "Zwei Mopeds verkaufen", true); s._seite("Anmelden"); await _seite(s, "Zwei Mopeds anmelden", true); b.g.state.bikes.s51 = b.g.stock_config("s51"); b.g.state.owned.s51 = {}; b.g.state.current = "s51"; b.ev.bike_config_changed.emit()

# ------------------------------------------------------------------ Handy
func _t_handy(s: Control, n: String, w: bool) -> void:
	await _seite(s, n + " Start", w)
	for a: Array in s.APPS:
		var tabs: Array = s.TABS.get(a[0], [""])
		for i in tabs.size():
			s._tab[a[0]] = i; s._zeige(a[0]); await _seite(s, "%s %s %s" % [n, a[1], tabs[i]], w)
			for c in s._l.get_children(): if c is Button and c.get("schluessel") != null: c.grab_focus(); await _seite(s, "%s %s %s %s" % [n, a[1], tabs[i], c.titel], false)
	s._zeige("")
func _ablauf_handy() -> void:
	b.g.state.money = 5000; var s: Control = b.ui.oeffne("handy", {app = "jobs"}); await b.bilder(5); ok("Handy: App direkt", s.app == "jobs"); var br: Array = b.j.board().filter(func(o: Dictionary) -> bool: return o.dabei)
	if not br.is_empty(): s._finde("j:" + str(br[0].id)).grab_focus(); await b.bilder(2); s.erster(s._du).pressed.emit(); await b.bilder(4); ok("Auftrag angenommen", not b.j.current.is_empty()); s._zeige("jobs"); await _seite(s, "Handy laufender Auftrag", true); ok("laufender Auftrag oben", s._finde("aktuell") != null); s._tu("abbrechen"); await b.bilder(4); ok("Auftrag abgebrochen", b.j.current.is_empty())
	var q: Array = b.j.kunden.orders(); if not q.is_empty(): s._tab.jobs = 1; s._zeige("jobs"); await b.bilder(2); s._tu("kunde_annehmen", q[0].id); await b.bilder(4); ok("Kunde angenommen", b.j.kunden.orders()[0].status == "an")
	var t: Array = b.j.markt.offers().filter(func(o: Dictionary) -> bool: return not o.vorhanden and int(o.preis) < 4000); if not t.is_empty(): s._tab.markt = 0; s._zeige("markt"); await b.bilder(2); s._finde("t:" + str(t[0].id)).grab_focus(); await b.bilder(2); s._biete(t[0].id); await b.bilder(4); var g0 := int(b.g.state.money); s._tu("kaufen", t[0].id); await b.bilder(4); ok("Teil gekauft oder Absage", int(b.g.state.money) <= g0)
	var wr: Array = b.j.markt.wracks(); b.g.state.money = 9000; if not wr.is_empty(): s._tu("kaufen", wr[0].id); await b.bilder(3); s._tab.markt = 1; s._zeige("markt"); await _seite(s, "Handy mit Wrack", true); var m: Array = b.j.markt.meine_wracks(); ok("Wrack da", not m.is_empty()); if not m.is_empty(): s._mein_wrack(m[0]); await _seite(s, "Handy Wrack bauen", true)
	b.j.spaet.entdecken(); s._zeige("crew"); await _seite(s, "Handy Crew entdeckt", true); for c in s._l.get_children(): if c is Button: c.grab_focus(); await _seite(s, "Handy Crew " + c.titel, true)
	var geld := int(b.g.state.money); s.erster(s._du).pressed.emit(); await b.bilder(4); ok("Trinkgeld gegeben", int(b.g.state.money) < geld); s._zeige("konto"); await _seite(s, "Handy Konto mit Buchungen", true); s._zeige("markt"); ok("Esc fuehrt zur Startseite", s.zurueck() and s.app == "" and not s.zurueck())

# ------------------------------------------------------------------ Rathaus
func _t_rathaus(s: Control, n: String, w: bool) -> void:
	for i in s.SEITEN.size(): s._reiter.setze(i); s._seite(s.SEITEN[i]); await _seite(s, "%s %s" % [n, s.SEITEN[i]], w)
func _ablauf_rathaus() -> void:
	var Zul: GDScript = load("res://scripts/law/zulassung.gd"); b.g.state.money = 3000; Zul.abmelden("s51"); var s: Control = b.ui.oeffne("rathaus", {}); await b.bilder(5); ok("abgemeldet = nicht legal", not Zul.status("s51").legal)
	for c in s._ru.get_children(): if c is Button and c.get("schluessel") == "a:versicherung": c.pressed.emit(); break
	await b.bilder(4); var st: Dictionary = Zul.status("s51"); ok("angemeldet", st.art == "versicherung" and int(b.g.state.money) < 3000, str(st)); await _seite(s, "Rathaus mit Wunschkennzeichen", true)
	var e: LineEdit = s._ru.find_children("*", "LineEdit", true, false)[0]; e.text = "123 abc"; e.text_changed.emit(e.text); var k: Button = null; for c in s._ru.get_children(): if c is Button and c.get("text_") == "Schild prägen" or c is Button and str(c.accessibility_name) == "Schild prägen": k = c
	ok("Praegen moeglich", k != null and not k.disabled); if k: k.pressed.emit(); await b.bilder(3); ok("Wunschschild sitzt", str(b.g.state.bikes.s51.kennzeichen.text) == "123 ABC", str(b.g.state.bikes.s51.kennzeichen))
	b.g.state.recht = b.g.state.get("recht", {}); b.g.state.recht.offen = 300; s._seite("Bußgeld"); await _seite(s, "Bußgeld offen", true); s.erster(s._platz).pressed.emit(); await b.bilder(3); ok("Bußgeld bezahlt", load("res://scripts/law/bussgeld.gd").offen() == 0)

# ------------------------------------------------------------------ Mehrspieler: erst ohne Netz, dann mit einer Attrappe, dann echt
class Freundin extends Node:                                                       ## Freundesliste ohne Netz
	signal geaendert
	signal neuer_freund(n: String)
	var unsichtbar := false; var stand := "gut"; var ruf := []; var l := [{id = "a1", name = "Max", da = true, hier = false, code = "K7QM3X", runde = "Runde von Max", leute = 3, zuletzt = 0}, {id = "a2", name = "Ann-Sophie-Marie", da = false, hier = false, code = "", runde = "", leute = 0, zuletzt = int(Time.get_unix_time_from_system()) - 90000}, {id = "a3", name = "Jo", da = false, hier = false, code = "", runde = "", leute = 0, zuletzt = int(Time.get_unix_time_from_system()) - 5}]
	func _init() -> void: add_to_group("freunde")
	func liste() -> Array: return l
	func gibt() -> bool: return l.size() > 0
	func frage_ab(_e := false) -> void: ruf.append("frage")
	func lage(nr: int) -> String: return ["", "", "freund", "fragt", "gefragt", "", "", "", ""][nr]
	func will(nr: int) -> void: ruf.append("will %d" % nr)
	func nein(nr: int) -> void: ruf.append("nein %d" % nr)
	func loesche(id: String) -> void: l = l.filter(func(q: Dictionary) -> bool: return q.id != id); geaendert.emit()
	func setze_unsichtbar(a: bool) -> void: unsichtbar = a
	var k := {}
	func karte() -> Dictionary: return k
	func ist_weg(c: String) -> void: ruf.append("weg " + c)
class Netz extends Node:
	signal player_joined(nr: int)
	signal player_left(nr: int)
	signal geaendert
	signal schritt(text: String, anteil: float)
	signal chat_neu(nr: int, text: String)
	const SCHNELL := ["Wheelie!", "Warte auf mich!", "Komm mit!", "Rennen?", "Nochmal!", "Haha!", "Polizei!", "Döner?"]
	var Modus: GDScript = load("res://scripts/net/modus.gd"); var modus := {art = "frei"}
	func name_von(nr: int) -> String: return players[nr].name if players.has(nr) else "Jemand"
	var players := {}; var online := false; var gastgeber := false; var internet := "ja"; var grund := ""; var ich := 1; var ruf := []; var runde := {name = "Runde von Du", max = 8, privat = false}; var klappt := true; var haengt := false; var n := 8; var freunde: Node; var _ab := false
	func _init() -> void: add_to_group("net"); freunde = Freundin.new(); add_child(freunde)
	func host(_p := 0) -> bool: ruf.append("host"); _auf(true); return true
	func join(z: String) -> bool:
		ruf.append("join " + z); _ab = false; schritt.emit("Suche deinen Freund", .15); await get_tree().process_frame; schritt.emit("Gefunden. Ich suche den besten Weg zu ihm.", .5)
		while haengt and not _ab: await get_tree().process_frame
		if _ab: return false
		if not klappt: get_tree().root.get_node("Events").net_status.emit("Unter diesem Code läuft gerade keine Runde. Stimmt der Code noch?", false); return false
		_auf(false); return true
	func abbrechen() -> void: ruf.append("abbrechen"); _ab = true
	func vorwaermen(_c := "") -> void: ruf.append("warm")
	func rat() -> Array: return ["Lass dir den Code noch einmal schicken. Jede neue Runde hat einen neuen."]
	func setze_runde_(k: String, v: Variant) -> void: runde[k] = v
	func wirf_raus(nr: int) -> void: players.erase(nr)
	func _auf(g: bool) -> void: online = true; gastgeber = g; ich = 1; for i in n: players[i + 1] = {nr = i + 1, name = ["Du", "Mia", "Kolbenfresser9000", "Jo", "Tom", "Lea", "Ben", "Ann-Sophie-Marie"][i], farbe = Color.from_hsv(i / 8.0, .5, 1), cfg = {bike = ["s51", "schwalbe", "beta"][i % 3]}, ping = i * 40, ich = i == 0, gastgeber = i == (0 if g else 1), knoten = null}
	func leave() -> void: online = false; players = {}; geaendert.emit()
	func my_code() -> String: return "K7Q-M3X"
	func codes() -> Array: return [{name = "Für alle", code = "K7Q-M3X", text = "Egal wo sie sind"}, {name = "VPN", code = "9TT2-PX4Q-9A3B", text = "Radmin VPN oder Hamachi"}]
	func get_lan_games() -> Array: return [{name = "Mia", runde = "Mias Runde", regeln = "Entspannt", ip = "192.168.0.5", port = 24555, code = "K7M2", n = 2, max = 8, modus = "Freie Fahrt", passt = true}, {name = "Altes Spiel", ip = "192.168.0.6", port = 24555, code = "K7M3", n = 8, max = 8, modus = "Rennen", passt = false}]
	func modi() -> Array: return [{id = "frei", name = "Freie Fahrt", text = ""}, {id = "rennen", name = "Rennen", text = ""}, {id = "wheelie", name = "Wheelie-Battle", text = "Der längste Wheelie in 3 Minuten gewinnt."}, {id = "fangen", name = "Fangen", text = "Der Fänger muss andere berühren. Wer am kürzesten Fänger war, gewinnt."}]
	func starte_modus(a: String, k := "") -> bool: ruf.append("modus %s %s" % [a, k]); return true
	func beende_modus() -> void: ruf.append("ende")
	func spielt() -> bool: return false
	func schnell(i: int) -> void: ruf.append("schnell %d" % i)
func _t_lobby(s: Control, n: String, w: bool) -> void:
	await _seite(s, n + " ohne Netz", w); b.ui.schliesse_alle(); await b.bilder(3); var x := Netz.new(); root.add_child(x); s = b.ui.oeffne("lobby", {}); await b.bilder(3); await _seite(s, n + " Anfang", w); s.ablage = func() -> String: return "K7QM3X"; s._fund_suchen(true); await _seite(s, n + " Fund", w); s._fund = ""; s.ablage = func() -> String: return ""
	for q: String in ["mehr", "verbinden", "fehler"]: s.seite = q; s._warte = false; s._fehler = "Unter diesem Code läuft gerade keine Runde. Stimmt der Code noch?"; s._baue(); await _seite(s, n + " " + q, w)
	var W: Dictionary = (load("res://scripts/net/weg.gd") as GDScript).get_script_constant_map(); for q: String in W: if q.begins_with("SATZ_"): s.seite = "fehler"; s._ziel_code = "K7QM3X"; s._rat_auf = true; s._fehler = W[q]; s._baue(); await _seite(s, "%s Fehler %s" % [n, q], false)
	s._rat_auf = false; s.seite = ""; await s._host(); await b.bilder(3); await _seite(s, n + " Runde", w); x.internet = "nein"; s._baue(); await _seite(s, n + " Runde ohne Internet", false); x.internet = ""; s._baue(); await _seite(s, n + " Runde wird angemeldet", false); x.internet = "ja"; s._baue(); s._reiter.setze(1); await b.bilder(2); await _seite(s, n + " Regeln", w); s._mehr_auf = true; s._baue(); await _seite(s, n + " Regeln alle", w); s._reiter.setze(2); s._modus = "rennen"; s._baue(); await _seite(s, n + " Rennen", w); x.gastgeber = false; s._reiter.setze(0, false); s._baue(); await _seite(s, n + " Mitfahrer", w); s._reiter.setze(1, false); s._baue(); await _seite(s, n + " Mitfahrer Regeln", w); b.ui.schliesse_alle(); await b.bilder(2); x.free()
var Z_: GDScript
func _ablauf_lobby() -> void:
	Z_ = load("res://scripts/ui/zeichnen.gd")
	var L: GDScript = load("res://scripts/ui/lobby_teile.gd"); var satz: String = L.einladung("K7QM3X"); ok("Code aus der Einladung, aus dem Link, aus Klein mit Strich", L.finde_code(satz) == "K7QM3X" and L.finde_code("zweitakt://K7QM3X") == "K7QM3X" and L.finde_code(" k7q-m3x ") == "K7QM3X", str([L.finde_code(satz), L.finde_code("zweitakt://K7QM3X"), L.finde_code(" k7q-m3x ")]))
	ok("Kein Code in normalem Text", L.finde_code("Hey kommst du heute Abend noch mit, danach Doener?") == "" and L.finde_code("https://example.com/abc234") == "" and L.finde_code("Bis morgen um 8") == "" and L.finde_code("Schule") == "" and L.finde_code("Der Code falsch, sorry") == "", str(L.finde_code("Hey kommst du heute Abend noch mit, danach Doener?")))
	var alt := str(b.g.settings.get("name", "Fahrer")); var x := Netz.new(); root.add_child(x); b.g.in_menu = false; var s: Control = b.ui.oeffne("lobby", {}); await b.bilder(4); ok("Freunde einmal gefragt, Weg vorgewaermt", x.freunde.ruf == ["frage"] and x.ruf == ["warm"], str([x.freunde.ruf, x.ruf])); x.ruf.clear(); s._name.text = "Testfahrer"
	# Codefeld: tippen, Klein, falsches Zeichen, Einfuegen eines ganzen Satzes
	var c: LineEdit = s._code; c.grab_focus(); await b.bilder(3); for z: String in "k7q": await tippe(z)
	ok("Tippen: gross, springt weiter", c.text == "K7Q" and c.caret_column == 3 and s._beitritt.disabled, "%s %d" % [c.text, c.caret_column]); await tippe("!"); await tippe("0"); ok("Falsches Zeichen aendert nichts", c.text == "K7Q", c.text); for z: String in "m3x": await tippe(z)
	ok("Sechs Zeichen: Beitreten frei", c.text == "K7QM3X" and not s._beitritt.disabled, c.text); await b.bilder(3); ok("Fokus springt auf Beitreten", root.gui_get_focus_owner() == s._beitritt); c.grab_focus(); c.edit(); c.loeschen(); c.insert_text_at_caret(satz); c.text_changed.emit(c.text); ok("Ganzer Satz eingefuegt: Code steht da", c.text == "K7QM3X", c.text)
	c.loeschen(); c.insert_text_at_caret("Hallo du"); c.text_changed.emit(c.text); ok("Quatsch: gesperrt", s._beitritt.disabled, c.text)
	# Gamepad: A, hoch, rechts
	await b.bilder(3); Z_.gamepad = true; c.loeschen(); c.grab_focus(); await b.bilder(2); await knopf(JOY_BUTTON_A); var war: bool = c.waehlt; await knopf(JOY_BUTTON_DPAD_UP); await knopf(JOY_BUTTON_A); ok("Gamepad waehlt Zeichen", war and c.text.length() == 1 and c.waehlt, c.text); await knopf(JOY_BUTTON_B); await b.bilder(2); ok("B beendet nur die Auswahl", not c.waehlt and b.ui.oberster() == s); Z_.gamepad = false
	# Zwischenablage, Abbrechen, Fehlschlag, Freund, Runde
	s.ablage = func() -> String: return satz; s._fund_suchen(true); await b.bilder(2); ok("Fund wird angeboten", s._fund == "K7QM3X" and s.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "Code von deinem Freund gefunden:"))
	x.haengt = true; s._join("K7QM3X", "Max"); await b.bilder(6); ok("Verbinden zeigt Schritte", s.seite == "verbinden" and s._schritte.i == 1 and s._stext.text.begins_with("Gefunden"), s._stext.text if s._stext else ""); await taste(KEY_ESCAPE); await b.bilder(4); ok("Abbrechen fuehrt zurueck an den Anfang", s.seite == "" and x.ruf.back() == "abbrechen" and b.ui.oberster() == s, "%s %s" % [s.seite, x.ruf])
	x.haengt = false; x.klappt = false; await s._join("K7QM3X"); await b.bilder(3); ok("Fehlschlag: ein Satz und genau ein grosser Knopf", s.seite == "fehler" and s.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with("Unter diesem Code")) and s.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool: return k.get("gross") == 44 and k.is_visible_in_tree()).size() == 1)          # 0.2.2: der grosse Punkt ist jetzt eine Menuezeile, "Zurueck" und "Mehr dazu" sind kleiner
	x.klappt = true
	# Saetze nach einem Fehlschlag: keine Fachwoerter, keine Schuld am eigenen Netz, und der Knopf hilft weiter
	var W: Dictionary = (load("res://scripts/net/weg.gd") as GDScript).get_script_constant_map(); var knoepfe := {}
	for q: String in W:
		if not q.begins_with("SATZ_"): continue
		var t: String = W[q]; ok("Satz ohne Fachwoerter: " + q, not ["WLAN", "Router", "Port", "NAT", "Firewall", "UDP", "Netz "].any(func(u: String) -> bool: return u in t) and t.length() < 125, t)
		s._fehl["K7QM3X"] = 1; s._ziel_code = "K7QM3X"; s._fehler = t; knoepfe[q] = s._hilfe()[0]
	ok("Knopf passt zum Grund", knoepfe.SATZ_NIX == "Selbst eine Runde aufmachen" and knoepfe.SATZ_STRENG == "Selbst eine Runde aufmachen" or knoepfe.SATZ_STRENG == "Noch einmal versuchen", str(knoepfe)); s._fehl.clear()
	# Noch kein eigenes Moped: erst aussuchen, dann geht es von allein weiter (angebot_022: Wer gerade gewaehlt hat, wird nicht gleich noch nach Jetforce und Ninja gefragt, das setzt game.gd beim Waehlen)
	load("res://scripts/bike/figur_daten.gd").nimm({}); var zh: GDScript = load("res://scripts/shop/zuhause.gd"); zh.setze(int(zh.liste()[0][0]))          # Charakter und Haus kommen seit 0.2.3 davor (dev/test_zuhause.gd)
	var st: Variant = b.g.state.get("start"); b.g.state.erase("start"); var war_im: bool = b.ui.im_spiel; b.ui.im_spiel = false; s.seite = ""; s._baue(); x.ruf.clear(); s._host(); await b.bilder(3); var sw: Control = b.ui.oberster(); ok("Ohne eigenes Moped kommt erst die Auswahl", sw.name == "startwahl" and x.ruf.is_empty(), str([sw.name, x.ruf]))
	b.g.state.start = st if st is Dictionary else {moped = "s51", schild = "klein", alt = false}; var weiter: Callable = sw._danach; b.g.state.angebot_022 = true; b.g.state.angebot_025 = true; b.ui.zurueck(); weiter.call(); await b.bilder(6); ok("Danach geht die Runde von allein auf", b.ui.oberster() == s and x.online and x.gastgeber, str(x.ruf)); b.ui.im_spiel = war_im; x.online = false; x.gastgeber = false; x.players.clear()
	s.seite = ""; s._baue(); await b.bilder(2); ok("Freund faehrt: ein Klick", s._freunde.get_child(0).get("titel") == "Max" and not s._freunde.get_child(0).disabled and s._freunde.get_child(1).disabled); x.ruf.clear(); s._freunde.get_child(0).pressed.emit(); await b.warte(1.2); ok("mitgefahren", x.ruf.has("join K7QM3X") and x.online, str(x.ruf))
	s = b.ui.oeffne("lobby", {}); await b.bilder(3); x.gastgeber = true; s._baue(); await b.bilder(2); s._kopiere(L.einladung("K7Q-M3X"), "x"); var kop := str(s.get_meta("kopiert")); ok("Einladung hat Code und Link", "K7Q-M3X" in kop and "ZWEITAKT-Launcher.exe" in kop and kop.length() < 300, kop)
	s._reiter.setze(1); await b.bilder(2); s._vorlage("hart"); await b.bilder(2); ok("Vorlage gilt", b.g.runden_regeln.get("polizei") == load("res://scripts/net/regeln.gd").VORLAGEN.hart.regeln.polizei or b.g.settings.get("polizei") == load("res://scripts/net/regeln.gd").VORLAGEN.hart.regeln.polizei, str(b.g.runden_regeln)); s._reiter.setze(0); await b.bilder(3)
	s._modus = "rennen"; s._kurs = "nord"; s._baue(); await b.bilder(2); s._starte(); await b.bilder(3); ok("Rennen gestartet", x.ruf.back() == "modus rennen nord", str(x.ruf)); ok("Name gemerkt", b.g.settings.name == "Testfahrer", str(b.g.settings.name)); b.g.settings.name = alt if alt != "" else "Fahrer"; b.g.save_settings(); x.free()
func tippe(z: String) -> void: var e := InputEventKey.new(); e.pressed = true; e.unicode = z.unicode_at(0); e.keycode = (z.to_upper().unicode_at(0)) as Key; e.physical_keycode = e.keycode; root.push_input(e); var f := e.duplicate(); f.pressed = false; root.push_input(f); await b.bilder(1)
func knopf(k: JoyButton) -> void: var e := InputEventJoypadButton.new(); e.button_index = k; e.pressed = true; e.pressure = 1.0; root.push_input(e); var f := e.duplicate(); f.pressed = false; root.push_input(f); await b.bilder(1)
