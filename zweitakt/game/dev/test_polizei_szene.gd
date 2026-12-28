extends SceneTree
## KONTROLLE UND FESTNAHME als Bewegung (scripts/life/polizei_szene.gd, polizei_kontrolle.gd, polizei_festnahme.gd): Dauer, genau eine Buchung, Fuesse rutschen nicht, Eingabe wieder frei, Abbrueche.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_polizei_szene.gd -- [--fall=lang,kurz,fest,wache,flucht,nochmal,karte,beifahrer,taste,halten,aus,sturz,fuss,stelle]
##   Mit Freunden (ohne --fixed-fps, startet einen zweiten Prozess): --fall=netz [--fest]
##   Bilder: tools/run.sh 1280x720 --script res://dev/test_polizei_szene.gd -- --fall=lang --bild=/pfad/praefix --zeiten=2,5,9,14,20 (oder --fall=lang@2/5/9,fest@3/7) [--hour=15] [--schau=vorn|seite|oben (eigene Kamera statt Regie)]
var g: Node; var bike: Node3D; var f: Node3D; var w: Node3D; var pol: Node3D; var gut := 0; var rot := 0; var arg := {}; var gesagt: Array[String] = []; var gemeldet: Array[String] = []; var bezahlt := 0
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
func _run() -> void:
	for a in OS.get_cmdline_user_args(): var q := a.trim_prefix("--").split("="); arg[q[0]] = q[1] if q.size() > 1 else "ja"
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = true; load("res://scripts/core/input_setup.gd").setup(); var ev := root.get_node("Events")
	ev.say.connect(func(a: String, b: String, _s: float) -> void: gesagt.append(a + ": " + b)); ev.toast.connect(func(a: String, b: String, _c: String) -> void: gemeldet.append(a + ": " + b)); ev.busted.connect(func(_n: int) -> void: bezahlt += 1)
	if arg.has("bild"): arg.aus = arg.bild; g.settings.preset = str(arg.get("stufe", "niedrig")); root.disable_3d = true; root.msaa_3d = Viewport.MSAA_2X; root.use_taa = false; RenderingServer.directional_shadow_atlas_set_size(2048, true)          # ohne Grafikkarte ist jedes Bild teuer
	var eco: Node = load("res://scripts/career/economy.gd").new(); root.add_child(eco); w = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array((str(arg.get("sys", "sky,ground")) if arg.has("bild") else "ground,buildings,props").split(","))); g.world = w; g.in_menu = false
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike)
	if arg.has("bild"): var rig: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(bike); ev.time_changed.emit(float(arg.get("hour", "15")))
	else: var c := Camera3D.new(); root.add_child(c); c.make_current()
	if arg.has("gast"): await _gast(); quit(0); return
	for n: String in str(arg.get("fall", "lang,kurz,fest,wache,flucht,nochmal,karte,beifahrer,taste,halten,aus,sturz,fuss,stelle")).split(","):
		var z := n.split("@"); if z.size() > 1: arg.zeiten = z[1].replace("/", ","); arg.bild = str(arg.get("aus", arg.get("bild", ""))) + "_" + z[0]
		print("\n== ", z[0]); await call("_" + z[0])
	print("ERGEBNIS polizei_szene: %d gut, %d rot" % [gut, rot]); quit(1 if rot else 0)

# ================================================================ Aufbau
const STRASSE := [[15, 975], [0, 804], [-93, 509]]
func _neu(hart := "normal", weit := 9.0, p := Vector2(0, 804), yaw := 2.95) -> void:
	if is_instance_valid(pol): pol.queue_free(); await takte(3)
	var kam := root.get_viewport().get_camera_3d(); g.settings.polizei = hart; g.state.erase("verwahrt"); g.state.erase("recht"); g.state.money = 500; load("res://scripts/law/zulassung.gd").vergessen(); f.sperre = ""; f.kontrolle = ""; f.halt.clear(); f.fern = {}; if f.zustand != f.Z.FAHREN: f.aufs_moped()
	if bike.st.crashed: bike.crash.recover(bike)
	bike.set_input_enabled(true); bike.teleport(Vector3(p.x, w.sys.ground.ground_y(p.x, p.y) + .05, p.y), yaw); await takte(60)
	pol = load("res://scripts/life/police.gd").new(); w.add_child(pol); pol.setup(w); await takte(20); _wagen_her(weit); await takte(5); gesagt.clear(); gemeldet.clear(); bezahlt = 0
	if kam and not arg.has("bild"): kam.global_position = bike.global_position + Vector3(4, 3, 4)
