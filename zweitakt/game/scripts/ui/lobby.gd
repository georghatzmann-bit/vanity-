extends "res://scripts/ui/schirm.gd"
## ONLINE: ein Klick genuegt. Links in der festen Spalte "Runde aufmachen", darunter der Code vom Freund, die Freunde und Runden im selben WLAN. Rechts bleibt das Moped (Menue) oder das Spiel zu sehen.
##   ui.open_lobby()   ·   ui.oeffne("lobby", {reiter = 0 | 1})  laufende Runde (Pause)   ·   ui.oeffne("lobby", {code = "K7QM3X"})  gleich beitreten (Link, Startparameter --beitreten=)
## SEITEN (seite, alles in der Spalte): "" Anfang · "mehr" Unsichtbar, Freunde loeschen, Adresse von Hand · "verbinden" drei ruhige Schritte, Abbrechen geht immer · "fehler" ein Satz und EIN Punkt, der weiterhilft
##   Verbunden: in der Spalte Code (Klick = kopiert), Losfahren, Einladung kopieren und die Rubriken, rechts die Seite dazu: Runde (wer dabei ist, mit Moped), Regeln (drei grosse Vorlagen, Rest unter "Mehr"), Rennen und Spiele (erst beim Fahren)
## Aufmachen und Beitreten laufen schon im Menue (net.host / net.join), "Losfahren" startet danach die Welt: ui.start_multiplayer, main.gd nimmt die laufende Runde. Niemand sitzt in einem Warteraum.
## Netz: Gruppe "net" (net/net.gd: host, join, abbrechen, vorwaermen, schritt, my_code, internet, grund, rat). Freunde: Gruppe "freunde" (net/freunde.gd). Bausteine: ui/lobby_teile.gd. Regeln: net/regeln.gd.
const L := preload("res://scripts/ui/lobby_teile.gd")
const Code := preload("res://scripts/net/code.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
const Fassung := preload("res://scripts/net/fassung.gd")
const Kurse := preload("res://scripts/missions/kurse.gd")
const Zuhause := preload("res://scripts/shop/zuhause.gd")
const Figur := preload("res://scripts/bike/figur_daten.gd")
const REITER := ["Runde", "Regeln", "Rennen und Spiele"]
const GROSS := ["entspannt", "normal", "hart"]          ## die drei grossen Vorlagen, der Rest steht unter "Mehr"
const SCHRITTE := ["Freund suchen", "Weg finden", "Drin"]
const MOPED := "res://assets/ui/mopeds/%s.png"
const MODUS_TEXT := {frei = "Jeder fährt, wie er will. Alle sehen sich.", rennen = "Eine Strecke, ein Start, wer zuerst da ist."}
const FEST := "Das legt der Gastgeber fest."
static var _meine := {}                      ## Codes eigener Runden: die eigene Einladung in der Zwischenablage ist kein Fund
static var _alt := {}                        ## Funde, die schon benutzt oder weggeklickt sind
var net: Node; var fr: Node; var seite := ""
var ablage := func() -> String: return DisplayServer.clipboard_get() if DisplayServer.get_name() != "headless" else ""
var _platz: VBoxContainer; var _oben: VBoxContainer; var _fuell: Control; var _grund: ColorRect; var _reiter: Rubriken; var _status: Label; var _leiste: Control; var _name: LineEdit; var _name_f: Control; var _mehr: B.MenueZeile; var _rname: LineEdit; var _code: L.Codefeld; var _beitritt: B.MenueZeile; var _host_k: B.MenueZeile; var _hinweis: Label; var _lan: VBoxContainer; var _freunde: VBoxContainer; var _fstand: Label; var _leute: VBoxContainer; var _schritte: L.Schritte; var _stext: Label; var _punkt: Kreis; var _ziel: Control; var _start: Control
var _t := 0.0; var _lan_key := ""; var _leute_key := ""; var _fr_key := ""; var _war_an := false; var _war_g := false; var _warte := false; var _abbruch := false; var _kurs := "altstadt"; var _modus := "frei"; var _stand_alt := ""; var _mehr_auf := false; var _rat_auf := false; var _codes_auf := false; var _fund := ""; var _wer := ""; var _ziel_code := ""; var _fehler := ""; var _seit := 0.0; var _lesen := 0; var _lesen_t := 0.0
var _fehl := {}                              ## Ziel -> wie oft es schon nicht geklappt hat
var _zeilen := {}; var _karten: B.Karten; var _stunts: B.Knopf; var _eigen: Label; var _gilt: Control; var _gilt_l := {}; var _raus_k: B.MenueZeile

## Kleiner Kringel: Es passiert gerade etwas
class Kreis extends Control:
	var dreht := false; var _w := 0.0
	func _init(d := false) -> void: dreht = d; custom_minimum_size = Vector2(28, 28); mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _process(dt: float) -> void: if dreht: _w += minf(dt, .05) * 5.0; queue_redraw()
	func _draw() -> void: if dreht: draw_arc(size * .5, 9, _w, _w + 4.2, 24, Stil.PAPIER, 3, true)
## Schraeges Stueck in der Farbe des Fahrers, wie auf der Karte
class Farbe extends Control:
	var f: Color
	func _init(c: Color) -> void: f = c; custom_minimum_size = Vector2(20, 34); mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void: Z.schraege(self, Rect2(0, 0, 12, size.y), f)

func _init() -> void: super(); vorhang = -1.0; sp_breit = 1130.0
func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Abbrechen" if seite == "verbinden" else "Zurück"]]
func bauen() -> void:
	_grund = ColorRect.new(); _grund.color = Stil.FLAECHE; _grund.set_anchors_preset(PRESET_FULL_RECT); _grund.mouse_filter = MOUSE_FILTER_IGNORE; _grund.visible = false; add_child(_grund); spaltenbild("Online", BREIT)
	_name = _eingabe("Dein Spitzname", 16, "Dein Name"); _name.custom_minimum_size.x = 250; _name.focus_entered.connect(func() -> void: if not Z.gamepad: _name.edit.call_deferred()); _name.text_submitted.connect(func(_t2: String) -> void: _ziel = fokus_start())
	_oben = B.spalte(0); sp_zeilen.add_child(_oben); _reiter = Rubriken.new(REITER, spalte, 40); _reiter.visible = false; sp_zeilen.add_child(_reiter); _reiter.gewechselt.connect(func(_i: int) -> void: _baue()); _reiter.hinein.connect(func() -> void: var z := erster(_platz); if z: z.grab_focus())
	_fuell = _sp_links.get_child(sp_zeilen.get_index() + 1); var r := B.reihe(16); var nl := Stil.label("Du heißt", "satz_leise"); nl.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(nl); r.add_child(_name); _name_f = r
	_mehr = _klein("Mehr", func() -> void: seite = "" if seite == "mehr" else "mehr"; _baue()); _raus_k = _klein("Runde verlassen", _gehen); sp_unten.add_child(_name_f); sp_unten.add_child(_mehr); sp_unten.add_child(_raus_k)
	_platz = B.spalte(18); _platz.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(_platz)
	var sp := B.reihe(12); sp.visible = false; inhalt.add_child(sp); _leiste = sp; _punkt = Kreis.new(); sp.add_child(_punkt); _status = Stil.label("", "satz", null, true); _status.custom_minimum_size.x = 420; sp.add_child(_status)
const BREIT := 760.0; const SCHMAL := 640.0          ## Spalte vor und in der Runde
func _klein(t: String, tu: Callable) -> B.MenueZeile: var m := B.MenueZeile.new(t, "", 30); m.spalte = spalte; m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(tu); return m
func _zeile(t: String, tu: Callable, g := 46) -> B.MenueZeile: var m := B.MenueZeile.new(t, "", g); m.spalte = spalte; m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(tu); _oben.add_child(m); return m
func _eingabe(platz: String, laenge: int, name_: String) -> LineEdit: var e := LineEdit.new(); e.max_length = laenge; e.custom_minimum_size.y = 48; e.placeholder_text = platz; e.accessibility_name = name_; e.select_all_on_focus = true; e.context_menu_enabled = false; e.add_theme_font_override("font", Stil.satz()); e.add_theme_font_size_override("font_size", 26); return e
## Alles wieder an seinen Platz: vor der Runde fuellt die Spalte alles, in der Runde ist sie schmaler und rechts liegt eine ruhige Flaeche
func _form() -> void:
	var b := SCHMAL if _war_an else BREIT; if spalte.breit != b: spalte.breit = b; spalte.queue_redraw(); _sp_links.custom_minimum_size.x = b - RAND - 8; _passe()
	_grund.visible = _war_an; _platz.visible = _war_an; _reiter.visible = _war_an; _raus_k.visible = _war_an; _name_f.visible = not _war_an and seite in ["", "mehr"]; _mehr.visible = _name_f.visible; _mehr.titel = "Zurück" if seite == "mehr" else "Mehr"; _fuell.visible = _war_an
	for c: Control in [sp_zeilen, _oben]: c.size_flags_vertical = SIZE_FILL if _war_an else SIZE_EXPAND_FILL
	var wo: Node = inhalt if _war_an else sp_unten; if _leiste.get_parent() != wo: _leiste.reparent(wo, false); if not _war_an: sp_unten.move_child(_leiste, 0)
	_fuss_bild = not _war_an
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
func fokus_start() -> Control: return _start if is_instance_valid(_start) and not (_start is BaseButton and _start.disabled) else erster(_sp_links)
func _an() -> bool: return net != null and bool(net.get("online")) and seite != "verbinden"
func _darf() -> bool: return not _an() or bool(net.gastgeber)
func _anders(_a: Variant = null) -> void: _t = 0.0
func _notification(was: int) -> void: if was == NOTIFICATION_APPLICATION_FOCUS_IN and is_inside_tree() and _platz and not _an() and seite == "": _fund_suchen(true)          # gerade in WhatsApp oder Discord kopiert
## Meldungen vom Netz. Neu gebaut wird nur, wenn sich wirklich etwas am Aufbau aendert, sonst springt einem die Liste unter der Hand weg
func _netz(t: String, ok: bool) -> void:
	if not ok: _fehler = t
	if seite == "verbinden" or _warte: return
	if not ok or not _an(): _sage(t, Stil.TEXT if ok else Stil.schlecht())
	_t = 0.0
func _stand() -> String: return "%s %s %s" % [net.get("internet"), net.get("grund"), net.codes().size()] if _an() else ""
## Die Lobby sagt selbst, was mit dem Netz ist (ui.gd blendet dann nichts ein)
func zeigt_netz() -> void: pass
## Muss die Seite neu aufgebaut werden? Verbunden oder nicht, ich bin ploetzlich Gastgeber, der Code oder das Internet hat sich geaendert
func _anders_da() -> bool: return _an() != _war_an or _an() and (bool(net.gastgeber) != _war_g or _reiter.i == 0 and _stand() != _stand_alt)
func _sage(t: String, f: Color, dreht := false) -> void: _status.text = t; _leiste.visible = t != ""; _status.add_theme_color_override("font_color", f); _punkt.dreht = dreht; _punkt.visible = dreht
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
func _knopf(z: Node, t: String, art: String, tu: Callable, hoch := 56.0) -> B.Knopf: var k := B.Knopf.new(t, art); k.hoehe = hoch; k.messen(); k.size_flags_horizontal = SIZE_SHRINK_BEGIN; k.pressed.connect(tu); z.add_child(k); return k
func _satz_label(t: String, art := "satz", f: Variant = null, b := 480.0) -> Label: var l := Stil.label(t, art, f, true); l.custom_minimum_size.x = b; l.size_flags_horizontal = SIZE_SHRINK_BEGIN; return l
## Rollbereich, gibt den Behaelter darin zurueck. Er faengt weiter links an, damit der helle Balken einer Zeile nicht abgeschnitten wird
func _rolle(z: Node, b := 0.0) -> VBoxContainer:
	var ab := RAND if b > 0.0 else 18; var h := B.rand(-ab, 0, 0, 0); h.size_flags_vertical = SIZE_EXPAND_FILL; z.add_child(h); var ro := B.rolle(); h.add_child(ro); if b > 0.0: h.custom_minimum_size.x = b; h.size_flags_horizontal = SIZE_SHRINK_BEGIN; ro.custom_minimum_size.x = b + ab
	var m := B.rand(ab, 0, 12, 0); m.size_flags_horizontal = SIZE_EXPAND_FILL; ro.add_child(m); var v := B.spalte(10); m.add_child(v); return v
func _baue(erst := false) -> void:
	_merke_name(); var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var rechts := fo != null and _platz.is_ancestor_of(fo); var war := fo == null or rechts or _oben.is_ancestor_of(fo) or sp_unten.is_ancestor_of(fo); _war_an = _an(); _war_g = _war_an and bool(net.gastgeber); _lan_key = "-"; _leute_key = "-"; _fr_key = "-"; _zeilen = {}; _rname = null; _leute = null; _lan = null; _freunde = null; _code = null; _beitritt = null; _host_k = null; _karten = null; _stunts = null; _eigen = null; _gilt = null; _gilt_l = {}; _start = null; B.leeren(_platz); B.leeren(_oben); _stand_alt = _stand()
	if _war_an: seite = ""; var n: Array = REITER if ui.im_spiel else REITER.slice(0, 2); if _reiter.namen != n: _reiter.namen = n; _reiter.i = mini(_reiter.i, n.size() - 1); _reiter.neu()
	_form()
	if _war_an: _meine[L.rein(str(net.my_code()))] = true; _b_spalte(); [_b_runde, _b_regeln, _b_spiele][_reiter.i].call()
	else: {"": _b_start, "mehr": _b_mehr, "verbinden": _b_verbinden, "fehler": _b_fehler}[seite].call()
	fuss_neu(); if war and not erst: var z := erster(_platz) if rechts and _war_an else null; _ziel = z if z else fokus_start()
	if erst: Stil.herein(_oben, Vector2(-40, 0)); Stil.herein(_platz, Vector2(30, 0))

# ------------------------------------------------------------------ Anfang
func _b_start() -> void:
	_host_k = _zeile("Runde aufmachen", _host, 48); _host_k.disabled = net == null; _oben.add_child(_satz_label("Du bekommst einen Code und schickst ihn deinen Freunden.", "satz_leise", null, 600)); _oben.add_child(B.luft(22))
	_oben.add_child(Stil.label("Code von deinem Freund gefunden:" if _fund != "" else "Code von deinem Freund", "satz")); _oben.add_child(B.luft(4)); _code = L.Codefeld.new(); _oben.add_child(_code); _hinweis = _satz_label(_code_satz(), "satz_leise", null, 520); _hinweis.custom_minimum_size.y = 44; _hinweis.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; _oben.add_child(_hinweis)
	_beitritt = _zeile("Beitreten", func() -> void: _join(_code.code()), 48); _sperr_beitritt(true)
	_code.neu.connect(_code_neu); _code.voll.connect(func(_c: String) -> void: (func() -> void: if is_instance_valid(_beitritt) and not _beitritt.disabled: _beitritt.grab_focus()).call_deferred()); _code.text_submitted.connect(func(_c: String) -> void: if not _beitritt.disabled: _join(_code.code()))
	_code.focus_entered.connect(func() -> void: if not L.gueltig(_code.code()): _hinweis.text = _code_satz()); if net and net.has_method("vorwaermen"): _code.focus_entered.connect(net.vorwaermen)
	_oben.add_child(B.luft(14)); var v := _rolle(_oben, 520); v.add_theme_constant_override("separation", 0); _lan = B.spalte(0); v.add_child(_lan); _fstand = Stil.label("", "satz_leise"); v.add_child(_fstand); _freunde = B.spalte(0); v.add_child(_freunde);          # Runden im WLAN zuerst: Da kann man sofort mitfahren
	_zeige_freunde(); _zeige_lan()
	_nachbarn(); _start = _host_k; if _fund != "": _code.setze(_fund); _start = _beitritt
	if net == null: _sage("Online geht gerade nicht.", Stil.schlecht())
func _sperr_beitritt(zu_: bool) -> void: _beitritt.disabled = zu_; _beitritt.focus_mode = FOCUS_NONE if zu_ else FOCUS_ALL; _beitritt.queue_redraw()
## Pfeile und Gamepad: Ein Eingabefeld findet seine Nachbarn nicht von selbst
func _nachbarn() -> void:
	var weg := func(a: Control, seite_: Side, z: Control) -> void: a.set_focus_neighbor(seite_, a.get_path_to(z))
	weg.call(_host_k, SIDE_BOTTOM, _code); weg.call(_code, SIDE_TOP, _host_k); weg.call(_code, SIDE_BOTTOM, _beitritt); weg.call(_beitritt, SIDE_TOP, _code); weg.call(_name, SIDE_BOTTOM, _mehr); weg.call(_mehr, SIDE_TOP, _name)
func _code_satz() -> String: return "A drücken, dann mit ↑ und ↓ das Zeichen wählen und mit → weiter." if Z.gamepad else "Sechs Zeichen. Groß oder klein ist egal."
func _code_neu(c: String) -> void:
	var gut := L.gueltig(c); _sperr_beitritt(not gut or net == null); _hinweis.add_theme_color_override("font_color", Stil.TEXT if gut else (Stil.schlecht() if c.length() == 6 else Stil.TEXT2)); _hinweis.text = "Passt." if gut else ("Da stimmt ein Zeichen nicht. Schau noch mal genau hin." if c.length() == 6 else _code_satz())
## Zwischenablage: hat gerade jemand einen Code geschickt?
func _fund_suchen(bauen_ := false) -> void:
	var c: String = L.finde_code(ablage.call()); if c == _fund or _meine.has(c) or _alt.has(c): return
	_fund = c; if bauen_: _baue()
func _wann(z: int) -> String:
	var t := (int(Time.get_unix_time_from_system()) - z) / 86400; return "nicht da" if z <= 0 else ("zuletzt heute" if t < 1 else ("zuletzt gestern" if t < 2 else "zuletzt vor %d Tagen" % t))
func _zeige_freunde() -> void:
	if not is_instance_valid(_freunde): return
	var l: Array = fr.liste() if fr else []; var st := str(fr.stand) if fr else ""; _fstand.text = "Deine Freunde" if l.is_empty() else ("Deine Freunde. Du bist unsichtbar." if fr.unsichtbar else ("Deine Freunde. Wer fährt, ist gerade nicht zu sehen." if st == "weg" else "Deine Freunde")); var k := str(l.map(func(q: Dictionary) -> Array: return [q.id, q.name, q.da, q.leute, q.code])); if k == _fr_key: return
	_fr_key = k; var fok := _fokus_wer(_freunde); B.leeren(_freunde)
	for q: Dictionary in l:
		var p := B.Listenzeile.new(q.name, "Mitfahren" if q.da else "", 30); p.x_links = RAND; p.set_meta("wer", q.id); if q.da: p.marke = "%d Leute" % q.leute if q.leute > 1 else ""; p.pressed.connect(func() -> void: _join(q.code, q.name))
		else: p.marke = _wann(q.zuletzt); p.sperre("nicht da")
		_freunde.add_child(p)
	if l.is_empty(): _freunde.add_child(_satz_label("Noch keine. Fahr einmal mit jemandem zusammen, dann geht es danach ohne Code.", "satz_leise", Stil.TEXT3, 480))
	_fokus_da(_freunde, fok)
func _zeige_lan() -> void:
	if not is_instance_valid(_lan): return
	var l: Array = net.get_lan_games() if net and net.has_method("get_lan_games") else []; var k := str(l); if k == _lan_key: return
	_lan_key = k; var fok := _fokus_wer(_lan); B.leeren(_lan); if l.is_empty(): return
	_lan.add_child(Stil.label("In deinem WLAN", "satz_leise"))
	for q: Dictionary in l:
		var voll := int(q.get("n", 1)) >= int(q.get("max", 8)); var ziel := str(q.get("code", q.get("ip", ""))); var p := B.Listenzeile.new(str(q.get("runde", "")) if str(q.get("runde", "")) != "" else str(q.get("name", "Spiel")), "%d von %d" % [int(q.get("n", 1)), int(q.get("max", 8))], 30); p.x_links = RAND; p.set_meta("wer", ziel)
		if not q.get("passt", true): p.marke = "andere Version"; p.sperre("andere Version")
		elif voll: p.sperre("voll")
		else: p.marke = str(q.get("regeln", ""))
		p.pressed.connect(_join.bind(ziel, str(q.get("name", "")))); _lan.add_child(p)
	_lan.add_child(B.luft(14))
	_fokus_da(_lan, fok)
func _fokus_wer(z: Node) -> String: var f := get_viewport().gui_get_focus_owner(); return str(f.get_meta("wer", "?")) if f and z.is_ancestor_of(f) else ""
func _fokus_da(z: Node, wer: String) -> void:
	if wer == "": return
	for k: Node in z.find_children("*", "BaseButton", true, false): if str(k.get_meta("wer", "")) == wer and not k.disabled: _ziel = k; return
	_ziel = fokus_start()

# ------------------------------------------------------------------ Mehr: Seltenes
func _b_mehr() -> void:
	if fr:
		var u := B.schalter("Unsichtbar", "", bool(fr.unsichtbar), func(x: Variant) -> void: fr.setze_unsichtbar(bool(x))); u.still = true; u.bund = true; u.custom_minimum_size.x = 580; u.size_flags_horizontal = SIZE_SHRINK_BEGIN; _oben.add_child(u); _start = u; _oben.add_child(_satz_label("Deine Freunde sehen dann nicht, dass du fährst.", "satz_leise", null, 580)); _oben.add_child(B.luft(24))
	var ich := _zeile("Charakter ändern", func() -> void: ui.oeffne("figur"), 34); var haus := _zeile("Umziehen" if Zuhause.da() else "Haus aussuchen", func() -> void: ui.oeffne("hauswahl"), 34)
	_oben.add_child(_satz_label("Du wohnst hier: %s." % Zuhause.name_() if Zuhause.da() else "Dort startest du, und deine Garage ist gleich daneben.", "satz_leise", null, 580)); _oben.add_child(B.luft(24))
	_oben.add_child(Stil.label("Langer Code oder Adresse", "satz")); _oben.add_child(B.luft(6)); var e := _eingabe("z. B. 192.168.178.20", 40, "Langer Code oder Adresse"); e.custom_minimum_size.x = 440; e.size_flags_horizontal = SIZE_SHRINK_BEGIN; _oben.add_child(e); var w := _satz_label("Nur für den Notfall, etwa mit Radmin VPN.", "satz_leise", null, 520); w.custom_minimum_size.y = 40; w.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; _oben.add_child(w); var k := _zeile("Beitreten", func() -> void: _join(e.text), 40); k.disabled = true; k.focus_mode = FOCUS_NONE
	e.text_changed.connect(func(t: String) -> void: var q: Dictionary = Code.lies(t); k.disabled = not q.ok or net == null; k.focus_mode = FOCUS_NONE if k.disabled else FOCUS_ALL; k.queue_redraw(); w.text = "Passt." if q.ok else ("Nur für den Notfall, etwa mit Radmin VPN." if t.length() < 5 else str(q.grund))); e.text_submitted.connect(func(t: String) -> void: if not k.disabled: _join(t))
	_oben.add_child(B.luft(22)); var l: Array = fr.liste() if fr else []; var v := _rolle(_oben, 520); v.add_theme_constant_override("separation", 0); if l.size(): v.add_child(Stil.label("Freund löschen", "satz_leise"))
	for q: Dictionary in l: var p := B.Listenzeile.new(q.name, "Löschen", 30); p.x_links = RAND; p.set_meta("wer", q.id); p.pressed.connect(_loesche_freund.bind(q)); v.add_child(p)
	if _start == null: _start = _mehr
	var weg := func(a: Control, seite_: Side, z: Control) -> void: a.set_focus_neighbor(seite_, a.get_path_to(z))
	weg.call(_start, SIDE_BOTTOM, ich); weg.call(ich, SIDE_TOP, _start); weg.call(haus, SIDE_BOTTOM, e); weg.call(e, SIDE_TOP, haus); weg.call(e, SIDE_BOTTOM, k); weg.call(k, SIDE_TOP, e); weg.call(_name, SIDE_BOTTOM, _mehr); weg.call(_mehr, SIDE_TOP, _name)
func _loesche_freund(q: Dictionary) -> void: ui.frage("%s löschen?" % q.name, "Ihr seht euch dann beide nicht mehr in der Liste. Zusammen fahren könnt ihr weiter, mit Code.", [["Löschen", "gefahr", func() -> void: fr.loesche(q.id); _baue()], ["Behalten", "normal", Callable()]])

# ------------------------------------------------------------------ Aufmachen und Beitreten
## Noch kein eigenes Moped, oder das Angebot aus 0.2.2 noch offen? Erst aussuchen (ui/startwahl.gd), dann hierher zurueck und weiter
func _erst(weiter: Callable) -> bool:
	var neu: bool = not Game.angebot().is_empty(); if ui.im_spiel: return false
	if not Figur.da() and ui.gibt("figur"): return ui.oeffne("figur", {danach = _hierher.bind(weiter)}) != null          # wer bist du, dann wo wohnst du
	if not Zuhause.da() and ui.gibt("hauswahl"): return ui.oeffne("hauswahl", {danach = _hierher.bind(weiter)}) != null
	if (neu or Game.start_fehlt()) and ui.gibt("startwahl"): return ui.oeffne("startwahl", {danach = _hierher.bind(weiter), angebot = neu}) != null
	return false
func _hierher(weiter: Callable) -> void:
	while ui.oberster() and ui.oberster() != self: ui._weg(ui.oberster())
	visible = true; modulate.a = 1.0; ui._zustand(); weiter.call()
func _host() -> void:
	_merke_name(); if _warte or net == null or _an() or _erst(_host): return
	_warte = true; _fehler = ""; if is_instance_valid(_host_k): _host_k.titel = "Einen Moment"
	_sage("", Stil.TEXT3); var gut: bool = await net.host(); _warte = false; if not is_inside_tree(): return
	_ziel_code = ""; seite = "" if gut else "fehler"; _reiter.setze(0, false); if gut: Stil.ton("ui_erfolg")
	_baue()
func _join(ziel: String, wer := "") -> void:
	_merke_name(); if _warte or net == null or ziel == "" or _erst(_join.bind(ziel, wer)): return
	_warte = true; _abbruch = false; _fehler = ""; _wer = wer; _ziel_code = ziel; _seit = 0.0; seite = "verbinden"; _sage("", Stil.TEXT3); if _fund != "" and L.rein(ziel) == _fund: _alt[_fund] = true; _fund = ""
	_baue(); var gut: bool = await net.join(ziel); _warte = false; if not is_inside_tree(): return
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
	if is_instance_valid(_stext): _stext.text = "Wird abgebrochen."
func _b_verbinden() -> void:
	_oben.add_child(_satz_label("Es geht zu %s" % (_wer if _wer != "" else "deinem Freund"), "satz", null, 600)); _oben.add_child(B.luft(26)); _schritte = L.Schritte.new(SCHRITTE); _schritte.custom_minimum_size.x = 540; _schritte.size_flags_horizontal = SIZE_SHRINK_BEGIN; _oben.add_child(_schritte); _oben.add_child(B.luft(10)); _stext = _satz_label("", "satz_leise", null, 540); _stext.custom_minimum_size.y = 110; _oben.add_child(_stext); _start = _zeile("Abbrechen", _abbrechen)
func _schritt(t: String, anteil: float) -> void:
	if seite != "verbinden" or not is_instance_valid(_schritte): return
	_schritte.setze(0 if anteil < .34 else (1 if anteil < .97 else 2), anteil); if t != "": _stext.text = t
func _warte_text() -> void:
	if not _warte or _abbruch or not is_instance_valid(_stext): return
	if not net.has_signal("schritt"): _schritte.setze(0 if _seit < 1.0 else 1, clampf(_seit / 14.0, .05, .8))
	if _seit > 9.0 and not _stext.has_meta("lang"): _stext.set_meta("lang", true); _stext.text += "\nManchmal dauert es ein paar Sekunden länger."
## Ein Satz, warum es nicht geklappt hat, und EIN Knopf, der weiterhilft
func _b_fehler() -> void:
	_oben.add_child(_satz_label("Das hat nicht geklappt", "titel2", null, 600)); _oben.add_child(B.luft(8)); _oben.add_child(_satz_label(_fehler if _fehler != "" else "Keine Antwort. Vielleicht ist die Runde schon vorbei.", "satz", null, 580)); _oben.add_child(B.luft(24)); var h := _hilfe(); _start = _zeile(h[0], h[1], 44)
	_zeile("Zurück", func() -> void: seite = ""; _baue(), 34); var l: Array = net.rat() if net and net.has_method("rat") else []; if l.is_empty(): return
	var v := B.spalte(10); v.visible = _rat_auf; _zeile("Mehr dazu", func() -> void: _rat_auf = not _rat_auf; v.visible = _rat_auf, 34); _oben.add_child(B.luft(12)); var ro := _rolle(_oben, 540); ro.add_child(v); for t: Variant in l: v.add_child(Stil.label(str(t), "satz_leise", null, true))
func _hilfe() -> Array:
	var f := _fehler.to_lower(); var oft: int = _fehl.get(_ziel_code, 0); var selbst := ["Selbst eine Runde aufmachen", func() -> void: seite = ""; _baue(); _host()]
	if "version" in f and not "dein freund hat" in f: return ["Launcher öffnen", func() -> void: if Fassung.oeffne_launcher(get_tree()) == "seite": _sage("Der Launcher war nicht zu finden. Im Browser ist die Seite zum Laden offen.", Stil.TEXT)]
	if "die runde auf" in f or "hotspot" in f and oft > 1: return selbst                       # umgedreht klappt es oft: Dann kommt der andere zu mir
	if _ziel_code != "" and _vorbei(): return selbst if _wer != "" else ["Code neu eingeben", func() -> void: seite = ""; _baue(); if _code: _code.loeschen(); _ziel = _code]
	return ["Noch einmal versuchen", func() -> void:
		if _ziel_code == "": seite = ""; _host()
		else: _join(_ziel_code, _wer)]
## Unter diesem Code faehrt niemand (mehr), oder er war falsch
func _vorbei() -> bool: var f := _fehler.to_lower(); return ["keine runde", "zu ende", "code", "zeichen"].any(func(w: String) -> bool: return w in f)

# ------------------------------------------------------------------ Regeln: drei grosse Vorlagen, alles andere unter "Mehr". Gaeste sehen sie nur
func _regeln() -> Dictionary: return Game.runden_regeln if not Game.runden_regeln.is_empty() else Regeln.gemerkt().regeln
func _runde() -> Dictionary: var x: Variant = net.get("runde"); return x if x is Dictionary and x.has("max") else Regeln.runde_pruefe({})
func _setze(k: String, v: Variant) -> void: if _darf() and _an(): Game.setze_regel(k, v); _sage("Gilt ab sofort für alle.", Stil.TEXT); _regeln_neu()
func _runde_setze(k: String, v: Variant) -> void: if _an() and net.gastgeber and net.has_method("setze_runde_") and not (k == "name" and str(v) == ""): net.setze_runde_(k, v)
func _vorlage(v: String) -> void:
	if not _darf() or not _an(): return
	var neu: Dictionary = Regeln.VORLAGEN[v].regeln; for k: String in neu: Game.setze_regel(k, neu[k])
	Stil.ton("ui_klick"); _sage("Neue Regeln: %s. Gilt ab sofort für alle." % Regeln.VORLAGEN[v].name, Stil.TEXT); _regeln_neu()
## Anzeige nachziehen, ohne neu zu bauen: Der Gastgeber stellt um, oder dieselbe Regel wurde in den Einstellungen geaendert
func _regeln_neu() -> void:
	if _zeilen.is_empty(): return
	var r := _regeln(); var v := Regeln.vorlage_von(r); for k: String in _zeilen: var z: B.Zeile = _zeilen[k]; if is_instance_valid(z): z.wert = r.get(k); if not _darf(): z.gesperrt = _satz(k, r.get(k))
	for k: String in _gilt_l: if is_instance_valid(_gilt_l[k]): (_gilt_l[k] as Label).text = Regeln.wert_name(k, r.get(k)); (_gilt_l[k] as Label).add_theme_color_override("font_color", Stil.TEXT)
	if is_instance_valid(_karten): _karten.setze(v)
	if is_instance_valid(_stunts): _stunts.art = "haupt" if v == "stunts" else "normal"
	if is_instance_valid(_eigen): _eigen.text = ("Regeln: " + Regeln.kurz(r)) if not _darf() else ("Eure eigene Mischung." if v == "" else ("Nur Stunts: " + str(Regeln.VORLAGEN.stunts.text) if v == "stunts" else "Umstellen geht jederzeit, auch beim Fahren."))
func _b_regeln() -> void:
	var darf := _darf(); var r := _regeln(); var ru := _runde(); _platz.add_child(Stil.label("Wie wollt ihr fahren?" if darf else str(ru.name), "titel2")); var a := _rolle(_platz); _eigen = _satz_label("", "satz", null, 700)
	if darf: _karten = B.Karten.new(GROSS.map(func(v: String) -> Array: return [v, Regeln.VORLAGEN[v].name, Regeln.VORLAGEN[v].text]), Regeln.vorlage_von(r)); _karten.gewaehlt.connect(func(v: Variant) -> void: _vorlage(str(v))); a.add_child(_karten); a.add_child(B.luft(4))
	else: a.add_child(_satz_label("%s legt die Regeln fest. Ändert sich etwas, bekommst du Bescheid." % _gastgeber(), "satz", null, 700))
	a.add_child(_eigen); a.add_child(B.luft(6)); var ab := B.aktion("Mehr" if darf else "Alle Regeln ansehen", "", Callable()); ab.still = true; ab.bund = true; var m := B.spalte(2); m.visible = _mehr_auf; _gilt = _gilt_tafel(); a.add_child(_gilt); _gilt.visible = not _mehr_auf; a.add_child(ab); a.add_child(m)
	ab.titel = "Weniger" if _mehr_auf else ab.titel; ab.pressed.connect(func() -> void: _mehr_auf = not _mehr_auf; m.visible = _mehr_auf; _gilt.visible = not _mehr_auf; ab.titel = "Weniger" if _mehr_auf else ("Mehr" if darf else "Alle Regeln ansehen"); ab.queue_redraw())
	if darf: _stunts = B.Knopf.new("Nur Stunts", "normal"); _stunts.size_flags_horizontal = SIZE_SHRINK_BEGIN; _stunts.pressed.connect(_vorlage.bind("stunts")); m.add_child(_stunts); m.add_child(B.luft(8))
	for f: Array in Regeln.FELDER:
		var k: String = f[0]; var z := B.auswahl(f[1], "", r.get(k), f[2], func(v: Variant) -> void: _setze(k, v)); if not darf: z.gesperrt = _satz(k, r.get(k))
		z.bund = true; z.feld_max = 300.0; m.add_child(z); _zeilen[k] = z
	if darf:
		m.add_child(B.auswahl("Wie viele Leute", "", int(ru.max), range(2, Regeln.MAX + 1).map(func(i: int) -> Array: return [i, "%d Leute" % i]), func(x: Variant) -> void: _runde_setze("max", int(x)))); m.add_child(B.schalter("Nur mit Code", "Die Runde steht dann in keiner Liste, auch nicht bei deinen Freunden.", bool(ru.privat), func(x: Variant) -> void: _runde_setze("privat", bool(x))))
		m.add_child(B.luft(10)); m.add_child(Stil.label("Name der Runde", "satz_leise")); _rname = _eingabe("Runde von %s" % str(Game.settings.get("name", "Fahrer")), 24, "Name der Runde"); _rname.text = str(ru.name); m.add_child(_rname)
	_regeln_neu()
## Was gerade gilt, auf einen Blick: neun Werte in drei Spalten, zum Aendern geht es unter "Mehr" weiter
func _gilt_tafel() -> Control:
	var g := GridContainer.new(); g.columns = 3; g.size_flags_horizontal = SIZE_EXPAND_FILL; g.add_theme_constant_override("h_separation", 24); g.add_theme_constant_override("v_separation", 14)
	for f: Array in Regeln.FELDER: var s := B.spalte(-4); s.size_flags_horizontal = SIZE_EXPAND_FILL; g.add_child(s); s.add_child(Stil.label(str(f[1]), "satz_leise")); var w := Stil.label("", "satz"); w.add_theme_font_override("font", Stil.schmal()); s.add_child(w); _gilt_l[f[0]] = w
	return g
func _mittig(c: Control) -> Control: c.size_flags_vertical = SIZE_SHRINK_CENTER; return c
## Gaeste sehen im gesperrten Feld, was die Regel bedeutet
func _satz(k: String, w: Variant) -> String:
	var n := Regeln.wert_name(k, w); for o: Array in Regeln.feld(k)[2]: if o[1] == n: return o[2]
	return FEST
func _gastgeber() -> String:
	for q: Dictionary in net.players.values(): if q.gastgeber: return q.name
	return "Der Gastgeber"

# ------------------------------------------------------------------ Runde laeuft: Code, Einladung, Losfahren, wer dabei ist
func _b_spalte() -> void:
	var c := str(net.my_code()); var cs: Array = net.codes(); if c == "" and cs.size(): c = cs[0].code
	_oben.add_child(Stil.label("Code für deine Freunde", "satz_leise")); var gr := _zeile(L.zeige(c), func() -> void: _kopiere(L.zeige(c), "Code kopiert."), 92 if c.length() < 9 else 44); gr.accessibility_name = "Code kopieren"; gr.tooltip_text = "Klick kopiert den Code"
	_oben.add_child(B.luft(14)); _start = _zeile("Losfahren" if not ui.im_spiel else "Weiterfahren", _los, 44); _zeile("Einladung kopieren", func() -> void: _kopiere(L.einladung(c), "Einladung kopiert. Füg sie jetzt in WhatsApp oder Discord ein."), 40); _oben.add_child(B.luft(26))
func _b_runde() -> void:
	var cs: Array = net.codes(); var kr := B.reihe(18); var zahl := Stil.label("", "satz_leise"); zahl.size_flags_vertical = SIZE_SHRINK_END; kr.add_child(Stil.label("Mit dabei", "titel2")); kr.add_child(zahl); _platz.add_child(kr); var v := _rolle(_platz)
	_leute = B.spalte(4); _leute.set_meta("zahl", zahl); v.add_child(_leute); _zeige_leute(); v.add_child(B.luft(10)); var inet := str(net.get("internet")) if net.gastgeber else "ja"
	if inet == "": var w := B.reihe(12); w.add_child(Kreis.new(true)); w.add_child(Stil.label("Der Code wird gerade angemeldet.", "satz")); v.add_child(w)
	elif inet != "ja":
		v.add_child(Stil.label((net.warum_nicht() if net.has_method("warum_nicht") else "Gerade kein Internet. Sobald es wieder da ist, gilt dein Code.") + " Im selben WLAN geht es jetzt schon.", "satz", null, true)); var l: Array = net.rat() if net.has_method("rat") else []
		if l.size(): var kasten := B.spalte(10); kasten.visible = _rat_auf; v.add_child(_still("Was kann ich tun?", func() -> void: _rat_auf = not _rat_auf; kasten.visible = _rat_auf)); v.add_child(kasten); for t: Variant in l: kasten.add_child(Stil.label(str(t), "satz_leise", null, true))
	elif net.players.size() > 5: pass          # die Liste ist voll genug, der Code steht links
	elif fr and fr.gibt() and not fr.unsichtbar and not bool(_runde().privat): v.add_child(Stil.label("Schick den Code los. Wer dein Freund ist, kommt auch ohne Code mit einem Klick dazu.", "satz_leise", null, true))
	else: v.add_child(Stil.label("Schick den Code los. Dazukommen geht jederzeit, auch wenn ihr schon fahrt.", "satz_leise", null, true))
	if cs.size() > 1:
		var alle := B.spalte(2); alle.visible = _codes_auf; for q: Dictionary in cs.slice(1): var p := B.Listenzeile.new(str(q.code), "Kopieren", 28); p.marke = str(q.text) if str(q.text) != "" else str(q.name); p.pressed.connect(func() -> void: _kopiere(q.code, "Code kopiert.")); alle.add_child(p)
		v.add_child(_still("Andere Codes", func() -> void: _codes_auf = not _codes_auf; alle.visible = _codes_auf)); v.add_child(alle)
	var spr: Array = net.get("SCHNELL") if net.get("SCHNELL") is Array else []; if not ui.im_spiel or spr.is_empty(): return
	_platz.add_child(Stil.label("Schnell zurufen", "satz_leise")); var g := HFlowContainer.new(); g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); _platz.add_child(g)
	for i in spr.size(): var k := B.Knopf.new(spr[i], "normal"); k.pressed.connect(func() -> void: net.schnell(i); Stil.ton("ui_klick"); _sage("Gerufen: %s" % spr[i], Stil.TEXT)); g.add_child(k)
