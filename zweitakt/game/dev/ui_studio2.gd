extends "res://dev/ui_studio.gd"
## Bilder von Werkstatt, Haendler, Handy, Rathaus und Lobby. Aufruf wie ui_studio.gd:
## tools/run.sh 1920x1080 --script res://dev/ui_studio2.gd -- --out=/pfad/ --nur=garage0,garage1,... (garage0-9, dealer0-3, handy0-7, bestell0-9, rathaus0-1, lobby0-9, netz0-2)
## Dazu: --skala=1.3 (grosse Schrift), --schnell (halbe 3D-Aufloesung, ohne SSR: Aufbau pruefen), --hoch (Endbild), --flach (ohne 3D, fuer Lobby, Handy, Rathaus: in Sekunden fertig)
var _s: Control
## Wartet Bilder statt Sekunden: mit Software-Grafik dauert ein 3D-Bild mehrere Sekunden
func knips(n: String, s := 1.1) -> void:
	if b.ui.oberster() and b.ui.oberster().get("raum"): var ra: Node3D = b.ui.oberster().raum; if ra.schau: ra.schau._setze(1.0); ra.schau._versatz = ra.versatz
	await b.warte(minf(s, .8)); await b.bilder(3); root.disable_3d = a.has("flach"); await b.bilder(3 if a.has("schnell") or a.has("flach") else 8); await RenderingServer.frame_post_draw; var t := Time.get_ticks_msec(); await b.bilder(1); print("%s  %d ms/Bild" % [n, Time.get_ticks_msec() - t]); root.get_texture().get_image().save_png(out + n + ".png"); root.disable_3d = true
func _grund(an: bool) -> void: for c in root.get_children(): if c is CanvasLayer and c.layer == 1: c.visible = an
func _los() -> void:
	root.disable_3d = true
	if not a.has("hoch"): b.g.settings.preset = "mittel"; root.scaling_3d_scale = .6 if a.has("schnell") else 1.0
	if a.has("skala"): b.g.settings.ui_skala = float(a.skala); load("res://scripts/ui/einstellungen.gd").skala(self)
	if not b.ui.im_spiel: b.ui.start_game(); await b.bilder(3)
	b.g.settings.gelernt = b.ui.hud.tipps.TEXT.keys(); b.ui.hud.tipps.neu_start(false)
	b.ui.meldungen.leeren()
func _auf(n: String, d := {}) -> Control: await _los(); _grund(n in ["handy", "rathaus", "lobby"]); _s = b.ui.oeffne(n, d); await b.bilder(6); return _s
func _zu() -> void: b.ui.schliesse_alle(); await b.warte(.4)
func _voll(s: Control) -> void:
	await b.bilder(2); while not s._warte.is_empty(): await process_frame
	await b.bilder(2)
