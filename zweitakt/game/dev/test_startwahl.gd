extends SceneTree
## Pruefstand fuer die Startmoped-Wahl (ohne Grafik). Aufruf: cd game && godot --headless --path . --script res://dev/test_startwahl.gd [-- --laut]
## Bilder: tools/run.sh 1920x1080 --script res://dev/test_startwahl.gd -- --bilder=/pfad/ [--moped=beta,s51@1280x720,habicht@1280x720@alt]
## Neues Spiel mit jedem Moped, Spielstand aus 0.1, Beitreten ohne Spielstand, Tasten, Pad, Maus, Anmeldung, Verkaufssperre, Geschichte. Rueckgabewert = Zahl der Fehler.
const Z := preload("res://scripts/ui/zeichnen.gd")
var b: RefCounted; var g: Node; var fails := 0; var checks := 0; var laut := false; var neu := []; var weiter := []; var netz := []
func _initialize() -> void: _run.call_deferred()
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	if not c or laut: print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func taste(k: Key) -> void:
	for an in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = an; Input.parse_input_event(e); await process_frame
	await process_frame
func stick(x: float) -> void: var e := InputEventJoypadMotion.new(); e.axis = JOY_AXIS_LEFT_X; e.axis_value = x; Input.parse_input_event(e); await process_frame; await process_frame
func _da(s: Control) -> void:
	for i in 400:
		if s._steht == s.id: return
		await b.warte(.05)
func _run() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	laut = a.has("laut"); b = load("res://dev/ui_buehne.gd").new(self); g = b.g; b.stelle(-104, 690); await b.bilder(3)
	b.ui.start_new.connect(func(w := {}) -> void: neu.append(w); g.start_new(w)); b.ui.continue_game.connect(func() -> void: weiter.append(1)); b.ui.start_multiplayer.connect(func(m: String, c: String, _n: String) -> void: netz.append([m, c]))
	if a.has("geld"): root.get_node("Events").money_changed.connect(func(n: int, d: int) -> void: print("GELD ", n, " ", d); print_stack())
	if a.has("bilder"): await _bilder(a); b.zurueck(); quit(); return
	await _neues(); await _alt(); await _beitritt(); _recht(); _geschichte(); await _bedienung()
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func _menue() -> Control: b.ui.im_spiel = false; b.ui.show_menu(); await b.warte(.35); return b.ui.oberster()
func _ids() -> Array: return load("res://scripts/ui/startwahl.gd").mopeds().map(func(q: Array) -> String: return q[0])
func _neues() -> void:
	print("== Neues Spiel mit jedem Moped"); var ids := _ids(); ok("Alle Mopeds aus dem Katalog mit Modell sind dabei", ids.size() == load("res://scripts/ui/dealer.gd").sortiment().size(), str(ids))
	for i in ids.size():
		g.leer(); g.settings.hilfe_gefragt = i != 1; var m := await _menue(); ok("Ohne Spielstand kein Weiterspielen", not g.has_save()); neu.clear(); m._neu(); await b.warte(.3); var s: Control = b.ui.oberster(); ok("Frage kommt", s.name == "startwahl")
		for k in i: await taste(KEY_RIGHT)
		ok("Pfeil rechts blaettert", s.id == ids[i], s.id); await _da(s); ok("Moped steht auf der Buehne", s.raum._id == ids[i], s.raum._id); await taste(KEY_ENTER); await b.warte(.35)
		if i == 1: ok("Allererstes Spiel: danach die Fahrhilfe", b.ui.offen("fahrhilfe") and neu.is_empty()); await taste(KEY_ESCAPE); await b.warte(.3); ok("Zurueck: wieder die Wahl", b.ui.oberster() == s and not g.has_save()); await taste(KEY_ENTER); await b.warte(.35); await taste(KEY_ENTER)
		for k in 40: if neu.is_empty(): await b.warte(.05)
		ok("Signal traegt das Moped", neu == [{moped = ids[i]}], str(neu)); var st: Dictionary = g.state; ok("Genau dieses Moped, 150 €", st.current == ids[i] and st.bikes.keys() == [ids[i]] and st.owned.keys() == [ids[i]] and int(st.money) == 150 and st.start.moped == ids[i] and not st.start.alt and st.bikes[ids[i]].original == "", str(st.bikes.keys()))
		var z: Dictionary = load("res://scripts/law/zulassung.gd").status(ids[i]); ok(ids[i] + " ist angemeldet und legal", bool(z.get("legal", false)), str(z).left(300))
		b.p.setup(g.config()); await b.warte(.2)
		var j: Dictionary = g._heile(JSON.parse_string(JSON.stringify(st))); ok("Speichern und Laden aendert nichts", _gleich(j.start, st.start) and _gleich(j.bikes, st.bikes) and not g.start_fehlt()); b.ui.start_game(); await b.warte(.4)
