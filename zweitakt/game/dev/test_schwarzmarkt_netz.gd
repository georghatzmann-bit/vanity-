extends "res://dev/test_maxi_netz.gd"
## BOELLER ONLINE mit drei echten Prozessen auf diesem Rechner: Wirt (dieser Prozess), Spieler 2 zuendet an, Spieler 3 kommt erst dazu, waehrend die Schnur schon brennt.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://dev/test_schwarzmarkt_netz.gd
var bo: Node3D; var knalle := []; var gesehen := []
func kind(k: int) -> int: var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", ordner + "/p%d.log" % k, "--script", "res://dev/test_schwarzmarkt_netz.gd", "--", "--nr=%d" % k, "--ordner=" + ordner]); kinder.append(pid); return pid
func _bericht() -> void:
	if bo == null: return
	for q: Dictionary in bo._l:
		var i: int = (q.k as Node).get_instance_id()
		if gesehen.all(func(x: Dictionary) -> bool: return x.i != i): gesehen.append({i = i, s = q.s, o = [q.k.global_position.x, q.k.global_position.z], eigen = q.eigen, zeit = Time.get_unix_time_from_system()})
	if nr == 1 or Time.get_ticks_msec() < _schr: return
	_schr = Time.get_ticks_msec() + 50; var fa := FileAccess.open(ordner + "/s%d.neu" % nr, FileAccess.WRITE); fa.store_string(JSON.stringify({online = n.online, da = n.players.size(), g = gesehen, k = knalle, liegt = bo._l.size(), wer = kern.wer if "wer" in kern else ""})); fa.close(); DirAccess.rename_absolute(ordner + "/s%d.neu" % nr, ordner + "/s%d.json" % nr)
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	PORT = 24951; nr = int(args.get("nr", "1")); ordner = args.get("ordner", OS.get_user_data_dir() + "/boellernetz"); DirAccess.make_dir_recursive_absolute(ordner); Engine.max_fps = 60
	g = root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.state = g.new_state(); g.state.hour = 23.0; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; g.settings.name = ["", "Wirt", "Anna", "Ben"][nr]; g.fluechtig = true
	var w := Studio.Welt.new(); root.add_child(w); w.sys = {ground = Studio.Boden.new()}; w.add_child(w.sys.ground); g.world = w; var cam := Camera3D.new(); root.add_child(cam); cam.current = true
	g.state.bikes = {"s51": g.stock_config("s51")}; g.state.current = "s51"; g.state.owned = {"s51": {}}
	boden(Vector2.ZERO); b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(g.config()); g.player = b; f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(b)
	n = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.treff_an = false; n.lan_an = false; n.wieder_s = 4.0; root.add_child(n); kern = load("res://scripts/life/freunde.gd").new(); root.add_child(kern); M = kern.leute.maxi
	bo = load("res://scripts/shop/boeller.gd").hole(); kern.knall.connect(func(o: Vector3, st: float, wr: String) -> void: knalle.append({o = [o.x, o.z], s = st, w = wr, zeit = Time.get_unix_time_from_system()}))
	await hin(Vector2(-170 + 6.0 * nr, 414), 0.0); await warte(1.2)
	if nr > 1: await _mit2(); quit(0); return
	for x in DirAccess.get_files_at(ordner): DirAccess.remove_absolute(ordner + "/" + x)
	soll(await n.host(PORT), "Runde ist auf"); kind(2); soll(await bis2(func() -> bool: return stand(2).get("da", 0) == 2, 60.0), "Spieler 2 ist drin"); await warte(1.5)
	befehl("lege 3"); soll(await bis2(func() -> bool: return gesehen.size() == 1, 10.0), "Wirt sieht den 50er von Spieler 2 brennen"); await bis2(func() -> bool: return stand(2).get("g", []).size() == 1, 3.0); var a: Dictionary = gesehen[0] if gesehen.size() else {o = [0, 0], s = 0, eigen = true, zeit = 0}; var c: Dictionary = stand(2).g[0]
	soll(int(a.s) == 3 and not a.eigen and Vector2(a.o[0], a.o[1]).distance_to(Vector2(c.o[0], c.o[1])) < .05, "gleiche Sorte, gleiche Stelle (%.3f m), %.2f s spaeter" % [Vector2(a.o[0], a.o[1]).distance_to(Vector2(c.o[0], c.o[1])), a.zeit - c.zeit]); kind(3)
	soll(await bis2(func() -> bool: return knalle.size() == 1 and stand(2).get("k", []).size() == 1, 15.0), "knallt bei beiden"); soll(absf(knalle[0].zeit - stand(2).k[0].zeit) < .4, "fast gleichzeitig (%.2f s)" % absf(knalle[0].zeit - stand(2).k[0].zeit)); soll(knalle[0].w == "Anna", "Wirt weiss, wer es war: " + str(knalle[0].w))
	soll(await bis2(func() -> bool: return stand(3).get("da", 0) == 3, 60.0), "Spieler 3 kommt dazu, nichts haengt"); await warte(1.5)
	bo.zuende(b.global_position + Vector3(2, 0, 0), 1); soll(await bis2(func() -> bool: return stand(2).get("k", []).size() == 2 and stand(3).get("k", []).size() == 1, 15.0), "Kracher vom Wirt knallt bei Spieler 2 und 3"); soll(knalle.size() == 2, "und beim Wirt genau einmal")
	befehl("lege 2"); soll(await bis2(func() -> bool: return knalle.size() == 3 and stand(3).get("k", []).size() == 2, 15.0), "Boeller von Spieler 2 kommt ueber den Wirt auch bei Spieler 3 an"); soll(stand(3).k[1].w == "Anna", "Spieler 3 weiss, von wem")
	var v := gesehen.size(); befehl("schummel"); await warte(3.0); soll(gesehen.size() == v and stand(3).g.size() == 2, "weit weg oder Unsinn geschickt: Wirt nimmt es nicht an (%d/%d)" % [gesehen.size() - v, stand(3).g.size()])
	befehl("lege 1 noch"); await bis2(func() -> bool: return gesehen.size() == v + 1, 6.0); n.leave(); soll(await bis2(func() -> bool: return stand(3).get("liegt", 9) == 0 and stand(3).get("k", []).size() == 3 and stand(2).get("k", []).size() == 4, 20.0), "Wirt weg, waehrend es brennt: es knallt trotzdem bei beiden, nichts bleibt liegen"); befehl("ende"); await warte(2.0)
	for p: int in kinder: if OS.is_process_running(p): OS.kill(p)
	print("BOELLER NETZ: %d Fehler" % fehler); quit(fehler)
func _mit2() -> void:
	soll(await n.join(Code.mache("127.0.0.1", PORT)), "drin"); var war := FileAccess.get_file_as_string(ordner + "/befehl.txt") if FileAccess.file_exists(ordner + "/befehl.txt") else ""; var e := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < e:
		await process_frame; _bericht(); var t := FileAccess.get_file_as_string(ordner + "/befehl.txt") if FileAccess.file_exists(ordner + "/befehl.txt") else ""; if t == war: continue
		war = t; if t == "ende": break
		if nr != 2: continue
		if t.begins_with("lege"): bo.zuende(b.global_position + Vector3(1.0, 0, 1.0), int(t.split(" ")[1]))
		elif t == "schummel": n._an(1, {t = "boeller", x = 400.0, y = 50.0, z = 400.0, s = 3, g = 0.0}); await warte(1.0); n._an(1, {t = "boeller", x = "a", s = [], z = {}})
