extends "res://dev/test_ab_online.gd"
## ADMIN MIT ZWEI GANZEN SPIELEN: Der Gastgeber ist ein normaler Spieler, der Gast ist Admin und drueckt jeden Befehl einmal auf den anderen und einmal auf alle. Danach muss alles wieder sein wie vorher: fahren, absteigen, aufsteigen.
##   cd game && dev/test_admin_online.sh ORDNER [--teil=...] [--nur=...] [--ab=...]          Teile: rechte himmel geschenke koerper zufuss show ende
const CODE := "PROBE-PROBE-PROBE-PROBE"; const TEILE := ["rechte", "himmel", "geschenke", "koerper", "zufuss", "neu", "event", "show", "ende"]
var Admin: GDScript; var Liste: GDScript; var ad: Node; var _bt := 0; var _da_n := 0; var _raus := false; var andere := ""
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	o = a.ordner + "/"; ich = a.rolle; andere = "gast1" if ich == "wirt" else "wirt"; g = root.get_node("Game"); root.get_node("Events").toast.connect(func(t: String, x: String, _k: String) -> void: print("   [Meldung] ", t, " / ", x))
	Liste = load("res://scripts/net/admin_liste.gd"); Admin = load("res://scripts/net/admin.gd"); Admin.datei = "res://dev/admin_probe.json"
	change_scene_to_file("res://scenes/main.tscn"); await bis(func() -> bool: return current_scene != null and current_scene.get("ui") != null and current_scene.ui.offen("menue") and current_scene.ui._laden == null, 260.0); main = current_scene; ui = main.ui; net = main.mod.net; net.upnp_an = false; net.treff_an = false
	g.settings.name = "Tom" if ich == "wirt" else "Chef"; if not g.has_save(): g.start_new({moped = a.get("moped", "s51")})
	ad = get_first_node_in_group("admin"); if ad == null: print("   (main.gd legt den Admin noch nicht an, das macht hier der Test)"); ad = Admin.new(); main.add_child(ad)
	ok("Schluessel da, Wirkungen da", ad.moeglich() and ad.knoten.size() == 2, str(ad.knoten.keys())); ad.befehl_da.connect(func(_i: String, _d: Dictionary) -> void: _da_n += 1)
	load("res://scripts/bike/figur_daten.gd").nimm({}); var zh: GDScript = load("res://scripts/shop/zuhause.gd"); zh.setze(int(zh.liste()[int(a.nr) * 7][0]))
	if ich == "wirt": ok("Runde offen", await net.host(24761)); setze("offen")
	else: await lies("offen", 300.0); ok("Dabei", await net.join("127.0.0.1:24761"))
	ui.los(ui.start_multiplayer, ["host" if net.gastgeber else "join", str(net.my_code()), g.settings.name]); ok("Faehrt", await bis(func() -> bool: return ui.im_spiel and is_instance_valid(g.player) and g.fuss != null, 60)); await warte(4.0)
	process_frame.connect(_bericht); await hin(); setze("da_" + ich); await lies("da_" + andere, 300.0); await warte(1.5); ok("Am Anfang alles heil", heil(), was_ist())
	if ich == "wirt": await _wirt()
	else: await _admin()
	print("%s: %d Pruefungen, %d Fehler" % [ich, zahl, fehl]); process_frame.disconnect(_bericht); net.leave(); await warte(.5); quit(mini(fehl, 100))
## Auf die rechte Spur einer echten Strasse, hintereinander mit 22 m Abstand. (Feste Punkte daneben: Dort klemmte das Vorderrad im Stand am Bordstein)
func hin() -> void:
	var st: GDScript = load("res://scripts/jobs/strecke.gd"); var h: Dictionary = st.halt(Vector2(18, 965), 60.0); if int(a.nr) > 0: var q: Dictionary = st.halt(h.ort - h.dir * 22.0 * int(a.nr), 14.0); if not q.is_empty(): q.dir = q.dir if (q.dir as Vector2).dot(h.dir) >= 0.0 else -q.dir; h = q
	var p: Vector2 = h.ort; g.player.teleport(Vector3(p.x, main.ground_y(p.x, p.y) + .05, p.y), atan2(-h.dir.x, -h.dir.y)); await warte(1.5)