static func _gleich(x: Variant, y: Variant) -> bool: return JSON.parse_string(JSON.stringify(x)) == JSON.parse_string(JSON.stringify(y))
func _stand01() -> void:
	g.state = g._heile({version = 1, money = 1234, current = "s50", km = 77.5, hour = 14.0, weather = "klar", pos = [40.0, 900.0, .3], found = [1, 2], missions = {geschichte = {kap = 4}}, stats = {wheelie_m = 9.0}, bikes = {s51 = {bike = "s51", parts = {zylinder = "zyl_70"}, colors = {lack = "#112233"}}, s50 = g.stock_config("s50")}, owned = {s51 = {zyl_70 = 1}, s50 = {}}, passenger = true})
## Geld darf dabei steigen: economy.gd zahlt auf der Buehne nebenbei erreichte Ziele aus
func _alt() -> void:
	print("== Spielstand aus 0.1"); g.settings.hilfe_gefragt = true
	for wahl: String in ["schwalbe", "s51"]:
		_stand01(); var vor: Dictionary = g.state.duplicate(true); var m := await _menue(); weiter.clear(); ok("Noch nicht gefragt", g.start_fehlt()); m._los("continue_game"); await b.warte(.3); var s: Control = b.ui.oberster(); ok("Frage kommt beim Weiterspielen", s.name == "startwahl"); ok("Zuerst steht das eigene Moped da", s.id == "s50", s.id)
		await taste(KEY_ESCAPE); await b.warte(.3); ok("Zurueck laesst alles, wie es war", b.ui.oberster() == m and not g.state.has("start") and g.state.bikes.keys() == vor.bikes.keys() and g.state.money >= vor.money); m._los("continue_game"); await b.warte(.3); s = b.ui.oberster(); s._reiter.setze(_ids().find(wahl)); await _da(s); s._ja.pressed.emit()
		for k in 40: if weiter.is_empty(): await b.warte(.05)
		var st: Dictionary = g.state; ok("Es geht weiter", weiter.size() == 1); ok("Moped ist da: " + wahl, st.bikes.has(wahl) and st.start.moped == wahl and st.start.alt and st.bikes[wahl].original == "", str(st.bikes.keys())); ok("Anzahl stimmt", st.bikes.size() == (3 if wahl == "schwalbe" else 2))
		ok("Nichts verloren", int(st.money) >= 1234 and st.current == "s50" and st.km == 77.5 and st.bikes.s51.parts.zylinder == "zyl_70" and st.bikes.s51.colors.lack == "#112233" and st.owned.s51.has("zyl_70") and int(st.missions.geschichte.kap) == 4 and st.found.size() == 2 and _gleich(st.pos, vor.pos), str([st.money, st.current, st.km, st.bikes.s51.parts.zylinder, st.bikes.s51.colors, st.owned, st.missions.get("geschichte"), st.found, st.pos])); var n: int = st.bikes.size(); ok("Nie zweimal", not g.start_dazu("star") and st.bikes.size() == n and not g.start_fehlt())
		m = await _menue(); weiter.clear(); m._los("continue_game"); for k in 40: if weiter.is_empty(): await b.warte(.05)
		ok("Beim naechsten Mal keine Frage", weiter.size() == 1 and not b.ui.offen("startwahl")); b.ui.start_game(); await b.warte(.4)
	_stand01(); g.state.start = "kaputt"; g._heile(g.state); ok("Kaputtes Feld wird heil", g.state.start.moped == "s50")
	_stand01(); g.start_dazu("schwalbe"); g.state.current = "s51"; var mk: Object = b.j.markt; ok("Startmoped nimmt kein Haendler", not mk.sell_bike("schwalbe") and g.state.bikes.has("schwalbe"), str(mk.meldung)); ok("Andere schon", mk.sell_bike("s50") and not g.state.bikes.has("s50"))
