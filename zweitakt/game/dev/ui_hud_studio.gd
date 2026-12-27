extends SceneTree
## Bilder der Fahranzeige ueber echten Spielbildern. tools/run.sh 1920x1080 --script res://dev/ui_hud_studio.gd -- --out=/pfad/ --grund=/ordner/ [--nur=fahren,wheelie,...] [--klein]   (--klein = JPG halb so gross)
## Eine Szene = eine Funktion s_name; der Hintergrund heisst HG[name] (fahren, wheelie, zufuss, polizei ... im Ordner --grund)
const Z := preload("res://scripts/ui/zeichnen.gd")
const HG := {moped = "zufuss", rekord = "wheelie_ende", trick2 = "wheelie", wheelie = "wheelie", stoppie = "wheelie", flicken = "zufuss", zone = "zufuss", sturz = "zufuss", polizei = "polizei", jagd = "polizei", geld = "polizei"}
var b: RefCounted; var a := {}; var out := ""; var r: TextureRect; var st: RefCounted
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = a.get("out", "/tmp/"); b = load("res://dev/ui_buehne.gd").new(self); var l := CanvasLayer.new(); l.layer = 1; root.add_child(l); r = TextureRect.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; l.add_child(r)
	if a.has("kontrast"): b.g.settings.kontrast = true; b.ui.Einst.anwenden(self, false)
	root.disable_3d = true; st = b.p.st; b.ui.start_game(); await b.bilder(3); var alle: Array = get_method_list().map(func(m: Dictionary) -> String: return m.name).filter(func(n: String) -> bool: return n.begins_with("s_")).map(func(n: String) -> String: return n.substr(2))
	alle.erase("folge")
	for n: String in (Array(str(a.nur).split(",")) if a.has("nur") else alle):
		_leer(); var p: String = str(a.get("grund", "")) + str(HG.get(n, "fahren")) + ".png"; r.texture = ImageTexture.create_from_image(Image.load_from_file(p if FileAccess.file_exists(p) else "res://dev/ui/hintergrund.png")); await b.bilder(2); await call("s_" + n)
	b.zurueck(); quit()
func _leer() -> void:
	var h: Control = b.ui.hud; b.g.settings.gelernt = h.tipps.TEXT.keys(); h.neu_start(false); b.ui.meldungen.leeren(); h.auftrag = {}; h._aa = 0.0; b.ev.zone_left.emit("haendler"); b.ev.wanted_changed.emit(0); b.ev.police_seen.emit(0.0); h._pol_t = 0.0; b.p.verschleiss.l = []; b.p.verschleiss.tat = {}; b.p.verschleiss.ein = {}; h._sturz = 0.0
	st.kunst = ""; st.kunst_rekord = false; st.crashed = false; st.wheelie = false; st.limiter = false; st.shift_hint = 0.0; st.clutch = 0.0; st.elektro = false; st.stufenlos = false; st.rpm_max = 7200.0; b.p.nitro_fill = .7; st.tank = .64; st.reserve = false; b.stelle(-104, 690); fahr(13.4, 5400, 3)
func fahr(v: float, n: float, gang: int) -> void: st.speed = v; st.rpm = n; st.gear = gang; st.throttle = .6
func kunst(k: String, m: float, s: float) -> void: st.kunst = k; st.kunst_m = m; st.kunst_s = s
func knips(n: String, s := .6) -> void:
	var t0: float = b.ui.hud._t; var ms := Time.get_ticks_msec()          # nach der Uhr der Anzeige: auf einem vollen Rechner kommen sonst zu wenig Bilder zusammen
	while b.ui.hud._t - t0 < s and Time.get_ticks_msec() - ms < 12000: await process_frame
	await RenderingServer.frame_post_draw; bild(n)
func bild(n: String) -> void:
	var i := root.get_texture().get_image()
	if a.has("klein"): i.resize(i.get_width() / 2, i.get_height() / 2, Image.INTERPOLATE_LANCZOS); i.save_jpg(out + n + ".jpg", .88)
	else: i.save_png(out + n + ".png")
	print("[1] ", n)
