extends "res://scripts/ui/schirm.gd"
## MEHRSPIELER. Wer die Runde erstellt, bestimmt alles: erst die Seite mit den Regeln, dann "Runde starten". Alle anderen treten mit Code oder ueber die Liste im WLAN bei und sehen die Regeln, koennen sie aber nicht aendern.
##   ui.open_lobby()   ·   ui.oeffne("lobby", {reiter = 1}) = gleich zu den Regeln der laufenden Runde (Pause)
## Nicht verbunden: seite "" (Name, Runde erstellen, beitreten) oder "regeln". Verbunden: drei Reiter (Runde, Regeln, Rennen und Spiele).
## Netz: Knoten der Gruppe "net" (net/net.gd). Regeln, Vorlagen und Texte: net/regeln.gd. Aus dem Menue heraus startet ui.start_multiplayer(host|join, code, name) Welt und Verbindung, im laufenden Spiel wird net direkt gerufen.
const T2 := preload("res://scripts/ui/teil2.gd")
const Code := preload("res://scripts/net/code.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
const Kurse := preload("res://scripts/missions/kurse.gd")
const REITER := ["Runde", "Regeln", "Rennen und Spiele"]
const MODUS_SYM := {frei = "moped", rennen = "flagge", wheelie = "blitz", fangen = "person"}
const MODUS_TEXT := {frei = "Jeder fährt, wie er will. Alle sehen sich.", rennen = "Eine Strecke, ein Start, wer zuerst da ist."}
const SYMBOLE := {entspannt = "gesicht", normal = "moped", hart = "polizei", stunts = "blitz"}
const FEST := "Das legt der Gastgeber fest."
var net: Node; var seite := ""; var _platz: HBoxContainer; var _reiter: B.Reiter; var _status: Label; var _sp: HBoxContainer; var _lan: VBoxContainer; var _leute: VBoxContainer; var _name: LineEdit; var _rname: LineEdit; var _code: LineEdit; var _beitritt: B.Knopf; var _t := 0.0; var _lan_key := ""; var _leute_key := ""; var _war_an := false; var _warte := false; var _kurs := "altstadt"; var _modus := "frei"; var _ziel: Control; var _punkt: Kreis
var _r := {}                                 ## Entwurf der neuen Runde {name, max, privat, regeln}
var _zeilen := {}; var _vorlagen := {}; var _mehr_auf := false; var _netz_stand := ""; var _codes_auf := false

class Kreis extends Control:
	var farbe := Stil.TEXT3; var dreht := false; var _w := 0.0
	func _init() -> void: custom_minimum_size = Vector2(26, 26); mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _process(dt: float) -> void: if dreht: _w += minf(dt, .05) * 5.0; queue_redraw()
	func _draw() -> void:
		if dreht: draw_arc(size * .5, 9, _w, _w + 4.2, 24, Stil.AKZENT, 3, true)
		else: draw_circle(size * .5, 6, farbe, true, -1, true)

func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	kopf("Mehrspieler", "Bis zu 8 Leute auf derselben Karte"); _reiter = B.Reiter.new(REITER, 26); _reiter.visible = false; inhalt.add_child(_reiter); _reiter.gewechselt.connect(func(_i: int) -> void: _baue())
	_platz = B.reihe(24); _platz.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(_platz); var f := B.Flaeche.new(12, Color(1, 1, 1, .05)); f.innen_rand(18, 10); inhalt.add_child(f); _sp = B.reihe(12); f.add_child(_sp); _punkt = Kreis.new(); _sp.add_child(_punkt); _status = Stil.label("Nicht verbunden", "text"); _status.size_flags_horizontal = SIZE_EXPAND_FILL; _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _status.custom_minimum_size.x = 600; _sp.add_child(_status)
func auf(d: Dictionary) -> void:
	net = get_tree().get_first_node_in_group("net"); if net and not net.has_method("host"): net = null
	Events.net_status.connect(_netz); Game.regeln_neu.connect(_regeln_neu); if net: for s: String in ["geaendert", "player_joined", "player_left"]: if net.has_signal(s): net.connect(s, _anders)
	if _an(): _reiter.setze(int(d.get("reiter", 0)), false); _sage("Du bist der Gastgeber." if net.gastgeber else "Du fährst mit.", Stil.gut())
	_baue(true)
func zu() -> void:
	_merke_name(); if Events.net_status.is_connected(_netz): Events.net_status.disconnect(_netz)
	if Game.regeln_neu.is_connected(_regeln_neu): Game.regeln_neu.disconnect(_regeln_neu)
	if is_instance_valid(net): for s: String in ["geaendert", "player_joined", "player_left"]: if net.has_signal(s) and net.is_connected(s, _anders): net.disconnect(s, _anders)
func wieder() -> void: _baue()
func zurueck() -> bool:
	if seite == "" or _an(): return false
	_merke_name(); seite = ""; _baue(); return true
func blaettern(d: int) -> void: if _an(): _reiter.blaettern(d)
func fokus_start() -> Control:
	if _an(): var u := erster(_platz); return u
	if seite == "regeln": return _platz.get_meta("start")
	return _beitritt.get_meta("host")
func _an() -> bool: return net != null and bool(net.get("online"))
func _darf() -> bool: return not _an() or bool(net.gastgeber)
func _anders(_a: Variant = null) -> void: _t = 0.0
## Meldungen vom Netz. Neu gebaut wird nur, wenn sich wirklich etwas am Aufbau aendert, sonst springt dem Gastgeber die Liste unter der Hand weg
func _netz(t: String, ok: bool) -> void: _warte = false; _sage(t, Stil.gut() if ok else Stil.WARNUNG); if _an() != _war_an or _an() and _reiter.i == 0 and _stand() != _netz_stand: _baue()
func _stand() -> String: return "%s %s" % [net.get("internet"), net.codes().size()] if _an() else ""
func _sage(t: String, f: Color, dreht := false) -> void: _status.text = t; _punkt.farbe = f; _punkt.dreht = dreht; _punkt.queue_redraw()
func _merke_name() -> void:
	if is_instance_valid(_name) and _name.text.strip_edges() != "" and _name.text.strip_edges() != str(Game.settings.get("name", "")): Game.settings.name = _name.text.strip_edges().left(16); Game.save_settings()
	if is_instance_valid(_rname): _runde_setze("name", _rname.text.strip_edges().left(24))
func _process(dt: float) -> void:
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus()
		_ziel = null
	_t -= minf(dt / maxf(Engine.time_scale, .05), .1); if _t > 0.0 or net == null: return
	_t = .8; if _an() != _war_an or _an() and _reiter.i == 0 and _stand() != _netz_stand: _baue(); return
	if _an(): _zeige_leute()
	else: _zeige_lan()
func _spalte(b: float, dehnt := false) -> VBoxContainer:
	var g := B.Glas.new(26); g.custom_minimum_size.x = b; if dehnt: g.size_flags_horizontal = SIZE_EXPAND_FILL
	_platz.add_child(g); var av := B.spalte(12); g.add_child(av); var ro := B.rolle(); av.add_child(ro); var u := B.spalte(10); av.add_child(u); var m := B.rand(0, 0, 10, 0); m.size_flags_horizontal = SIZE_EXPAND_FILL; ro.add_child(m); var v := B.spalte(14); m.add_child(v); v.set_meta("unten", u); v.set_meta("rolle", ro); v.child_entered_tree.connect(_fest.bind(b - 64.0)); return v
static func _fest(n: Node, b: float) -> void:
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = b
	elif n is HBoxContainer: for c in n.get_children(): if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: c.custom_minimum_size.x = b - 34.0
func _knopf(z: Node, t: String, art: String, tu: Callable, sym := "") -> B.Knopf: var k := B.Knopf.new(t, art, sym); k.size_flags_horizontal = SIZE_EXPAND_FILL; k.pressed.connect(tu); z.add_child(k); return k
func _baue(erst := false) -> void:
	_merke_name(); var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var war := fo == null or is_ancestor_of(fo); _war_an = _an(); _lan_key = "-"; _leute_key = "-"; _zeilen = {}; _vorlagen = {}; _name = null; _rname = null; _leute = null; _lan = null; B.leeren(_platz); _reiter.visible = _war_an; _netz_stand = _stand()
	if _war_an:
		seite = ""; [_b_runde, _b_regeln, _b_spiele][_reiter.i].call()
	elif seite == "regeln": _b_regeln()
	else: _b_start()
	if war and not erst: _ziel = fokus_start()
	if erst: for i in _platz.get_child_count(): Stil.herein(_platz.get_child(i), Vector2(0, 18), .05 * i)

# ------------------------------------------------------------------ Noch nicht verbunden
func _b_start() -> void:
	var a := _spalte(560); a.add_child(Stil.label("Dein Name", "kopf")); var f: Array = T2.feld("So sehen dich die anderen", str(Game.settings.get("name", "")), "Dein Spitzname", 16); a.add_child(f[0]); _name = f[1]; a.add_child(B.trenner()); a.add_child(Stil.label("Eigene Runde", "kopf")); a.add_child(Stil.label("Du bestimmst die Regeln. Deine Freunde kommen mit einem Code dazu.", "text", Stil.TEXT2, true)); var h := _knopf(a, "Runde erstellen", "haupt", func() -> void: _merke_name(); seite = "regeln"; _r = Regeln.gemerkt(); _baue(), "leute"); h.disabled = net == null
	a.add_child(B.trenner()); a.add_child(Stil.label("Gut zu wissen", "kopf")); for t: String in ["Im selben WLAN taucht die Runde rechts von allein auf.", "Übers Internet braucht ihr den Code. Ob das bei dir geht, prüft das Spiel, sobald die Runde läuft.", "Alle brauchen dieselbe Version vom Spiel."]: a.add_child(T2.punkt("info", t, Stil.TEXT2, "leise"))
	var b := _spalte(600, true); b.add_child(Stil.label("Bei Freunden mitfahren", "kopf")); var g: Array = T2.feld("Code", "", "z. B. K7M2-PX4Q", 40); b.add_child(g[0]); _code = g[1]; var satz := "Den Code bekommst du von dem, der die Runde erstellt hat."; var grund := Stil.label(satz, "hinweis", null, true); b.add_child(grund)
	_beitritt = _knopf(b, "Beitreten", "normal", func() -> void: _join(_code.text), "tuer"); _beitritt.set_meta("host", h if not h.disabled else _beitritt); _beitritt.disabled = true
	_code.text_changed.connect(func(t: String) -> void: var q: Dictionary = Code.lies(t); _beitritt.disabled = not q.ok or net == null; grund.text = "Sieht gut aus." if q.ok else (satz if t.strip_edges().length() < 4 else str(q.grund)); grund.add_theme_color_override("font_color", Stil.gut() if q.ok else Stil.TEXT2)); _code.text_submitted.connect(func(t: String) -> void: if not _beitritt.disabled: _join(t))
	b.add_child(B.trenner()); b.add_child(Stil.label("Runden in deinem WLAN", "kopf")); _lan = B.spalte(8); b.add_child(_lan); _zeige_lan()
	if net == null: _sage("Mehrspieler ist gerade nicht verfügbar.", Stil.WARNUNG)
	elif not _warte and _status.text in ["", "Nicht verbunden", "Du fährst mit.", "Du bist der Gastgeber.", "Stell erst die Regeln ein. Danach startest du die Runde."]: _sage("Nicht verbunden", Stil.TEXT3)
func _zeige_lan() -> void:
	if not is_instance_valid(_lan): return
	var l: Array = net.get_lan_games() if net and net.has_method("get_lan_games") else []; var k := str(l); if k == _lan_key: return
	_lan_key = k; B.leeren(_lan)
	for q: Dictionary in l:
		var voll := int(q.get("n", 1)) >= int(q.get("max", 8)); var ok: bool = q.get("passt", true) and not voll; var regeln := str(q.get("regeln", "")); var info := str(q.get("modus", "Freie Fahrt")) + (" · Regeln: " + regeln if regeln != "" else "")
		var p := T2.Posten.new("leute", str(q.get("runde", "")) if str(q.get("runde", "")) != "" else str(q.get("name", "Spiel")), "Andere Spielversion. Ladet euch beide die neueste." if not q.get("passt", true) else ("Voll" if voll else info), "%d/%d" % [int(q.get("n", 1)), int(q.get("max", 8))], 66); p.gesperrt = not ok; p.disabled = not ok; p.pressed.connect(_join.bind(str(q.get("code", q.get("ip", ""))))); _lan.add_child(p)
	if l.is_empty(): var t := Stil.label("Gerade keine gefunden. Die Liste sucht von allein weiter.", "text", Stil.TEXT2, true); t.custom_minimum_size.x = 520; _lan.add_child(t)
func _host() -> void:
	_merke_name(); if _warte or net == null: return
	if not _r.is_empty(): Regeln.merke(_r, _r.regeln)
	if _frag_moped(_host): return
	_warte = true; _sage("Deine Runde wird gestartet", Stil.AKZENT, true)
	if ui.im_spiel:
		await net.host(); _warte = false; if is_inside_tree(): _reiter.setze(0, false); _baue(); if _an(): _sage("Deine Runde läuft. Schick deinen Freunden den Code.", Stil.gut())
	else: ui.los(ui.start_multiplayer, ["host", "", str(Game.settings.get("name", ""))])
## Noch kein eigenes Moped gewaehlt (kein Spielstand oder einer aus 0.1): erst fragen, dann geht es hier von selbst weiter
func _frag_moped(danach: Callable) -> bool:
	if ui.im_spiel or not Game.start_fehlt() or not ui.gibt("startwahl"): return false
	ui.oeffne("startwahl", {danach = danach}); return true
func _join(ziel: String) -> void:
	_merke_name(); if _warte or net == null or _frag_moped(_join.bind(ziel)): return
	_warte = true; _sage("Verbinde", Stil.AKZENT, true)
	if ui.im_spiel:
		await net.join(ziel); _warte = false; if is_inside_tree(): _reiter.setze(0, false); _baue(); if _an(): _sage("Verbunden", Stil.gut())
	else: ui.los(ui.start_multiplayer, ["join", ziel, str(Game.settings.get("name", ""))])

# ------------------------------------------------------------------ Regeln: Entwurf vor dem Start, laufende Runde, oder nur ansehen
func _regeln() -> Dictionary: return Game.runden_regeln if _an() and not Game.runden_regeln.is_empty() else (_r.regeln if _r.has("regeln") else Regeln.gemerkt().regeln)
func _runde() -> Dictionary: var x: Variant = net.get("runde") if _an() else _r; return x if x is Dictionary and x.has("max") else Regeln.runde_pruefe({})
func _setze(k: String, v: Variant) -> void:
	if not _darf(): return
	if _an(): Game.setze_regel(k, v); _sage("Gilt ab sofort für alle.", Stil.gut())
	else: _r.regeln[k] = v
	_regeln_neu()
func _runde_setze(k: String, v: Variant) -> void:
	if _an():
		if net.gastgeber and net.has_method("setze_runde_") and not (k == "name" and str(v) == ""): net.setze_runde_(k, v)
	elif not _r.is_empty(): _r[k] = v
func _vorlage(v: String) -> void:
	var neu: Dictionary = Regeln.VORLAGEN[v].regeln
	for k: String in neu:
		if _an(): Game.setze_regel(k, neu[k])
		else: _r.regeln[k] = neu[k]
	Stil.ton("ui_klick"); if _an(): _sage("Neue Regeln: %s. Gilt ab sofort für alle." % Regeln.VORLAGEN[v].name, Stil.gut())
	_regeln_neu()
## Anzeige nachziehen, ohne neu zu bauen: Der Gastgeber stellt um, oder dieselbe Regel wurde in den Einstellungen geaendert
func _regeln_neu() -> void:
	if _zeilen.is_empty(): return
	var r := _regeln(); var v := Regeln.vorlage_von(r); for k: String in _zeilen: var z: B.Zeile = _zeilen[k]; if is_instance_valid(z): z.wert = r.get(k); if not _darf(): z.gesperrt = _satz(k, r.get(k))
	for k: String in _vorlagen: var p: T2.Posten = _vorlagen[k]; if is_instance_valid(p) and p.an != (k == v): p.an = k == v; p.queue_redraw()
	var l: Variant = _platz.get_meta("eigen", null); if is_instance_valid(l): l.text = "Regeln: " + Regeln.kurz(r) if not _darf() else ("Eigene Mischung" if v == "" else "Du kannst rechts alles einzeln ändern.")
func _b_regeln() -> void:
	var darf := _darf(); var r := _regeln(); var ru := _runde(); var a := _spalte(600); var un: Control = a.get_meta("unten"); var hin := Stil.label("", "leise", Stil.TEXT2, true); _platz.set_meta("eigen", hin)
	if darf:
		a.add_child(Stil.label("Wie wollt ihr fahren?", "kopf")); var vv := B.spalte(8); a.add_child(vv)
		for v: String in Regeln.VORLAGEN: var p := T2.Posten.new(SYMBOLE[v], Regeln.VORLAGEN[v].name, Regeln.VORLAGEN[v].text, "", 64); p.pressed.connect(_vorlage.bind(v)); vv.add_child(p); _vorlagen[v] = p
		a.add_child(hin); a.add_child(B.trenner()); var f: Array = T2.feld("Name der Runde", str(ru.name), "Runde von %s" % str(Game.settings.get("name", "Fahrer")), 24); _rname = f[1]; a.add_child(f[0])
		a.add_child(B.auswahl("Wie viele Leute", "Dich mitgezählt.", int(ru.max), range(2, Regeln.MAX + 1).map(func(i: int) -> Array: return [i, "%d Leute" % i]), func(x: Variant) -> void: _runde_setze("max", int(x))))
		a.add_child(B.schalter("Nur mit Code", "Nicht in der Liste im WLAN.", bool(ru.privat), func(x: Variant) -> void: _runde_setze("privat", bool(x))))
		if not _an(): var st := _knopf(un, "Runde starten", "haupt", _host, "los"); _platz.set_meta("start", _vorlagen.get(Regeln.vorlage_von(r), st))
		if not _an(): _sage("Stell erst die Regeln ein. Danach startest du die Runde.", Stil.AKZENT)
	else:
		a.add_child(Stil.label(ru.name if ru.name != "" else "Diese Runde", "kopf")); a.add_child(hin); a.add_child(T2.punkt("schloss_zu", "%s hat die Runde erstellt und legt die Regeln fest. Du kannst sie ansehen, aber nicht ändern." % _gastgeber(), Stil.AKZENT, "text")); a.add_child(T2.punkt("info", "Ändert sich etwas, bekommst du sofort eine Meldung.", Stil.TEXT2, "text")); a.add_child(T2.punkt("info", "Verlässt du die Runde, gelten wieder deine eigenen Einstellungen.", Stil.TEXT2, "text"))
	if _an(): _knopf(un, "Weiterfahren", "haupt" if not darf else "normal", func() -> void: ui.schliesse_alle(), "los")
	var b := _spalte(760, true); b.add_theme_constant_override("separation", 6); b.add_child(Stil.label("Alle Regeln" if not darf else "Einzeln einstellen", "kopf")); var zu_: Array = []; var ab := B.aktion("Mehr", "Zusammenstöße, Tuning und Nitro.", Callable(), "pfeil_u")
	for i in Regeln.FELDER.size():
		var f: Array = Regeln.FELDER[i]; var k: String = f[0]; if i == Regeln.IMMER: b.add_child(ab)
		var z := B.auswahl(f[1], "", r.get(k), f[2], func(v: Variant) -> void: _setze(k, v)); if not darf: z.gesperrt = _satz(k, r.get(k))
		b.add_child(z); _zeilen[k] = z; if i >= Regeln.IMMER: zu_.append(z); z.visible = _mehr_auf
	ab.titel = "Weniger" if _mehr_auf else "Mehr"; ab.symbol = "pfeil_o" if _mehr_auf else "pfeil_u"
	ab.pressed.connect(func() -> void: _mehr_auf = not _mehr_auf; ab.titel = "Weniger" if _mehr_auf else "Mehr"; ab.symbol = "pfeil_o" if _mehr_auf else "pfeil_u"; ab.queue_redraw(); for z: Control in zu_: z.visible = _mehr_auf)
	_regeln_neu()
## Gaeste sehen im gesperrten Feld, was die Regel bedeutet. Wer sie festlegt, steht links
func _satz(k: String, w: Variant) -> String:
	var n := Regeln.wert_name(k, w); for o: Array in Regeln.feld(k)[2]: if o[1] == n: return o[2]
	return FEST
func _gastgeber() -> String:
	for q: Dictionary in net.players.values(): if q.gastgeber: return q.name
	return "Der Gastgeber"

# ------------------------------------------------------------------ Verbunden: Code und Leute
func _b_runde() -> void:
	var a := _spalte(620); var cs: Array = net.codes(); var ru := _runde(); a.add_child(Stil.label(ru.name if str(ru.name) != "" else ("Deine Runde" if net.gastgeber else "Verbunden"), "kopf"))
	if cs.size(): a.add_child(_code_feld(cs[0], true))
	if net.gastgeber:
		var inet := str(net.get("internet"))
		if inet == "": var w := B.reihe(12); var kr := Kreis.new(); kr.dreht = true; w.add_child(kr); w.add_child(Stil.label("Das Spiel prüft gerade, ob Freunde auch übers Internet hereinkommen.", "leise", Stil.TEXT2, true)); a.add_child(w)
		elif inet == "ja": a.add_child(T2.punkt("haken", "Freunde können von überall mitfahren.", Stil.gut(), "text"))
		else:
			a.add_child(T2.punkt("warnung", "Übers Internet kommt gerade keiner zu dir herein: Dein Router lässt es nicht zu. Das könnt ihr tun:", Stil.WARNUNG, "text")); var l: Array = net.rat() if net.has_method("rat") else []; for i in l.size(): a.add_child(T2.punkt("pfeil_r", l[i], Stil.AKZENT, "leise"))
		if cs.size() > 1:
			var alle := B.spalte(8); alle.visible = _codes_auf; for c: Dictionary in cs.slice(1): alle.add_child(_code_feld(c, false))
			var k := B.aktion("Andere Codes", "Fürs WLAN oder für Radmin VPN.", func() -> void: _codes_auf = not _codes_auf; alle.visible = _codes_auf, "pfeil_u"); a.add_child(k); a.add_child(alle)
	else: a.add_child(T2.punkt("info", "Mit diesem Code können noch mehr Freunde dazukommen.", Stil.TEXT2, "leise"))
	var un: Control = a.get_meta("unten"); _knopf(un, "Weiterfahren", "haupt", func() -> void: ui.schliesse_alle(), "los"); _knopf(un, "Runde beenden" if net.gastgeber else "Runde verlassen", "gefahr", func() -> void: ui.frage("Runde beenden?" if net.gastgeber else "Runde verlassen?", "Alle Mitspieler fahren danach allein weiter." if net.gastgeber else "Du fährst danach allein weiter, mit deinen eigenen Einstellungen.", [["Ja, trennen", "gefahr", func() -> void: net.leave(); _baue()], ["Dableiben", "normal", Callable()]]), "tuer")
	var b := _spalte(560, true); b.add_child(Stil.label("Mit dabei", "kopf")); _leute = B.spalte(8); b.add_child(_leute); _zeige_leute(); var ub: Control = b.get_meta("unten"); ub.add_child(B.trenner()); ub.add_child(Stil.label("Schnell zurufen", "leise", Stil.TEXT)); var g := HFlowContainer.new(); g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); ub.add_child(g); var spr: Array = net.get("SCHNELL") if net.get("SCHNELL") is Array else []
	for i in spr.size(): var k := B.Knopf.new(spr[i], "normal"); k.pressed.connect(func() -> void: net.schnell(i); Stil.ton("ui_klick"); _sage("Gerufen: %s" % spr[i], Stil.gut())); g.add_child(k)
