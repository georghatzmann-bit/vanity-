extends SceneTree
## FABIAN UND SEIN HUND ohne Bild: echte Haeuser, Boden, Moped und Spieler zu Fuss.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_fabian.gd -- [--teil=runde|ecken|suche|knall|netz|alles] [--min=4] [--sys=ground,buildings,props]
## runde: laeuft er, haelt er an, bleibt nichts haengen · ecken: jede Ecke von vielen Startorten, der Hund kommt an und verlaesst nie die freie Flaeche · suche: mit Hilfe, zu schnell, zu laut, ohne Hilfe · knall: ab wann er sich duckt, versteckt, losreisst
## netz: Zustand als JSON zu einem zweiten Fabian, der nicht fuehrt; spaet dazu, Gastgeber weg
var g: Node; var bike: Node3D; var f: Node3D; var w: Node3D; var kern: Node3D; var fab: Node3D; var fails := 0; var checks := 0; var arg := {}; var gesagt: Array[String] = []; var toast: Array[String] = []
func _initialize() -> void: _run.call_deferred()
func ok(name_: String, gut: bool, info := "") -> void:
	checks += 1; if not gut: fails += 1
	print("   %s %s  %s" % ["OK    " if gut else "FEHLER", name_, info])
func takte(n: int) -> void: for i in n: await process_frame
func bis(sek: float, c: Callable) -> bool:
	for i in int(sek * 60):
		await process_frame; if c.call(): return true
	return false
func _run() -> void:
	for a in OS.get_cmdline_user_args(): var q := a.trim_prefix("--").split("="); arg[q[0]] = q[1] if q.size() > 1 else "ja"
	var t0 := Time.get_ticks_msec(); g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = true; load("res://scripts/core/input_setup.gd").setup()
	root.get_node("Events").say.connect(func(a: String, b: String, _c: float) -> void: gesagt.append(a + ": " + b)); root.get_node("Events").toast.connect(func(a: String, b: String, _c: String) -> void: toast.append(a + ": " + b))
	var eco: Node = load("res://scripts/career/economy.gd").new(); root.add_child(eco); w = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(arg.get("sys", "ground,buildings,props")).split(",")))
	g.world = w; g.in_menu = false; g.state.hour = 13.0
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(Vector3(-86, w.sys.ground.ground_y(-86, 824) + .05, 824), 0.0)
	f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); await takte(40); f.absteigen(); await bis(3, func() -> bool: return g.zu_fuss())
	var le := GDScript.new(); le.source_code = "extends Node\nclass N:\n\tvar boden: Object\nvar netz := N.new()\nfunc _init() -> void: add_to_group(\"leben\")\n"; le.reload(); var ln: Node = le.new(); ln.netz.boden = w.sys.ground; root.add_child(ln)          # der Hund fragt das Leben im Ort nach dem Boden
	kern = load("res://scripts/life/freunde.gd").new(); root.add_child(kern); fab = kern.leute.fabian; ok("Wege geladen", await bis(3, func() -> bool: return fab._wege_da())); fab.zufall.seed = 5; ok("kommt raus", await bis(2, func() -> bool: return fab.lage == "runde")); await takte(12); ok("Figur, Hund und Leine da", fab.figur != null and fab.hund != null and fab.leine != null)
	print("Welt steht nach %.1f s, zu Fuss %s" % [(Time.get_ticks_msec() - t0) * .001, g.zu_fuss()]); var teil := str(arg.get("teil", "alles")).split(",")
	if "runde" in teil or "alles" in teil: await _runde()
	if "weg" in teil or "alles" in teil: await _weg()
	if "ecken" in teil or "alles" in teil: await _ecken()
	if "zeit" in teil or "alles" in teil: await _zeit()
	if "knall" in teil or "alles" in teil: await _knall()
	if "suche" in teil or "alles" in teil: await _suche()
	if "netz" in teil or "alles" in teil: await _netz()
	print("\n%d Pruefungen, %d Fehler, %.0f s" % [checks, fails, (Time.get_ticks_msec() - t0) * .001]); quit(mini(fails, 100))