func ziel() -> void: b.ui.hud.setze_ziel(Vector2(-20, 930), "Edeka")
# ------------------------------------------------------------------ Szenen
func s_fahren() -> void: ziel(); await knips("fahren", 1.0)
func s_frei() -> void: fahr(9.0, 3600, 2); await b.warte(5.0); await knips("frei", .2)
func s_schnell() -> void: ziel(); fahr(29.2, 7100, 5); st.limiter = true; await knips("schnell")
func s_schalten() -> void: st.automatik = false; st.shift_hint = 1.0; fahr(16.0, 6900, 3); var h: Control = b.ui.hud; await knips("schalten"); st.shift_hint = 0.0; st.clutch = 1.0; fahr(16.0, 4200, 4); h.tacho._extra = "nitro"; await knips("kupplung"); h.tacho._extra = ""; st.automatik = true
func s_strom() -> void: st.elektro = true; st.tank = -1.0; st.akku = .72; st.fahrstufe = "sport"; st.load = .55; fahr(15.0, 0, 0); await knips("strom"); st.akku = .11; st.fahrstufe = "race"; st.load = .9; await knips("strom2")
func s_auftrag() -> void: b.ev.mission_started.emit(b.auftrag()); await knips("auftrag", .9)
func s_wheelie() -> void: ziel(); fahr(14.4, 6300, 3); st.wheelie = true; kunst("wheelie", 48.0, 3.2); await knips("wheelie")
func s_rekord() -> void: ziel(); fahr(15.5, 5600, 4); st.kunst_rekord = true; kunst("wheelie", 86.0, 5.4); await b.warte(.3); st.kunst = ""; await knips("rekord", .5)
func s_trick2() -> void: kunst("sprung", 12.4, 1.1); await b.warte(.3); b.ev.stunt.emit("backflip", 300, "Doppelter Backflip – sauber!"); st.kunst = ""; await knips("salto", .3); await b.warte(1.4); b.ev.stunt.emit("nearmiss", 40, "Haarscharf vorbei!"); await knips("knapp", .3); await b.warte(1.4); b.ev.stunt.emit("speed", 60, "Neuer Rekord: über 62 km/h"); await knips("tempo", .3)
func s_stoppie() -> void: fahr(8.0, 3000, 2); kunst("stoppie", 9.0, 1.4); await knips("stoppie")
func s_einfahren() -> void: ziel(); b.p.verschleiss.ein = {rest = 260.0, anteil = .567, stufe = 0, text = ""}; await knips("einfahren", .8); fahr(17.8, 7000, 4); b.p.verschleiss.ein = {rest = 212.0, anteil = .647, stufe = 1, kurz = "Schalte hoch", text = ""}; await knips("einfahren1", .6); b.p.verschleiss.ein.erase("kurz"); b.p.verschleiss.ein.stufe = 2; b.p.verschleiss.l = [{gruppe = "motor", name = "Heiß", stufe = 1}]; await knips("einfahren2", .6); b.p.verschleiss.ein = {}
func s_geld() -> void: b.g.state.money = 1220; b.ev.money_changed.emit(1220, -20); await knips("geld_weg"); await b.warte(3.0); b.g.state.money = 1244; b.ev.money_changed.emit(1244, 24); await knips("geld_dazu")
func s_polizei() -> void: b.ev.police_seen.emit(.4); await knips("polizei")
func s_jagd() -> void: b.ev.wanted_changed.emit(2); b.ev.police_seen.emit(.6); b.g.state.money = 1205; b.ev.money_changed.emit(1205, -15); b.p.verschleiss.l = [{gruppe = "zug", name = "Kette locker", stufe = 1}, {gruppe = "bremse", name = "Bremse hinten kaputt", stufe = 2}]; await knips("jagd")
func s_zone() -> void: fahr(0.0, 1300, 0); st.throttle = 0.0; b.ev.zone_entered.emit("haendler", {titel = "Zweirad-Händler"}); await knips("zone")
func s_flicken() -> void: fahr(0.0, 0, 0); st.throttle = 0.0; b.p.verschleiss.l = [{gruppe = "zug", name = "Kette ab", stufe = 2}]; b.p.verschleiss.tat = {id = "x", name = "Kette ab", text = "Kette auflegen", fortschritt = .45}; await knips("flicken")
func s_sturz() -> void: st.crashed = true; fahr(0, 0, 0); b.ev.crash.emit(6.0, Vector3.ZERO); await knips("sturz", 1.6)
func s_tipp() -> void: b.g.settings.gelernt = []; for k: String in ["gas", "stoppie"]: var t: RefCounted = b.ui.hud.tipps; t.id = k; t._t = 0.0; t._fertig = false; t._pause = 9.0; st.speed = 0.0 if k == "gas" else 9.0; await knips("tipp_" + k, .7); t.id = ""; t.a = 0.0
func s_hilfe() -> void: b.ui.hud.hilfe_zeigen(3.0); await knips("hilfe", .8)
func s_meldung() -> void: b.ev.toast.emit("Angekommen", "Hier ist der Edeka.", "ok"); await knips("meldung", .5); await b.warte(3.6); b.ev.busted.emit(20); await knips("kontrolle", .5)
func s_geblitzt() -> void: b.ev.speed_camera.emit(71.0, 50.0, 35); await knips("geblitzt", .7)
func s_tanken() -> void: var t: Control = load("res://scripts/ui/tank_schild.gd").new(); b.ui.hud.add_child(t); t.setze("4,52 l", "8,58 €", .62, "Gemisch", 1.899); t.takt(1.0, true); await knips("tanken", .4); t.queue_free()
func s_sage() -> void: b.ev.say.emit("Yusuf", "Mach hinne, der Döner wird kalt. Und bitte nicht wieder durch den Bach.", 4.0); await knips("sage", .6)
func s_fertig() -> void: b.ui.meldungen.abrechnung({titel = "Döner für die Nachtschicht", sterne = 4, zeilen = [["Lohn", 24], ["Noch warm", 6], ["Trinkgeld", 4], ["Kratzer in der Tüte", -2]], summe = 32, ruf = 6, spruch = "Endlich einer, der weiß, wo Gas ist.", wer = "Yusuf"}); await knips("fertig", .8)
## Runde mit Freunden: Chat, Tippen, Tafel (Tab), Freundeskarte, schwache Leitung, Regeln, Ergebnis
func s_netz() -> void:
	ziel(); var x: Node = load("res://dev/test_ui2.gd").Netz.new(); root.add_child(x); x.n = 5; x._auf(false); x.players[1].ich = false; x.players[3].ich = true; x.ich = 3; b.g.in_menu = false; var z: CanvasLayer = load("res://scripts/net/anzeige.gd").new(); z.net = x; root.add_child(z); await b.bilder(3); z._seit = 20.0; z.karte_t = 99.0
	x.chat_neu.emit(2, "Warte auf mich!"); x.chat_neu.emit(1, "Bin am Marktplatz, kommt alle her."); x.chat_neu.emit(4, "Haha!"); z._schwach = 5.0; x.players[3].ping = 400; await knips("chat", .7)
	x.players[3].ping = 20; z._schwach = 0.0; b.ev.toast.emit("Mia ist da", "fährt jetzt mit", "ok"); x.freunde.k = {nr = 2, name = "Mia", farbe = Color.SKY_BLUE, fragt = false, t = 14.0}; z._schreiben(true); await knips("tippen", .7); z._schreiben(false); x.freunde.k = {}
	z.tafel = true; await knips("tafel", .7); z.tafel = false; b.ui.meldungen.leeren(); z.karte_t = -.05; await knips("regeln", .7)
	z.ergebnis("rennen", [[2, 62.33, true], [3, 64.1, true], [1, 70.0, true], [4, 0.0, false]], 60); await knips("ergebnis", .7); z.free(); x.free()
