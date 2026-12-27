extends SceneTree
## Pruefstand fuer NAJIB, SCHWARZMARKT und BOELLER ohne Bild: echter Boden, echtes Moped, echter Spieler zu Fuss.
##   cd game && XDG_DATA_HOME=/tmp/x godot --headless --fixed-fps 60 --path . --script res://dev/test_schwarzmarkt.gd -- [--only=ware,stand,platz,haltung,post,kauf,seite,regel,knall,nah,netz,streife] [--laut]
var a := {}; var g: Node; var ev: Node; var w: Node3D; var kern: Node3D; var n: Node3D; var bike: RigidBody3D; var f: Node3D; var eco: Node; var bo: Node3D; var fehler := 0; var zahl := 0; var gesagt: Array = []; var toasts: Array = []
var Waren: GDScript; var Platz: GDScript
func _initialize() -> void: _lauf.call_deferred()
func ok(t: String, x: bool, info := "") -> void:
	zahl += 1; if not x: fehler += 1
	print("  %s %s  %s" % ["ok    " if x else "FEHLER", t, info])
func takt(k: int) -> void: for i in k: await physics_frame
func bis(k: int, c: Callable) -> bool:
	for i in k:
		await physics_frame; if c.call(): return true
	return false
func stunde(h: float) -> void: g.state.hour = h; ev.time_changed.emit(h)
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); g.fluechtig = true; g.settings = g.default_settings(); g.state = g.new_state(); g.state.weather = "klar"; g.state.money = 5000; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false
	Waren = load("res://scripts/shop/markt_waren.gd"); Platz = load("res://scripts/shop/schwarzmarkt.gd"); eco = load("res://scripts/career/economy.gd").new(); root.add_child(eco)
	w = load("res://scripts/world/world.gd").new(); root.add_child(w); g.world = w; await w.build(["ground"]); var lm: Node3D = load("res://scripts/world/landmarks.gd").new(); w.add_child(lm); lm._materialien(); w.sys["landmarks"] = lm
	ev.say.connect(func(wer: String, t: String, _s: float) -> void: gesagt.append(t); if a.has("laut"): print("      %s: %s" % [wer, t]))
	ev.toast.connect(func(t: String, u: String, _k: String) -> void: toasts.append(t + ": " + u); if a.has("laut"): print("      [%s] %s" % [t, u]))
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(Vector3(15, w.sys.ground.ground_y(15, 975) + .05, 975), -.6)
	f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); await takt(40)
	kern = load("res://scripts/life/freunde.gd").new(); root.add_child(kern); for q: String in kern.leute.keys(): if q != "najib": kern.leute[q].queue_free(); kern.leute.erase(q)
	n = kern.leute.najib; bo = load("res://scripts/shop/boeller.gd").hole()
	for t: String in str(a.get("only", "ware,stand,platz,haltung,post,kauf,seite,regel,knall,nah,netz")).split(","): print(t.to_upper()); await call("t_" + t)
	print("SCHWARZMARKT %s, %d Pruefungen" % ["OK" if fehler == 0 else "FEHLER %d" % fehler, zahl]); quit(mini(fehler, 1))

func t_ware() -> void:
	var hu := Control.new(); hu.size = Vector2(1920, 1080); root.add_child(hu); var az: Control = load("res://scripts/shop/boeller_anzeige.gd").new(); az.b = bo; hu.add_child(az); await takt(2)
	ok("Boeller-Zeile fuellt das HUD", az.size.is_equal_approx(hu.size), str(az.size)); hu.queue_free()
	stunde(23.0); var l: Array = Waren.liste(); var b := l.filter(func(x: Dictionary) -> bool: return x.art == "boeller"); var t := l.filter(func(x: Dictionary) -> bool: return x.art == "teil")
	ok("drei Sorten Boeller", b.size() == 3); ok("einige Teile", t.size() >= 2, str(t.map(func(x: Dictionary) -> String: return "%s %d statt %d" % [Waren.name_von(x), x.preis, x.neu])))
	ok("Teile sind guenstiger und ohne Zulassung", t.all(func(x: Dictionary) -> bool: return x.preis < x.neu and x.preis > x.neu * .7 and Waren.ohne_zulassung(g.part(x.teil), x.bike) and x.bike in g.state.bikes))
	stunde(2.0); g.state.hour = 2.0; ok("um 2 Uhr noch dieselbe Nacht oder die davor", Waren.nacht() == load("res://scripts/law/zulassung.gd").tag() - 1)
	stunde(23.0); var naechte := {}; var n0: int = Waren.nacht(); for i in 60: var o: Array = Waren._neu(n0 + i); naechte[str(o.map(func(x: Dictionary) -> String: return str(x.get("teil", ""))))] = true; if o.size() < 4: ok("Nacht %d hat genug Ware" % i, false)
	ok("jede Nacht etwas anderes", naechte.size() > 40, str(naechte.size()))
	for m: String in g.catalog.bikes: var alt: Dictionary = g.state.bikes; g.state.bikes = {m: g.stock_config(m)}; var c: String = g.state.current; g.state.current = m; var z: Array = Waren._neu(n0).filter(func(x: Dictionary) -> bool: return x.art == "teil"); ok("Ware fuer " + m, z.size() >= 1, str(z.map(func(x: Dictionary) -> String: return "%s %d/%d" % [x.teil, x.preis, x.neu]))); g.state.bikes = alt; g.state.current = c