func y(p: Vector2) -> float: return w.sys.ground.ground_y(p.x, p.y)
func stell(p: Vector2, gier := NAN) -> void: f.global_position = Vector3(p.x, y(p) + .03, p.y); f.velocity = Vector3.ZERO; f.fern = {}; if not is_nan(gier): f.gier = gier
func hp() -> Vector2: return Vector2(fab.hund.global_position.x, fab.hund.global_position.z)
func fp() -> Vector2: return Vector2(fab.figur.global_position.x, fab.figur.global_position.z)
func ich() -> Vector2: return Vector2(f.global_position.x, f.global_position.z)
func _runde() -> void:
	print("\n== Runde"); var ab := 0.0; var hab := 0.0; var lauf := 0.0; var steh := 0.0; var steh_max := 0.0; var alt := fp(); var ha := hp(); var hv := 0.0; var lagen := {}; var raus := 0; var strecke := 0.0; var yf := 0.0; var zug := 0.0; var lang := 0.0
	for i in int(float(arg.get("min", "4")) * 3600):
		if i % 30 == 0: stell(fab.wege.punkt(fab.s + 40.0))          # der Spieler ist da, aber nie im Weg
		await process_frame; lagen[fab.lage] = int(lagen.get(fab.lage, 0)) + 1; var p := fp(); var q := hp(); ab = maxf(ab, p.distance_to(fab.wege.punkt(fab.s))); hab = maxf(hab, q.distance_to(p)); var d := p.distance_to(alt); strecke += d; hv = maxf(hv, q.distance_to(ha) * 60.0); alt = p; ha = q
		if fab.lage == "runde": steh = steh + 1.0 / 60.0 if d < .002 else 0.0; steh_max = maxf(steh_max, steh)
		if fab.wege.bei(q, .55) == Vector2.INF: raus += 1
		yf = maxf(yf, absf(fab.figur.global_position.y - y(p))); zug = maxf(zug, fab.leine.zug); lang = maxf(lang, fab.leine._p[0].distance_to(fab.hund.halsband()))
	ok("geht seine Runde", strecke > 40.0 * float(arg.get("min", "4")), "%.0f m gelaufen, Lagen %s" % [strecke, lagen]); ok("bleibt auf dem Weg", ab < 2.2, "hoechstens %.2f m vom Weg" % ab); ok("bleibt nie haengen", steh_max < 3.0, "laengstes Stehen beim Gehen %.1f s" % steh_max)
	ok("Hund bleibt an der Leine", hab < 2.1 and lang < 2.2, "hoechstens %.2f m weg, Leine %.2f von 2.05 m, Zug %.2f" % [hab, lang, zug]); ok("Hund springt nicht", hv < 8.0, "%.1f m/s" % hv); ok("Hund auf freier Flaeche", raus < 30, "%d Bilder mehr als einen halben Meter daneben" % raus); ok("Fuesse am Boden", yf < .35, "%.2f m" % yf)
