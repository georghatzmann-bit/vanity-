extends SceneTree
## Pruefstand fuer Missionen, Geschichte, Leonie, Zuendkerzen, Chaos (ohne Grafik). Aufruf:
##   cd game && godot --headless --path . --script res://dev/test_missionen.gd -- [--only=katalog,kurse,...] [--laut]
## Jede Pruefung druckt OK/FEHLER; Rueckgabewert = Zahl der Fehler. Der echte Spielstand wird gesichert und danach zurueckgelegt.
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const DT := 1.0 / 30.0
class Puppe extends Node3D:                                       ## Ersatz-Moped
	var st: RefCounted = Zustand.new(); var visual: Node3D = null; var cfg := {}; var remote := false; var passenger: Node3D = null; var crash: Object = null; var _dw := Vector3.ZERO; var schub := Vector3.ZERO; var auto_input := true
	func setup(c: Dictionary) -> void: cfg = c
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y; st.speed = 0.0
	func set_passenger(b: bool) -> void: get_node("/root/Events").passenger_changed.emit(b)
	func set_input_enabled(_b: bool) -> void: pass
	func add_impulse(v: Vector3) -> void: schub += v
var g: Node; var ev: Node; var geo: Node; var m: Node; var p: Puppe; var K: GDScript; var Ku: GDScript
var args := {}; var fails := 0; var checks := 0; var toasts := []; var gesagt := []; var ende := []; var _save := PackedByteArray(); var _hatte := false
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); _hatte = FileAccess.file_exists(g.SAVE); if _hatte: _save = FileAccess.get_file_as_bytes(g.SAVE)
	ev.toast.connect(func(a: String, b: String, k: String) -> void: toasts.append([a, b, k])); ev.say.connect(func(a: String, b: String, _s: float) -> void: gesagt.append([a, b])); ev.mission_ended.connect(func(d: Dictionary, o: bool) -> void: ende.append([d, o]))
	(load("res://scripts/core/input_setup.gd") as GDScript).setup(); K = load("res://scripts/missions/katalog.gd"); Ku = load("res://scripts/missions/kurse.gd"); g.in_menu = false
	m = load("res://scripts/missions/missions.gd").new(); root.add_child(m); m.set_physics_process(false); var t0 := Time.get_ticks_msec(); var w := Node3D.new(); root.add_child(w); await m.build(w); print("build %d ms" % (Time.get_ticks_msec() - t0))
	if args.has("ui"):                                                                                # mit echter Oberflaeche: HUD, Minikarte und Meldungen reagieren mit
		for f: String in ["res://scripts/career/economy.gd", "res://scripts/ui/ui.gd"]: var x: Node = load(f).new(); root.add_child(x)
		await process_frame; var u := get_first_node_in_group("ui"); g.in_menu = false; if u: u.start_game()
	for n in (Array(str(args.only).split(",")) if args.has("only") else ["katalog", "kurse", "sprueche", "leonie", "aufgaben", "rennen", "scheitern", "geschichte", "neues_spiel", "hud", "ui", "kerzen", "chaos", "laden"]): var t := Time.get_ticks_msec(); print("\n== ", n); neu(); await call("t_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t))
	if _hatte: var f := FileAccess.open(g.SAVE, FileAccess.WRITE); f.store_buffer(_save); f.close()
	elif FileAccess.file_exists(g.SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(g.SAVE))
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(name: String, cond: bool, info := "") -> void:
	checks += 1; if not cond: fails += 1
	if not cond or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])
func neu(kap := 8) -> void:
	if is_instance_valid(p): p.free()
	g.state = g.new_state(); p = Puppe.new(); root.add_child(p); g.player = p; setze(Vector2(200, 1000), Vector2(0, -1), 0.0); m.fach("geschichte").kap = kap; takt(); toasts.clear(); gesagt.clear(); ende.clear()
