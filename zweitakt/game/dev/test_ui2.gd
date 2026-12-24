extends "res://dev/test_ui.gd"
## Pruefstand fuer Werkstatt, Haendler, Handy, Rathaus und Lobby: jede Unterseite in sechs Fenstergroessen, dazu die Ablaeufe (kaufen, einbauen, lackieren, reparieren, anmelden ...).
## Aufruf: cd game && nice -n 10 godot --headless --path . --script res://dev/test_ui2.gd [-- --laut] [--nur=garage,handy] [--kurz]
var nur := []
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); for s in OS.get_cmdline_user_args(): if s.begins_with("--nur="): nur = s.trim_prefix("--nur=").split(",")
	b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); await b.warte(1.0); await b.ui.show_menu(); await b.warte(.3); b.ui.start_game(); await b.warte(.5); b.g.state.money = 6000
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
func _t_garage(s: Control, n: String, w: bool) -> void:
	for i in s.SEITEN.size(): s._reiter.setze(i); await _seite(s, "%s %s" % [n, s.SEITEN[i]], w)
	s._reiter.setze(0); for g: Array in s._gruppen(): s._gruppe = g[0]; s._seite("Umbauen"); await _seite(s, "%s Gruppe %s" % [n, g[0]], w)
	if w: for g: Array in s._gruppen(): for sl: String in g[1]: s._slot_auf(sl); await b.bilder(2); await _seite(s, "%s Slot %s" % [n, sl], w); for p: Dictionary in s._passende(sl): s._teil_an(p.id); await process_frame; _lage(s, "%s Teil %s" % [n, p.id])
	s.zurueck(); s._reiter.setze(3); for c in s._ll.get_children(): if c is Button: c.grab_focus(); await _seite(s, "%s Look %s" % [n, c.titel], w)
	s._reiter.setze(1); for c in s._ll.get_children(): if c is Button: c.grab_focus(); await _seite(s, "%s Regler %s" % [n, c.titel], false)
