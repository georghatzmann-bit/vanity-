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
var seite := "Anmelden"; var moped := ""
var _reiter: Rubriken; var _platz: Control; var _amt: Label; var _ll: VBoxContainer; var _mv: VBoxContainer; var _ru: VBoxContainer; var _gew: Control = null; var _ziel: Control; var _neu := true

func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Zurück"], ["blaettern", "Bereich"]]
func _init() -> void: super(); sp_breit = 1120.0
func bauen() -> void:
	spaltenbild("Rathaus", 600.0, true); if not Game.state.is_empty(): _geld = Stil.label("", "liste"); _geld.add_theme_font_size_override("font_size", 34); sp_zeilen.add_child(_geld); Events.money_changed.connect(_geld_neu); _geld_neu(int(Game.state.get("money", 0)), 0); sp_zeilen.add_child(B.luft(20))
	_reiter = Rubriken.new(SEITEN, spalte, 38); _reiter.gewechselt.connect(func(i: int) -> void: _seite(SEITEN[i])); _reiter.hinein.connect(func() -> void: var z := erster(_platz); if z: z.grab_focus()); sp_zeilen.add_child(_reiter)
	_amt = Stil.label("", "satz_leise", null, true); _amt.custom_minimum_size.x = 350; _amt.size_flags_horizontal = SIZE_SHRINK_BEGIN; sp_unten.add_child(_amt); _platz = B.reihe(56); _platz.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(_platz)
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
	if Game.state.get("bikes", {}).is_empty(): var l := _spalte(600); l[1].add_child(Stil.label("Du hast noch kein Moped.", "titel2", null, true)); l[1].add_child(Stil.label("Starte zuerst ein Spiel.", "satz_leise", null, true)); return
	if not Game.state.bikes.has(moped): moped = str(Game.state.current)
	var mi: Array = _spalte(500, true); _ll = B.spalte(0); mi[1].add_child(_ll); _mv = B.spalte(12); mi[1].add_child(_mv); _mv.child_entered_tree.connect(_fest.bind(480.0)); var re: Array = _spalte(450); _ru = re[1]; _gew = null; var viele: bool = Game.state.bikes.size() > 1; _ll.visible = viele; if viele: _ll.add_child(Stil.label("Welches Moped?", "satz_leise"))
	for id: String in Game.state.bikes: var q := Papiere.kurz(id); var p := B.Listenzeile.new(Game.catalog.bikes[id].name, "Legal" if q[2] else "Nicht legal", 30); p.visible = viele; p.set_meta("wer", id); p.focus_entered.connect(_papier.bind(id)); p.pressed.connect(func() -> void: var e := erster(_ru); if e: e.grab_focus()); _ll.add_child(p); if id == moped and viele: _gew = p
	var m := moped; moped = ""; _papier(m); if _gew and not _neu: _ziel = _gew
func _papier(id: String) -> void:
	if moped == id: return
	moped = id; B.leeren(_mv); B.leeren(_ru); _mv.add_child(Stil.label(Game.catalog.bikes[id].name, "titel2")); Papiere.oben(_mv, id); _ru.add_child(Stil.label("Kennzeichen", "titel2"))
	Papiere.unten(_ru, id, "rathaus", _erledigt); var s := Zul.status(id); if s.art != "keine": _wunsch(id, s.art)
	_ru.add_child(Stil.label("Beim Händler kostet es gleich viel. Per Handy 30\u00a0% mehr.", "satz_leise", null, true))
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
		c.kennzeichen.text = q.text; Stil.ton("kasse"); Game.save(); Events.bike_config_changed.emit(); _erledigt("%s ist jetzt dein Kennzeichen." % q.text))

