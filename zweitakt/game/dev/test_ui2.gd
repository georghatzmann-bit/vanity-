extends "res://dev/test_ui.gd"
## Pruefstand fuer Werkstatt, Haendler, Handy, Rathaus und Lobby: jede Unterseite in sechs Fenstergroessen, dazu die Ablaeufe (kaufen, einbauen, lackieren, reparieren, anmelden ...).
## Aufruf: cd game && nice -n 10 godot --headless --path . --script res://dev/test_ui2.gd [-- --laut] [--nur=garage,handy] [--kurz]
var nur := []
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); for s in OS.get_cmdline_user_args(): if s.begins_with("--nur="): nur = s.trim_prefix("--nur=").split(",")
	U = load("res://scripts/ui/umbau.gd"); UB = load("res://dev/umbauten.gd"); b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); await b.warte(1.0); await b.ui.show_menu(); await b.warte(.3); b.ui.start_game(); await b.warte(.5); b.g.state.money = 6000
	for n: String in ["garage", "dealer", "handy", "rathaus", "lobby"]:
		if not b.ui.gibt(n) or not (nur.is_empty() or n in nur): continue
		var vor := _knoten(root); for g: Vector2i in GROESSEN if not "--kurz" in OS.get_cmdline_user_args() else [GROESSEN[0], GROESSEN[2]]:
			root.size = g; await b.bilder(4); print("== %s %d x %d" % [n, g.x, g.y]); var s: Control = b.ui.oeffne(n, {}); await b.bilder(5); ok(n + " oeffnet", s != null); if s: await call("_t_" + n, s, "%s %dx%d" % [n, g.x, g.y], g == GROESSEN[0] or g == GROESSEN[2])
			b.ui.schliesse_alle(); await b.warte(.3); ok(n + " schliesst", not b.ui.offen(), str(b.ui.stapel))
		if has_method("_ablauf_" + n): root.size = GROESSEN[2]; await b.bilder(3); print("== %s Ablauf" % n); await call("_ablauf_" + n); b.ui.schliesse_alle(); await b.warte(.4)
		b.ui.meldungen.leeren(); await b.bilder(3)
		ok("%s laesst nichts liegen" % n, _knoten(root) <= vor + 6, "%d statt %d" % [_knoten(root), vor])
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func _knoten(n: Node) -> int:
	var x := 1; for c in n.get_children(): x += _knoten(c)
	return x
func _seite(s: Control, n: String, wege: bool) -> void: await b.bilder(4); _lage(s, n); if wege: _wege(s, n)
# ------------------------------------------------------------------ Werkstatt
var U: GDScript; var UB: GDScript                ## umbau.gd und die Umbauten der Pruefstaende; erst nach dem Start laden: vorher gibt es "Game" noch nicht
func _voll(s: Control) -> void:
	await b.bilder(2); var n := 0; while not s._warte.is_empty() and n < 200: n += 1; await process_frame
	await b.bilder(3)
func _t_garage(s: Control, n: String, w: bool) -> void:
	for i in s.SEITEN.size(): s._reiter.setze(i); await _voll(s); await _seite(s, "%s %s" % [n, s.SEITEN[i]], w)
	s._reiter.setze(0); var gr: Array = U.gruppen("s51").map(func(g: Dictionary) -> String: return g.id)
	for g: String in gr:
		s._gruppe_an(g); await _voll(s); await _seite(s, "%s Gruppe %s" % [n, g], w); if not w: continue
		var teile: Array = s.LACK_TEILE.map(func(q: Array) -> String: return q[0]) if g == "lack" else (["einstellen"] if g == "profi" else []) + s._slots()
		for sl: String in teile:
			if s.offen != sl: s._klappe(sl)
			await _voll(s); await _seite(s, "%s %s %s" % [n, g, sl], w)
	s._gruppe_an("motor"); await _voll(s)
