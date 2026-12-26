extends SceneTree
## Musik im Verlauf pruefen: Sender, Stueckwechsel am Ende, Verfolgung und zurueck, Radio aus. Der Pegel des Musik-Busses wird die ganze Zeit mitgeschrieben: kein Loch, kein Sprung.
##   Aufruf: godot --headless --path game --audio-driver Dummy --script res://dev/test_musik.gd      (eigener leerer Spielstand-Ordner: XDG_DATA_HOME=$(mktemp -d)), Dauer rund 60 s
var b: RefCounted; var g: Node; var ev: Node; var sfx: Node; var m: Node; var fehler := 0; var gut := 0
func _initialize() -> void: _run.call_deferred()
func ok(was: String, stimmt: bool, wert := "") -> void:
	if stimmt: gut += 1
	else: fehler += 1
	print(("  ok      " if stimmt else "  FEHLER  ") + was + ("" if wert == "" else "   " + wert))
## Hoechster Pegel je halbe Sekunde
func verlauf(sek: float) -> Array:
	var i := AudioServer.get_bus_index("Musik"); var l: Array = []; var ende := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < ende:
		var t := Time.get_ticks_msec() + 500; var p := -99.0
		while Time.get_ticks_msec() < t: await process_frame; p = maxf(p, maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)))
		l.append(snappedf(p, .1))
	return l
func stelle() -> float: return m._p[m._a].get_playback_position()

func _run() -> void:
	b = load("res://dev/ui_buehne.gd").new(self); g = b.g; ev = root.get_node("Events"); root.size = Vector2i(1280, 720); sfx = load("res://scripts/audio/sfx.gd").new(); root.add_child(sfx); m = load("res://scripts/audio/music.gd").new(); root.add_child(m)
	g.settings.vol_music = 1.0; g.settings.vol_master = 1.0; sfx.apply_volumes()
	print("== Menue"); g.in_menu = true; m.set_mode("menue"); await b.warte(2.0); ok("ruhiges Stueck", m.current in m.MENUE, "%s von %s" % [m.title(), m.von()]); var v: Array = await verlauf(1.5); ok("man hoert es", v.max() > -30.0, str(v))
	print("== Fahrt"); g.in_menu = false; m.set_mode("fahrt"); m.set_intensity(1.0); await b.warte(1.5)
	for i in m.STATIONS.size():
		m.waehle(i); m.set_intensity(1.0); await b.warte(1.2); var l: Array = m.STATIONS[i][1] if i > 0 else m.FAHRT
		if i == m.AUS: ok("Radio aus", m.current == "-" and m.title() == "" and (await verlauf(1.0)).max() < -60.0); continue
		v = await verlauf(1.0); ok(m.STATIONS[i][0], m.current in l and v.max() > -32.0, "%s von %s  %s" % [m.title(), m.von(), v])
	print("== Am Ende eines Stuecks kommt das naechste, ohne Loch"); m.waehle(1); await b.warte(1.5); var alle := {}
	for i in 3:
		var vor: String = m.current; alle[vor] = true; m._p[m._a].seek(m._p[m._a].stream.get_length() - 3.0); m._played = 9.0; v = await verlauf(4.5); ok("%s -> %s" % [vor, m.current], m.current != vor and m.current in m.STATIONS[1][1] and v.max() > -30.0, str(v))
		var loch := 0
		for x: float in v: loch += int(x < -50.0)
		ok("hoechstens eine halbe Sekunde still", loch <= 1, "%d halbe Sekunden unter -50 dB" % loch)
	ok("alle drei Stuecke des Senders waren dran", alle.size() == 3, str(alle.keys()))
	print("== Verfolgung"); m._p[m._a].seek(40.0); await b.warte(.3); var lied: String = m.current; ev.wanted_changed.emit(1); await b.warte(.6); ok("Stufe 1: Radio laeuft weiter", m.current == lied)
	ev.wanted_changed.emit(2); v = await verlauf(2.0); ok("ab Stufe 2 Spannung", m.current in m.JAGD and v.max() > -30.0, "%s  %s" % [m.title(), v]); var jagd: String = m.current
	ev.wanted_changed.emit(0); await b.warte(3.0); ok("klingt noch nach", m.current == jagd); v = await verlauf(6.0); ok("dann wieder das Radio, an derselben Stelle", m.current == lied and stelle() > 40.0 and stelle() < 60.0, "%s bei %.0f s  %s" % [m.title(), stelle(), v])
	ev.wanted_changed.emit(3); await b.warte(.8); ok("naechste Jagd: anderes Stueck", m.current in m.JAGD and m.current != jagd, m.title()); ev.wanted_changed.emit(0)
	m.waehle(m.AUS); ev.wanted_changed.emit(3); await b.warte(.8); ok("Radio aus bleibt aus, auch bei der Jagd", m.current == "-")
	print("== Zurueck ins Menue"); m.radio(true); g.in_menu = true; await b.warte(1.5); ok("Menuestueck", m.current in m.MENUE and not m.verfolgt(), m.title())
	print("ERGEBNIS: %d gut, %d Fehler" % [gut, fehler]); quit(1 if fehler else 0)