func _code_feld(c: Dictionary, gross: bool) -> Control:
	var f := B.Flaeche.new(18 if gross else 12, Color(1, 1, 1, .06)); var v := B.spalte(2); f.add_child(v); v.add_child(Stil.label(("Code zum Weitergeben  ·  " if gross and net.gastgeber else "") + str(c.name), "klein")); var r := B.reihe(12); v.add_child(r); var t := Stil.label(c.code, "zahl", Stil.AKZENT); if gross: t.add_theme_font_size_override("font_size", 44)
	t.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(t); var k := B.Knopf.new("Kopieren", "normal", "zeitung"); k.size_flags_vertical = SIZE_SHRINK_CENTER; k.pressed.connect(func() -> void: DisplayServer.clipboard_set(c.code); Stil.ton("ui_erfolg"); _sage("Code kopiert. Schick ihn jetzt deinen Freunden.", Stil.gut())); r.add_child(k); if str(c.text) != "": v.add_child(Stil.label(c.text, "hinweis"))
	return f
func _zeige_leute() -> void:
	if not is_instance_valid(_leute): return
	var k := ""; for nr: int in net.players: var q: Dictionary = net.players[nr]; k += "%s %s %d %s %s," % [nr, q.name, int(q.ping) / 20, q.farbe, q.cfg.get("bike", "")]
	if k == _leute_key: return
	_leute_key = k; B.leeren(_leute)
	for nr: int in net.players:
		var q: Dictionary = net.players[nr]; var f := B.Flaeche.new(12, Color(1, 1, 1, .05)); var r := B.reihe(12); f.add_child(r); var p := Kreis.new(); p.farbe = q.farbe; r.add_child(p); var t := Stil.label(q.name, "fett"); r.add_child(t); var mo := Stil.label(str(Game.catalog.get("bikes", {}).get(q.cfg.get("bike", ""), {}).get("name", "")), "leise", Stil.TEXT3); mo.size_flags_horizontal = SIZE_EXPAND_FILL; mo.clip_text = true; r.add_child(mo); if q.gastgeber: r.add_child(T2.Marke.new("Gastgeber", Stil.AKZENT, 16))
		if q.ich: r.add_child(T2.Marke.new("Du", Stil.TEXT2, 16))
		if not q.gastgeber: var ms := int(q.ping); r.add_child(Stil.label("%d ms" % ms, "leise", Stil.gut() if ms < 80 else (Stil.WARNUNG if ms < 180 else Stil.schlecht())))
		if net.gastgeber and not q.ich and net.has_method("wirf_raus"): var x := B.Knopf.new("", "normal", "zu"); x.accessibility_name = "%s herausnehmen" % q.name; x.tooltip_text = "Aus der Runde nehmen"; x.pressed.connect(func() -> void: ui.frage("%s herausnehmen?" % q.name, "Er oder sie fährt danach allein weiter.", [["Herausnehmen", "gefahr", func() -> void: net.wirf_raus(nr)], ["Dabei lassen", "normal", Callable()]])); r.add_child(x)
		_leute.add_child(f)

