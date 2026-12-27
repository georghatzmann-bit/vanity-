extends "res://dev/test_maxi.gd"
## MAXI ONLINE mit drei echten Prozessen auf diesem Rechner: Wirt (dieser Prozess, fuehrt), Spieler 2 hilft, Spieler 3 kommt erst waehrend der Fahrt dazu.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://dev/test_maxi_netz.gd
## Geprueft: Wunsch kommt an, alle sehen dieselbe Phase, Geld nur beim Helfer, Ort unterwegs stimmt ueberein, wer spaet kommt, sieht ihn fahren, Helfer weg oder Wirt weg haengt nichts.
const Code := preload("res://scripts/net/code.gd")
var PORT := 24933; var n: Node; var nr := 1; var ordner := ""; var kinder := []; var args := {}
func warte(sek: float) -> void: await bis2(func() -> bool: return false, sek)
func bis2(c: Callable, sek: float) -> bool:
	var e := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < e: await process_frame; _bericht(); if c.call(): return true
	return false
var _schr := 0
func _bericht() -> void:
	if nr == 1 or Time.get_ticks_msec() < _schr: return
	_schr = Time.get_ticks_msec() + 50; var d := {online = n.online, z = M.z, ort = [M.fahrer.ort.x, M.fahrer.ort.y], v = M.fahrer.v, zeit = Time.get_unix_time_from_system(), geld = g.state.money, geladen = M.geladen, hilfe = M.hilfe != null, sitzt = M._sitz, stufe = M._stufe, da = n.players.size(), fuehrt = kern.fuehrt(), frei = not "maxi" in f.halt, zust = f.zustand, saetze = ges.size()}
	var fa := FileAccess.open(ordner + "/s%d.neu" % nr, FileAccess.WRITE); fa.store_string(JSON.stringify(d)); fa.close(); DirAccess.rename_absolute(ordner + "/s%d.neu" % nr, ordner + "/s%d.json" % nr)
