extends "res://scripts/ui/schirm.gd"
## Hauptmenue ueber der laufenden Stadt.
const Logo := preload("res://scripts/ui/logo.gd")
var _logo: Control; var _liste: VBoxContainer; var _erkl: Label; var _links: VBoxContainer; var _karte: Control; var _platz: Control; var _war_da := false
func _init() -> void: super(); vorhang = 0.0
func hinweise() -> Array: return [["rauf_runter", "Wählen"], ["ui_accept", "Öffnen"]]
func bauen() -> void:
	grundriss(); var r := B.reihe(40); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r); _links = B.spalte(0); _links.custom_minimum_size.x = 640; r.add_child(_links); r.add_child(B.fuell())
	_platz = B.luft(150, 520); _links.add_child(_platz); _logo = Logo.new(112, false); _platz.add_child(_logo); _links.add_child(B.fuell()); _liste = B.spalte(2); _links.add_child(_liste)
	var da := Game.has_save(); _war_da = da; var g := 42
	if da: _punkt("Weiterspielen", "%s · %s · %s km gefahren" % [_moped(), Stil.geld(int(Game.state.get("money", 0))), Stil.komma(float(Game.state.get("km", 0.0)))], _los.bind("continue_game"), "los", g)
	_punkt("Neues Spiel", "Fang von vorne an: dein Moped, 20 € und ganz Heimsheim.", _neu, "moped", g)
	_punkt("Mehrspieler", "Fahr mit Freunden durch den Ort. Spiel aufmachen oder mit Code beitreten.", func() -> void: ui.open_lobby(), "leute", g); if not ui.gibt("lobby"): (_liste.get_child(-1) as Button).disabled = true
	if ui.gibt("garage"): _punkt("Werkstatt", "Schau dir dein Moped an und bau es um.", func() -> void: ui.open_garage(), "werkzeug", g)
	_punkt("Einstellungen", "Grafik, Ton, Steuerung, Spielregeln und Anzeige.", func() -> void: ui.open_settings(), "zahnrad", g); _punkt("Mitwirkende", "Woher Karten, Bilder und Klänge kommen.", func() -> void: ui.open_credits(), "buch", g); _punkt("Beenden", "Zurück zu Windows. Dein Stand ist gespeichert.", _ende, "tuer", g)
	_links.add_child(B.luft(14)); _erkl = Stil.label("", "text", Stil.TEXT2, true); _erkl.custom_minimum_size = Vector2(600, 54); _links.add_child(_erkl); _links.add_child(B.fuell()); (_links.get_child(-1) as Control).size_flags_stretch_ratio = .5
	if da: _karte = _moped_karte(); _karte.size_flags_vertical = SIZE_SHRINK_END; r.add_child(_karte)
	_fuss = B.reihe(28); _fuss.custom_minimum_size.y = 32; inhalt.add_child(_fuss); fuss_neu(); _fuss.add_child(B.fuell()); _fuss.add_child(Stil.label("Version " + str(ProjectSettings.get_setting("application/config/version_anzeige", ProjectSettings.get_setting("application/config/version", "1.0"))), "hinweis", Stil.TEXT2))
func _passe() -> void: super(); if _platz: var eng := size.y < 960.0; _logo.scale = Vector2.ONE * (.8 if eng else 1.0); _platz.custom_minimum_size.y = 118.0 if eng else 150.0
func _punkt(t: String, h: String, tu: Callable, sym: String, g: int) -> void:
	var m := B.MenueZeile.new(t, h, g, sym); m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(tu); m.focus_entered.connect(func() -> void: _erkl.text = h if not m.disabled else "Kommt mit dem Mehrspieler-Teil."); _liste.add_child(m)
func auf(d: Dictionary) -> void:
	if not d.get("erst", false): _staffel(); return
	for c: Control in [_logo, _liste, _erkl, _fuss, _karte]: if c: c.modulate.a = 0.0
func logo_ort() -> Rect2: return Rect2(_logo.global_position, Vector2(_logo.weite, _logo.g) * _logo.scale.x)
func logo_da() -> void: _logo.modulate.a = 1.0; _liste.modulate.a = 1.0; _staffel()
func _staffel() -> void: Stil.staffel(_liste, Vector2(-34, 0), .035); for c: Control in [_erkl, _fuss, _karte]: if c: Stil.herein(c, Vector2(0, 12), .22)
func wieder() -> void:
	if Game.has_save() != _war_da: ui.show_menu.call_deferred(); return          # im Mehrspieler gerade ein Moped gewaehlt: jetzt gibt es "Weiterspielen"
	_staffel()
func fokus_start() -> Control: return _liste.get_child(0)
func _moped() -> String: return str(Game.catalog.get("bikes", {}).get(Game.state.current, {}).get("name", "Moped"))
func _moped_karte() -> Control:
	var k := B.Glas.new(22); k.custom_minimum_size.x = 340; var v := B.spalte(6); k.add_child(v); v.add_child(Stil.label("DEIN MOPED", "klein", Stil.AKZENT)); v.add_child(Stil.label(_moped(), "kopf")); var st := {}
	if ResourceLoader.exists("res://scripts/bike/dyno.gd"): st = load("res://scripts/bike/dyno.gd").stats(Game.config())
	for q: Array in [["Leistung", Stil.komma(float(st.get("ps", 0.0))) + " PS"], ["Spitze", "%d km/h" % roundi(float(st.get("vmax", 0.0)))], ["Tuningteile", str((Game.state.get("owned", {}).get(Game.state.current, {}) as Dictionary).size())], ["Mopeds in der Garage", str((Game.state.bikes as Dictionary).size())]]: var r := B.reihe(); r.add_child(Stil.label(q[0], "hinweis")); r.add_child(B.fuell()); r.add_child(Stil.label(q[1], "zahl2")); v.add_child(r)
	return k
func _neu() -> void:
	if Game.has_save(): ui.frage("Neu anfangen?", "Dein alter Spielstand wird überschrieben: Mopeds, Teile und Geld sind dann weg.", [["Ja, neu anfangen", "gefahr", _los.bind("start_new")], ["Lieber nicht", "normal", Callable()]])
	else: _los("start_new")
## Neues Spiel oder Spielstand aus 0.1: erst "Welches Moped faehrst du in echt?". Vor der allerersten Fahrt einmal fragen, wie viel das Spiel helfen soll. Danach nie wieder
func _los(sig: String) -> void:
	if sig == "start_new" or Game.start_fehlt(): ui.oeffne("startwahl", {weiter = sig})
	elif not Game.angebot().is_empty(): ui.oeffne("startwahl", {weiter = sig, angebot = true})          # erster Start von 0.2.2: Gehört dir ein neues in echt?
	elif Game.settings.get("hilfe_gefragt", false): ui.los(ui.get(sig))
	else: ui.oeffne("fahrhilfe", {weiter = sig})
func _ende() -> void: ui.frage("Spiel beenden?", "", [["Beenden", "haupt", func() -> void: get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)], ["Bleiben", "normal", Callable()]])
