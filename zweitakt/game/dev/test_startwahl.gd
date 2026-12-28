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
		OS.delay_msec(5); await b.warte(.05)          # das Modell laedt im Hintergrund, auf einem vollen Rechner dauert das
func _run() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	laut = a.has("laut"); b = load("res://dev/ui_buehne.gd").new(self); g = b.g; b.stelle(-104, 690); await b.bilder(3)
	b.ui.start_new.connect(func(w := {}) -> void: neu.append(w); g.start_new(w)); b.ui.continue_game.connect(func() -> void: weiter.append(1)); b.ui.start_multiplayer.connect(func(m: String, c: String, _n: String) -> void: netz.append([m, c]))
	if a.has("geld"): root.get_node("Events").money_changed.connect(func(n: int, d: int) -> void: print("GELD ", n, " ", d); print_stack())
	if a.has("bilder"): await _bilder(a); b.zurueck(); quit(); return
	await _neues(); await _alt(); await _angebot(); await _beitritt(); _recht(); _geschichte(); await _bedienung()
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func _menue() -> Control: b.ui.im_spiel = false; b.ui.show_menu(); await b.warte(.35); return b.ui.oberster()
func _ids() -> Array: return load("res://scripts/ui/startwahl.gd").mopeds().map(func(q: Array) -> String: return q[0])
func _neues() -> void:
	print("== Neues Spiel mit jedem Moped"); var ids := _ids(); ok("Alle Mopeds aus dem Katalog mit Modell sind dabei", ids.size() == load("res://scripts/ui/dealer.gd").sortiment().filter(func(i: String) -> bool: return i != "rocks").size() and not "rocks" in ids, str(ids))          # der Rocks ist ein Auto fuer 8000 Euro, den gibt es nur beim Haendler
	for i in ids.size():
		g.leer(); g.settings.hilfe_gefragt = i != 1; var m := await _menue(); ok("Ohne Spielstand kein Weiterspielen", not g.has_save()); neu.clear(); m._neu(); await b.warte(.3); var s: Control = b.ui.oberster(); ok("Frage kommt", s.name == "startwahl")
		for k in i: await taste(KEY_RIGHT)
		ok("Pfeil rechts blaettert", s.id == ids[i], s.id); await _da(s); ok("Moped steht auf der Buehne", s.raum._id == ids[i], s.raum._id); await taste(KEY_ENTER); await b.warte(.35)
		if i == 1: ok("Allererstes Spiel: danach die Fahrhilfe", b.ui.offen("fahrhilfe") and neu.is_empty()); await taste(KEY_ESCAPE); await b.warte(.3); ok("Zurueck: wieder die Wahl", b.ui.oberster() == s and not g.has_save()); await taste(KEY_ENTER); await b.warte(.35); await taste(KEY_ENTER)
		for k in 40: if neu.is_empty(): await b.warte(.05)
		ok("Signal traegt das Moped", neu == [{moped = ids[i]}], str(neu)); var st: Dictionary = g.state; ok("Genau dieses Moped, 20 €", st.current == ids[i] and st.bikes.keys() == [ids[i]] and st.owned.keys() == [ids[i]] and int(st.money) == 20 and st.start.moped == ids[i] and not st.start.alt and st.bikes[ids[i]].original == "", str(st.bikes.keys()))
		var z: Dictionary = load("res://scripts/law/zulassung.gd").status(ids[i])
		if ids[i] in g.ANGEBOT: _umgebaut(ids[i], z)                  # Jetforce und Ninja stehen da wie die echten: umgebaut (Vorgabe 0.2.2, Teil I und J)
		else: ok(ids[i] + " ist angemeldet und legal", bool(z.get("legal", false)), str(z).left(300))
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
## Angemeldet ja, aber mit den Umbauten nicht erlaubt, und der Grund steht da. Mit Serienteilen ist es sofort legal
func _umgebaut(id: String, z: Dictionary) -> void:
	ok(id + " ist angemeldet, so umgebaut aber nicht erlaubt", str(z.art) != "" and int(z.tage) > 0 and not bool(z.legal) and not (z.gruende as Array).is_empty(), str(z).left(300))
	var c: Dictionary = g.state.bikes[id]; var alt: Dictionary = c.parts; c.parts = (g.catalog.bikes[id].stock as Dictionary).duplicate(); z = load("res://scripts/law/zulassung.gd").status(id); ok(id + " ist mit Serienteilen legal", bool(z.legal), str(z).left(300)); c.parts = alt