func _wagen_her(weit: float) -> void:
	var n: RefCounted = pol.netz; var ids := PackedInt64Array([n.knoten(Vector2(STRASSE[0][0], STRASSE[0][1]), true)])
	for i in range(1, STRASSE.size()): ids.append_array((n.weg(ids[-1], n.knoten(Vector2(STRASSE[i][0], STRASSE[i][1]), true), true, ids[-2] if ids.size() > 1 else -1) as PackedInt64Array).slice(1))
	var l: RefCounted = n.linie(ids, true); var q := Vector2(bike.global_position.x, bike.global_position.z); var b := 0; var bd := 1e9
	for i in l.n():
		if l.p[i].distance_to(q) < bd: bd = l.p[i].distance_to(q); b = i
	var c: Node3D = pol.wagen[0]; c.parken = false; c.halt_bei = Vector2.INF; c.fern = false; c.collision_layer = 8; c.setze(l, maxf(2.0, b - weit)); c.v = 0.0; c.set_meta("vorrat", PackedInt64Array()); c.set_meta("auftrag", "streife")
	for x: Node3D in pol.wagen: if x != c: x.fern = true; x.collision_layer = 0
func _los(geflohen := false, st := 1) -> Node3D:
	pol.akte.assign([{id = "wheelie", text = "Wheelie", schwere = 2, wert = 30.0, sicht = 60.0}]); pol._erster = pol.wagen[0]; pol._erster.sonder = true; pol.phase = pol.Ph.VERFOLGUNG if geflohen else pol.Ph.ANHALTEN; pol.stufe = st; pol._grund = pol.grund(); pol.fuss = f.aktiv; pol.kontrolle_beginnt(g.ich(), pol._grund); return pol.szene
## Laeuft die Szene bis zum Ende mit und misst: Fussrutschen der Beamten, Abstand der Figuren, Spruenge
func _lauf(s: Node3D, je := Callable(), sek := 70.0) -> Dictionary:
	var m := {t = 0.0, frei = -1.0, rutsch = 0.0, wo = "", nah = 9.0, sprung = 0.0, schritte = [], phase0 = -1.0, swo = "", gleit = 0.0, nwo = ""}; var alt := [Vector3.INF, Vector3.INF]; var fuss := {}; var letzter := ""
	var bz: Array = []; if arg.has("bild"): for x: String in str(arg.get("zeiten", "2,5,9,14,20")).split(","): bz.append(float(x))
	while m.t < sek and (is_instance_valid(s) or pol.phase == pol.Ph.KONTROLLE):
		await process_frame; var dt := 1.0 / 60.0; m.t += dt; if je.is_valid(): je.call(m.t, s)
		if m.phase0 < 0.0 and pol.phase == 0: m.phase0 = m.t
		if not is_instance_valid(s): continue
		if s.schritt() != letzter: letzter = s.schritt(); m.schritte.append("%s %.1f" % [letzter, m.t])
		if m.frei < 0.0 and not s.laeuft_noch(): m.frei = m.t
		for n in 2:
			var x: Node3D = s.fig[n]; var ro: Node3D = x.r
			if x.zustand != "frei": alt[n] = Vector3.INF; fuss.erase(str(n) + "l"); fuss.erase(str(n) + "r"); continue
			if alt[n] != Vector3.INF and (alt[n] as Vector3).distance_to(x.global_position) > .30 and letzter != "schnitt" and not s.vorgerueckt: m.sprung = maxf(m.sprung, (alt[n] as Vector3).distance_to(x.global_position)); m.swo += " %s %.1f" % [letzter, m.t]
			if s.vorgerueckt and n == 1: s.vorgerueckt = false; fuss.erase("1l"); fuss.erase("1r")
			m.gleit = maxf(m.gleit, x.g.rutsch); alt[n] = x.global_position; var q := Vector2(x.global_position.x - s.ort_ich().x, x.global_position.z - s.ort_ich().z).length(); if q < float(m.nah): m.nah = q; m.nwo = "%s %.1f" % [letzter, m.t]
			for sd: String in ["l", "r"]:          # Zehe am Boden: darf sich nicht bewegen
				var z: Vector3 = ro.global_transform * (ro.P[ro.bi["ball_" + sd]] as Vector3); var k := str(n) + sd; var y: float = z.y - x.global_position.y
				if fuss.has(k) and y < .035 and float(fuss[k].y) < .035: var d := Vector2(z.x - fuss[k].z.x, z.z - fuss[k].z.z).length() / dt; if d > float(m.rutsch) and d < 20.0: m.rutsch = d; m.wo = "%s %.1f Beamter %d" % [letzter, m.t, n]
				fuss[k] = {z = z, y = y}
		if bz.size() and m.t >= float(bz[0]): await _foto(s, "%04.1f" % float(bz.pop_front())); if bz.is_empty() and not arg.has("weiter"): break
	return m
