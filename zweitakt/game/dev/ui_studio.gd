extends SceneTree
const Z := preload("res://scripts/ui/zeichnen.gd")
## Bilder aller Bildschirme. Aufruf: tools/run.sh 1920x1080 --script res://dev/ui_studio.gd -- --out=/pfad/ [--nur=menue,hud1,...] [--grund=/pfad/bild.png]
var b: RefCounted; var a := {}; var out := ""
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = a.get("out", "/tmp/"); b = load("res://dev/ui_buehne.gd").new(self); var l := CanvasLayer.new(); l.layer = 1; root.add_child(l); var r := TextureRect.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var i := Image.load_from_file(a.get("grund", "res://dev/ui/hintergrund.png")); r.texture = ImageTexture.create_from_image(i); l.add_child(r)
	if a.has("kontrast"): b.g.settings.kontrast = true; b.g.settings.farben = "rot_gruen"; b.ui.Einst.anwenden(self, false)
	var alle := ["laden", "zuendung", "menue", "fahrhilfe", "hud1", "hud2", "hud3", "abrechnung", "karte", "karte2", "pause", "einst0", "einst1", "einst2", "einst3", "einst4", "einst5", "quellen", "ort", "frage"]
	for n: String in (Array(str(a.nur).split(",")) if a.has("nur") else alle): if has_method("b_" + n.rstrip("0123456789")): await call("b_" + n.rstrip("0123456789"), n)
	b.zurueck(); quit()
func knips(n: String, s := 1.1) -> void:
	await b.warte(s); await b.bilder(14); await RenderingServer.frame_post_draw; var t := Time.get_ticks_msec(); await b.bilder(4); print("%s  %d ms/Bild" % [n, (Time.get_ticks_msec() - t) / 4]); root.get_texture().get_image().save_png(out + n + ".png")
class Welt extends Node: signal progress(text: String, frac: float)
func b_laden(n: String) -> void: var w := Welt.new(); root.add_child(w); b.ui.show_loading(w); w.progress.emit("Häuser werden aufgestellt", .46); await knips(n, 1.6); set_meta("w", w)
func b_zuendung(n: String) -> void:
	if b.ui._laden == null: await b_laden("laden")
	get_meta("w").progress.emit("Fertig", 1.0); await b.bilder(4); b.ui.show_menu(); for i in 14: await b.warte(.12); await RenderingServer.frame_post_draw; if i > 5 or n == "zuendung": root.get_texture().get_image().save_png(out + n + "%02d" % i + ".png")
	await b.warte(2.5)
func b_neuversion(n: String) -> void:          # nur auf Wunsch: --nur=neuversion,neuversion2 (2 = jemand will online spielen)
	if b.ui.oberster() == null: b.ui.show_menu()
	load("res://scripts/net/fassung.gd").neueste = "0.2.3"; b.ui.oeffne("neuversion", {online = n.ends_with("2")}); await knips(n, 1.4); b.ui.zurueck(); await b.warte(.4)
func b_fahrhilfe(n: String) -> void:
	if b.ui.oberster() == null: b.ui.show_menu()
	b.ui.oeffne("fahrhilfe", {weiter = "start_new"}); await knips(n, 1.4); b.ui.zurueck(); await b.warte(.4)
func b_menue(n: String) -> void:
	if b.ui.oberster() == null: b.ui.show_menu()
	await knips(n, 1.4)
func _fahrt() -> void:
	if not b.ui.im_spiel: b.ui.start_game(); await b.bilder(3)
	if not a.has("hilfe"): b.g.settings.gelernt = b.ui.hud.tipps.TEXT.keys(); b.ui.hud.tipps.neu_start(false)
	b.ui.meldungen.leeren()
