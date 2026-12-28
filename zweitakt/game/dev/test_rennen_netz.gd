extends SceneTree
## DRAG RACE ZU ZWEIT mit zwei ganzen Spielen (scenes/main.tscn) ohne Bild: fragen, zusagen, aufstellen, fahren, Revanche mit Frühstart, aufgeben, Leitung weg. Aufruf über dev/test_rennen_netz.sh ORDNER
var a := {}; var o := ""; var g: Node; var main: Node; var net: Node; var ui: Node; var k: Node; var rot := 0; var gut := 0; var ich := ""; var er := ""; var S: GDScript; var wirt := false; var enden := 0
func _initialize() -> void: _run.call_deferred()
func ok(was: String, x: bool, dazu := "") -> void: gut += int(x); rot += int(not x); print("%s  %s: %s  %s" % ["gut " if x else "ROT ", ich, was, dazu])
func bis(f: Callable, s: float) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		if f.call(): return true
		await process_frame
	return bool(f.call())
func warte(s: float) -> void: await create_timer(s, true, false, true).timeout
func setze(n: String, v := "1") -> void: var d := FileAccess.open(o + n + "_" + ich, FileAccess.WRITE); d.store_string(v); d.close()
func lies(n: String, s := 120.0) -> String:
	var p := o + n + "_" + er; await bis(func() -> bool: return FileAccess.file_exists(p) and FileAccess.get_file_as_string(p) != "", s); return FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""
## Beide sind an derselben Stelle im Test
func treffen(n: String) -> void: setze(n); await lies(n)
func taste(t: Key) -> void:
	for an: bool in [true, false]: var e := InputEventKey.new(); e.physical_keycode = t; e.keycode = t; e.pressed = an; Input.parse_input_event(e); await warte(.12)
func lenk() -> float:
	var b: RigidBody3D = g.player; var r: Vector2 = S.ri(k.r.ort, k.ich.s + 6.0); var q: Vector2 = S.lage(k.r.ort, k.vorn(b)); var hz := -b.global_basis.z; var qv: float = Vector2(b.linear_velocity.x, b.linear_velocity.z).dot(Vector2(-r.y, r.x)); return clampf(-(q.y - S.SPUR[int(k.r.spur)]) * .10 - qv * .10 - r.angle_to(Vector2(hz.x, hz.z)) * 1.6, -1.0, 1.0)
func an_die_linie() -> bool:
	return await bis(func() -> bool:
		if k.ph == "stell" and k.ich: g.player.drive = {gas = .45 if k.ich.s < -3.0 and g.player.st.speed < 3.0 else 0.0, lenk = lenk() if g.player.st.speed > .5 else 0.0}
		return k.ph == "ampel", 30.0)