func _foto(s: Node3D, n: String) -> void:
	var kam := root.get_viewport().get_camera_3d(); var c2: Camera3D = null
	if arg.has("schau"): c2 = Camera3D.new(); root.add_child(c2); c2.fov = 40.0; var m: Vector3 = (s.fig[1].global_position + s.ort_ich()) * .5 if s.fig[1].zustand != "auto" else s.ort_ich(); var h: Vector3 = s._v3d(s._h()); var r: Vector3 = s._v3d(s._r()); var von: Vector3 = {vorn = m + h * 3.6 + r * .6 + Vector3.UP * 1.7, seite = m - r * 3.4 + Vector3.UP * 1.6, rechts = m + r * 3.4 + Vector3.UP * 1.6, oben = m + h * 1.5 + Vector3.UP * 5.0, hinten = m - h * 4.0 + Vector3.UP * 1.7}[arg.schau]; c2.look_at_from_position(von, m + Vector3.UP * .95); c2.make_current()
	paused = true; root.disable_3d = false; for i in 3: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%s.png" % [arg.bild, n]); print("Bild ", n, "  ", s.schritt(), "  ", gesagt.back() if gesagt.size() else ""); paused = false; root.disable_3d = true
	if c2: c2.queue_free(); if is_instance_valid(kam): kam.make_current()
func _fertig(m: Dictionary, was: String, von: float, bis_: float, buch := 1) -> void:
	print("      Schritte: ", m.schritte); print("      gesagt: ", gesagt); print("      gemeldet: ", gemeldet); if arg.has("bild"): return
	ok(was + ": Dauer", m.frei >= von and m.frei <= bis_, "frei nach %.1f s, Phase aus nach %.1f s, Beamte sitzen nach %.1f s" % [m.frei, m.phase0, m.t]); ok("Streife faehrt wieder", pol.phase == 0 and not is_instance_valid(pol.szene) and pol._optik(pol.wagen[0]).im_wagen()); ok("alles frei", f.halt.is_empty() and f.sperre == "" and f.kontrolle == "" and f.fern.is_empty() and bike.input_enabled, "%s '%s' '%s' %s %s" % [f.halt, f.sperre, f.kontrolle, f.fern, bike.input_enabled])
	ok("genau %d Buchung" % buch, int((g.state.get("recht", {}) as Dictionary).get("kontrollen", 0)) == buch, str(g.state.get("recht", {}).get("kontrollen", 0))); ok("Beamte springen nicht", m.sprung == 0.0, "%.2f m %s" % [m.sprung, m.swo]); ok("Fuesse rutschen nicht", m.gleit < .02, "%.3f m, Zehen %.2f m/s bei %s" % [m.gleit, m.rutsch, m.wo]); ok("niemand steht im anderen", m.nah > .42, "%.2f m bei %s" % [m.nah, m.nwo])

