extends SceneTree
## Pruefstand fuer Missionen, Geschichte, Zuendkerzen, Chaos (ohne Grafik). Aufruf:
##   cd game && godot --headless --path . --script res://dev/test_missionen.gd -- [--only=katalog,kurse,...] [--laut]
## Jede Pruefung druckt OK/FEHLER; Rueckgabewert = Zahl der Fehler. Der echte Spielstand wird gesichert und danach zurueckgelegt.
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const DT := 1.0 / 30.0
class Puppe extends Node3D:                                       ## Ersatz-Moped
	var st: RefCounted = Zustand.new(); var visual: Node3D = null; var cfg := {}; var remote := false; var crash: Object = null; var _dw := Vector3.ZERO; var schub := Vector3.ZERO; var auto_input := true; var p := {}
	func setup(c: Dictionary) -> void: cfg = c
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y; st.speed = 0.0
	func set_input_enabled(_b: bool) -> void: pass
	func add_impulse(v: Vector3) -> void: schub += v
var g: Node; var ev: Node; var geo: Node; var m: Node; var p: Puppe; var K: GDScript; var Ku: GDScript
var args := {}; var fails := 0; var checks := 0; var toasts := []; var gesagt := []; var ende := []; var _save := PackedByteArray(); var _hatte := false; var eng := {}          ## eng: Hinweise, die das HUD abschneiden muesste
## Seit 0.2.1 richtet sich das Angebot nach dem Moped (Serie hebt kaum). Die Ablaeufe hier prueft ein starkes Moped, das alles darf; was Serienmopeds angeboten bekommen, prueft t_serie
const STARK := {ps = 30.0, vmax = 140.0, hebt = 1.3}
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); _hatte = FileAccess.file_exists(g.SAVE); if _hatte: _save = FileAccess.get_file_as_bytes(g.SAVE)
	ev.toast.connect(func(a: String, b: String, k: String) -> void: toasts.append([a, b, k])); ev.say.connect(func(a: String, b: String, _s: float) -> void: gesagt.append([a, b])); ev.mission_ended.connect(func(d: Dictionary, o: bool) -> void: ende.append([d, o]))
	var zei: GDScript = load("res://scripts/ui/zeichnen.gd"); var stil: GDScript = load("res://scripts/ui/stil.gd"); var pruef := func(d: Dictionary) -> void: var h := str(d.get("hinweis", "")); if h != "" and not eng.has(h) and zei.breite(h, stil.inter(), 16) > 364.0: eng[h] = true
	ev.mission_started.connect(pruef); ev.mission_updated.connect(pruef)
	(load("res://scripts/core/input_setup.gd") as GDScript).setup(); K = load("res://scripts/missions/katalog.gd"); Ku = load("res://scripts/missions/kurse.gd"); g.in_menu = false
	m = load("res://scripts/missions/missions.gd").new(); root.add_child(m); m.set_physics_process(false); var t0 := Time.get_ticks_msec(); var w := Node3D.new(); root.add_child(w); await m.build(w); print("build %d ms" % (Time.get_ticks_msec() - t0))
	if args.has("ui"):                                                                                # mit echter Oberflaeche: HUD, Minikarte und Meldungen reagieren mit
		for f: String in ["res://scripts/career/economy.gd", "res://scripts/ui/ui.gd"]: var x: Node = load(f).new(); root.add_child(x)
		await process_frame; var u := get_first_node_in_group("ui"); g.in_menu = false; if u: u.start_game()
	for n in (Array(str(args.only).split(",")) if args.has("only") else ["katalog", "kurse", "alt", "entfallen", "ziele", "abbruch", "zufall", "tipps", "handy", "aufgaben", "rennen", "scheitern", "kontrolle", "geschichte", "serie", "schuppen", "neues_spiel", "hud", "ui", "kerzen", "chaos", "laden"]): var t := Time.get_ticks_msec(); print("\n== ", n); neu(); await call("t_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t))
	ok("jeder Hinweis passt in die Tafel (eine Zeile)", eng.is_empty(), str(eng.keys()) if eng.size() else "")
	if _hatte: var f := FileAccess.open(g.SAVE, FileAccess.WRITE); f.store_buffer(_save); f.close()
	elif FileAccess.file_exists(g.SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(g.SAVE))
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(name: String, cond: bool, info := "") -> void:
	checks += 1; if not cond: fails += 1
	if not cond or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])
func neu(kap := 8) -> void:
	if is_instance_valid(p): p.free()
	g.state = g.new_state(); p = Puppe.new(); root.add_child(p); g.player = p; koennen(STARK); setze(Vector2(200, 1000), Vector2(0, -1), 0.0); m.fach("geschichte").kap = kap; takt(); toasts.clear(); gesagt.clear(); ende.clear()
func koennen(k := {}) -> void: m._kann_h = 0; m.kann(); if not k.is_empty(): m._kann = k.duplicate()          ## {} = echt gerechnet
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
	m.fach("geschichte").kap = 0; var sofort := ids.filter(func(i: String) -> bool: return m.offen(i)); ok("ohne Geschichte schon viel frei", sofort.size() >= 12, "%d von %d" % [sofort.size(), ids.size()]); m.fach("geschichte").kap = 8; var runde := 0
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