func stand(k: int) -> Dictionary: var t := FileAccess.get_file_as_string(ordner + "/s%d.json" % k) if FileAccess.file_exists(ordner + "/s%d.json" % k) else ""; var d: Variant = JSON.parse_string(t) if t != "" else null; return d if d is Dictionary else {}
func befehl(t: String) -> void: var fa := FileAccess.open(ordner + "/befehl.neu", FileAccess.WRITE); fa.store_string(t); fa.close(); DirAccess.rename_absolute(ordner + "/befehl.neu", ordner + "/befehl.txt")
func kind(k: int) -> int: var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", ordner + "/p%d.log" % k, "--script", "res://dev/test_maxi_netz.gd", "--", "--nr=%d" % k, "--ordner=" + ordner]); kinder.append(pid); return pid
var ges := []
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	nr = int(args.get("nr", "1")); ordner = args.get("ordner", OS.get_user_data_dir() + "/maxinetz"); DirAccess.make_dir_recursive_absolute(ordner); Engine.max_fps = 60
	g = root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.state = g.new_state(); load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; g.settings.name = ["", "Wirt", "Anna", "Ben"][nr]; g.fluechtig = true
	var w := Studio.Welt.new(); root.add_child(w); w.sys = {ground = Studio.Boden.new()}; w.add_child(w.sys.ground); g.world = w; var cam := Camera3D.new(); root.add_child(cam); cam.current = true
	g.state.bikes = {"s51": g.stock_config("s51")}; g.state.current = "s51"; g.state.money = 100; g.state.owned = {"s51": {}}; var ec: Node = load("res://scripts/career/economy.gd").new(); root.add_child(ec); ec.add_to_group("economy")
	boden(Vector2.ZERO); b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(g.config()); g.player = b; f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(b)
	n = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.treff_an = false; n.lan_an = false; n.wieder_s = 4.0; root.add_child(n); kern = load("res://scripts/life/freunde.gd").new(); root.add_child(kern); M = kern.leute.maxi; root.get_node("Events").say.connect(func(_w: String, t: String, _s: float) -> void: ges.append(t))
	var o: Vector2 = M._platz(0); var d: Vector2 = M._richtung(0); var re := Vector2(-d.y, d.x); await hin(o - d * (5.0 + 5.0 * nr) - re * 1.6, deg_to_rad(M.ORTE[0][2])); await warte(.5); cam.global_position = b.global_position + Vector3(0, 3, 0)
	if nr > 1: await _mit(o, d, re); quit(0); return
	for x in DirAccess.get_files_at(ordner): DirAccess.remove_absolute(ordner + "/" + x)
	soll(await n.host(PORT), "Runde ist auf"); M._setze("steht", {o = 0}); var p2 := kind(2); soll(await bis2(func() -> bool: return stand(2).get("z", {}).get("p") == "steht" and stand(2).get("geladen") == true, 60.0), "Spieler 2 sieht ihn stehen"); await bis2(func() -> bool: return stand(2).saetze > 0, 14.0)
	soll(stand(2).saetze > 0, "hoert ihn reden (%d Saetze)" % stand(2).saetze); n.players[2].knoten._modell(); await warte(1.0); befehl("hilf"); soll(await bis2(func() -> bool: return M.z.p == "hilft", 15.0) and int(M.z.h) == 2, "Wunsch angekommen, er hilft (h = %s)" % M.z.h); await warte(1.0)
	soll(M.hilfe != null, "Wirt sieht die Haende des Helfers arbeiten"); soll(stand(2).hilfe, "Helfer arbeitet selbst"); var mh := 0.0; var t0 := Time.get_ticks_msec()
	var ln := 0
	while M.z.p == "hilft" and Time.get_ticks_msec() - t0 < 60000:
		await process_frame; if M.hilfe: mh = maxf(mh, M.hilfe.gemessen)
		if args.has("laut") and Time.get_ticks_msec() - ln > 1000: ln = Time.get_ticks_msec(); var k: Node3D = n.players[2].knoten; print("   pt %.1f " % M._pt, "n ", k.n, " laedt ", k._laedt, " e ", k._e, " stufe ", k._stufe, " rider ", k.n.rider if k.n else null, " skel ", k.n.rider.skel if k.n and k.n.rider else null, " gang.r ", k.fuss.gang.r if k.fuss else null, " an ", k.fuss.an if k.fuss else null)
	soll(M.z.p == "an", "fertig nach %.1f s, Haende beim Wirt gesehen %.0f mm" % [(Time.get_ticks_msec() - t0) / 1000.0 + 1.0, mh * 1000]); await warte(1.0); soll(stand(2).geld > 100 and g.state.money == 100, "Geld nur beim Helfer: %s, Wirt %s" % [stand(2).geld, g.state.money]); soll(stand(2).frei, "Helfer ist frei")
	soll(await bis2(func() -> bool: return M.z.p == "wartet", 20.0), "wartet, sitzt auf (Wirt %s, Spieler %s)" % [M._stufe, stand(2).stufe]); befehl("fahr"); soll(await bis2(func() -> bool: return M.z.p == "faehrt", 20.0), "faehrt hinterher"); M._weg_s = 260.0; kind(3)
	var am := 0.0; var su := 0.0; var za := 0; var a3 := 0.0; var spaet := false; t0 = Time.get_ticks_msec(); var ab := []
	while M.z.p == "faehrt" and Time.get_ticks_msec() - t0 < 90000:
		await process_frame; ab.append([Time.get_unix_time_from_system(), M.fahrer.ort]); if ab.size() > 200: ab.pop_front()
		if ab.size() % 7 != 0 and ab.size() < 200: continue
		for k in [2, 3]:
			var s := stand(k); if s.is_empty() or s.z.p != "faehrt" or s.get("online") != true: continue
			var bes := INF; for x: Array in ab: if absf(x[0] - s.zeit) < .02: bes = minf(bes, (x[1] as Vector2).distance_to(Vector2(s.ort[0], s.ort[1])))
			if bes == INF: continue
			if k == 2: am = maxf(am, bes) if za > 20 else am; su += bes; za += 1
			else: a3 = bes if not spaet else lerpf(a3, bes, .05); spaet = true
	soll(za > 20 and su / maxi(za, 1) < 2.0 and am < 6.0, "Ort unterwegs bei Spieler 2: im Mittel %.2f m, hoechstens %.2f m daneben (%d Proben)" % [su / maxi(za, 1), am, za]); soll(spaet and a3 < 5.0, "Spieler 3 kam waehrend der Fahrt und sieht ihn fahren (%.2f m daneben)" % a3)
	soll(await bis2(func() -> bool: return M.z.p == "aus" and M.fahrer.steht(), 30.0), "ausgegangen und ausgerollt"); await warte(2.0); for k in [2, 3]: var s := stand(k); soll(s.z.p == "aus" and Vector2(s.ort[0], s.ort[1]).distance_to(M.fahrer.ort) < .6, "Spieler %d: steht an derselben Stelle (%.2f m)" % [k, Vector2(s.ort[0], s.ort[1]).distance_to(M.fahrer.ort)])
	M._setze("steht", {o = 0, h = 0}); befehl("zurueck"); await warte(3.0); befehl("hilf2"); soll(await bis2(func() -> bool: return M.z.p == "hilft", 15.0), "noch einmal helfen"); await warte(1.5); OS.kill(p2); t0 = Time.get_ticks_msec(); soll(await bis2(func() -> bool: return M.z.p == "steht", 45.0), "Helfer weg mitten drin: nach %.1f s steht er wieder da" % ((Time.get_ticks_msec() - t0) / 1000.0)); soll(M.hilfe == null, "Hilfe abgeraeumt")
	n.leave(); soll(await bis2(func() -> bool: return stand(3).get("fuehrt") == true, 40.0), "Wirt weg: Spieler 3 fuehrt selbst weiter, Phase %s" % stand(3).get("z", {}).get("p")); befehl("ende"); await warte(2.0)
	for p: int in kinder: if OS.is_process_running(p): OS.kill(p)
	print("MAXI NETZ: %d Fehler" % fehler); quit(fehler)
