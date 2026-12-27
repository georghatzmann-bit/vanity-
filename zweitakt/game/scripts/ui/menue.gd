extends "res://scripts/ui/schirm.gd"
## HAUPTMENUE. Dein Moped steht als Buehne rechts im Bild (main.gd, mopedschau.gd), links nur Schriftzug und wenige grosse Worte direkt auf dem Bild.
const Logo := preload("res://scripts/ui/logo.gd")
var _logo: Control; var _liste: VBoxContainer; var _platz: Control; var _info: Control; var _klein: B.MenueZeile; var _war_da := false; var _dunkel: Dunkel
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return []
func bauen() -> void:
	_war_da = Game.has_save(); _dunkel = Dunkel.new(); add_child(_dunkel); _logo = Logo.new(); add_child(_logo); grundriss(); breite_max = 9999.0; _platz = B.luft(280); inhalt.add_child(_platz); inhalt.add_child(B.fuell()); _liste = B.spalte(0); inhalt.add_child(_liste); inhalt.add_theme_constant_override("separation", 0)
	if _war_da: _punkt("Weiter", _los.bind("continue_game"))
	_punkt("Online", func() -> void: ui.open_lobby()); if not ui.gibt("lobby"): (_liste.get_child(-1) as Button).disabled = true
	if ui.gibt("garage"): _punkt("Werkstatt", func() -> void: ui.open_garage())
	_punkt("Neues Spiel", _neu); if not _war_da: _liste.move_child(_liste.get_child(-1), 0)
	_punkt("Einstellungen", func() -> void: ui.open_settings()); _punkt("Beenden", _ende)
	var u := B.reihe(0); u.custom_minimum_size.y = 40; _klein = B.MenueZeile.new("Mitwirkende", "", 26); _klein.auf_bild = true; _klein.bis_rand = true; _klein.size_flags_horizontal = SIZE_SHRINK_BEGIN; _klein.pressed.connect(func() -> void: ui.open_credits()); u.add_child(_klein); inhalt.add_child(B.luft(14)); inhalt.add_child(u)
	_info = Info.new(_moped_zeilen() if _war_da else []); _info.set_anchors_preset(PRESET_FULL_RECT); add_child(_info)
func _punkt(t: String, tu: Callable) -> void: var m := B.MenueZeile.new(t, "", 58); m.auf_bild = true; m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(tu); _liste.add_child(m)
func _passe() -> void:
	super(); if _logo == null: return
	var q := Logo.platz(size); _logo.position = q.position; _logo.scale = q.size; var g := 58 if size.y > 950.0 else 46; _platz.custom_minimum_size.y = _logo.position.y + _logo.g * 1.46 * _logo.scale.y - float(aussen.get_theme_constant("margin_top")) + 12.0
	for m: B.MenueZeile in _liste.get_children(): if m.gross != g: m.groesse(g)
func auf(d: Dictionary) -> void:
	if not d.get("erst", false): _staffel(); return
	for c: Control in [_logo, _liste, _info, _klein, _dunkel]: c.modulate.a = 0.0
func logo_ort() -> Rect2: return Rect2(_logo.global_position, Vector2(_logo.weite, _logo.g) * _logo.scale.x)
func logo_da() -> void: _logo.modulate.a = 1.0; _liste.modulate.a = 1.0; _staffel()
func _staffel() -> void:
	Stil.staffel(_liste, Vector2(-60, 0), .03)
	for c: Control in [_dunkel, _info, _klein]: Stil.herein(c, Vector2.ZERO, .0 if c == _dunkel else .2)
	if not Game.zurueckgesetzt: return
	Game.zurueckgesetzt = false          # Der Stand aus 0.2.2 zaehlt nicht mehr: einmal sagen, warum alles weg ist
	ui.frage.call_deferred("Alle fangen neu an", "Mit 0.2.3 gibt es echte Motorteile und echte Preise. Darum startet jeder einmal bei null, auch beim Geld. Deine Einstellungen bleiben.", [["Alles klar", "haupt", Callable()]])