func t_stand() -> void:
	stunde(23.0); for alt: Variant in [{kennt = true, ruf = 40, tag = 3, waren = [{id = "s1", art = "moped", bike = "s51", preis = 200}, {id = "s2", art = "schild", text = "1", preis = 5}, null, 7], zu = 3}, "kaputt", 5, {nacht = "x", waren = "y"}, {nacht = Waren.nacht(), waren = [{id = "t", art = "teil", teil = "gibtsnicht", bike = "s51", preis = 10}, {id = "b", art = "boeller", stufe = 9, preis = 3}, {id = "b1", art = "boeller", stufe = 1, preis = 6, n = 2, stk = 3}]}]:
		g.state.schwarzmarkt = alt; var l: Array = Waren.liste(); ok("alter Stand laedt", l.all(func(x: Dictionary) -> bool: return x.art in ["teil", "boeller"]) and l.size() >= 1, str(l.size()))
	g.state.erase("schwarzmarkt"); var j: Variant = JSON.parse_string(JSON.stringify({w = Waren.liste()})); g.state.schwarzmarkt = {nacht = float(Waren.nacht()), waren = j.w, gekauft = 0.0}; ok("nach Speichern und Laden noch da", Waren.liste().size() == j.w.size()); ok("und kaufbar", Waren.kaufen("b1")); g.state.erase("schwarzmarkt")
	for alt: Variant in [null, 3, {vorrat = "x"}, {vorrat = [1], wahl = 9}]: g.state.boeller = alt; bo._fach(); ok("Boeller-Stand heilt", bo.anzahl() >= 0 and bo.wahl() >= 0)
	g.state.erase("boeller")
## Spieler zu Fuss an einen Ort im Rahmen des Platzes
func hin(p: Vector2, blick := Vector2(0, 1)) -> void:
	var q: Vector2 = Platz.welt(p); w.sys.ground.ensure_collision(Vector3(q.x, 55, q.y), 60.0)
	if not g.zu_fuss(): bike.teleport(Vector3(q.x, w.sys.ground.ground_y(q.x, q.y) + .05, q.y), 0.0); await takt(40); f.absteigen(); await bis(200, func() -> bool: return f.zustand == f.Z.LAUFEN); await takt(20)
	f.gang.setze(Vector3(q.x, w.sys.ground.ground_y(q.x, q.y, 56.5), q.y), Platz.blick(blick)); f.global_position = f.gang.ort; f.gier = f.gang.gier; await takt(5)
