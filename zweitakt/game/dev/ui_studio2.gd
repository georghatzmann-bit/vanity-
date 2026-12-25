extends "res://dev/ui_studio.gd"
## Bilder von Werkstatt, Haendler, Handy, Rathaus und Lobby. Aufruf wie ui_studio.gd:
## tools/run.sh 1920x1080 --script res://dev/ui_studio2.gd -- --out=/pfad/ --nur=garage0,garage1,... (garage0-9, dealer0-3, handy0-7, rathaus0-1, lobby0-9, netz0-2)
## Dazu: --skala=1.3 (grosse Schrift), --schnell (halbe 3D-Aufloesung, ohne SSR: Aufbau pruefen), --hoch (Endbild)
var _s: Control
## Wartet Bilder statt Sekunden: mit Software-Grafik dauert ein 3D-Bild mehrere Sekunden
func knips(n: String, s := 1.1) -> void:
	if b.ui.oberster() and b.ui.oberster().get("raum"): var ra: Node3D = b.ui.oberster().raum; if ra.schau: ra.schau._setze(1.0); ra.schau._versatz = ra.versatz
	await b.warte(minf(s, .8)); await b.bilder(3); root.disable_3d = false; await b.bilder(3 if a.has("schnell") else 8); await RenderingServer.frame_post_draw; var t := Time.get_ticks_msec(); await b.bilder(1); print("%s  %d ms/Bild" % [n, Time.get_ticks_msec() - t]); root.get_texture().get_image().save_png(out + n + ".png"); root.disable_3d = true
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
## garage0 so wie es aufgeht, 1 Motor, 2 Auspuff mit Vorschau, 3 Raeder, 4 Aussehen, 5 Lack, 6 Fuer Profis, 7 Reparieren, 8 Pruefstand, 9 mitten im Einbau
func _voll(s: Control) -> void:
	await b.bilder(2); while not s._warte.is_empty(): await process_frame
	await b.bilder(2)
func b_garage(n: String) -> void:
	var c: Dictionary = b.g.state.bikes.s51; b.g.state.money = 1240; c.zustand = {kette = .31, reifen = .62, bremsen = .74}; var s := await _auf("garage"); var i := int(n.right(1))
	if i in [1, 2, 3, 4, 5, 6, 9]: s._gruppe_an(["", "motor", "auspuff", "raeder", "aussehen", "lack", "profi", "", "", "motor"][i]); await _voll(s)
	match i:
		1: s._karte_finden("zyl_70").knopf.grab_focus()
		2: s._karte_finden("aus_reso").knopf.grab_focus()
		4: s._klappe("verkleidung"); await _voll(s); s._karte_finden("vkl_cockpit").knopf.grab_focus()
		5: s._probier("colors", "lack", "#1f4f9c"); s._probier("colors", "finish", "metallic"); s._lack_kasse()
		6: s._klappe("einstellen"); await _voll(s)
		7, 8: s._reiter.setze(i - 6)
		9: s._karte_finden("zyl_70").knopf.pressed.emit(); await b.bilder(2)
	await knips(n, 2.6); await _zu()

func b_dealer(n: String) -> void:
	b.g.state.money = 3300; var i := int(n.right(1)); if i in [2, 3] and not b.g.state.bikes.has("schwalbe"): b.eco.moped_kaufen("schwalbe", {}, 0)
	var s := await _auf("dealer"); if i > 0: s._reiter.setze(i); await b.bilder(3)
	await knips(n); await _zu()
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
	await _los(); _grund(true); b.ui.im_spiel = i in [7, 9]; var s: Control = b.ui.oeffne("lobby", {}); _s = s; await b.bilder(6); s._name.text = "Schorsch"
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
	b.g.state.money = 3300; if i >= 2: s.open(); await b.warte(1.0); for k in 200: if not s.fertig(): await b.warte(.1)
	var x := await _auf("garage" if i < 2 else "dealer"); await b.bilder(6); if i == 1: x._gruppe_an("motor"); await _voll(x); x._karte_finden("zyl_70").knopf.grab_focus(); await b.bilder(4)
	if i == 3: x._zeige("s51"); await b.bilder(3)
	_grund(false); if x.raum.kam: x.raum.kam.global_transform = x.raum._kz
	await knips(n); await _zu()