## Werkstatt und Laden (0.2.2). garage0-9 mit der S51, garagee0-9 mit dem E Ride, garagej0-9 mit der Jetforce:
## 0 Werkstatt Anfang, 1 Laden: Teil mit "braucht zuerst" oder "bringt nichts", 2 Werkstatt: Teil aus dem Regal, 3 Laden Anfang, 4 Suche, 5 Lack, 6 Feineinstellung, 7 Pflege, 8 Pruefstand, 9 Laden: Teil, das sich lohnt
const GARAGE := {s51 = ["zyl_70", "auspuff", "aus_reso", "auspuff", "aus_sport"], eride = ["er_kra_44", "raeder", "", "akku", ""], jet = ["jt_zyl_70", "auspuff", "jt_aus_street", "getriebe", "jt_var_sport"]}
func b_garagee(n: String) -> void: await b_garage(n, "eride")
func b_garagej(n: String) -> void: await b_garage(n, "jet")
func b_garage(n: String, m := "s51") -> void:
	var g: Node = b.g; if not g.state.bikes.has(m): g.state.bikes[m] = g.stock_config(m); g.state.owned[m] = {}
	var i := int(n.right(1)); var q: Array = GARAGE[m]; g.state.money = 740; g.state.current = m; var c: Dictionary = g.state.bikes[m]; if q[2] != "": g.state.owned[m][q[2]] = true
	if i == 7: c.zustand = {kette = .31, reifen = .62, bremsen = .74, riemen = .4}
	var Raum: GDScript = load("res://scripts/ui/raum3d.gd"); Raum._merke(Raum._datei(m))
	for id: String in q:
		for p: String in Raum._dateien(m, str(g.part(id).get("slot", "")), id): Raum._teile_da[p] = load(p)          # Software-Grafik haengt sich beim Laden im Nebenfaden manchmal auf: hier vorher laden
	var s := await _auf("garage", {moped = m, seite = {1: "Laden", 3: "Laden", 4: "Laden", 7: "Pflege", 8: "Prüfstand", 9: "Laden"}.get(i, "Werkstatt")}); var U: GDScript = load("res://scripts/ui/umbau.gd")
	match i:
		1: s._zum_teil(q[0])
		2: s._gruppe_an(q[1]); if q[2] != "": s._platz_an(U.teil(q[2]).slot); await _voll(s); s._finde("t:" + q[2]).grab_focus()
		4: s._such.text = {s51 = "auspuff", eride = "kette", jet = "vario"}[m]; s._suche(s._such.text)
		5: s._gruppe_an("lack"); s._platz_an("farbe"); await _voll(s); s._bereich_an("lack"); s._probier("colors", "lack", "#1f4f9c"); s._probier("colors", "finish", "metallic")
		6: s._gruppe_an("profi")
		9: s._gruppe_an(q[3]); await _voll(s); if s.offen == "" and not s._ware(s._slots()[0]).is_empty(): s._platz_an(s._slots()[0]); await _voll(s)
	if i == 9: var l: Array = s._ware(s.offen); if not l.is_empty(): s._finde("t:" + (q[4] if q[4] in l else l[0])).grab_focus()
	await _voll(s); var t := Time.get_ticks_msec(); while not s.ruhig() and Time.get_ticks_msec() - t < 90000: await process_frame
	while s._rtask >= 0 and Time.get_ticks_msec() - t < 120000: await process_frame
	await knips(n, 1.6); await _zu(); g.state.current = "s51"

## Online vor dem Start (0.2.3): haus0 Karte Anfang, haus1 ein Haus gewaehlt, figur0 Looks, figur1 Helm, figur2 Kleidung, figur3 Gesicht
func b_haus(n: String) -> void:
	var s := await _auf("hauswahl"); while s._warte: await process_frame
	if n.right(1) == "1": s.blaettern(1); s._zoom = s._zz; s._mitte = s._wahl.pos
	await b.warte(.5); await knips(n, .6); await _zu()
func b_figur(n: String) -> void:
	b.g.state.erase("figur"); var i := int(n.right(1)); var s := await _auf("figur"); if i > 0: s._look(load("res://scripts/bike/rider.gd").LOOKS[i]); s._reiter.setze(i)
	s.raum.schau._setze(1.0); await knips(n, 1.2); await _zu()
