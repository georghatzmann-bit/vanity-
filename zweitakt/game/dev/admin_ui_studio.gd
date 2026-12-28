extends SceneTree
## Bilder vom Admin-Pult, vom Admin-Code und von den Tafeln, ueber einem Spielbild. tools/run.sh 1920x1080 --script res://dev/admin_ui_studio.gd -- --out=/pfad/ --grund=/bild.png [--nur=pult,pult2,...] [--breit=960]
## Eine Szene = eine Funktion s_name. Kern ist die Attrappe (dev/admin_attrappe.gd)
var b: RefCounted; var a := {}; var out := ""; var ad: Node; var s: Control
const LEUTE := [{nr = 1, name = "Max", ich = true, admin = true}, {nr = 2, name = "Mia", ich = false, admin = false, farbe = Color("#4aa3ff")}, {nr = 3, name = "Fabian", ich = false, admin = true, farbe = Color("#ff8a3a")}, {nr = 4, name = "Mert", ich = false, admin = false, farbe = Color("#7fe06a")}]
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for q in OS.get_cmdline_user_args(): var kv := q.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = a.get("out", "/tmp/"); b = load("res://dev/ui_buehne.gd").new(self); var l := CanvasLayer.new(); l.layer = 1; root.add_child(l); var r := TextureRect.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.texture = ImageTexture.create_from_image(Image.load_from_file(a.get("grund", "res://dev/ui/hintergrund.png"))); l.add_child(r); root.disable_3d = true
	ad = load("res://dev/admin_attrappe.gd").new(); ad.leute = LEUTE.duplicate(true); root.add_child(ad); b.ui.start_game(); _tafel(); b.g.settings.gelernt = b.ui.hud.tipps.TEXT.keys(); b.ui.hud.tipps.neu_start(false); b.p.st.speed = 13.0; b.p.st.rpm = 5000.0; b.p.st.gear = 3; b.p.st.rpm_max = 7200.0; await b.bilder(3)
	var alle: Array = get_method_list().map(func(m: Dictionary) -> String: return m.name).filter(func(n: String) -> bool: return n.begins_with("s_")).map(func(n: String) -> String: return n.trim_prefix("s_"))
	for n: String in (Array(str(a.nur).split(",")) if a.has("nur") else alle): await call("s_" + n); b.ui.schliesse_alle(); ad.stopp(); ad.show = {}; await b.warte(.3)
	b.zurueck(); quit()
func bild(n: String) -> void:
	await RenderingServer.frame_post_draw; var i := root.get_texture().get_image(); var w := int(a.get("breit", "0")); if w > 0: i.resize(w, i.get_height() * w / i.get_width(), Image.INTERPOLATE_LANCZOS)
	i.save_jpg(out + n + ".jpg", .9); print("[1] ", n)
func pult() -> Control: s = b.ui.oeffne("admin_panel"); await b.warte(.5); return s
func s_pult() -> void: await pult(); await bild("pult")
func s_pult2() -> void: load("res://scripts/ui/admin_panel.gd").seite = 1; await pult(); await bild("pult2"); load("res://scripts/ui/admin_panel.gd").seite = 0
func s_lauf() -> void:
	await pult(); s.setze_ziel(2); ad.befehl("disco"); ad.befehl("geld_mal", 0, 5); ad.befehl("riesig", 2); ad.befehl("kaefig", 4); ad.befehl("wetter", 0, "gewitter"); await b.warte(.3); s._tasten.rakete.grab_focus(); s._klick(s._tasten.rakete, null); await b.warte(.12); await bild("lauf1"); await b.warte(.8); s._tasten.wetter.grab_focus(); await b.warte(.3); await bild("lauf2")
func s_fehler() -> void: await pult(); s._tasten.kick.grab_focus(); s._klick(s._tasten.kick, null); ad.grund = "Zu schnell, warte kurz."; s._klick(s._tasten.ballon, null); await b.warte(.3); await bild("fehler")
func s_wahl() -> void: await pult(); s.wahl.aus = {umwerfen = true, boellerregen = true}; s.auswahl = true; s._geaendert(); await b.warte(.3); await bild("wahl"); s.wahl.aus = {}
func s_show() -> void: await pult(); ad.show = {phase = "vorlauf", rest = 42.0, naechstes = 0.0, minuten = 10.0}; ad.geaendert.emit(); await b.warte(.3); await bild("show1"); ad.show = {phase = "an", rest = 504.0, naechstes = 12.0, minuten = 10.0}; ad.geaendert.emit(); await b.warte(2.6); await bild("show2")
func s_kick() -> void: await pult(); s.setze_ziel(3); s._klick(s._tasten.kick, null); await b.warte(.4); await bild("kick"); b.ui._dialog_weg()
func s_voll() -> void:
	for i in range(5, 9): ad.leute.append({nr = i, name = ["Najib", "Yusuf", "Ein sehr langer Name", "Lena"][i - 5], ich = false, admin = false, farbe = Color.from_hsv(i * .13, .6, 1.0)})
	await pult(); await bild("voll"); ad.leute = LEUTE.duplicate(true)