func _still(t: String, tu: Callable) -> B.Zeile: var z := B.aktion(t, "", tu); z.still = true; z.bund = true; return z
func _kopiere(t: String, satz: String) -> void:
	if DisplayServer.get_name() != "headless": DisplayServer.clipboard_set(t)
	set_meta("kopiert", t); Stil.ton("ui_erfolg"); _sage(satz, Stil.TEXT)
## Geht der Gastgeber, faehrt die Runde ohne ihn weiter (net/umzug.gd): Einer der anderen uebernimmt, der Code bleibt gleich
func _gehen() -> void:
	var allein: bool = net.gastgeber and net.players.size() < 2; ui.frage("Runde beenden?" if allein else "Runde verlassen?", "Der Code gilt danach nicht mehr." if allein else ("Die anderen fahren ohne Pause weiter, einer von ihnen ist dann Gastgeber. Mit demselben Code kommst du wieder dazu." if net.gastgeber else "Du fährst danach allein weiter, mit deinen eigenen Einstellungen. Mit demselben Code kommst du wieder dazu."), [["Ja, beenden" if allein else "Ja, verlassen", "gefahr", func() -> void: net.leave(); _sage("", Stil.TEXT3); _baue()], ["Dableiben", "normal", Callable()]])
func _guete(nr: int) -> int: return net.anzeige.guete(nr) if net.get("anzeige") is Node else L.guete(float(net.players[net.ich if net.players[nr].gastgeber and not net.gastgeber and net.players.has(net.get("ich")) else nr].ping))
func _zeige_leute() -> void:
	if not is_instance_valid(_leute): return
	var k := ""; for nr: int in net.players: var q: Dictionary = net.players[nr]; k += "%s %s %d %s %s %s %s," % [nr, q.name, _guete(nr), q.farbe, q.cfg.get("bike", ""), fr.lage(nr) if fr else "", str(q.get("fehlt", false)) + ("x" if _stumm(nr) else "") + ("r" if _reden() else "")]
	if k == _leute_key: return
	_leute_key = k; _raus_k.titel = "Runde beenden" if net.gastgeber and net.players.size() < 2 else "Runde verlassen"
	var fok := _fokus_wer(_leute); B.leeren(_leute); (_leute.get_meta("zahl") as Label).text = "%d von %d" % [net.players.size(), int(_runde().max)]
	for nr: int in net.players:
		var q: Dictionary = net.players[nr]; var bike := str(q.cfg.get("bike", "")); var weg_: bool = q.get("fehlt", false); var r := B.reihe(18); r.custom_minimum_size.y = 78; var bi := TextureRect.new(); bi.custom_minimum_size = Vector2(122, 76); bi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; bi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; bi.mouse_filter = MOUSE_FILTER_IGNORE; if ResourceLoader.exists(MOPED % bike): bi.texture = load(MOPED % bike)
		bi.modulate = Color(.4, .4, .4) if weg_ else Color.WHITE; r.add_child(bi); r.add_child(Farbe.new(q.farbe)); var tv := B.spalte(-4); tv.size_flags_horizontal = SIZE_EXPAND_FILL; tv.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(tv); var t := Stil.label(q.name, "liste"); t.add_theme_font_size_override("font_size", Z.passend(q.name, Stil.liste(), 32, 296.0, 22)); t.clip_text = true; t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; tv.add_child(t)
		var w: Array = ["gleich wieder da"] if weg_ else [str(Game.catalog.get("bikes", {}).get(bike, {}).get("name", ""))]; if q.ich: w.append("das bist du")
		if q.gastgeber: w.append("Gastgeber")
		if fr and not q.ich and str(fr.lage(nr)) == "freund": w.append("Freund")
		if fr and not q.ich and str(fr.lage(nr)) == "fragt": w = ["will dein Freund sein"]
		var mo := Stil.label(", ".join(w), "satz_leise"); mo.clip_text = true; tv.add_child(mo); if fr and not q.ich: _freund_knoepfe(r, nr, q)
		if not q.ich and not weg_ and not Game.in_menu and ui.has_method("oeffne") and get_tree().get_first_node_in_group("rennen") and (fr == null or str(fr.lage(nr)) in ["freund", "gefragt"]): var rk := B.Knopf.new("Rennen", "leise"); rk.size_flags_vertical = SIZE_SHRINK_CENTER; rk.set_meta("wer", "rennen%d" % nr); rk.accessibility_name = "Drag Race gegen %s" % q.name; rk.pressed.connect(func() -> void: ui.oeffne("rennen", {nr = nr})); r.add_child(rk)
		if not q.ich and _reden(): var sk := B.Knopf.new("Wieder hören" if _stumm(nr) else "Stumm", "leise"); sk.size_flags_vertical = SIZE_SHRINK_CENTER; sk.set_meta("wer", "stumm%d" % nr); sk.accessibility_name = ("%s wieder hören" if _stumm(nr) else "%s nicht mehr hören") % q.name; sk.pressed.connect(func() -> void: net.stimme.setze_stumm(nr, not _stumm(nr)); _zeige_leute()); r.add_child(sk)
		if not q.ich: var le := L.Leitung.new(_guete(nr)); r.add_child(le)
		if net.gastgeber and not q.ich and net.has_method("wirf_raus"): var x := B.Knopf.new("Raus", "leise"); x.size_flags_vertical = SIZE_SHRINK_CENTER; x.set_meta("wer", "raus%d" % nr); x.accessibility_name = "%s herausnehmen" % q.name; x.pressed.connect(func() -> void: ui.frage("%s herausnehmen?" % q.name, "Er oder sie fährt danach allein weiter.", [["Herausnehmen", "gefahr", func() -> void: net.wirf_raus(nr)], ["Dabei lassen", "normal", Callable()]])); r.add_child(x)
		_leute.add_child(r)
	if net.players.size() < 2: _leute.add_child(Stil.label("Noch bist du allein. Fahr ruhig schon los, deine Freunde kommen einfach dazu.", "satz", null, true))
	_fokus_da(_leute, fok)