func t_platz() -> void:
	stunde(14.0); await hin(Vector2(-6.9, -90)); await takt(60); ok("tagsueber ist keiner da", not n.geladen and n.platz == null)
	stunde(23.0); await hin(Vector2(-6.9, -40)); await takt(90); ok("steht man daneben, taucht er nicht auf", not n.geladen)
	await hin(Vector2(-6.9, -120)); var ruck := 0.0; var t0 := Time.get_ticks_usec(); for i in 400: await physics_frame; var t := Time.get_ticks_usec(); ruck = maxf(ruck, (t - t0) * .001); t0 = t; if n.figur: break
	ok("nachts ist er da", n.geladen and n.platz.steht and is_instance_valid(n.figur), "laengstes Bild %.0f ms" % ruck); await takt(30)
	ok("Transporter steht", is_instance_valid(n.platz.wagen)); ok("Auslage steht", is_instance_valid(n.auslage) and n.auslage.bereit()); var b0: float = n.figur.boden(n.figur.global_position); ok("steht auf dem Boden", absf(n.figur.global_position.y - b0) < .03, "%.2f %.2f" % [n.figur.global_position.y, b0])
	await hin(Vector2(-7.05, -1.75)); await takt(200); ok("begruesst", gesagt.size() > 0 and kern.fach("najib").getroffen, str(gesagt)); ok("F-Hinweis", kern.hinweis().get("text", "") == "Najib fragen, was er hat", str(kern.hinweis())); ok("Haltung reden", n._pos == "reden")
	var v: Vector3 = f.global_position - n.figur.global_position; ok("schaut zum Spieler", absf(wrapf(n.figur.gier - atan2(-v.x, -v.z), -PI, PI)) < .15); ok("nicht im Spieler", Vector2(v.x, v.z).length() > .8, "%.2f m" % v.length())
	stunde(5.5); await takt(120); ok("morgens geht er nicht vor den Augen weg", n.geladen); ok("aber verkauft nichts", not n.offen() and Waren.geht(Waren.liste()[0]) != "")
	await hin(Vector2(-6.9, -110)); await takt(90); ok("weg, sobald keiner da ist", not n.geladen and n.platz == null and n.figur == null and n.auslage == null)
	stunde(23.0); await bis(500, func() -> bool: return n.figur != null); ok("naechste Nacht wieder da", n.figur != null); await takt(30)
## Pegel am Ausgang (Master, nach allen Reglern) beim Knall in verschiedenen Abstaenden. Echtzeit noetig: ohne --fixed-fps starten
func t_laut() -> void:
	var sx: Node = load("res://scripts/audio/sfx.gd").new(); root.add_child(sx); await create_timer(.5).timeout
	stunde(23.0); var p := Vector3(-167, w.sys.ground.ground_y(-167, 414), 414); w.sys.ground.ensure_collision(p, 80.0); var c := Camera3D.new(); root.add_child(c); c.make_current(); g.camera = c; var hoch := -99.0; var fang := AudioEffectCapture.new(); fang.buffer_length = 4.0; AudioServer.add_bus_effect(0, fang)
	for voll: bool in [false, true]:
		if voll: g.settings.vol_master = 1.0; g.settings.vol_fx = 1.0; g.settings.vol_umgebung = 1.0; sx.apply_volumes(true)
		for s: int in ([3] if voll else [3, 2, 1]):
			for m: float in ([20.0] if voll else [6.0, 20.0, 60.0, 250.0]):
				c.global_position = p + Vector3(m, 1.6, 0); await create_timer(.4).timeout; fang.clear_buffer(); bo.zuende(p, s, "Test"); bo._l[-1].zeit = .05; await create_timer(2.2).timeout
				var bu: PackedVector2Array = fang.get_buffer(fang.get_frames_available()); var sp := 0.0; for v in bu: sp = maxf(sp, maxf(absf(v.x), absf(v.y)))
				var fe := int(AudioServer.get_mix_rate() * .3); var rm := 0.0
				# lautestes Fenster von 0,3 s
				for i in range(0, bu.size() - fe, fe / 6):
					var su := 0.0
					for k in range(i, i + fe, 4): su += (bu[k].x * bu[k].x + bu[k].y * bu[k].y) * .5
					rm = maxf(rm, su / (fe / 4.0))
				print("    %s Stufe %d in %3.0f m: Spitze %.1f dBFS, lauteste 0,3 s %.1f dB" % ["voll auf" if voll else "Vorgabe ", s, m, linear_to_db(maxf(sp, 1e-5)), linear_to_db(maxf(sqrt(rm), 1e-5))]); hoch = maxf(hoch, linear_to_db(maxf(sp, 1e-5))); await create_timer(3.0 if s == 3 else .8).timeout
	ok("nie ueber -1 dBFS", hoch <= -.95, "%.2f" % hoch)
## Was kostet welcher Schritt beim Aufbau? (ms, ohne Bild)
func t_last() -> void:
	for mal in 2:
		var T := func(was: String, c: Callable) -> void: var t0 := Time.get_ticks_usec(); c.call(); print("    %-22s %5.0f ms" % [was, (Time.get_ticks_usec() - t0) * .001])
		var x: Node3D = Platz.new(); root.add_child(x); T.call("laden", func() -> void: x.laden(w)); while not x._da(x._dir + ".glb") or not x._da(x._wagen_datei()): await process_frame
		T.call("modell", x._modell); T.call("kollision", func() -> void: w.sys.landmarks._kollision(x.modell, x._D, x.NAME)); T.call("wagen", x._wagen); T.call("lampen", x._lampen)
		var au: Node3D = load("res://scripts/shop/markt_auslage.gd").new(); root.add_child(au); T.call("auslage bauen", func() -> void: au.bauen(Vector3(500, 55, -1200), 0.0)); for i in 12: T.call("auslage takt", func() -> void: au.takt(.016))
		var fg := [null]; T.call("figur", func() -> void: fg[0] = kern.figur("Najib", n.FARBEN, root)); T.call("figur takt", func() -> void: fg[0].takt(.016)); await takt(3); fg[0].queue_free(); au.queue_free(); x.weg(); x.queue_free(); await takt(5)