## Motorteile einzeln (0.2.3): bau0 Laden 70er Zylinder (sagt, was noch dazu muss), bau1 70er im Regal, bau2 Startseite unfertig (Zylinder drin, Kolben und Kopf fehlen), bau3 unfertig, alles im Regal, bau4 Laden Satz mit Kolben, bau5 Motorplaetze unfertig, bau6 kein Geld, bau7 Zylinder heute nicht im Laden, bau8 Prüfstand unfertig
func b_bau(n: String) -> void:
	var g: Node = b.g; var i := int(n.right(1)); g.state.current = "s51"; g.state.money = 12 if i == 6 else 640; g.state.bikes.s51 = g.stock_config("s51"); g.state.owned.s51 = {}; g.state.erase("bestellung"); g.state.lager = {tag = load("res://scripts/law/zulassung.gd").tag(), weg = {zyl_70 = 99 if i == 7 else -9, kol_stock_45 = -9}}
	var U: GDScript = load("res://scripts/ui/umbau.gd"); var Raum: GDScript = load("res://scripts/ui/raum3d.gd"); Raum._merke(Raum._datei("s51")); for id: String in ["zyl_70", "zyl_125gp", "kol_stock_45", "kpf_stock_45"]: for p: String in Raum._dateien("s51", str(g.part(id).get("slot", "")), id): Raum._teile_da[p] = load(p)
	if i in [1, 2, 3, 5, 6, 8]: g.state.owned.s51.zyl_70 = true
	var s := await _auf("garage", {moped = "s51", seite = "Laden" if i in [0, 4, 7] else "Prüfstand" if i == 8 else "Werkstatt"})
	if i in [2, 3, 5, 6, 8]: U.baue_ein(s.eco, "s51", ["zyl_70"])
	if i == 3: g.state.owned.s51.kol_stock_45 = true; g.state.owned.s51.kpf_stock_45 = true
	if i in [2, 3, 5, 6, 8]: s._alles_neu()
	match i:
		0, 7: s._zum_teil("zyl_70")
		1: s._gruppe_an("motor"); s._platz_an("zylinder"); await _voll(s); s._finde("t:zyl_70").grab_focus()
		4: s._zum_teil("zyl_125gp")
		5: s._gruppe_an("motor")
	await _voll(s); var t := Time.get_ticks_msec(); while not s.ruhig() and Time.get_ticks_msec() - t < 90000: await process_frame
	await knips(n, 1.6); await _zu()

## Kaputt, bestellen, auspacken, anbauen, pflegen: bestell0 Pflege mit kaputter Kupplung, 1 unterwegs, 2 Paket da, 3 anbauen, 4 Kette ueberfaellig, 5 Laden: Teil nur auf Bestellung, 6 Laden: Pflege und Ersatzteile, 7 Handy Startseite, 8 Handy Teile, 9 Handy: Paket da
func b_bestell(n: String) -> void:
	var g: Node = b.g; var i := int(n.right(1)); g.state.current = "s51"; g.state.money = 340; g.state.hour = 17.4; g.state.bikes.s51 = g.stock_config("s51"); g.state.owned.s51 = {}; g.state.erase("bestellung"); var Ver: GDScript = load("res://scripts/bike/verschleiss.gd"); var c: Dictionary = g.state.bikes.s51
	var v: Node = Ver.new(); v.stumm = true; v.process_mode = Node.PROCESS_MODE_DISABLED; root.add_child(v); v._binde(c); v.queue_free(); var best: Node = (load("res://scripts/career/bestellung.gd") as GDScript).hol()
	for d: String in ["kupplung_belag", "platt_h"]: c.pannen.liste.append({id = d, stufe = 2, rest = 0.0, start = 10.0, flick = 0}); c.zustand[Ver.def(d).slot] = .1
	c.zustand.merge({daempfer = .5, lenker = .5, rahmen = .4}, true); for k: String in c.pannen.pflege: c.pannen.pflege[k] = {kette = 1.4, filter = .95}.get(k, .3)
	var w := {art = "ersatz", moped = "s51", slot = "kupplung", guete = "normal"}; if i in [1, 2, 9]: best.bestelle(w); best.weiter(70.0)
	if i in [2, 9]: for q in 700: best.weiter(1.0)
	if i == 3: c.pannen.ersatz = {kupplung = 1}
	if i >= 7:
		var h := await _auf("handy", {app = "" if i == 7 else "teile"}); await b.bilder(4); if i == 8: h._finde("t:s51:kupplung").grab_focus(); await b.bilder(4)
	else:
		var Raum: GDScript = load("res://scripts/ui/raum3d.gd"); Raum._merke(Raum._datei("s51")); if i == 5: g.state.lager = {tag = load("res://scripts/law/zulassung.gd").tag(), weg = {zyl_70 = 99}}; g.state.money = 700
		var s := await _auf("garage", {moped = "s51", seite = "Laden" if i in [5, 6] else "Pflege"}); await _voll(s); if i == 6: s._ersatz_laden("kupplung"); await _voll(s)
		if i == 5: s._zum_teil("zyl_70")
		elif i < 5: s._finde("p:kette" if i == 4 else "z:kupplung").grab_focus()
		await _voll(s); var t := Time.get_ticks_msec(); while not s.ruhig() and Time.get_ticks_msec() - t < 60000: await process_frame
	await knips(n, 1.6); await _zu()