func takt(n := 1) -> void: for i in n: m._physics_process(DT)
func setze(q: Vector2, d: Vector2, v: float) -> void:
	p.global_position = Vector3(q.x, geo.height(q.x, q.y), q.y); p.rotation.y = atan2(-d.x, -d.y); p.st.speed = v; p.st.velocity = Vector3(d.x * v, 0, d.y * v); p.st.contact_r = true; p.st.contact_f = true
func ort() -> Vector2: return Vector2(p.global_position.x, p.global_position.z)
func frei_alle() -> void: for id: String in K.ids(): m.fach("liste")[id] = {mal = 1, medaille = 1, best = 9999.0}
## Strecke abfahren wie ein Spieler; Rueckgabe Sekunden
func fahre(pts: PackedVector2Array, tempo: float, ab := 0, pro := Callable()) -> float:
	var i := float(ab); var t := 0.0
	while i < pts.size() - 1.01 and t < 900.0:
		i += tempo * DT / 2.0; var k := mini(int(i), pts.size() - 2); setze(pts[k].lerp(pts[k + 1], i - k), (pts[k + 1] - pts[k]).normalized(), tempo); takt(); t += DT
		if m.current.is_empty() or pro.is_valid() and pro.call(): break
	return t

func t_katalog() -> void:
	var ids: Array = K.ids(); ok("mindestens 28 freie Missionen", ids.size() >= 28, "%d + 8 Kapitel" % ids.size()); var arten := {}
	for id: String in ids:
		var d: Dictionary = K.hol(id); arten[d.art] = int(arten.get(d.art, 0)) + 1; var r: Dictionary = Strecke.naechste(d.start, 30.0, false)
		ok(id + " Start an einer Strasse", not r.is_empty() and (r.pos as Vector2).distance_to(d.start) < 9.0, "" if not r.is_empty() and (r.pos as Vector2).distance_to(d.start) < 9.0 else str(d.start, " ", r)); ok(id + " nicht im Haus", not Strecke.im_haus(d.start, .5)); ok(id + " Texte", str(d.name) != "" and str(d.text).length() > 12); ok(id + " Lohn", (d.lohn as Array).size() in [1, 3])
		for v: String in d.get("nach", []): ok(id + " Vorgaenger " + v, K.hat(v))
	print("   ", arten); var symbole: GDScript = load("res://scripts/jobs/marker.gd"); ok("Symbole", symbole != null)
	# Freischalten: ohne Fortschritt ist nichts offen, danach alles erreichbar
	m.fach("geschichte").kap = 0; ok("am Anfang nichts frei", not ids.any(func(i: String) -> bool: return m.offen(i))); m.fach("geschichte").kap = 8; var runde := 0
	while runde < 12:
		var neu_ := 0; for id: String in ids: if not m.geschafft(id) and m.offen(id): m.fach("liste")[id] = {mal = 1}; neu_ += 1
		if neu_ == 0: break
		runde += 1
	ok("alle freischaltbar", ids.all(func(i: String) -> bool: return m.geschafft(i)), "in %d Runden" % runde); ok("Karte", m.karte().size() >= ids.size())
	var eng := []; for a: String in ids: for b: String in ids: if a < b and K.hol(a).start.distance_to(K.hol(b).start) < 6.0: eng.append(a + "/" + b)
	ok("Marken nicht uebereinander", eng.is_empty(), str(eng))

func t_kurse() -> void:
	for id: String in Ku.ids():
		var s: Dictionary = Ku.strecke(id); var me: Array = Ku.medaillen(id); var schlecht := 0
		for t: Dictionary in s.tore: var r: Dictionary = Strecke.naechste(t.pos, 20.0, false); if r.is_empty() or (r.pos as Vector2).distance_to(t.pos) > 2.2: schlecht += 1
		ok("%s Tore auf der Strasse" % id, schlecht == 0, "%d Tore, %d m, Medaillen %s" % [s.tore.size(), int(s.m), str(me)]); ok(id + " Medaillen sinken", me[0] > me[1] and me[1] > me[2]); ok(id + " letztes Tor ist Ziel", s.tore[-1].art == "ziel")
		var weit := 0.0; for i in s.pts.size() - 1: weit = maxf(weit, (s.pts[i] as Vector2).distance_to(s.pts[i + 1]))
		ok(id + " keine Luecke", weit < 4.0, "" if weit < 4.0 else str(weit))