class Mi extends Node:
	func taste(_n: String) -> String: return "F"
func s_mission() -> void:
	var x: CanvasLayer = load("res://scripts/missions/anzeige.gd").new(); x.m = Mi.new(); root.add_child(x); await b.bilder(2); x.zahl("2"); await knips("zahl", .3); x.zahl("LOS"); await knips("los", .3); await b.warte(1.0); x.ansage("Einmal rund um Heimsheim", "Rennen, 2,4 km"); await knips("ansage", .7); await b.warte(3.2)
	x.zwischen(41.32, -.84, "Platz 2"); await knips("zwischen", .5); x.ergebnis({ok = true, titel = "Einmal rund um Heimsheim", text = "In 1:24,3 im Ziel, Platz 1.", medaille = 3, geld = 60, rekord = true, best = 84.3, nochmal = "", neu = "Panoramastraße"}); await knips("gold", .6)
	x.ergebnis({ok = false, titel = "Weg hier!", text = "Die Polizei hat dich erwischt.", medaille = 0, geld = 0, rekord = false, best = 91.2, nochmal = "Anhalten, dann F: Nochmal", neu = ""}); await knips("verloren", .6); x.free()
## F-Hinweis neben dem Moped: unsichtbares Moped und Figur dort, wo sie auf dem Hintergrundbild stehen. Danach Moped am rechten Rand, dann ganz nah
class Fussgang extends Node3D:
	var aktiv := true; var nahe := true; var zustand := 0; var st: RefCounted; var b: Node3D; var wo := Vector3(-.75, 1.62, 0)
	func kopf() -> Vector3: return wo
	func schild() -> Dictionary: return {}
	func hinweis() -> Dictionary: return {text = "Aufsteigen", taste = "interagieren"}
func s_moped() -> void:
	b.ui.schliesse_alle(); var c := Camera3D.new(); c.fov = 55.0; c.position = Vector3(0, 1.75, 4.1); c.rotation.x = -.16; root.add_child(c); c.make_current(); var m := Node3D.new(); root.add_child(m); m.position = Vector3(0, 0, .2); m.rotation.y = .5; var f := Fussgang.new(); f.b = m; f.st = st; root.add_child(f); f.wo = Vector3(-.62, 1.62, .1); b.g.fuss = f; fahr(0, 0, 0)
	await knips("moped", .8); m.position.x = 1.75; f.wo.x = .9; await knips("moped_rand", .8); m.position = Vector3(.2, 0, 2.1); f.wo = Vector3(-.7, 1.62, 2.1); await knips("moped_nah", .8); b.g.fuss = null; f.free(); m.free(); c.free()
