extends "res://scripts/ui/schirm.gd"
## MEHRSPIELER: ein Klick genuegt. Links "Runde aufmachen", rechts "Beitreten" mit sechs Kaestchen, darunter die Freunde und Runden im selben WLAN.
##   ui.open_lobby()   ·   ui.oeffne("lobby", {reiter = 0 | 1})  laufende Runde (Pause)   ·   ui.oeffne("lobby", {code = "K7QM3X"})  gleich beitreten (Link, Startparameter --beitreten=)
## SEITEN (seite): "" Anfang · "mehr" Unsichtbar, Freunde loeschen, Adresse von Hand · "verbinden" drei ruhige Schritte, Abbrechen geht immer · "fehler" ein Satz und EIN Knopf, der weiterhilft
##   Verbunden: Reiter Runde (Code, Einladung, Losfahren, wer dabei ist), Regeln (drei grosse Vorlagen, Rest unter "Mehr"), Rennen und Spiele (erst beim Fahren)
## Aufmachen und Beitreten laufen schon im Menue (net.host / net.join), "Losfahren" startet danach die Welt: ui.start_multiplayer, main.gd nimmt die laufende Runde. Niemand sitzt in einem Warteraum.
## Netz: Gruppe "net" (net/net.gd: host, join, abbrechen, vorwaermen, schritt, my_code, internet, grund, rat). Freunde: Gruppe "freunde" (net/freunde.gd). Bausteine: ui/lobby_teile.gd. Regeln: net/regeln.gd.
const T2 := preload("res://scripts/ui/teil2.gd")
const L := preload("res://scripts/ui/lobby_teile.gd")
const Code := preload("res://scripts/net/code.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
const Fassung := preload("res://scripts/net/fassung.gd")
const Kurse := preload("res://scripts/missions/kurse.gd")
const REITER := ["Runde", "Regeln", "Rennen und Spiele"]
const GROSS := ["entspannt", "normal", "hart"]          ## die drei grossen Vorlagen, der Rest steht unter "Mehr"
const SCHRITTE := ["Freund suchen", "Weg finden", "Drin"]
const MODUS_SYM := {frei = "moped", rennen = "flagge", wheelie = "blitz", fangen = "person"}
const MODUS_TEXT := {frei = "Jeder fährt, wie er will. Alle sehen sich.", rennen = "Eine Strecke, ein Start, wer zuerst da ist."}
const FEST := "Das legt der Gastgeber fest."
static var _meine := {}                      ## Codes eigener Runden: die eigene Einladung in der Zwischenablage ist kein Fund
static var _alt := {}                        ## Funde, die schon benutzt oder weggeklickt sind
var net: Node; var fr: Node; var seite := ""
var ablage := func() -> String: return DisplayServer.clipboard_get() if DisplayServer.get_name() != "headless" else ""
var _platz: VBoxContainer; var _reiter: B.Reiter; var _status: Label; var _leiste: Control; var _name: LineEdit; var _name_f: Control; var _mehr: B.Knopf; var _rname: LineEdit; var _code: L.Codefeld; var _beitritt: B.Knopf; var _host_k: B.Knopf; var _hinweis: Label; var _lan: VBoxContainer; var _freunde: VBoxContainer; var _fstand: Label; var _leute: VBoxContainer; var _schritte: L.Schritte; var _stext: Label; var _punkt: Kreis; var _ziel: Control; var _start: Control
var _t := 0.0; var _lan_key := ""; var _leute_key := ""; var _fr_key := ""; var _war_an := false; var _war_g := false; var _warte := false; var _abbruch := false; var _kurs := "altstadt"; var _modus := "frei"; var _stand_alt := ""; var _mehr_auf := false; var _rat_auf := false; var _codes_auf := false; var _fund := ""; var _wer := ""; var _ziel_code := ""; var _fehler := ""; var _seit := 0.0; var _lesen := 0; var _lesen_t := 0.0
var _fehl := {}                              ## Ziel -> wie oft es schon nicht geklappt hat
var _zeilen := {}; var _karten: B.Karten; var _stunts: B.Knopf; var _eigen: Label; var _gilt: Control; var _gilt_l := {}; var _raus_k: B.Knopf

class Kreis extends Control:
	var farbe := Stil.TEXT3; var dreht := false; var _w := 0.0
	func _init(f := Stil.TEXT3, d := false) -> void: farbe = f; dreht = d; custom_minimum_size = Vector2(26, 26); mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _process(dt: float) -> void: if dreht: _w += minf(dt, .05) * 5.0; queue_redraw()
	func _draw() -> void:
		if dreht: draw_arc(size * .5, 9, _w, _w + 4.2, 24, Stil.AKZENT, 3, true)
		else: draw_circle(size * .5, 6, farbe, true, -1, true)

func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Abbrechen" if seite == "verbinden" else "Zurück"]]
func bauen() -> void:
	_name = LineEdit.new(); _name.max_length = 16; _name.custom_minimum_size = Vector2(260, 48); _name.placeholder_text = "Dein Spitzname"; _name.accessibility_name = "Dein Name"; _name.select_all_on_focus = true; _name.context_menu_enabled = false; _name.add_theme_font_override("font", Stil.kopf()); _name.add_theme_font_size_override("font_size", 24)
	_name.focus_entered.connect(func() -> void: if not Z.gamepad: _name.edit.call_deferred()); _name.text_submitted.connect(func(_t2: String) -> void: _ziel = fokus_start()); var r := B.reihe(14); var nl := Stil.label("So heißt du", "text", Stil.TEXT2); nl.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(nl); r.add_child(_name); _mehr = B.Knopf.new("Mehr", "leise", "zahnrad"); _mehr.pressed.connect(func() -> void: seite = "" if seite == "mehr" else "mehr"; _baue()); r.add_child(_mehr); _name_f = r
	kopf("Online", "Bis zu 8 Leute auf derselben Karte", false, _name_f); _reiter = B.Reiter.new(REITER, 26); _reiter.visible = false; inhalt.add_child(_reiter); _reiter.gewechselt.connect(func(_i: int) -> void: _baue())
	_platz = B.spalte(20); _platz.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(_platz); var f := B.Flaeche.new(12, Color(1, 1, 1, .05)); f.innen_rand(18, 10); f.visible = false; inhalt.add_child(f); _leiste = f; var sp := B.reihe(12); f.add_child(sp); _punkt = Kreis.new(); sp.add_child(_punkt); _status = Stil.label("", "text"); _status.size_flags_horizontal = SIZE_EXPAND_FILL; _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _status.custom_minimum_size.x = 600; sp.add_child(_status)
func auf(d: Dictionary) -> void:
	net = get_tree().get_first_node_in_group("net"); if net and not net.has_method("host"): net = null
	fr = get_tree().get_first_node_in_group("freunde"); if net and net.get("freunde") is Node: fr = net.freunde
	_name.text = str(Game.settings.get("name", "")); if _name.text == "Fahrer": _name.text = ""
	Events.net_status.connect(_netz); Game.regeln_neu.connect(_regeln_neu); for q: Array in _signale(): (q[0] as Signal).connect(q[1])
	_reiter.setze(int(d.get("reiter", 0)), false); _fund_suchen(); if fr: fr.frage_ab(); _lesen = 0; _lesen_t = 0.0
	if net and not _an() and net.has_method("vorwaermen"): net.vorwaermen()
	_baue(true); var c := str(d.get("code", "")); if c != "" and not _an(): _join.call_deferred(c)
func _signale() -> Array:
	var l := []; if is_instance_valid(net): for s: String in ["geaendert", "player_joined", "player_left"]: if net.has_signal(s): l.append([Signal(net, s), _anders])
	if is_instance_valid(net) and net.has_signal("schritt"): l.append([net.schritt, _schritt])
	if is_instance_valid(fr): l.append([fr.geaendert, _anders])
	return l
func zu() -> void:
	_merke_name(); if seite == "verbinden" and _warte: _abbrechen()
	if Events.net_status.is_connected(_netz): Events.net_status.disconnect(_netz)
	if Game.regeln_neu.is_connected(_regeln_neu): Game.regeln_neu.disconnect(_regeln_neu)
	for q: Array in _signale(): if (q[0] as Signal).is_connected(q[1]): (q[0] as Signal).disconnect(q[1])
func wieder() -> void: _baue()
func zurueck() -> bool:
	if _code and is_instance_valid(_code) and _code.waehlt: _code.waehlt = false; _code.queue_redraw(); return true
	if seite == "verbinden": _abbrechen(); return true
	if seite == "": return false
	seite = ""; _baue(); return true
func blaettern(d: int) -> void: if _an(): _reiter.blaettern(d)
func fokus_start() -> Control: return _start if is_instance_valid(_start) and not (_start is BaseButton and _start.disabled) else erster(_platz)
func _an() -> bool: return net != null and bool(net.get("online")) and seite != "verbinden"
func _darf() -> bool: return not _an() or bool(net.gastgeber)
func _anders(_a: Variant = null) -> void: _t = 0.0
func _notification(was: int) -> void: if was == NOTIFICATION_APPLICATION_FOCUS_IN and is_inside_tree() and _platz and not _an() and seite == "": _fund_suchen(true)          # gerade in WhatsApp oder Discord kopiert
## Meldungen vom Netz. Neu gebaut wird nur, wenn sich wirklich etwas am Aufbau aendert, sonst springt einem die Liste unter der Hand weg
func _netz(t: String, ok: bool) -> void:
	if not ok: _fehler = t
	if seite == "verbinden" or _warte: return
	if not ok or not _an(): _sage(t, Stil.gut() if ok else Stil.WARNUNG)
	_t = 0.0
func _stand() -> String: return "%s %s %s" % [net.get("internet"), net.get("grund"), net.codes().size()] if _an() else ""
## Die Lobby sagt selbst, was mit dem Netz ist (ui.gd blendet dann nichts ein)
func zeigt_netz() -> void: pass
## Muss die Seite neu aufgebaut werden? Verbunden oder nicht, ich bin ploetzlich Gastgeber, der Code oder das Internet hat sich geaendert
func _anders_da() -> bool: return _an() != _war_an or _an() and (bool(net.gastgeber) != _war_g or _reiter.i == 0 and _stand() != _stand_alt)
func _sage(t: String, f: Color, dreht := false) -> void: _status.text = t; _leiste.visible = t != ""; _punkt.farbe = f; _punkt.dreht = dreht; _punkt.queue_redraw()
func _merke_name() -> void:
	var n := _name.text.strip_edges().left(16) if is_instance_valid(_name) else ""; if n != "" and n != str(Game.settings.get("name", "")): Game.settings.name = n; Game.save_settings()
	if is_instance_valid(_rname): _runde_setze("name", _rname.text.strip_edges().left(24))
func _process(dt: float) -> void:
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus()
		_ziel = null
	dt = minf(dt / maxf(Engine.time_scale, .05), .1); _seit += dt; if seite == "verbinden": _warte_text(); return
	_t -= dt; if _t > 0.0 or net == null: return
	_t = .8; if _anders_da():
		if seite in ["mehr", "fehler"] and _an(): seite = ""
		_baue(); return
	if _an(): _zeige_leute(); return
	if seite == "": _zeige_lan(); _zeige_freunde()
	_lesen_t += .8; if fr and _lesen_t > 60.0 and _lesen < 15 and get_window().has_focus(): _lesen_t = 0.0; _lesen += 1; fr.frage_ab()          # sparsam: einmal in der Minute, nach einer Viertelstunde gar nicht mehr
func _knopf(z: Node, t: String, art: String, tu: Callable, sym := "", hoch := 52.0) -> B.Knopf: var k := B.Knopf.new(t, art, sym); k.hoehe = hoch; k.messen(); k.size_flags_horizontal = SIZE_EXPAND_FILL; k.pressed.connect(tu); z.add_child(k); return k
func _reihe(z: Node, dehnt := false) -> HBoxContainer:
	var r := B.reihe(20); r.size_flags_horizontal = SIZE_EXPAND_FILL; if dehnt: r.size_flags_vertical = SIZE_EXPAND_FILL
	z.add_child(r); return r
## Tafel mit Rollbereich; meta "unten" = fester Bereich darunter
func _spalte(z: Node, titel: String, b := 0.0, rechts: Control = null) -> VBoxContainer:
	var g := B.Glas.new(26); g.size_flags_vertical = SIZE_EXPAND_FILL; if b > 0.0: g.custom_minimum_size.x = b
	else: g.size_flags_horizontal = SIZE_EXPAND_FILL; g.custom_minimum_size.x = 420
	z.add_child(g); var av := B.spalte(12); g.add_child(av); if titel != "": var kz := B.reihe(12); av.add_child(kz); kz.add_child(Stil.label(titel, "kopf")); kz.add_child(B.fuell()); if rechts: rechts.size_flags_vertical = SIZE_SHRINK_CENTER; kz.add_child(rechts)
	var ro := B.rolle(); ro.size_flags_vertical = SIZE_EXPAND_FILL; av.add_child(ro); var u := B.spalte(10); av.add_child(u); var m := B.rand(0, 0, 10, 0); m.size_flags_horizontal = SIZE_EXPAND_FILL; ro.add_child(m); var v := B.spalte(12); m.add_child(v); v.set_meta("unten", u); return v
func _mitte(b: float) -> VBoxContainer: var c := CenterContainer.new(); c.size_flags_vertical = SIZE_EXPAND_FILL; _platz.add_child(c); var g := B.Glas.new(48, 16.0); g.custom_minimum_size.x = b; c.add_child(g); var v := B.spalte(22); g.add_child(v); return v
func _satz_label(t: String, art := "text", f: Variant = Stil.TEXT2, b := 400.0) -> Label: var l := Stil.label(t, art, f, true); l.custom_minimum_size.x = b; return l
func _baue(erst := false) -> void:
	_merke_name(); var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var war := fo == null or _platz.is_ancestor_of(fo); _war_an = _an(); _war_g = _war_an and bool(net.gastgeber); _lan_key = "-"; _leute_key = "-"; _fr_key = "-"; _zeilen = {}; _rname = null; _leute = null; _lan = null; _freunde = null; _code = null; _karten = null; _stunts = null; _eigen = null; _gilt = null; _gilt_l = {}; _raus_k = null; _start = null; B.leeren(_platz); _stand_alt = _stand(); _reiter.visible = _war_an; _name_f.visible = not _war_an and seite in ["", "mehr"]
	if _war_an: seite = ""; var n: Array = REITER if ui.im_spiel else REITER.slice(0, 2); if _reiter.namen != n: _reiter.namen = n; _reiter.i = mini(_reiter.i, n.size() - 1); _reiter.neu()
	if _war_an: _meine[L.rein(str(net.my_code()))] = true; [_b_runde, _b_regeln, _b_spiele][_reiter.i].call()
	else: {"": _b_start, "mehr": _b_mehr, "verbinden": _b_verbinden, "fehler": _b_fehler}[seite].call()
	fuss_neu(); if war and not erst: _ziel = fokus_start()
	if erst: for i in _platz.get_child_count(): Stil.herein(_platz.get_child(i), Vector2(0, 18), .05 * i)

# ------------------------------------------------------------------ Anfang
func _b_start() -> void:
	if _fund != "": _platz.add_child(_fund_leiste())
	var o := _reihe(_platz); var a := L.Wahlkarte.new("Runde aufmachen", "Ein Klick, dann hast du einen Code für deine Freunde. Sie kommen dazu, wann sie wollen, auch mitten im Spiel.", "leute"); o.add_child(a); a.platz.add_child(B.fuell()); _host_k = _knopf(a.platz, "Runde aufmachen", "haupt", _host, "los", 72.0); _host_k.disabled = net == null
	a.platz.add_child(_satz_label("Es gelten deine letzten Regeln: %s. Ändern kannst du sie jederzeit." % Regeln.kurz(Regeln.gemerkt().regeln), "leise"))
	var b := L.Wahlkarte.new("Beitreten", "Tipp den Code von deinem Freund ein. Einfügen geht auch.", "tuer"); o.add_child(b); _code = L.Codefeld.new(); b.platz.add_child(_code); _beitritt = _knopf(b.platz, "Beitreten", "normal", func() -> void: _join(_code.code()), "", 60.0); _beitritt.disabled = true; _hinweis = _satz_label(_code_satz(), "leise"); b.platz.add_child(_hinweis)
	_code.neu.connect(_code_neu); _code.voll.connect(func(_c: String) -> void: _beitritt.grab_focus.call_deferred()); _code.text_submitted.connect(func(_c: String) -> void: if not _beitritt.disabled: _join(_code.code()))
	_code.focus_entered.connect(func() -> void: _hinweis.text = _code_satz()); if net and net.has_method("vorwaermen"): _code.focus_entered.connect(net.vorwaermen)
	var u := _reihe(_platz, true); var fs := _spalte(u, "Deine Freunde", 0.0, _freunde_kopf()); _freunde = B.spalte(8); fs.add_child(_freunde); _zeige_freunde(); var ls := _spalte(u, "In deinem WLAN"); _lan = B.spalte(8); ls.add_child(_lan); _zeige_lan()
	_nachbarn(); _start = _platz.get_child(0).get_meta("start") if _fund != "" else _host_k
	if net == null: _sage("Online geht gerade nicht.", Stil.WARNUNG)
## Pfeile und Gamepad: Das Codefeld ist ein Eingabefeld und findet seine Nachbarn nicht von selbst
func _nachbarn() -> void:
	var weg := func(a: Control, seite_: Side, z: Control) -> void: a.set_focus_neighbor(seite_, a.get_path_to(z))
	weg.call(_host_k, SIDE_RIGHT, _code); weg.call(_code, SIDE_LEFT, _host_k); weg.call(_code, SIDE_BOTTOM, _beitritt); weg.call(_beitritt, SIDE_TOP, _code); weg.call(_beitritt, SIDE_LEFT, _host_k); weg.call(_name, SIDE_RIGHT, _mehr); weg.call(_mehr, SIDE_LEFT, _name)
	var f: Control = _platz.get_child(0).get_meta("start") if _fund != "" else null; weg.call(_name, SIDE_BOTTOM, f if f else _host_k); weg.call(_mehr, SIDE_BOTTOM, f if f else _code)
	if f: weg.call(f, SIDE_TOP, _name); weg.call(f, SIDE_BOTTOM, _code); weg.call(_host_k, SIDE_TOP, f); weg.call(_code, SIDE_TOP, f)
	else: weg.call(_host_k, SIDE_TOP, _name); weg.call(_code, SIDE_TOP, _mehr)
func _code_satz() -> String: return "A drücken, dann mit ↑ und ↓ das Zeichen wählen und mit → weiter." if Z.gamepad else "Sechs Zeichen. Groß oder klein ist egal."
func _code_neu(c: String) -> void:
	var gut := L.gueltig(c); _beitritt.disabled = not gut or net == null; _beitritt.art = "haupt" if gut else "normal"; _hinweis.add_theme_color_override("font_color", Stil.gut() if gut else (Stil.WARNUNG if c.length() == 6 else Stil.TEXT2)); _hinweis.text = "Passt. Los geht's!" if gut else ("Da stimmt ein Zeichen nicht. Schau noch einmal genau hin." if c.length() == 6 else _code_satz())
## Zwischenablage: hat gerade jemand einen Code geschickt?
func _fund_suchen(bauen_ := false) -> void:
	var c: String = L.finde_code(ablage.call()); if c == _fund or _meine.has(c) or _alt.has(c): return
	_fund = c; if bauen_: _baue()
func _fund_leiste() -> Control:
	var f := B.Flaeche.new(14, Color(Stil.AKZENT, .13), 12); f.linie = Color(Stil.AKZENT, .7); f.innen_rand(24, 14); var r := B.reihe(18); f.add_child(r); var s := Sym.rect("haken", 30, Stil.AKZENT); s.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(s); var t := Stil.label("Code von deinem Freund gefunden:", "kopf2"); r.add_child(t); r.add_child(Stil.label(L.zeige(_fund), "zahl", Stil.AKZENT)); r.add_child(B.fuell())
	var c := _fund; var k := B.Knopf.new("Beitreten", "haupt", "los"); k.pressed.connect(func() -> void: _alt[c] = true; _fund = ""; _join(c)); r.add_child(k); var x := B.Knopf.new("", "leise", "zu"); x.accessibility_name = "Nicht beitreten"; x.pressed.connect(func() -> void: _alt[c] = true; _fund = ""; _baue()); r.add_child(x); f.set_meta("start", k); return f
func _freunde_kopf() -> Control: _fstand = Stil.label("", "leise", Stil.TEXT3); return _fstand
func _wann(z: int) -> String:
	var t := (int(Time.get_unix_time_from_system()) - z) / 86400; return "" if z <= 0 else (" · zuletzt heute" if t < 1 else (" · zuletzt gestern" if t < 2 else " · zuletzt vor %d Tagen" % t))
func _zeige_freunde() -> void:
	if not is_instance_valid(_freunde): return
	var l: Array = fr.liste() if fr else []; var st := str(fr.stand) if fr else ""; _fstand.text = "" if l.is_empty() else ("Du bist unsichtbar" if fr.unsichtbar else ("schaue nach …" if st == "laedt" else ("Gerade nicht zu sehen, wer fährt. Mit Code geht es." if st == "weg" else ""))); var k := str(l.map(func(q: Dictionary) -> Array: return [q.id, q.name, q.da, q.leute, q.code])); if k == _fr_key: return
	_fr_key = k; var fok := _fokus_wer(_freunde); B.leeren(_freunde)
	for q: Dictionary in l:
		var p := T2.Posten.new("person", q.name, ("fährt gerade" + (" · %d Leute" % q.leute if q.leute > 1 else "") + (" · " + q.runde if q.runde != "" else "")) if q.da else "nicht da" + _wann(q.zuletzt), "Mitfahren" if q.da else "", 66); p.set_meta("wer", q.id); if q.da: p.farbe = Stil.gut(); p.unter_farbe = Stil.gut(); p.rechts_farbe = Stil.AKZENT; p.an = true; p.pressed.connect(func() -> void: _join(q.code, q.name))
		else: p.gesperrt = true; p.disabled = true; p.focus_mode = FOCUS_NONE
		_freunde.add_child(p)
	if l.is_empty(): _freunde.add_child(T2.punkt("herz", "Noch keine. Fahr einmal mit jemandem zusammen, dann könnt ihr Freunde werden. Danach geht es ohne Code: Du siehst, wer fährt, und klickst.", Stil.AKZENT, "text"))
	_fokus_da(_freunde, fok)
func _zeige_lan() -> void:
	if not is_instance_valid(_lan): return
	var l: Array = net.get_lan_games() if net and net.has_method("get_lan_games") else []; var k := str(l); if k == _lan_key: return
	_lan_key = k; var fok := _fokus_wer(_lan); B.leeren(_lan)
	for q: Dictionary in l:
		var voll := int(q.get("n", 1)) >= int(q.get("max", 8)); var ok: bool = q.get("passt", true) and not voll; var regeln := str(q.get("regeln", "")); var info := str(q.get("modus", "Freie Fahrt")) + (" · Regeln: " + regeln if regeln != "" else ""); var ziel := str(q.get("code", q.get("ip", "")))
		var p := T2.Posten.new("leute", str(q.get("runde", "")) if str(q.get("runde", "")) != "" else str(q.get("name", "Spiel")), "Andere Version. Bitte im Launcher aktualisieren." if not q.get("passt", true) else ("Voll" if voll else info), "%d/%d" % [int(q.get("n", 1)), int(q.get("max", 8))], 66); p.set_meta("wer", ziel); p.gesperrt = not ok; p.disabled = not ok; p.pressed.connect(_join.bind(ziel, str(q.get("name", "")))); _lan.add_child(p)
	if l.is_empty(): _lan.add_child(T2.punkt("suche", "Gerade keine Runde. Macht jemand bei dir zu Hause eine auf, steht sie von allein hier.", Stil.TEXT2, "text"))
	_fokus_da(_lan, fok)
func _fokus_wer(z: Node) -> String: var f := get_viewport().gui_get_focus_owner(); return str(f.get_meta("wer", "?")) if f and z.is_ancestor_of(f) else ""
func _fokus_da(z: Node, wer: String) -> void:
	if wer == "": return
	for k: Node in z.find_children("*", "BaseButton", true, false): if str(k.get_meta("wer", "")) == wer and not k.disabled: _ziel = k; return
	_ziel = fokus_start()

# ------------------------------------------------------------------ Mehr: Seltenes
func _b_mehr() -> void:
	var r := _reihe(_platz, true); var a := _spalte(r, "Freunde"); if fr:
		var u := B.schalter("Unsichtbar", "Deine Freunde sehen dich dann als „nicht da“.", bool(fr.unsichtbar), func(x: Variant) -> void: fr.setze_unsichtbar(bool(x))); a.add_child(u); _start = u; var l: Array = fr.liste(); if l.size(): a.add_child(Stil.label("Freund löschen", "kopf2"))
		for q: Dictionary in l: var p := T2.Posten.new("person", q.name, "fährt gerade" if q.da else "nicht da" + _wann(q.zuletzt), "", 60); p.marke = "Löschen"; p.marke_farbe = Stil.schlecht(); p.pressed.connect(_loesche_freund.bind(q)); a.add_child(p)
		if l.is_empty(): a.add_child(_satz_label("Du hast noch keine Freunde in der Liste."))
	var b := _spalte(r, "Ohne kurzen Code"); b.add_child(_satz_label("Nur für den Notfall: Hier geht auch ein langer Code oder eine Adresse, zum Beispiel aus einem gemeinsamen Netz wie Radmin VPN.")); var g: Array = T2.feld("Langer Code oder Adresse", "", "z. B. 192.168.178.20", 40); b.add_child(g[0]); var e: LineEdit = g[1]; var w := _satz_label("", "leise"); b.add_child(w); var k := _knopf(b, "Beitreten", "normal", func() -> void: _join(e.text), "tuer"); k.disabled = true
	e.text_changed.connect(func(t: String) -> void: var q: Dictionary = Code.lies(t); k.disabled = not q.ok or net == null; w.text = "" if q.ok or t.length() < 5 else str(q.grund)); e.text_submitted.connect(func(t: String) -> void: if not k.disabled: _join(t))
	var z := _reihe(_platz); var zk := B.Knopf.new("Zurück", "normal", "pfeil_l"); zk.pressed.connect(func() -> void: seite = ""; _baue()); z.add_child(zk); if _start == null: _start = zk
	for nb: Control in [_name, _mehr]: nb.set_focus_neighbor(SIDE_BOTTOM, nb.get_path_to(_start))
	_start.set_focus_neighbor(SIDE_TOP, _start.get_path_to(_name)); _name.set_focus_neighbor(SIDE_RIGHT, _name.get_path_to(_mehr)); _mehr.set_focus_neighbor(SIDE_LEFT, _mehr.get_path_to(_name))
func _loesche_freund(q: Dictionary) -> void: ui.frage("%s löschen?" % q.name, "Ihr seht euch dann beide nicht mehr in der Liste. Zusammen fahren könnt ihr weiter, mit Code.", [["Löschen", "gefahr", func() -> void: fr.loesche(q.id); _baue()], ["Behalten", "normal", Callable()]])

# ------------------------------------------------------------------ Aufmachen und Beitreten
## Noch kein eigenes Moped, oder das Angebot aus 0.2.2 noch offen? Erst aussuchen (ui/startwahl.gd), dann hierher zurueck und weiter
func _erst(weiter: Callable) -> bool:
	var neu: bool = not Game.angebot().is_empty()
	if ui.im_spiel or not (neu or Game.start_fehlt()) or not ui.gibt("startwahl"): return false
	return ui.oeffne("startwahl", {danach = _hierher.bind(weiter), angebot = neu}) != null
func _hierher(weiter: Callable) -> void:
	while ui.oberster() and ui.oberster() != self: ui._weg(ui.oberster())
	visible = true; modulate.a = 1.0; ui._zustand(); weiter.call()
func _host() -> void:
	_merke_name(); if _warte or net == null or _an() or _erst(_host): return
	_warte = true; _fehler = ""; if is_instance_valid(_host_k): _host_k.titel = "Einen Moment …"; _host_k.symbol = "uhr"
	_sage("", Stil.TEXT3); var gut: bool = await net.host(); _warte = false; if not is_inside_tree(): return
	_ziel_code = ""; seite = "" if gut else "fehler"; _reiter.setze(0, false); if gut: Stil.ton("ui_erfolg")
	_baue()
func _join(ziel: String, wer := "") -> void:
	_merke_name(); if _warte or net == null or ziel == "" or _erst(_join.bind(ziel, wer)): return
	_warte = true; _abbruch = false; _fehler = ""; _wer = wer; _ziel_code = ziel; _seit = 0.0; seite = "verbinden"; _sage("", Stil.TEXT3); _baue()
	var gut: bool = await net.join(ziel); _warte = false; if not is_inside_tree(): return
	if _abbruch: seite = ""; _baue(); return
	if not gut:
		_fehl[ziel] = int(_fehl.get(ziel, 0)) + 1; if fr and _vorbei(): fr.ist_weg(L.rein(ziel))
		seite = "fehler"; _baue(); return
	_schritt("Du bist dabei.", 1.0); Stil.ton("ui_erfolg"); await get_tree().create_timer(.7, true, false, true).timeout; if not is_inside_tree(): return
	if not bool(net.online): seite = "fehler"; _baue(); return
	seite = ""; _los()
## Losfahren: im Menue startet jetzt die Welt mit der laufenden Runde, beim Fahren geht nur der Schirm zu
func _los() -> void:
	_merke_name(); if ui.im_spiel: ui.schliesse_alle()
	else: ui.los(ui.start_multiplayer, ["host" if net.gastgeber else "join", str(net.my_code()), str(Game.settings.get("name", ""))])
func _abbrechen() -> void:
	if not _warte or _abbruch: return
	_abbruch = true; if net.has_method("abbrechen"): net.abbrechen()
	else: net.leave()
	if is_instance_valid(_stext): _stext.text = "Wird abgebrochen …"
func _b_verbinden() -> void:
	var v := _mitte(1000); var t := Stil.label(("Ich bringe dich zu %s" % _wer) if _wer != "" else "Ich bringe dich zu deinem Freund", "titel2"); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t); _schritte = L.Schritte.new(SCHRITTE); _schritte.size_flags_horizontal = SIZE_SHRINK_CENTER; v.add_child(_schritte); _stext = _satz_label("", "text"); _stext.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _stext.custom_minimum_size.y = 52; v.add_child(_stext); var k := B.Knopf.new("Abbrechen", "normal", "zu", "ui_cancel"); k.size_flags_horizontal = SIZE_SHRINK_CENTER; k.pressed.connect(_abbrechen); v.add_child(k); _start = k