## Fährt nach Grün los (reak kleiner null: zu früh). weit = hört nach so vielen Metern auf zu lenken und gibt zurück
func fahre(reak: float, weit := 999.0) -> void:
	await bis(func() -> bool:
		if not k.ph in ["ampel", "lauf"] or k.ich == null: return true
		g.player.drive = {gas = 1.0 if (k.jetzt() - float(k.r.gruen)) / 1000.0 >= reak else 0.0, lenk = lenk() if g.player.st.speed > 1.0 else 0.0}; return k.ich.s > weit, 60.0)
	if weit > 900.0: g.player.drive = {gas = 0.0, bremse = .8, vorn = .4}
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	o = a.ordner + "/"; ich = a.rolle; wirt = ich == "wirt"; er = "gast" if wirt else "wirt"; g = root.get_node("Game"); S = load("res://scripts/rennen/strecken.gd")
	root.get_node("Events").toast.connect(func(t: String, x: String, _k: String) -> void: print("   [Meldung] ", t, " / ", x))
	change_scene_to_file("res://scenes/main.tscn"); await bis(func() -> bool: return current_scene != null and current_scene.get("ui") != null and current_scene.ui.offen("menue") and current_scene.ui._laden == null, 260.0); main = current_scene; ui = main.ui; net = main.mod.net
	g.settings.name = "Max" if wirt else "Kim"; g.start_new({moped = "s51" if wirt else "ninja"}); g.settings.pannen = false; load("res://scripts/bike/figur_daten.gd").nimm({}); var zh: GDScript = load("res://scripts/shop/zuhause.gd"); zh.setze(int(zh.liste()[0 if wirt else 7][0]))
	if wirt: ok("Runde offen", await net.host(24733)); setze("offen")
	else: await lies("offen", 260.0); await warte(1.5); ok("dabei", await net.join("127.0.0.1:24733"))
	ui.los(ui.start_multiplayer, ["host" if wirt else "join", str(net.my_code()), g.settings.name]); ok("fährt", await bis(func() -> bool: return ui.im_spiel and is_instance_valid(g.player) and g.fuss != null, 60)); await treffen("da"); await warte(4.0)
	k = get_first_node_in_group("rennen"); ok("Rennen hängt im Spiel", k != null and not k.laeuft()); if k == null: quit(1); return
	k.fertig.connect(func(_r: Dictionary, _l: Array) -> void: enden += 1); g.player.input_enabled = false; g.state.money = 200; var nr: int = net.players.keys().filter(func(i: int) -> bool: return i != int(net.ich))[0]
	print("LAUF")
	if wirt: var w: String = k.frag(nr, "moensheimer", 201, 50); ok("Kim gefragt", w == "" and not k.gefragt.is_empty(), w)
	else: ok("die Frage steht da", await bis(func() -> bool: return not k.frage.is_empty(), 5.0), str(k.frage)); await warte(.8); await taste(KEY_J)
	ok("beide werden aufgestellt", await bis(func() -> bool: return k.ph == "stell", 8.0), k.ph); await warte(1.5)
	ok("ich sehe den anderen auf der anderen Spur", absf(S.lage("moensheimer", Vector2(k.wo(nr).x, k.wo(nr).z)).y - S.SPUR[1 - int(k.r.spur)]) < .6, str(S.lage("moensheimer", Vector2(k.wo(nr).x, k.wo(nr).z))))
	ok("Ampel läuft", await an_die_linie(), "%s %.2f m, Uhr %s" % [k.ph, k.ich.s if k.ich else 0.0, k.uhr.ab]); setze("gruen", str(float(k.r.gruen))); await fahre(.2 if wirt else .5)
	ok("Lauf fertig", await bis(func() -> bool: return enden == 1, 60.0), k.ph); var e: Dictionary = k.ergebnis; print("   %s | %s | ich %s | er %s | %s €" % [e.get("titel"), e.get("satz"), e.get("ich_z"), e.get("er_z"), e.get("geld")])
	setze("z1", "%.3f %.3f %d" % [e.ich_z.gesamt, e.er_z.gesamt, g.state.money]); var x := (await lies("z1")).split(" "); ok("beide Zettel zeigen dasselbe", absf(float(x[0]) - e.er_z.gesamt) < .002 and absf(float(x[1]) - e.ich_z.gesamt) < .002, str(x))
	ok("Geld geht auf", int(e.geld) == (-50 if wirt else 65) and (g.state.money == 150 if wirt else g.state.money >= 265), "%+d, jetzt %d €" % [e.geld, g.state.money]); var vor: int = g.state.money; ok("mit der Ninja ist Kim vorn", e.ich == (not wirt), str(e.titel))
	print("REVANCHE"); await treffen("rev"); await warte(1.0); k.nochmal(); ok("wieder an der Linie, Spuren getauscht", await bis(func() -> bool: return k.ph == "stell", 10.0) and int(k.r.spur) == (1 if wirt else 0), k.ph); ok("Ampel läuft", await an_die_linie())
	if wirt: await fahre(-.7); ok("zu früh", k.ph == "dunkel" and k.ich != null and k.ich.frueh, k.ph)
	else: await bis(func() -> bool: return k.ph == "dunkel", 6.0); ok("Max war zu früh, steht da", k.warnung.contains("Max"), k.warnung)
	ok("beide nochmal an die Linie", await bis(func() -> bool: return k.ph == "stell", 6.0), k.ph); ok("Ampel läuft nochmal", await an_die_linie()); await fahre(.2, 60.0)
	if wirt: k.aufgeben(); ok("aufgegeben", await bis(func() -> bool: return enden == 2, 60.0) and k.ergebnis.titel == "Verloren" and int(g.state.money) == 100, "%s %d €" % [k.ergebnis.get("titel"), g.state.money])
	else: await fahre(.2); ok("Max gibt auf, Kim gewinnt", await bis(func() -> bool: return enden == 2, 30.0) and k.ergebnis.ich and int(k.ergebnis.geld) == 58 and int(g.state.money) >= vor + 58, "%s %+d €" % [k.ergebnis.get("titel"), k.ergebnis.get("geld", 0)])
	if wirt: k.zettel_zu(); setze("zu")
	else: await lies("zu"); await warte(1.0); ok("Max hat zugemacht, mein Zettel steht noch", k.ph == "ende" and not k.ergebnis.is_empty() and k.r.get("allein", false), k.ph); k.zettel_zu()
	await treffen("weg"); print("LEITUNG WEG"); g.player.drive = {}
	if not wirt: var w2: String = k.frag(nr, "moensheimer", 201, 20); ok("Max gefragt", w2 == "", w2)
	else: await bis(func() -> bool: return not k.frage.is_empty(), 5.0); k.antworte(true)
	ok("aufgestellt", await bis(func() -> bool: return k.ph == "stell", 8.0), k.ph); ok("Ampel läuft", await an_die_linie()); await fahre(.2, 25.0); var geld: int = g.state.money
	if not wirt: net.leave(); ok("wer geht, hat kein Rennen mehr", await bis(func() -> bool: return not k.laeuft(), 5.0), k.ph)
	else: ok("Kim ist weg: das Rennen endet", await bis(func() -> bool: return enden == 3 or not k.laeuft(), 30.0), k.ph); ok("und kostet nichts", g.state.money >= geld, "%d € | %s" % [g.state.money, k.ergebnis.get("satz", "")]); ok("mein Zettel weiß, dass Kim weg ist, keine Revanche", k.r.get("weg", false) and k.r.get("allein", false) and k._zone == "", str(k.r)); k.zettel_zu(); ok("alles weggeräumt", k.ph == "" and k.gegner == null)
	print("ERGEBNIS rennen_netz %s: %d gut, %d rot" % [ich, gut, rot]); await treffen("ende"); net.leave(); await warte(.5); quit(mini(rot, 1))
