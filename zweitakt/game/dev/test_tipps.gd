extends SceneTree
## Prueft Tasten-Tipps (scripts/ui/tipps.gd) und den Platz der Meldungen (scripts/ui/meldungen.gd). Aufruf: godot --headless --path . --script res://dev/test_tipps.gd
var b: RefCounted; var gut := 0; var schlecht := 0; var h: Control; var T: RefCounted; var gesehen: Array = []
func _initialize() -> void: _run.call_deferred()
func ok(w: String, an: bool, i := "") -> void:
	if an: gut += 1
	else: schlecht += 1; print("  FEHLER ", w, "   ", i)
func _run() -> void:
	b = load("res://dev/ui_buehne.gd").new(self); h = b.ui.hud; T = h.tipps; b.ui.show_menu(); await b.bilder(4)
	if not "--meldungen" in OS.get_cmdline_user_args(): await _erste_fahrt(); await _bedarf(); await _echt()
	else: b.ui.start_game()          # --meldungen: nur der zweite Teil
	await _meldungen(); b.zurueck(); print("test_tipps: %d gut, %d Fehler" % [gut, schlecht]); quit(1 if schlecht else 0)
func frisch(gelernt: Array, neu := false) -> void:
	for x: String in ["gas", "bremse", "links", "rechts", "kupplung", "reset", "kamera", "handbremse", "springen"]: Input.action_release(x)
	b.g.settings.gelernt = gelernt; b.g.settings.tipps = "selten"; h.auftrag = {}; h.ziel = Vector2.INF; h._za = 0.0; h._tat = {}; h._defekt = []; h._stunde = 15.0; var st: RefCounted = b.p.st; st.speed = 0.0; st.wheelie = false; st.stoppie = false; st.automatik = true; st.crashed = false; st.headlight = true; st.elektro = false; T.neu_start(neu); gesehen = []
## Spielzeit vorspulen und mitschreiben, welche Tipps im Bild standen
func fahre(s: float) -> void:
	for i in int(s / .05): T.takt(.05, b.p); if T.id != "" and T.a > .3 and (gesehen.is_empty() or gesehen.back() != T.id): gesehen.append(T.id)
func tue(t: Array, s: float, v := 8.0) -> void: b.p.st.speed = v; for x: String in t: Input.action_press(x); await process_frame; fahre(s); for y: String in t: Input.action_release(y); await process_frame
func _erste_fahrt() -> void:
	print("== Erste Fahrt"); b.g.settings.gelernt = ["handy"]; h.visible = false; frisch(["handy"], true); ok("Neues Spiel vergisst nur die Grundtasten", b.g.settings.gelernt == ["handy"])
	fahre(1.0); ok("Am Anfang erst nichts", gesehen.is_empty(), str(gesehen)); fahre(20.0); ok("Dann nur Gas, bis man faehrt", gesehen == ["gas"] and T.id == "gas", str(gesehen))
	await tue(["gas"], .6); ok("Gas gelernt, Haken steht", T.gelernt("gas") and T._fertig and T._haken > 0.0); await tue(["gas"], 3.0); ok("Danach nur Lenken", gesehen == ["gas", "lenken"] and T.id == "lenken", str(gesehen))
	await tue(["gas", "links"], .6); await tue(["gas"], 3.0); ok("Danach nur Bremsen", T.id == "bremse" and gesehen.size() == 3, str(gesehen)); await tue(["bremse"], .5); await tue(["gas"], 5.0); ok("Dann Ruhe", T.id == "", T.id); await tue(["gas"], 6.0); ok("Kupplung kommt mit Abstand", T.id == "kupplung", str(gesehen))
	b.ev.wheelie_live.emit(4.0, 1.0, 30.0); await tue(["gas"], 2.0); ok("Wheelie geschafft", T.gelernt("kupplung") and T.id == ""); await tue(["gas"], 30.0); ok("Stoppie erst nach dem ersten Wheelie", gesehen.back() == "stoppie", str(gesehen))
	frisch([], true); await tue(["gas"], .4); await tue(["gas", "rechts"], .4); await tue(["bremse"], .35); await tue(["gas"], 3.0); ok("Wer es kann, sieht nichts", gesehen.is_empty(), "%s %s %s" % [gesehen, b.g.settings.gelernt, T._tut]);
	frisch(["gas", "lenken", "bremse", "kupplung", "stoppie", "karte", "handy", "kamera", "springen"]); await tue(["gas"], 400.0); ok("Alles gelernt: nie wieder etwas", gesehen.is_empty(), str(gesehen))
	frisch([]); b.g.settings.tipps = "aus"; await tue([], 60.0); ok("Tipps aus: keiner", gesehen.is_empty(), str(gesehen))