func t_sprueche() -> void:
	var S: GDScript = load("res://scripts/missions/sprueche.gd"); ok("mindestens 120 Sprueche", S.anzahl() >= 120, str(S.anzahl())); var alle := {}; var dopp := []
	for k: String in S.T: for z: String in S.T[k][3]: if alle.has(z): dopp.append(z); alle[z] = k
	ok("keine doppelt", dopp.is_empty(), "" if dopp.is_empty() else str(dopp)); var re := RegEx.create_from_string("sag\\(\"(\\w+)\"|\\[[0-9.]+, \"(\\w+)\"\\]"); var benutzt := {}
	for f: String in ["leonie", "lauf", "kerzen", "missions", "chaos", "geschichte"]:
		var q := FileAccess.get_file_as_string("res://scripts/missions/%s.gd" % f); for t in RegEx.create_from_string("\"(\\w+)\"").search_all(q): benutzt[t.get_string(1)] = true
	for k: String in m.leonie.ORTE: ok("Ort hat Sprueche: " + k, S.T.has(k)); benutzt[k] = true
	var tot := (S.T as Dictionary).keys().filter(func(k: String) -> bool: return not benutzt.has(k)); ok("jeder Topf hat einen Ausloeser", tot.is_empty(), str(tot))
	for t in re.search_all(FileAccess.get_file_as_string("res://scripts/missions/leonie.gd")): var n := t.get_string(1) + t.get_string(2); ok("Topf da: " + n, S.T.has(n))
	m.leonie.dabei = true; var folge := []
	for i in 60: m.leonie._wann.clear(); m.leonie._letzt = -99.0; gesagt.clear(); m.leonie.sag("plaudern", {}, true); folge.append(gesagt[0][1])
	var nah := 0; for i in range(1, 60): if folge[i] == folge[i - 1]: nah += 1
	ok("nie zweimal hintereinander", nah == 0); ok("erst alle, dann von vorn", folge.slice(0, 16).all(func(x: String) -> bool: return folge.slice(0, 16).count(x) == 1))

func t_leonie() -> void:
	setze(Vector2(11, 972), Vector2(0, -1), 0.0); takt(4); ok("Zone am Marktplatz", m.leonie._zone); Input.action_press("interagieren"); takt(2); Input.action_release("interagieren"); ok("steigt auf", m.leonie.dabei and g.state.passenger, gesagt[-1][1] if gesagt.size() else ""); takt(60)
	setze(Vector2(-100, 846), Vector2(0, -1), 10.0); gesagt.clear(); takt(300); ok("kommentiert das Schloss", gesagt.any(func(x: Array) -> bool: return str(x[1]) in m.leonie.S.T.schloss[3]))
	gesagt.clear(); ev.crash.emit(12.0, Vector3.ZERO); takt(200); ev.crash.emit(4.0, Vector3.ZERO); ok("meckert bei Sturz", gesagt.size() >= 1, str(gesagt.map(func(x: Array) -> String: return x[1])))
	for i in 1800: p.st.wheelie = i < 900; p.st.speed = 12.0; takt()
	p.st.wheelie = false; ok("feuert Wheelies an", m.leonie._alt.has("wheelie100") and m.leonie._alt.has("wheelie300")); setze(Vector2(200, 1000), Vector2(0, -1), 0.0); takt(4); Input.action_press("interagieren"); takt(2); Input.action_release("interagieren"); await create_timer(1.4).timeout; ok("steigt ab", not m.leonie.dabei and not g.state.passenger); ok("wartet, wo sie abgestiegen ist", m.leonie.ort.distance_to(Vector2(200, 1000)) < 4.0)
	setze(Vector2(500, 500), Vector2(0, -1), 8.0); takt(3); ok("geht zum Treffpunkt zurueck", m.leonie.ort == m.leonie.TREFFS[0])