## Spielstand aus 0.1 mit Dingen, die es nicht mehr gibt: laedt ohne Fehler und verliert sonst nichts
func t_alt() -> void:
	var s: Dictionary = g.new_state(); s.passenger = true; s.money = 777; s.missions = {jemand = {laune = .8}, liste = {w_sozia = {mal = 2, medaille = 3, best = 61.0}, x_wild = {mal = 1, medaille = 3, best = 520.0}, w_30 = {mal = 1, medaille = 3, best = 33.0}, x_sanft = {mal = 1, medaille = 2, best = .7}}, geschichte = {kap = 5}, kerzen = {ids = [1, 2]}, chaos = {}}
	var alt: Dictionary = g._heile(JSON.parse_string(JSON.stringify(s))); ok("Reste sind weg", not alt.has("passenger") and not alt.missions.has("jemand"), str(alt.missions.keys())); g.state = alt; takt(5)
	ok("Fortschritt bleibt", int(g.state.money) == 777 and m.kapitel() == 5 and m.fach("kerzen").ids.size() == 2 and m.geschafft("w_30") and m.geschafft("x_sanft") and int(m.eintrag("w_sozia").mal) == 2); ok("Medaillen zaehlen nur, was es gibt", m.medaillen() == 2, str(m.medaillen()))
	ok("gestrichene Missionen starten nicht", not m.start("w_sozia") and not m.start("x_wild") and m.current.is_empty()); ok("Liste und Karte gehen", m.list().size() == K.ids().size() + 8 and m.karte().size() > 12, "%d auf der Karte" % m.karte().size()); ok("naechste Lieferung offen", m.offen("x_pommes")); g.state = alt.duplicate(true); takt(3); ok("Kapitel 6 geht", m.start("kap5")); m.abort()

## Teile, die es seit 0.2.1 nicht mehr gibt: genau der Kaufpreis aus 0.2 kommt zurueck (einmal), das Serienteil sitzt wieder dran, und beim Losfahren steht es da
func t_entfallen() -> void:
	var s: Dictionary = g.new_state(); s.money = 1000; s.bikes.eride = g.stock_config("eride"); s.bikes.s51.parts.merge({extra = "ext_duese", spoiler = "spo_riesig"}, true); s.bikes.eride.parts.drossel = "er_dro_offen"
	s.owned = {s51 = {ext_duese = true, ext_rakete = true, ext_sprung = true, spo_riesig = true, zyl_60 = true}, eride = {er_dro_80 = true, er_dro_offen = true}}; var a: Dictionary = g._heile(JSON.parse_string(JSON.stringify(s)))
	ok("Kaufpreis ganz zurueck", int(a.money) == 1000 + 14500 + 9000 + 1600 + 320 + 90 + 250, str(a.money)); ok("Serienteile sitzen wieder dran", a.bikes.s51.parts == g.stock_config("s51").parts and a.bikes.eride.parts == g.stock_config("eride").parts); ok("andere Teile bleiben", a.owned.s51.keys() == ["zyl_60"] and a.owned.eride.is_empty())
	var b: Dictionary = g._heile(JSON.parse_string(JSON.stringify(a))); ok("nur einmal", int(b.money) == int(a.money)); toasts.clear(); g.state = b; g.in_menu = true; g.in_menu = false; await create_timer(3.4).timeout
	ok("Meldung beim Losfahren", toasts.any(func(q: Array) -> bool: return str(q[0]) == "25.760 € zurück"), str(toasts)); ok("Meldung nur einmal", not g.state.has("erstattet"))

## Was gerade in der Welt haengt: Knoten, Marken, Signale, Zeitgeber
func spuren() -> Dictionary:
	var sig := 0; for s: Dictionary in ev.get_signal_list(): sig += ev.get_signal_connection_list(s.name).size()
	return {kinder = m.get_child_count() - m._marken.size(), welt = m.world.get_child_count(), marken = get_nodes_in_group("weltmarken").size() - m._marken.size(), signale = sig, zeitgeber = root.find_children("*", "Timer", true, false).size(), tempo = Engine.time_scale}
## Zur Ruhe kommen und zaehlen
func danach() -> Dictionary:
	neu(); frei_alle(); setze(Vector2(-380, 560), Vector2(0, -1), 0.0); m._pause = 0.0; takt(60)
	for i in 3: await process_frame
	return spuren()
func erreichbar(q: Vector2) -> bool: var r: Dictionary = Strecke.route(Vector2(15, 975), q); return r.ok and (r.pts as PackedVector2Array).size() > 1
func t_ziele() -> void:                                                                            ## annehmen von weit weg -> Ziel, Weg, erreichbar, startet am Start von selbst
	var schlecht := []; var langsam := 0
	for id: String in K.ids():
		neu(); frei_alle(); var d: Dictionary = K.hol(id); setze(Vector2(-380, 560) if d.start.distance_to(Vector2(-380, 560)) > 150.0 else Vector2(610, 820), Vector2(0, -1), 6.0); takt(2); g.state.hour = 23.0; if not m.start(id): schlecht.append(id + " startet nicht"); continue
		var c: Dictionary = m.current; if c.typ != "anfahrt" or c.zeit_rest >= 0.0: schlecht.append(id + " keine Anfahrt")
		if c.ziel != d.start: schlecht.append(id + " Ziel falsch")
		if (c.strecke as PackedVector2Array).size() < 2 or not erreichbar(c.ziel) or c.rest_m < 50.0: schlecht.append(id + " kein Weg")
		if m._an.marke == null or m._an.marke.global_position.distance_to(Vector3(c.ziel.x, m._an.marke.global_position.y, c.ziel.y)) > .1: schlecht.append(id + " Marke fehlt")
		takt(300); if m.current.get("typ", "") != "anfahrt": schlecht.append(id + " startet zu frueh")
		setze(d.start, Vector2(0, -1), 0.0); takt(6); langsam += 1; if m.lauf == null: schlecht.append(id + " startet nicht am Start"); m.abort(); continue
		takt(10); c = m.current; if str(d.art) in ["ziel_wheelie", "tempo", "torte", "pommes", "versteck", "zeit", "rennen"]: if c.ziel == Vector2.INF or (c.get("strecke", PackedVector2Array()) as PackedVector2Array).size() < 2 or not erreichbar(c.ziel): schlecht.append("%s (%s) unterwegs ohne Weg" % [id, d.art])
		if c.get("ziel", Vector2.INF) != Vector2.INF and not get_nodes_in_group("weltmarken").any(func(n: Node) -> bool: return bool(n.get("ziel")) and float(n.get("kraft")) >= .9 and not n.is_queued_for_deletion() and n.is_visible_in_tree() and Vector2(n.global_position.x, n.global_position.z).distance_to(c.ziel) < 30.0): schlecht.append("%s (%s) ohne Zielpfeil" % [id, d.art])
		m.abort()
	ok("alle Missionen: Ziel, Weg, Start am Start", schlecht.is_empty(), "%d Missionen%s" % [langsam, "" if schlecht.is_empty() else " " + str(schlecht)])
	schlecht = []; for k in 8:
		neu(k); g.state.money = 900; setze(Vector2(200, 1000), Vector2(0, -1), 0.0); if not m.start("kap%d" % k): schlecht.append("Kapitel %d startet nicht" % k); continue
		takt(10); var c: Dictionary = m.current; if m.geschichte._ziel != Vector2.INF and ((c.get("strecke", PackedVector2Array()) as PackedVector2Array).size() < 2 or not erreichbar(c.ziel)): schlecht.append("Kapitel %d ohne Weg" % k)
		m.abort()
	ok("alle Kapitel lassen sich annehmen", schlecht.is_empty(), str(schlecht) if schlecht.size() else "")