func heil() -> bool: return faul() == ""
## "" = steht oder sitzt da wie vorher
func faul() -> String:
	var b: Node3D = g.player; var f: Node3D = g.fuss; if not is_instance_valid(b) or not is_instance_valid(f): return "kein Moped"
	if b.st.crashed and not (f.zustand == f.Z.LAUFEN and f.moped_ort().distance_to(f.global_position) < 40.0): return "liegt"          # er steht wieder und das Moped liegt noch da: normal, er hebt es selbst auf
	if not f.zustand in [f.Z.FAHREN, f.Z.LAUFEN]: return "Zustand %d" % f.zustand
	if f.zustand == f.Z.FAHREN and (b.freeze or not b.input_enabled or not b.drive.is_empty()): return "fest (freeze %s, input %s, drive %s)" % [b.freeze, b.input_enabled, b.drive]
	var q: Vector3 = g.ich().global_position; if absf(q.y - main.ground_y(q.x, q.z)) > 1.6: return "%.1f m neben dem Boden" % (q.y - main.ground_y(q.x, q.z))
	if paused or g.in_menu: return "Pause"
	var v: Node3D = b.get("visual") if b.get("visual") is Node3D else null; if v and v.global_basis.get_scale().distance_to(Vector3.ONE) > .02: return "Groesse %s" % v.global_basis.get_scale()
	if absf(float(ProjectSettings.get_setting("physics/3d/default_gravity")) - float(PhysicsServer3D.area_get_param(b.get_world_3d().space, PhysicsServer3D.AREA_PARAM_GRAVITY))) > .05: return "Schwerkraft"
	return ""
func was_ist() -> String: var f := faul(); return "" if f == "" else f + " · " + lage()
func _bericht() -> void:
	if Time.get_ticks_msec() < _bt: return
	_bt = Time.get_ticks_msec() + 120; var b: Node3D = g.player; var q: Vector3 = g.ich().global_position; var d := {faul = faul(), da = _da_n, geld = g.state.money, tempo = b.st.speed, ort = [q.x, q.y, q.z], hoch = q.y - main.ground_y(q.x, q.z), zustand = g.fuss.zustand, laeuft = ad.laeuft().map(func(e: Dictionary) -> String: return e.id), admin = ad.darf(), show = ad.show_stand(), besitz = str(g.state.get("owned", {})).length(), neu = g.state.get("enthuellt", []), mopeds = g.state.bikes.keys(), regie = str(load("res://scripts/szene/regie.gd").hole().besitzer())}
	var fa := FileAccess.open(o + "s_%s.neu" % ich, FileAccess.WRITE); fa.store_string(JSON.stringify(d)); fa.close(); DirAccess.rename_absolute(o + "s_%s.neu" % ich, o + "s_%s.json" % ich)
func er() -> Dictionary: var x: Variant = JSON.parse_string(FileAccess.get_file_as_string(o + "s_%s.json" % andere)) if FileAccess.file_exists(o + "s_%s.json" % andere) else null; return x if x is Dictionary else {}

# ------------------------------------------------------------------ Der normale Gastgeber: tut, was der Admin ihm ueber eine Datei sagt
func _wirt() -> void:
	var n := 0
	while not _raus:
		n += 1; var t := await lies("auftrag%d" % n, 600.0); if t == "": ok("Admin meldet sich", false); return
		match t:
			"darf_nicht": ok("normaler Gastgeber darf nichts", not ad.darf() and ad.befehl("geld", 0, 1000) != "" and ad.show_an(5, 10) != "")
			"runter": await _ab()
			"drauf": await _auf_()
			"hin": await _heile()
			"fahren": await _fahre()
			"schluss": _raus = true
		setze("erledigt%d" % n)
var _auf_n := 0
func lass(t: String, warten := true) -> void: _auf_n += 1; setze("auftrag%d" % _auf_n, t); if warten: await lies("erledigt%d" % _auf_n, 60.0)
func _ab() -> void: var f: Node3D = g.fuss; await taste(KEY_U); ok("%s: abgestiegen" % ich, await bis(func() -> bool: return f.zustand == f.Z.LAUFEN, 7.0), lage())
func _auf_() -> void: var f: Node3D = g.fuss; f.aufsteigen(); ok("%s: wieder drauf" % ich, await bis(func() -> bool: return f.zustand == f.Z.FAHREN, 12.0), lage())
## Nach einem Sturz selbst wieder aufsteigen, sonst alles lassen
func _heile() -> void:
	var f: Node3D = g.fuss; await bis(func() -> bool: return f.zustand == f.Z.LAUFEN or f.zustand == f.Z.FAHREN and not g.player.st.crashed, 20.0); if f.zustand == f.Z.LAUFEN: var lag: bool = g.player.st.crashed or f.moped_liegt; f.aufsteigen(); ok("%s: %s" % [ich, "hebt es auf und sitzt" if lag else "sitzt wieder"], await bis(func() -> bool: return f.zustand == f.Z.FAHREN and not g.player.st.crashed, 25.0), lage())
	await hin()
