extends "res://scripts/ui/schirm.gd"
## MEHRSPIELER: Spiel aufmachen oder beitreten (Code, IP-Adresse oder Liste im eigenen Netz). Im Spiel: Mitspieler, Codes zum Weitergeben, Spielmodus, schnelle Sprueche.
##   ui.open_lobby()
## Netz: Knoten der Gruppe "net" (net/net.gd). Aus dem Menue heraus startet ui.start_multiplayer(host|join, code, name) Welt und Verbindung, im laufenden Spiel wird net direkt gerufen.
const T2 := preload("res://scripts/ui/teil2.gd")
const Code := preload("res://scripts/net/code.gd")
const Kurse := preload("res://scripts/missions/kurse.gd")
const MODUS_SYM := {frei = "moped", rennen = "flagge", wheelie = "blitz", fangen = "person"}
const MODUS_TEXT := {frei = "Jeder fährt, wie er will. Alle sehen sich.", rennen = "Eine Strecke, ein Start, wer zuerst da ist."}
var net: Node; var _platz: HBoxContainer; var _status: Label; var _sp: HBoxContainer; var _lan: VBoxContainer; var _leute: VBoxContainer; var _name: LineEdit; var _code: LineEdit; var _beitritt: B.Knopf; var _t := 0.0; var _lan_key := ""; var _leute_key := ""; var _war_an := false; var _warte := false; var _kurs := "altstadt"; var _modus := "frei"; var _ziel: Control; var _punkt: Kreis

class Kreis extends Control:
	var farbe := Stil.TEXT3; var dreht := false; var _w := 0.0
	func _init() -> void: custom_minimum_size = Vector2(26, 26); mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _process(dt: float) -> void: if dreht: _w += minf(dt, .05) * 5.0; queue_redraw()
	func _draw() -> void:
		if dreht: draw_arc(size * .5, 9, _w, _w + 4.2, 24, Stil.AKZENT, 3, true)
		else: draw_circle(size * .5, 6, farbe, true, -1, true)

func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	kopf("Mehrspieler", "Bis zu 8 Leute auf derselben Karte"); _platz = B.reihe(24); _platz.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(_platz); var f := B.Flaeche.new(12, Color(1, 1, 1, .05)); f.innen_rand(18, 10); inhalt.add_child(f); _sp = B.reihe(12); f.add_child(_sp); _punkt = Kreis.new(); _sp.add_child(_punkt); _status = Stil.label("Nicht verbunden", "text"); _status.size_flags_horizontal = SIZE_EXPAND_FILL; _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _status.custom_minimum_size.x = 600; _sp.add_child(_status)
func auf(_d: Dictionary) -> void:
	net = get_tree().get_first_node_in_group("net"); if net and not net.has_method("host"): net = null
	Events.net_status.connect(_netz); if net: for s: String in ["geaendert", "player_joined", "player_left"]: if net.has_signal(s): net.connect(s, _anders)
	_baue(true)
func zu() -> void:
	_merke_name(); if Events.net_status.is_connected(_netz): Events.net_status.disconnect(_netz)
	if is_instance_valid(net): for s: String in ["geaendert", "player_joined", "player_left"]: if net.has_signal(s) and net.is_connected(s, _anders): net.disconnect(s, _anders)
func wieder() -> void: _baue()
func fokus_start() -> Control: return erster(_platz) if _an() else _beitritt.get_meta("host")
func _an() -> bool: return net != null and bool(net.get("online"))
func _anders(_a: Variant = null) -> void: _t = 0.0
func _netz(t: String, ok: bool) -> void: _warte = false; _sage(t, Stil.gut() if ok else Stil.WARNUNG); _baue()
func _sage(t: String, f: Color, dreht := false) -> void: _status.text = t; _punkt.farbe = f; _punkt.dreht = dreht; _punkt.queue_redraw()
func _merke_name() -> void:
	if is_instance_valid(_name) and _name.text.strip_edges() != "" and _name.text.strip_edges() != str(Game.settings.get("name", "")): Game.settings.name = _name.text.strip_edges().left(16); Game.save_settings()
