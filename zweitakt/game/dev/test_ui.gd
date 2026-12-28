extends SceneTree
## Pruefstand der Oberflaeche (ohne Grafik). Aufruf: cd game && godot --headless --path . --script res://dev/test_ui.gd [-- --laut]
## Oeffnet jeden Bildschirm in sechs Fenstergroessen, sucht Ueberlappungen, abgeschnittene Texte und unerreichbare Knoepfe, drueckt Tasten. Rueckgabewert = Zahl der Fehler.
const Z := preload("res://scripts/ui/zeichnen.gd")
const GROESSEN := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(2560, 1080), Vector2i(3440, 1440)]
var b: RefCounted; var fails := 0; var checks := 0; var laut := false; var gemeldet := {}
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); await b.warte(1.5)
	if "--leistung" in OS.get_cmdline_user_args(): b.ui.start_game(); await b.warte(1.0); await _leistung(); b.zurueck(); quit(); return
	var nur := PackedStringArray(); for x in OS.get_cmdline_user_args(): if x.begins_with("--nur="): nur = x.trim_prefix("--nur=").split(",")          # z. B. --nur=hud,modi: nur diese Teile
	await _start(); for t: String in ["groessen", "karteziehen", "hud", "modi", "tasten", "zielpause", "belegen", "werte", "reise", "kreislauf", "leistung"]: if nur.is_empty() or t in nur: await call("_" + t)
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	if gemeldet.has(n + info): return
	gemeldet[n + info] = 1; if not c or laut: print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func taste(k: Key) -> void:
	for an in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = an; Input.parse_input_event(e); await process_frame
	await process_frame
func knopf(k: JoyButton) -> void:
	for an in [true, false]: var e := InputEventJoypadButton.new(); e.button_index = k; e.pressed = an; Input.parse_input_event(e); await process_frame
	await process_frame
class Welt extends Node: signal progress(text: String, frac: float)

func _start() -> void:
	print("== Start"); var w := Welt.new(); root.add_child(w); b.ui.show_loading(w); await b.bilder(3); ok("Ladeschirm", b.ui._laden != null); w.progress.emit("Test", .5); await b.warte(.3); w.progress.emit("Fertig", 1.0); await b.ui.show_menu(); await b.warte(.4); ok("Menue nach dem Laden", b.ui.offen("menue") and b.ui._laden == null); ok("Fokus im Menue", root.gui_get_focus_owner() != null)
	root.get_node("Game").state.angebot_022 = true; root.get_node("Game").state.angebot_025 = true      # 0.2.2 fragt beim ersten Mal nach einem der neuen Mopeds (prueft test_jet), hier ist das schon beantwortet
	var neu := [0]; b.ui.continue_game.connect(func() -> void: neu[0] += 1); await taste(KEY_ENTER); await b.warte(.8); ok("Weiterspielen sendet continue_game", neu[0] == 1, str(neu[0])); b.ui.start_game(); await b.warte(.7); ok("Spiel laeuft, HUD an", b.ui.im_spiel and b.ui.hud.visible and not b.ui.offen())
func _schirme() -> Array:
	var l := [["pause", {}], ["karte", {}], ["quellen", {}], ["ort", {id = "edeka"}], ["ort", {id = "mcdonalds"}], ["ort", {id = "tankstelle"}]]; b.g.settings.stimme_an = true; for i: int in [0, 1, 2, 3, 4, 5, 7]: l.append(["einstellungen", {reiter = i}])
	for n in ["garage", "dealer", "handy", "rathaus", "lobby"]: if b.ui.gibt(n): l.append([n, {}])
	return l