func _fahre() -> void:
	Input.action_press("gas"); var v := 0.0; var t := Time.get_ticks_msec(); var spur := PackedStringArray(); var n0 := Engine.get_physics_frames(); var weiter := 0
	while Time.get_ticks_msec() - t < 3500:
		await process_frame; v = maxf(v, absf(g.player.st.speed)); var b: Node3D = g.player
		if Time.get_ticks_msec() - t >= weiter: weiter += 400; spur.append("%.1f:%.1f/G%d/%s%s/gas%.1f/rpm%d/K%.1f" % [(Time.get_ticks_msec() - t) * .001, b.st.speed, b.motor.gear, "A" if b.motor.aus else "", "L" if b.motor.running else "-", b._gas, b.st.rpm, b.motor.clutch_pos])
	if v < 3.0 or g.player.st.speed < 1.0:          # was steht vor ihm?
		var fo := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .7; fo.shape = ku; fo.exclude = [g.player.get_rid()]; fo.transform.origin = g.player.global_position - g.player.global_basis.z * 1.2 + Vector3.UP * .95; fo.collision_mask = 0xffffffff
		for q: Dictionary in g.player.get_world_3d().direct_space_state.intersect_shape(fo, 8): print("   Vor ihm: ", q.collider.get_path() if q.collider is Node else q.collider, "  Ebene ", q.collider.get("collision_layer"), "  Ort ", q.collider.get("global_position"), "  Form ", q.shape, "  ", q.collider.get_meta_list())
	if v < 3.0: print("   Spur (%d Takte) " % (Engine.get_physics_frames() - n0), "  ".join(spur), "  mein Ort ", g.player.global_position, "  andere ", net.players.keys().filter(func(q: int) -> bool: return q != net.ich).map(func(q: int) -> Vector3: return net.ort_von(q)))
	Input.action_release("gas"); Input.action_press("bremse"); await bis(func() -> bool: return absf(g.player.st.speed) < .4, 7.0); Input.action_release("bremse"); ok("%s: faehrt an und haelt" % ich, v > 3.0 and absf(g.player.st.speed) < 1.0, "%.1f m/s" % v)

# ------------------------------------------------------------------ Der Admin
func _admin() -> void:
	var t: Array = Array(str(a.teil).split(",")) if a.has("teil") else TEILE; ok("Code eingeben", ad.freischalten(CODE) == ""); ok("Gastgeber hat es geprueft", await bis(func() -> bool: return ad.darf(), 6.0)); ok("Gastgeber selbst darf nicht", er().get("admin") == false)
	for x: String in TEILE: if x in t: print("== ", x); await call("_" + x)
	await lass("schluss")
func nur(l: Array) -> Array: var w: Array = Array(str(a.nur).split(",")) if a.has("nur") else l; return l.filter(func(x: String) -> bool: return x in w)
func _rechte() -> void: await lass("darf_nicht")
## Ein Befehl: kommt an, laeuft, ist nach der Zeit vorbei, beide sind danach heil
func druecke(id: String, z: int, w: Variant, sek := -1.0, ruhe := 1.5) -> void:
	var name_ := "%s%s %s" % [id, "" if w == null else " " + str(w), "alle" if z == 0 else ("Gastgeber" if z != net.ich else "ich")]; var vor := int(er().get("da", 0)); var r: String = ad.befehl(id, z, w, sek); if r != "": ok(name_, false, r); return
	var an: bool = await bis(func() -> bool: return int(er().get("da", 0)) > vor, 4.0); var h := {er = 0.0, ich = 0.0}; var t := Time.get_ticks_msec()
	await bis(func() -> bool: h.er = maxf(h.er, float(er().get("hoch", 0.0))); h.ich = maxf(h.ich, g.ich().global_position.y - main.ground_y(g.ich().global_position.x, g.ich().global_position.z)); return Time.get_ticks_msec() - t > ruhe * 1000 and ad.laeuft().is_empty() and (er().get("laeuft", [0]) as Array).is_empty() and heil() and er().get("faul") == "", 34.0); await warte(.4)
	ok(name_, an and heil() and er().get("faul") == "" and ad.laeuft().is_empty(), "%.1f s%s%s%s" % [(Time.get_ticks_msec() - t) * .001, ", Gastgeber bis %.1f m hoch" % h.er if h.er > 1.6 else "", ", ich bis %.1f m hoch" % h.ich if h.ich > 1.6 else "", "" if heil() and er().get("faul") == "" else " · Gastgeber: %s · ich: %s" % [er().get("faul"), was_ist()]])