func _process(dt: float) -> void:
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus()
		_ziel = null
	_t -= minf(dt / maxf(Engine.time_scale, .05), .1); if _t > 0.0 or net == null: return
	_t = .8; if _an() != _war_an: _baue(); return
	if _an(): _zeige_leute()
	else: _zeige_lan()
func _spalte(b: float, dehnt := false) -> VBoxContainer:
	var g := B.Glas.new(26); g.custom_minimum_size.x = b; if dehnt: g.size_flags_horizontal = SIZE_EXPAND_FILL
	_platz.add_child(g); var av := B.spalte(12); g.add_child(av); var ro := B.rolle(); av.add_child(ro); var u := B.spalte(10); av.add_child(u); var m := B.rand(0, 0, 10, 0); m.size_flags_horizontal = SIZE_EXPAND_FILL; ro.add_child(m); var v := B.spalte(14); m.add_child(v); v.set_meta("unten", u); v.child_entered_tree.connect(_fest.bind(b - 64.0)); return v
static func _fest(n: Node, b: float) -> void:
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = b
	elif n is HBoxContainer: for c in n.get_children(): if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: c.custom_minimum_size.x = b - 34.0
func _knopf(z: Node, t: String, art: String, tu: Callable, sym := "") -> B.Knopf: var k := B.Knopf.new(t, art, sym); k.size_flags_horizontal = SIZE_EXPAND_FILL; k.pressed.connect(tu); z.add_child(k); return k
func _baue(erst := false) -> void:
	_merke_name(); var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var war := fo == null or is_ancestor_of(fo); _war_an = _an(); _lan_key = "-"; _leute_key = "-"; B.leeren(_platz)
	if _war_an: _b_online()
	else: _b_offline()
	if war and not erst: _ziel = fokus_start()
	if erst: for i in _platz.get_child_count(): Stil.herein(_platz.get_child(i), Vector2(0, 18), .05 * i)

# ------------------------------------------------------------------ Noch nicht verbunden
func _b_offline() -> void:
	var a := _spalte(560); a.add_child(Stil.label("Dein Name", "kopf")); var f: Array = T2.feld("So sehen dich die anderen", str(Game.settings.get("name", "")), "Dein Spitzname", 16); a.add_child(f[0]); _name = f[1]; a.add_child(B.trenner()); a.add_child(Stil.label("Selbst ein Spiel aufmachen", "kopf")); a.add_child(Stil.label("Du bekommst einen Code. Schick ihn deinen Freunden, dann fahren alle in deiner Welt mit.", "text", Stil.TEXT2, true)); var h := _knopf(a, "Spiel aufmachen", "haupt", _host, "leute"); h.disabled = net == null
	a.add_child(B.trenner()); a.add_child(Stil.label("Es klappt nicht?", "kopf")); a.add_child(T2.punkt("info", "Alle brauchen dieselbe Version vom Spiel.", Stil.TEXT2, "leise")); a.add_child(T2.punkt("info", "Im selben WLAN geht es immer. Übers Internet muss der Router von dem mitspielen, der das Spiel aufmacht.", Stil.TEXT2, "leise")); a.add_child(T2.punkt("info", "Wenn nicht: Alle installieren Radmin VPN oder Hamachi. Danach steht hier ein VPN-Code.", Stil.TEXT2, "leise"))
	var b := _spalte(600, true); b.add_child(Stil.label("Bei Freunden mitfahren", "kopf")); var g: Array = T2.feld("Code oder IP-Adresse", "", "z. B. K7M2-PX4Q-9A", 40); b.add_child(g[0]); _code = g[1]; var grund := Stil.label("Den Code bekommst du von dem, der das Spiel aufgemacht hat.", "hinweis", null, true); b.add_child(grund)
	_beitritt = _knopf(b, "Beitreten", "normal", func() -> void: _join(_code.text), "tuer"); _beitritt.set_meta("host", h if not h.disabled else _beitritt); _beitritt.disabled = true
	_code.text_changed.connect(func(t: String) -> void: var q: Dictionary = Code.lies(t); _beitritt.disabled = not q.ok or net == null; grund.text = "Sieht gut aus." if q.ok else ("Den Code bekommst du von dem, der das Spiel aufgemacht hat." if t.strip_edges().length() < 4 else str(q.grund)); grund.add_theme_color_override("font_color", Stil.gut() if q.ok else Stil.TEXT2)); _code.text_submitted.connect(func(t: String) -> void: if not _beitritt.disabled: _join(t))
	b.add_child(B.trenner()); b.add_child(Stil.label("Spiele in deinem Netz", "kopf")); _lan = B.spalte(8); b.add_child(_lan); _zeige_lan()
	if net == null: _sage("Mehrspieler ist gerade nicht verfügbar.", Stil.WARNUNG)
	elif not _warte and _status.text in ["", "Nicht verbunden"]: _sage("Nicht verbunden", Stil.TEXT3)