func _schritt(t: String, anteil: float) -> void:
	if seite != "verbinden" or not is_instance_valid(_schritte): return
	_schritte.setze(0 if anteil < .34 else (1 if anteil < .97 else 2), anteil); if t != "": _stext.text = t
func _warte_text() -> void:
	if not _warte or _abbruch or not is_instance_valid(_stext): return
	if not net.has_signal("schritt"): _schritte.setze(0 if _seit < 1.0 else 1, clampf(_seit / 14.0, .05, .8))
	if _seit > 9.0 and not _stext.has_meta("lang"): _stext.set_meta("lang", true); _stext.text += "\nEinen Moment noch. Manchmal dauert es ein paar Sekunden länger."
## Ein Satz, warum es nicht geklappt hat, und EIN Knopf, der weiterhilft
func _b_fehler() -> void:
	var v := _mitte(900); var r := B.reihe(18); v.add_child(r); r.add_child(Sym.rect("warnung", 40, Stil.WARNUNG)); r.add_child(Stil.label("Das hat nicht geklappt", "titel2")); v.add_child(_satz_label(_fehler if _fehler != "" else "Keine Antwort. Vielleicht ist die Runde schon vorbei.", "text", Stil.TEXT, 780)); var h := _hilfe(); _start = _knopf(v, h[0], "haupt", h[1], h[2], 68.0)
	var l: Array = net.rat() if net and net.has_method("rat") else []; var u := B.reihe(12); v.add_child(u); var zk := B.Knopf.new("Zurück", "leise", "pfeil_l"); zk.pressed.connect(func() -> void: seite = ""; _baue()); u.add_child(zk); if l.is_empty(): return
	var kasten := B.spalte(10); kasten.visible = _rat_auf; for t: Variant in l: kasten.add_child(T2.punkt("pfeil_r", str(t), Stil.AKZENT, "leise"))
	var mk := B.Knopf.new("Mehr dazu", "leise", "info"); mk.pressed.connect(func() -> void: _rat_auf = not _rat_auf; kasten.visible = _rat_auf); u.add_child(mk); v.add_child(kasten)
