extends "res://scripts/ui/schirm.gd"
## RATHAUS: Moped anmelden, verlaengern, eintragen lassen, abmelden, Wunschkennzeichen. Dazu "Legal oder illegal" ganz einfach erklaert und offene Bussgelder.
##   ui.open_rathaus()   Daten: {seite = "Anmelden"|"Legal oder illegal"|"Bußgeld", moped = "s51"}
## Aufbau wie die Einstellungen: links die Spalte mit den drei Bereichen und dem Satz vom Amt, rechts der Inhalt ohne Kaesten.
## Regeln und Preise: law/zulassung.gd, law/bussgeld.gd. Darstellung der Papiere: ui/papiere.gd (auch Haendler und Handy).
const T2 := preload("res://scripts/ui/teil2.gd")
const Papiere := preload("res://scripts/ui/papiere.gd")
const Zul := preload("res://scripts/law/zulassung.gd")
const Kz := preload("res://scripts/law/kennzeichen.gd")
const Buss := preload("res://scripts/law/bussgeld.gd")
const SEITEN := ["Anmelden", "Legal oder illegal", "Bußgeld"]
const AMT := ["Guten Tag. Worum geht es?", "Der Kollege ist zu Tisch. Ich mach das kurz.", "Anmelden, abmelden oder eintragen?", "Nächster! Ach, Sie sind das. Was haben Sie diesmal drangeschraubt?", "Guten Tag. Papiere dabei?"]
var seite := "Anmelden"; var moped := ""
var _reiter: Rubriken; var _platz: Control; var _amt: Label; var _ll: VBoxContainer; var _mv: VBoxContainer; var _ru: VBoxContainer; var _gew: Control = null; var _ziel: Control; var _neu := true

func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Zurück"], ["blaettern", "Bereich"]]
func _init() -> void: super(); sp_breit = 1120.0
func bauen() -> void:
	spaltenbild("Rathaus", 600.0, true); if not Game.state.is_empty(): _geld = Stil.label("", "liste"); _geld.add_theme_font_size_override("font_size", 34); sp_zeilen.add_child(_geld); Events.money_changed.connect(_geld_neu); _geld_neu(int(Game.state.get("money", 0)), 0); sp_zeilen.add_child(B.luft(20))
	_reiter = Rubriken.new(SEITEN, spalte, 38); _reiter.gewechselt.connect(func(i: int) -> void: _seite(SEITEN[i])); _reiter.hinein.connect(func() -> void: var z := erster(_platz); if z: z.grab_focus()); sp_zeilen.add_child(_reiter)
	_amt = Stil.label("„%s“" % AMT[randi() % AMT.size()], "satz_leise", null, true); _amt.custom_minimum_size.x = 350; _amt.size_flags_horizontal = SIZE_SHRINK_BEGIN; sp_unten.add_child(_amt); _platz = B.reihe(56); _platz.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(_platz)
func _geld_neu(w: int, _d: int) -> void: if is_instance_valid(_geld): _geld.text = "Du hast %s" % Stil.geld(w)
func auf(d: Dictionary) -> void:
	moped = str(d.get("moped", Game.state.get("current", ""))); var i := maxi(0, SEITEN.find(d.get("seite", "Anmelden"))); if i > 0: _reiter.setze(i, false)
	_seite(SEITEN[i])
func wieder() -> void: _seite(seite)
func blaettern(d: int) -> void: _reiter.blaettern(d); _reiter.zeile().grab_focus()
func fokus_start() -> Control: return _gew if is_instance_valid(_gew) and _gew.is_inside_tree() else (erster(_platz) if erster(_platz) else _reiter.zeile())
func _process(_dt: float) -> void:
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus()
		_ziel = null
func _sag(t: String, f: Variant = null) -> void: if t != "": _amt.text = t; _amt.add_theme_color_override("font_color", f if f is Color else Stil.TEXT); Stil.herein(_amt, Vector2(0, 6), 0.0, .2)
func _spalte(b: float, dehnt := false) -> Array:
	var ro := B.rolle(); ro.custom_minimum_size.x = b; ro.size_flags_vertical = SIZE_EXPAND_FILL; if dehnt: ro.size_flags_horizontal = SIZE_EXPAND_FILL
	_platz.add_child(ro); var m := B.rand(0, 0, 14, 0); m.size_flags_horizontal = SIZE_EXPAND_FILL; ro.add_child(m); var v := B.spalte(12); m.add_child(v); v.child_entered_tree.connect(_fest.bind(b - 18.0)); return [ro, v]
static func _fest(n: Node, b: float) -> void:
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = b
	elif n is HBoxContainer: for c in n.get_children(): if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: c.custom_minimum_size.x = b - 34.0
func _seite(n: String) -> void:
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var war := fo == null or _platz.is_ancestor_of(fo); seite = n; B.leeren(_platz)
	match n:
		"Anmelden": _s_anmelden()
		"Legal oder illegal": _s_erklaert()
		"Bußgeld": _s_buss()
	if war and not _neu: _ziel = fokus_start()
	if _neu: var i := 0; for c in _platz.get_children(): Stil.herein(c, Vector2(0, 18), .04 * i); i += 1
	_neu = false