# ------------------------------------------------------------------ Legal oder illegal
## Eine Gegenueberstellung statt vieler Saetze: links die Frage, daneben beide Antworten. Darunter, welches Kennzeichen man braucht
const VERGLEICH := [["Jobs", "20 % mehr Lohn", "normaler Lohn"], ["Sponsoren", "rufen an", "keine"], ["Wetten, Nachtrennen", "normaler Einsatz", "50 % mehr Einsatz"], ["Kontrolle", "passiert nichts", "bis zu 300 €"], ["Gebühren", "alle 7 oder 14 Tage", "keine"], ["Nitro und Slicks", "nicht erlaubt", "geht"]]
func _s_erklaert() -> void:
	var a: Array = _spalte(700, true); var s := Zul.status(str(Game.state.current)) if Zul.hat(str(Game.state.get("current", ""))) else {}; var da := not s.is_empty(); var gut: bool = da and s.get("legal", false)
	var g := GridContainer.new(); g.columns = 3; g.size_flags_horizontal = SIZE_EXPAND_FILL; g.add_theme_constant_override("h_separation", 28); g.add_theme_constant_override("v_separation", 12); a[1].add_child(g)
	for z: Array in [["", "Legal", "Illegal"]] + VERGLEICH:
		for i in 3:
			var kopf_ := g.get_child_count() < 3; var l := Stil.label(z[i], "titel2" if kopf_ else ("satz_leise" if i == 0 else "satz"), Stil.schlecht() if kopf_ and i == 2 else null); l.custom_minimum_size.x = 200 if i == 0 else 210; l.size_flags_horizontal = SIZE_EXPAND_FILL; g.add_child(l)
	if da: a[1].add_child(B.luft(10)); var k := B.Knopf.new("Dein Moped ist %s" % ("legal" if gut else "nicht legal"), "normal"); k.pressed.connect(func() -> void: _reiter.setze(0)); k.size_flags_horizontal = SIZE_SHRINK_BEGIN; a[1].add_child(k)
	_wort(a[1], "Welches Kennzeichen brauchst du?"); for z: Array in [["Klein, %d €" % Zul.PREIS_KLEIN, "Bis 50 cm³ und 60 km/h, so wie die Mopeds ab Werk sind. Gilt 7 Tage."], ["Groß, ab %d €" % Zul.PREIS_GROSS, "Für alles, was größer oder schneller ist. Gilt 14 Tage."], ["Umbauten eintragen, ab %d €" % Zul.PREIS_TERMIN, "Dann stehen deine Teile in den Papieren und sind erlaubt."]]: a[1].add_child(T2.absatz(z[0], z[1]))
	_wort(a[1], "Wann hält dich die Polizei an?"); a[1].add_child(Stil.label("Wenn du zu schnell bist, ohne Licht oder auf dem Gehweg fährst, lange Wheelies machst, sehr laut bist oder kein Kennzeichen hast. Danach ist sechs Spielstunden Ruhe.", "text", Stil.TEXT2, true)); a[1].add_child(Stil.label("Das ist ein Spiel. In echt sind die Regeln strenger.", "text", Stil.TEXT2, true))
func _wort(v: Control, t: String) -> void: v.add_child(B.luft(12)); v.add_child(Stil.label(t, "kopf"))

# ------------------------------------------------------------------ Bussgeld
func _s_buss() -> void:
	var a: Array = _spalte(460, true); var v: Control = a[1]; var o := Buss.offen(); var g := int(Game.state.get("money", 0)); v.add_child(Stil.label("Offene Bußgelder", "titel2")); v.add_child(Stil.label(Stil.geld(o), "wort", null if o == 0 else Stil.schlecht()))
	if o == 0: v.add_child(T2.punkt("haken", "Du hast keine Schulden.", Stil.gut())); var rk := B.Knopf.new("Regeln ansehen", "normal"); rk.size_flags_horizontal = SIZE_SHRINK_BEGIN; rk.pressed.connect(func() -> void: _reiter.setze(1)); v.add_child(rk)
	else:
		v.add_child(T2.punkt("info", "Von jeder Einnahme geht ein Viertel ab, bis alles bezahlt ist.", Stil.schlecht())); var k := B.Knopf.new("Alles bezahlen" if g >= o else "So viel bezahlen, wie da ist", "haupt"); k.preis = Stil.geld(mini(o, g)); k.messen(); k.custom_minimum_size.x = 420; k.size_flags_horizontal = SIZE_SHRINK_BEGIN; k.disabled = g <= 0; k.pressed.connect(func() -> void: var n := Buss.abbezahlen(); Stil.ton("kasse"); Game.save(); _sag("%s bezahlt." % Stil.geld(n)); _seite("Bußgeld")); v.add_child(k)
	var b: Array = _spalte(420); b[1].add_child(Stil.label("Zu schnell gefahren", "titel2")); for t: Array in Buss.TEMPO.slice(0, 7): b[1].add_child(T2.zeile("bis %d km/h zu viel" % t[0], Stil.geld(t[1]), null, "zahl"))
	b[1].add_child(Stil.label("Eine Kontrolle kostet nie mehr als 300\u00a0€. Und 10\u00a0€ behältst du immer.", "satz_leise", null, true))