func _hilfe() -> Array:
	var f := _fehler.to_lower(); var oft: int = _fehl.get(_ziel_code, 0); var selbst := ["Selbst eine Runde aufmachen", func() -> void: seite = ""; _baue(); _host(), "leute"]
	if "version" in f and not "dein freund hat" in f: return ["Launcher öffnen", func() -> void: if Fassung.oeffne_launcher(get_tree()) == "seite": _sage("Der Launcher war nicht zu finden. Im Browser ist die Seite zum Laden offen.", Stil.WARNUNG), "laden" if Sym.gibt("laden") else "los"]
	if "die runde auf" in f or "hotspot" in f and oft > 1: return selbst                       # umgedreht klappt es oft: Dann kommt der andere zu mir
	if _ziel_code != "" and _vorbei(): return selbst if _wer != "" else ["Code noch einmal eingeben", func() -> void: seite = ""; _baue(); if _code: _code.loeschen(); _ziel = _code, "stift" if Sym.gibt("stift") else "neu"]
	return ["Noch einmal versuchen", func() -> void:
		if _ziel_code == "": seite = ""; _host()
		else: _join(_ziel_code, _wer), "neu"]
## Unter diesem Code faehrt niemand (mehr), oder er war falsch
func _vorbei() -> bool: var f := _fehler.to_lower(); return ["keine runde", "zu ende", "code", "zeichen"].any(func(w: String) -> bool: return w in f)