## Solange ui.gd die Tafeln noch nicht selbst anlegt, tut es die Buehne
func _tafel() -> void:
	if get_first_node_in_group("admin_tafel"): return
	var t: Control = load("res://scripts/ui/admin_tafel.gd").new(); t.ui = b.ui; b.ui.meldungen.get_parent().add_child(t); t.get_parent().move_child(t, b.ui.meldungen.get_index() + 1)
func s_code() -> void:
	ad.frei = false; s = b.ui.oeffne("admin_code"); await b.warte(.5); s._feld.text = "ABCDE-FGHJK"; await b.warte(.1); s._pruefe(); await b.warte(.3); await bild("code_falsch")
	s._feld.text = ad.PROBE; s._pruefe(); await b.warte(.4); await bild("code_frei"); ad.frei = true
func zeig(id: String, ziel := 0, wert: Variant = null, sek := 0.0) -> void: ad.befehl_da.emit(id, {id = id, ziel = ziel, wert = wert, sek = sek, von = 1, same = 1, ort = Vector3.ZERO})
## Verlauf einer Ansage: vier Augenblicke
func reihe(n: String, zeiten: Array, titel := "") -> void:
	for i in zeiten.size(): await bis(float(zeiten[i]), titel); await bild("%s_%d" % [n, i])
## Wartet nach der Uhr der Ansage: der Rechner malt langsam, die Tafel zaehlt hoechstens 0,1 s je Bild
func bis(t: float, titel := "") -> void:
	var ba: Control = get_first_node_in_group("admin_tafel").band; var ms := Time.get_ticks_msec()
	while Time.get_ticks_msec() - ms < 9000 and (ba.d.is_empty() or titel != "" and ba.d.titel != titel or ba.t < t): await process_frame
func s_start() -> void: ad.show = {phase = "vorlauf", rest = 2.9, naechstes = 0.0, was = "", minuten = 10.0}; await b.warte(.35); await bild("zahl3"); ad.show.rest = .1; await reihe("start", [.12, .3, 1.2, 2.38], "Admin Abuse")
func s_ereignis() -> void:
	ad.laeuft_probe = [{id = "geld_mal", ziel = 0, rest = 252.0, wert = 2}, {id = "turbo", ziel = 1, rest = 41.0, wert = null}, {id = "riesig", ziel = 2, rest = 21.0, wert = null}]; ad.show = {phase = "an", rest = 504.0, naechstes = 12.0, was = "rakete", minuten = 10.0}; await b.warte(.5)
	zeig("geldregen", 0, "gross", 30.0); await reihe("regen", [.14, 1.0], "Geldregen!"); zeig("rakete", 1, null, 14.0); await bis(1.0, "Rakete!"); await bild("rakete"); zeig("kaefig", 2, null, 10.0); await b.warte(.5); await bild("andere"); ad.laeuft_probe = []
func s_post() -> void: zeig("nachricht", 0, "Alle zum McDonald’s, in zwei Minuten starten wir das Rennen!", 7.0); await bis(1.0); await bild("post1"); await b.warte(2.4); await bild("post2")
func s_eng() -> void: b.p.st.wheelie = true; b.p.st.kunst = "wheelie"; b.p.st.kunst_m = 48.0; b.p.st.kunst_s = 3.2; b.ev.toast.emit("Neuer Auftrag", "Bring das Paket zur Kirche", "info"); await b.warte(.4); zeig("ballon", 0, null, 15.0); await bis(1.0); await bild("eng1"); b.p.st.wheelie = false; b.p.st.kunst = ""
func s_menue() -> void:
	b.ui.pause(); await b.warte(.6); await bild("pause"); b.ui.schliesse_alle(); await b.warte(.2); b.ui.oeffne("einstellungen", {reiter = 2}); await b.warte(.6); s = b.ui.oberster(); s._rolle.scroll_vertical = 1650; await b.warte(.3); await bild("einst")
func s_multi() -> void:          # Ansage ueber dem offenen Panel, neben einer Meldung
	await pult(); b.ev.toast.emit("Mia ist da", "Sie fährt jetzt mit", "info"); await b.warte(.4); s._tasten.geld_mal.grab_focus(); zeig("geld_mal", 0, 5, 300.0); await bis(1.0, "Geld x5!"); await bild("multi")
