extends "res://dev/test_ab_online.gd"
## HINTEN MITFAHREN MIT ECHTEN SPIELEN: der Gastgeber faehrt, Gast 1 steigt mit F hinten auf, Gast 2 schaut zu. Danach umgekehrt: der Gastgeber sitzt hinten bei Gast 1, und dessen Leitung geht weg.
##   cd game && dev/test_sozius_online.sh ORDNER          oder allein mit einem Gast: godot --headless --path . --script res://dev/test_sozius_online.gd
func _test() -> String: return "res://dev/test_sozius_online.gd"
var so: Node; var f: Node3D; var nrn := {}; var gaeste := 1
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("rolle"):
		a.merge({rolle = "wirt", nr = "0", zahl = "1", ordner = OS.get_user_data_dir() + "/sozius_online"}); DirAccess.make_dir_recursive_absolute(a.ordner); for q in DirAccess.get_files_at(a.ordner): DirAccess.remove_absolute(a.ordner + "/" + q)
		var x := OS.get_environment("XDG_DATA_HOME"); OS.set_environment("XDG_DATA_HOME", a.ordner + "/gast"); gast_pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ".", "--script", _test(), "--", "--rolle=gast1", "--nr=1", "--zahl=1", "--ordner=" + str(a.ordner)])
		if x == "": OS.unset_environment("XDG_DATA_HOME")
		else: OS.set_environment("XDG_DATA_HOME", x)
	var port := 24741 + int(OS.get_environment("ZT_PLUS") if OS.has_environment("ZT_PLUS") else "0")
	o = a.ordner + "/"; ich = a.rolle; gaeste = int(a.zahl); g = root.get_node("Game"); root.get_node("Events").toast.connect(func(t: String, x: String, _k: String) -> void: print("   [Meldung] ", t, " / ", x); meld.append(t + " / " + x))
	change_scene_to_file("res://scenes/main.tscn"); await bis(func() -> bool: return current_scene != null and current_scene.get("ui") != null and current_scene.ui.offen("menue") and current_scene.ui._laden == null, 260.0); main = current_scene; ui = main.ui; net = main.mod.net; net.upnp_an = false; net.treff_an = false
	g.settings.name = ich; if not g.has_save(): g.start_new({moped = "s51"})
	g.settings["runde"] = {name = "Test", max = 8, privat = false, regeln = {polizei = "aus", traffic = 0.0}}; g.settings.polizei = "aus"; g.settings.traffic = 0.0
	var nr := int(a.get("nr", "0")); load("res://scripts/bike/figur_daten.gd").nimm({}); var zh: GDScript = load("res://scripts/shop/zuhause.gd"); zh.setze(int(zh.liste()[nr * 7][0]))
	if ich == "wirt": ok("Runde offen", await net.host(port)); setze("offen")
	else: await lies("offen"); await warte(nr * 1.5); ok("Dabei", await net.join("127.0.0.1:%d" % port))
	ui.los(ui.start_multiplayer, ["host" if net.gastgeber else "join", str(net.my_code()), ich]); ok("Faehrt", await bis(func() -> bool: return ui.im_spiel and is_instance_valid(g.player) and g.fuss != null, 40)); await warte(3.0)
	so = get_first_node_in_group("sozius"); f = g.fuss; ok("Mitfahren ist da", so != null and so.net == net); ich_bin("da"); await alle("da"); setze("nr_" + ich, str(net.ich)); for k in namen(): nrn[k] = int(await lies("nr_" + k))
	for i: int in net.players: if i != net.ich: net.players[i].knoten.auch_ohne_bild = true          # ohne Bild laedt sonst kein fremdes Moped
	ok("fremde Mopeds geladen", await bis(func() -> bool: return net.players.keys().all(func(i: int) -> bool: return i == net.ich or so.figur_von(i) != null), 60.0)); ich_bin("geladen"); await alle("geladen")
	var W: int = nrn.wirt; var G: int = nrn.gast1; var y := func(q: Vector2) -> float: return main.ground_y(q.x, q.y) + .05
	# Alle auf die Strasse. Gast 1 steht zu Fuss neben dem Moped des Gastgebers
	var St: GDScript = load("res://scripts/rennen/strecken.gd"); var platz := func() -> void: var p: Vector2 = St.punkt("moensheimer", 30.0 - 7.0 * nr, 1.4 if nr == 0 else -1.4); var v: Vector2 = St.ri("moensheimer", 30.0); g.player.teleport(Vector3(p.x, y.call(p), p.y), atan2(-v.x, -v.y))
	platz.call(); await warte(1.5)          # gerade Landstrasse: bei (15, 985) haengt das Vorderrad an einer Bordsteinkante
	if ich == "gast1": f.absteigen(); await bis(func() -> bool: return f.zustand == f.Z.LAUFEN, 6.0)
	ich_bin("bereit"); await alle("bereit"); await warte(1.5)
	await _auf(W, G, "F")
	# Fahrt: der Mitfahrer klebt bei jedem genau auf dem Moped, das der gerade sieht
	if ich == "wirt": Input.action_press("gas")
	var stat := await _schau(G, W, 7.0); if ich == "wirt": Input.action_release("gas")
	ok("%s: sitzt die ganze Fahrt fest" % ich, stat.n > 20 and stat.ab < .02, "groesster Abstand %.3f m, %d Bilder, %.0f km/h" % [stat.ab, stat.n, stat.v * 3.6]); ok("%s: Fahrt war schnell genug" % ich, stat.v > 5.0, "%.1f m/s" % stat.v)
	if ich == "gast1": ok("Kamera faehrt mit", main.mod.kamera.bike == so.moped_von(W) if "kamera" in main.mod else g.camera.global_position.distance_to(so.moped_von(W).global_position) < 9.0, "%.1f m" % g.camera.global_position.distance_to(so.moped_von(W).global_position)); await taste(KEY_F); ok("F in Fahrt: sitzt noch", so.ich_fahre_mit())
	if ich == "wirt": ok("Fahrer erfaehrt vom Klopfen", await bis(func() -> bool: return meld.any(func(m: String) -> bool: return "Will absteigen" in m), 5.0)); Input.action_press("bremse"); await bis(func() -> bool: return (g.player.st.velocity as Vector3).length() < .4, 8.0); await warte(.5); Input.action_release("bremse")
	ich_bin("steht"); await alle("steht"); await warte(1.0)
	if ich == "gast1": await taste(KEY_F); ok("F im Stand: steigt ab", await bis(func() -> bool: return f.zustand == f.Z.LAUFEN, 5.0), str(so.sitze)); ok("steht neben dem Moped", f.global_position.distance_to(so.moped_von(W).global_position) < 1.7, "%.2f m" % f.global_position.distance_to(so.moped_von(W).global_position))
	ok("%s: Platz wieder frei" % ich, await bis(func() -> bool: return so.sitze.is_empty(), 6.0), str(so.sitze)); await warte(2.0); if ich != "gast1": ok("%s: sieht ihn daneben stehen" % ich, _figur(G).distance_to(so.moped_von(W).global_position) < 1.9, "%.2f m" % _figur(G).distance_to(so.moped_von(W).global_position))
	if ich == "wirt": ok("Gewicht wieder normal", g.player._soz == 0.0)
	ich_bin("runter"); await alle("runter")
	# Noch einmal, der Fahrer will selbst absteigen: erst der hinten, dann er
	await _auf(W, G, "F zum zweiten Mal")
	if ich == "wirt": await taste(KEY_U)
	if ich == "gast1": ok("Fahrer steigt ab: ich zuerst", await bis(func() -> bool: return f.zustand == f.Z.LAUFEN, 6.0))
	if ich == "wirt": ok("Fahrer kommt danach auch runter", await bis(func() -> bool: return f.zustand == f.Z.LAUFEN, 8.0), lage()); f.aufsteigen(); await bis(func() -> bool: return f.zustand == f.Z.FAHREN, 9.0); await warte(1.0)
	ich_bin("u"); await alle("u"); await warte(1.5)
	# Zusammen stuerzen
	await _auf(W, G, "F zum dritten Mal")
	if ich == "wirt": Input.action_press("gas"); await warte(4.0); Input.action_release("gas"); g.player.crash.fall(g.player, 5.0, "lenker")
	var fiel: bool = await bis(func() -> bool: var r: Node3D = so.figur_von(G); return r != null and r.get("_puppe") == true, 9.0); ok("%s: Mitfahrer faellt mit" % ich, fiel, str(so.sitze)); await warte(.5); ok("%s: niemand sitzt mehr" % ich, so.sitze.is_empty(), str(so.sitze))
	ok("%s: Mitfahrer steht wieder auf" % ich, await bis(func() -> bool: var r: Node3D = so.figur_von(G); return r != null and not r.get("_puppe"), 14.0)); if ich == "gast1": ok("ist zu Fuss", await bis(func() -> bool: return f.zustand == f.Z.LAUFEN, 6.0), lage())
	if ich == "wirt": await bis(func() -> bool: return not g.player.st.crashed, 14.0)
	await warte(2.0); ich_bin("sturz"); await alle("sturz")
	# Umgekehrt: der Gastgeber hinten bei Gast 1, dann ist dessen Leitung weg
	if ich == "gast1": f.aufs_moped(); await warte(.5)
	if ich != "gast2": platz.call(); await warte(1.5)
	if ich == "wirt": f.absteigen(); await bis(func() -> bool: return f.zustand == f.Z.LAUFEN, 6.0)
	ich_bin("um"); await alle("um"); await warte(1.5); await _auf(G, W, "Gastgeber hinten bei Gast 1")
	if ich == "gast1": ok("Gast traegt das Gewicht", g.player._soz > 50.0, "%.0f kg" % g.player._soz); Input.action_press("gas")
	stat = await _schau(W, G, 4.0); ok("%s: Gastgeber sitzt fest" % ich, stat.n > 12 and stat.ab < .02, "%.3f m, %.0f km/h" % [stat.ab, stat.v * 3.6]); ich_bin("weg"); await alle("weg")
	if ich == "gast1": setze("fertig_gast1", str(fehl)); print("gast1: %d Pruefungen, %d Fehler" % [zahl, fehl]); net.leave(); await warte(.5); quit(mini(fehl, 100)); return
	if ich == "wirt": ok("Fahrer weg: Gastgeber steht auf der Strasse", await bis(func() -> bool: return f.zustand == f.Z.LAUFEN and so.sitze.is_empty(), 12.0), lage()); await warte(1.0); f.aufs_moped(); await warte(1.0); ok("und kann wieder fahren", f.zustand == f.Z.FAHREN and g.camera.global_position.distance_to(g.player.global_position) < 9.0, "%.1f m" % g.camera.global_position.distance_to(g.player.global_position))
	setze("fertig_" + ich, str(fehl)); for k: String in namen(): if k != ich: var e := await lies("fertig_" + k, 60.0); if ich == "wirt": ok("%s ohne Fehler" % k, e == "0", e + " Fehler" if e != "" else "kam nicht")
	print("%s: %d Pruefungen, %d Fehler" % [ich, zahl, fehl]); net.leave(); await warte(.5); if gast_pid > 0: await bis(func() -> bool: return not OS.is_process_running(gast_pid), 20.0); if OS.is_process_running(gast_pid): OS.kill(gast_pid)
	quit(mini(fehl, 100))