## Jeden Knopf so druecken wie ein Mensch und zaehlen, wie viele Klicks es vom Oeffnen bis zum angebauten Teil braucht
func _klicke(s: Control, sl: String, id: String) -> int:
	s.klicks = 0; var g: String = s._gruppe_von(sl); if s.gruppe != g or s.offen != "": s._finde("g:" + g).pressed.emit(); await _voll(s)
	if s.offen != sl and s._slots().size() > 1: s._finde("s:" + sl).pressed.emit(); await _voll(s)
	var k: Control = s._karte_finden(id); if k == null: return 99
	k.knopf.grab_focus(); await b.bilder(1); if not k.knopf.disabled: k.knopf.pressed.emit()
	var n: int = s.klicks; await _voll(s); return n
func _ablauf_garage() -> void:
	var g: Node = b.g; var alle: Array = g.catalog.bikes.keys(); g.state.money = 3000; var s: Control = b.ui.oeffne("garage", {}); await _voll(s)
	ok("Hoechstens fuenf Reiter", s.SEITEN.size() <= 5); ok("Kein Paket mehr, das erste Teile-Fach steht offen", s.gruppe == "motor" and s.offen == s._slots()[0] and s._finde("g:pakete") == null and s._karte_finden(U.karten(s.offen, "s51")[0]) != null, "%s %s" % [s.gruppe, s.offen])
	for bi: String in alle: _frisch(bi); s.moped = bi; s.offen = ""; s._alles_neu(); await _voll(s); ok("Fach offen: " + bi, s._slots().size() > 0 and s.offen == s._slots()[0] and s._karte_finden(U.karten(s.offen, bi)[0]) != null, s.offen)
	for bi: String in alle: if bi != "s51": g.state.bikes.erase(bi); g.state.owned.erase(bi)
	s.moped = "s51"; s.offen = ""; s._alles_neu(); await _voll(s); ok("Kein Schraub-Spiel mehr", not FileAccess.file_exists("res://scripts/ui/schraube.gd"))
	# --- ein Klick: kaufen und anbauen, Einbau kurz und abbrechbar
	var n := await _klicke(s, "auspuff", "aus_sport"); ok("Auspuff: hoechstens 3 Klicks", n <= 3, str(n)); ok("Auspuff dran und bezahlt", str(g.state.bikes.s51.parts.auspuff) == "aus_sport" and int(g.state.money) == 3000 - _pr("aus_sport") and s.eco.besitzt("aus_sport"), str(g.state.money))
	n = await _klicke(s, "auspuff", "aus_stock"); ok("Zurueck auf Serie kostet nichts", str(g.state.bikes.s51.parts.auspuff) == "aus_stock" and int(g.state.money) == 3000 - _pr("aus_sport"))
	n = await _klicke(s, "auspuff", "aus_sport"); ok("Eigenes Teil kostet nichts mehr", str(g.state.bikes.s51.parts.auspuff) == "aus_sport" and int(g.state.money) == 3000 - _pr("aus_sport")); ok("Karte sagt: Ist dran", s._karte_finden("aus_sport").knopf.titel == "Ist dran", s._karte_finden("aus_sport").knopf.titel)
	var t := Time.get_ticks_msec(); s._anbauen(["aus_kurz"], "aus_kurz"); print("  Klick bis alles neu dasteht: %d ms, Karten offen: %d" % [Time.get_ticks_msec() - t, s._warte.size()]); ok("Einbau laeuft", s.raum.einbau_laeuft()); ok("Teil zaehlt sofort", str(g.state.bikes.s51.parts.auspuff) == "aus_kurz"); while s.raum.einbau_laeuft() and Time.get_ticks_msec() - t < 4000: await process_frame
	ok("Einbau dauert hoechstens 0,8 s", s.raum.EINBAU <= .8 and Time.get_ticks_msec() - t < 2000, "%d ms" % (Time.get_ticks_msec() - t)); s._anbauen(["aus_sport"], "aus_sport"); ok("Esc bricht nur das Bild ab", s.zurueck() and not s.raum.einbau_laeuft() and str(g.state.bikes.s51.parts.auspuff) == "aus_sport")
	var max_k := 0; g.state.money = 900000
	for gr: Dictionary in U.gruppen("s51"):
		for sl: String in gr.slots:
			if sl in ["design", "ritzel"]: continue
			var l: Array = U.karten(sl, "s51"); var id: String = l[-1] if str(g.state.bikes.s51.parts.get(sl, "")) != l[-1] else l[0]; var noetig: Array = U.kette(g.state.bikes.s51, [id], s._habe).filter(func(i: String) -> bool: return i != id and not s._habe(i))
			if not noetig.is_empty(): await _klicke(s, sl, id); ok("%s: erst %s aussuchen" % [id, noetig[0]], s.offen == U.teil(noetig[0]).slot and s._karte_finden(noetig[0]) != null and U.drin(g.state.bikes.s51, sl) != id); U.montiere(s.eco, "s51", noetig); s._alles_neu(); await _voll(s)
			var k := await _klicke(s, sl, id); max_k = maxi(max_k, k); ok("UI: %s an" % id, U.drin(g.state.bikes.s51, sl) == id, "%s statt %s (%d Klicks)" % [U.drin(g.state.bikes.s51, sl), id, k])
			if U.abnehmbar(g.state.bikes.s51, sl): ok("Knopf Abbauen: " + id, s._karte_finden(id).knopf.titel == "Abbauen", s._karte_finden(id).knopf.titel); s._karte_finden(id).knopf.pressed.emit(); await _voll(s); ok("UI: %s ab" % id, U.drin(g.state.bikes.s51, sl).ends_with("_ohne"), U.drin(g.state.bikes.s51, sl))
	ok("Jedes Teil mit hoechstens 3 Klicks", max_k <= 3, str(max_k)); print("  Klicks vom Oeffnen bis angebaut: hoechstens ", max_k)
	# --- zu wenig Geld, Pflichtteile einzeln aussuchen
	_frisch("s51"); s._alles_neu(); g.state.money = 3; n = await _klicke(s, "zylinder", "zyl_70"); ok("Ohne Geld kein Kauf", str(g.state.bikes.s51.parts.zylinder) == "zyl_stock" and int(g.state.money) == 3 and not s.eco.besitzt("zyl_70")); ok("Sagt, wie viel fehlt", "fehlen" in s._text.text, s._text.text)
	g.state.money = 5000; await _klicke(s, "zylinder", "zyl_90"); ok("Pflichtteil: nichts heimlich gekauft, das Fach geht auf", str(g.state.bikes.s51.parts.zylinder) == "zyl_stock" and int(g.state.money) == 5000 and s.offen == "kurbelwelle" and s._karte_finden("kw_verst") != null, "%s %s" % [s.offen, g.state.money])
	s._karte_finden("kw_verst").knopf.pressed.emit(); await _voll(s); ok("Pflichtteil einzeln gekauft", str(g.state.bikes.s51.parts.kurbelwelle) == "kw_verst" and int(g.state.money) == 5000 - _pr("kw_verst"), str(g.state.money)); await _klicke(s, "zylinder", "zyl_90"); ok("Danach geht der Zylinder", str(g.state.bikes.s51.parts.zylinder) == "zyl_90" and int(g.state.money) == 5000 - _pr("kw_verst") - _pr("zyl_90"), str(g.state.money))
	var ka: Control = s._karte_finden("zyl_90"); ok("Passende Teile werden gezeigt", ka.zweiter != null); if ka.zweiter: var ge0 := int(g.state.money); ka.zweiter.pressed.emit(); await _voll(s); ok("... und nicht einfach mitgekauft", int(g.state.money) == ge0 and s.offen != "zylinder" and s._karte_finden(U.passt_dazu(g.state.bikes.s51, "zyl_90", s._habe)[0]) != null, s.offen)
	_frisch("s51"); g.state.money = 3000; s._alles_neu(); await _klicke(s, "auspuff", "aus_reso"); ok("Nur der Auspuff, sonst nichts", str(g.state.bikes.s51.parts.auspuff) == "aus_reso" and str(g.state.bikes.s51.parts.zylinder) == "zyl_stock" and int(g.state.money) == 3000 - _pr("aus_reso"), str(g.state.money))
	# --- Kleinteile
	g.state.money = 60000; _frisch("s51"); s._alles_neu(); s._gruppe_an("aussehen"); await _voll(s); s._klappe("klein"); await _voll(s); await _seite(s, "Kleinteile", true)
	for kl: Node in s._rv.find_children("*", "Button", true, false): if kl.get("titel") == "Alles ab": kl.pressed.emit(); break
	await _voll(s); ok("Alles ab", U.KLEIN.all(func(q: String) -> bool: return U.drin(g.state.bikes.s51, q).ends_with("_ohne"))); s._klein(U.KLEIN, true); await _voll(s); ok("Alles dran", U.KLEIN.all(func(q: String) -> bool: return not U.drin(g.state.bikes.s51, q).ends_with("_ohne")))
	s._klein(["blinker"], false); await _voll(s); ok("Nur Blinker ab", U.drin(g.state.bikes.s51, "blinker") == "bli_ohne" and U.drin(g.state.bikes.s51, "spiegel") != "spi_ohne")
	# --- Fuer Profis
	s._gruppe_an("profi"); await _voll(s); ok("Profis: alles zugeklappt", s.offen == ""); s._klappe("einstellen"); await _voll(s); var re: Array = s._rv.get_children().filter(func(c: Node) -> bool: return c.has_meta("profi")); ok("Drei Regler", re.size() == 3, str(re.size()))
	for r: Control in re: ok("Regler hat 3 bis 5 Stufen", int(r.bis - r.von) + 1 in [3, 4, 5], "%s %s" % [r.titel, r.bis - r.von + 1]); r.wert = r.bis; r.geaendert.emit(r.wert)
	ok("Regler wirken", float(g.state.bikes.s51.setup.duese) == 2.0 and str(g.state.bikes.s51.parts.ritzel) == "rit_18", str(g.state.bikes.s51.setup)); var ge := int(g.state.money); s._automatik(); ok("Automatik", (g.state.bikes.s51.setup as Dictionary).is_empty() and int(g.state.money) == ge)
	# --- Lack, Schild, Nummer, Looks
	g.state.money = 3000; s._gruppe_an("lack"); await _voll(s); s._probier("colors", "lack", "#1f4f9c"); s._lack_kasse(); ok("Farbe erst nach Zahlung", str(g.state.bikes.s51.colors.lack) != "#1f4f9c"); s._lackieren(); ok("Lackiert", str(g.state.bikes.s51.colors.lack) == "#1f4f9c" and int(g.state.money) == 2960, str(g.state.money)); s._zufall(); ok("Zufall aendert", not s._vor.is_empty()); await _seite(s, "Lack mit Kasse", true); s._gruppe_an("motor"); ok("Verworfen beim Weitergehen", s._vor.is_empty()); s._gruppe_an("lack")
	s._look_merken(); s._schild_an("123 QXB", "versicherung", "gruen"); ok("Kennzeichen", str(g.state.bikes.s51.kennzeichen.text) == "123 QXB"); s._klappe("nummer"); s._nummer(46); s._lackieren(); ok("Startnummer", str(g.state.bikes.s51.startnummer) == "46"); s._look_an(0); ok("Look geladen", str(g.state.bikes.s51.startnummer) == "" and str(g.state.bikes.s51.colors.lack) == "#1f4f9c"); s._klappe("looks"); await _seite(s, "Gemerkte Looks", true); s._klappe("muster"); await _voll(s); s._karte_finden("des_streifen").knopf.pressed.emit(); await _voll(s); await _seite(s, "Muster dran", true); ok("Muster dran", str(g.state.bikes.s51.parts.design) == "des_streifen"); s._serienlack(); ok("Lack ab Werk", str(g.state.bikes.s51.colors.lack) == str(g.catalog.bikes.s51.colors.lack))
	# --- Reparieren
	g.state.bikes.s51.zustand = {kette = .2, reifen = .4}; s._reiter.setze(1); await _voll(s); var alt := int(g.state.money); await _seite(s, "Reparieren mit Defekt", true); s._reparieren([s._rep_liste().filter(func(q: Dictionary) -> bool: return q.slot == "kette")[0]]); await _voll(s); ok("Kette repariert, kostet Geld", float(g.state.bikes.s51.zustand.get("kette", 1.0)) > .9 and int(g.state.money) < alt, str(g.state.bikes.s51.zustand))
	s._alles.pressed.emit(); await _voll(s); ok("Alles repariert", float(g.state.bikes.s51.zustand.get("reifen", 1.0)) > .9 and s._rep_liste().filter(s._rep_noetig).is_empty()); g.state.bikes.s51.zustand = {kette = .1}; g.state.money = 0; s._alles_neu(); await _voll(s); s._alles.pressed.emit(); ok("Reparieren ohne Geld aendert nichts", float(g.state.bikes.s51.zustand.kette) == .1); g.state.bikes.s51.zustand = {}
	# --- grosse Schrift
	var Ein: GDScript = load("res://scripts/ui/einstellungen.gd")
	for gr: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]: root.size = gr; g.settings.ui_skala = 1.3; Ein.skala(self); await b.bilder(4); b.ui.schliesse_alle(); await b.warte(.4); s = b.ui.oeffne("garage", {}); await _voll(s); await _t_garage(s, "Grosse Schrift %d" % gr.x, true)
	g.settings.ui_skala = 1.0; root.size = GROESSEN[2]; Ein.skala(self); await b.bilder(4); b.ui.schliesse_alle(); await b.warte(.4); s = b.ui.oeffne("garage", {}); await _voll(s)
	# --- Pruefstand
	g.state.money = 3000; s._reiter.setze(2); s._lauf_an(); await b.warte(8.0); ok("Prueflauf fertig", s._lauf < 0.0 and g.state.bikes.s51.has("pruefung"))
	await _bedienung_garage(); s = b.ui.oeffne("garage", {}); await _voll(s); await _kunden_garage(s); _teile_garage(alle); await _alte_staende(s); b.ui.schliesse_alle(); await b.bilder(3); _frisch("s51"); g.state.current = "s51"; g.state.money = 3000; b.ui.oeffne("garage", {}); await b.bilder(3)