# ------------------------------------------------------------------ Anmelden
func _s_anmelden() -> void:
	if Game.state.get("bikes", {}).is_empty(): var l := _spalte(600); l[1].add_child(Stil.label("Ohne Moped gibt es hier nichts zu tun.", "titel2", null, true)); l[1].add_child(Stil.label("Starte zuerst ein Spiel.", "satz_leise", null, true)); return
	if not Game.state.bikes.has(moped): moped = str(Game.state.current)
	var mi: Array = _spalte(500, true); _ll = B.spalte(0); mi[1].add_child(_ll); _mv = B.spalte(12); mi[1].add_child(_mv); _mv.child_entered_tree.connect(_fest.bind(480.0)); var re: Array = _spalte(450); _ru = re[1]; _gew = null; var viele: bool = Game.state.bikes.size() > 1; _ll.visible = viele; if viele: _ll.add_child(Stil.label("Welches Moped?", "satz_leise"))
	for id: String in Game.state.bikes: var q := Papiere.kurz(id); var p := B.Listenzeile.new(Game.catalog.bikes[id].name, "Legal" if q[2] else "Nicht legal", 30); p.visible = viele; p.set_meta("wer", id); p.focus_entered.connect(_papier.bind(id)); p.pressed.connect(func() -> void: var e := erster(_ru); if e: e.grab_focus()); _ll.add_child(p); if id == moped and viele: _gew = p
	var m := moped; moped = ""; _papier(m); if _gew and not _neu: _ziel = _gew
func _papier(id: String) -> void:
	if moped == id: return
	moped = id; B.leeren(_mv); B.leeren(_ru); _mv.add_child(Stil.label(Game.catalog.bikes[id].name, "titel2")); Papiere.oben(_mv, id); _ru.add_child(Stil.label("Was darf es sein?", "titel2"))
	Papiere.unten(_ru, id, "rathaus", _erledigt); var s := Zul.status(id); if s.art != "keine": _wunsch(id, s.art)
	_ru.add_child(Stil.label("Beim Händler kostet es gleich viel. Per Handy 30 % mehr.", "satz_leise", null, true))
func _erledigt(t: String) -> void: Stil.ton("ui_klick"); _sag(t); _seite("Anmelden")
func _wunsch(id: String, art: String) -> void:
	_ru.add_child(B.luft(10)); var alt := str(Game.state.bikes[id].kennzeichen.get("text", "")) if Game.state.bikes[id].get("kennzeichen") is Dictionary else ""; var f: Array = T2.feld("Wunschkennzeichen", alt, "PF ZT 71" if art == "gross" else "071 ZWT", 11); _ru.add_child(f[0]); var e: LineEdit = f[1]; var grund := Stil.label("", "satz_leise", null, true); _ru.add_child(grund)
	var k := B.Knopf.new("Schild prägen", "normal"); k.preis = Stil.geld(Zul.PREIS_WUNSCH); k.messen(); k.size_flags_horizontal = SIZE_EXPAND_FILL; _ru.add_child(k)
	var pruef := func(t: String) -> void: var q := Kz.pruefen(t, art); k.disabled = not q.ok or q.text == alt or int(Game.state.money) < Zul.PREIS_WUNSCH; grund.text = str(q.grund) if not q.ok and t.strip_edges() != "" else "Such dir Buchstaben und Zahlen aus."; grund.add_theme_color_override("font_color", Stil.schlecht() if not q.ok and t.strip_edges() != "" else Stil.TEXT2)
	pruef.call(alt); e.text_changed.connect(pruef); e.text_submitted.connect(func(_t: String) -> void: if not k.disabled: k.grab_focus())
	k.pressed.connect(func() -> void:
		var q := Kz.pruefen(e.text, art); if not q.ok: return
		var eco := get_tree().get_first_node_in_group("economy"); if eco and not eco.bezahle(Zul.PREIS_WUNSCH, "Wunschkennzeichen", "laden"): Stil.ton("ui_fehler"); _sag(eco.letzter_grund, Stil.schlecht()); return
		var c: Dictionary = Game.state.bikes[id]; if not c.get("kennzeichen") is Dictionary: c.kennzeichen = {}
		c.kennzeichen.text = q.text; Stil.ton("kasse"); Game.save(); Events.bike_config_changed.emit(); _erledigt("„%s. Bitte sehr.“" % q.text))