func t_abbruch() -> void:                                                                          ## in jeder Phase abbrechen: es bleibt nichts zurueck und nichts fehlt danach
	(load("res://scripts/law/zulassung.gd") as GDScript).status("s51")          # das Amt haengt sich beim ersten Fragen einmal an die Uhr
	var schlecht := []; var n := 0; var vor: Dictionary = await danach()
	for id: String in K.ids():
		var d: Dictionary = K.hol(id)
		for phase in 3:
			neu(); frei_alle(); g.state.hour = 23.0; setze(Vector2(-380, 560), Vector2(0, -1), 0.0); takt(3); var geld := int(g.state.money)
			if phase > 0: setze(d.start, Vector2(0, -1), 0.0)
			if not m.start(id): schlecht.append(id + " startet nicht"); continue
			takt(4 if phase < 2 else 170); if d.art in ["flucht", "versteck"] and phase == 2: ev.wanted_changed.emit(2); takt(5)
			if m.current.is_empty(): schlecht.append("%s Phase %d schon vorbei" % [id, phase]); continue
			ende.clear(); n += 1; ok("abort", m.abort()); if ende.size() != 1 or ende[0][1]: schlecht.append("%s Phase %d Meldung" % [id, phase])
			if int(g.state.money) != geld or not m.current.is_empty() or m._beschaeftigt() != "": schlecht.append("%s Phase %d nicht frei" % [id, phase])
			ev.wanted_changed.emit(0)
			var nach: Dictionary = await danach(); if nach != vor: schlecht.append("%s Phase %d %s statt %s" % [id, phase, nach, vor])
	ok("%d Abbrueche in allen Phasen: alles weg" % n, schlecht.is_empty(), "" if schlecht.is_empty() else str(schlecht.slice(0, 6))); schlecht = []; n = 0
	for k in 8:
		for s in 14:
			neu(k); g.state.money = 900; if not m.start("kap%d" % k): break
			var ge: Node = m.geschichte; if s >= ge._schritte.size(): m.abort(); break
			while ge.laeuft() and ge._i < s: ge._weiter()
			if not ge.laeuft(): break
			takt(6); n += 1; m.abort()
			var nach: Dictionary = await danach(); if nach != vor: schlecht.append("Kapitel %d Schritt %d %s" % [k, s, nach])
	ok("%d Abbrueche in allen Schritten der Geschichte" % n, schlecht.is_empty(), "" if schlecht.is_empty() else str(schlecht.slice(0, 5)))
func t_zufall() -> void:                                                                           ## 20 Runden querbeet: annehmen, fahren, stuerzen, abbrechen oder neues Spiel
	var r := RandomNumberGenerator.new(); r.seed = 20260; var vor: Dictionary = await danach(); var schlecht := []; var ids: Array = K.ids(); var log := {}
	for i in 20:
		var id: String = ids[r.randi() % ids.size()] if r.randf() < .8 else "kap%d" % r.randi_range(0, 7); var kap := int(id.right(1)) if id.begins_with("kap") else 8; neu(kap); if kap == 8: frei_alle()
		g.state.money = 900; g.state.hour = 23.0; setze(Vector2(r.randf_range(-300, 600), r.randf_range(400, 1000)), Vector2(0, -1), 0.0); if not m.start(id): schlecht.append(id + " startet nicht"); continue
		for k in r.randi_range(1, 7):
			var was: String = ["fahr", "hin", "sturz", "warte"][r.randi() % 4]; log[was] = int(log.get(was, 0)) + 1; var z: Variant = m.current.get("ziel")
			match was:
				"fahr": if z is Vector2 and z != Vector2.INF: fahre(Strecke.gleich(Strecke.route(ort(), z).pts, 2.0), 14.0)
				"hin": if z is Vector2 and z != Vector2.INF: setze(z, Vector2(0, -1), 0.0); takt(60)
				"sturz": ev.crash.emit(6.0, Vector3.ZERO)
			takt(60)
		if r.randf() < .25: g.in_menu = true; takt(2); g.in_menu = false; g.state = g.new_state(); takt(2)
		else: m.abort()
		var nach: Dictionary = await danach(); if nach != vor or not m.current.is_empty(): schlecht.append("Runde %d %s %s" % [i, id, nach])
	ok("20 zufaellige Runden hinterlassen nichts", schlecht.is_empty(), str(log) if schlecht.is_empty() else str(schlecht.slice(0, 5)))
func t_tipps() -> void:                                                                            ## nichts draengt sich auf
	for wert: String in ["aus", "selten", "an"]:
		neu(0); g.settings.tipps = wert; m.start_story(); setze(Vector2(420, 700), Vector2(0, -1), 5.0); m._tipp_t = 0.0; toasts.clear(); var los := false; for i in 60 * 60: m._physics_process(2.0); if not m.current.is_empty(): los = true
		ok("Tipps %s: zwei Stunden Fahrt" % wert, not los and (toasts.is_empty() if wert == "aus" else toasts.size() <= (3 if wert == "selten" else 11) and toasts.size() > 0), "%d Hinweise" % toasts.size())
	g.settings.tipps = "selten"