func _bedarf() -> void:
	print("== Nur bei Bedarf"); var alle := ["gas", "lenken", "bremse", "kupplung", "stoppie", "springen"]
	frisch(alle.slice(0, 5)); await tue(["gas"], 40.0); ok("Springen draengt sich nicht vor", gesehen.is_empty(), str(gesehen)); await tue(["gas"], 30.0); ok("Alter Spielstand: Springen wird einmal gezeigt", gesehen == ["springen"], str(gesehen)); await tue(["gas"], 60.0); ok("Springen nur einmal", gesehen.count("springen") == 1, str(gesehen))
	frisch(alle.slice(0, 5)); await tue(["gas", "springen"], .3); await tue(["gas"], 80.0); ok("Schon gesprungen: kein Tipp", not "springen" in gesehen and T.gelernt("springen"), str(gesehen))
	frisch(alle); await tue(["gas"], 100.0); ok("100 s frei gefahren: nichts", gesehen.is_empty(), str(gesehen)); await tue(["gas"], 60.0); ok("Nach 150 s ohne Auftrag: Handy", gesehen == ["handy"], str(gesehen)); await tue(["gas"], 200.0); ok("Handy nur einmal", gesehen == ["handy"], str(gesehen))
	frisch(alle); h.auftrag = b.auftrag(); await tue(["gas"], 9.0); ok("Auftrag mit Ziel: Karte", gesehen == ["karte"], str(gesehen)); b.ui.im_spiel = true; b.ui.oeffne("karte"); await b.bilder(2); ok("Karte geoeffnet = gelernt", T.gelernt("karte")); b.ui.schliesse_alle(); b.ui.im_spiel = false; h.visible = false; await b.bilder(2)
	frisch(alle); b.ev.toast.emit("Nachricht", "Yusuf: Hast du Zeit?", "nachricht"); await tue(["gas"], 5.0); ok("Nachricht: Handy", gesehen == ["handy"], str(gesehen)); b.ui.meldungen.leeren()
	frisch(alle); await tue(["gas"], 6.0, 0.0); ok("Haengt fest: Zuruecksetzen", gesehen == ["reset"], str(gesehen)); await tue(["gas"], 60.0, 0.0); ok("Kommt mit Abstand wieder", gesehen.count("reset") <= 3, str(gesehen)); frisch(alle); await tue(["bremse"], 6.0, 0.0); ok("Stehen und bremsen: nichts", gesehen.is_empty(), str(gesehen))
	frisch(alle); await tue(["bremse"], 5.0, -1.5); ok("Rueckwaerts: Blick nach hinten", gesehen == ["kamera"], str(gesehen)); frisch(alle); h._stunde = 23.0; b.p.st.headlight = false; await tue(["gas"], 4.0); ok("Dunkel ohne Licht", gesehen == ["licht"], str(gesehen)); b.p.st.headlight = true; await tue(["gas"], 3.0); ok("Licht an: Tipp weg", T.id == "", T.id)
	frisch(alle); b.p.st.automatik = false; b.p.st.shift_hint = 1.0; await tue(["gas"], 3.0); ok("Von Hand und Drehzahl oben: Gang hoch", gesehen == ["hoch"], str(gesehen)); b.p.st.shift_hint = 0.0; b.p.st.automatik = true
	frisch(alle); h._tat = {id = "x"}; h.auftrag = b.auftrag(); await tue(["gas"], 12.0); ok("Andere Taste im Bild: Tipp wartet", gesehen.is_empty(), str(gesehen)); h._tat = {}; await tue(["gas"], 3.0); ok("danach kommt er", gesehen == ["karte"], str(gesehen)); frisch(alle)
