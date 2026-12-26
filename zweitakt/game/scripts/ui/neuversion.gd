extends "res://scripts/ui/schirm.gd"
## "NEUE VERSION DA": ein grosser Satz, ein Knopf zum Launcher. Kommt beim Start (net/fassung.gd hat etwas Neueres gefunden) und statt der Lobby, solange die alte Version laeuft.
##   ui.oeffne("neuversion", {})               Start: "Trotzdem allein spielen" geht
##   ui.oeffne("neuversion", {online = true})  jemand will online spielen: geht nur mit der neuen Version
const Fassung := preload("res://scripts/net/fassung.gd")
const BREIT := 860.0          ## Kante der Spalte ganz oben, sie laeuft nach unten schraeg zu
var _los: B.MenueZeile; var _hin: Label; var _online := false; var _v: VBoxContainer
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["ui_accept", "Auswählen"], ["ui_cancel", "Zurück" if _online else "Allein spielen"]]
func bauen() -> void:
	add_child(B.Spalte.new(BREIT)); grundriss(); inhalt.add_child(B.fuell()); _v = B.spalte(6); _v.size_flags_horizontal = SIZE_SHRINK_BEGIN; _v.custom_minimum_size.x = 580; inhalt.add_child(_v); inhalt.add_child(B.fuell())
	_fuss = B.reihe(28); _fuss.custom_minimum_size.y = 32; inhalt.add_child(_fuss)
func auf(d: Dictionary) -> void:
	_online = d.get("online") == true; _v.add_child(Stil.label("Neue Version da", "titel")); var s := Stil.label("Bitte im Launcher aktualisieren.", "titel2", Stil.PAPIER, true); s.custom_minimum_size.x = 580; _v.add_child(s); _v.add_child(B.luft(10))
	var nr := "Du hast %s, neu ist %s." % [Fassung.meine(), Fassung.neueste] if Fassung.neueste != "" else ""
	_hin = Stil.label((nr + (" Online geht es nur, wenn alle die neueste Version haben." if _online else " Dein Spielstand bleibt.")).strip_edges(), "satz", Stil.TEXT2, true); _hin.custom_minimum_size = Vector2(580, 84); _v.add_child(_hin); _v.add_child(B.luft(26))
	_los = _punkt("Launcher öffnen", _launcher); _punkt("Zurück" if _online else "Trotzdem allein spielen", func() -> void: ui.zurueck()); fuss_neu()
func _punkt(t: String, tu: Callable) -> B.MenueZeile: var m := B.MenueZeile.new(t, "", 42); m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(tu); _v.add_child(m); return m
func fokus_start() -> Control: return _los
func _launcher() -> void:
	_los.disabled = true; var was := Fassung.oeffne_launcher(get_tree()); _hin.text = "Der Launcher startet. Das Spiel geht jetzt zu." if was == "launcher" else "Der Launcher war nicht zu finden. Im Browser ist die Seite zum Laden offen."; _los.disabled = was == "launcher"; _los.queue_redraw()