func t_handy() -> void:                                                                            ## eine Stelle fuer alles: laeuft() und abbrechen fuer Auftrag, Mission und Wette
	var A: GDScript = load("res://scripts/jobs/handy_api.gd"); var j: Node = load("res://scripts/jobs/jobs.gd").new(); j.set_physics_process(false); root.add_child(j); j.z().ruf = 700; j.build(null); j._pruefe_stand(); frei_alle(); ok("nichts laeuft", A.laeuft().is_empty() and not A.tu("abbrechen").ok); ok("Missionen in der Liste", A.missionen().size() > 30)
	var r: Dictionary = A.tu("annehmen", j.board()[0].id); var c: Dictionary = A.laeuft(); ok("Auftrag angenommen", r.ok and c.von == "job" and c.ziel != Vector2.INF); takt(2); ok("Mission nicht nebenher", not A.tu("mission", "w_30").ok); var ruf: int = j.ruf; ok("Auftrag abbrechen", A.tu("abbrechen").ok and A.laeuft().is_empty() and j.ruf == ruf); m._pause = 0.0
	r = A.tu("mission", "w_30"); c = A.laeuft(); ok("Mission angenommen", r.ok and c.von == "mission" and c.ziel != Vector2.INF and c.ziel_name != "", str(r.text)); ok("Mission abbrechen", A.tu("abbrechen").ok and A.laeuft().is_empty()); g.state.money = 500; ok("Wette", j.wetten.start("ampel", 1) and A.laeuft().von == "wette" and A.laeuft().ziel != Vector2.INF); A.tu("abbrechen"); ok("Wette abbrechen kostet nichts", A.laeuft().is_empty() and int(g.state.money) == 500)
	toasts.clear(); var s: Object = j.spaet; ok("vorher keine Nachricht", A.nachrichten().all(func(q: Dictionary) -> bool: return q.id != "unbekannt")); ok("Nachricht von Unbekannt", s.nachricht() and not s.nachricht() and toasts.size() == 1 and "Unbekannt" in toasts[0][0] and "hup zweimal" in toasts[0][1], str(toasts)); var br: Array = A.nachrichten().filter(func(q: Dictionary) -> bool: return q.id == "unbekannt")
	ok("steht im Handy", br.size() == 1 and br[0].neu and br[0].wer == "Unbekannt" and br[0].app == "schuppen"); A.gelesen("unbekannt"); ok("gelesen", A.nachrichten().any(func(q: Dictionary) -> bool: return q.id == "unbekannt" and not q.neu)); s.entdecken(); ok("danach entdeckt", s.entdeckt() and A.crew().entdeckt); j.free()

func mission(id: String) -> bool:                                  ## schon am Start
	var d: Dictionary = K.hol(id); setze(d.start, Vector2(0, -1), 0.0)
	m._pause = 0.0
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
			"stunt": takt(150); ok(id + " sagt, wie die Tricks gehen", "Stoppie" in str(m.current.hinweis) and m.taste("kupplung") in str(m.current.hinweis), str(m.current.hinweis)); while not m.current.is_empty(): ev.stunt.emit("wheelie", 200, "x"); takt(10)
			"mix": takt(400); ok(id + " sagt, wie die Tricks gehen", "Drift" in str(m.current.hinweis) and m.taste("handbremse") in str(m.current.hinweis), str(m.current.hinweis)); for a in ["wheelie", "wheelie", "drift", "stoppie", "nearmiss"]: ev.stunt.emit(a, 50, "x"); takt(10)
			"tempo": var z := Vector2(d.mess[0], d.mess[1]); var r := Vector2(d.dir[0], d.dir[1]).normalized(); for x in range(-30, 30): setze(z + r * x, r, (float(d.ziel) + 2.0) / 3.6); takt()
			"torte", "pommes":
				ok(id + " Hinweis", str(m.lauf.hud.hinweis) != "", str(m.lauf.hud.hinweis))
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