## Nachrichten: selten, erst wenn man ihn kennt, nie zweimal in drei Naechten
func t_post() -> void:
	await hin(Vector2(-6.9, -400)); stunde(23.0); n._laeuft(); var ff: Dictionary = kern.fach("najib"); ff.erase("post"); ff.getroffen = false; for i in 400: n._nt = 0.0; n._nebenbei(.1)
	ok("kennt man ihn nicht, schreibt er nicht", not ff.has("post")); ff.getroffen = true; for i in 400: n._nt = 0.0; n._nebenbei(.1)
	ok("in der ersten Nacht auch nicht", not ff.has("post")); ff.post_nacht = Waren.nacht() - 3; for i in 400: n._nt = 0.0; n._nebenbei(.1)
	ok("dann genau eine", ff.get("post", []).size() == 1, str(ff.get("post")))
func t_haltung() -> void:
	if n.figur == null: stunde(23.0); await hin(Vector2(-6.9, -120)); await bis(500, func() -> bool: return n.figur != null)
	for s: String in ["lehnen", "zaehlen", "schauen", "lehnen", "reden"]:
		n.zeig(s); await takt(260); var gr: Dictionary = n.figur.g.greif; var ab := 0.0
		if s in ["lehnen", "zaehlen"]: for q: String in ["l", "r"]: ab = maxf(ab, (n.figur.g.hand_welt(q) as Transform3D).origin.distance_to((gr[q].x as Transform3D).origin))
		ok(s, (s in ["lehnen", "zaehlen"]) == (gr.has("l") and gr.has("r")) and ab < .03, "Handmitte %.1f cm neben dem Ziel, rutscht %.1f cm" % [ab * 100, n.figur.g.rutsch * 100])
	n.zeig(""); await takt(30)
## Nur zum Einstellen: Haende auf der Tischkante bei verschiedener Neigung und Hocke
func t_mass() -> void:
	if n.figur == null: stunde(23.0); await hin(Vector2(-6.9, -120)); await bis(500, func() -> bool: return n.figur != null)
	n.zeig("lehnen"); await takt(200); var gg: RefCounted = n.figur.g; var r: Node3D = n.figur.r
	for q: String in ["l", "r"]:
		var s: Transform3D = n._schief(gg); var soll: Vector3 = s * (gg.lage().affine_inverse() * (gg.greif[q].x as Transform3D).origin); var sch: Vector3 = s * (r.P[r.bi["upperarm_" + q]] as Vector3); var ha: Vector3 = s * (gg.lage().affine_inverse() * (gg.hand_welt(q) as Transform3D).origin); var hu: Vector3 = s * (r.P[r.bi["pelvis"]] as Vector3); var w0: Transform3D = Transform3D(Basis(Vector3.UP, Platz.blick(Vector2(-1, 0))), n.figur.global_position).affine_inverse()
		print("    %s Schulter %s  Ziel %s  Hand %s  Huefte %s  Arm %s" % [q, w0 * sch, w0 * soll, w0 * ha, w0 * hu, str([r.L[r.bi["upperarm_" + q]], r.L[r.bi["lowerarm_" + q]]])])