func mission(id: String) -> bool:
	ende.clear(); frei_alle(); (m.fach("liste") as Dictionary).erase(id); g.state.hour = 23.0; var o: bool = m.start(id); ok(id + " startet", o and not m.current.is_empty(), "" if o else str(toasts.slice(-1))); return o
func fertig(id: String, geld: int) -> void: ok(id + " geschafft", ende.size() == 1 and ende[0][1] and m.geschafft(id) and g.state.money > geld and m.current.is_empty(), "%s  +%d" % [ende[0][0].text_ende, g.state.money - geld] if ende.size() else "kein Ende"); m._pause = 0.0
func t_aufgaben() -> void:
	for id: String in K.ids():
		var d: Dictionary = K.hol(id); if d.has("kurs"): continue
		neu(); setze(d.start, Vector2(0, -1), 0.0); if not mission(id): continue
		var geld: int = g.state.money; takt(5)
		match str(d.art):
			"wheelie": for x in range(0, int(d.ziel) + 5, 3): p.st.wheelie = true; ev.wheelie_live.emit(float(x), x / 10.0, .5); takt(2)
			"kupplung": for k in 5: p.st.wheelie = true; p.st.wheelie_art = "kupplung"; takt(3); ev.wheelie_live.emit(4.0, .5, .5); ev.wheelie_live.emit(12.0, 1.2, .5); takt(2); p.st.wheelie = false; ev.wheelie_live.emit(0.0, 0.0, 0.0); takt(15)
			"ziel_wheelie": p.st.wheelie = true; var w: PackedVector2Array = Strecke.gleich(Strecke.route(d.start, Vector2(372, -1178)).pts, 2.0); fahre(w, 12.0, 0, func() -> bool: ev.wheelie_live.emit(90.0, 8.0, .5); return false)
			"stunt": while not m.current.is_empty(): ev.stunt.emit("wheelie", 200, "x"); takt(10)
			"mix": for a in ["wheelie", "wheelie", "drift", "stoppie", "nearmiss"]: ev.stunt.emit(a, 50, "x"); takt(10)
			"tempo": var z := Vector2(d.mess[0], d.mess[1]); var r := Vector2(d.dir[0], d.dir[1]).normalized(); for x in range(-30, 30): setze(z + r * x, r, (float(d.ziel) + 2.0) / 3.6); takt()
			"taxi", "wild", "pommes":
				ok(id + " Leonie dabei", m.leonie.dabei); if d.art == "wild": ev.stunt.emit("wheelie", 400, "x")
				var w: PackedVector2Array = Strecke.gleich(Strecke.route(d.start, Vector2(d.nachort[0], d.nachort[1])).pts, 2.0); fahre(w, 9.0 if d.art != "pommes" else 13.0); setze(m.lauf._ziel if m.lauf else ort(), Vector2(0, -1), 0.0); takt(20)
			"flucht": ev.wanted_changed.emit(2); takt(40); ev.wanted_changed.emit(0); takt(3)
			"versteck": ev.wanted_changed.emit(2); takt(10); setze(Vector2(518, -1219), Vector2(0, -1), 5.0); takt(3); ev.wanted_changed.emit(0)
		p.st.wheelie = false; p.st.wheelie_art = ""; fertig(id, geld); if m.lauf: m.abort()