## Update 0.2.2: Spielstand aus 0.2.1 (Startmoped steht schon fest). Genau eine Frage, genau eins geschenkt, alles andere bleibt
func _stand021() -> void: g.start_new({moped = "s50"}); g.state.erase("angebot_022"); g.state.erase("angebot_025"); g.state.money = 777; g.state.bikes.s50.parts.zylinder = "zyl_60"; g.state.owned.s50 = {zyl_60 = true}; g.settings.hilfe_gefragt = true; g.save()
func _angebot() -> void:
	print("== Einmaliges Angebot fuer Spielstaende aus 0.2.1"); _stand021(); var neue: Array = g.angebot_liste(); ok("Aus 0.2.1 fehlen drei", neue == ["jet", "ninja", "r125"], str(neue))      # haengt am Spielstand: erst laden, dann fragen
	g.start_new({moped = "s51"}); ok("Neues Spiel: keine Frage", g.angebot().is_empty())
	for fall: String in ["jet", "ninja", "r125", "keins"]:
		_stand021(); var vor: Dictionary = g.state.duplicate(true); ok("Das Angebot steht aus", g.angebot() == neue, str(g.angebot())); var m := await _menue(); weiter.clear(); m._los("continue_game"); await b.warte(.3); var s: Control = b.ui.oberster()
		ok("Frage kommt (%s)" % fall, s.name == "startwahl" and s._keins.visible and s._l.map(func(q: Array) -> String: return q[0]) == neue, str(s.name))
		await taste(KEY_ESCAPE); await b.warte(.3); ok("Zurueck aendert nichts, die Frage bleibt offen", b.ui.oberster().name == "menue" and g.angebot() == neue and g.state.bikes.size() == 1); m._los("continue_game"); await b.warte(.3); s = b.ui.oberster()
		if fall == "keins": s._keins.pressed.emit()
		else:
			while s.id != fall: await taste(KEY_RIGHT)
			await _da(s); ok("Es steht so da, wie man es bekommt (%s)" % fall, s.raum._id == fall and s._cfg().parts == g.start_config(fall).parts); await taste(KEY_ENTER)
		for k in 40: if weiter.is_empty(): await b.warte(.05)
		var soll: Array = ["s50"] if fall == "keins" else ["s50", fall]; ok("Genau das kam dazu (%s)" % fall, weiter.size() == 1 and g.state.bikes.keys() == soll, str(g.state.bikes.keys()))
		# 827: Zwei Mopeds sind der Meilenstein "Zweitmoped", dafuer gibt es wie bei jedem anderen zweiten Moped 50 Euro
		ok("Alles andere bleibt (%s)" % fall, int(g.state.money) in ([777] if fall == "keins" else [777, 827]) and g.state.current == "s50" and g.state.bikes.s50.parts == vor.bikes.s50.parts and g.state.owned.s50 == vor.owned.s50 and g.state.start == vor.start, "Geld %s, jetzt %s, Teile gleich %s, Lager %s statt %s, Start %s statt %s" % [g.state.money, g.state.current, g.state.bikes.s50.parts == vor.bikes.s50.parts, g.state.owned.s50, vor.owned.s50, g.state.start, vor.start])
		if fall != "keins": ok("Es ist meins und angemeldet (%s)" % fall, g.ist_original(fall) and g.original_von(fall) != "" and int(load("res://scripts/law/zulassung.gd").status(fall).tage) > 0 and not b.j.markt.sell_bike(fall))
		g._heile(g.state); ok("Danach nie wieder (%s)" % fall, g.angebot().is_empty() and not g.angebot_nehmen("jet") and g.state.bikes.keys() == soll)
		b.ui.start_game(); await b.warte(.4); m = await _menue(); weiter.clear(); m._los("continue_game"); for k in 40: if weiter.is_empty(): await b.warte(.05)
		ok("Naechster Start: keine Frage (%s)" % fall, weiter.size() == 1 and not b.ui.offen("startwahl")); b.ui.start_game(); await b.warte(.4)
	_stand01(); g.start_dazu("star"); ok("Stand aus 0.1 wird nur einmal gefragt", g.angebot().is_empty())
	_stand021(); g.state.bikes.ninja = g.stock_config("ninja"); ok("Was man schon hat, wird nicht angeboten", g.angebot() == ["jet", "r125"], str(g.angebot()))
	_stand021(); g.state.angebot_022 = true; ok("Wer bei 0.2.2 schon geantwortet hat, wird nur noch nach der R125 gefragt", g.angebot() == ["r125"], str(g.angebot())); ok("und bekommt sie", g.angebot_nehmen("r125") and g.state.bikes.has("r125") and g.angebot().is_empty() and int(g.state.money) in [777, 827])
	var hd: Script = load("res://scripts/ui/dealer.gd"); g.start_new({moped = "s51"}); g.state.money = 99999; ok("Alleine stehen beide beim Haendler", neue.all(func(x: String) -> bool: return x in hd.sortiment()))
	g.setze_runde({traffic = .3}, true); ok("Im Mehrspieler nicht", neue.all(func(x: String) -> bool: return not x in hd.sortiment()) and "beta" in hd.sortiment()); ok("Auch nicht hintenherum", not b.eco.moped_kaufen("jet") and not g.state.bikes.has("jet") and int(g.state.money) == 99999)
	g.setze_runde({}); ok("Alleine geht der Kauf", b.eco.moped_kaufen("jet") and g.state.bikes.jet.parts.zylinder == "jt_zyl_stock", str(g.state.bikes.keys()))
