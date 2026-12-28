extends SceneTree
## RUCKELN IN DER WERKSTATT messen (ohne Bild): Zeit je Klick und laengstes Bild danach, beim Oeffnen, Blaettern, Teilwechsel, Rollen, Suchen, Kaufen und Einbauen.
##   godot --headless --path . --script res://dev/pruef_garage.gd -- [--nur=s51,eride,jet] [--runden=3]
## Grenzen: Klick unter 8 ms Skript, kein Bild ueber 25 ms. Oeffnen zaehlt extra (das Moped selbst wird dabei aufgebaut). Der Rechner im Netz teilt sich die Kerne: deshalb zaehlt das beste von drei Malen, das erste Mal (mit Laden) steht daneben
var b: RefCounted; var _schlimm := []; var _name := ""; var _best := {}; var _folge := []
func _initialize() -> void: _run.call_deferred()
func mess(n: String, tu: Callable, bilder := 24, zaehlt := true) -> void:
	await process_frame; await process_frame
	var t := Time.get_ticks_usec(); tu.call(); var klick := Time.get_ticks_usec() - t; var lang := 0; var a := Time.get_ticks_usec()
	for i in bilder: await process_frame; var j := Time.get_ticks_usec(); lang = maxi(lang, j - a); a = j
	var k := _name + " " + n; if not _best.has(k): _best[k] = [klick, lang, klick, lang, zaehlt]; _folge.append(k)
	_best[k][2] = mini(_best[k][2], klick); _best[k][3] = mini(_best[k][3], lang)
func ruhe(s: Control) -> void: var t := Time.get_ticks_msec(); while (not s.ruhig() or s._rtask >= 0) and Time.get_ticks_msec() - t < 15000: await process_frame
func _run() -> void:
	var nur := ["s51", "eride", "jet"]; for x in OS.get_cmdline_user_args(): if x.begins_with("--nur="): nur = Array(x.trim_prefix("--nur=").split(","))
	b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); await b.warte(.5); await b.ui.show_menu(); await b.warte(.3); b.ui.start_game(); await b.warte(.5); b.g.state.money = 90000; var U: GDScript = load("res://scripts/ui/umbau.gd"); var runden := 3; for x in OS.get_cmdline_user_args(): if x.begins_with("--runden="): runden = int(x.trim_prefix("--runden="))
	for q in nur.size() * runden:
		var bi: String = nur[q % nur.size()]; _name = bi; b.g.state.bikes[bi] = b.g.stock_config(bi); b.g.state.owned[bi] = {}; b.g.state.current = bi; await b.bilder(20)
		await mess("Oeffnen", func() -> void: b.ui.oeffne("garage", {moped = bi}), 90, false); var s: Control = b.ui.oberster(); var t := Time.get_ticks_msec(); await ruhe(s); if q < nur.size(): print("%s: Vorschlag fertig nach %d ms: %s" % [bi, Time.get_ticks_msec() - t, s._rat])
		for gr: Dictionary in U.gruppen(bi): await mess("Werkstatt " + gr.id, s._gruppe_an.bind(gr.id)); await ruhe(s)
		await mess("Seite Laden", s._wechsel.bind(1)); await ruhe(s)
		for gr: Dictionary in U.gruppen(bi):
			if gr.id == "profi": continue
			await mess("Laden " + gr.id, s._gruppe_an.bind(gr.id)); await ruhe(s)
			if s.offen == "" and s._slots().size() > 0: await mess("  Platz " + s._slots()[0], s._platz_an.bind(s._slots()[0])); await ruhe(s)
			var l: Array = s._ware(s.offen) if s.offen != "" else []; var i := 0
			for id: String in l.slice(0, 3): i += 1; await mess("  Teil %d (%s)" % [i, id], s._waehle.bind(id), 60); await ruhe(s)
			if gr.id == "auspuff" and l.size() > 0: s._waehle(l[0]); await ruhe(s); await mess("  Kaufen " + l[0], s._kaufen.bind(l[0])); await ruhe(s); await mess("  Einbauen", s._anbauen.bind([l[0]], l[0]), 60); if s._szene_da(): s._szene.ueberspringen()          # 0.2.5: Einbauen zeigt erst den Film
			await ruhe(s)
		s._gruppe_an("raeder"); await ruhe(s); await mess("Rollen", func() -> void: s._lr.scroll_vertical += 300)
		await mess("Suche", func() -> void: s._such.text = "auspuff" if bi != "eride" else "kette"; s._suche(s._such.text)); await ruhe(s); s._such.text = ""; s._suche("")
		for i in [2, 3, 4]: await mess("Seite " + s.SEITEN[i], s._wechsel.bind(i)); await ruhe(s)
		b.ui.schliesse_alle(); await b.warte(.4)
	print("%-34s %20s   %20s" % ["Klick / laengstes Bild in ms", "erstes Mal", "bestes Mal"]); var n := 0
	for k: String in _folge:
		var x: Array = _best[k]; var zu_viel: bool = x[4] and (x[2] > 8000 or x[3] > 25000); if zu_viel: n += 1
		print("%-34s %9.1f / %8.1f   %9.1f / %8.1f%s" % [k, x[0] / 1000.0, x[1] / 1000.0, x[2] / 1000.0, x[3] / 1000.0, "   ZU VIEL" if zu_viel else ""])
	print("ueber der Grenze: %d von %d" % [n, _folge.size()]); b.zurueck(); quit()