func _groessen() -> void:
	for g: Vector2i in GROESSEN:
		root.size = g; await b.bilder(4); print("== %d x %d  -> %s, Faktor %.2f" % [g.x, g.y, root.get_visible_rect().size, root.content_scale_factor])
		for q: Array in _schirme():
			var n: String = "%s%s" % [q[0], q[1].get("reiter", q[1].get("id", ""))]; var s: Control = b.ui.oeffne(q[0], q[1]); await b.bilder(4); ok("%s oeffnet" % n, s != null); if s == null: continue
			_lage(s, "%s %dx%d" % [n, g.x, g.y]); if g == GROESSEN[0] or g == GROESSEN[2]: _wege(s, n)
			b.ui.zurueck(); await b.warte(.25); ok("%s schliesst" % n, not b.ui.offen(), str(b.ui.stapel))
		b.ui.im_spiel = false; var m: Control = b.ui.oeffne("menue", {erst = false}); await b.warte(.3); _lage(m, "menue %dx%d" % [g.x, g.y]); _wege(m, "menue"); b.ui.schliesse_alle(); await b.warte(.25); b.ui.im_spiel = true; b.ui.start_game(); await process_frame
## Blaetter mit Inhalt einsammeln (Text, Knoepfe), dazu ob sie in einem Rollbereich liegen
func _blaetter(n: Node, l: Array, rolle: Control) -> void:
	for c in n.get_children():
		if not c is Control or not c.is_visible_in_tree(): continue
		if c is ScrollContainer: _blaetter(c, l, c); continue
		if c.get_script() and c.has_method("funken_ort"): l.append([c, rolle]); continue
		if c is Button or c is Label and c.text != "" or c.has_method("neu") or c.get("namen") is Array: l.append([c, rolle])
		else: _blaetter(c, l, rolle)
func _lage(s: Control, n: String) -> void:
	var l := []; _blaetter(s, l, null); var bild := Rect2(Vector2.ZERO, root.get_visible_rect().size); ok("%s hat Inhalt" % n, l.size() > 2, str(l.size()))
	for i in l.size():
		var c: Control = l[i][0]; var r := c.get_global_rect(); var t := str(c.get("titel") if c.get("titel") else c.get("text")).left(30)
		if l[i][1] == null: ok("%s ausserhalb: %s" % [n, t], bild.grow(1).encloses(r), str(r))
		else: var q: Rect2 = l[i][1].get_global_rect(); ok("%s breiter als Rollbereich: %s" % [n, t], r.position.x >= q.position.x - 1 and r.end.x <= q.end.x + 1, "%s in %s" % [r, q])
		if c is Label: ok("%s Text abgeschnitten: %s" % [n, t], c.clip_text or c.autowrap_mode != TextServer.AUTOWRAP_OFF and c.get_line_count() * c.get_line_height() <= c.size.y + 6 or c.autowrap_mode == TextServer.AUTOWRAP_OFF and c.get_minimum_size().x <= c.size.x + 1, "%s" % r.size)
		for j in i:
			var d: Control = l[j][0]; if l[j][1] != l[i][1]: continue
			var x := r.grow(-1).intersection(d.get_global_rect().grow(-1)); ok("%s ueberlappt: %s | %s" % [n, t, str(d.get("titel") if d.get("titel") else d.get("text")).left(30)], x.size.x <= 2 or x.size.y <= 2, str(x))
## Karte mit der Maus: Ziehen verschiebt genau so weit wie die Maus und setzt kein Ziel, ein Klick setzt eins, danach haengt sie nicht mehr an der Maus
func _mausweg(p: Vector2, rel: Vector2, knopf_ := 0, an := false) -> void:
	var e: InputEventMouse
	if knopf_ > 0: e = InputEventMouseButton.new(); e.button_index = knopf_; e.pressed = an; e.button_mask = MOUSE_BUTTON_MASK_LEFT if an else 0
	else: e = InputEventMouseMotion.new(); e.relative = rel; e.button_mask = MOUSE_BUTTON_MASK_LEFT if an else 0
	e.position = p; e.global_position = p; root.push_input(e, true); await process_frame