func _beitritt() -> void:
	print("== Beitreten ohne Spielstand"); var n: Node = load("res://scripts/net/net.gd").new(); root.add_child(n)
	for fall: String in ["ohne", "alt"]:
		if fall == "ohne": g.leer()
		else: _stand01()
		await _menue(); netz.clear(); b.ui.open_lobby(); await b.warte(.3); var l: Control = b.ui.oberster();
		l._join("K7M2-PX4Q"); await b.warte(.3); var s: Control = b.ui.oberster(); ok("Frage kommt beim Beitreten (%s)" % fall, s.name == "startwahl" and netz.is_empty()); await taste(KEY_ESCAPE); await b.warte(.3); ok("Zurueck in die Lobby, nichts blockiert", b.ui.oberster() == l and not l._warte and g.start_fehlt())
		l._join("K7M2-PX4Q"); await b.warte(.3); s = b.ui.oberster(); s._reiter.setze(_ids().find("star")); await _da(s); s._ja.pressed.emit(); for k in 60: if netz.is_empty(): await b.warte(.05)
		ok("Danach wird beigetreten (%s)" % fall, netz == [["join", "K7M2-PX4Q"]], str(netz)); ok("Mit dem gewaehlten Moped (%s)" % fall, g.has_save() and g.state.start.moped == "star" and g.state.bikes.has("star") and (fall == "alt" or g.state.current == "star")); b.ui.start_game(); await b.warte(.4)
	n.queue_free()
func _recht() -> void:
	print("== Anmeldung und Preise"); var Zu: Script = load("res://scripts/law/zulassung.gd"); var D: Script = load("res://scripts/ui/dealer.gd"); g.start_new({moped = "schwalbe"}); g.state.bikes.s51 = g.stock_config("s51"); g.state.owned.s51 = {}
	ok("Gekaufte S51 ist nicht geschenkt angemeldet", str(Zu.daten("s51").art) == "keine"); g.start_new({moped = "schwalbe"}); ok("Eine S51 kostet Geld, wenn man mit etwas anderem anfaengt", D.preis("s51") > 500, str(D.preis("s51"))); g.start_new(); ok("Ohne Wahl: S51 wie immer", g.state.current == "s51" and not g.start_fehlt() and g.ist_original("s51")); g.start_new({moped = "gibtsnicht"}); ok("Unbekannte Wahl: S51", g.state.current == "s51")
func _geschichte() -> void:
	print("== Geschichte"); var Ge: Script = load("res://scripts/missions/geschichte.gd"); var h: Node = Ge.new(); var m := MissTaste.new(); h.m = m; h._p = b.p
	for strom in [false, true]:
		if strom and b.p.st.get("elektro") == null: continue
		if strom: b.p.st.elektro = true
		for k in 8: if k != 5 or true: var l: Array = h.call("_kap%d" % k); ok("Kapitel %d%s" % [k + 1, " mit Strom" if strom else ""], l.size() > 1 and l.all(func(s: Dictionary) -> bool: return s.has("h")))
		if strom: ok("Mit Strom wird nicht vom Schalten geredet", not h._kap0().any(func(s: Dictionary) -> bool: return "utomatik" in str(s.h) or "drücken: Automatik" in str(s.h))); b.p.st.elektro = false
	h.free(); m.free()