func t_rennen() -> void:
	for id: String in K.ids():
		var d: Dictionary = K.hol(id); if not d.has("kurs"): continue
		neu(); if not mission(id): continue
		var geld: int = g.state.money; var s: Dictionary = Ku.strecke(d.kurs); ok(id + " steht am Start", ort().distance_to(s.start) < 6.0); ok(id + " Gegner", m.lauf.gegner.size() == (d.get("gegner", []) as Array).size()); var teil := randi() % 4
		while m.lauf and m.lauf.t < 0.0: takt()
		var gold: float = Ku.medaillen(d.kurs)[2]; var l: Node = m.lauf; var geg: Array = l.gegner.duplicate(); var v: float = s.m / (gold * .97) if d.art == "zeit" else 24.0; var t := fahre(s.pts, v, Ku.VORLAUF); if teil == 0: print("   %s %s in %.1f s" % [id, "Platz" if geg.size() else "Zeit", t])
		fertig(id, geld); ok(id + " Gold", int(m.eintrag(id).medaille) == 3)
	# Gegner allein fahren lassen: kommen alle an, wie schnell?
	neu(); mission("r_nord"); var l2: Node = m.lauf; while l2.t < 0.0: takt()
	var zeiten := {}; var s2: Dictionary = Ku.strecke("nord"); setze(s2.start, s2.dir, 0.0); var maxab := 0.0
	for i in 30 * 260:
		for q: Node3D in l2.gegner: q.takt(DT, q.s); if q.fertig_t > 0.0: zeiten[q.name_] = snappedf(q.fertig_t, .1); maxab = maxf(maxab, (Ku.strecke("nord").pts as PackedVector2Array)[clampi(int(q._x), 0, s2.pts.size() - 1)].distance_to(q.ort()))
		if zeiten.size() == l2.gegner.size(): break
	ok("Gegner kommen an", zeiten.size() == l2.gegner.size(), "%s, Medaillen %s, neben der Linie max %.1f m" % [str(zeiten), str(Ku.medaillen("nord")), maxab]); m.abort(); ok("Abbruch raeumt auf", m.current.is_empty() and m.lauf == null)

func t_scheitern() -> void:
	neu(); mission("w_30"); takt(int(125.0 / DT)); ok("Zeit um", ende.size() == 1 and not ende[0][1], ende[0][0].text_ende); neu(); mission("x_sanft"); for i in 3: ev.crash.emit(6.0, Vector3.ZERO)
	takt(3); ok("Torte kaputt", ende.size() == 1 and not ende[0][1], ende[0][0].text_ende if ende.size() else ""); neu(); mission("f_ab"); ev.wanted_changed.emit(1); takt(5); ev.busted.emit(35); ok("erwischt", ende.size() == 1 and not ende[0][1])
	neu(); g.settings.polizei = "aus"; ok("Flucht ohne Polizei gesperrt", not m.start("f_ab")); g.settings.polizei = "locker"; neu(); frei_alle(); g.state.hour = 12.0; ok("Nachtrennen nur nachts", not m.start("r_nacht")); neu(0); ok("gesperrt am Anfang", not m.start("w_30")); neu(); mission("z_altstadt"); ok("nur eine gleichzeitig", not m.start("w_30")); takt(int(160.0 / DT)); ok("Zeitrennen Zeit um", ende.size() == 1 and not ende[0][1], ende[0][0].text_ende if ende.size() else "")
	# besser werden: nur der Unterschied wird bezahlt
	neu(); m.fach("liste").z_altstadt = {mal = 1, medaille = 1, best = 200.0}; var geld: int = g.state.money; m.start("z_altstadt"); while m.lauf.t < 0.0: takt()
	fahre(Ku.strecke("altstadt").pts, Ku.strecke("altstadt").m / (Ku.medaillen("altstadt")[2] * .95), Ku.VORLAUF); ok("Gold nach Bronze zahlt Unterschied", g.state.money - geld in [100, 120], str(g.state.money - geld)); neu(); mission("z_altstadt"); for i in 60: setze(m.lauf._s.pts[Ku.VORLAUF + 4], m.lauf._s.dir, 5.0); takt()
	ok("Fruehstart kostet", m.lauf._strafe == 2.0); m.abort()