func wieder() -> void:
	if Game.has_save() != _war_da: ui.show_menu.call_deferred(); return          # online gerade ein Moped gewaehlt: jetzt gibt es "Weiter"
	_staffel()
func fokus_start() -> Control: return _liste.get_child(0)
func _moped_zeilen() -> Array:
	var n := str(Game.catalog.get("bikes", {}).get(Game.state.current, {}).get("name", "Moped")); var st := {}
	if ResourceLoader.exists("res://scripts/bike/dyno.gd"): st = load("res://scripts/bike/dyno.gd").stats(Game.config())
	var offen: bool = not (load("res://scripts/bike/motorsatz.gd").baustelle(Game.config()) as Array).is_empty()        # unfertiger Motor: keine PS nennen
	return [n, "Fährt noch nicht, es fehlen Teile" if offen else "%s PS, %d km/h" % [Stil.komma(float(st.get("ps", 0.0))), roundi(float(st.get("vmax", 0.0)))], "%s km gefahren, %s" % [Stil.komma(float(Game.state.get("km", 0.0))), Stil.geld(int(Game.state.get("money", 0)))]]
func _neu() -> void:
	if Game.has_save(): ui.frage("Neu anfangen?", "Dein alter Spielstand wird überschrieben: Mopeds, Teile und Geld sind dann weg.", [["Neu anfangen", "gefahr", _los.bind("start_new")], ["Lieber nicht", "normal", Callable()]])
	else: _los("start_new")
## Neues Spiel oder Spielstand aus 0.1: erst "Welches Moped faehrst du in echt?". Vor der allerersten Fahrt einmal fragen, wie viel das Spiel helfen soll. Danach nie wieder
func _los(sig: String) -> void:
	if sig == "start_new" or Game.start_fehlt(): ui.oeffne("startwahl", {weiter = sig})
	elif not Game.angebot().is_empty(): ui.oeffne("startwahl", {weiter = sig, angebot = true})          # erster Start von 0.2.2: Gehört dir ein neues in echt?
	elif Game.settings.get("hilfe_gefragt", false): ui.los(ui.get(sig))
	else: ui.oeffne("fahrhilfe", {weiter = sig})
func _ende() -> void: ui.frage("Spiel beenden?", "", [["Beenden", "haupt", func() -> void: get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)], ["Bleiben", "normal", Callable()]])

## Tags liegen die Worte auf heller Markise, weisser Wand und Pflaster: dort wird das Bild weich dunkler, ohne sichtbaren Rand (Mitte links ausserhalb des Bilds)
class Dunkel extends Control:
	func _init() -> void: mouse_filter = MOUSE_FILTER_IGNORE; set_anchors_preset(PRESET_FULL_RECT); resized.connect(queue_redraw)
	func _draw() -> void:
		var h := size.y; Z.schein(self, Rect2(-h * .72, -h * .02, h * 1.52, h * 1.42), .64); Z.schein(self, Rect2(size.x - h * .62, h * .56, h * .98, h * .72), .62)

## Unten rechts: welches Moped da steht. Darunter ganz klein die Version
class Info extends Control:
	var l: Array
	func _init(z: Array) -> void: l = z; mouse_filter = MOUSE_FILTER_IGNORE; resized.connect(queue_redraw)
	func _draw() -> void:
		var r := size.x - 64.0; var y := size.y - 56.0; Z.auf_bild(self, "Version " + str(ProjectSettings.get_setting("application/config/version_anzeige", ProjectSettings.get_setting("application/config/version", "1.0"))), Vector2(r, y), Stil.satz(), 22, Stil.PAPIER, 2)
		if l.is_empty(): return
		Z.auf_bild(self, l[2], Vector2(r, y - 44), Stil.satz(), 28, Stil.PAPIER, 2); Z.auf_bild(self, l[1], Vector2(r, y - 80), Stil.satz(), 28, Stil.PAPIER, 2); Z.auf_bild(self, l[0], Vector2(r, y - 124), Stil.titel(), 52, Stil.PAPIER, 2)