func t_kauf() -> void:
	stunde(23.0); g.state.erase("schwarzmarkt"); g.state.erase("boeller"); g.state.money = 1000; toasts.clear(); ok("Kracher", Waren.kaufen("b1") and bo.anzahl(1) == 3 and g.state.money == 994, str(g.state.money)); ok("50 g", Waren.kaufen("b3") and bo.anzahl(3) == 1); ok("nur einer je Nacht", not Waren.kaufen("b3") and bo.anzahl(3) == 1, Waren.grund)
	var t: Dictionary = Waren.liste().filter(func(x: Dictionary) -> bool: return x.art == "teil")[0]; var geld: int = g.state.money; ok("Teil liegt in der Werkstatt", Waren.kaufen(t.id) and g.state.owned[t.bike].has(t.teil) and g.state.money == geld - int(t.preis)); ok("danach weg", Waren.ware(t.id).is_empty())
	g.state.money = 1; ok("ohne Geld", not Waren.kaufen("b2") and Waren.grund.begins_with("Dir fehlen"), Waren.grund); g.state.money = 1000; stunde(12.0); ok("tagsueber nicht", not Waren.kaufen("b2")); stunde(23.0)
	ok("Satz beim ersten Kauf genau einmal", toasts.filter(func(x: String) -> bool: return x.contains("In echt ist das gefährlich")).size() + gesagt.filter(func(x: String) -> bool: return x.contains("In echt ist das gefährlich")).size() == 1, str(toasts.size()))
## Die Seite selbst: oeffnen mit F, Zeile waehlen, kaufen, gehen. Danach muss alles wieder so sein wie vorher
func t_seite() -> void:
	var u: CanvasLayer = load("res://scripts/ui/ui.gd").new(); root.add_child(u); u.im_spiel = true; await takt(5); var k0 := Camera3D.new(); root.add_child(k0); k0.make_current(); g.camera = k0
	stunde(23.0); g.state.erase("schwarzmarkt"); g.state.erase("boeller"); g.state.money = 200; await hin(Vector2(-6.9, -120)); await bis(500, func() -> bool: return n.figur != null); await hin(Vector2(-7.05, -1.75)); await takt(60)
	ok("F oeffnet die Seite", kern.druck() and u.oberster() != null and n._offen); await takt(60); var se: Control = u.oberster(); if se == null: return
	ok("eigene Kamera", root.get_viewport().get_camera_3d() != k0); ok("Spiel laeuft weiter (online)", not paused); var kn: Array = se._l.get_children().filter(func(c: Node) -> bool: return c is BaseButton); ok("Zeilen", kn.size() >= 5, str(kn.map(func(c: Node) -> String: return str(c.schluessel))))
	var fehl: Array = []; for w_: Dictionary in Waren.liste(): se._zeig(w_); if not await bis(400, n.auslage.bereit): fehl.append(w_)
	else: var gr: float = n.auslage._ganz; if gr < .02 or gr > 2.5: fehl.append([w_.id, gr])
	ok("jede Ware liegt in der Auslage", fehl.is_empty(), str(fehl)); se._kaufe("b1"); await takt(10); ok("gekauft ueber die Seite", bo.anzahl(1) == 3 and g.state.money == 194, str(g.state.money)); g.state.money = 0; se._kaufe("b2"); await takt(5); ok("ohne Geld nichts", bo.anzahl(2) == 0 and g.state.money == 0)
	u.zurueck(); await takt(90); ok("zu: alte Kamera, frei", u.oberster() == null and not n._offen and root.get_viewport().get_camera_3d() == k0 and f.halt.is_empty(), str(f.halt)); g.state.money = 1000
	for w_: int in [1, 3, 8, 20]:                                          # zu und gleich wieder auf, waehrend die alte Seite noch ausblendet
		n._oeffne(); await takt(30); u.schliesse_alle(); await takt(w_); n._oeffne(); await takt(60); var offen: bool = u.oberster() != null and root.get_viewport().get_camera_3d() == g.camera and g.camera != k0
		u.schliesse_alle(); await takt(90); ok("zu und nach %d Bildern wieder auf" % w_, offen and u.oberster() == null and not n._offen and root.get_viewport().get_camera_3d() == k0 and is_instance_valid(g.camera), "offen %s, Kamera %s" % [offen, g.camera])
	n._oeffne(); await takt(20); n.entladen(); n.geladen = false; await takt(20); ok("Najib weg, waehrend die Seite offen ist: haengt nicht", true); u.schliesse_alle(); await takt(30); ok("danach wieder normal", u.oberster() == null and root.get_viewport().get_camera_3d() == k0)
	u.queue_free(); k0.queue_free(); await takt(5)
func t_regel() -> void:
	var y := func(x: float, z: float) -> Vector3: return Vector3(x, w.sys.ground.ground_y(x, z), z)
	stunde(23.0); ok("Edeka nachts", bo.frei(y.call(-167.0, 414.0), 3), bo.grund); stunde(15.0); ok("Edeka tagsueber nicht", not bo.frei(y.call(-167.0, 414.0), 1), bo.grund); stunde(23.0)
	ok("Strasse nicht", not bo.frei(y.call(15.0, 975.0), 1), bo.grund); var q: Vector2 = Platz.welt(Vector2(-8, -3)); ok("bei Najib nicht", not bo.frei(y.call(q.x, q.y), 1), bo.grund)