class Marke extends Node3D:
	var kraft := 1.0; var ziel := true; var radius := 4.0; var hoehe := 1.2; var fuell := 0.0; var gut := 0.0
func s_pfeil() -> void:
	var p: Node3D = b.g.player; var c := Camera3D.new(); c.fov = 60.0; root.add_child(c); c.global_position = p.global_position + Vector3(0, 1.8, 4); c.make_current(); var m := Marke.new(); root.add_child(m); m.add_to_group("weltmarken"); m.global_position = p.global_position + Vector3(-6, 0, -70); load("res://scripts/ui/zielpfeil.gd").sicher(self)
	await knips("pfeil", 1.0); m.global_position = p.global_position + Vector3(60, 0, 40); await knips("pfeil_seite", 1.0); m.global_position = p.global_position + Vector3(0, 0, -2.5); m.fuell = .6; await knips("pfeil_da", 1.0); m.free(); c.free()
func s_foto() -> void:
	b.ui.hud.visible = false; var f: CanvasLayer = load("res://scripts/ui/foto_tafel.gd").new(); root.add_child(f); f.werte = "Zoom 40°   Unschärfe 35 %   Schärfe 3,9 m"; await knips("foto", .3); f.free(); b.ui.hud.visible = true
## Bildfolgen, jedes Bild ein Foto. Nur mit --fixed-fps 60 vor --script: Meldung kommt und geht, Trickwort, Ziel gesetzt, Geld, Hinweis
func _folge(n: String, z: int, je := 1) -> void:
	for i in z:
		for k in je: await process_frame
		await RenderingServer.frame_post_draw; bild("%s_%02d" % [n, i])
func s_folge() -> void:
	b.ev.toast.emit("Angekommen", "Hier ist der Edeka.", "ok"); await _folge("a_rein", 10); for k: Node in b.ui.meldungen._liste.get_children(): k.zeit = minf(k.zeit, .03)          # Standzeit abkuerzen
	await _folge("b_raus", 10); ziel(); await _folge("c_ziel", 10); st.wheelie = true; kunst("wheelie", 12.0, 1.1); await _folge("d_wort", 8); st.kunst = ""; st.wheelie = false; b.g.state.money = 1264; b.ev.money_changed.emit(1264, 24); await _folge("e_geld", 10, 3)
## Mopeds ohne normalen Gang, Nitro-Balken, Kontrast, und das Namensschild ueber Mitspielern (Label3D in echter Entfernung)
func s_nitro() -> void: fahr(31.0, 8300, 5); await b.bilder(3); b.ui.hud.tacho._extra = "nitro"; await knips("nitro2", .4); b.ui.hud.tacho._extra = ""
func s_arten() -> void:
	st.elektro = true; st.tank = -1.0; st.akku = .62; st.fahrstufe = "sport"; st.spann = .7; fahr(20.0, 5000, 1); await knips("eride", .6); st.akku = .08; await knips("eride_leer", .4); st.elektro = false; st.tank = .5; st.stufenlos = true; fahr(22.0, 7200, 1); await knips("roller", .6); st.stufenlos = false
	fahr(31.0, 8300, 5); await b.bilder(3); b.ui.hud.tacho._extra = "nitro"; await knips("nitro", .4); b.ui.hud.tacho._extra = ""; b.g.settings.kontrast = true; b.ui.Einst.anwenden(self, false); ziel(); await knips("kontrast", .5); b.g.settings.kontrast = false; b.ui.Einst.anwenden(self, false)
func s_name() -> void:
	var aus: Array = root.get_children().filter(func(n: Node) -> bool: return n is CanvasLayer and n.visible); for n: Node in aus: n.visible = false
	root.disable_3d = false; var w := Node3D.new(); root.add_child(w); var c := Camera3D.new(); c.fov = 60.0; w.add_child(c); c.make_current(); var e := WorldEnvironment.new(); e.environment = Environment.new(); e.environment.background_mode = Environment.BG_COLOR; e.environment.background_color = Color("#8fa3b5"); w.add_child(e)
	var i := 0
	for q: Array in [["Mia", 6.0, Color("#ffd166")], ["Jo", 14.0, Color("#7bdf8b")], ["Tom", 30.0, Color("#6ad7e5")]]:
		var m: Node3D = load("res://scripts/net/mitfahrer.gd").new(); m.setup(i + 2, str(q[0]), q[2], b.g.config()); var l: Label3D = m._schild; m.remove_child(l); m.free(); w.add_child(l); l.visible = true; l.position = Vector3((i - 1) * q[1] * .45, .4, -float(q[1])); i += 1
	await knips("name", .3); w.free(); root.disable_3d = true; for n: Node in aus: n.visible = true
