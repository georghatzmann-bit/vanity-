extends SceneTree
## LAENGERE JAGD: Nachsuche ohne Blaulicht (scripts/life/polizei_nachsuche.gd), bestellte Jagd, Ruhe, wer nie gesucht oder mitgenommen wird. Ohne Bild, unter 2 Minuten.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_polizei_jagd2.gd
var g: Node; var bike: Node3D; var f: Node3D; var w: Node3D; var pol: Node3D; var gut := 0; var rot := 0; var zust: Array[String] = []; var weg_n := 0
func _initialize() -> void: _run.call_deferred()
func ok(n: String, x: bool, info := "") -> void:
	if x: gut += 1
	else: rot += 1
	print("   %s %s  %s" % ["OK    " if x else "FEHLER", n, info])
func takte(n: int) -> void: for i in n: await physics_frame
func bis(n: int, c: Callable) -> bool:
	for i in n:
		await physics_frame; if c.call(): return true
	return false
func _neu(hart := "normal") -> void:
	if is_instance_valid(pol): pol.queue_free(); await takte(3)
	g.settings.polizei = hart; g.state.erase("verwahrt"); g.state.erase("recht"); load("res://scripts/law/zulassung.gd").vergessen(); f.halt.clear(); if f.zustand != f.Z.FAHREN: f.aufs_moped()
	bike.set_input_enabled(true); bike.teleport(Vector3(0, w.sys.ground.ground_y(0, 804) + .05, 804), 2.95); await takte(40); pol = load("res://scripts/life/police.gd").new(); pol.bilder = false; w.add_child(pol); pol.setup(w); zust.clear(); weg_n = 0
	pol.zustand_neu.connect(func(n: String, _d: Dictionary) -> void: zust.append(n)); pol.abgehaengt.connect(func(_s: float) -> void: weg_n += 1); await takte(20)
func _run() -> void:
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = true; load("res://scripts/core/input_setup.gd").setup(); w = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["ground"]); g.world = w; g.in_menu = false
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); var c := Camera3D.new(); root.add_child(c); c.make_current()
	for h: Array in [["locker", 1], ["normal", 2], ["hart", 2]]: await _nachsuche(h[0], h[1])
	await _bestellt(); await _ruhe(); await _wer(); print("ERGEBNIS polizei_jagd2: %d gut, %d rot" % [gut, rot]); quit(1 if rot else 0)
func _faehrt_nach() -> Array: return pol.wagen.filter(func(x: Node3D) -> bool: return pol.nachsuche.hat(x))
func _nachsuche(h: String, zahl: int) -> void:
	print("\n== Nachsuche ", h); await _neu(h); ok("bestellte Jagd beginnt", pol.bestelle_jagd(2) and pol.phase == pol.Ph.VERFOLGUNG); await takte(60); ok("sieht_mich waehrend der Jagd ist ein bool", pol.sieht_mich() is bool)
	pol.sieht = false; pol.ausser_sicht = 9.0; bike.teleport(Vector3(-400, w.sys.ground.ground_y(-400, 250) + .05, 250), 0.0); await takte(2); pol.ausser_sicht = 9.0; var letzt: Vector2 = pol.letzte.pos; pol.give_up(); pol.nachsuche._haus = letzt + Vector2(210, 0); ok("abgehaengt gemeldet", weg_n == 1 and pol.phase == 0); ok("sieht_mich danach nicht", not pol.sieht_mich()); await takte(30)
	var n := _faehrt_nach(); ok("%d Wagen suchen nach" % zahl, n.size() <= zahl and n.size() >= 1, "%d" % n.size()); var schnell := 0.0; var laut := false; var haus: Vector2 = pol.nachsuche._haus; var nah := 1e9
	var t := 0.0; var max_s: float = pol.Nachsuche.DAUER[h]
	while pol.nachsuche.an and t < max_s + 60.0:
		await physics_frame; t += 1.0 / 60.0; if int(t * 60) % 30 == 0: for x: Node3D in _faehrt_nach(): laut = laut or x.sonder; schnell = maxf(schnell, absf(x.v)); if pol.nachsuche._z.has(x.nr): nah = minf(nah, (pol.nachsuche._z[x.nr].ort as Vector2).distance_to(haus))
	ok("sie hoert von selbst auf", not pol.nachsuche.an and t > max_s * .5 and t < max_s + 30.0, "nach %.0f s (%.0f)" % [t, max_s]); ok("ohne Blaulicht, ruhig", not laut and schnell < 17.0, "%.0f km/h" % (schnell * 3.6)); await takte(60); ok("danach alle wieder normal", _faehrt_nach().is_empty() and pol.phase == 0); ok("Ziele nie am eigenen Haus", nah > 119.0, "%.0f m" % nah)
func _bestellt() -> void:
	print("\n== bestellte Jagd"); await _neu(); ok("geht einmal", pol.bestelle_jagd(3, 8.0)); ok("nicht zweimal", not pol.bestelle_jagd(2)); ok("Stufe mindestens 3", pol.stufe >= 3, str(pol.stufe)); bike.teleport(Vector3(-900, w.sys.ground.ground_y(-900, -1100) + .05, -1100), 0.0); ok("endet nach der Zeit", await bis(60 * 30, func() -> bool: return pol.phase == 0)); ok("danach keine Nachsuche", not pol.nachsuche.an); await _neu("aus"); ok("Polizei aus: keine Jagd", not pol.bestelle_jagd(2))
func _ruhe() -> void:
	print("\n== Ruhe"); await _neu(); pol.bestelle_jagd(3); await takte(60); pol.ruhe(); ok("Jagd vorbei, nichts bezahlt", pol.phase == 0 and pol.stufe == 0 and not g.state.has("recht")); ok("Eingabe frei", bike.input_enabled and f.halt.is_empty()); ok("keine Nachsuche", not pol.nachsuche.an); await _neu(); pol.nachsuche.beginne(Vector2(0, 804), 90.0, 1); await takte(30); pol.ruhe(); ok("Nachsuche hoert sofort auf", not pol.nachsuche.an)
func _wer() -> void:
	print("\n== wer nie gesucht wird"); await _neu(); bike.add_to_group("unantastbar"); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); f._versetze(bike.global_position + Vector3(60, 0, 20)); pol.zuf.nach = 60.0; pol.wagen[0].p = Vector2(3, 804); 
	for i in 60 * 6:
		if i % 15 == 0: pol.zuf._fund(.25, false)
		await physics_frame
	ok("unantastbares Moped bleibt stehen", pol.zuf.vor.is_empty() and not g.state.has("verwahrt")); bike.remove_from_group("unantastbar")