## Seit 0.2.1 leichter: Zeit um beendet Lieferungen nicht mehr, die Torte geht nie kaputt, ein verpatzter Versuch kostet nichts und geht sofort noch mal
func t_scheitern() -> void:
	neu(); mission("w_30"); takt(int((float(K.hol("w_30").zeit) + 5.0) / DT)); ok("Zeit um", ende.size() == 1 and not ende[0][1], ende[0][0].text_ende)
	m._pause = 0.0; setze(ort() + Vector2(30, 0), Vector2(0, -1), 0.0); takt(20); ok("Nochmal liegt bereit", m._zone == "nochmal", m._zone); ok("Nochmal startet sofort, auch weit weg vom Start", m.nochmal() and m.lauf != null and m.current.id == "w_30"); m.abort()
	neu(); mission("x_sanft"); takt(8); ok("Torte: kein Warnton, keine Prozente", not m.current.has("zustand") and "Feuerwehr" in str(m.current.hinweis), str(m.current.hinweis)); p.st.wheelie = true; p.st.contact_r = false; for v: float in [16.0, 2.0, 16.0, 0.0]: setze(ort(), Vector2(0, -1), v); takt(5)
	ok("Fahren schadet der Torte nie", m.lauf._fracht == 1.0); p.st.wheelie = false; ev.crash.emit(6.0, Vector3.ZERO); takt(8); ok("ein Sturz kostet 20 %", is_equal_approx(m.lauf._fracht, .8) and is_equal_approx(m.current.zustand, .8), str(m.current.get("zustand"))); for i in 9: ev.crash.emit(6.0, Vector3.ZERO)
	takt(3); ok("nie unter 40 %, nie vorbei", ende.is_empty() and is_equal_approx(m.lauf._fracht, .4)); takt(int(400.0 / DT)); ok("Zeit um ist kein Abbruch", ende.is_empty() and m.lauf != null); var geld0: int = g.state.money; setze(m.lauf._ziel, Vector2(0, -1), 1.0); takt(20); ok("spaet, aber da: weniger Geld", ende.size() == 1 and ende[0][1] and g.state.money > geld0 and g.state.money - geld0 < int(K.hol("x_sanft").lohn[0]), "%s +%d" % [ende[0][0].text_ende, g.state.money - geld0] if ende.size() else "-")
	neu(); mission("f_ab"); ev.wanted_changed.emit(1); takt(5); geld0 = g.state.money; ev.busted.emit(35); ok("erwischt, kostet aber nichts", ende.size() == 1 and not ende[0][1] and g.state.money == geld0 + 35)
	neu(); mission("f_ab"); ev.wanted_changed.emit(2); takt(int(62.0 / DT)); ok("eine Minute durchhalten reicht", ende.size() == 1 and ende[0][1], ende[0][0].text_ende if ende.size() else "-"); ev.wanted_changed.emit(0)
	# Tore: knapp daneben zaehlt, abkuerzen kostet nur Sekunden, zu frueh losfahren kostet nichts
	neu(); mission("z_wanne"); while m.lauf.t < 0.0: takt()
	var s: Dictionary = m.lauf._s; var q: Vector2 = Vector2(-s.tore[0].dir.y, s.tore[0].dir.x) * (float(s.tore[0].halb) + 4.0); for x in range(-8, 9): setze(s.tore[0].pos + s.tore[0].dir * x + q, s.tore[0].dir, 10.0); takt()
	ok("4 m neben dem Tor zaehlt", m.lauf.tor_i == 1, str(m.lauf.tor_i)); for x in range(-8, 9): setze(s.tore[2].pos + s.tore[2].dir * x, s.tore[2].dir, 10.0); takt()
	ok("ausgelassenes Tor: weiter, 3 Sekunden dazu", m.lauf.tor_i == 3 and m.lauf._strafe == 3.0, "%d / %s" % [m.lauf.tor_i, m.lauf._strafe]); m.abort()
	neu(); mission("r_altstadt"); while m.lauf.t < 0.0: takt()
	for x: Node3D in m.lauf.gegner: x._x = float(x._ende) + 1.0
	fahre(Ku.strecke("altstadt").pts, 9.0, Ku.VORLAUF); ok("Rennen: ankommen ist mindestens Bronze", ende.size() == 1 and ende[0][1] and int(ende[0][0].medaille) == 1, str(ende[0][0].text_ende) if ende.size() else "-")
	neu(); mission("t_58"); var tm: Dictionary = K.hol("t_58"); var tz := Vector2(tm.mess[0], tm.mess[1]); var tr := Vector2(tm.dir[0], tm.dir[1]).normalized()
	for x in range(-30, 30): setze(tz + tr * x, tr, 5.0); takt()
	ok("Blitzer: zu langsam beendet nichts", ende.is_empty() and m.lauf != null)
	for x in range(-30, 30): setze(tz - tr * x, -tr, float(tm.ziel) / 3.6); takt()
	ok("Blitzer: umdrehen und zurück zählt auch", ende.size() == 1 and ende[0][1])
	neu(); g.settings.polizei = "aus"; ok("Flucht ohne Polizei gesperrt", not m.start("f_ab")); g.settings.polizei = "locker"; neu(); frei_alle(); g.state.hour = 12.0; ok("Nachtrennen nur nachts", not m.start("r_nacht")); neu(0); ok("auch ohne Geschichte frei", m.start("w_30")); m.abort(); neu(); mission("z_altstadt"); ok("nur eine gleichzeitig", not m.start("w_30")); takt(int((Ku.medaillen("altstadt")[0] * 2.0 + 70.0) / DT)); ok("Zeitfahrt bricht nie wegen der Zeit ab", ende.is_empty() and m.lauf != null)
	fahre(Ku.strecke("altstadt").pts, 9.0, Ku.VORLAUF); ok("Zeitfahrt: ankommen ist immer Bronze", ende.size() == 1 and ende[0][1] and int(ende[0][0].medaille) == 1, str(ende[0][0].text_ende) if ende.size() else "-")
	# besser werden: nur der Unterschied wird bezahlt
	neu(); m.fach("liste").z_altstadt = {mal = 1, medaille = 1, best = 200.0}; var geld: int = g.state.money; setze(K.hol("z_altstadt").start, Vector2(0, -1), 0.0); m.start("z_altstadt"); while m.lauf.t < 0.0: takt()
	fahre(Ku.strecke("altstadt").pts, Ku.strecke("altstadt").m / (Ku.medaillen("altstadt")[2] * .95), Ku.VORLAUF); ok("Gold nach Bronze zahlt Unterschied", g.state.money - geld == int(K.hol("z_altstadt").lohn[2]) - int(K.hol("z_altstadt").lohn[0]), str(g.state.money - geld)); neu(); mission("z_altstadt"); for i in 60: setze(m.lauf._s.pts[Ku.VORLAUF + 4], m.lauf._s.dir, 5.0); takt()
	ok("Fruehstart: zurueck an die Linie, keine Strafe", m.lauf == null or m.lauf._strafe == 0.0); m.abort()