func _weg() -> void:
	print("\n== Spieler steht im Weg"); fab.s = 40.0; await _frisch(); var p: Vector2 = fab.wege.punkt(fab.s + 9.0); var s0: float = fab.s; var nah := INF; fab._wort.satt = 1; stell(p)
	for i in 60 * 24: await process_frame; stell(p); fab._steh_t = 0.0; nah = minf(nah, minf(fp().distance_to(p), 9.0))
	ok("geht um ihn herum", fab.s - s0 > 16.0 and nah > .45, "%.1f m weiter, naechster Abstand %.2f m" % [fab.s - s0, nah]); await _frisch(); stell(fp() + Vector2(1.4, 1.2)); var l := gesagt.size(); ok("bleibt zum Reden stehen", await bis(14, func() -> bool: return fab.lage == "plausch")); await takte(120); ok("redet", gesagt.size() > l, str(gesagt.slice(-1))); ok("geht dann weiter", await bis(25, func() -> bool: return fab.lage == "runde"), fab.lage)
	kern.wunsch("fabian", "reden"); await takte(5); ok("F: reden", fab.lage in ["plausch", "runde"]); await _frisch(); stell(hp() + Vector2(1.0, .8)); await takte(10); kern.druck(); await takte(4); var a: String = fab.lage; Input.action_press(&"links"); await takte(140); Input.action_release(&"links"); await takte(20); ok("Laufen bricht das Streicheln ab", a in ["kraul", "plausch"] and f.halt.is_empty() and fab.lage != "kraul", "%s -> %s" % [a, fab.lage])
	print("== Nacht"); g.state.hour = 23.0; stell(p + Vector2(0, 0)); f.global_position = Vector3(300, 40, 1300); await takte(5); ok("geht nachts heim, wenn keiner hinschaut", await bis(4, func() -> bool: return fab.lage == "pause")); await takte(40); ok("alles abgeraeumt", fab.hund == null and fab.figur == null); g.state.hour = 13.0
func _ecken() -> void:          # --von=0 --bis=12: Startorte in Teilen
	print("\n== Startorte und Ecken"); var gut := 0; var alle := 0; var max_t := 0.0; var raus := 0; var schlecht: Array[String] = []; var kurz := INF; var hinter := 0.0; var wand := 0; var wo := {}; var q := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .10; q.shape = ku; q.collision_mask = 2
	for st in range(int(arg.get("von", "0")), int(arg.get("bis", "12"))):
		fab.s = fposmod(st * fab.wege.lang / 12.0, fab.wege.lang); for k in 3:
			var e: Vector2 = fab.wege.ecken[(st * 3 + k * 5) % fab.wege.ecken.size()]; fab._setz("runde"); fab.s = fposmod(st * fab.wege.lang / 12.0, fab.wege.lang); stell(fab.wege.punkt(fab.s + 30.0)); await takte(70); var la: float = fab.Wege.laenge(fab.wege.pfad(hp(), e)); if la < 8.0: continue
			alle += 1; fab.hp = hp(); kurz = minf(kurz, la); fab._setz("weg", "rennt", 0, e); var t := 0.0; var r := 0
			while t < 40.0:
				await process_frame; t += 1.0 / 60.0; hinter = maxf(hinter, hp().distance_to(fab.hp)); if fab.wege.bei(hp(), .55) == Vector2.INF: r += 1
				q.transform = Transform3D(Basis(), fab.hund.global_position + Vector3.UP * .42); if w.get_world_3d().direct_space_state.intersect_shape(q, 1).size(): wand += 1; wo[str(hp().round())] = str(e)
				if fab.h != "rennt" and hp().distance_to(e) < 1.0: break
			hinter = maxf(hinter, hp().distance_to(fab.hp)); max_t = maxf(max_t, t - la / 6.4); raus += r; if t < 39.9: gut += 1
			else: schlecht.append("Start %d -> %s: Hund bei %s" % [st, e, hp()])
			fab._heim(); t = 0.0
			while t < 90.0 and fab.lage == "weg": await process_frame; t += 1.0 / 60.0; q.transform = Transform3D(Basis(), fab.hund.global_position + Vector3.UP * .42); if w.get_world_3d().direct_space_state.intersect_shape(q, 1).size(): wand += 1
			if t >= 90.0: schlecht.append("heim von %s: %s" % [e, hp()])
			fab._ruhe = 0.0
	ok("Hund kommt immer an und wieder heim", gut == alle and schlecht.is_empty(), "%d von %d, hoechstens %.1f s laenger und %.1f m hinter dem gerechneten Ort %s" % [gut, alle, max_t, hinter, schlecht]); ok("laeuft durch keine Wand", wand == 0, "%d Bilder %s" % [wand, wo]); ok("bleibt auf freier Flaeche", raus < alle * 20, "%d Bilder mehr als einen halben Meter daneben" % raus)