func _pr(id: String) -> int: return int(U.teil(id).price)
func _frisch(bike: String) -> void: b.g.state.bikes[bike] = b.g.stock_config(bike); b.g.state.owned[bike] = {}
## Mit echten Tasten, echtem Pad und echter Maus: vom Oeffnen bis zum angebauten Teil
func _maus(p: Vector2, an: bool) -> void: var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = an; e.button_mask = MOUSE_BUTTON_MASK_LEFT if an else 0; e.position = p; e.global_position = p; root.push_input(e, true)
func _zeig(p: Vector2, d := Vector2.ZERO, zieht := false) -> void: var e := InputEventMouseMotion.new(); e.position = p; e.global_position = p; e.relative = d; e.button_mask = MOUSE_BUTTON_MASK_LEFT if zieht else 0; root.push_input(e, true)
func _klick(c: Control) -> void: var p := c.get_global_rect().get_center(); _zeig(p); await b.bilder(2); _maus(p, true); await b.bilder(1); _maus(p, false); await b.bilder(1)
func _bedienung_garage() -> void:
	var g: Node = b.g; var g0 := int(g.state.money); g.state.money = 5000
	for art: String in ["Tasten", "Pad"]:
		b.ui.schliesse_alle(); await b.warte(.4); _frisch("s51"); var s: Control = b.ui.oeffne("garage", {}); await _voll(s); var n := 0; var ja: Callable = taste.bind(KEY_ENTER) if art == "Tasten" else knopf.bind(JOY_BUTTON_A); var ab: Callable = taste.bind(KEY_DOWN) if art == "Tasten" else knopf.bind(JOY_BUTTON_DPAD_DOWN)
		while n < 9 and str(root.gui_get_focus_owner().get("schluessel")) != "g:auspuff": n += 1; await ab.call()
		ok(art + ": Gruppe Auspuff erreichbar", str(root.gui_get_focus_owner().get("schluessel")) == "g:auspuff", str(root.gui_get_focus_owner())); await ja.call(); await _voll(s); var f := root.gui_get_focus_owner(); ok(art + ": Fokus springt zur ersten Karte", f != null and s._r.is_ancestor_of(f) and f.has_meta("teil"), str(f)); var id := str(f.get_meta("teil", "")) if f else ""; await ja.call(); await _voll(s); ok(art + ": Teil dran mit zweimal Bestaetigen", str(g.state.bikes.s51.parts.auspuff) == id and id != "aus_stock", id)
		f = root.gui_get_focus_owner(); ok(art + ": Fokus bleibt an der Karte", f != null and s._r.is_ancestor_of(f), str(f))
	b.ui.schliesse_alle(); await b.warte(.4); _frisch("s51"); var s: Control = b.ui.oeffne("garage", {}); await _voll(s); await b.warte(.5); await _klick(s._finde("g:vergaser")); await _voll(s); await b.warte(.3); ok("Maus: Gruppe", s.gruppe == "vergaser", s.gruppe); var ka: Control = s._karte_finden("ver_19"); if ka: await _klick(ka.knopf); await _voll(s)
	ok("Maus: zwei Klicks, Teil dran", str(g.state.bikes.s51.parts.vergaser) == "ver_19" and s.klicks == 2, "%s nach %d" % [g.state.bikes.s51.parts.vergaser, s.klicks]); await b.warte(1.0)
	var m: Vector2 = s._mit.get_global_rect().get_center(); var w: float = s.raum.schau._zg; _zeig(m); _maus(m, true); for i in 8: _zeig(m + Vector2(12 * i, 0), Vector2(12, 0), true); await b.bilder(1)
	_maus(m + Vector2(96, 0), false); ok("Maus dreht das Moped", absf(s.raum.schau._zg - w) > .2, str(s.raum.schau._zg - w)); g.state.money = g0; _frisch("s51")