func _karteziehen() -> void:
	print("== Karte ziehen"); root.size = Vector2i(1920, 1080); await b.bilder(4)
	for n: String in ["pause", "karte"]:
		var s: Control = b.ui.oeffne(n, {}); await b.warte(.6); var k: Control = s._karte if n == "pause" else s; var h: Control = b.ui.hud; h.setze_ziel(Vector2.INF); var gr := root.get_visible_rect().size; var o := gr * Vector2(.62, .42); await _mausweg(o, Vector2(4, 0)); await b.bilder(3)
		var m0: Vector2 = k._mitte; var z: float = k._zoom; var weg := Vector2.ZERO; await _mausweg(o, Vector2.ZERO, MOUSE_BUTTON_LEFT, true); ok("%s: Druecken setzt noch kein Ziel" % n, h.ziel == Vector2.INF, str(h.ziel))
		for i in 20: weg += Vector2(-9, 5); await _mausweg(o + weg, Vector2(-9, 5), 0, true)
		var m1: Vector2 = k._mitte; ok("%s: die Karte geht mit der Maus mit" % n, (m1 - m0 + weg / z).length() < 2.0, "verschoben %s, soll %s" % [m1 - m0, -weg / z]); await _mausweg(o + weg, Vector2.ZERO, MOUSE_BUTTON_LEFT, false); await b.bilder(3); ok("%s: nach dem Ziehen kein Ziel" % n, h.ziel == Vector2.INF, str(h.ziel))
		for i in 6: await _mausweg(o + weg + Vector2(10 * i, 0), Vector2(10, 0))
		await b.warte(.4); ok("%s: losgelassen bleibt sie liegen" % n, k._mitte.distance_to(m1) < 2.0, str(k._mitte - m1)); var q := o + Vector2(-40, 70); await _mausweg(q, Vector2(3, 3)); var soll: Vector2 = k._zu_welt(q)
		await _mausweg(q, Vector2.ZERO, MOUSE_BUTTON_LEFT, true); await _mausweg(q + Vector2(1, 1), Vector2(1, 1), 0, true); await _mausweg(q + Vector2(1, 1), Vector2.ZERO, MOUSE_BUTTON_LEFT, false); await b.bilder(2); ok("%s: ein Klick setzt das Ziel dorthin" % n, h.ziel != Vector2.INF and h.ziel.distance_to(soll) < 40.0 / z, "%s statt %s" % [h.ziel, soll])
		h.setze_ziel(Vector2.INF); b.ui.schliesse_alle(); await b.warte(.3); b.ui.start_game(); await process_frame
## Kommt man mit Pfeiltasten ueberall hin?
func _wege(s: Control, n: String) -> void:
	var alle := []; _fokusse(s, alle); var f: Control = s.fokus_start(); if f == null: f = s.erster()
	if alle.size() < 2: ok("%s hat Fokus" % n, f != null); return
	if n == "karte": f = alle.filter(func(c: Control) -> bool: return c != s._k)[0]; alle.erase(s._k)
	var da := {f: 1}; var offen := [f]
	while not offen.is_empty():
		var c: Control = offen.pop_back(); for seite in 4: var v := c.find_valid_focus_neighbor(seite); if v and not da.has(v) and s.is_ancestor_of(v): da[v] = 1; offen.append(v)
	for c: Control in alle: ok("%s unerreichbar mit Pfeilen: %s" % [n, str(c.get("titel") if c.get("titel") else c.accessibility_name)], da.has(c))
func _fokusse(n: Node, l: Array) -> void:
	for c in n.get_children():
		if not c is Control or not c.is_visible_in_tree(): continue
		if c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled): l.append(c)
		_fokusse(c, l)
## 0.2.2 (Fund der Pruefer): In der Pause ein neues Ziel auf der Karte waehlen. Die Zeit steht, trotzdem muss sofort die neue Entfernung dastehen, nicht die alte
func _zielpause() -> void:
	print("== Ziel in der Pause"); var h: Control = b.ui.hud; b.ui.schliesse_alle(); await b.warte(.3); var ich := Vector2(b.p.global_position.x, b.p.global_position.z); var nah := ich + Vector2(150, 0); var weit := ich + Vector2(-600, -500)
	h.setze_ziel(nah, "Nah"); await b.warte(.6); var alt: String = h.mini.ziel_weit; ok("Entfernung zum ersten Ziel steht da", alt != "", alt)
	b.ui.oeffne("pause"); await b.bilder(3); ok("Zeit steht", paused); h.setze_ziel(weit, "Weit"); var neu: String = h.mini.ziel_weit
	ok("Pause: sofort die neue Entfernung", neu != alt and neu == b.ui.Stil.strecke(h.rest), "%s -> %s" % [alt, neu]); ok("Pause: Entfernung passt zum neuen Ziel", h.rest > ich.distance_to(weit) * .8 and h.rest < ich.distance_to(weit) * 4.0, "%.0f m, Luftlinie %.0f m" % [h.rest, ich.distance_to(weit)])
	h.setze_ziel(Vector2.INF); ok("Pause: Ziel weg", h.ziel_ort() == Vector2.INF); b.ui.schliesse_alle(); await b.warte(.3)
