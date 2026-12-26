extends "res://scripts/ui/schirm.gd"
## "NEUE VERSION DA": ein grosser Satz, ein Knopf zum Launcher. Kommt beim Start (net/fassung.gd hat etwas Neueres gefunden) und statt der Lobby, solange die alte Version laeuft.
##   ui.oeffne("neuversion", {})               Start: "Trotzdem allein spielen" geht
##   ui.oeffne("neuversion", {online = true})  jemand will online spielen: geht nur mit der neuen Version
const Fassung := preload("res://scripts/net/fassung.gd")
var _los: B.Knopf; var _hin: Label; var _online := false; var _v: VBoxContainer
func hinweise() -> Array: return [["ui_accept", "Auswählen"], ["ui_cancel", "Zurück" if _online else "Allein spielen"]]
func bauen() -> void:
	grundriss(); inhalt.add_child(B.fuell()); _v = B.spalte(14); _v.size_flags_horizontal = SIZE_SHRINK_CENTER; _v.custom_minimum_size.x = 980; inhalt.add_child(_v); inhalt.add_child(B.fuell())
func auf(d: Dictionary) -> void:
	_online = d.get("online") == true; _v.add_child(Stil.label("Neue Version da.", "riesig")); _v.add_child(Stil.label("Bitte im Launcher aktualisieren.", "titel2"))
	var nr := "Du hast %s, neu ist %s." % [Fassung.meine(), Fassung.neueste] if Fassung.neueste != "" else ""
	_hin = Stil.label((nr + (" Online geht es nur, wenn alle die neueste Version haben." if _online else " Dein Spielstand bleibt.")).strip_edges(), "text", Stil.TEXT2, true); _hin.custom_minimum_size = Vector2(980, 56); _v.add_child(_hin); _v.add_child(B.luft(10))
	var r := B.reihe(14); _v.add_child(r); _los = B.Knopf.new("Launcher öffnen", "haupt", "laden" if Sym.gibt("laden") else "los"); _los.pressed.connect(_launcher); r.add_child(_los)
	var n := B.Knopf.new("Zurück" if _online else "Trotzdem allein spielen", "normal"); n.pressed.connect(func() -> void: ui.zurueck()); r.add_child(n)
func fokus_start() -> Control: return _los
func _launcher() -> void:
	_los.disabled = true; var was := Fassung.oeffne_launcher(get_tree()); _hin.text = "Der Launcher startet. Das Spiel geht jetzt zu." if was == "launcher" else "Der Launcher war nicht zu finden. Im Browser ist die Seite zum Laden offen."; _los.disabled = was == "launcher"