func _mit(o: Vector2, d: Vector2, re: Vector2) -> void:
	soll(await n.join(Code.mache("127.0.0.1", PORT)), "drin"); var war := ""; var e := Time.get_ticks_msec() + 280000
	while Time.get_ticks_msec() < e:
		await process_frame; _bericht(); var t := FileAccess.get_file_as_string(ordner + "/befehl.txt") if FileAccess.file_exists(ordner + "/befehl.txt") else ""; if t == war: continue
		war = t; if t == "ende": break
		if nr != 2: continue
		match t:
			"hilf", "hilf2":
				f.absteigen(); await bis2(func() -> bool: return f.zustand == f.Z.LAUFEN, 8.0); var p: Vector2 = o + re * 1.45; f.global_position = Vector3(p.x, M.n.global_position.y + .05, p.y); await bis2(func() -> bool: return kern.f_meins(), 8.0); await warte(1.0); print("druck ", kern.druck())
			"zurueck": await hin(o - d * 9.0 - re * 1.6, deg_to_rad(M.ORTE[0][2]))
			"fahr":
				f.aufs_moped(); await warte(.3); var r: Dictionary = {}; for k in 6: r = Strecke.route(o + d * 6.0, M._platz(2 + k)); if (r.pts as PackedVector2Array).size() > 3: break
				var pts := Strecke.gleich(r.pts, 1.0); var x := 0.0; b.freeze = true; var alt := Time.get_ticks_msec()
				while M.z.p in ["wartet", "faehrt"] and n.online:
					await process_frame; _bericht(); var dt := minf((Time.get_ticks_msec() - alt) / 1000.0, .2); alt = Time.get_ticks_msec(); x = minf(x + 9.0 * dt, pts.size() - 2.0); var i := int(x); var p := pts[i].lerp(pts[i + 1], x - i); b.global_position = Vector3(p.x, Strecke.hoehe(p) + .3, p.y)
				b.freeze = false; await hin(Vector2(b.global_position.x, b.global_position.z))