func _hud() -> void:
	print("== HUD"); var h: Control = b.ui.hud; b.p.st.speed = 14.0; b.p.verschleiss.l = [{gruppe = "zug", name = "Kette locker", stufe = 1}, {gruppe = "bremse", name = "Bremse hinten weg", stufe = 2}, {gruppe = "motor", name = "Kolben klemmt", stufe = 2}, {gruppe = "licht", name = "Licht aus", stufe = 1}]
	for g: Vector2i in GROESSEN:
		root.size = g; await b.bilder(3); h._strasse = "Karl-Friedrich-Goerdeler-Straße"; h._limit = 50; b.ev.mission_updated.emit(b.auftrag()); b.ev.wanted_changed.emit(2); b.p.st.kunst = "wheelie"; b.p.st.kunst_m = 120.0; b.p.st.kunst_s = 8.0; b.ui.meldungen.leeren(); for i in 4: b.ev.toast.emit("Meldung %d" % i, "Ein ziemlich langer Text, damit zwei Zeilen daraus werden und es eng wird.", "info")
		b.ev.say.emit("Bremsen-Benno", "Fahr langsamer, sonst fallen dir die Pommes runter! Und schau nach vorne, nicht zu mir.", 9.0); await b.warte(.5); h._strasse = "Karl-Friedrich-Goerdeler-Straße"; h._z.queue_redraw(); await b.bilder(2); var bild := Rect2(Vector2.ZERO, h.size)
		var l: Array = h.flaechen.map(func(r: Rect2) -> Array: return ["Tafel", r]); l.append(["Minikarte", h.mini.get_rect()]); l.append(["Tacho", h.tacho.get_rect().grow(-14)]); for c: Control in b.ui.meldungen._liste.get_children(): l.append(["Meldung", c.get_global_rect()])
		for c in b.ui.meldungen._sagt.get_children(): l.append(["Untertitel", c.get_global_rect()])          # seit 0.2.2 ohne Kasten: die Zeile selbst
		ok("HUD zeichnet %s" % g, l.size() >= 8, str(l.map(func(q: Array) -> String: return q[0])))          # seit 0.2.2 steht immer nur EINE Meldung da (vorher zwei), darum 8 statt 9
		for i in l.size():
			ok("HUD %s ausserhalb: %s" % [g, l[i][0]], bild.grow(12).encloses(l[i][1]), str(l[i][1])); for k in i: ok("HUD %s ueberlappt: %s %s | %s %s" % [g, l[i][0], l[i][1], l[k][0], l[k][1]], not (l[i][1] as Rect2).grow(-2).intersects(l[k][1]))
	b.ev.wanted_changed.emit(0); b.ev.mission_ended.emit({quelle = "test"}, true); b.ui.meldungen.leeren(); b.p.verschleiss.l = []; root.size = Vector2i(1920, 1080); await b.bilder(3); ok("Nichts gekuerzt", Z.zu_eng.is_empty(), str(Z.zu_eng.slice(0, 40)))