# ------------------------------------------------------------------ Regeln: drei grosse Vorlagen, alles andere unter "Mehr". Gaeste sehen sie nur
func _regeln() -> Dictionary: return Game.runden_regeln if not Game.runden_regeln.is_empty() else Regeln.gemerkt().regeln
func _runde() -> Dictionary: var x: Variant = net.get("runde"); return x if x is Dictionary and x.has("max") else Regeln.runde_pruefe({})
func _setze(k: String, v: Variant) -> void: if _darf() and _an(): Game.setze_regel(k, v); _sage("Gilt ab sofort für alle.", Stil.gut()); _regeln_neu()
func _runde_setze(k: String, v: Variant) -> void: if _an() and net.gastgeber and net.has_method("setze_runde_") and not (k == "name" and str(v) == ""): net.setze_runde_(k, v)
func _vorlage(v: String) -> void:
	if not _darf() or not _an(): return
	var neu: Dictionary = Regeln.VORLAGEN[v].regeln; for k: String in neu: Game.setze_regel(k, neu[k])
	Stil.ton("ui_klick"); _sage("Neue Regeln: %s. Gilt ab sofort für alle." % Regeln.VORLAGEN[v].name, Stil.gut()); _regeln_neu()
## Anzeige nachziehen, ohne neu zu bauen: Der Gastgeber stellt um, oder dieselbe Regel wurde in den Einstellungen geaendert
func _regeln_neu() -> void:
	if _zeilen.is_empty(): return
	var r := _regeln(); var v := Regeln.vorlage_von(r); for k: String in _zeilen: var z: B.Zeile = _zeilen[k]; if is_instance_valid(z): z.wert = r.get(k); if not _darf(): z.gesperrt = _satz(k, r.get(k))
	for k: String in _gilt_l: if is_instance_valid(_gilt_l[k]): (_gilt_l[k] as Label).text = Regeln.wert_name(k, r.get(k)); (_gilt_l[k] as Label).add_theme_color_override("font_color", Stil.TEXT if Regeln._gleich(r.get(k), Regeln.VORLAGEN.normal.regeln.get(k)) else Stil.AKZENT)
	if is_instance_valid(_karten): _karten.setze(v)
	if is_instance_valid(_stunts): _stunts.art = "haupt" if v == "stunts" else "normal"
	if is_instance_valid(_eigen): _eigen.text = ("Regeln: " + Regeln.kurz(r)) if not _darf() else ("Eure eigene Mischung. Alles Einzelne steht unter „Mehr“." if v == "" else ("Nur Stunts: " + str(Regeln.VORLAGEN.stunts.text) if v == "stunts" else "Du kannst jederzeit umstellen, auch während der Fahrt. Es gilt sofort für alle."))