## Sprechen (net/stimme.gd): in dieser Runde erlaubt? Den hier stumm gestellt?
func _reden() -> bool: return is_instance_valid(net.get("stimme")) and net.stimme.erlaubt()
func _stumm(nr: int) -> bool: return is_instance_valid(net.get("stimme")) and net.stimme.stumm(nr)
func _freund_knoepfe(r: Control, nr: int, q: Dictionary) -> void:
	match str(fr.lage(nr)):
		"gefragt": r.add_child(_mittig(Stil.label("wartet auf Ja", "satz_leise")))
		"fragt":
			var j := B.Knopf.new("Ja", "haupt"); j.size_flags_vertical = SIZE_SHRINK_CENTER; j.set_meta("wer", "ja%d" % nr); j.accessibility_name = "%s als Freund annehmen" % q.name; j.pressed.connect(func() -> void: fr.will(nr)); r.add_child(j); var n := B.Knopf.new("Nein", "leise"); n.size_flags_vertical = SIZE_SHRINK_CENTER; n.set_meta("wer", "nein%d" % nr); n.pressed.connect(func() -> void: fr.nein(nr)); r.add_child(n)
		"": var w := B.Knopf.new("Freund werden", "normal"); w.size_flags_vertical = SIZE_SHRINK_CENTER; w.set_meta("wer", "ja%d" % nr); w.accessibility_name = "Mit %s Freund werden" % q.name; w.pressed.connect(func() -> void: fr.will(nr); _sage("%s bekommt jetzt die Frage. Bei Ja steht %s immer in deiner Liste." % [q.name, q.name], Stil.TEXT)); r.add_child(w)