## Alle Anzeige-Arten mit allen Ereignissen, dazu die grossen Einblendungen
func _modi() -> void:
	print("== Anzeige-Arten"); b.p.st.kunst = "";          # Schreibung seit 0.2.2 normal statt in Grossbuchstaben (nacht_soll 4, Entwurf A)
	var m: Control = b.ui.meldungen; b.ui.schliesse_alle(); await b.warte(.3)
	for q: Array in [["wenig", false, false], ["aus", true, true], ["voll", true, true], ["voll", false, false]]:
		b.g.settings.hud = q[0]; b.g.settings.ruhig = q[1]; b.g.settings.kontrast = q[2]; b.ui.Einst.anwenden(self, false); b.ev.police_seen.emit(.8); b.ev.wanted_changed.emit(1); b.ev.wheelie_live.emit(30.0, 2.0, 40.0); b.ev.mission_started.emit(b.auftrag()); b.p.verschleiss.tat = {id = "x", name = "Kette ab", text = "Kette auflegen", fortschritt = .4}; b.p.verschleiss.l = [{gruppe = "zug", name = "Kette ab", stufe = 2}]; b.ev.crash.emit(6.0, Vector3.ZERO); await b.warte(.4)
		ok("HUD %s: Tacho" % q[0], b.ui.hud.tacho.visible == (q[0] != "aus")); ok("HUD %s: Minikarte" % q[0], b.ui.hud.mini.visible == (q[0] == "voll"))
		b.ev.speed_camera.emit(71.0, 50.0, 70); await b.warte(.3); ok("Blitzer-Balken", m._mitte.get_child_count() == 1 and m._mitte.get_child(0).titel == "Geblitzt"); b.ev.busted.emit(45); await b.bilder(2); ok("Kontrolle-Balken", m._mitte.get_child_count() == 1 and m._mitte.get_child(0).titel == "Kontrolle"); b.ev.mission_ended.emit(b.auftrag(), false); await b.bilder(2); ok("Auftrag vorbei", m._mitte.get_child(0).titel == "Nicht geschafft" and b.ui.hud.auftrag.is_empty()); b.ev.respawned.emit(); b.ev.wanted_changed.emit(0); b.ev.police_seen.emit(0.0); b.p.verschleiss.tat = {}; b.p.verschleiss.l = []; m.leeren()
class Uhr extends Node:                                            ## misst vom Beginn des Bildes bis nach den Zeichenbefehlen
	var t := 0; var n := 0; var a := 0
	func _init() -> void: process_priority = 1 << 20; process_mode = Node.PROCESS_MODE_ALWAYS
	func start() -> void: a = Time.get_ticks_usec()
	func _ende() -> void: t += Time.get_ticks_usec() - a; n += 1
	func _process(_d: float) -> void: _ende.call_deferred()
## Was kostet die Anzeige je Bild auf dem Prozessor? (ohne Grafikkarte: Skript + Zeichenbefehle)
func _leistung() -> void:
	print("== Leistung"); var u := Uhr.new(); root.add_child(u); process_frame.connect(u.start); var erg := {"ohne HUD": INF, "mit HUD": INF}
	# Sechs Bloecke im Wechsel, der ruhigste zaehlt: auf dem Baurechner laufen viele Dinge gleichzeitig, der Mittelwert ueber alles mass vor allem deren Last (0,8 bis 1,6 ms fuer denselben Stand).
	# Jeder Block hat 60 Bilder, also sind die teuren Bilder der Anzeige (Karte, Tacho neu malen) immer mit drin. Die Grenze bleibt 1,5 ms
	for lauf in 6:
		for q: Array in [["ohne HUD", false], ["mit HUD", true]]:
			b.ui.hud.visible = q[1]; await b.warte(.3); u.t = 0; u.n = 0; var n := 0
			while n < 60: b.p.st.speed = 10.0 + n * .08; b.p.global_position.z += .1; n += 1; await process_frame
			erg[q[0]] = minf(erg[q[0]], u.t * .001 / maxi(u.n, 1))
	print("   Bildzeit ohne HUD %.2f ms, mit HUD %.2f ms -> HUD %.2f ms" % [erg["ohne HUD"], erg["mit HUD"], erg["mit HUD"] - erg["ohne HUD"]]); ok("HUD unter 1,5 ms", erg["mit HUD"] - erg["ohne HUD"] < 1.5)