func reihe(ids: Array, sek: float) -> void:
	for id: String in nur(ids):
		if a.has("ab"): if id == str(a.ab): a.erase("ab")          # --ab=umwerfen: alles davor auslassen (weiter nach einem Abbruch)
		if a.has("ab"): continue
		var b: Dictionary = Liste.BEFEHLE[id]; var w: Array = b.werte.map(func(q: Array) -> Variant: return q[0]) if b.werte.size() else [null]; var s := sek if b.sek > 0.0 else -1.0
		if b.art != "alle": for i in w.size(): await druecke(id, net.wirt, w[i], s); if id == "umwerfen": await lass("hin")
		if b.art != "einer": for i in (w.size() if b.art == "alle" else 1): await druecke(id, 0, w[i], s); if id == "umwerfen": await lass("hin"); await _heile()
func _himmel() -> void: await reihe(["feuerwerk", "boellerregen", "disco", "wetter", "zeit", "nachricht"].filter(func(x: String) -> bool: return x != "nachricht"), 5.0); ok("Nachricht", ad.befehl("nachricht", 0, "Gleich geht es los!") == ""); await warte(1.0)
func _geschenke() -> void:
	var ge := int(er().geld); var be := int(er().besitz); var ich_vor: int = g.state.money; await reihe(["geld"], -1.0); await warte(.6); ok("Geld angekommen", int(er().geld) - ge == 1300 and g.state.money - ich_vor == 50, "Gastgeber +%d, ich +%d" % [int(er().geld) - ge, g.state.money - ich_vor]); await reihe(["geldregen", "geld_mal", "volltank"], 6.0); await reihe(["paket"], -1.0); await warte(4.0); ok("Pakete angekommen", int(er().besitz) > be, "%d -> %d Zeichen Besitz" % [be, int(er().besitz)])
func _weit() -> float: return g.ich().global_position.distance_to(net.ort_von(net.wirt))
func _koerper() -> void:
	await hin(); await reihe(["rakete"], -1.0); await reihe(["ballon", "verkehrt", "kaefig", "winzig", "riesig", "dickkopf", "turbo", "mond", "umwerfen"], 6.0); await lass("hin"); await hin(); await reihe(["sterne"], -1.0); await druecke("sterne", 0, "weg")
	if nur(["hin", "hierher"]).is_empty(): return
	var p := Vector2(90, 940); g.player.teleport(Vector3(p.x, main.ground_y(p.x, p.y) + .05, p.y), 0.0); await warte(1.5); var v0: float = _weit(); await druecke("hin", net.wirt, null); ok("hin: neben ihm", v0 > 30.0 and _weit() < 12.0 and _weit() > .8, "%.1f -> %.1f m" % [v0, _weit()]); g.player.teleport(Vector3(p.x, main.ground_y(p.x, p.y) + .05, p.y), 0.0); await warte(1.5); await druecke("hierher", net.wirt, null); ok("hierher: er steht neben mir", _weit() < 14.0 and _weit() > .8, "%.1f m" % _weit()); await lass("hin"); await druecke("hierher", 0, null); ok("hierher alle", _weit() < 14.0 and _weit() > .8, "%.1f m" % _weit()); await lass("hin"); await hin()
func _zufuss() -> void:
	await lass("runter"); await _ab(); await reihe(["rakete"], -1.0); await reihe(["ballon", "kaefig", "verkehrt", "winzig", "dickkopf", "turbo", "mond"], 5.0); for id: String in nur(["hierher"]): await druecke(id, net.wirt, null)
	await warte(1.0); await lass("drauf"); await _auf_(); await lass("hin"); await hin()