func t_knall() -> void:
	stunde(23.0); g.state.erase("boeller"); bo.geben(3, 1); bo.waehle(3); var p := Vector3(-167, w.sys.ground.ground_y(-167, 414), 414); w.sys.ground.ensure_collision(p, 80.0); if g.zu_fuss(): f.moped_her() if f.has_method("moped_her") else null
	f.gang.setze(p, .4); f.global_position = p; f.gier = .4; await takt(20); var ist := [0]; var wo := [Vector3.ZERO]; bo.geknallt.connect(func(o: Vector3, s: int, _w: String) -> void: ist[0] = s; wo[0] = o); var st := [0.0]; kern.knall.connect(func(_o: Vector3, s: float, _w: String) -> void: st[0] = s)
	ok("legt ihn hin", bo.lege(3), bo.grund); var tief := 0.0; var hand := 9.0; var weg := 0.0; var t := 0
	while not bo._hocke.is_empty() and t < 300: await physics_frame; t += 1; tief = maxf(tief, f.gang._hock); if float(bo._hocke.get("t", 0.0)) > .95 and float(bo._hocke.get("t", 0.0)) < 1.25: hand = minf(hand, (f.gang.hand_welt("r") as Transform3D).origin.distance_to((f.gang.greif.r.x as Transform3D).origin))
	ok("hockt sich hin", tief > .9, "%.2f nach %d Bildern" % [tief, t]); ok("Hand am Zuender", hand < .10, "%.1f cm" % (hand * 100)); ok("brennt", bo.liegt() == 1); ok("darf danach laufen", f.halt.is_empty())
	f.fern = {weg = Vector2(0, 1), rennen = true}; t = 0; while ist[0] == 0 and t < 700: await physics_frame; t += 1
	weg = wo[0].distance_to(f.global_position); ok("knallt", ist[0] == 3, "nach %.1f s, Abstand %.1f m" % [t / 60.0, weg]); ok("weggelaufen, bleibt stehen", f.zustand == f.Z.LAUFEN and weg > 12.0); ok("meldet sich bei den Freunden", absf(st[0] - 1.0) < .01); f.fern = {}; await takt(60)
func t_nah() -> void:
	var p: Vector3 = f.global_position; ok("frei", f.zustand == f.Z.LAUFEN); bo.zuende(p + Vector3(1.6, 0, 0), 3, "Test"); var lag := false; var t := 0; while t < 1500: await physics_frame; t += 1; if f.zustand != f.Z.LAUFEN: lag = true
	elif lag: break
	ok("faellt um", lag); ok("steht wieder auf", f.zustand == f.Z.LAUFEN and lag, "nach %.1f s" % (t / 60.0)); await takt(60)
	bo.zuende(f.global_position + Vector3(12.0, 0, 0), 3, "Test"); lag = false; for i in 600: await physics_frame; lag = lag or f.zustand != f.Z.LAUFEN
	ok("mit Abstand faellt man nicht", not lag)
	for i in AudioServer.bus_count: for e in AudioServer.get_bus_effect_count(i): if AudioServer.get_bus_effect(i, e) is AudioEffectLowPassFilter and AudioServer.is_bus_effect_enabled(i, e) and AudioServer.get_bus_effect(i, e).cutoff_hz < 5000.0: ok("Ohren sind wieder frei (%s)" % AudioServer.get_bus_name(i), false)
class Netz extends Node:
	signal player_joined(nr: int)
	signal player_left(nr: int)
	signal wieder
	var online := true; var gastgeber := true; var ich := 1; var players := {}; var arten := {}; var _pid := {}; const MAX := 8; var raus: Array = []
	func an_alle(d: Dictionary, _s := true, ausser := 0) -> void: raus.append([d, ausser])
	func _an(p: int, d: Dictionary, _s := true) -> void: raus.append([d, -p])
class Mit extends Node3D:
	func ort() -> Vector3: return global_position