func b_dealer(n: String) -> void:
	b.g.state.money = 3300; var i := int(n.right(1)); if i in [2, 3] and not b.g.state.bikes.has("schwalbe"): b.eco.moped_kaufen("schwalbe", {}, 0)
	var s := await _auf("dealer"); if i > 0: s._reiter.setze(i); await b.bilder(3)
	await knips(n); await _zu()
func b_korb(n: String) -> void:                                        ## korb0 Warenkorb, korb1 ein Teil darin
	b.g.state.bikes.s51 = b.g.stock_config("s51"); b.g.state.owned.s51 = {}; b.g.state.current = "s51"; b.g.state.money = 900; b.g.state.erase("bestellung"); b.g.state.korb = {s51 = ["zyl_60", "ver_19", "aus_sport"].filter(func(i: String) -> bool: return not b.g.part(i).is_empty())}
	var Raum: GDScript = load("res://scripts/ui/raum3d.gd"); Raum._merke(Raum._datei("s51")); var s := await _auf("garage", {moped = "s51", seite = "Laden"}); await _voll(s); if n != "korb0": s._gruppe_an("korb"); await _voll(s); s._finde("korb" if n == "korb1" else "k:ver_19").grab_focus(); await _voll(s)
	await b.bilder(4); await knips(n); await _zu()
func b_handy(n: String) -> void:
	b.g.state.money = 2140; b.g.state.hour = 17.4; var i := int(n.right(1)); if i == 7: b.j.spaet.entdecken(); b.j.spaet.gib("toni", 60)
	if i == 5: b.j.konto.buche(84, "Döner ausgeliefert", "fahrt"); b.j.konto.buche(-45, "Leergeräumter Original-Auspuff", "laden"); b.j.konto.buche(12, "Trinkgeld", "trinkgeld"); b.j.konto.buche(130, "Kunde: Mofa wieder flott", "kunden"); b.j.konto.buche(-59, "Kleines Kennzeichen", "laden")
	var s := await _auf("handy", {app = ["", "jobs", "markt", "karte", "nachrichten", "konto", "mopeds", "crew", "kunden", "markt"][i]}); if i == 9: s._reiter.setze(1)
	await b.bilder(4); await knips(n); await _zu()