func _frisch() -> void: fab._setz("runde"); fab._schreck = 0.0; fab._ruhe = 0.0; fab._wort.clear(); fab._bis_halt = 500.0; fab._eigen_tag = kern.tag(); await takte(50)
func _knall() -> void:
	print("\n== Knall")
	for q: Array in [["kleiner Boeller 60 m", 60.0, .3, 1, ["runde", "schreck"]], ["kleiner Boeller 8 m", 8.0, .3, 1, ["schreck", "versteck"]], ["dicker Boeller 60 m", 60.0, 1.0, 1, ["versteck"]], ["dicker Boeller 15 m", 15.0, 1.0, 1, ["weg"]], ["Ninja 10 m, ein Schuss", 10.0, .15, 1, ["schreck"]], ["Ninja 10 m, sieben Schuesse", 10.0, .15, 7, ["weg"]], ["dicker Boeller 250 m", 250.0, 1.0, 1, ["runde"]], ["ein Kracher 1 m", 1.0, .3, 1, ["schreck", "versteck"]], ["vier Kracher 5 m", 5.0, .3, 4, ["weg"]], ["ein Dicker 2 m", 2.0, .55, 1, ["weg"]], ["ein Dicker 20 m", 20.0, .55, 1, ["weg"]], ["ein Dicker 50 m", 50.0, .55, 1, ["schreck", "versteck"]], ["ein 50er 35 m", 35.0, 1.0, 1, ["weg"]]]:
		fab.s = 100.0; await _frisch(); stell(fab.wege.punkt(fab.s + 12.0)); await takte(20); var v: String = fab.lage
		for i in int(q[3]): kern.melde_knall(fab.hund.global_position + Vector3(q[1], 0, 0), q[2], "mert"); await takte(9)
		await takte(3); ok(q[0], fab.lage in q[4] and v == "runde", "%s -> %s, Schreck %.2f" % [v, fab.lage, fab._schreck])
	var lo := 0; for i in 40: fab._setz("runde"); fab._schreck = 0.0; fab._ruhe = 0.0; fab._erschrick(fab.hp + Vector2(30, 0), .55); if fab.lage == "weg": lo += 1
	ok("ein Dicker 30 m: manchmal", lo > 8 and lo < 32, "%d von 40" % lo)
	print("== Knall neben dem versteckten Hund"); fab.s = 200.0; await _frisch(); fab._los(hp() + Vector2(20, 0)); var gut := 0
	for i in 5: await bis(40, func() -> bool: return fab.h == "sitzt"); var e: Vector2 = fab.ziel; kern.melde_knall(fab.hund.global_position + Vector3(2, 0, 0), .55, "mert"); await takte(3); if fab.h == "rennt" and fab.ziel.distance_to(e) > 5.0: gut += 1
	ok("Boeller direkt daneben: er laeuft jedes Mal ein Stueck", gut == 5, "%d von 5, Flucht %d" % [gut, fab.flucht])
	print("== Geschenk"); var e2: Node = get_first_node_in_group("economy"); g.state.money = 0
	for m: String in ["s51", "beta", "eride", "ninja", "r125", "jet"]:
		g.state.current = m; if not g.state.bikes.has(m): g.state.bikes[m] = g.state.bikes.s51.duplicate(true); g.state.bikes[m].parts = {}
		var d := {}; for i in 60: var p: Dictionary = fab._teil(); if not p.is_empty(): d[p.id] = p
		ok("Teil fuer " + m, d.size() > 5 and d.values().all(func(p: Dictionary) -> bool: return (p.fits.is_empty() or m in p.fits) and int(p.price) <= 60 and not e2.besitzt(p.id)), "%d verschiedene, z. B. %s" % [d.size(), d.values()[0].name if d.size() else "-"])
	g.state.current = "s51"; kern.fach("fabian").gerettet = 3; toast.clear(); fab._belohnung(); var t0: String = toast[-1] if toast.size() else ""; ok("beim vierten Mal ein Teil", t0.begins_with("Von Fabian: ") and not g.state.owned.get("s51", {}).is_empty(), "%s %s" % [t0, g.state.owned]); kern.fach("fabian").gerettet = 0
	fab.s = 100.0; await _frisch(); kern.melde_knall(fab.hund.global_position + Vector3(50, 0, 0), 1.0, "mert"); await takte(5); ok("geht danach weiter", await bis(25, func() -> bool: return fab.lage == "runde"), fab.lage)