func t_netz() -> void:
	var x := Netz.new(); x.add_to_group("net"); var m := Mit.new(); root.add_child(m); x.players = {1: {nr = 1, name = "Ich", knoten = null}, 2: {nr = 2, name = "Gast", knoten = m}}; x._pid = {2: 22}; root.add_child(x); await takt(90); ok("angemeldet", x.arten.has("boeller")); if not x.arten.has("boeller"): return
	m.global_position = f.global_position + Vector3(30, 0, 0); var o: Vector3 = m.global_position; var z: int = bo._l.size(); var d := {t = "boeller", x = o.x, y = o.y, z = o.z, s = 1, g = 0.0}
	x.arten.boeller.call(2, d); ok("Gast legt einen, alle sehen ihn", bo._l.size() == z + 1 and x.raus.size() == 1 and x.raus[0][1] == 22, str(x.raus)); d.x = o.x + 60.0; await create_timer(1.0).timeout; x.arten.boeller.call(2, d); ok("weit weg gilt nicht", bo._l.size() <= z + 1 and x.raus.size() == 1)
	for q: Dictionary in [{}, {s = "x"}, {x = null, y = INF, z = NAN, s = 99}]: x.arten.boeller.call(2, q); x.arten.boeller.call(9, q)
	ok("Muell stoert nicht", x.raus.size() == 1); x.gastgeber = false; x.ich = 2; bo.zuende(f.global_position + Vector3(20, 0, 0), 1); ok("Gast schickt an den Gastgeber", x.raus.size() == 2 and x.raus[1][1] == -1); await takt(400); x.queue_free()

# ------------------------------------------------------------------ Die Streife danach (life/police_anruf.gd): --only=streife [--fall=versteckt,steht,rennt,moped]
var pol: Node3D
class Leben extends Node:
	var police: Node; var polizei: Node
func _streife_neu() -> void:
	if is_instance_valid(pol): pol.queue_free(); await physics_frame
	if n.geladen: n.entladen()
	g.settings.polizei = "locker"; g.state.erase("verwahrt"); g.state.erase("recht"); g.state.money = 500; f.sperre = ""; f.kontrolle = ""; f.halt.clear(); f.fern = {}; bike.set_input_enabled(true); if g.zu_fuss(): f.aufs_moped(); await takt(20)
	pol = load("res://scripts/life/police.gd").new(); w.add_child(pol); pol.setup(w); if not w.sys.has("life"): var L := Leben.new(); root.add_child(L); w.sys["life"] = L
	w.sys.life.police = pol; w.sys.life.polizei = pol; var p := Vector3(-150, w.sys.ground.ground_y(-150, 400), 400); w.sys.ground.ensure_collision(p, 90.0); bike.teleport(p + Vector3.UP * .05, .3); await takt(40); stunde(23.0); gesagt.clear(); toasts.clear()
func t_streife() -> void:
	for fall: String in str(a.get("fall", "versteckt,steht,rennt,moped")).split(","):
		print("  -- ", fall); await _streife_neu(); if fall != "moped": f.absteigen(); await bis(200, func() -> bool: return f.zustand == f.Z.LAUFEN)
		var o: Vector3 = f.global_position + Vector3(-9, 0, 9); bo.zuende(o, 3, ""); bo._l[-1].eigen = true; var t := 0; await bis(900, func() -> bool: return pol.anruf.laeuft()); ok("Anwohner hat angerufen", pol.anruf.laeuft() and pol.anruf.gesucht())
		if fall == "versteckt": f.fern = {weg = Vector2(-1, -.4), rennen = true}
		var z := ""; var weg := []; var nah := 999.0; var ph := {}; var mitte := Vector2(o.x, o.z)
		while t < 60 * 150 and (pol.anruf.laeuft() or pol.phase != 0):
			await physics_frame; t += 1; ph[pol.phase] = true
			for c in pol.wagen: if not c.fern: nah = minf(nah, c.mitte().distance_to(mitte))
			var zz := "%s/%d" % [pol.anruf.a.get("z", "-"), pol.phase]; if zz != z: z = zz; weg.append("%.0fs %s" % [t / 60.0, z])
			if a.has("wagen") and pol.phase in [1, 2] and t % 120 == 0 and pol._erster: print("       %.0fs Wagen %.0f m, v %.1f, sieht %s, sonder %s, tempo_max %.0f, rest %.0f, halt_t %.1f, folge %s" % [t / 60.0, pol._erster.mitte().distance_to(Vector2(f.global_position.x, f.global_position.z)), pol._erster.v, pol._erster.get_meta("sieht"), pol._erster.sonder, pol._erster.tempo_max, pol._erster.rest(), pol._halt_t, not pol._erster.folge.is_empty()])
			if fall == "versteckt" and t == 60 * 14: f.fern = {}
			if fall == "rennt" and pol.phase == 1: f.fern = {weg = Vector2(-1, -.4).normalized(), rennen = true}
			if fall == "rennt" and pol.phase == 2 and t % 60 == 0 and pol.wagen.size() > 0: var v: Vector2 = Vector2(f.global_position.x, f.global_position.z) - pol.wagen[0].mitte(); f.fern = {weg = v.normalized().rotated(.35 * sin(t * .01)), rennen = true}
		f.fern = {}; await takt(5); print("     ", ", ".join(weg)); print("     naechster Wagen %.0f m, Geld %d, gesagt %s, Meldungen %s" % [nah, g.state.money, gesagt, toasts])
		ok("Streife kommt zum Platz", nah < 80.0, "%.0f m" % nah)
		if fall == "versteckt": ok("versteckt: nichts passiert", ph.keys() == [0] and g.state.money == 500)
		if fall in ["steht", "moped"]: ok("erwischt: Kontrolle und uebliche Strafe", ph.has(4) and int(g.state.money) < 500, str(ph.keys()))
		if fall == "rennt": ok("weglaufen: Verfolgung", ph.has(2), str(ph.keys()))
		ok("danach ist alles frei", pol.phase == 0 and f.halt.is_empty() and f.sperre == "" and not pol.anruf.gesucht() and bike.input_enabled, "Phase %d halt %s" % [pol.phase, f.halt])