# ------------------------------------------------------------------ Verbunden: Rennen und Spiele
func _b_spiele() -> void:
	var c := _spalte(760); c.add_child(Stil.label("Was fahren wir?", "kopf"))
	if not net.gastgeber: c.add_child(Stil.label("Rennen und Spiele startet der Gastgeber. Du machst automatisch mit.", "text", Stil.TEXT2, true))
	for m: Dictionary in net.modi():
		var p := T2.Posten.new(MODUS_SYM.get(m.id, "flagge"), m.name, str(m.text) if str(m.text) != "" else str(MODUS_TEXT.get(m.id, "")), "", 68); p.an = _modus == m.id and net.gastgeber; p.gesperrt = not net.gastgeber; p.disabled = p.gesperrt; p.pressed.connect(func() -> void:
			_modus = m.id; for q in c.get_children(): if q is T2.Posten: q.an = q == p; q.queue_redraw()
			_kurs_zeile(c)); c.add_child(p)
	var un: Control = c.get_meta("unten")
	if not net.gastgeber: _knopf(un, "Weiterfahren", "haupt", func() -> void: ui.schliesse_alle(), "los"); _platz.add_child(B.fuell()); return
	var wt := Stil.label("", "leise", null, true); wt.name = "Text"; c.add_child(wt); _kurs_zeile(c); _knopf(un, "Starten", "haupt", _starte, "flagge"); if net.spielt(): _knopf(un, "Laufendes Spiel beenden", "gefahr", func() -> void: net.beende_modus(); _baue(), "zu")
	_platz.add_child(B.fuell())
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