func _geh_zu(p: Vector2, bis_d: float, rennen := false, sek := 90.0) -> bool:
	var weg: PackedVector2Array = fab.wege.pfad(ich(), p); var i := 1
	for n in int(sek * 60):
		if ich().distance_to(p) < bis_d: f.fern = {}; await takte(6); return true
		if i < weg.size() and ich().distance_to(weg[i]) < .35 and i < weg.size() - 1: i += 1
		if weg.is_empty(): return false
		f.fern = {weg = (weg[mini(i, weg.size() - 1)] - ich()).normalized(), rennen = rennen}; await process_frame
	f.fern = {}; return false
func _suche() -> void:
	print("\n== Suche mit Hilfe"); fab.s = 60.0; await _frisch(); stell(fab.wege.punkt(fab.s + 6.0)); await takte(90); g.state.money = 100
	ok("grüßt", gesagt.any(func(x: String) -> bool: return x.begins_with("Fabian")), str(gesagt.slice(-2))); kern.melde_knall(fab.hund.global_position + Vector3(12, 0, 0), 1.0, "mert"); await takte(3); ok("reisst sich los", fab.lage == "weg" and fab.h == "rennt", "Ziel %s" % fab.ziel); var frei0: bool = f.halt.is_empty()
	await bis(9, func() -> bool: return gesagt.size() > 2); ok("Weg zu Fabian", await _geh_zu(fp(), 1.6)); await takte(20); ok("F bei Fabian", kern.hinweis().get("text", "") == "Beim Suchen helfen", str(kern.hinweis())); kern.druck(); await takte(5); ok("Kreis auf der Karte", fab.karte().size() == 1 and fab.karte()[0].pos.distance_to(fab.ziel) < fab.karte()[0].umkreis, str(fab.karte()).left(160)); await bis(40, func() -> bool: return fab.h == "sitzt")
	var e1: Vector2 = fab.ziel; await _geh_zu(fab.ziel, 14.0); await _geh_zu(fab.ziel, 3.0, true); await takte(30); ok("zu schnell: er laeuft weiter", fab.flucht == 1 and fab.ziel != e1, "h=%s Flucht %d" % [fab.h, fab.flucht]); await bis(30, func() -> bool: return fab.h == "sitzt")
	await takte(150); ok("Hund sitzt in der Ecke", hp().distance_to(fab.hp) < .9, "%.2f m" % hp().distance_to(fab.hp)); ok("langsam hin", await _geh_zu(hp(), 1.8, false, 120.0), "h=%s, noch %.1f m" % [fab.h, ich().distance_to(hp())]); await takte(20); ok("F: in die Hocke", kern.hinweis().get("text", "") == "In die Hocke gehen", str(kern.hinweis())); kern.druck(); await bis(5, func() -> bool: return f.gang.hocke > .98 and f.gang.greif.has("r") and f.gang.greif.r.k > .98); await takte(20); ok("hockt", f.gang.hocke > .9 and f.gang.greif.has("r") and frei0, "hocke %.2f" % f.gang.hocke)
	# An einer Schraege kommt die Hand etwas spaeter unten an. Danach muss sie beim Streicheln die ganze Zeit am Kopf bleiben, nicht nur in einem Augenblick
	var weit := func() -> float: return f.gang.hand_welt("r").origin.distance_to(fab.hund.hand_ort())
	var da: bool = await bis(1.5, func() -> bool: return weit.call() < .06); var am := 0.0; for i in 90: await process_frame; am = maxf(am, weit.call())
	ok("Hand am Kopf", da and am < .09 and fab.h == "ruhig", "hoechstens %.3f m daneben in 1,5 s" % am); ok("beruhigt sich", await bis(9, func() -> bool: return fab.h == "folgt")); await takte(50); ok("Spieler frei, Leine in der Hand", f.halt.is_empty() and f.gang.greif.has("l") and fab.leine._p[0].distance_to(f.gang.hand_welt("l").origin) < .03, "hocke %.2f" % f.gang.hocke)
	var t0: float = fab._uhr; var an := [0.0]
	var mess := func() -> void: an[0] = maxf(an[0], hp().distance_to(ich()))
	process_frame.connect(mess); var heim: bool = await _geh_zu(fp(), 2.4, false, 150.0); process_frame.disconnect(mess); await bis(3, func() -> bool: return fab.lage == "wieder"); ok("bringt ihn zurueck", heim and fab.lage == "wieder", "%s/%s nach %.0f s, Hund hoechstens %.1f m weg" % [fab.lage, fab.h, fab._uhr - t0, an[0]])
	ok("Belohnung", int(g.state.money) > 105 and int(g.state.money) < 150, "%d €, %s" % [int(g.state.money) - 100, str(toast.slice(-1))]); ok("Freundschaft gespeichert", int(kern.fach("fabian").get("gerettet", 0)) == 1, str(kern.fach("fabian"))); ok("Runde geht weiter", await bis(12, func() -> bool: return fab.lage in ["runde", "halt", "plausch"]), fab.lage); ok("Haende wieder frei", f.gang.greif.is_empty() and f.gang.hocke == 0.0)
	print("== Suche: Moped zu laut"); fab.s = 200.0; await _frisch(); stell(fab.wege.punkt(fab.s + 12.0)); await takte(5); fab._los(hp() + Vector2(20, 0)); await bis(40, func() -> bool: return fab.h == "sitzt"); kern.melde_knall(fab.hund.global_position + Vector3(8, 0, 0), .3, "mert"); await takte(3); ok("Knall neben der Ecke: laeuft weiter", fab.h == "rennt")
	for i in 5: await bis(30, func() -> bool: return fab.h == "sitzt"); kern.melde_knall(fab.hund.global_position + Vector3(8, 0, 0), .3, "mert"); await takte(3)
	ok("nach drei Mal bleibt er", fab.h == "sitzt" and fab.flucht == 3, "%s %d" % [fab.h, fab.flucht])
	print("== Ohne Hilfe"); stell(fab.wege.punkt(fab.s + 100.0)); var tt: float = fab._uhr; ok("kommt allein zurueck", await bis(320, func() -> bool: return fab.lage == "wieder"), "nach %.0f s" % (fab._uhr - tt)); await bis(10, func() -> bool: return fab.lage == "runde"); await takte(20); ok("wieder an der Leine", fab.lage == "runde" and fab.leine._p[0].distance_to(fab.figur.g.hand_welt("r").origin) < .05)
	print("== Unterwegs aufs Moped"); fab.s = 60.0; await _frisch(); fab._los(hp() + Vector2(20, 0)); await bis(40, func() -> bool: return fab.h == "sitzt"); stell(hp() + Vector2(.9, .2) if fab.wege.frei(hp() + Vector2(.9, .2)) else hp() + Vector2(-.9, .2)); await takte(5); kern.wunsch("fabian", "hocke"); ok("geht mit", await bis(12, func() -> bool: return fab.h == "folgt"), fab.h); await takte(60); stell(fab.wege.punkt(fab.s + 180.0)); ok("wartet, wenn man weg ist", await bis(6, func() -> bool: return fab.h == "wartet"), fab.h); ok("und laeuft dann heim", await bis(120, func() -> bool: return fab.lage == "wieder"), "%s/%s" % [fab.lage, fab.h])