func t_geschichte() -> void:
	neu(0); setze(Vector2(15, 975), Vector2(0, -1), 0.0); m.start_story(); takt(300); ok("Neues Spiel ist freie Fahrt", not m.geschichte.laeuft() and m.current.is_empty()); ok("annehmen", m.start("kap0")); ok("Auftraege gesperrt", m._beschaeftigt() != ""); var leer := []
	for k in 8:
		if k > 0 and not m.geschichte.laeuft():
			if k == 5: g.state.money = 600
			m._pause = 0.0; takt(int(7.0 / DT)); ok("Kapitel %d draengt sich nicht auf" % k, not m.geschichte.laeuft()); m.start("kap%d" % k)
		ok("Kapitel %d laeuft" % k, m.geschichte._k == k, "ist %d" % m.geschichte._k if m.geschichte._k != k else ""); var t := 0; var letzter := -1; var seit := 0; var schritt := []
		while m.geschichte._k == k and t < 30 * 420:
			t += 1; var ge: Node = m.geschichte; var st: RefCounted = p.st; if ge._i != letzter: letzter = ge._i; schritt.append(snappedf(seit * DT, .1)); seit = 0
			seit += 1; if ge._t > .4 and str(ge._hud.get("hinweis", "")) == "" and (ge._schritte[ge._i].get("sag", []) as Array).is_empty() and not leer.has("%d/%d" % [k, ge._i]): leer.append("%d/%d" % [k, ge._i])
			if ge._ziel != Vector2.INF:
				var d: Vector2 = ge._ziel - ort()
				if d.length() > 2.0: setze(ort() + d.normalized() * minf(d.length(), 14.0 * DT * 6.0), d.normalized(), 14.0)
				else: p.st.speed = 0.0
			elif k == 0: setze(ort() + Vector2(0, -8.0 * DT) if int(t / 60.0) % 3 < 2 else ort(), Vector2(0, -1), 8.0 if int(t / 60.0) % 3 < 2 else 0.0); st.throttle = .5
			elif k == 1: p.st.speed = 5.0; st.clutch = 1.0 if t % 200 < 100 else 0.0; st.throttle = 1.0; st.rpm = 7000.0; st.wheelie = t % 200 > 110
			elif k == 7: if t % 60 == 0: ev.stunt.emit("wheelie", 150, "x")          # starkes Moped; mit Serie: t_serie
			if k == 5: st.horn = t % 20 < 6
			takt()
		ok("Kapitel %d geschafft" % k, m.kapitel() == k + 1, "%d s  Schritte %s" % [int(t * DT), str(schritt)]); st_neu(); if m.kapitel() != k + 1: m.fach("geschichte").kap = k + 1; m.geschichte.neu(); m.current = {}
	ok("jeder Schritt sagt, was zu tun ist", leer.is_empty(), str(leer)); var wer := {}; for x: Array in gesagt: wer[x[0]] = int(wer.get(x[0], 0)) + 1
	ok("Dialoge", gesagt.size() >= 9 and wer.keys().all(func(n: String) -> bool: return n in ["Drive-in", "Bürgerbüro", "Edeka", "Feuerwehr", "Spätschicht", "Bremsen-Benno"]), str(wer)); var lang := gesagt.filter(func(x: Array) -> bool: return str(x[1]).length() > 130); ok("Sprechtexte kurz genug", lang.is_empty(), "" if lang.is_empty() else str(lang[0])); neu(1); m.start("kap1"); m.abort(); ok("Abbruch laesst Kapitel offen", m.kapitel() == 1 and m.current.is_empty())