# ================================================================ Faelle
func _lang() -> void: await _neu(); var s := _los(); ok("Szene laeuft", is_instance_valid(s) and not s.kurz); if s: _fertig(await _lauf(s), "Kontrolle", 18.0, 40.0)
func _kurz() -> void: await _neu(); pol._letzte_k = Time.get_ticks_msec() * .001; var s := _los(); ok("Szene laeuft kurz", is_instance_valid(s) and s.kurz); if s: _fertig(await _lauf(s), "kurze Kontrolle", 7.0, 16.0); ok("er sass die ganze Zeit", f.zustand == f.Z.FAHREN)
func _fest() -> void: await _neu("normal"); var s := _los(true, 2); ok("Festnahme laeuft", is_instance_valid(s) and "wache" in s and not s.wache); if s: _fertig(await _lauf(s), "Festnahme", 10.0, 20.0); ok("er steht am Moped", f.zustand != f.Z.GESTUERZT and f.global_position.distance_to(bike.global_position) < 2.5, "Zustand %d, %.1f m" % [f.zustand, f.global_position.distance_to(bike.global_position)])
func _wache() -> void:
	await _neu("normal"); var s := _los(true, 4); ok("Festnahme mit Wache", is_instance_valid(s) and s.wache); if s == null: return
	_fertig(await _lauf(s), "Festnahme mit Wache", 10.0, 21.0); if arg.has("bild"): return
	var hof: Vector3 = load("res://scripts/law/verwahrung.gd").HOF; ok("Moped und er stehen an der Wache", Vector2(bike.global_position.x - hof.x, bike.global_position.z - hof.z).length() < 1.5 and f.global_position.distance_to(bike.global_position) < 2.5, "%s" % bike.global_position); ok("nichts verwahrt", not g.state.has("verwahrt"))
## Er faehrt in den ersten Sekunden weg
func _flucht() -> void:
	await _neu(); var s := _los(); await takte(60); ok("Eingabe ist noch frei", bike.input_enabled); var weg := false
	for i in 300:
		await physics_frame; if is_instance_valid(s) and s.fenster: bike.teleport(bike.global_position - bike.global_basis.z * .10, bike.global_rotation.y)
		if pol.phase == pol.Ph.VERFOLGUNG: weg = true; break
	ok("weg im Fenster -> Verfolgung", weg, "Phase %d" % pol.phase); var c: Node3D = pol.wagen[0]; var p0: Vector2 = c.mitte(); var rollt := 0.0
	ok("Eingabe frei", bike.input_enabled and f.halt.is_empty())
	for i in 60 * 14:
		await physics_frame; if is_instance_valid(s) and not (s.fig[0].im_auto() and s.fig[1].im_auto()): rollt = maxf(rollt, p0.distance_to(c.mitte()))
	ok("Wagen wartet, bis beide sitzen", rollt < .3 and not is_instance_valid(s), "%.2f m" % rollt); ok("nichts gebucht, alles frei", not g.state.has("recht") or int(g.state.recht.get("kontrollen", 0)) == 0)
## Weggelaufen und gleich wieder gestellt: die alte Szene darf nicht neben der neuen weiterlaufen
func _nochmal() -> void:
	for warten: int in [6, 90]:
		await _neu("normal"); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); var s := _los(); await takte(90); ok("Kontrolle laeuft", is_instance_valid(s)); s.abbruch(); await takte(warten); var s2 := _los(true, 2); await takte(3); ok("nur eine Szene, die alte ist weg", not is_instance_valid(s) and is_instance_valid(s2) and pol.szene == s2, "%d Takte spaeter" % warten)
		if is_instance_valid(s2): _fertig(await _lauf(s2), "Festnahme danach", 8.0, 26.0)
		ok("genau eine Strafe", int(g.state.recht.kontrollen) == 1 and bezahlt <= 1, "%d gebucht, %d bezahlt" % [g.state.recht.kontrollen, bezahlt]); ok("alles frei", bike.input_enabled and f.halt.is_empty() and f.sperre == "" and pol.szene == null)
## Karte oder Handy auf und wieder zu: ui.gd gibt dabei das Gas frei
func _karte() -> void:
	await _neu(); pol._letzte_k = Time.get_ticks_msec() * .001; var s := _los(); await bis(60 * 8, func() -> bool: return is_instance_valid(s) and s._haelt); bike.set_input_enabled(true); await process_frame; await process_frame; ok("Gas bleibt zu", not bike.input_enabled); await _lauf(s); ok("am Ende wieder frei", bike.input_enabled and pol.phase == 0)
class Hinten extends Node:          # steht fuer net/sozius.gd: einer sitzt hinten, und absteigen dauert
	var da := true; var t := -1.0; var bitten := 0
	func hinter_mir() -> int: return 2 if da else 0
	func runter() -> void: bitten += 1; if t < 0.0: t = 0.0
	func mitfahrer_von(_f: int) -> int: return hinter_mir()
	func _process(dt: float) -> void: if t >= 0.0: t += dt; da = t < 2.2