## Kundenmopeds: Teile an und ab, Lohn, Rueckgabe
func _kunden_garage(s: Control) -> void:
	s._reiter.setze(3); await _voll(s); var l: Array = b.j.kunden.orders(); ok("Kunden da", not l.is_empty()); b.g.state.money = 90000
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
		ok(bike + ": Umbauten steigern sich", ps.serie == st.ps and (ps.schneller > ps.serie * 1.2 or g.elektrisch(bike)) and (ps.vollgas > ps.wheelie or g.elektrisch(bike) and vm.vollgas > vm.wheelie + 10) and vm.vollgas > vm.schneller + 10, "%s %s" % [ps, vm]); ok(bike + ": Wheelie-Maschine hebt ab", (he.wheelie > he.schneller * 1.5 or g.elektrisch(bike) and he.wheelie > maxf(he.schneller, he.vollgas)) and he.wheelie >= .85, str(he)); _frisch(bike)          # E Ride: ein Motor, die Umbauten unterscheiden sich in Uebersetzung und Freigabe
	print("  Teile an/ab geprueft: ", zahl, " an ", alle.size(), " Mopeds"); for bike: String in alle: if bike != "s51": g.state.bikes.erase(bike); g.state.owned.erase(bike)
## Spielstaende aus 0.1: verstellte Regler, abgenutzte Teile, Defekte, unbekannte und fehlende Eintraege
func _alte_staende(s: Control) -> void:
	var g: Node = b.g; g.state.money = 700; var c: Dictionary = g.stock_config("s51")
	c.setup = {duese = -3.0, zuendung = 3.5, druck_v = 1.1, druck_h = 2.9, feder_v = -4.0, feder_h = 5.0}; c.zustand = {kette = .05, reifen = .3, kerze = .0}; c.parts.auspuff = "aus_reso2"; c.parts.zuendung = "zue_vape"; c.parts.ritzel = "rit_16"; c.parts.deko = "gibt_es_nicht"; c.parts.erase("tacho"); c.parts.erase("hupe"); c.design = {farbe = "#123456"}; c.startnummer = "7"; c.pannen = {gut = 45.0}; g.state.bikes.s51 = c; g.state.owned.s51 = {aus_reso2 = true, zue_vape = true, rit_16 = true, alt_teil = true}; g.state.looks = {s51 = [null, {name = "Alt", colors = {lack = "#000000"}}]}; b.ev.bike_config_changed.emit(); s._alles_neu()
	for i in s.SEITEN.size(): s._reiter.setze(i); await _voll(s); await _seite(s, "Alter Stand %s" % s.SEITEN[i], true)
	s._reiter.setze(0); for q: Dictionary in U.gruppen("s51"): s._gruppe_an(q.id); await _voll(s); for sl: String in (s._slots() if q.id != "lack" else ["muster", "schild", "nummer", "looks"]): if s.offen != sl: s._klappe(sl); await _voll(s)
	s._gruppe_an("profi"); s._klappe("einstellen"); await _voll(s); ok("Alter Stand: Regler da", s._rv.get_children().filter(func(x: Node) -> bool: return x.has_meta("profi")).size() == 3); ok("Alter Stand: eigenes Ritzel waehlbar", U.uebersetzungen("s51", g.state.bikes.s51).any(func(x: Array) -> bool: return x[0] == "rit_16"))
	s._anbauen(["ver_19"], "ver_19"); await _voll(s); ok("Alter Stand: Teil anbauen geht", str(g.state.bikes.s51.parts.vergaser) == "ver_19"); ok("Teile stimmen sich selbst ab", not (g.state.bikes.s51.setup as Dictionary).has("duese")); U.montiere(s.eco, "s51", UB.paket("s51", "serie")); s._alles_neu(); await _voll(s); ok("Alter Stand: Serie geht", str(g.state.bikes.s51.parts.auspuff) == "aus_stock")
	for se: String in ["Umbauen", "Einstellen", "Lack", "Look", "Zustand", "Prüfstand", "Serie", "Kunden"]: b.ui.schliesse_alle(); await b.bilder(2); var x: Control = b.ui.oeffne("garage", {seite = se}); await _voll(x); ok("Alter Seitenname " + se, x.seite in x.SEITEN)
	b.ui.schliesse_alle(); await b.bilder(2); var x: Control = b.ui.oeffne("garage", {slot = "vergaser"}); await _voll(x); ok("Direkt zum Teil", x.gruppe == "vergaser" and x._karte_finden("ver_19") != null)