func _zeige_lan() -> void:
	if not is_instance_valid(_lan): return
	var l: Array = net.get_lan_games() if net and net.has_method("get_lan_games") else []; var k := str(l); if k == _lan_key: return
	_lan_key = k; B.leeren(_lan)
	for q: Dictionary in l:
		var voll := int(q.get("n", 1)) >= int(q.get("max", 8)); var ok: bool = q.get("passt", true) and not voll; var p := T2.Posten.new("leute", str(q.get("name", "Spiel")), "Andere Spielversion" if not q.get("passt", true) else ("Voll" if voll else str(q.get("modus", "Freie Fahrt"))), "%d/%d" % [int(q.get("n", 1)), int(q.get("max", 8))], 66); p.gesperrt = not ok; p.disabled = not ok; p.pressed.connect(_join.bind(str(q.get("code", q.get("ip", ""))))); _lan.add_child(p)
	if l.is_empty(): var t := Stil.label("Gerade keins gefunden. Die Liste sucht von allein weiter.", "text", Stil.TEXT2, true); t.custom_minimum_size.x = 520; _lan.add_child(t)
func _host() -> void:
	_merke_name(); if _warte or net == null: return
	_warte = true; _sage("Dein Spiel wird aufgemacht", Stil.AKZENT, true)
	if ui.im_spiel:
		await net.host(); _warte = false; if is_inside_tree(): _baue(); if _an(): _sage("Verbunden", Stil.gut())
	else: ui.los(ui.start_multiplayer, ["host", "", _name.text.strip_edges()])
func _join(ziel: String) -> void:
	_merke_name(); if _warte or net == null: return
	_warte = true; _sage("Verbinde", Stil.AKZENT, true)
	if ui.im_spiel:
		await net.join(ziel); _warte = false; if is_inside_tree(): _baue(); if _an(): _sage("Verbunden", Stil.gut())
	else: ui.los(ui.start_multiplayer, ["join", ziel, _name.text.strip_edges()])