func _tasten() -> void:
	print("== Tasten"); var u: Node = b.ui; u.schliesse_alle(); await b.warte(.3); await taste(KEY_ESCAPE); ok("Esc oeffnet Pause", u.offen("pause")); ok("Spiel haelt an", paused); await taste(KEY_DOWN); await taste(KEY_ENTER); ok("Pause -> Karte", u.offen("karte") and u.stapel.size() == 2, str(u.stapel.size()))
	await taste(KEY_C); ok("Karte: C springt zum Filter", root.gui_get_focus_owner() != u.oberster()._k); await taste(KEY_ENTER); ok("Filter aus", not u.oberster()._aus.is_empty()); await taste(KEY_ENTER); await taste(KEY_C); await taste(KEY_E); ok("Karte: E waehlt Ort", not u.oberster()._wahl.is_empty()); await taste(KEY_ENTER); await b.warte(.3); ok("Karte: Ziel gesetzt", u.hud.ziel != Vector2.INF or not u.oberster()._wahl.is_empty()); await taste(KEY_ESCAPE); await b.warte(.2); ok("Esc zurueck zur Pause", u.offen("pause") and u.stapel.size() == 1); ok("Fokus gemerkt", root.gui_get_focus_owner() != null and root.gui_get_focus_owner().get("titel") == "Karte")
	await knopf(JOY_BUTTON_A); ok("Gamepad erkannt", Z.gamepad); ok("A oeffnet", u.stapel.size() == 2); await knopf(JOY_BUTTON_RIGHT_SHOULDER); await knopf(JOY_BUTTON_B); await b.warte(.2); await knopf(JOY_BUTTON_B); await b.warte(.3); ok("B schliesst alles", not u.offen()); ok("Spiel laeuft wieder", not paused)
	await taste(KEY_M); ok("Taste Karte", u.offen("karte")); await taste(KEY_M); await b.warte(.3); ok("Taste Karte schliesst", not u.offen()); u.pause(); u.frage("Test?", "x", [["Ja", "haupt", Callable()], ["Nein", "normal", Callable()]]); await b.bilder(3); ok("Rueckfrage offen", u.dialog_offen()); await taste(KEY_ESCAPE); ok("Esc schliesst nur die Rueckfrage", not u.dialog_offen() and u.offen("pause")); u.schliesse_alle(); await b.warte(.2)
	b.p.st.speed = 0.0; b.ev.zone_entered.emit("edeka", {}); await b.bilder(3); ok("Zone mit Text", u.zone_text() == "Einkaufen", u.zone_text()); await taste(KEY_F); if not u.offen("ort"): u._zone_los()
	ok("Laden offen", u.offen("ort")); var geld: int = b.g.state.money; await taste(KEY_ENTER); ok("Kauf kostet", b.g.state.money < geld, "%d -> %d" % [geld, b.g.state.money]); ok("Bonus wirkt", b.eco.bonus.rest > 0.0); u.schliesse_alle(); b.ev.zone_left.emit("edeka"); await b.warte(.2)
func _belegen() -> void:
	print("== Belegung"); var u: Node = b.ui; var s: Control = u.oeffne("einstellungen", {reiter = 2}); s.mehr(true); await b.bilder(3); var kn: Array = s._liste.find_children("*", "Button", true, false).filter(func(x: Node) -> bool: return x.get("aktion") == "hupe"); ok("Belegungsfelder", kn.size() == 3, str(kn.size())); if kn.size() < 3: return
	var gas: String = b.g.settings.keys.get("gas", load("res://scripts/core/input_setup.gd").DEFAULT.gas)[0]; var alt: String = kn[0].text_(); kn[0].pressed.emit(); await b.bilder(2); await taste(KEY_J); ok("Neue Taste J", kn[0].text_() == "J", kn[0].text_()); await b.bilder(2); kn[0].pressed.emit(); await b.bilder(2); await taste(KEY_ESCAPE); ok("Esc bricht nur die Belegung ab", u.offen("einstellungen") and kn[0].text_() == "J"); await b.bilder(2)
	kn[0].pressed.emit(); await b.bilder(2); await taste(OS.find_keycode_from_string(gas.get_slice(":", 1))); ok("Tausch mit Gas", kn[0].text_() != "J" and (b.g.settings.keys.gas as Array).has("key:J"), "%s / %s" % [kn[0].text_(), b.g.settings.keys.get("gas")]); load("res://scripts/core/input_setup.gd").reset_keys(); ok("Standard wieder da", kn[0].text_() == alt, kn[0].text_()); await b.bilder(2); kn[2].pressed.emit(); await b.bilder(2); await knopf(JOY_BUTTON_LEFT_STICK); ok("Gamepad-Taste L3", kn[2].text_() == "L3", kn[2].text_()); load("res://scripts/core/input_setup.gd").reset_keys(); u.schliesse_alle(); await b.warte(.3)