func _beifahrer() -> void:
	await _neu("normal"); var h := Hinten.new(); h.add_to_group("sozius"); root.add_child(h); var s := _los(true, 2); ok("Festnahme laeuft", is_instance_valid(s)); if s == null: h.free(); return
	var m := await _lauf(s); ok("der Beifahrer wird gebeten abzusteigen", h.bitten > 0 and not h.da); ok("danach die ganze Festnahme", m.schritte.any(func(x: String) -> bool: return x.begins_with("klopf")) and m.t > 11.0, str(m.schritte)); _fertig(m, "Festnahme mit Beifahrer", 10.0, 24.0); h.free()
func _druck(s: float) -> void: Input.action_press(&"interagieren"); await takte(int(s * 60)); Input.action_release(&"interagieren"); await takte(2)
## Kurz F: naechster Schritt
func _taste() -> void:
	await _neu(); var s := _los(); await bis(60 * 15, func() -> bool: return is_instance_valid(s) and s.schritt() == "papiere"); await takte(20); await _druck(.1); ok("kurz F: naechster Schritt", is_instance_valid(s) and s.schritt() == "station", s.schritt()); var m := await _lauf(s); ok("geht normal zu Ende", pol.phase == 0 and f.halt.is_empty() and int(g.state.recht.kontrollen) == 1, str(m.schritte))
## F halten: alles ueberspringen
func _halten() -> void:
	for fest in [false, true]:
		await _neu(); var s := _los(fest, 2); await takte(60 * 4); await _druck(.8); ok("F halten: frei%s" % (" (Festnahme)" if fest else ""), bike.input_enabled and f.halt.is_empty() and f.sperre == ""); ok("einmal gebucht", int(g.state.recht.kontrollen) == 1); await _lauf(s); ok("Beamte sitzen", pol.phase == 0 and pol._optik(pol.wagen[0]).im_wagen())
func _aus() -> void:
	await _neu(); var s := _los(); await takte(60 * 9); pol.ruhe(); ok("Ruhe mitten drin: frei", bike.input_enabled and f.halt.is_empty() and f.sperre == "" and pol.phase == 0, "%s %s %s" % [bike.input_enabled, f.halt, f.sperre]); ok("nichts gebucht", not g.state.has("recht") or int(g.state.recht.get("kontrollen", 0)) == 0); await _lauf(s); ok("Beamte wieder im Wagen", not is_instance_valid(pol.szene))
## Er liegt neben dem Moped
func _sturz() -> void:
	await _neu(); bike.crash.start(bike, "test") if bike.crash.has_method("start") else null; bike.st.crashed = true; await takte(20); var s := _los(true, 2); if s == null: ok("Sturz: Szene geht nicht, einfacher Ablauf", true); await bis(60 * 45, func() -> bool: return pol.phase == 0)
	else: await _lauf(s)
	ok("Sturz: am Ende frei", pol.phase == 0 and bike.input_enabled and f.halt.is_empty(), "Phase %d %s" % [pol.phase, f.halt])
## Zu Fuss gestellt, Moped weit weg
func _fuss() -> void:
	await _neu("normal"); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); f._versetze(f.global_position + Vector3(9, 0, 14)); await takte(20); var s := _los(true, 3); ok("zu Fuss gestellt", is_instance_valid(s) and not s.wache); if s: _fertig(await _lauf(s), "Festnahme zu Fuss", 8.0, 22.0)

## Kontrollstelle: beide stehen schon draussen
func _stelle() -> void:
	await _neu(); pol.wagen[0].parken = true; pol._optik(pol.wagen[0])._figuren(); pol.wagen[0].set_meta("posten", 1); await takte(60); ok("Beamte stehen schon draussen", not pol._optik(pol.wagen[0]).im_wagen()); var s := _los(); ok("Szene laeuft", is_instance_valid(s)); if s: _fertig(await _lauf(s), "Kontrolle an der Kontrollstelle", 16.0, 40.0)
	await takte(60); ok("sie bleiben im Wagen", pol._optik(pol.wagen[0]).im_wagen())