func _ablauf_garage() -> void:
	var s: Control = b.ui.oeffne("garage", {}); await b.bilder(5); b.g.state.money = 3000; var kauf := ""
	for p: Dictionary in s._passende("auspuff"): if int(p.price) > 0 and s.eco.pruefe(p.id, "s51").ok and kauf == "": kauf = p.id
	s._slot_auf("auspuff"); s._einbau(kauf, ""); await b.bilder(3); ok("Schraub-Handlung offen", s._sch != null); ok("Geld abgebucht", int(b.g.state.money) == 3000 - int(b.g.part(kauf).price), str(b.g.state.money))
	for i in 3:
		s._sch._ziel = .5; s._sch._weit = .3; s._sch._druck(true); while s._sch and s._sch._m < .5 and s._sch._halt: await process_frame
		if s._sch: s._sch._druck(false)
		await b.warte(.6)
	ok("Teil eingebaut", str(b.g.state.bikes.s51.parts.auspuff) == kauf, str(b.g.state.bikes.s51.parts.auspuff)); ok("Schraub-Handlung zu", s._sch == null); ok("Teil gehoert mir", s.eco.besitzt(kauf))
	s._einbau(s._serienteil("auspuff"), ""); await b.bilder(3); s.zurueck(); await b.bilder(3); ok("Ueberspringen baut ein", str(b.g.state.bikes.s51.parts.auspuff) == s._serienteil("auspuff")); var g0 := int(b.g.state.money); s._einbau(kauf, "olaf"); await b.warte(3.2); ok("Olaf baut ein, kostet Lohn", str(b.g.state.bikes.s51.parts.auspuff) == kauf and int(b.g.state.money) < g0, str(g0 - int(b.g.state.money)))
	b.g.state.money = 3; var teuer := ""; for p: Dictionary in s._passende("zylinder"): if int(p.price) > 50: teuer = p.id; break
	s._einbau(teuer, ""); ok("Ohne Geld kein Kauf", s._sch == null and not s.eco.besitzt(teuer) and int(b.g.state.money) == 3); b.g.state.money = 3000
	s._reiter.setze(2); s._probier("colors", "lack", "#1f4f9c"); ok("Farbe erst nach Zahlung", str(b.g.state.bikes.s51.colors.lack) != "#1f4f9c"); s._lackieren(); ok("Lackiert", str(b.g.state.bikes.s51.colors.lack) == "#1f4f9c" and int(b.g.state.money) == 2960, str(b.g.state.money)); s._zufall(); ok("Zufalls-Look aendert", not s._vor.is_empty()); s._reiter.setze(3); ok("Verworfen beim Weitergehen", s._vor.is_empty())
	s._look_merken(0); s._schild_an("123 QXB", "versicherung", "gruen"); ok("Kennzeichen", str(b.g.state.bikes.s51.kennzeichen.text) == "123 QXB"); s._nummer(46); s._lackieren(); ok("Startnummer", str(b.g.state.bikes.s51.startnummer) == "46"); s._look_an(0); ok("Look geladen", str(b.g.state.bikes.s51.startnummer) == "" and str(b.g.state.bikes.s51.colors.lack) == "#1f4f9c")
	s._reiter.setze(1); s._tuning(1.0, b.g.catalog.tuning[0]); ok("Duese verstellt", float(b.g.state.bikes.s51.setup.duese) == 1.0); s._reiter.setze(5); s._lauf_an(); await b.warte(8.0); ok("Prueflauf fertig", s._lauf < 0.0 and b.g.state.bikes.s51.has("pruefung")); s._reiter.setze(6); s._auf_serie(b.g.catalog.bikes.s51.stock.keys()); ok("Alles Serie", b.g.state.bikes.s51.parts.hash() == b.g.catalog.bikes.s51.stock.hash() or s._drin("auspuff") == s._serienteil("auspuff"))
	b.g.state.bikes.s51.zustand = {kette = .2, reifen = .4}; s._reiter.setze(4); await b.bilder(3); s._reparieren("kette", "selbst", ""); await b.bilder(2); if s._sch: s.zurueck(); await b.bilder(2)
	ok("Kette repariert", float(b.g.state.bikes.s51.zustand.get("kette", 1.0)) > .9, str(b.g.state.bikes.s51.zustand)); s._alles_reparieren(false); await b.warte(4.6); ok("Alles repariert", float(b.g.state.bikes.s51.zustand.get("reifen", 1.0)) > .9)
	s._reiter.setze(7); await b.bilder(2); var l: Array = b.j.kunden.orders(); if not l.is_empty(): s._kunde_auf(l[0].id); await _seite(s, "Kundenauftrag", true); for i in 3: s._reiter.setze(i); await _seite(s, "Kunde Seite %d" % i, true)
	s.zurueck(); s.zurueck(); ok("Kunde verlassen", s.kunde == "")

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
class Netz extends Node:
	signal player_joined(nr: int)
	signal player_left(nr: int)
	signal geaendert
	const SCHNELL := ["Wheelie!", "Warte auf mich!", "Komm mit!", "Rennen?", "Nochmal!", "Haha!", "Polizei!", "Döner?"]
	var players := {}; var online := false; var gastgeber := false; var internet := "nein"; var ruf := []
	func _init() -> void: add_to_group("net")
	func host(_p := 0) -> bool: ruf.append("host"); _auf(true); return true
	func join(z: String) -> bool: ruf.append("join " + z); _auf(false); return true
	func _auf(g: bool) -> void: online = true; gastgeber = g; for i in 8: players[i + 1] = {name = ["Du", "Mia", "Kolbenfresser9000", "Jo", "Tom", "Lea", "Ben", "Ann-Sophie-Marie"][i], farbe = Color.from_hsv(i / 8.0, .5, 1), cfg = {}, ping = i * 30, ich = i == 0, gastgeber = i == 0, knoten = null}
	func leave() -> void: online = false; players = {}; geaendert.emit()
	func codes() -> Array: return [{name = "Internet", code = "K7M2-PX4Q-9A3B", text = "Für alle, egal wo sie sind"}, {name = "WLAN / LAN", code = "7TT2-PX4Q-9A3B", text = "Für alle im selben Netz"}, {name = "VPN", code = "9TT2-PX4Q-9A3B", text = "Radmin VPN oder Hamachi"}]
	func get_lan_games() -> Array: return [{name = "Mias Spiel", ip = "192.168.0.5", port = 24555, code = "K7M2", n = 2, max = 8, modus = "Freie Fahrt", passt = true}, {name = "Altes Spiel", ip = "192.168.0.6", port = 24555, code = "K7M3", n = 8, max = 8, modus = "Rennen", passt = false}]
	func modi() -> Array: return [{id = "frei", name = "Freie Fahrt", text = ""}, {id = "rennen", name = "Rennen", text = ""}, {id = "wheelie", name = "Wheelie-Battle", text = "Der längste Wheelie in 3 Minuten gewinnt."}, {id = "fangen", name = "Fangen", text = "Der Fänger muss andere berühren. Wer am kürzesten Fänger war, gewinnt."}]
	func starte_modus(a: String, k := "") -> bool: ruf.append("modus %s %s" % [a, k]); return true
	func beende_modus() -> void: ruf.append("ende")
	func spielt() -> bool: return false
	func schnell(i: int) -> void: ruf.append("schnell %d" % i)
func _t_lobby(s: Control, n: String, w: bool) -> void:
	await _seite(s, n + " ohne Netz", w); b.ui.schliesse_alle(); await b.bilder(3); var x := Netz.new(); root.add_child(x); s = b.ui.oeffne("lobby", {}); await b.bilder(3); await _seite(s, n + " mit Liste", w); await s._host(); await b.bilder(3); await _seite(s, n + " verbunden", w); s._modus = "rennen"; s._baue(); await _seite(s, n + " Rennen", w); x.gastgeber = false; s._baue(); await _seite(s, n + " Mitfahrer", w); b.ui.schliesse_alle(); await b.bilder(2); x.free()
func _ablauf_lobby() -> void:
	var alt := str(b.g.settings.get("name", "Fahrer")); var x := Netz.new(); root.add_child(x); var s: Control = b.ui.oeffne("lobby", {}); await b.bilder(4); s._name.text = "Testfahrer"; var c: String = load("res://scripts/net/code.gd").mache("192.168.0.5", 24555); s._code.text = c; s._code.text_changed.emit(c); ok("Beitreten frei bei gueltigem Code", not s._beitritt.disabled); s._code.text = "quatsch"; s._code.text_changed.emit("quatsch"); ok("Beitreten gesperrt bei Quatsch", s._beitritt.disabled)
	await s._join(c); await b.bilder(3); ok("beigetreten", x.ruf == ["join " + c] and s._an(), str(x.ruf)); x.gastgeber = true; s._modus = "rennen"; s._kurs = "nord"; s._baue(); await b.bilder(2); s._starte(); await b.bilder(3); ok("Rennen gestartet", x.ruf.back() == "modus rennen nord", str(x.ruf)); ok("Name gemerkt", b.g.settings.name == "Testfahrer"); b.g.settings.name = alt if alt != "" else "Fahrer"; b.g.save_settings(); x.free()