## Mit der echten Anzeige: nie zwei Tasten-Tafeln zugleich
func _echt() -> void:
	print("== In der Anzeige"); b.g.state.km = 0.0; b.g.settings.gelernt = []; h.visible = true; b.ui.start_game(); b.p.st.speed = 0.0; b.ev.zone_entered.emit("werkstatt", {}); await b.warte(.8); ok("Werkstatt-Taste draengt sich nicht vor", h._za <= .01, str(h._za)); b.ev.zone_left.emit("werkstatt"); await b.warte(1.4); ok("Gas im Bild", T.id == "gas" and T.a > .9, "%s %.2f" % [T.id, T.a])
	b.ev.zone_entered.emit("werkstatt", {}); await b.warte(.6); ok("Start vor der Werkstatt: Gas geht vor", T.a > .9 and h._za <= .01, "%.2f %.2f" % [T.a, h._za]); Input.action_press("gas"); b.p.st.speed = 3.0; await b.warte(1.6); Input.action_release("gas"); b.p.st.speed = 0.0; await b.warte(1.2); ok("Dann die Werkstatt-Taste, Tipp wartet", h._za > .9 and T.a <= .01, "%.2f %.2f %s" % [h._za, T.a, T.id])
	b.ev.zone_left.emit("werkstatt"); await b.warte(1.4); ok("Weg von der Werkstatt: Lenken", T.id == "lenken" and T.a > .9, "%s %.2f" % [T.id, T.a])
	for q: Array in [[Vector2i(1920, 1080), 1.0], [Vector2i(1280, 720), 1.3], [Vector2i(1024, 768), 1.0], [Vector2i(3440, 1440), 1.0]]:
		root.size = q[0]; b.g.settings.ui_skala = q[1]; b.ui.Einst.skala(self); await b.bilder(3); h.set_process(false)          # still stehen lassen: auf einem vollen Rechner waere der Tipp sonst nach einem Bild schon wieder weg
		for k: String in T.TEXT: T.id = k; T._t = 0.0; T._fertig = false; T.a = 1.0; T.bild.modulate.a = 1.0; b.g.settings.gelernt = []; h._z.queue_redraw(); T.bild.queue_redraw(); await b.bilder(2); var l: Array = h.flaechen; var r: Rect2 = l.back(); ok("Tipp %s passt %s" % [k, q[0]], Rect2(Vector2.ZERO, h.size).encloses(r) and not r.intersects(h.mini.get_rect()) and not r.intersects(h.tacho.get_rect().grow(-14)), str(r))
	root.size = Vector2i(1920, 1080); b.g.settings.ui_skala = 1.0; b.ui.Einst.skala(self); T.neu_start(false); b.g.settings.gelernt = ["gas", "lenken", "bremse", "kupplung"]

# ------------------------------------------------------------------ Meldungen in Menues
func _blaetter(n: Node, l: Array) -> void:
	for c in n.get_children():
		if not c is Control or not c.is_visible_in_tree() or c.modulate.a < .05: continue
		var kinder: Array = c.get_children().filter(func(x: Node) -> bool: return x is Control and x.visible)
		if c is Label and c.text != "" or c is BaseButton or c is Range or c is TextureRect or c.get_script() != null and kinder.is_empty() and c.size.x > 4.0 and c.size.x < root.size.x * .9 / root.content_scale_factor: l.append(c)
		_blaetter(c, l)
func _sichtbar(c: Control) -> Rect2:                                  ## ohne das, was eine Rolle abschneidet
	var r := c.get_global_rect(); var p := c.get_parent()
	while p is Control:
		if p.clip_contents or p is ScrollContainer: r = r.intersection(p.get_global_rect())
		p = p.get_parent()
	return r
