extends RefCounted
## PAPIERE: Zulassung eines Mopeds als Inhalt fuer Rathaus, Haendler und Handy. Preise und Regeln kommen alle aus law/zulassung.gd.
##   Papiere.oben(v, id, folgen)              Status, Gruende, Folgen
##   Papiere.unten(u, id, wo, neu)             Knoepfe mit Preis; neu(text) wird nach jeder Aktion gerufen
##   Papiere.schild(id, hoch) · Papiere.tu(id, art, wo, wunsch) -> Text
##   Papiere.kurz(id) -> [Text, Farbe, legal]  fuer Listen
const Stil := preload("res://scripts/ui/stil.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const T2 := preload("res://scripts/ui/teil2.gd")
const Zul := preload("res://scripts/law/zulassung.gd")
const Kz := preload("res://scripts/law/kennzeichen.gd")
const ARTNAME := {keine = "Nicht angemeldet", versicherung = "Kleines Kennzeichen", gross = "Großes Kennzeichen"}
static func kurz(id: String) -> Array:
	if not Zul.hat(id): return ["Gehört dir nicht", Stil.TEXT3, false]
	var s := Zul.status(id); if s.legal: return ["Legal, noch %d Tage" % s.tage, Stil.gut(), true]
	return [str(s.gruende[0]) if not s.gruende.is_empty() else "Nicht legal", Stil.WARNUNG, false]
static func schild(id: String, hoch := 120.0) -> Control:
	var k: Dictionary = Game.state.bikes[id].get("kennzeichen", {}) if Game.state.bikes[id].get("kennzeichen") is Dictionary else {}; var s := Zul.status(id); return T2.Schild.new(str(k.get("text", "")), str(k.get("farbe", "blau")), s.art == "gross", hoch)
static func oben(v: Control, id: String, folgen := true) -> void:
	var s := Zul.status(id); var r := B.reihe(20); v.add_child(r); r.add_child(schild(id)); var t := B.spalte(4); t.size_flags_vertical = Control.SIZE_SHRINK_CENTER; t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(t)
	t.add_child(Stil.label("Legal" if s.legal else "Nicht legal", "titel2", null if s.legal else Stil.schlecht())); t.add_child(Stil.label(ARTNAME.get(s.art, "?"), "satz")); t.add_child(Stil.label("Gilt noch %d Tage" % s.tage if s.art != "keine" and s.tage > 0 else ("Abgelaufen" if s.art != "keine" else "Kein Kennzeichen, keine Gebühren"), "satz_leise"))
	for g: String in s.gruende: v.add_child(T2.punkt("zu", g, Stil.schlecht()))
	for h: String in s.hinweise: v.add_child(T2.punkt("info", h, Stil.WARNUNG))
	if s.gruende.is_empty(): v.add_child(T2.punkt("haken", "Alles in Ordnung.", Stil.gut()))
	if folgen: v.add_child(B.luft(6)); v.add_child(Stil.label("Das bringt es dir", "kopf")); var w := Zul.vorteile(id); v.add_child(T2.punkt("koffer", "Jobs zahlen 20 % mehr und Sponsoren rufen an." if w.legal else "Jobs zahlen normal. Sponsoren rufen nicht an.", Stil.gut() if w.legal else Stil.TEXT3)); v.add_child(T2.punkt("flagge", "Bei Wetten und Nachtrennen ist der Einsatz normal." if w.legal else "Bei Wetten und Nachtrennen ist der Einsatz 50 % höher.", Stil.TEXT3 if w.legal else Stil.gut())); v.add_child(T2.punkt("polizei", "Bei einer Kontrolle passiert nichts." if w.legal else "Bei einer Kontrolle zahlst du, höchstens 300 €. Der Rest geht in Raten.", Stil.gut() if w.legal else Stil.WARNUNG))
static func unten(u: Control, id: String, wo: String, neu: Callable) -> void:
	var legal: bool = Zul.status(id).legal
	for a: Dictionary in Zul.angebote(id, wo):
		var p := T2.Posten.new({versicherung = "schild", gross = "kennzeichen", eintragung = "buch", keine = "zu"}.get(a.art, "schild"), "Kennzeichen verlängern" if str(a.titel).ends_with("verlängern") else a.titel, a.grund if str(a.grund) != "" else str(a.text).get_slice(". ", 0).trim_suffix("."), Stil.geld(int(a.kosten)) if int(a.kosten) > 0 else "gratis", 62); p.schluessel = "a:" + str(a.art); p.custom_minimum_size.x = 200; p.disabled = not a.moeglich; p.gesperrt = not a.moeglich; p.unter_farbe = Stil.WARNUNG if str(a.grund) != "" else Stil.TEXT2; if a.legal_danach and not legal and str(a.grund) == "": p.unter = "Danach bist du legal"; p.unter_farbe = Stil.gut()
		if int(a.kosten) <= 0 and str(a.grund) == "": p.unter = "Dann ohne Kennzeichen"
		p.pressed.connect(func() -> void: neu.call(tu(id, a.art, wo))); u.add_child(p)
## Fuehrt eine Auswahl aus; Rueckgabe = Satz fuer den Spieler
static func tu(id: String, art: String, wo: String, wunsch := "") -> String:
	var ok := true
	if art == "eintragung": ok = Zul.eintragen(id, wo)
	elif art == "keine": Zul.abmelden(id)
	else: ok = Zul.anmelden(id, art, wo, wunsch)
	Stil.ton("kasse" if ok else "ui_fehler"); Game.save(); return str(Zul.letzter_text) if str(Zul.letzter_text) != "" else ("Erledigt." if ok else str(Zul.letzter_grund))
