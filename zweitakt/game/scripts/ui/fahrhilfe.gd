extends "res://scripts/ui/schirm.gd"
## Einmal vor der ersten Fahrt: Wie viel soll das Spiel helfen? Drei Worte, darunter der Satz dazu, Enter faehrt los. menue.gd oder startwahl.gd oeffnen ihn mit {weiter = "start_new"|"continue_game", werte = [fuer das Signal], vorher = Callable direkt vor dem Losfahren}.
const Einst := preload("res://scripts/ui/einstellungen.gd")
var _weiter := "start_new"; var _werte := []; var _vorher := Callable(); var _satz: Label; var _start: Control
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["ui_accept", "Losfahren"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	spaltenbild("Wie viel Hilfe\nwillst du?", 760.0); var w: float = Einst.hilfe_stufe(float(Game.regel("assist")))[0]
	for q: Array in Einst.HILFEN:
		var m := punkt(q[1], _gewaehlt.bind(q[0]), 56); m.focus_entered.connect(func() -> void: _satz.text = q[2]); if float(q[0]) > float(Game.regel("assist_max")) + .01: m.disabled = true
		if q[0] == w and not m.disabled: _start = m
	sp_zeilen.add_child(B.luft(26)); _satz = Stil.label("", "satz", null, true); _satz.custom_minimum_size = Vector2(0, 150); var sa := B.rand(0, 0, 130, 0); sa.add_child(_satz); sp_zeilen.add_child(sa)
	sp_unten.add_child(Stil.label("Ändern geht jederzeit:\nPause, Einstellungen, Fahren.", "satz_leise"))
func auf(d: Dictionary) -> void: _weiter = str(d.get("weiter", _weiter)); _werte = d.get("werte", []); _vorher = d.get("vorher", Callable()); Stil.staffel(sp_zeilen, Vector2(-40, 0), .04)
func fokus_start() -> Control: return _start if _start else erster(sp_zeilen)
func _gewaehlt(w: Variant) -> void:
	Game.settings.assist = float(w); Game.settings.hilfe_gefragt = true; Game.save_settings(); if _vorher.is_valid(): _vorher.call()
	ui.los(ui.get(_weiter), _werte)