func _netz() -> void:
	print("\n== Netz"); fab.s = 60.0; await _frisch(); var k2: Node3D = load("res://scripts/life/freunde.gd").new(); var st := GDScript.new(); st.source_code = "extends \"res://scripts/life/freunde_netz.gd\"\nfunc fuehrt() -> bool: return false\nfunc takt(_d: float) -> void: pass\nfunc wunsch(_w: String, _a: String, _x: Variant) -> void: pass\n"; st.reload(); k2.netz = st.new(k2); root.add_child(k2); var f2: Node3D = k2.leute.fabian; await bis(3, func() -> bool: return f2._wege_da())
	var hin := func() -> void: f2.nimm(JSON.parse_string(JSON.stringify(fab.zustand())))
	fab._los(hp() + Vector2(20, 0)); await takte(60); hin.call(); for i in 3: await takte(24); hin.call()
	await takte(12); ok("spaet dazu: Hund rennt auch dort", f2.lage == "weg" and f2.hp.distance_to(fab.hp) < 1.5, "%.2f m Unterschied" % f2.hp.distance_to(fab.hp))
	for i in 20: await takte(60); hin.call()
	ok("sitzt am selben Ort", f2.h == fab.h and f2.hp.distance_to(fab.hp) < .5, "%s/%s %.2f m" % [f2.h, fab.h, f2.hp.distance_to(fab.hp)]); fab._heim(); hin.call(); await bis(60, func() -> bool: return fab.lage == "wieder"); hin.call(); await takte(500); hin.call(); await takte(120); ok("Runde gleich", absf(f2.s - fab.s) < 1.2 and f2.lage == fab.lage, "%.2f m, %s/%s" % [absf(f2.s - fab.s), f2.lage, fab.lage]); ok("keine doppelte Belohnung", int(kern.fach("fabian").get("gerettet", 0)) <= 1)
	f2.nimm({l = "quatsch"}); f2.nimm({l = "weg", h = "rennt", n = "x", x = 1e30, zx = null}); f2.nimm({}); ok("Muell aus dem Netz schadet nicht", true); var k: Node3D = f2.hund; k2.netz = load("res://scripts/life/freunde_netz.gd").new(k2); hin.call(); f2.n += 5; await takte(200); ok("Gastgeber weg: der andere fuehrt weiter", f2.lage != "" and k2.fuehrt() and is_instance_valid(k), f2.lage); k2.queue_free(); await takte(3)