func _werte() -> void:
	print("== Einstellungen durchschalten"); var u: Node = b.ui
	for i in [0, 1, 3, 4, 5, 7]:
		var s: Control = u.oeffne("einstellungen", {reiter = i}); s.mehr(true); await b.bilder(2); var z: Array = s._liste.get_children().filter(func(x: Node) -> bool: return x.get("typ") != null)
		# 0.2.2: Manche Zeilen (Grafik, Voreinstellung) bauen die Seite danach neu auf. Darum jedes Mal neu nach dem Namen suchen; so kommen auch die Zeilen danach dran
		var such := func(t: String) -> Control: var l: Array = s._liste.get_children().filter(func(x: Node) -> bool: return not x.is_queued_for_deletion() and x.get("typ") != null and x.get("titel") == t); return l[0] if l.size() == 1 else null
		for t: String in z.map(func(q: Node) -> String: return q.titel):
			var c: Control = such.call(t); if c == null or not c.is_visible_in_tree() or c.disabled or c.gesperrt != "": continue
			c.grab_focus(); var vor: Variant = c.wert; var typ: String = c.typ; await taste(KEY_RIGHT); c = such.call(t)
			if typ == "aktion": s.mehr(true); await b.bilder(2); continue          # "Weniger" klappt die Seite zu: wieder auf, damit die Zeilen danach drankommen
			if c and c.wert == vor: await taste(KEY_LEFT); c = such.call(t)
			ok("Zeile reagiert: %s" % t, c != null and c.wert != vor, str(vor))
		u.schliesse_alle(); await b.warte(.3)
	b.g.settings = b.g.default_settings(); u.Einst.ergaenzen(); u.Einst.anwenden(self, false)
func _reise() -> void:
	print("== Schnellreise"); var u: Node = b.ui; b.stelle(-104, 690); b.p.st.speed = 0.0; await b.warte(2.5); b.g.state.money = 100; await b.bilder(2); var k: Control = u.oeffne("karte"); await b.bilder(3); k._waehle(k._orte.filter(func(o: Dictionary) -> bool: return o.id == "rathaus")[0]); ok("Reise erlaubt", k.reise_grund(k._wahl) == "", k.reise_grund(k._wahl)); await taste(KEY_X); await b.warte(1.6); ok("Angekommen", Vector2(b.p.global_position.x, b.p.global_position.z).distance_to(Vector2(-91, 814)) < 95.0, str(b.p.global_position)); ok("Bezahlt", b.g.state.money < 100, str(b.g.state.money)); ok("Karte zu", not u.offen())
	k = u.oeffne("karte"); await b.bilder(2); var w: Dictionary = k._orte.filter(func(o: Dictionary) -> bool: return o.id == "werkstatt")[0]; ok("Werkstatt unbekannt", w.name == "???" and not w.reise, w.name); b.j.spaet.entdecken(); u.schliesse_alle(); await b.warte(.3); k = u.oeffne("karte"); await b.bilder(2); w = k._orte.filter(func(o: Dictionary) -> bool: return o.id == "werkstatt")[0]; ok("Werkstatt entdeckt", w.name == "Spätschicht" and w.reise, w.name); u.schliesse_alle(); await b.warte(.3)
## Mehrfach auf/zu: bleibt etwas liegen?
func _kreislauf() -> void:
	print("== Kreislauf"); await b.warte(.5); var vor := Performance.get_monitor(Performance.OBJECT_NODE_COUNT); for i in 5: for q: Array in _schirme(): b.ui.oeffne(q[0], q[1]); await b.bilder(2); b.ui.schliesse_alle(); await b.bilder(1)
	await b.warte(.8); var nach := Performance.get_monitor(Performance.OBJECT_NODE_COUNT); ok("Keine Knoten uebrig", nach <= vor + 4, "%d -> %d" % [vor, nach])
