extends "res://scripts/ui/schirm.gd"
## Einmal vor der ersten Fahrt: Wie viel soll das Spiel helfen? Drei Karten, eine druecken, los geht es. menue.gd oder startwahl.gd oeffnen ihn mit {weiter = "start_new"|"continue_game", werte = [fuer das Signal], vorher = Callable direkt vor dem Losfahren}.
const Einst := preload("res://scripts/ui/einstellungen.gd")
var _weiter := "start_new"; var _werte := []; var _vorher := Callable(); var _karten: Control
func hinweise() -> Array: return [["links_rechts", "Wählen"], ["ui_accept", "Losfahren"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	kopf("Wie willst du fahren?", "Such dir eine Karte aus, dann geht es los."); inhalt.add_child(B.fuell())
	_karten = Einst.hilfe_karten(_gewaehlt); for k: Control in _karten.get_children(): k.custom_minimum_size.y = 232
	inhalt.add_child(_karten); inhalt.add_child(B.luft(18)); inhalt.add_child(Stil.label("Das kannst du jederzeit ändern: Pause, Einstellungen, Fahren.", "text", Stil.TEXT2, true)); var f := B.fuell(); f.size_flags_vertical = SIZE_EXPAND_FILL; f.size_flags_stretch_ratio = 1.6; inhalt.add_child(f)
func auf(d: Dictionary) -> void: _weiter = str(d.get("weiter", _weiter)); _werte = d.get("werte", []); _vorher = d.get("vorher", Callable()); Stil.staffel(_karten, Vector2(0, 22), .04)
func fokus_start() -> Control: return _karten.gewaehlte()
func _gewaehlt(w: Variant) -> void:
	Game.settings.assist = float(w); Game.settings.hilfe_gefragt = true; Game.save_settings(); if _vorher.is_valid(): _vorher.call()
	ui.los(ui.get(_weiter), _werte)