## Kein Schritt der Geschichte und keine angebotene Mission darf mit einem Serienmoped unmoeglich sein. Serie heisst: Simson ein Hopser, Beta gar kein Wheelie.
## Gespielt wird mit dem, was gemessen ist: Stoppies geben mit Tasten je 170 bis 180 Punkte, auf freier Strecke 685 (Beta) bis 1065 (S50) je Minute. Gerechnet wird mit der Haelfte vom schlechtesten
const JE_MINUTE := 340.0
func t_serie() -> void:
	var mopeds: Array = (g.catalog.bikes as Dictionary).keys().filter(func(x: String) -> bool: return bool(g.catalog.bikes[x].get("fahrbar", true))); var sperre := {}
	for bk: String in mopeds:
		neu(8); g.state.current = bk; g.state.bikes[bk] = g.stock_config(bk); koennen(); p.setup(g.state.bikes[bk]); p.set("p", load("res://scripts/bike/engine.gd").params(g.state.bikes[bk])); g.state.hour = 23.0; frei_alle(); var k: Dictionary = m.kann(); var zu := []; var schlecht := []
		for q: Dictionary in m.list():
			if q.art == "geschichte": continue
			if not q.offen: zu.append(q.id); if not ("Werkstatt" in q.grund or "Kraft" in q.grund or "Drossel" in q.grund): schlecht.append(q.id + " sagt nicht, was fehlt: " + q.grund)
			if not q.offen: continue
			var d: Dictionary = K.passend(K.hol(q.id), k)
			match str(d.art):
				"tempo": if float(d.ziel) > float(k.vmax) * .93: schlecht.append("%s: %d km/h mit %d" % [q.id, d.ziel, k.vmax])
				"wheelie", "ziel_wheelie", "kupplung": if float(k.hebt) < float(d.kraft) or float(d.kraft) < (.30 if d.art == "kupplung" else .55): schlecht.append(q.id + " ohne Kraft angeboten")
				"mix": if float(d.ziel) > (2.0 if float(k.hebt) < .55 else 3.0): schlecht.append(q.id + " zu viele Tricks")          # Stoppie und Drift gehen mit jedem Moped
				"stunt": if float(d.ziel) > JE_MINUTE * float(d.zeit) / 60.0 * .9: schlecht.append("%s: %d Punkte" % [q.id, d.ziel])
			if "%d" in str(q.text): schlecht.append(q.id + " Text ohne Zahl")
		sperre[bk] = zu.size(); ok("%s: alles Angebotene ist zu schaffen, alles andere sagt warum" % bk, schlecht.is_empty(), "%.1f PS, %d km/h, hebt %.2f, gesperrt %s %s" % [k.ps, k.vmax, k.hebt, zu, schlecht if schlecht.size() else ""])
		# Geschichte: Kapitel 2 und 8 haengen am Koennen des Mopeds, alle anderen am Hinfahren (t_geschichte)
		for ka: int in [1, 7]:
			neu(ka); g.state.current = bk; g.state.bikes[bk] = g.stock_config(bk); koennen(); p.set("p", load("res://scripts/bike/engine.gd").params(g.state.bikes[bk])); p.st.elektro = float(k.ps) > 25.0; m._pause = 0.0; m.start("kap%d" % ka); var t := 0; var n := 0.0; var lang := 0.0; var ge: Node = m.geschichte; var seit := 0.0; var alt := -1
			while m.geschichte.laeuft() and t < 30 * 600:
				t += 1; seit += DT; if ge._i != alt: alt = ge._i; seit = 0.0
				lang = maxf(lang, seit)
				if ge._ziel != Vector2.INF: setze(ge._ziel, Vector2(0, -1), 0.0)
				elif ka == 1: p.st.speed = 9.0; p.st.clutch = 1.0 if t % 240 < 120 else 0.0; p.st.throttle = 1.0; p.st.rpm = 7000.0; p.st.stoppie = t % 240 > 200 and float(p.p.get("schnalz", 1.0)) <= 0.0; p.st.wheelie = t % 240 in range(122, 140) and float(k.hebt) >= .30 and float(p.p.get("schnalz", 1.0)) > 0.0
				else: n += JE_MINUTE / 60.0 * DT; if n >= 170.0: ev.stunt.emit("stoppie", 170, "x"); n -= 170.0
				takt()
			ok("%s: Kapitel %d mit Serie" % [bk, ka + 1], m.kapitel() == ka + 1, "%d s, laengster Schritt %d s" % [int(t * DT), int(lang)]); st_neu(); p.st.stoppie = false; p.st.elektro = false; if m.current.size(): m.abort()
	# Der Sperrsatz nennt Teile: Wer genau die einbaut, muss danach auch duerfen (in 0.2.1 stand dort erst eine Sackgasse). Auch, wenn man schon einen Teil davon hat
	for bk: String in mopeds:
		if bk in ["eride", "rocks"]: continue                                                          # der E Ride hebt ab Werk, das Auto nie
		var fehler := []; var satz := ""; for id: String in ["w_30", "w_100", "w_burger", "w_300", "w_1000"]:
			for schon in [0, 2]:
				neu(8); frei_alle(); var c: Dictionary = g.stock_config(bk); g.state.current = bk; g.state.bikes[bk] = c; var teile: Array = K.teile_bis(c, K.M[id].kraft); if bk in ["beta", "jet", "fantic"]: c.parts.drossel = {beta = "bt_dro_offen", jet = "jt_dro_offen", fantic = "fa_dro_offen"}[bk]          # gedrosselt sagt die Mission zuerst nur: Drossel raus
				for x: String in teile.slice(0, schon): c.parts[g.part(x).slot] = x
				koennen(); p.set("p", load("res://scripts/bike/engine.gd").params(c)); var grund: String = m.grund(id); if grund != "": satz = grund
				for x: String in teile:
					if not bk in g.part(x).fits: fehler.append("%s: %s passt nicht" % [id, x])
					if c.parts[g.part(x).slot] == x: continue
					if not ("" + str(g.part(x).name)) in grund: fehler.append("%s: %s nicht genannt" % [id, x])
					c.parts[g.part(x).slot] = x
				koennen(); p.set("p", load("res://scripts/bike/engine.gd").params(c)); if teile.is_empty() or not m.offen(id): fehler.append("%s bleibt zu mit %s (hebt %.2f): %s" % [id, teile, m.kann().hebt, m.grund(id)])
		ok("%s: mit den genannten Teilen geht jede Wheelie-Mission auf" % bk, fehler.is_empty(), satz if fehler.is_empty() else str(fehler.slice(0, 4)))
	ok("mit Serie geht der Grossteil: zu sind nur Wheelie und Topspeed", sperre.values().all(func(n: int) -> bool: return n <= 8), str(sperre))
## Kapitel 6 mit und ohne die Nachricht von Unbekannt: Wer den Schuppen selbst gefunden hat, darf nichts von einer Nachricht hoeren
## Seit 27.12. steht das Ziel genau vor dem Tor und gilt erst dort (r 4,5 statt 15 m). Vorher zaehlte das Hupen 7 m daneben, "Komm rein" hiess es, aber das Tor blieb zu
func t_schuppen() -> void:
	var j: Node = load("res://scripts/jobs/jobs.gd").new(); j.set_physics_process(false); root.add_child(j); j.build(null)
	for selbst: bool in [false, true]:
		neu(5); g.state.money = 600; j._pruefe_stand(); frei_alle(); var s: Object = j.spaet; if selbst: s.entdecken()
		var wie := "Schuppen selbst gefunden: " if selbst else "Schuppen noch unbekannt: "; var q: Dictionary = m.geschichte.liste()[5]; ok(wie + "Karte", q.offen and ("Nachricht" in q.text) != selbst, q.text)
		m._pause = 0.0; toasts.clear(); gesagt.clear(); ok(wie + "startet", m.start("kap5")); var h := str(m.current.hinweis); var t := 0
		while m.geschichte.laeuft() and t < 30 * 90: t += 1; setze(Vector2(514.15, -1225.24), Vector2(0, -1), 0.0); p.st.horn = t % 20 < 6; takt()
		var kam := toasts.any(func(x: Array) -> bool: return "Unbekannt" in str(x[0])); ok(wie + "Texte passen", m.kapitel() == 6 and s.entdeckt() and kam != selbst and gesagt.size() == 1 and ("Nachricht" in str(gesagt[0][1])) != selbst, "%s / %s" % [h, str(gesagt[0][1]) if gesagt.size() else "-"]); st_neu()
	j.free()
## Haelt einen die Streife mitten in einer Mission an, steht die Uhr
class Welt extends Node3D:
	var sys := {}
class Streife extends Node:
	var zustand := "ruhe"
	func aktiv() -> bool: return zustand != "ruhe"