# ------------------------------------------------------------------ Verbunden: Rennen und Spiele
func _b_spiele() -> void:
	_platz.add_child(Stil.label("Was fahren wir?", "titel2")); var c := _rolle(_platz); var gibt: Array = net.modi()
	if not net.gastgeber:
		c.add_child(_satz_label("%s startet Rennen und Spiele. Du bist dann automatisch dabei." % _gastgeber(), "satz", null, 700)); c.add_child(B.luft(10)); for m: Dictionary in gibt: c.add_child(Stil.label(m.name, "liste")); c.add_child(_satz_label(_modus_text(m), "satz_leise", null, 700)); c.add_child(B.luft(8))
		return
	var ka := B.Karten.new(gibt.map(func(m: Dictionary) -> Array: return [m.id, m.name, _modus_text(m)]), _modus); c.add_child(ka);
	ka.gewaehlt.connect(func(v: Variant) -> void: _modus = str(v); _kurs_zeile(c)); c.add_child(B.luft(6)); var wt := Stil.label("", "satz_leise", null, true); wt.name = "Text"; c.add_child(wt); _kurs_zeile(c)
	var un := B.reihe(14); _platz.add_child(un); _knopf(un, "Starten", "haupt", _starte, 64.0); if net.spielt(): _knopf(un, "Laufendes Spiel beenden", "gefahr", func() -> void: net.beende_modus(); _baue(), 64.0)
func _modus_text(m: Dictionary) -> String: return str(m.text) if str(m.text) != "" else str(MODUS_TEXT.get(m.id, ""))
func _kurs_zeile(c: Control) -> void:
	var z: Control = c.get_node_or_null("Kurs")
	if z == null:
		var o := []; for id: String in Kurse.ids(): o.append([id, str(Kurse.info(id).name)])
		z = B.auswahl("Strecke", "", _kurs, o, func(x: String) -> void: _kurs = x; _kurs_zeile(c)); z.name = "Kurs"; z.bund = true; c.add_child(z); c.move_child(z, c.get_node("Text").get_index())
	z.visible = _modus == "rennen"; var wt: Label = c.get_node_or_null("Text"); if wt: wt.text = str(Kurse.info(_kurs).text) if _modus == "rennen" else ""
func _starte() -> void:
	if _modus == "frei": net.beende_modus(); ui.schliesse_alle(); return
	if net.starte_modus(_modus, _kurs if _modus == "rennen" else ""): ui.schliesse_alle()
	else: _sage("Das ging nicht. Läuft schon etwas, oder fährt gerade niemand mit?", Stil.schlecht()); Stil.ton("ui_fehler")