# ------------------------------------------------------------------ Haendler
func _t_dealer(s: Control, n: String, w: bool) -> void:
	for i in s.SEITEN.size():
		s._reiter.setze(i); s._seite(s.SEITEN[i]); await _seite(s, "%s %s" % [n, s.SEITEN[i]], w)
		for c in s._ll.get_children(): if c is Button: c.grab_focus(); await _seite(s, "%s %s %s" % [n, s.SEITEN[i], c.titel], false)
func _ablauf_dealer() -> void:
	b.g.state.money = 5000; var s: Control = b.ui.oeffne("dealer", {}); await b.bilder(5); var k: Dictionary = b.g.catalog.bikes; ok("Sortiment nur mit Modell", s.sortiment().all(func(i: String) -> bool: return ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % i)))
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
	x.haengt = false; x.klappt = false; await s._join("K7QM3X"); await b.bilder(3); ok("Fehlschlag: ein Satz und genau ein grosser Knopf", s.seite == "fehler" and s.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with("Unter diesem Code")) and s.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool: return k.get("art") == "haupt" and k.is_visible_in_tree()).size() == 1); x.klappt = true
	# Saetze nach einem Fehlschlag: keine Fachwoerter, keine Schuld am eigenen Netz, und der Knopf hilft weiter
	var W: Dictionary = (load("res://scripts/net/weg.gd") as GDScript).get_script_constant_map(); var knoepfe := {}
	for q: String in W:
		if not q.begins_with("SATZ_"): continue
		var t: String = W[q]; ok("Satz ohne Fachwoerter: " + q, not ["WLAN", "Router", "Port", "NAT", "Firewall", "UDP", "Netz "].any(func(u: String) -> bool: return u in t) and t.length() < 125, t)
		s._fehl["K7QM3X"] = 1; s._ziel_code = "K7QM3X"; s._fehler = t; knoepfe[q] = s._hilfe()[0]
	ok("Knopf passt zum Grund", knoepfe.SATZ_NIX == "Selbst eine Runde aufmachen" and knoepfe.SATZ_STRENG == "Selbst eine Runde aufmachen" or knoepfe.SATZ_STRENG == "Noch einmal versuchen", str(knoepfe)); s._fehl.clear()
	# Noch kein eigenes Moped: erst aussuchen, dann geht es von allein weiter (angebot_022: Wer gerade gewaehlt hat, wird nicht gleich noch nach Jetforce und Ninja gefragt, das setzt game.gd beim Waehlen)
	var st: Variant = b.g.state.get("start"); b.g.state.erase("start"); var war_im: bool = b.ui.im_spiel; b.ui.im_spiel = false; s.seite = ""; s._baue(); x.ruf.clear(); s._host(); await b.bilder(3); var sw: Control = b.ui.oberster(); ok("Ohne eigenes Moped kommt erst die Auswahl", sw.name == "startwahl" and x.ruf.is_empty(), str([sw.name, x.ruf]))
	b.g.state.start = st if st is Dictionary else {moped = "s51", schild = "klein", alt = false}; var weiter: Callable = sw._danach; b.g.state.angebot_022 = true; b.ui.zurueck(); weiter.call(); await b.bilder(6); ok("Danach geht die Runde von allein auf", b.ui.oberster() == s and x.online and x.gastgeber, str(x.ruf)); b.ui.im_spiel = war_im; x.online = false; x.gastgeber = false; x.players.clear()
	s.seite = ""; s._baue(); await b.bilder(2); ok("Freund faehrt: ein Klick", s._freunde.get_child(0).get("titel") == "Max" and not s._freunde.get_child(0).disabled and s._freunde.get_child(1).disabled); x.ruf.clear(); s._freunde.get_child(0).pressed.emit(); await b.warte(1.2); ok("mitgefahren", x.ruf.has("join K7QM3X") and x.online, str(x.ruf))
	s = b.ui.oeffne("lobby", {}); await b.bilder(3); x.gastgeber = true; s._baue(); await b.bilder(2); s._kopiere(L.einladung("K7Q-M3X"), "x"); var kop := str(s.get_meta("kopiert")); ok("Einladung hat Code und Link", "K7Q-M3X" in kop and "ZWEITAKT-Launcher.exe" in kop and kop.length() < 300, kop)
	s._reiter.setze(1); await b.bilder(2); s._vorlage("hart"); await b.bilder(2); ok("Vorlage gilt", b.g.runden_regeln.get("polizei") == load("res://scripts/net/regeln.gd").VORLAGEN.hart.regeln.polizei or b.g.settings.get("polizei") == load("res://scripts/net/regeln.gd").VORLAGEN.hart.regeln.polizei, str(b.g.runden_regeln)); s._reiter.setze(0); await b.bilder(3)
	s._modus = "rennen"; s._kurs = "nord"; s._baue(); await b.bilder(2); s._starte(); await b.bilder(3); ok("Rennen gestartet", x.ruf.back() == "modus rennen nord", str(x.ruf)); ok("Name gemerkt", b.g.settings.name == "Testfahrer", str(b.g.settings.name)); b.g.settings.name = alt if alt != "" else "Fahrer"; b.g.save_settings(); x.free()
func tippe(z: String) -> void: var e := InputEventKey.new(); e.pressed = true; e.unicode = z.unicode_at(0); e.keycode = (z.to_upper().unicode_at(0)) as Key; e.physical_keycode = e.keycode; root.push_input(e); var f := e.duplicate(); f.pressed = false; root.push_input(f); await b.bilder(1)
func knopf(k: JoyButton) -> void: var e := InputEventJoypadButton.new(); e.button_index = k; e.pressed = true; e.pressure = 1.0; root.push_input(e); var f := e.duplicate(); f.pressed = false; root.push_input(f); await b.bilder(1)