func _neu() -> void: await lass("hin"); await _heile(); await reihe(["musik", "licht", "farbe", "regnet", "ufo", "beben", "eis", "hopser", "schub", "glatteis", "hupen", "treffpunkt"], 4.0); ok("Countdown", ad.befehl("countdown", 0, 10) == ""); await warte(13.0); ok("Countdown ist vorbei", ad.laeuft().is_empty(), str(ad.laeuft()))
## Das Live-Event: beide sehen die Buehne, danach haben beide die zwei Maschinen und fahren weiter
func _event() -> void:
	await lass("hin"); await _heile(); ok("vorher geheim", g.geheim("rieju") and g.geheim("fantic") and (er().neu as Array).is_empty()); var regie: Node = load("res://scripts/szene/regie.gd").hole(); var wer0 := str(regie.besitzer())
	ok("Enthuellung", ad.befehl("enthuellung", 0, "alle") == ""); var t := Time.get_ticks_msec()
	ok("Kamera auf der Buehne, bei beiden", await bis(func() -> bool: return str(regie.besitzer()) != wer0 and str(er().get("regie", wer0)) != wer0, 30.0), str([str(regie.besitzer()), er().get("regie")]))
	ok("beide haben beide", await bis(func() -> bool: return g.state.bikes.has("rieju") and g.state.bikes.has("fantic") and "rieju" in er().mopeds and "fantic" in er().mopeds, 100.0), str([g.state.bikes.keys(), er().mopeds]))
	ok("Ende: alles wie vorher", await bis(func() -> bool: return str(regie.besitzer()) == wer0 and str(er().get("regie")) == wer0 and ad.laeuft().is_empty() and heil() and er().get("faul") == "", 50.0), "%.0f s, ich: %s, Gastgeber: %s" % [(Time.get_ticks_msec() - t) * .001, was_ist(), er().get("faul")]); ok("nicht mehr geheim", not g.geheim("rieju") and g.kaufbar("rieju")); ok("alle vier", ["rocks", "r125"].all(func(q: String) -> bool: return g.state.bikes.has(q) and q in er().mopeds)); ok("danach startet der Admin Abuse von selbst", await bis(func() -> bool: return ad.show_stand().get("phase", "") in ["vorlauf", "an"] and er().get("show", {}).get("phase", "") in ["vorlauf", "an"], 6.0)); ad.show_aus(); await bis(func() -> bool: return ad.show_stand().get("phase", "aus") == "aus", 5.0); await warte(9.0)
func _show() -> void:
	ok("Show starten", ad.show_an(1, 3) == ""); ok("Gastgeber sieht den Vorlauf", await bis(func() -> bool: return er().get("show", {}).get("phase") == "vorlauf", 3.0)); var vor := int(er().da); ok("laeuft", await bis(func() -> bool: return er().get("show", {}).get("phase") == "an", 8.0)); await lass("fahren", false); await _fahre(); ok("Show ist zu Ende", await bis(func() -> bool: return ad.show_stand().is_empty() and (er().get("show", {0: 0}) as Dictionary).is_empty(), 90.0), "%d Sachen" % (int(er().da) - vor)); ad.stopp(); await warte(2.0); await lies("erledigt%d" % _auf_n, 30.0); await lass("hin"); await _heile(); ok("danach beide heil", heil() and er().faul == "", "%s / %s" % [er().faul, was_ist()])
func _ende() -> void:
	await lass("hin"); await _heile(); await lass("fahren", false); await _fahre(); await lies("erledigt%d" % _auf_n, 30.0); await lass("runter"); await _ab(); var k: Node3D = net.players[net.wirt].knoten; ok("ich sehe ihn zu Fuss", await bis(func() -> bool: return k.fuss != null and k.fuss.an, 5.0)); await lass("drauf"); await _auf_(); ok("ich sehe ihn wieder auf dem Moped", await bis(func() -> bool: return not k.fuss.an, 5.0)); await lass("fahren", false); await _fahre(); await lies("erledigt%d" % _auf_n, 30.0); ok("Alles wie vorher", heil() and er().faul == "", "%s / %s" % [er().faul, was_ist()])