func _meldungen() -> void:
	print("== Meldungen"); var m: Control = b.ui.meldungen; b.ui.schliesse_alle(); m.leeren(); await b.bilder(3)
	b.ev.toast.emit("Döner für die Nachtschicht", "Angenommen. Der Weg ist auf der Karte.", "info"); b.ev.toast.emit("Zweite", "Noch eine.", "ok"); b.ev.toast.emit("Dritte", "Wartet.", "ok"); await b.warte(.4); ok("Beim Fahren eine oben links, zwei warten", m._liste.get_child_count() == 1 and m._warte.size() == 2 and m._liste.get_child(0).position.x < 1.0, "%d %d" % [m._liste.get_child_count(), m._warte.size()])          # seit 0.2.2 (Entwurf A): nie zwei Meldungen zugleich
	b.ui.pause(); await b.warte(.5); ok("Pause: nichts verdeckt", m._liste.get_child_count() == 0 and m._halt.size() == 3, "%d %d" % [m._liste.get_child_count(), m._halt.size()]); b.ui.zurueck(); await b.warte(.4); ok("Nach der Pause wieder da", m._liste.get_child_count() == 1 and m._warte.size() == 2 and m._liste.get_child(0).position.x < 1.0 and m._liste.get_child(0).get_meta("was")[0] == "Döner für die Nachtschicht", str(m._liste.get_child_count()))
	m.balken("GEBLITZT", "71 statt 50 km/h", Color.RED, "kamera"); await b.bilder(2); b.ui.pause(); await b.bilder(3); ok("Balken weicht der Pause", not m._mitte.get_child(0).visible); b.ui.zurueck(); await b.bilder(3); ok("und kommt wieder", m._mitte.get_child(0).visible); m.leeren()
	for q: Array in [[Vector2i(1920, 1080), 1.0], [Vector2i(1280, 720), 1.0], [Vector2i(1920, 1080), 1.3], [Vector2i(2560, 1080), 1.0], [Vector2i(1024, 768), 1.0]]:
		root.size = q[0]; b.g.settings.ui_skala = q[1]; b.ui.Einst.skala(self); await b.bilder(3)
		for n: String in ["pause", "einstellungen", "garage", "dealer", "rathaus", "lobby", "ort", "quellen", "handy", "karte"]:
			var s: Control = b.ui.oeffne(n, {id = "edeka"} if n == "ort" else {}); if s == null: continue
			await b.warte(.35); b.ev.toast.emit("Geht gerade nicht", "Dafür brauchst du erst die neue Zündung. Die gibt es beim Händler in der Stadt.", "warn"); b.ev.toast.emit("Noch etwas", "Zweite Meldung.", "ok"); await b.warte(.4); var k: Rect2 = m._liste.get_child(0).get_global_rect() if m._liste.get_child_count() else Rect2(); var l := []; _blaetter(s, l); var zu := []
			for c: Control in l: var r := _sichtbar(c); if c != s.kopf_frei and r.size.x > 8.0 and r.size.y > 8.0 and r.grow(-3).intersects(k): zu.append("%s %s %s" % [c.get("text") if c.get("text") else c.get_class(), c.get_script().resource_path.get_file() if c.get_script() else "", r])
			var kopf: bool = s.kopf_frei != null; ok("%s %s x%.1f: Meldung da und im Bild" % [n, q[0], q[1]], k.size.x > 200.0 and Rect2(Vector2.ZERO, m.size).encloses(k), str(k)); ok("%s %s x%.1f: verdeckt nichts" % [n, q[0], q[1]], zu.is_empty(), "%s auf %s" % [k, str(zu.slice(0, 4))])
			if kopf and q[0] == Vector2i(1920, 1080): ok("%s: eine Karte, der Rest wartet" % n, m._liste.get_child_count() == 1 and m._warte.size() == 1)
			b.ui.schliesse_alle(); m.leeren(); await b.bilder(3)
	root.size = Vector2i(1920, 1080); b.g.settings.ui_skala = 1.0; b.ui.Einst.skala(self)