func b_rathaus(n: String) -> void: var s := await _auf("rathaus"); s._reiter.setze(int(n.right(1))); await b.bilder(3); await knips(n); await _zu()
func _zettel() -> String: return "K7Q-M3X"
## lobby0 Anfang mit Fund, 1 Runde (Gastgeber, Menue), 2 Regeln, 3 alle Regeln, 4 Verbinden, 5 Fehler, 6 Mehr, 7 Rennen und Spiele, 8 Anfang ganz leer, 9 Runde als Mitfahrer im Spiel
func b_lobby(n: String) -> void:
	var x: Node = load("res://dev/test_ui2.gd").Netz.new(); root.add_child(x); var i := int(n.right(1)); if i == 8: x.freunde.l = []; x.set_meta("leer", 1)
	if i == 1: x.n = 3
	await _los(); _grund(true); b.g.state.angebot_022 = true; b.g.state.angebot_025 = true; b.ui.im_spiel = i in [7, 9]; var s: Control = b.ui.oeffne("lobby", {}); _s = s; await b.bilder(6); s._name.text = "Schorsch"
	match i:
		0: s.ablage = _zettel; s._fund_suchen(true)
		1, 2, 3, 7: await s._host(); s._mehr_auf = i == 3; s._modus = "rennen"; s._reiter.setze({1: 0, 2: 1, 3: 1, 7: 2}[i]); s._baue()
		4: x.haengt = true; s._join("K7QM3X", "Max"); await b.warte(1.4)
		5: s.seite = "fehler"; s._ziel_code = "K7QM3X"; s._fehler = "Unter diesem Code läuft gerade keine Runde. Stimmt der Code noch?"; s._baue()
		6: s.seite = "mehr"; s._baue()
		9: x._auf(false); x.players[1].ich = false; x.players[3].ich = true; x.ich = 3; s._baue()
	if i == 8: s._code.setze("K7Q"); s._code.grab_focus(); s._code.edit()
	await b.bilder(3); b.ui.meldungen.leeren(); await knips(n); if i == 4: x.haengt = false; await b.warte(1.0)
	b.ui.im_spiel = true; await _zu(); x.free()
## netz0 Tafel (Tab), 1 Freundeskarte, 2 schwache Leitung und Chat
func b_netz(n: String) -> void:
	await _los(); _grund(true); var x: Node = load("res://dev/test_ui2.gd").Netz.new(); root.add_child(x); x.n = 5; x._auf(false); x.players[1].ich = false; x.players[3].ich = true; x.ich = 3; b.g.in_menu = false; var z: CanvasLayer = load("res://scripts/net/anzeige.gd").new(); z.net = x; root.add_child(z); await b.bilder(3); z.karte_t = 99.0; z._seit = 20.0
	match int(n.right(1)):
		0: z.tafel = true
		1: x.freunde.k = {nr = 2, name = "Mia", farbe = Color.SKY_BLUE, fragt = true, t = 14.0}
		2: x.players[3].ping = 400; z._schwach = 5.0; x.chat_neu.emit(2, "Warte auf mich!")
	await b.warte(1.2); await knips(n); z.free(); x.free()
## In der echten Umgebung: Spaetschicht-Keller und Verkaufshalle (laedt Himmel und Wahrzeichen dazu). Einzeln aufrufen: --nur=welt0 (Werkstatt Ueberblick) welt1 (Zylinder) welt2 (Haendler)
func b_welt(n: String) -> void:
	var i := int(n.right(1)); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"] if i < 2 else ["sky", "landmarks"]); b.g.world = w; b.ev.time_changed.emit(15.0); var pf := "res://scripts/shop/%s.gd" % ("spaetschicht" if i < 2 else "showroom"); var s: Node3D = load(pf).new(); w.add_child(s); await s.build(w); w.sys["spaetschicht" if i < 2 else "showroom"] = s
	b.g.state.money = 3300; if i >= 2: s.open(); await b.warte(1.0); for k in 1200: if not s.fertig(): await b.warte(.1)          # 13 Mopeds im Hintergrund backen: auf einem vollen Rechner bis zwei Minuten
	var x := await _auf("garage" if i < 2 else "dealer"); await b.bilder(6); if i == 1: x._gruppe_an("motor"); await _voll(x); x._karte_finden("zyl_70").knopf.grab_focus(); await b.bilder(4)
	if i == 3: x._zeige("s51"); await b.bilder(3)
	if i >= 2: for k in 300: if not is_instance_valid(s._vorschau): await b.warte(.1)          # erst knipsen, wenn das Moped auf dem Podest steht
	_grund(false); if x.raum.kam: x.raum.kam.global_transform = x.raum._kz
	await knips(n); await _zu()