# ------------------------------------------------------------------ Legal oder illegal
func _s_erklaert() -> void:
	# zuerst, wie es um das eigene Moped steht: so beginnt die Seite oben und rollt nicht gleich zum Knopf hinunter
	var a: Array = _spalte(436, true); var b: Array = _spalte(436, true); var s := Zul.status(str(Game.state.current)) if Zul.hat(str(Game.state.get("current", ""))) else {}; var k := B.Knopf.new("Dein Moped ist %s" % ("legal" if s.get("legal", false) else "nicht legal"), "normal"); k.pressed.connect(func() -> void: _reiter.setze(0)); k.disabled = s.is_empty(); k.size_flags_horizontal = SIZE_SHRINK_BEGIN; a[1].add_child(k); a[1].add_child(B.luft(4))
	_block(a[1], "Legal", Stil.gut(), "Du bist angemeldet und alles am Moped ist eingetragen.", [["koffer", "Jobs zahlen 20 % mehr."], ["stern", "Sponsoren rufen an und zahlen für jeden Kilometer."], ["polizei", "Bei einer Kontrolle passiert nichts."], ["konto", "Dafür zahlst du Gebühren. Alle 7 oder 14 Spieltage wird verlängert."], ["schloss_zu", "Nitro und Slicks trägt dir niemand ein."]])
	_block(b[1], "Illegal", Stil.schlecht(), "Nicht angemeldet, abgelaufen oder heimlich getunt.", [["flagge", "Wetten und Nachtrennen haben den anderthalbfachen Einsatz."], ["konto", "Keine Gebühren. Du sparst dir den Papierkram."], ["blitz", "Du darfst verbauen, was du willst."], ["polizei", "Erwischt dich die Polizei, kostet es bis zu 300 €."], ["warnung", "Reicht dein Geld nicht, geht von jeder Einnahme ein Viertel ab."]])
	_wort(a[1], "Welches Kennzeichen?"); for z: Array in [["Kleines Kennzeichen", "%d €, 7 Spieltage. Für Mopeds bis 50 cm³ und 60 km/h, E Ride und Beta bis 45." % Zul.PREIS_KLEIN], ["Großes Kennzeichen", "ab %d €, 14 Spieltage. Für alles, was größer oder schneller ist." % Zul.PREIS_GROSS], ["Eintragen", "ab %d €. Der Prüfer schaut sich deine Umbauten an und schreibt sie in die Papiere." % Zul.PREIS_TERMIN]]: a[1].add_child(T2.absatz(z[0], z[1]))
	_wort(b[1], "So merkt es die Polizei"); for z: Array in [["Beim Vorbeifahren", "Zu schnell, ohne Licht, auf dem Gehweg, langer Wheelie, lauter Auspuff, kein Kennzeichen."], ["Bei der Kontrolle", "Papiere, Hubraum und jedes Teil, das nicht eingetragen ist."], ["Nach der Kontrolle", "Sechs Spielstunden Ruhe. So lange hast du Zeit, es in Ordnung zu bringen."]]: b[1].add_child(T2.absatz(z[0], z[1]))
	b[1].add_child(B.luft(8)); b[1].add_child(Stil.label("Das hier ist ein Spiel. Echte Regeln sind strenger, also auf echten Straßen bitte anders.", "satz_leise", null, true))
func _wort(v: Control, t: String) -> void: v.add_child(B.luft(12)); v.add_child(Stil.label(t, "kopf"))
func _block(v: Control, t: String, f: Color, u: String, l: Array) -> void: v.add_child(Stil.label(t, "titel2", f)); v.add_child(Stil.label(u, "satz", null, true)); for q: Array in l: v.add_child(T2.punkt(q[0], q[1], f))

# ------------------------------------------------------------------ Bussgeld
func _s_buss() -> void:
	var a: Array = _spalte(460, true); var v: Control = a[1]; var o := Buss.offen(); var g := int(Game.state.get("money", 0)); v.add_child(Stil.label("Offene Bußgelder", "titel2")); v.add_child(Stil.label(Stil.geld(o), "wort", null if o == 0 else Stil.schlecht()))
	if o == 0: v.add_child(T2.punkt("haken", "Du hast keine Schulden.", Stil.gut())); var rk := B.Knopf.new("Regeln ansehen", "normal"); rk.size_flags_horizontal = SIZE_SHRINK_BEGIN; rk.pressed.connect(func() -> void: _reiter.setze(1)); v.add_child(rk)
	else:
		v.add_child(T2.punkt("info", "Von jeder Einnahme geht ein Viertel ab, bis alles bezahlt ist.", Stil.schlecht())); var k := B.Knopf.new("Alles bezahlen" if g >= o else "So viel bezahlen, wie da ist", "haupt"); k.preis = Stil.geld(mini(o, g)); k.messen(); k.custom_minimum_size.x = 420; k.size_flags_horizontal = SIZE_SHRINK_BEGIN; k.disabled = g <= 0; k.pressed.connect(func() -> void: var n := Buss.abbezahlen(); Stil.ton("kasse"); Game.save(); _sag("„%s bezahlt. Quittung kommt per Post.“" % Stil.geld(n)); _seite("Bußgeld")); v.add_child(k)
	var b: Array = _spalte(420); b[1].add_child(Stil.label("Was kostet was?", "titel2")); for t: Array in Buss.TEMPO.slice(0, 7): b[1].add_child(T2.zeile("Bis %d km/h zu schnell" % t[0], Stil.geld(t[1]), null, "zahl"))
	b[1].add_child(Stil.label("Eine Kontrolle kostet nie mehr als 300\u00a0€. Und 10\u00a0€ behältst du immer.", "satz_leise", null, true))