func t_kontrolle() -> void:
	var alt: Node3D = m.world; var w := Welt.new(); var le := Node.new(); var po := Streife.new(); po.name = "Polizei"; le.add_child(po); w.add_child(le); w.sys.life = le; root.add_child(w); po.owner = null; m.world = w; ok("Streife gefunden", m.polizei() == po)
	for id: String in ["t_58", "x_sanft", "r_altstadt", "z_altstadt"]:
		neu(); mission(id); while m.lauf.t < .5: takt()
		po.zustand = "kontrolle"; var t0: float = m.lauf.t; var g0: float = m.lauf.gegner[0].s if m.lauf.gegner.size() else 0.0; takt(300); ok(id + ": in der Kontrolle steht die Uhr", absf(m.lauf.t - t0) < .05 and "Uhr steht" in str(m.current.hinweis) and (m.lauf.gegner.is_empty() or m.lauf.gegner[0].s == g0), "%.2f s, %s" % [m.lauf.t - t0, m.current.hinweis])
		po.zustand = "ruhe"; takt(60); ok(id + ": danach laeuft sie weiter", m.lauf.t > t0 + 1.5 and not "Uhr steht" in str(m.current.hinweis)); m.abort()
	m.world = alt; w.free()
func st_neu() -> void: p.st.horn = false; p.st.wheelie = false; p.st.clutch = 0.0

func t_hud() -> void:                                                                              ## Die Minikarte kuerzt ihre Linie: der Kurs selbst muss heil bleiben
	var frisst := func(d: Dictionary) -> void: if d.get("strecke") is PackedVector2Array: var w: PackedVector2Array = d.strecke; while w.size() > 2: w.remove_at(0)
	ev.mission_started.connect(frisst); ev.mission_updated.connect(frisst); var vor: int = m.Kurse.strecke("altstadt").pts.size(); mission("z_altstadt"); takt(90)
	ok("Kurs bleibt heil, auch wenn das HUD seine Linie kuerzt", m.Kurse.strecke("altstadt").pts.size() == vor and vor > 400, str(vor)); m.abort(); ev.mission_started.disconnect(frisst); ev.mission_updated.disconnect(frisst)
func t_neues_spiel() -> void:                                                                      ## main.gd ruft start_story() im selben Bild, in dem das Menue zugeht
	neu(0); g.in_menu = true; takt(3); g.state = g.new_state(); g.in_menu = false; m.start_story(); takt(5); ok("Neues Spiel: freie Fahrt", m.current.is_empty()); ok("Kapitel 1 geht sofort", m.start("kap0")); takt(5); ok("und bleibt an", m.current.get("id", "") == "kap0"); m.abort()
	g.in_menu = true; takt(3); g.in_menu = false; g.state = g.new_state(); frei_alle(); m.fach("geschichte").kap = 8; ok("Start direkt nach dem Laden", m.start("w_30")); takt(5); ok("laeuft weiter", m.lauf != null and m.current.get("id", "") == "w_30" or m.current.get("typ", "") == "anfahrt"); m.abort()
func t_ui() -> void:                                                                               ## nur mit --ui: ganze Fahrt, waehrend HUD und Minikarte wirklich mitlaufen
	if not args.has("ui"): return
	for id: String in ["z_altstadt", "r_altstadt", "z_wanne"]:
		neu(); mission(id); while m.lauf and m.lauf.t < 0.0: takt()
		var s: Dictionary = m.lauf._s; var pts: PackedVector2Array = s.pts; var n0 := pts.size(); var i := float(m.Kurse.VORLAUF - 1); var c := 0; var h := get_first_node_in_group("hud"); var linie := 0
		while i < pts.size() - 1.01 and ende.is_empty(): i += 14.0 * DT / 2.0; var k := mini(int(i), pts.size() - 2); setze(pts[k].lerp(pts[k + 1], i - k), (pts[k + 1] - pts[k]).normalized(), 14.0); takt(); c += 1; linie = maxi(linie, h.mini.weg.size()); if c % 2 == 0: await process_frame
		ok(id + " mit laufendem HUD", ende.size() == 1 and ende[0][1] and pts.size() == n0 and linie > 100, "Linie %d Punkte, Kurs %d von %d" % [linie, pts.size(), n0])
## Seit 0.2.1 liegt nichts Schwebendes mehr in der Welt. Wer die Kerzen von frueher hatte, behaelt seine Schalter
func t_kerzen() -> void:
	ok("Nichts zu finden", m.get("kerzen") == null and not ResourceLoader.exists("res://scripts/missions/kerzen.gd")); m.fach("kerzen").ids = range(12); var l: Array = m.chaos_liste(); ok("Alte Funde zaehlen weiter", l.filter(func(c: Dictionary) -> bool: return c.frei).size() == 2, str(l.map(func(c: Dictionary) -> String: return c.id + ("+" if c.frei else "-"))))
	for d: Dictionary in m.karte(): if "erze" in str(d.name): ok("Keine Kerze auf der Karte", false, d.name)
	var alles := root.find_children("*", "Label3D", true, false) + root.find_children("*", "GPUParticles3D", true, false); ok("Keine schwebenden Namen", alles.is_empty(), str(alles.size()))
func t_chaos() -> void:
	ok("gesperrt ohne Kerzen", not m.chaos("mond", true)); m.fach("chaos").alle = true; ok("geht an", m.chaos("mond", true) and m.chaos("kraft", true)); p.st.throttle = 1.0; p.st.contact_r = true; takt(30); ok("Mond hebt, Kraft schiebt", p.schub.y > 5.0 and Vector2(p.schub.x, p.schub.z).length() > 3.0, str(p.schub)); frei_alle(); p.schub = Vector3.ZERO; mission("w_30"); takt(30); ok("in Missionen aus", p.schub == Vector3.ZERO); m.abort(); ok("unbekannt", not m.chaos("quatsch", true))
func t_laden() -> void:
	mission("z_altstadt"); var alt: Dictionary = JSON.parse_string(JSON.stringify(g.state)); g.state = alt; takt(3); ok("Spielstandwechsel bricht ab", m.current.is_empty() and m.lauf == null); g.state.missions = "kaputt"; ok("kaputter Stand", m.kapitel() == 0 and m.list().size() > 28); g.in_menu = true; takt(2); g.in_menu = false; takt(2); ok("Menue und zurueck", m.current.is_empty())