func _zeit() -> void:
	print("\n== Rechenzeit"); await _frisch(); var m := 0.0; var su := 0.0
	for i in 20: fab.hp = fab.wege.punkt(i * 21.0); var t0 := Time.get_ticks_usec(); fab._ecke(fab.hp + Vector2(20, 0), 38.0, 130.0); var ms := (Time.get_ticks_usec() - t0) * .001; m = maxf(m, ms); su += ms
	ok("Ecke suchen", m < 25.0, "im Mittel %.1f ms, hoechstens %.1f ms" % [su / 20.0, m]); await _frisch(); fab.takt(.016); var t1 := Time.get_ticks_usec(); for i in 200: fab._weiche(.016, fab.figur.global_position); fab._hund_bild(.016); fab.leine.takt(.016, fab.figur.g.hand_welt("r").origin, fab.hund.halsband())
	var a := (Time.get_ticks_usec() - t1) * .001 / 200.0; t1 = Time.get_ticks_usec(); for i in 200: fab.takt(.016)
	ok("je Bild", (Time.get_ticks_usec() - t1) * .001 / 200.0 < 2.0, "alles %.2f ms, davon Leine und Wege %.2f ms" % [(Time.get_ticks_usec() - t1) * .001 / 200.0, a])
	fab.geladen = false; fab.entladen(); await takte(3); fab.geladen = true; var h := 0.0; fab.laden(); for i in 6: t1 = Time.get_ticks_usec(); fab._zeige(.016); h = maxf(h, (Time.get_ticks_usec() - t1) * .001); await process_frame
	ok("Laden ohne Ruckler", h < 40.0, "laengster Schritt %.1f ms" % h)