# ================================================================ Mit Freunden: der Chef wird angehalten, der Gast steht daneben und schaut zu
const PORT := 24811
func _netz() -> void:
	Engine.max_fps = 60; var net: Node = load("res://scripts/net/net.gd").new(); root.add_child(net); net.upnp_an = false; g.settings.name = "Chef"; ok("Spiel offen", await net.host(PORT)); await _neu(); var datei := OS.get_temp_dir() + "/zt_pol_gast_%d.txt" % OS.get_process_id()
	var p := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://dev/test_polizei_szene.gd", "--", "--gast", "--melde=" + datei]; var pid := OS.create_process(OS.get_executable_path(), p)
	ok("Gast kommt", await bis(60 * 90, func() -> bool: return net.players.size() > 1)); await takte(60 * 6); await _neu(); await takte(60 * 2); _verb(net); var s := _los(arg.has("fest"), 2); ok("Szene laeuft", is_instance_valid(s)); if s: await _lauf(s); await takte(60 * 4)
	ok("beim Chef alles frei", pol.phase == 0 and f.halt.is_empty() and bike.input_enabled, "Phase %d" % pol.phase); await bis(60 * 20, func() -> bool: return FileAccess.file_exists(datei)); var t := FileAccess.get_file_as_string(datei); print("      Gast: ", t); var d: Variant = JSON.parse_string(t); if not d is Dictionary: ok("Gast meldet sich", false); OS.kill(pid); return
	ok("Gast sieht beide Beamte draussen", int(d.draussen) == 2); ok("sie gehen zu ihm hin", float(d.nah) < 1.7, "%.2f m" % float(d.nah)); ok("kein Springen beim Gast", float(d.sprung) < .6, "%.2f m" % float(d.sprung)); ok("Gast bleibt frei", bool(d.frei) and int(d.bezahlt) == 0); ok("beim Gast sitzen sie am Ende wieder", bool(d.sitzen)); if arg.has("fest"): ok("Gast sieht die Haende oben", float(d.hand) > 1.3, "%.2f m" % float(d.hand))
	net.leave(); await takte(20); if OS.is_process_running(pid): OS.kill(pid)
	DirAccess.remove_absolute(datei)
func _gast() -> void:
	Engine.max_fps = 60; var net: Node = load("res://scripts/net/net.gd").new(); root.add_child(net); net.upnp_an = false; g.settings.name = "Gast"; if not await net.join("127.0.0.1:%d" % PORT): return
	await _neu("normal", 9.0, Vector2(5.5, 812), 2.95); _verb(net); var m := {draussen = 0, nah = 99.0, sprung = 0.0, frei = true, bezahlt = 0, sitzen = false, hand = 0.0}; var sah := false; var alt := [Vector3.INF, Vector3.INF]; var leer := 0
	for i in 60 * 110:
		await process_frame; var o: Node = pol._optik(pol.wagen[0]); m.frei = m.frei and bike.input_enabled and f.halt.is_empty(); m.bezahlt = bezahlt
		if o and o.in_szene():
			sah = true; leer = 0; var n := 0
			for k in 2:
				var x: Node3D = o.szene.fig[k]; if x.zustand != "frei": alt[k] = Vector3.INF; continue
				n += 1; if alt[k] != Vector3.INF: m.sprung = maxf(m.sprung, (alt[k] as Vector3).distance_to(x.global_position))
				alt[k] = x.global_position
			m.draussen = maxi(m.draussen, n)
			for nr: int in net.players:
				var kn: Node3D = net.players[nr].get("knoten"); if nr == net.ich or kn == null or kn.get("fuss") == null: continue
				if not is_instance_valid(kn.n) and kn.has_method("_modell"): kn._modell(); continue
				if alt[1] != Vector3.INF: m.nah = minf(m.nah, (alt[1] as Vector3).distance_to(kn.global_position if not kn.fuss.an else kn.fuss.ort))
				if kn.fuss.an and kn.fuss.gang.r != null and not kn.fuss.gang.greif.is_empty(): m.hand = maxf(m.hand, kn.fuss.gang.hand_welt("r").origin.y - kn.fuss.ort.y)
		elif sah: leer += 1; if leer > 60: m.sitzen = o.im_wagen(); break
	var q := FileAccess.open(str(arg.melde), FileAccess.WRITE); q.store_string(JSON.stringify(m)); q.close(); await takte(60 * 3); net.leave(); await takte(20)
func _verb(n: Node) -> void: if pol.teilen.net == null: pol.teilen.verbinde(n)