func _b_regeln() -> void:
	var darf := _darf(); var r := _regeln(); var ru := _runde(); var a := _spalte(_platz, "Wie wollt ihr fahren?" if darf else str(ru.name)); _eigen = _satz_label("", "text", Stil.TEXT2, 700)
	if darf:
		_karten = B.Karten.new(GROSS.map(func(v: String) -> Array: return [v, Regeln.VORLAGEN[v].name, Regeln.VORLAGEN[v].text, Regeln.VORLAGEN[v].sym]), Regeln.vorlage_von(r)); _karten.gewaehlt.connect(func(v: Variant) -> void: _vorlage(str(v))); a.add_child(_karten); _start = _karten.gewaehlte()
	else: a.add_child(T2.punkt("schloss_zu", "%s hat die Runde aufgemacht und legt die Regeln fest. Ändert sich etwas, bekommst du sofort Bescheid. Danach gelten wieder deine eigenen Einstellungen." % _gastgeber(), Stil.AKZENT, "text"))
	a.add_child(_eigen); var ab := B.aktion("Mehr" if darf else "Alle Regeln ansehen", "Alles einzeln: Polizei, Verkehr, Wetter, Tuning, wie viele Leute." if darf else "Polizei, Verkehr, Wetter, Tuning.", Callable(), "pfeil_u"); a.add_child(ab); var m := B.spalte(6); a.add_child(m); m.visible = _mehr_auf; ab.symbol = "pfeil_o" if _mehr_auf else "pfeil_u"
	_gilt = _gilt_tafel(); a.add_child(_gilt); _gilt.visible = not _mehr_auf
	ab.pressed.connect(func() -> void: _mehr_auf = not _mehr_auf; m.visible = _mehr_auf; _gilt.visible = not _mehr_auf; ab.symbol = "pfeil_o" if _mehr_auf else "pfeil_u"; ab.queue_redraw())
	if darf:
		var sr := B.reihe(14); m.add_child(sr); _stunts = B.Knopf.new("Nur Stunts", "normal", "blitz"); _stunts.pressed.connect(_vorlage.bind("stunts")); sr.add_child(_stunts); sr.add_child(_mittig(Stil.label(Regeln.VORLAGEN.stunts.text, "leise")))
	for f: Array in Regeln.FELDER:
		var k: String = f[0]; var z := B.auswahl(f[1], "", r.get(k), f[2], func(v: Variant) -> void: _setze(k, v)); if not darf: z.gesperrt = _satz(k, r.get(k))
		m.add_child(z); _zeilen[k] = z
	if darf:
		m.add_child(B.auswahl("Wie viele Leute", "Dich mitgezählt.", int(ru.max), range(2, Regeln.MAX + 1).map(func(i: int) -> Array: return [i, "%d Leute" % i]), func(x: Variant) -> void: _runde_setze("max", int(x)))); m.add_child(B.schalter("Nur mit Code", "Die Runde steht dann in keiner Liste, auch nicht bei deinen Freunden.", bool(ru.privat), func(x: Variant) -> void: _runde_setze("privat", bool(x))))
		var fe: Array = T2.feld("Name der Runde", str(ru.name), "Runde von %s" % str(Game.settings.get("name", "Fahrer")), 24); _rname = fe[1]; m.add_child(fe[0])
	var un := _reihe(_platz); var lk := _knopf(un, "Losfahren" if not ui.im_spiel else "Weiterfahren", "haupt", _los, "los", 64.0); lk.size_flags_horizontal = SIZE_SHRINK_BEGIN; lk.custom_minimum_size.x = 340; if _start == null: _start = lk
	_regeln_neu()