func t_geschichte() -> void:
	neu(0); setze(Vector2(15, 975), Vector2(0, -1), 0.0); m.start_story(); ok("Geschichte beginnt", m.geschichte.laeuft()); ok("Auftraege gesperrt", m._beschaeftigt() != "")
	for k in 8:
		if k > 0 and not m.geschichte.laeuft():
			if k == 5: g.state.money = 600
			m._pause = 0.0; takt(int(7.0 / DT)); if not m.geschichte.laeuft(): m.start("kap%d" % k)
		ok("Kapitel %d laeuft" % k, m.geschichte._k == k, "ist %d" % m.geschichte._k if m.geschichte._k != k else ""); var t := 0; var letzter := -1; var seit := 0; var schritt := []
		while m.geschichte._k == k and t < 30 * 420:
			t += 1; var ge: Node = m.geschichte; var st: RefCounted = p.st; if ge._i != letzter: letzter = ge._i; schritt.append(snappedf(seit * DT, .1)); seit = 0
			seit += 1
			if ge._ziel != Vector2.INF:
				var d: Vector2 = ge._ziel - ort()
				if d.length() > 2.0: setze(ort() + d.normalized() * minf(d.length(), 14.0 * DT * 6.0), d.normalized(), 14.0)
				else: p.st.speed = 0.0
			elif k == 0: setze(ort() + Vector2(0, -8.0 * DT) if int(t / 60.0) % 3 < 2 else ort(), Vector2(0, -1), 8.0 if int(t / 60.0) % 3 < 2 else 0.0); st.throttle = .5
			elif k == 1: p.st.speed = 5.0; st.clutch = 1.0 if t % 200 < 100 else 0.0; st.throttle = 1.0; st.rpm = 7000.0; st.wheelie = t % 200 > 110
			elif k == 7: if t % 60 == 0: ev.stunt.emit("wheelie", 150, "x")
			if k == 2 and ge.leonie_frei and not m.leonie.dabei: m.leonie.aufsteigen(false)
			if k == 5: st.horn = t % 20 < 6
			takt()
		ok("Kapitel %d geschafft" % k, m.kapitel() == k + 1, "%d s  Schritte %s" % [int(t * DT), str(schritt)]); st_neu(); if m.kapitel() != k + 1: m.fach("geschichte").kap = k + 1; m.geschichte.neu(); m.current = {}
	ok("Dialoge", gesagt.size() > 20, str(gesagt.size())); var lang := gesagt.filter(func(x: Array) -> bool: return str(x[1]).length() > 130); ok("Sprechtexte kurz genug", lang.is_empty(), "" if lang.is_empty() else str(lang[0])); neu(1); m.start("kap1"); m.abort(); ok("Abbruch laesst Kapitel offen", m.kapitel() == 1 and m.current.is_empty())
func st_neu() -> void: p.st.horn = false; p.st.wheelie = false; p.st.clutch = 0.0

func t_hud() -> void:                                                                              ## Die Minikarte kuerzt ihre Linie: der Kurs selbst muss heil bleiben
	var frisst := func(d: Dictionary) -> void: if d.get("strecke") is PackedVector2Array: var w: PackedVector2Array = d.strecke; while w.size() > 2: w.remove_at(0)
	ev.mission_started.connect(frisst); ev.mission_updated.connect(frisst); var vor: int = m.Kurse.strecke("altstadt").pts.size(); mission("z_altstadt"); takt(90)
	ok("Kurs bleibt heil, auch wenn das HUD seine Linie kuerzt", m.Kurse.strecke("altstadt").pts.size() == vor and vor > 400, str(vor)); m.abort(); ev.mission_started.disconnect(frisst); ev.mission_updated.disconnect(frisst)
func t_neues_spiel() -> void:                                                                      ## main.gd ruft start_story() im selben Bild, in dem das Menue zugeht
	neu(0); g.in_menu = true; takt(3); g.state = g.new_state(); g.in_menu = false; m.start_story(); takt(5); ok("Neues Spiel: Kapitel 1 bleibt an", m.current.get("id", "") == "kap0"); m.abort()
	g.in_menu = true; takt(3); g.in_menu = false; g.state = g.new_state(); frei_alle(); m.fach("geschichte").kap = 8; ok("Start direkt nach dem Laden", m.start("w_30")); takt(5); ok("laeuft weiter", m.lauf != null and m.current.get("id", "") == "w_30"); m.abort()
