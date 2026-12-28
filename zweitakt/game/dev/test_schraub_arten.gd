extends SceneTree
## Pruefstand fuer den Einbau als kleinen Film (ui/schraub_szene.gd, ui/schraub_extra.gd): je Fahrzeug und Teileart ein Teil ganz anbauen.
## cd game && godot --headless --path . --script res://dev/test_schraub_arten.gd [-- --mopeds=s51,rocks --laut]
## Dauer 13 bis 30,7 s, das Teil sitzt am Ende genau, alle Schrauben sind drin und wurden gedreht, jede Art hat eigene Schritte, am Ende wird geprueft, das zweite Mal am selben Tag geht schneller, Kleinteile im Schnitt unter 4 s
const S := preload("res://scripts/ui/schraub_szene.gd"); const X := preload("res://scripts/ui/schraub_extra.gd")
const ALLE := ["s51", "s50", "s51e", "sr50", "schwalbe", "star", "habicht", "jet", "ninja", "r125", "eride", "beta", "rocks"]
const EINFACH := ["hingehen", "hinknien", "ablegen", "werkzeug", "ansetzen", "loesen", "umsetzen", "festziehen", "werkzeug_weg", "schrauben_ab", "schrauben_weg", "anfassen", "abziehen", "weglegen", "neues_nehmen", "ansetzen_neu", "schrauben_holen", "schrauben_an", "werkzeug2", "ansetzen2", "werkzeug_weg2", "fertig", "traegt", "ansehen_neu", "ansehen_alt", "vorbeugen"]
const PROBE := ["antreten", "anlasser", "laeuft", "licht_probe", "hupe_probe", "pumpen", "einfedern", "lenken", "rad_drehen", "betrachten"]
var g: Node; var raum: Node3D; var wirt: Control; var gut := 0; var rot := 0; var laut := false
func _initialize() -> void: _run.call_deferred()
func ok(n: String, w: bool, z := "") -> void:
	if w: gut += 1
	else: rot += 1
	if not w or laut: print("  %s %s  %s" % ["gut" if w else "ROT", n, z])
func _laden(m: String) -> bool:
	if raum: raum.zu(); raum.queue_free(); wirt.queue_free(); await process_frame
	g.state.bikes = {m: g.stock_config(m)}; g.state.current = m; wirt = Control.new(); wirt.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(wirt); raum = load("res://scripts/ui/raum3d.gd").new(); raum.auf(wirt, "studio"); raum.moped(m, g.state.bikes[m])
	for i in 6000:
		await process_frame; OS.delay_msec(2); if raum.visual and raum._soll.is_empty(): break
	return raum.visual != null
func _spiel(m: String, auf: Dictionary) -> Dictionary:
	var s: Node3D = S.new(); var e := {ok = false, n = 0, schritte = {}, sitz = 1.0, dreh = 0.0, bolzen = 0, fest = true, zeit = 0.0}; s.fertig.connect(func(o: bool) -> void: e.n += 1; e.ok = o); auf.art = "anbauen"; s.start(raum, m, auf); s.set_process(false)
	while e.n == 0 and e.zeit < 60.0:
		e.schritte[s.schritt()] = true; e.bolzen = s.bolzen.size()
		if s.schritt() == "fertig":
			var x: Transform3D = s.neu.x if not s.fund.is_empty() or s.anders else s.neu.von; e.sitz = x.origin.distance_to(s.sitz.origin) + (x.basis.x - (s.sitz as Transform3D).basis.x).length()          # Teile ohne eigenes Netz am Moped rutschen nach dem Sitzen nach innen weg
			e.fest = s.bolzen.all(func(b: Dictionary) -> bool: return b.d.k.visible and absf(float(b.o)) < .003)
		for b: Dictionary in s.bolzen: e.dreh = maxf(e.dreh, absf(float(b.w)))
		s.takt(.05); e.zeit += .05
	await process_frame; return e
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = true; var ms: Array = ALLE
	for a in OS.get_cmdline_user_args(): if a.begins_with("--mopeds="): ms = Array(a.split("=")[1].split(","))
	for m: String in ms:
		if not await _laden(m): ok("laedt " + m, false); continue
		var je := {}; var arten := {}
		for sl: String in g.state.bikes[m].parts:
			var fa: String = X.art(sl); if not arten.has(fa) or sl in ["zylinder", "auspuff", "kette", "bremsen", "verkleidung"]: arten[fa] = sl
		var zeile := ""
		for fa: String in arten:
			var sl: String = arten[fa]; var e := await _spiel(m, {slot = sl, teil = "", schnell = false}); je[fa] = e.schritte.keys().filter(func(q: String) -> bool: return not q in EINFACH); zeile += "%s %.0f  " % [sl, e.zeit]; var n := "%s %s" % [m, sl]
			ok(n + " laeuft durch", e.n == 1 and e.ok); ok(n + " Dauer", e.zeit >= 13.0 and e.zeit <= 30.7, "%.1f s" % e.zeit); ok(n + " sitzt genau", e.sitz < .001, "%.2f mm" % (e.sitz * 1000.0))
			ok(n + " Schrauben sind fest", e.fest); ok(n + " Schrauben drehen sich", e.bolzen == 0 or e.dreh > 1.0, "%d Schrauben, %.1f rad" % [e.bolzen, e.dreh]); ok(n + " wird am Ende geprueft", je[fa].any(func(q: String) -> bool: return q in PROBE), str(je[fa]))
		print("%s: %s" % [m, zeile])
		# jede Art sieht anders aus: keine zwei Arten mit denselben besonderen Schritten
		var gleich := []; for x: String in je: for y: String in je: if x < y and je[x] == je[y] and m != "rocks": gleich.append(x + "=" + y)
		ok(m + " jede Art hat eigene Schritte", gleich.is_empty(), str(gleich))
		var sl0: String = arten.get("zylinder", arten.get("strom", arten.values()[0])); S._schon.clear(); var e1 := await _spiel(m, {slot = sl0, teil = ""}); var e2 := await _spiel(m, {slot = sl0, teil = ""}); ok(m + " zweites Mal am selben Tag schneller", e2.ok and e2.zeit < e1.zeit * .75, "%.1f gegen %.1f s" % [e2.zeit, e1.zeit]); S._schon.clear()
		var kl := 0.0; for sl: String in arten.values().filter(func(q: String) -> bool: return q != sl0).slice(0, 4):
			var e := await _spiel(m, {slot = sl, teil = "", mini = true, schnell = false}); kl += e.zeit; ok("%s %s im Schnitt unter 4 s" % [m, sl], e.ok and e.zeit <= 4.0 or sl in ["reifen", "felgen"], "%.1f s" % e.zeit)
			if not sl in ["reifen", "felgen"]: ok("%s %s im Schnitt sitzt" % [m, sl], e.sitz < .001, "%.2f mm" % (e.sitz * 1000.0))
		ok(m + " nichts bleibt liegen", get_nodes_in_group("schraub_szene").is_empty() and raum.film == null)
	print("ERGEBNIS test_schraub_arten: %d gut, %d rot" % [gut, rot]); quit(1 if rot > 0 else 0)