class MissTaste extends Node: func taste(a: String) -> String: return a
func _bedienung() -> void:
	print("== Tasten, Pad, Maus"); g.leer(); g.settings.hilfe_gefragt = true
	for q: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3440, 1440)]:
		root.size = q; var m := await _menue(); m._neu(); await b.warte(.5); var s: Control = b.ui.oberster(); var n: int = s._l.size(); var bild := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		for i in n:
			s._reiter.setze(i); await b.bilder(3); var l := []; _blaetter(s, l); for c: Control in l:
				var r := c.get_global_rect(); ok("%s liegt im Bild %s: %s" % [q, s.id, c.get("text")], bild.grow(1).encloses(r), str(r)); if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: ok("%s Text passt %s: %s" % [q, s.id, c.text], c.get_line_count() * c.get_line_height() <= r.size.y + 4, "%d Zeilen in %s" % [c.get_line_count(), r.size])
				for d: Control in l: if d != c: var x := r.grow(-1).intersection(d.get_global_rect().grow(-1)); ok("%s ueberlappt %s: %s | %s" % [q, s.id, c.get("text"), d.get("text")], x.size.x <= 2 or x.size.y <= 2, str(x))
		s._reiter.setze(0); await taste(KEY_LEFT); ok("Links herum", s.id == s._l[n - 1][0], s.id); await taste(KEY_D); ok("D blaettert", s.id == s._l[0][0], s.id); await taste(KEY_E); ok("E blaettert", s.id == s._l[1][0], s.id)
		await stick(.7); await stick(.9); await stick(1.0); ok("Stick: ein Schritt je Ausschlag", s.id == s._l[2][0], s.id); await stick(0.0); await stick(-.8); await stick(0.0); ok("Stick zurueck", s.id == s._l[1][0], s.id); ok("Knopf behaelt den Fokus", root.gui_get_focus_owner() == s._ja, str(root.gui_get_focus_owner()))
		b.ui.zurueck(); await b.warte(.3); b.ui.schliesse_alle(); await b.warte(.3)
func _blaetter(n: Node, l: Array) -> void:
	for c in n.get_children():
		if not c is Control or not c.is_visible_in_tree(): continue
		if c is Button or c is Label and c.text != "" and c.modulate.a > .01 or c.get("namen") is Array or c.has_method("neu"): l.append(c)
		else: _blaetter(c, l)
func _bilder(a: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(a.bilder); g.settings.preset = a.get("stufe", "mittel"); g.leer()
	for q: String in str(a.moped).split(",") if a.has("moped") else PackedStringArray(_ids()):          # beta, beta@1280x720, beta@1280x720@alt (Spielstand aus 0.1)
		var t := q.split("@"); var alt := t.has("alt"); var w := "%dx%d" % [root.size.x, root.size.y] if t.size() < 2 or t[1] == "alt" else t[1]; var k := w.split("x"); root.size = Vector2i(int(k[0]), int(k[1]))
		if alt: _stand01()
		else: g.leer()
		if b.ui.offen(): b.ui.schliesse_alle(); await b.warte(.3)
		b.ui.im_spiel = false; b.ui.show_menu(); await b.warte(.4); b.ui.oeffne("startwahl", {weiter = "continue_game" if alt else "start_new"}); var s: Control = b.ui.oberster()
		s._reiter.setze(_ids().find(t[0])); await _da(s); await b.warte(1.0); s.raum.schau._setze(1.0); s.raum.schau._versatz = s.raum.versatz; await b.bilder(6); await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s_%s%s.png" % [a.bilder, w, t[0], "_alt" if alt else ""]); print("Bild ", q)