## Was gerade gilt, auf einen Blick: neun kleine Felder, zum Aendern geht es unter "Mehr" weiter
func _gilt_tafel() -> Control:
	var v := B.spalte(10); v.add_child(Stil.label("Das gilt gerade", "kopf2")); var g := GridContainer.new(); g.columns = 3; g.size_flags_horizontal = SIZE_EXPAND_FILL; g.add_theme_constant_override("h_separation", 12); g.add_theme_constant_override("v_separation", 12); v.add_child(g)
	for f: Array in Regeln.FELDER:
		var k := B.Flaeche.new(12, Color(1, 1, 1, .04)); k.innen_rand(18, 10); k.size_flags_horizontal = SIZE_EXPAND_FILL; g.add_child(k); var s := B.spalte(-2); k.add_child(s); s.add_child(Stil.label(str(f[1]), "leise", Stil.TEXT3)); var w := Stil.label("", "kopf2"); s.add_child(w); _gilt_l[f[0]] = w
	return v
func _mittig(c: Control) -> Control: c.size_flags_vertical = SIZE_SHRINK_CENTER; return c
## Gaeste sehen im gesperrten Feld, was die Regel bedeutet
func _satz(k: String, w: Variant) -> String:
	var n := Regeln.wert_name(k, w); for o: Array in Regeln.feld(k)[2]: if o[1] == n: return o[2]
	return FEST
