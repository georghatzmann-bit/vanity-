extends "res://dev/ui_studio.gd"
## Bilder von Werkstatt, Haendler, Handy, Rathaus und Lobby. Aufruf wie ui_studio.gd:
## tools/run.sh 1920x1080 --script res://dev/ui_studio2.gd -- --out=/pfad/ --nur=garage0,garage1,... (garage0-9, dealer0-3, handy0-7, rathaus0-1, lobby0-1)
## Dazu: --schnell (halbe 3D-Aufloesung, ohne SSR: Aufbau pruefen), --hoch (Endbild)
var _s: Control
## Wartet Bilder statt Sekunden: mit Software-Grafik dauert ein 3D-Bild mehrere Sekunden
func knips(n: String, s := 1.1) -> void:
	if b.ui.oberster() and b.ui.oberster().get("raum"): var ra: Node3D = b.ui.oberster().raum; if ra.schau: ra.schau._setze(1.0); ra.schau._versatz = ra.versatz
	await b.warte(minf(s, .8)); await b.bilder(3); root.disable_3d = false; await b.bilder(3 if a.has("schnell") else 8); await RenderingServer.frame_post_draw; var t := Time.get_ticks_msec(); await b.bilder(1); print("%s  %d ms/Bild" % [n, Time.get_ticks_msec() - t]); root.get_texture().get_image().save_png(out + n + ".png"); root.disable_3d = true
func _grund(an: bool) -> void: for c in root.get_children(): if c is CanvasLayer and c.layer == 1: c.visible = an
func _los() -> void:
	root.disable_3d = true
	if not a.has("hoch"): b.g.settings.preset = "mittel"; root.scaling_3d_scale = .6 if a.has("schnell") else 1.0
	if not b.ui.im_spiel: b.ui.start_game(); await b.bilder(3)
	if b.ui.hud._hilfe: b.ui.hud._hilfe.queue_free(); b.ui.hud._hilfe = null
	b.ui.meldungen.leeren()
func _auf(n: String, d := {}) -> Control: await _los(); _grund(n in ["handy", "rathaus", "lobby"]); _s = b.ui.oeffne(n, d); await b.bilder(6); return _s
func _zu() -> void: b.ui.schliesse_alle(); await b.warte(.4)
func b_garage(n: String) -> void:
	var c: Dictionary = b.g.state.bikes.s51; b.g.state.money = 1240; c.zustand = {kette = .31, reifen = .62, kerze = .12, bremsen = .78}; var s := await _auf("garage"); var i := int(n.right(1))
	match i:
		1: s._slot_auf("auspuff"); await b.bilder(4); s._finde("t:" + str(s._passende("auspuff")[4].id)).grab_focus()
		2, 3, 4, 5, 6, 7, 8: s._reiter.setze(i - 1); await b.bilder(3); if i == 3: s._probier("colors", "lack", "#1f4f9c"); s._probier("colors", "finish", "metallic"); s._lack_kasse(); s._finde("b:lack").grab_focus()
		9: s._slot_auf("zylinder"); await b.bilder(3); s._einbau(s._passende("zylinder")[2].id, ""); await b.bilder(4); if s._sch: s._sch._m = .7
	if i == 4: s._finde("kz").grab_focus()
	if i == 9 and s._sch: s._sch.set_process(false); s._sch._da = 1.0; s._sch.queue_redraw()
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
func b_lobby(n: String) -> void:
	var x: Node = load("res://dev/test_ui2.gd").Netz.new(); root.add_child(x); var s := await _auf("lobby"); if n.ends_with("1"): await s._host(); s._modus = "rennen"; s._baue()
	await b.bilder(3); await knips(n); await _zu(); x.free()
## In der echten Umgebung: Spaetschicht-Keller und Verkaufshalle (laedt Himmel und Wahrzeichen dazu). Einzeln aufrufen: --nur=welt0 (Werkstatt Ueberblick) welt1 (Zylinder) welt2 (Haendler)
func b_welt(n: String) -> void:
	var i := int(n.right(1)); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"] if i < 2 else ["sky", "landmarks"]); b.g.world = w; b.ev.time_changed.emit(15.0); var pf := "res://scripts/shop/%s.gd" % ("spaetschicht" if i < 2 else "showroom"); var s: Node3D = load(pf).new(); w.add_child(s); await s.build(w); w.sys["spaetschicht" if i < 2 else "showroom"] = s
	b.g.state.money = 3300; if i >= 2: s.open(); await b.warte(1.0); for k in 200: if not s.fertig(): await b.warte(.1)
	var x := await _auf("garage" if i < 2 else "dealer"); await b.bilder(6); if i == 1: x._slot_auf("zylinder"); await b.bilder(4)
	if i == 3: x._zeige("s51"); await b.bilder(3)
	_grund(false); if x.raum.kam: x.raum.kam.global_transform = x.raum._kz
	await knips(n); await _zu()