# ------------------------------------------------------------------ Mit dem echten Leben im Ort (life.gd ohne Bilder): --only=leben
func t_leben() -> void:
	if is_instance_valid(pol): pol.queue_free(); pol = null
	w.sys.erase("life"); g.settings.polizei = "locker"; var l: Node3D = load("res://scripts/life/life.gd").new(); l.bilder = false; l.nur = ["parkend", "passanten", "tiere", "police"]; w.add_child(l); await l.build(w); w.sys["life"] = l; stunde(23.0); await takt(30)
	ok("Leben steht", is_instance_valid(l.parkend) and is_instance_valid(l.police), "%d Parkplaetze" % l.parkend.ort.size()); var gut := 0; var alle := 0; var gruende := {}
	var o_ := {}                                                          # Stellen im 5-m-Raster, wo der 50-g-Boeller geht
	for z in range(375, 450, 5):
		var zl := ""
		for x in range(-215, -120, 5):
			var o := Vector3(x, w.sys.ground.ground_y(x, z), z)
			if bo.platz(o) != "edeka": zl += " "; continue
			alle += 1
			if bo.frei(o, 3): zl += "O"; o_[Vector2i(x, z)] = true
			else: gruende[bo.grund] = int(gruende.get(bo.grund, 0)) + 1; zl += "h" if "Haus" in bo.grund else ("a" if "Auto" in bo.grund else "?")
		print("     |", zl, "|")
	while not o_.is_empty():                                              # groesste zusammenhaengende Flaeche
		var st: Array = [o_.keys()[0]]; o_.erase(st[0]); var n := 0
		while not st.is_empty():
			var c: Vector2i = st.pop_back(); n += 1
			for d: Vector2i in [Vector2i(5, 0), Vector2i(-5, 0), Vector2i(0, 5), Vector2i(0, -5)]: if o_.has(c + d): o_.erase(c + d); st.append(c + d)
		gut = maxi(gut, n)
	ok("auf dem Edeka-Parkplatz ist nachts am Stueck genug Platz", gut >= 10, "%d Felder zu 5 x 5 m von %d, sonst %s" % [gut, alle, gruende]); var a3 := 0
	var wo := [Vector3(-167, 0, 414), Vector3(15, 0, 985), Vector3(-60, 0, 800)]
	for o: Vector3 in wo:
		o.y = w.sys.ground.ground_y(o.x, o.z); f.global_position = o + Vector3(30, 0, 0) if g.zu_fuss() else f.global_position; l.parkend.alarm.clear(); gesagt.clear(); bo.zuende(o, 3, "Test"); bo._l[-1].zeit = .1; bo._l[-1].eigen = o == wo[0]; await takt(60 * 5); a3 = maxi(a3, l.parkend.alarm.size()); print("     %s: %d Alarmanlagen, gesagt %s, Streife %s" % [o, l.parkend.alarm.size(), gesagt, l.police.anruf.a.get("z", "-")])
	ok("im Ort gehen Alarmanlagen los", a3 >= 1 and a3 <= 6, str(a3)); await takt(60 * 14); ok("und wieder aus", l.parkend.alarm.is_empty(), str(l.parkend.alarm))