func _gastgeber() -> String:
	for q: Dictionary in net.players.values(): if q.gastgeber: return q.name
	return "Der Gastgeber"

# ------------------------------------------------------------------ Runde laeuft: Code, Einladung, Losfahren, wer dabei ist
func _b_runde() -> void:
	var re := _reihe(_platz, true); var a := _spalte(re, "", 800); var c := str(net.my_code()); var cs: Array = net.codes(); if c == "" and cs.size(): c = cs[0].code
	a.add_child(Stil.label("CODE FÜR DEINE FREUNDE", "klein", Stil.AKZENT)); var gr := Stil.label(L.zeige(c), "zahl", Stil.TEXT); gr.add_theme_font_override("font", Stil.zahl_fett()); gr.add_theme_font_size_override("font_size", 124 if c.length() < 9 else 76); gr.add_theme_constant_override("line_spacing", 0); a.add_child(gr)
	var kr := B.reihe(12); a.add_child(kr); var ek := _knopf(kr, "Einladung kopieren", "normal", func() -> void: _kopiere(L.einladung(c), "Einladung kopiert. Füg sie jetzt in WhatsApp oder Discord ein."), "nachricht", 60.0); ek.size_flags_stretch_ratio = 2.0; _knopf(kr, "Nur den Code", "leise", func() -> void: _kopiere(L.zeige(c), "Code kopiert."), "", 60.0)
	if net.gastgeber:
		var inet := str(net.get("internet"))
		if inet == "": var w := B.reihe(12); w.add_child(Kreis.new(Stil.AKZENT, true)); w.add_child(_satz_label("Einen Moment, der Code wird gerade angemeldet.", "text", Stil.TEXT2, 560)); a.add_child(w)
		elif inet == "ja": a.add_child(T2.punkt("haken", "Schick den Code los. Deine Freunde können sofort dazukommen.", Stil.gut(), "text"))
		else:
			a.add_child(T2.punkt("warnung", (net.warum_nicht() if net.has_method("warum_nicht") else "Gerade kein Internet. Sobald es wieder da ist, gilt dein Code.") + " Im selben WLAN geht es jetzt schon.", Stil.WARNUNG, "text")); var l: Array = net.rat() if net.has_method("rat") else []
			if l.size():
				var kasten := B.spalte(10); kasten.visible = _rat_auf; for t: Variant in l: kasten.add_child(T2.punkt("pfeil_r", str(t), Stil.AKZENT, "leise"))
				a.add_child(B.aktion("Was kann ich tun?", "", func() -> void: _rat_auf = not _rat_auf; kasten.visible = _rat_auf, "pfeil_u")); a.add_child(kasten)
	if fr and fr.gibt() and not fr.unsichtbar and not bool(_runde().privat): a.add_child(T2.punkt("herz", "Deine Freunde sehen, dass du fährst, und kommen mit einem Klick dazu.", Stil.AKZENT, "text"))
	else: a.add_child(T2.punkt("info", "Dazukommen geht jederzeit, auch wenn ihr schon fahrt." if net.gastgeber else "Mit diesem Code können noch mehr Freunde dazukommen.", Stil.TEXT2, "text"))
	if cs.size() > 1:
		var alle := B.spalte(8); alle.visible = _codes_auf; for q: Dictionary in cs.slice(1): alle.add_child(_code_zeile(q))
		a.add_child(B.aktion("Andere Codes", "Nur für den Notfall.", func() -> void: _codes_auf = not _codes_auf; alle.visible = _codes_auf, "pfeil_u")); a.add_child(alle)
	var un: Control = a.get_meta("unten"); _start = _knopf(un, "Losfahren" if not ui.im_spiel else "Weiterfahren", "haupt", _los, "los", 72.0); _raus_k = _knopf(un, "Runde verlassen", "leise", _gehen, "tuer")
	var zahl := Stil.label("", "leise"); _leute = B.spalte(8); _leute.set_meta("zahl", zahl); var b := _spalte(re, "Mit dabei", 0.0, zahl); b.add_child(_leute); _zeige_leute(); var spr: Array = net.get("SCHNELL") if net.get("SCHNELL") is Array else []; if not ui.im_spiel or spr.is_empty(): return
	var ub: Control = b.get_meta("unten"); ub.add_child(B.trenner()); ub.add_child(Stil.label("Schnell zurufen", "leise", Stil.TEXT)); var g := HFlowContainer.new(); g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); ub.add_child(g)
	for i in spr.size(): var k := B.Knopf.new(spr[i], "normal"); k.pressed.connect(func() -> void: net.schnell(i); Stil.ton("ui_klick"); _sage("Gerufen: %s" % spr[i], Stil.gut())); g.add_child(k)
func _kopiere(t: String, satz: String) -> void:
	if DisplayServer.get_name() != "headless": DisplayServer.clipboard_set(t)
	set_meta("kopiert", t); Stil.ton("ui_erfolg"); _sage(satz, Stil.gut())
## Geht der Gastgeber, faehrt die Runde ohne ihn weiter (net/umzug.gd): Einer der anderen uebernimmt, der Code bleibt gleich
func _gehen() -> void:
	var allein: bool = net.gastgeber and net.players.size() < 2; ui.frage("Runde beenden?" if allein else "Runde verlassen?", "Der Code gilt danach nicht mehr." if allein else ("Die anderen fahren ohne Pause weiter, einer von ihnen ist dann Gastgeber. Mit demselben Code kommst du wieder dazu." if net.gastgeber else "Du fährst danach allein weiter, mit deinen eigenen Einstellungen. Mit demselben Code kommst du wieder dazu."), [["Ja, beenden" if allein else "Ja, verlassen", "gefahr", func() -> void: net.leave(); _sage("", Stil.TEXT3); _baue()], ["Dableiben", "normal", Callable()]])