# ------------------------------------------------------------------ Verbunden
func _b_online() -> void:
	var a := _spalte(520); a.add_child(Stil.label("Code zum Weitergeben" if net.gastgeber else "Verbunden", "kopf"))
	for c: Dictionary in net.codes():
		var f := B.Flaeche.new(16, Color(1, 1, 1, .06)); a.add_child(f); var v := B.spalte(2); f.add_child(v); v.add_child(Stil.label(c.name, "klein")); var r := B.reihe(12); v.add_child(r); var t := Stil.label(c.code, "zahl", Stil.AKZENT); t.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(t); var k := B.Knopf.new("Kopieren", "normal", "zeitung"); k.pressed.connect(func() -> void: DisplayServer.clipboard_set(c.code); Stil.ton("ui_erfolg"); _sage("Code kopiert. Jetzt in den Chat einfügen.", Stil.gut())); r.add_child(k); if str(c.text) != "": v.add_child(Stil.label(c.text, "hinweis"))
	if net.gastgeber and str(net.get("internet")) == "nein": a.add_child(T2.punkt("warnung", "Dein Router lässt keine Verbindung von außen zu. Nutzt Radmin VPN, Hamachi oder dasselbe WLAN.", Stil.WARNUNG, "leise"))
	var un: Control = a.get_meta("unten"); _knopf(un, "Weiterfahren", "haupt", func() -> void: ui.schliesse_alle(), "los"); _knopf(un, "Spiel schließen" if net.gastgeber else "Verlassen", "gefahr", func() -> void: ui.frage("Spiel schließen?" if net.gastgeber else "Spiel verlassen?", "Alle Mitspieler fliegen raus." if net.gastgeber else "Du fährst danach allein weiter.", [["Ja, trennen", "gefahr", func() -> void: net.leave(); _baue()], ["Dableiben", "normal", Callable()]]), "tuer")
	var b := _spalte(480, true); b.add_child(Stil.label("Mit dabei", "kopf")); _leute = B.spalte(8); b.add_child(_leute); _zeige_leute(); b.add_child(B.trenner()); b.add_child(Stil.label("Schnell zurufen", "kopf")); var g := HFlowContainer.new(); g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); b.add_child(g); var spr: Array = net.get("SCHNELL") if net.get("SCHNELL") is Array else []
	for i in spr.size(): var k := B.Knopf.new(spr[i], "normal"); k.pressed.connect(func() -> void: net.schnell(i); Stil.ton("ui_klick"); _sage("Gerufen: %s" % spr[i], Stil.gut())); g.add_child(k)
	var c := _spalte(440); c.add_child(Stil.label("Was fahren wir?", "kopf")); if not net.gastgeber: c.add_child(Stil.label("Rennen und Spiele startet, wer das Spiel aufgemacht hat.", "text", Stil.TEXT2, true)); return
	for m: Dictionary in net.modi():
		var p := T2.Posten.new(MODUS_SYM.get(m.id, "flagge"), m.name, "", "", 52); p.custom_minimum_size.x = 360; p.an = _modus == m.id; p.pressed.connect(func() -> void:
			_modus = m.id; for q in c.get_children(): if q is T2.Posten: q.an = q == p; q.queue_redraw()
			_kurs_zeile(c)); c.add_child(p)
	var wt := Stil.label("", "leise", null, true); wt.name = "Text"; c.add_child(wt); _kurs_zeile(c); _knopf(c, "Starten", "haupt", _starte, "flagge"); if net.spielt(): _knopf(c, "Laufendes Spiel beenden", "gefahr", func() -> void: net.beende_modus(); _baue(), "zu")
func _kurs_zeile(c: Control) -> void:
	var z: Control = c.get_node_or_null("Kurs")
	if z == null:
		var o := []; for id: String in Kurse.ids(): o.append([id, str(Kurse.info(id).name)])
		z = B.auswahl("Strecke", "", _kurs, o, func(x: String) -> void: _kurs = x; _kurs_zeile(c)); z.name = "Kurs"; z.custom_minimum_size = Vector2(300, 60); c.add_child(z)
	z.visible = _modus == "rennen"; var wt: Label = c.get_node_or_null("Text"); if wt: for m: Dictionary in net.modi(): if m.id == _modus: wt.text = str(Kurse.info(_kurs).text) if _modus == "rennen" else (str(m.text) if str(m.text) != "" else str(MODUS_TEXT.get(m.id, "")))
func _starte() -> void:
	if _modus == "frei": net.beende_modus(); ui.schliesse_alle(); return
	if net.starte_modus(_modus, _kurs if _modus == "rennen" else ""): ui.schliesse_alle()
	else: _sage("Das ging nicht. Läuft schon etwas, oder fährt gerade niemand mit?", Stil.WARNUNG); Stil.ton("ui_fehler")
func _zeige_leute() -> void:
	if not is_instance_valid(_leute): return
	var k := ""; for nr: int in net.players: var q: Dictionary = net.players[nr]; k += "%s %s %d %s," % [nr, q.name, int(q.ping) / 20, q.farbe]
	if k == _leute_key: return
	_leute_key = k; B.leeren(_leute)
	for nr: int in net.players:
		var q: Dictionary = net.players[nr]; var f := B.Flaeche.new(12, Color(1, 1, 1, .05)); var r := B.reihe(12); f.add_child(r); var p := Kreis.new(); p.farbe = q.farbe; r.add_child(p); var t := Stil.label(q.name, "fett"); t.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(t); if q.gastgeber: r.add_child(T2.Marke.new("Gastgeber", Stil.AKZENT, 16))
		if q.ich: r.add_child(T2.Marke.new("Du", Stil.TEXT2, 16))
		else: var ms := int(q.ping); r.add_child(Stil.label("%d ms" % ms, "leise", Stil.gut() if ms < 80 else (Stil.WARNUNG if ms < 180 else Stil.schlecht())))
		_leute.add_child(f)