func namen() -> Array: return ["wirt"] + range(1, gaeste + 1).map(func(k: int) -> String: return "gast%d" % k)
var _schr := 0
func ich_bin(w: String) -> void: setze("%s_%s" % [w, ich], "1")
func alle(w: String) -> void: for k: String in namen(): if await lies("%s_%s" % [w, k], 90.0) == "": ok("%s wartet auf %s bei %s" % [ich, k, w], false)
func _figur(nr: int) -> Vector3: var r: Node3D = so.figur_von(nr); return r.global_transform * (r.P[0] as Vector3) * Vector3(1, 0, 1) + Vector3(0, r.global_position.y, 0) if r else Vector3.INF
## m steigt bei fa auf: sein Spiel stellt ihn in die Naehe, wartet auf den Hinweis und drueckt F
func _auf(fa: int, m: int, wie: String) -> void:
	if net.ich == m and so.moped_von(fa) != null:
		var mo: Node3D = so.moped_von(fa); var z := mo.global_transform * Vector3(-1.5, 0, 1.0); f.global_position = Vector3(z.x, main.ground_y(z.x, z.z) + .05, z.z); await warte(1.2); print("   Hinweis: ", f.hinweis()); ok("%s: Hinweis steht da" % wie, "Hinten aufsteigen" in str(f.hinweis()), str(f.hinweis()))
		await taste(KEY_F); ok("%s: sitzt hinten" % wie, await bis(func() -> bool: return so.sitze.has(m) and int(so.sitze[m].p) == 2, 9.0), str([so.sitze, so._ziel, f.zustand, lage()]))
	ok("%s sieht: %s" % [ich, wie], await bis(func() -> bool: return so.sitze.has(m) and int(so.sitze[m].p) == 2 and int(so.sitze[m].f) == fa, 14.0), str(so.sitze)); await warte(.6)
## Groesster Abstand zwischen Figur m und Moped fa, in jedem Bild nach allen anderen gemessen
class Messer extends Node:
	var tu: Callable
	func _process(_dt: float) -> void: tu.call()
func _schau(m: int, fa: int, sek: float) -> Dictionary:
	var e := {ab = 0.0, n = 0, v = 0.0}; var t := Time.get_ticks_msec(); var me := Messer.new(); me.process_priority = 200; me.tu = func() -> void:
		var r: Node3D = so.figur_von(m); var mo: Node3D = so.moped_von(fa); if r == null or mo == null: e.ab = 99.0; return
		var x := mo.get_global_transform_interpolated() if mo.is_physics_interpolated_and_enabled() else mo.global_transform; e.ab = maxf(e.ab, r.global_transform.origin.distance_to(x.origin)); e.n += 1; e.v = maxf(e.v, (mo.st.velocity as Vector3).length())
	root.add_child(me); while Time.get_ticks_msec() - t < sek * 1000.0: await process_frame
	me.queue_free(); return e