func t_ui() -> void:                                                                               ## nur mit --ui: ganze Fahrt, waehrend HUD und Minikarte wirklich mitlaufen
	if not args.has("ui"): return
	for id: String in ["z_altstadt", "r_altstadt", "z_wanne"]:
		neu(); mission(id); while m.lauf and m.lauf.t < 0.0: takt()
		var s: Dictionary = m.lauf._s; var pts: PackedVector2Array = s.pts; var n0 := pts.size(); var i := float(m.Kurse.VORLAUF - 1); var c := 0; var h := get_first_node_in_group("hud"); var linie := 0
		while i < pts.size() - 1.01 and ende.is_empty(): i += 14.0 * DT / 2.0; var k := mini(int(i), pts.size() - 2); setze(pts[k].lerp(pts[k + 1], i - k), (pts[k + 1] - pts[k]).normalized(), 14.0); takt(); c += 1; linie = maxi(linie, h.mini.weg.size()); if c % 2 == 0: await process_frame
		ok(id + " mit laufendem HUD", ende.size() == 1 and ende[0][1] and pts.size() == n0 and linie > 100, "Linie %d Punkte, Kurs %d von %d" % [linie, pts.size(), n0])
func t_kerzen() -> void:
	var o: Array = m.kerzen.orte; ok("30 Zuendkerzen", o.size() == 30)
	for i in 30:
		var r: Dictionary = Strecke.naechste(o[i], 40.0); ok("Kerze %d erreichbar" % i, not r.is_empty() and (r.pos as Vector2).distance_to(o[i]) < 14.0 and not Strecke.im_haus(o[i], .8), "" if not r.is_empty() and not Strecke.im_haus(o[i], .8) and (r.pos as Vector2).distance_to(o[i]) < 14.0 else str(o[i], r.get("dist", -1), Strecke.im_haus(o[i], .8)))
		for k in i: if o[k].distance_to(o[i]) < 30.0: ok("Kerzen %d/%d weit genug auseinander" % [k, i], false, str(o[k], o[i]))
	var geld: int = g.state.money
	for i in 30: setze(o[i], Vector2(0, -1), 4.0); takt(30)
	ok("alle eingesammelt", m.kerzen.gefunden() == 30, str(m.kerzen.gefunden())); ok("Geld", g.state.money - geld == 30 * 20 + 500, str(g.state.money - geld)); ok("Chaos frei", m.chaos_liste().all(func(c: Dictionary) -> bool: return c.frei)); takt(60); ok("nicht doppelt", m.kerzen.gefunden() == 30)
func t_chaos() -> void:
	ok("gesperrt ohne Kerzen", not m.chaos("mond", true)); m.fach("chaos").alle = true; ok("geht an", m.chaos("mond", true) and m.chaos("kraft", true)); p.st.throttle = 1.0; p.st.contact_r = true; takt(30); ok("Mond hebt, Kraft schiebt", p.schub.y > 5.0 and Vector2(p.schub.x, p.schub.z).length() > 3.0, str(p.schub)); frei_alle(); p.schub = Vector3.ZERO; m.start("w_30"); takt(30); ok("in Missionen aus", p.schub == Vector3.ZERO); m.abort(); ok("unbekannt", not m.chaos("quatsch", true))
func t_laden() -> void:
	mission("z_altstadt"); m.leonie.dabei = false; var alt: Dictionary = JSON.parse_string(JSON.stringify(g.state)); g.state = alt; takt(3); ok("Spielstandwechsel bricht ab", m.current.is_empty() and m.lauf == null); m.fach("kerzen").ids = [1.0, 2.0]; ok("Kerzen aus JSON", m.kerzen.hat(2) and not m.kerzen.hat(3)); g.state.missions = "kaputt"; ok("kaputter Stand", m.kapitel() == 0 and m.list().size() > 28); g.in_menu = true; takt(2); g.in_menu = false; takt(2); ok("Menue und zurueck", m.current.is_empty())