func _code_zeile(c: Dictionary) -> Control: var f := B.Flaeche.new(12, Color(1, 1, 1, .06)); var r := B.reihe(12); f.add_child(r); var v := B.spalte(0); v.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(v); v.add_child(Stil.label("%s  ·  %s" % [c.name, c.text] if str(c.text) != "" else str(c.name), "leise")); v.add_child(Stil.label(c.code, "zahl", Stil.AKZENT)); var k := B.Knopf.new("Kopieren", "normal"); k.pressed.connect(func() -> void: _kopiere(c.code, "Code kopiert.")); k.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(k); return f
func _guete(nr: int) -> int: return net.anzeige.guete(nr) if net.get("anzeige") is Node else L.guete(float(net.players[net.ich if net.players[nr].gastgeber and not net.gastgeber and net.players.has(net.get("ich")) else nr].ping))
func _zeige_leute() -> void:
	if not is_instance_valid(_leute): return
	var k := ""; for nr: int in net.players: var q: Dictionary = net.players[nr]; k += "%s %s %d %s %s %s %s," % [nr, q.name, _guete(nr), q.farbe, q.cfg.get("bike", ""), fr.lage(nr) if fr else "", q.get("fehlt", false)]
	if k == _leute_key: return
	_leute_key = k; if is_instance_valid(_raus_k): _raus_k.titel = "Runde beenden" if net.gastgeber and net.players.size() < 2 else "Runde verlassen"
	var fok := _fokus_wer(_leute); B.leeren(_leute); (_leute.get_meta("zahl") as Label).text = "%d von %d" % [net.players.size(), int(_runde().max)]
	for nr: int in net.players:
		var q: Dictionary = net.players[nr]; var f := B.Flaeche.new(12, Color(1, 1, 1, .05)); var r := B.reihe(12); r.custom_minimum_size.y = 52; f.add_child(r); r.add_child(Kreis.new(q.farbe)); var tv := B.spalte(-2); tv.size_flags_horizontal = SIZE_EXPAND_FILL; tv.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(tv); var t := Stil.label(q.name, "fett"); t.clip_text = true; t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; tv.add_child(t); var mo := Stil.label(str(Game.catalog.get("bikes", {}).get(q.cfg.get("bike", ""), {}).get("name", "")) if not q.get("fehlt", false) else "gleich wieder da", "leise", Stil.TEXT3 if not q.get("fehlt", false) else Stil.WARNUNG); mo.clip_text = true; tv.add_child(mo)
		if q.ich: r.add_child(T2.Marke.new("Du", Stil.TEXT2, 16))
		if q.gastgeber: r.add_child(T2.Marke.new("Gastgeber", Stil.AKZENT, 16))
		if fr and not q.ich: _freund_knoepfe(r, nr, q)
		if not q.ich: var le := L.Leitung.new(_guete(nr)); r.add_child(le)
		if net.gastgeber and not q.ich and net.has_method("wirf_raus"): var x := B.Knopf.new("", "leise", "zu"); x.set_meta("wer", "raus%d" % nr); x.accessibility_name = "%s herausnehmen" % q.name; x.tooltip_text = "Aus der Runde nehmen"; x.pressed.connect(func() -> void: ui.frage("%s herausnehmen?" % q.name, "Er oder sie fährt danach allein weiter.", [["Herausnehmen", "gefahr", func() -> void: net.wirf_raus(nr)], ["Dabei lassen", "normal", Callable()]])); r.add_child(x)
		_leute.add_child(f)
	if net.players.size() < 2: _leute.add_child(_satz_label("Noch bist du allein. Schick die Einladung und fahr ruhig schon los, deine Freunde kommen einfach dazu.", "text", Stil.TEXT2, 360))
	_fokus_da(_leute, fok)
func _freund_knoepfe(r: Control, nr: int, q: Dictionary) -> void:
	match str(fr.lage(nr)):
		"freund": r.add_child(T2.Marke.new("Freund", Stil.gut(), 16))
		"gefragt": r.add_child(_mittig(Stil.label("wartet auf Ja", "leise", Stil.TEXT3)))
		"fragt":
			r.add_child(_mittig(Stil.label("Freund?", "leise", Stil.AKZENT))); var j := B.Knopf.new("Ja", "haupt"); j.set_meta("wer", "ja%d" % nr); j.accessibility_name = "%s als Freund annehmen" % q.name; j.pressed.connect(func() -> void: fr.will(nr)); r.add_child(j); var n := B.Knopf.new("Nein", "leise"); n.set_meta("wer", "nein%d" % nr); n.pressed.connect(func() -> void: fr.nein(nr)); r.add_child(n)
		"": var w := B.Knopf.new("Freund werden", "normal", "herz"); w.set_meta("wer", "ja%d" % nr); w.accessibility_name = "Mit %s Freund werden" % q.name; w.pressed.connect(func() -> void: fr.will(nr); _sage("%s bekommt jetzt die Frage. Bei „Ja“ steht %s immer in deiner Liste." % [q.name, q.name], Stil.gut())); r.add_child(w)

# ------------------------------------------------------------------ Verbunden: Rennen und Spiele
func _b_spiele() -> void:
	var c := _spalte(_platz, "Was fahren wir?")
	if not net.gastgeber: c.add_child(_satz_label("Rennen und Spiele startet der Gastgeber. Du machst automatisch mit."))
	for m: Dictionary in net.modi():
		var p := T2.Posten.new(MODUS_SYM.get(m.id, "flagge"), m.name, str(m.text) if str(m.text) != "" else str(MODUS_TEXT.get(m.id, "")), "", 72); p.an = _modus == m.id and net.gastgeber; p.gesperrt = not net.gastgeber; p.disabled = p.gesperrt; p.pressed.connect(func() -> void:
			_modus = m.id; for q in c.get_children(): if q is T2.Posten: q.an = q == p; q.queue_redraw()
			_kurs_zeile(c)); c.add_child(p)
	var un: Control = c.get_meta("unten")
	if not net.gastgeber: _start = _knopf(un, "Weiterfahren", "haupt", _los, "los", 64.0); return
	var wt := Stil.label("", "leise", null, true); wt.name = "Text"; c.add_child(wt); _kurs_zeile(c); _knopf(un, "Starten", "haupt", _starte, "flagge", 64.0); if net.spielt(): _knopf(un, "Laufendes Spiel beenden", "gefahr", func() -> void: net.beende_modus(); _baue(), "zu")
func _kurs_zeile(c: Control) -> void:
	var z: Control = c.get_node_or_null("Kurs")
	if z == null:
		var o := []; for id: String in Kurse.ids(): o.append([id, str(Kurse.info(id).name)])
		z = B.auswahl("Strecke", "", _kurs, o, func(x: String) -> void: _kurs = x; _kurs_zeile(c)); z.name = "Kurs"; c.add_child(z)
	z.visible = _modus == "rennen"; var wt: Label = c.get_node_or_null("Text"); if wt: wt.text = str(Kurse.info(_kurs).text) if _modus == "rennen" else ""
func _starte() -> void:
	if _modus == "frei": net.beende_modus(); ui.schliesse_alle(); return
	if net.starte_modus(_modus, _kurs if _modus == "rennen" else ""): ui.schliesse_alle()
	else: _sage("Das ging nicht. Läuft schon etwas, oder fährt gerade niemand mit?", Stil.WARNUNG); Stil.ton("ui_fehler")
