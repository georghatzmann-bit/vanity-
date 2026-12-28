extends "res://scripts/ui/schirm.gd"
## ADMIN-CODE: eingeben und diesen PC freischalten, oder ihn wieder vergessen. Kommt aus den Einstellungen, ganz unten links. Geprueft wird in net/admin.gd, hier steht nie ein Code.
var a: Node; var _feld: LineEdit; var _antwort: Label; var _seite: VBoxContainer; var _los: Button
func bauen() -> void:
	a = get_tree().get_first_node_in_group("admin"); spaltenbild("Admin-Code", 760.0); _seite = B.spalte(18); _seite.size_flags_horizontal = SIZE_EXPAND_FILL; sp_zeilen.add_child(_seite); _neu()
func hinweise() -> Array: return [["ui_accept", "Auswählen"], ["ui_cancel", "Zurück"]]
func _satz(t: String, art := "satz") -> Label: var l := Stil.label(t, art, null, true); l.custom_minimum_size.x = 560; _seite.add_child(l); return l
func _neu(antwort := "", gut := true) -> void:
	B.leeren(_seite); _feld = null; var frei: bool = a != null and a.freigeschaltet()
	if frei: _satz("Dieser PC ist freigeschaltet. Du darfst alles, egal ob du allein fährst oder bei Freunden mitspielst."); _satz("Im Spiel öffnest du das Admin-Panel mit %s oder über das Pausenmenü." % (Z.taste_name("admin") if InputMap.has_action("admin") else "F8"), "satz_leise")
	else:
		_satz("Gib deinen Code ein. Du brauchst ihn nur einmal, danach merkt sich dieser PC das.")
		_feld = LineEdit.new(); _feld.secret = true; _feld.keep_editing_on_text_submit = true; _feld.max_length = 40; _feld.add_theme_font_size_override("font_size", 34); _feld.placeholder_text = "Admin-Code"; _feld.accessibility_name = "Admin-Code"; _feld.custom_minimum_size = Vector2(560, 60); _feld.size_flags_horizontal = SIZE_SHRINK_BEGIN; _feld.context_menu_enabled = false; _feld.text_submitted.connect(func(_t: String) -> void: _pruefe()); _seite.add_child(_feld)
	var r := B.reihe(14); _seite.add_child(r); _los = B.Knopf.new("Auf diesem PC vergessen" if frei else "Freischalten", "normal" if frei else "haupt"); _los.pressed.connect(_vergiss if frei else _pruefe); r.add_child(_los)
	_antwort = _satz(antwort); _antwort.add_theme_color_override("font_color", Stil.TEXT if gut else Stil.schlecht()); _antwort.custom_minimum_size.y = 72
func fokus_start() -> Control: return _feld if _feld else _los
## Das Pruefen dauert einen Augenblick und haelt dabei das Bild an: erst "Prüfe" zeigen, dann rechnen
func _pruefe() -> void:
	if _los.disabled: return
	var t := _feld.text; if t.strip_edges() == "": _sag("Gib deinen Code ein.", false); _feld.grab_focus(); return
	_los.disabled = true; _sag("Prüfe …", true); await get_tree().process_frame; await get_tree().process_frame; if not is_inside_tree(): return
	var g: String = a.freischalten(t) if is_instance_valid(a) else "Das geht gerade nicht."; _los.disabled = false
	if g != "": _sag(g, false); Stil.ton("ui_fehler"); _feld.grab_focus(); _feld.select_all(); return
	Stil.ton("ui_erfolg"); _neu("Richtig! Du bist jetzt Admin."); _los.grab_focus.call_deferred()
func _sag(t: String, gut: bool) -> void: _antwort.text = t; _antwort.add_theme_color_override("font_color", Stil.TEXT if gut else Stil.schlecht())
func _vergiss() -> void: if is_instance_valid(a): a.vergessen(); _neu("Vergessen. Mit dem Code kommst du jederzeit wieder rein."); if _feld: _feld.grab_focus.call_deferred()