func _beitritt() -> void:
	print("== Beitreten ohne Spielstand"); var n: Node = load("res://dev/net_fern.gd").new(); root.add_child(n)          # seit 0.2.1 verbindet schon die Lobby: Der Gastgeber dahinter ist hier nachgestellt, geprueft wird nur die Wahl davor
	for fall: String in ["ohne", "alt"]:
		if fall == "ohne": g.leer()
		else: _stand01()
		load("res://scripts/bike/figur_daten.gd").nimm({}); load("res://scripts/shop/zuhause.gd").setze(int(load("res://scripts/shop/zuhause.gd").liste()[0][0]))          # Charakter und Haus kommen seit 0.2.3 davor (dev/test_zuhause.gd)
		await _menue(); netz.clear(); b.ui.open_lobby(); await b.warte(.3); var l: Control = b.ui.oberster();
		l._join("K7M2-PX4Q"); await b.warte(.3); var s: Control = b.ui.oberster(); ok("Frage kommt beim Beitreten (%s)" % fall, s.name == "startwahl" and netz.is_empty()); await taste(KEY_ESCAPE); await b.warte(.3); ok("Zurueck in die Lobby, nichts blockiert", b.ui.oberster() == l and not l._warte and g.start_fehlt())
		l._join("K7M2-PX4Q"); await b.warte(.3); s = b.ui.oberster(); s._reiter.setze(_ids().find("star")); await _da(s); s._ja.pressed.emit(); for k in 60: if netz.is_empty(): await b.warte(.05)
		ok("Danach wird beigetreten (%s)" % fall, netz == [["join", "K7M2-PX4Q"]], str(netz)); ok("Mit dem gewaehlten Moped (%s)" % fall, g.has_save() and g.state.start.moped == "star" and g.state.bikes.has("star") and (fall == "alt" or g.state.current == "star")); n.online = false; b.ui.start_game(); await b.warte(.4)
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
	DirAccess.make_dir_recursive_absolute(a.bilder); g.settings.preset = a.get("stufe", "mittel"); g.leer(); root.scaling_3d_scale = float(a.get("skala3d", "1"))          # --stufe=niedrig --skala3d=.5: grob, aber auf einem vollen Rechner in Minuten fertig
	for q: String in str(a.moped).split(",") if a.has("moped") else PackedStringArray(_ids()):          # beta, beta@1280x720, beta@1280x720@alt (Spielstand aus 0.1)
		var t := q.split("@"); var alt := t.has("alt"); var w := "%dx%d" % [root.size.x, root.size.y] if t.size() < 2 or t[1] == "alt" else t[1]; var k := w.split("x"); root.size = Vector2i(int(k[0]), int(k[1]))
		if alt: _stand01()
		else: g.leer()
		if b.ui.offen(): b.ui.schliesse_alle(); await b.warte(.3)
		b.ui.im_spiel = false; b.ui.show_menu(); await b.warte(.4); b.ui.oeffne("startwahl", {weiter = "continue_game" if alt else "start_new"}); var s: Control = b.ui.oberster()
		s._reiter.setze(_ids().find(t[0])); await _da(s); await b.warte(1.0); s.raum.schau._setze(1.0); s.raum.schau._versatz = s.raum.versatz; await b.bilder(6); await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s_%s%s.png" % [a.bilder, w, t[0], "_alt" if alt else ""]); print("Bild ", q)