func b_hud(n: String) -> void:
	await _fahrt(); var st: RefCounted = b.p.st; st.rpm_max = 7200.0; b.p.verschleiss.l = []
	match n:
		"hud1": b.stelle(-104, 690); st.speed = 13.4; st.rpm = 5400; st.gear = 3; b.ev.mission_started.emit(b.auftrag()); b.ev.time_changed.emit(18.4); b.ev.say.emit("Yusuf", "Mach hinne, der Döner wird kalt. Und bitte nicht wieder durch den Bach.", 9.0); b.ev.toast.emit("Neuer Auftrag", "Döner für die Nachtschicht", "info"); b.ev.toast.emit("84 € von Oma", "„Kauf dir was Gescheites.“", "money"); b.ui.hud.hilfe_zeigen(); b.ev.police_seen.emit(.62)
		"hud4": st.crashed = true; b.ev.crash.emit(6.0, Vector3.ZERO); b.p.verschleiss.l = [{gruppe = "zug", name = "Kette ab", stufe = 2}]; b.p.verschleiss.tat = {id = "x", name = "Kette ab", text = "Kette auflegen", fortschritt = .45}; b.ev.speed_camera.emit(71.0, 50.0, 70)
		"hud2":
			b.ev.mission_ended.emit({quelle = "test", titel_ende = "GESCHAFFT", text_ende = "Die Torte ist heil angekommen"}, true); b.stelle(20, 900); st.speed = 16.2; st.rpm = 7150; st.gear = 4; st.limiter = true; st.automatik = false; st.shift_hint = 1.0; st.pitch = .72; b.p.pitch_bal = -.09; b.g.state.bikes[b.g.state.current].parts.extra = _nitro(); b.p.cfg = b.g.config(); b.ev.bike_config_changed.emit(); b.ev.stunt.emit("wheelie", 240, "Wheelie"); b.ev.stunt.emit("sprung", 420, "Sprung 11 m"); b.ev.stunt.emit("drift", 180, "Drift"); b.ev.wheelie_live.emit(86.0, 6.2, 41.0); b.p.verschleiss.l = [{gruppe = "zug", name = "Kette locker", stufe = 1}, {gruppe = "bremse", name = "Bremse hinten weg", stufe = 2}]; b.ev.money_changed.emit(1240, 35); await b.warte(3.2); b.ev.stunt.emit("wheelie", 240, "Wheelie"); b.ev.stunt.emit("sprung", 420, "Sprung 11 m"); b.ev.wheelie_live.emit(112.0, 7.9, 41.0); await knips(n, .3); return
		"hud3": st.limiter = false; st.automatik = false; st.shift_hint = 0.0; st.clutch = .7; st.pitch = 0.0; b.p.verschleiss.l = []; b.stelle(-60, 960); st.speed = 21.0; b.ev.wheelie_live.emit(0.0, 0.0, 0.0); b.ev.wanted_changed.emit(1); b.ev.busted.emit(45); b.ev.zone_entered.emit("haendler", {titel = "Zweirad-Händler"}); st.speed = 1.0; b.ev.toast.emit("Rahmen verzogen", "Fahr zur Werkstatt, sonst zieht es nach links.", "bad")
	await knips(n, 1.2); b.ev.wanted_changed.emit(0); b.ev.zone_left.emit("haendler"); b.ev.police_seen.emit(0.0)
func _nitro() -> String:
	for q: Dictionary in b.g.catalog.parts: if q.slot == "extra" and q.get("visual", "") == "nitro": return q.id
	return ""
func b_abrechnung(n: String) -> void: await _fahrt(); b.ui.meldungen.abrechnung({titel = "Döner für die Nachtschicht", sterne = 4, zeilen = [["Lohn", 24], ["Noch warm", 6], ["Trinkgeld", 4], ["Kratzer in der Tüte", -2]], summe = 32, ruf = 6, spruch = "Endlich einer, der weiß, wo Gas ist.", wer = "Yusuf"}); await knips(n, 1.4)
func b_karte(n: String) -> void:
	await _fahrt(); b.stelle(-104, 690); if n == "karte3": Z.gamepad = true
	var k: Control = b.ui.oeffne("karte") if n == "karte" else b.ui.oeffne("karte", {ort = Vector2(-20, 930)}); await b.warte(.8)
	if n == "karte": k._zz = .42; k._mitte = Vector2(0, 0)
	elif n == "karte3": k._zz = .8; k._mitte = Vector2(480, -1230); k._hilfsmaus = false; k.fuss_neu()
	else: k._zz = 1.5; k._hilfsmaus = false; k._waehle(k._orte.filter(func(o: Dictionary) -> bool: return o.id == "edeka")[0]); b.ui.hud.setze_ziel(k._wahl.pos, k._wahl.name); k._tafel()
	await knips(n, 1.8); b.ui.schliesse_alle()
func b_pause(n: String) -> void:
	await _fahrt(); b.stelle(-104, 690); if n == "pause2": b.ui.hud.setze_ziel(Vector2(-91, 814), "Rathaus"); await b.warte(1.0)
	b.ui.pause(); if n == "pause3": await b.warte(.3); b.ui.oberster()._pf.grab_focus()
	await knips(n); b.ui.schliesse_alle()
func b_einst(n: String) -> void:
	if not b.ui.im_spiel: b.ui.start_game()
	b.ui.oeffne("einstellungen", {reiter = int(n.right(1))}); await b.warte(.3); if n.right(1) in ["1", "3"]: b.ui.oberster().erster(b.ui.oberster()._liste).grab_focus()
	await knips(n); b.ui.schliesse_alle(); await b.warte(.4)
func b_quellen(n: String) -> void: b.ui.open_credits(); await knips(n); b.ui.schliesse_alle()
func b_ort(n: String) -> void: await _fahrt(); b.ui.open_place(a.get("ort", "edeka")); await knips(n); b.ui.schliesse_alle()
func b_frage(n: String) -> void: await _fahrt(); b.ui.pause(); await b.warte(.5); b.ui.frage("Neu anfangen?", "Dein alter Spielstand wird überschrieben: Mopeds, Teile und Geld sind dann weg.", [["Ja, neu anfangen", "gefahr", Callable()], ["Lieber nicht", "normal", Callable()]]); await knips(n); b.ui.schliesse_alle()
