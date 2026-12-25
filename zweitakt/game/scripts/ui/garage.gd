extends "res://scripts/ui/schirm.gd"
## WERKSTATT: Teile mit einem Klick anbauen, reparieren, Pruefstand, Mopeds von Kunden. Buehne: raum3d.gd "spaet" (Spaetschicht-Keller) oder das eigene Studio.
##   ui.open_garage()   Daten: {seite = "Umbauen"|"Reparieren"|"Prüfstand"|"Kunden", gruppe = "motor", slot = "vergaser", moped = "schwalbe", kunde = Auftrags-id}      alte Seitennamen aus 0.1 gehen weiter (ALT)
## So einfach wie moeglich: links die Gruppe, in der Mitte das Moped, rechts Karten. Jede Karte hat genau EINEN Hauptknopf: Kaufen & anbauen, Anbauen, Abbauen, Ist dran.
## Gerechnet wird in umbau.gd (Pflichtteile, passende Teile, Pakete). Es gibt keine Schraub-Aufgabe, keinen Arbeitslohn und keine Folgen durch schlechtes Schrauben.
const T2 := preload("res://scripts/ui/teil2.gd")
const Raum := preload("res://scripts/ui/raum3d.gd")
const U := preload("res://scripts/ui/umbau.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Mot := preload("res://scripts/bike/engine.gd")
const Zul := preload("res://scripts/law/zulassung.gd")
const Kz := preload("res://scripts/law/kennzeichen.gd")
const SEITEN := ["Umbauen", "Reparieren", "Prüfstand", "Kunden"]
const ALT := {"Einstellen": ["Umbauen", "profi"], "Lack": ["Umbauen", "lack"], "Look": ["Umbauen", "lack"], "Serie": ["Umbauen", "pakete"], "Zustand": ["Reparieren", ""]}
const WER_NAME := {toni = "Toni", jessi = "Jessi", olaf = "Olaf"}
const LINKS := 348.0; const RECHTS := 604.0
## [Schluessel, Name, Einheit, Nachkommastellen, 1 = mehr ist besser / -1 = weniger, voller Balken, kleinster Unterschied, der zaehlt]
const WERTE := [["ps", "Kraft", "PS", 1, 1, 24.0, .05], ["vmax", "Spitze", "km/h", 0, 1, 150.0, .5], ["t50", "0 auf 50 km/h", "s", 1, -1, 16.0, .05], ["bremsweg50", "Bremsweg aus 50", "m", 1, -1, 24.0, .05], ["gewicht", "Gewicht", "kg", 1, -1, 110.0, .05]]
const BALKEN := {motor = ["Kraft", "Spitze", "Wheelie"], raeder = ["Halt", "Bremse", "Wiese"], fahrwerk = ["Ruhe", "Wiese", "Wheelie"]}
const BALKEN_SLOT := {reifen = "raeder", felgen = "raeder", bremsen = "raeder", gabel = "fahrwerk", daempfer = "fahrwerk"}
## Serienfarben aus der Simson-Zeit und passende dazu
const FARBEN := [["#7a1f1c", "Kirschrot"], ["#b3231c", "Flammrot"], ["#c75a1c", "Orange"], ["#e2a72c", "Rapsgelb"], ["#efe9da", "Pastellweiß"], ["#f4f5f6", "Reinweiß"], ["#2f6b3c", "Billardgrün"], ["#1d4a33", "Tannengrün"], ["#5d6b3a", "Olivgrün"], ["#9fb98a", "Lindgrün"], ["#2f8f86", "Türkis"], ["#8fb7c9", "Pastellblau"],
	["#3c6e9e", "Atlantikblau"], ["#1f4f9c", "Olympiablau"], ["#17264a", "Nachtblau"], ["#5a3a78", "Pflaume"], ["#8a5a35", "Saharabraun"], ["#4c3426", "Biberbraun"], ["#8d8f86", "Tundragrau"], ["#4a4f57", "Schiefergrau"], ["#b9bcc0", "Silber"], ["#d0d0d0", "Alu blank"], ["#2a2a2c", "Anthrazit"], ["#151515", "Schwarz"]]
const BEREICHE := [["lack", "Lack", 40, "tank", "Tank und Seitendeckel"], ["lack2", "Zweitfarbe", 25, "hinten", "Schutzbleche und Kleinteile"], ["felge", "Felgen", 25, "vorderrad", "Ringe und Naben"], ["sitz", "Sitzbank", 20, "sitz", "Bezug"], ["rahmen", "Rahmen", 45, "unten", "Rahmen und Schwinge"], ["motor", "Motorblock", 30, "motor", "Gehäuse und Deckel"], ["feder", "Federn", 15, "daempfer", "Federn an den Stoßdämpfern"]]
const FINISH := [["uni", "Glanz"], ["metallic", "Metallic"], ["perl", "Perleffekt"], ["matt", "Matt"]]
const PREIS_FINISH := 30; const PREIS_DESIGN := 15; const PREIS_NUMMER := 5; const PREIS_SCHILD := 10; const LOOKS := 5
const LACK_TEILE := [["farbe", "pinsel", "Farbe"], ["muster", "design", "Muster"], ["schild", "kennzeichen", "Kennzeichen"], ["nummer", "flagge", "Startnummer"], ["looks", "stern", "Gemerkte Looks"]]
var seite := "Umbauen"; var moped := "s51"; var kunde := ""; var gruppe := "pakete"; var offen := ""; var teil := ""; var bereich := "lack"
var raum: Node3D; var eco: Node; var jobs: Node; var frei := false                     ## frei = nur anschauen (Hauptmenue ohne Spielstand)
var klicks := 0                           ## gezaehlt fuer den Test: vom Oeffnen bis zum angebauten Teil hoechstens 3
var _reiter: B.Reiter; var _l: B.Glas; var _r: B.Glas; var _lk: VBoxContainer; var _ll: VBoxContainer; var _lu: VBoxContainer; var _rk: VBoxContainer; var _rr: ScrollContainer; var _rv: VBoxContainer; var _ru: VBoxContainer; var _text: Label; var _mit: Control; var _lr: ScrollContainer
var _wahl: B.Knopf; var _fahr: B.Knopf; var _kurz: Label; var _seiten: Array = SEITEN; var _vor := {}; var _vorschau := ""; var _vt := 0.0; var _pannen: Node; var _mt := 0.0; var _neu := true; var _anfang := 3; var _maus := false; var _mischen := false
var _ruhe := 0; var _warte: Array = []; var _kiste: VBoxContainer; var _will := ""; var _rollt := -1; var _ziel: Control
var _kurve: T2.Kurve; var _lauf := -1.0; var _ton: Node3D; var _st: RefCounted; var _gegen := "serie"

static var _stats := {}                   ## Pruefstandswerte je Ausstattung, bleiben ueber das Schliessen hinweg: jede kostet 2 bis 4 ms
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Zurück"], ["blaettern", "Bereich"], ["schieben", "Moped drehen"]]
func bauen() -> void:
	add_child(T2.Saum.new())
	eco = get_tree().get_first_node_in_group("economy"); jobs = get_tree().get_first_node_in_group("jobs"); frei = not Game.has_save() and not ui.im_spiel; moped = str(Game.state.get("current", "s51"))
	if eco == null: eco = load("res://scripts/career/economy.gd").new(); add_child(eco); eco.process_mode = Node.PROCESS_MODE_DISABLED
	var kr := B.reihe(12); _kurz = Stil.label("", "zahl2", Stil.TEXT); _kurz.size_flags_vertical = SIZE_SHRINK_CENTER; kr.add_child(_kurz); kr.add_child(B.luft(0, 10)); _fahr = B.Knopf.new("Damit fahren", "haupt"); _fahr.pressed.connect(_damit_fahren); kr.add_child(_fahr); _wahl = B.Knopf.new("", "normal", "moped"); _wahl.pressed.connect(_naechstes); kr.add_child(_wahl)
	kopf("Werkstatt", "", true, kr); _reiter = B.Reiter.new(SEITEN, 24); _reiter.gewechselt.connect(_wechsel); inhalt.add_child(_reiter); var r := B.reihe(24); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r)
	_l = B.Glas.new(14); _l.custom_minimum_size.x = LINKS; r.add_child(_l); var lv := B.spalte(10); _l.add_child(lv); _lk = B.spalte(2); lv.add_child(_lk); _lr = B.rolle(); lv.add_child(_lr); var lm := B.rand(0, 2, 8, 4); lm.size_flags_horizontal = SIZE_EXPAND_FILL; _lr.add_child(lm); _ll = B.spalte(3); lm.add_child(_ll); _lu = B.spalte(8); lv.add_child(_lu)
	_mit = B.spalte(8); _mit.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(_mit); _mit.add_child(B.fuell()); _text = Stil.label("", "kopf2", Stil.TEXT, true); _text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _text.add_theme_constant_override("outline_size", 8); _text.add_theme_color_override("font_outline_color", Color(0, 0, 0, .7)); _mit.add_child(_text); _mit.add_child(B.luft(18))
	_r = B.Glas.new(18); _r.custom_minimum_size.x = RECHTS; r.add_child(_r); var rv := B.spalte(12); _r.add_child(rv); _rk = B.spalte(4); rv.add_child(_rk); _rr = B.rolle(); rv.add_child(_rr); var rm := B.rand(0, 0, 10, 0); rm.size_flags_horizontal = SIZE_EXPAND_FILL; _rr.add_child(rm); _rv = B.spalte(10); rm.add_child(_rv); _ru = B.spalte(10); rv.add_child(_ru)
	for q: Array in [[_ll, LINKS - 40.0], [_lk, LINKS - 32.0], [_lu, LINKS - 32.0], [_rk, RECHTS - 40.0], [_rv, RECHTS - 50.0], [_ru, RECHTS - 40.0]]: (q[0] as Node).child_entered_tree.connect(_fest.bind(q[1]))
## Umbrechende Texte gleich in der richtigen Breite messen, sonst ruckelt die Tafel beim Aufbauen
static func _fest(n: Node, b: float) -> void:
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = b
	elif n is HBoxContainer: for c in n.get_children(): if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: c.custom_minimum_size.x = b - 34.0
func auf(d: Dictionary) -> void:
	if d.has("moped") and Game.state.bikes.has(d.moped): moped = d.moped
	raum = Raum.new(); raum.auf(self, "spaet"); move_child(raum, 0); raum.versatz = _versatz(); raum.weite = 1.14
	var s := str(d.get("seite", "Umbauen")); if ALT.has(s): if ALT[s][1] != "": gruppe = ALT[s][1]
	if ALT.has(s): s = ALT[s][0]
	if d.has("gruppe"): gruppe = str(d.gruppe)
	if d.has("slot"): offen = str(d.slot); gruppe = _gruppe_von(offen); if seite != "Umbauen": s = "Umbauen"
	if d.has("kunde"): _raum_neu(); _kunde_auf(d.kunde); return
	var i := SEITEN.find(s); if i > 0: _raum_neu(); _reiter.setze(i)
	else: _ruhe = 2; _warte = [_raum_neu, _los]             # Raum, Moped, Tafeln, Karten: jedes in einem eigenen Bild, sonst steht das Spiel beim Oeffnen kurz still
	Stil.herein(_l, Vector2(-40, 0), .05); Stil.herein(_r, Vector2(40, 0), .1); Stil.herein(_reiter, Vector2(0, -10), .02)
func _los() -> void: _seite("Umbauen"); var fo := get_viewport().gui_get_focus_owner(); if fo == null or is_ancestor_of(fo): _ziel = _erstes_links()
func zu() -> void:
	_warte.clear(); _ton_weg(); if raum: raum.zu(); raum = null
func wieder() -> void: _alles_neu()
func blaettern(d: int) -> void: _reiter.blaettern(d)
func zurueck() -> bool:
	if raum and raum.einbau_laeuft(): raum.einbau_ende(); return true
	if _lauf >= 0.0: _lauf_ende(); return true
	if not _vor.is_empty(): _vor.clear(); _raum_neu(); _rechts(); return true
	if kunde != "": _kunde_zu(); return true
	return false
func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton: if e.pressed: _maus = true; if raum and raum.einbau_laeuft(): raum.einbau_ende()
	elif (e is InputEventKey or e is InputEventJoypadButton) and e.is_pressed(): _maus = false
func fokus_start() -> Control: return _erstes_links()
func _erstes_links() -> Control:
	for c in _ll.get_children(): if c is T2.Posten and c.an and seite == "Umbauen": return c
	var f := erster(_ll) if _l.visible else null; return f if f else erster(_r)

# ------------------------------------------------------------------ Daten
func _cfg() -> Dictionary:
	if kunde != "" and jobs and jobs.kunden: return jobs.kunden.moped(kunde)
	return Game.state.bikes.get(moped, Game.stock_config(moped))
func _bike() -> String: return str(_cfg().get("bike", moped))
func _cfg_vor() -> Dictionary:
	var c := _cfg().duplicate(true)
	for k: String in ["colors", "design"]:
		if _vor.has(k): var q: Dictionary = c[k] if c.get(k) is Dictionary else {}; q.merge(_vor[k], true); c[k] = q
	if _vor.has("startnummer"): c.startnummer = _vor.startnummer
	return c
func _stat(c: Dictionary) -> Dictionary:
	var h := hash([c.get("bike"), c.get("parts"), c.get("setup"), c.get("pannen")]); if _stats.size() > 300: _stats.clear()
	if not _stats.has(h): var s := Dyno.stats(c); s.hebt = Dyno.hebt(c); _stats[h] = s
	return _stats[h]
func _name(id := "") -> String: return str(Game.catalog.bikes.get(id if id != "" else _bike(), {}).get("name", "Moped"))
func _serienteil(s: String) -> String: return U.serienteil(s, _bike())
func _drin(s: String) -> String: return U.drin(_cfg(), s)
func _gruppe_von(s: String) -> String:
	for g: Dictionary in U.gruppen(_bike()): if s in g.slots: return g.id
	return "motor"
## Rabatt der Spaetschicht: frueher auf den Lohn, jetzt auf jedes Teil (nachts 8 % mehr)
func _rabatt() -> float: return snappedf(float(raum.spaet.rabatt()), .01) if kunde == "" and raum and is_instance_valid(raum.spaet) and raum.spaet.has_method("rabatt") else 0.0
func _geld_da() -> int:
	var g := int(Game.state.get("money", 0)); return g + int(_order().get("rest", 0)) if kunde != "" else g
func _habe(id: String) -> bool:
	if kunde == "": return eco.besitzt(id, moped)
	return id == _drin(U.teil(id).slot) or _im_lager(id)
func _im_lager(id: String) -> bool:                 ## gehoert dir und haengt nicht gerade an deinem eigenen Moped
	var b := _bike(); return (Game.state.get("owned", {}).get(b, {}) as Dictionary).has(id) and str((Game.state.bikes.get(b, {}) as Dictionary).get("parts", {}).get(U.teil(id).get("slot", ""), "")) != id
func _preis(ids: Array) -> int:
	if kunde == "": return U.kosten(ids, _habe, _rabatt())
	var x := 0; for id: String in ids: x += _kundenpreis(id)
	return x
## Verschleiss-Knoten: der vom Fahrer, sonst ein eigener (Hauptmenue)
func _pan() -> Node:
	if is_instance_valid(_pannen): return _pannen
	var p: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null
	if p is Node and p.has_method("reparieren_alles"): _pannen = p
	else: _pannen = load("res://scripts/bike/verschleiss.gd").new(); _pannen.process_mode = Node.PROCESS_MODE_DISABLED; add_child(_pannen)
	return _pannen
func _defekte() -> Array: return [] if kunde != "" or str(_pan().modus()) == "aus" else _pan().defekte(moped)
static func _wt(k: Array, x: float) -> String: return (Stil.komma(x, k[3]) if k[3] > 0 else str(roundi(x))) + " " + k[2]

# ------------------------------------------------------------------ Rahmen
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05)
	if _mt > 0.0: _mt -= dt; if _mt <= 0.0: var t := Stil.zug(_text, .3); t.tween_property(_text, "modulate:a", 0.0, .3)
	if _anfang > 0: _anfang -= 1; _lr.scroll_vertical = 0
	if _ruhe > 0: _ruhe -= 1
	elif not _warte.is_empty(): _baue()
	elif _rollt >= 0: _rr.scroll_vertical = _rollt; _rollt = -1
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus(); _sichtbar.call_deferred(_ziel)
		_ziel = null
	if _vt > 0.0: _vt -= dt; if _vt <= 0.0: _vorschau_zeigen()
	if _lauf >= 0.0: _lauf_schritt(dt)
func _melde(t: String, ton := "") -> void: _text.text = t; _text.modulate.a = 1.0; _mt = 5.0; if ton != "": Stil.ton(ton)
func _wechsel(i: int) -> void: klicks += 1; teil = ""; _vor.clear(); _lauf_ende(); _zeige_echt(); _seite(_seiten[i])
func _alles_neu() -> void: _stats.clear(); _zeige_echt(); _seite(seite)
func _zeige_echt() -> void: if raum and _vorschau != "": _vorschau = ""; raum.moped(_bike(), _cfg_vor())
func _raum_neu() -> void: _vorschau = ""; if raum: raum.moped(_bike(), _cfg_vor())
func _versatz() -> Vector2: return Vector2(-.30, .02) if seite == "Prüfstand" else Vector2(-.30, .02) if seite == "Reparieren" else Vector2(-.148, .02)
func _seite(n: String, merke := "") -> void:
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var war := fo == null or is_ancestor_of(fo) or not fo.is_inside_tree(); seite = n; _kurve = null; if raum and raum._id == "": _raum_neu()
	B.leeren(_lk); B.leeren(_ll); B.leeren(_lu); _rechts_leer(); _l.visible = n != "Reparieren"; _r.custom_minimum_size.x = RECHTS; _rr.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO; (_rr.get_child(0) as Control).size_flags_vertical = SIZE_FILL; _rv.size_flags_vertical = SIZE_FILL; _kopfzeile()
	match n:
		"Umbauen": _umbauen()
		"Reparieren": _reparaturen()
		"Prüfstand": _pruefstand()
		"Kunden": _kunden()
		"Auftrag": _auftrag()
	_text.text = "" if _mt <= 0.0 else _text.text; raum.versatz = _versatz()
	if war and not _neu:
		var f := _finde(merke) if merke != "" else null; if f == null: f = _erstes_links()
		if f: _ziel = f
	_neu = false
func _nach_rechts() -> void:
	var f := erster(_rv); if f == null: f = erster(_ru)
	if f: f.grab_focus()
	else: Stil.ton("ui_fehler")
func _finde(k: String) -> Control:
	for v: Node in [_ll, _lu, _ru, _rv]: for c in v.get_children(): if c.get("schluessel") is String and c.schluessel == k: return c
	return null
func _rechts_leer() -> void: _warte.clear(); _kiste = null; _will = ""; B.leeren(_rk); B.leeren(_rv); B.leeren(_ru); _rr.scroll_vertical = 0
func _titel_links(t: String, u := "") -> void: _lk.add_child(Stil.label(t, "kopf")); if u != "": _lk.add_child(Stil.label(u, "hinweis", null, true))
func _titel_rechts(t: String, u := "") -> void: _rk.add_child(Stil.label(t, "titel2")); if u != "": _rk.add_child(Stil.label(u, "leise", Stil.TEXT2, true))
func _kopfzeile() -> void:
	var st := _stat(_cfg()); _kurz.text = "%s PS   %d km/h" % [Stil.komma(st.ps), roundi(st.vmax)]; var n: int = Game.state.bikes.size(); _wahl.titel = _name() if kunde == "" else "Kunde: " + _name(); var i := (Game.state.bikes as Dictionary).keys().find(moped); _wahl.preis = "%d/%d" % [i + 1, n] if n > 1 and kunde == "" else ""; _wahl.messen(); var fest: bool = n < 2 or kunde != ""; _wahl.art = "leise" if fest else "normal"; _wahl.focus_mode = FOCUS_NONE if fest else FOCUS_ALL; _wahl.mouse_filter = MOUSE_FILTER_IGNORE if fest else MOUSE_FILTER_STOP
	_fahr.visible = kunde == "" and moped != str(Game.state.current)
func _naechstes() -> void:
	var l: Array = (Game.state.bikes as Dictionary).keys(); moped = l[(l.find(moped) + 1) % l.size()]; _vor.clear(); teil = ""; _raum_neu(); raum.blick("ganz"); _seite(seite); _ziel = _wahl
func _damit_fahren() -> void: if eco.wechseln(moped): _melde("%s steht bereit." % _name(), "ui_erfolg"); _pannen = null; _seite(seite); _ziel = _wahl
func _knopf(ziel: Node, t: String, art: String, tu: Callable, sym := "", preis := "") -> B.Knopf: var k := B.Knopf.new(t, art, sym); k.preis = preis; k.messen(); k.size_flags_horizontal = SIZE_EXPAND_FILL; k.pressed.connect(tu); ziel.add_child(k); return k
func _posten(sym: String, t: String, u := "", re := "", hoch := 62.0) -> T2.Posten: var p := T2.Posten.new(sym, t, u, re, hoch); _ll.add_child(p); return p
func _kann() -> bool:
	if frei: _melde("Starte zuerst ein Spiel. Dann gehört dir das Moped.", "ui_fehler"); return false
	return true
func _geaendert() -> void: Game.save(); if moped == str(Game.state.current) and kunde == "": Events.bike_config_changed.emit()

# ------------------------------------------------------------------ UMBAUEN: links die Gruppen
func _umbauen(merke := "") -> void:
	_titel_links("Was willst du ändern?"); var bike := _bike(); var kaputt := {}; for d: Dictionary in _defekte(): kaputt[d.slot] = true
	if kunde == "": _gruppenzeile({id = "pakete", name = "Fertige Pakete", symbol = "stern", text = "Alles auf einmal"}, false)
	for g: Dictionary in U.gruppen(bike):
		if g.id == "profi": _ll.add_child(B.trenner())
		if g.id == "lack" and kunde != "": g.text = "Farbe"
		_gruppenzeile(g, g.slots.any(func(s: String) -> bool: return kaputt.has(s)))
	if kunde != "" and gruppe == "pakete": gruppe = "motor"
	if _finde("g:" + gruppe) == null: gruppe = "motor" if _finde("g:motor") else "aussehen"
	_markieren(); _rechts(merke)
func _gruppenzeile(g: Dictionary, defekt: bool) -> void:
	var p := _posten(g.symbol, g.name, g.text, "", 50); p.schluessel = "g:" + g.id; if defekt: p.marke = "Kaputt"; p.marke_farbe = Stil.schlecht()
	p.pressed.connect(_gruppe_an.bind(g.id))
func _markieren() -> void: for c in _ll.get_children(): if c is T2.Posten: c.an = c.schluessel == "g:" + gruppe; c.queue_redraw()
func _gruppe_an(id: String) -> void:
	klicks += 1; gruppe = id; offen = ""; teil = ""; _mischen = false; if not _vor.is_empty(): _vor.clear(); _raum_neu()
	_zeige_echt(); _markieren(); _rechts(); raum.blick("ganz" if id in ["pakete", "lack", "aussehen", "profi"] else (_slots()[0] if not _slots().is_empty() else "ganz")); if not _maus: _zu_erstem = true
var _zu_erstem := false
func _slots() -> Array:
	for g: Dictionary in U.gruppen(_bike()):
		if g.id == gruppe: return (g.slots as Array).filter(func(s: String) -> bool: return s != "design" and (s != "ritzel" or kunde != ""))
	return []

# ------------------------------------------------------------------ UMBAUEN: rechts die Karten
func _rechts(merke := "", halte := false) -> void:
	var alt := _rr.scroll_vertical; _rechts_leer(); _will = merke; if halte: _rollt = alt
	match gruppe:
		"pakete": _pakete()
		"lack": _lack()
		_:
			var g: Dictionary = {}; for q: Dictionary in U.gruppen(_bike()): if q.id == gruppe: g = q
			_titel_rechts(g.get("name", ""), "Hier kannst du alles so lassen. Dein Moped stellt sich beim Anbauen selbst ein." if gruppe == "profi" else ""); if _rabatt() > 0.0: _rk.add_child(Stil.label("Die Spätschicht gibt dir %d %% Rabatt." % roundi(_rabatt() * 100), "hinweis", Stil.AKZENT))
			var l := _slots(); var einer := l.size() == 1; if gruppe == "profi" and kunde == "": _abschnitt("einstellen", "regler", "Einstellen", "Zündung, Benzin, Übersetzung", _einstellen)
			if offen == "" and gruppe != "profi" and not l.is_empty(): offen = l[0]
			for s: String in l:
				if einer: _rv.add_child(Stil.label(U.HILFE.get(s, ""), "leise", Stil.TEXT2, true)); _karten(s); break
				_abschnitt(s, Sym_von(s), U.slot_name(s), "Dran: " + str(U.teil(_drin(s)).get("name", "nichts")), _karten.bind(s, true))
	_baue((200000 if gruppe == "pakete" else 45000) if halte else (0 if _neu else 9000))      # nach dem Anbauen alles auf einmal: die Liste bleibt stehen. Beim Oeffnen kommen die Karten erst in den naechsten Bildern
	if halte and _warte.is_empty(): _rr.set_deferred("scroll_vertical", alt)
static func Sym_von(s: String) -> String: return s if Sym.gibt(s) else "werkzeug"
## Aufklappbare Zeile. Offen ist immer hoechstens eine
func _abschnitt(k: String, sym: String, t: String, u: String, fuelle: Callable) -> void:
	var p := T2.Posten.new(sym, t, u, "", 60); p.kopfzeile = true; p.offen = offen == k; p.an = p.offen; p.schluessel = "s:" + k; _rv.add_child(p)
	p.pressed.connect(_klappe.bind(k)); if p.offen: fuelle.call()
func _klappe(k: String) -> void:
	klicks += 1; teil = ""; _zeige_echt(); offen = "-" if offen == k else k; if offen == k and gruppe != "lack": raum.blick(k)
	_rechts("s:" + k)
func _karten(s: String, hilfe := false) -> void:
	if hilfe and U.HILFE.has(s): _rv.add_child(Stil.label(U.HILFE[s], "hinweis", null, true))
	_kiste = B.spalte(10); _rv.add_child(_kiste); _rv.add_child(B.luft(4)); for id: String in U.karten(s, _bike()): _warte.append(id)
## Karten bauen, hoechstens 9 ms je Bild: so ruckelt nichts, und jede Karte ist sofort fertig
func _baue(frist := 9000) -> void:
	var t := Time.get_ticks_usec(); var eins := _neu
	while not _warte.is_empty() and Time.get_ticks_usec() - t < frist:
		var w: Variant = _warte.pop_front()          # Kennung eines Teils oder ein fertiger Aufruf (Pakete)
		if w is Callable: w.call()
		else: _karte(w)
		if eins: return
	if not _warte.is_empty(): return
	if _will != "":
		var f := _karte_finden(_will.trim_prefix("t:")) if _will.begins_with("t:") else _finde(_will); _will = ""
		if f is T2.Teilkarte: f = f.knopf
		if f: _ziel = f
	elif _zu_erstem: _ziel = _erster_knopf()
	_zu_erstem = false
func _erster_knopf() -> Control:
	if _kiste: for c in _kiste.get_children(): if c is T2.Teilkarte and not c.dran: return c.knopf
	return erster(_rv)
func _karte_finden(id: String) -> T2.Teilkarte:
	if _kiste: for c in _kiste.get_children(): if c is T2.Teilkarte and c.id == id: return c
	return null
func _sichtbar(c: Control) -> void:
	if not is_instance_valid(c) or not c.is_inside_tree() or not _rr.is_ancestor_of(c): return
	var n: Node = c; while n != null and not n is T2.Teilkarte and n != _rr: n = n.get_parent()
	_rr.ensure_control_visible(n if n is T2.Teilkarte else c)
func _farbe_recht(st: String) -> Color: return {frei = Stil.gut(), pflicht = Stil.WARNUNG, nie = Stil.schlecht()}.get(st, Stil.TEXT2)
func _und(l: Array) -> String: return str(l[0]) if l.size() == 1 else ", ".join(l.slice(0, -1)) + " und " + str(l[-1])
func _namen(ids: Array) -> Array: return ids.map(func(i: String) -> String: return str(U.teil(i).get("name", i)))
func _karte(id: String) -> void:
	if _kiste == null: return
	var p := U.teil(id); var s := str(p.slot); var c := _cfg(); var bike := _bike(); var da := U.drin(c, s) == id; var stark := U.ist_leistung(s); var re := U.recht(id, bike); var ohne := U.ohne(s, bike)
	var k := T2.Teilkarte.new(id, RECHTS - 46.0, not stark); _kiste.add_child(k); k.kopf(p.name, U.satz(id), re.kurz if kunde == "" and (re.stufe != "frei" or stark) else "", _farbe_recht(re.stufe), da); k.gezeigt.connect(_teil_an.bind(id, k))
	var l: Array = [] if da else U.kette(c, [id], _habe); var rat: Array = U.passt_dazu(c, id, _habe) if stark and kunde == "" else []; var neu := c if da else U.mit(c, l)
	var allein := not da and not rat.is_empty() and float(_stat(neu).ps) < float(_stat(c).ps) * .95; if allein: l = U.kette(c, [id] + rat, _habe); neu = U.mit(c, l)          # allein macht das Teil langsamer: gleich das ganze Set anbieten
	var pflicht := l.filter(func(i: String) -> bool: return i != id); if stark: _balken(k, s, c, neu)
	var preis := _preis(l); var geld := _geld_da(); var arm := preis > geld and not da; var pr := Stil.geld(preis) if preis > 0 else ""
	if allein: k.hinweis("Allein macht es dein Moped langsamer. Zusammen mit %s geht es richtig ab." % _und(_namen(pflicht)), Stil.WARNUNG, "info")
	elif not pflicht.is_empty(): k.hinweis("Kommt gleich mit dran: %s." % _und(_namen(pflicht)), Stil.TEXT2, "info")
	if not da: var weg := U.faellt(c, l); if not weg.is_empty(): k.hinweis("Dafür kommt ab: %s." % _und(_namen(weg)), Stil.WARNUNG, "warnung")
	if arm: k.hinweis("Dir fehlen %s." % Stil.geld(preis - geld), Stil.WARNUNG)
	if da and ohne != "" and ohne != id and (kunde == "" or _kann_ab(s, ohne)): k.haupt("Abbauen", "normal", "minus", "", _anbauen.bind([ohne], id))
	elif da: k.haupt("Ist dran", "leise", "haken").disabled = true
	else: k.haupt("Passende Teile gleich mit anbauen" if allein else "Kaufen & anbauen" if preis > 0 else "Anbauen", "normal" if arm else "haupt", "", pr, _anbauen.bind([id] + (rat if allein else []), id))
	if rat.is_empty() or not (allein or pflicht.is_empty()): return
	if allein: var solo := _preis(U.kette(c, [id], _habe)); k.zusatz("Nur dieses Teil", "", Stil.geld(solo) if solo > 0 else "", _anbauen.bind([id], id)); return
	var alle: Array = rat if da else [id] + rat; var m := _preis(U.kette(c, alle, _habe)); k.hinweis("Dazu passt gut: %s." % _und(_namen(rat)), Stil.TEXT2, "stern"); k.zusatz("Passende Teile gleich mit anbauen", "", ("" if da else "zusammen ") + Stil.geld(m) if m > 0 else "", _anbauen.bind(alle, id))
## Drei Balken: vorher (weiss) und was dazukommt (gruen) oder wegfaellt (rot)
func _balken(k: T2.Teilkarte, s: String, a: Dictionary, n: Dictionary) -> void:
	var art := str(BALKEN_SLOT.get(s, "motor")); k.balken(BALKEN[art]); var x := _stat(a); var y := _stat(n)
	for i in 3:
		var w: Array = _balkenwert(BALKEN[art][i], x); var v: Array = _balkenwert(BALKEN[art][i], y); k.werte.setze(i, w[0], v[0], v[1], 0 if w[1] == v[1] else (1 if v[0] > w[0] else -1))
static func _balkenwert(n: String, s: Dictionary) -> Array:
	match n:
		"Kraft": return [sqrt(float(s.ps) / 50.0), Stil.komma(s.ps) + " PS"]
		"Spitze": return [float(s.vmax) / 170.0, "%d km/h" % roundi(s.vmax)]
		"Wheelie": var w := clampf(float(s.hebt) / Mot.GAS_REICHT, 0.0, 1.0); return [w, "%d %%" % floori(w * 100.0)]
	var q := clampf(float({Halt = s.grip_n, Bremse = s.bremse_n, Wiese = s.gelaende_n, Ruhe = s.fahrwerk_n}.get(n, 0.0)), 0.0, 1.0); return [q, "%d %%" % roundi(q * 100.0)]
func _teil_an(id: String, k: Control = null) -> void:
	if k and not _maus: _sichtbar.call_deferred(k)
	if teil == id: return
	if teil == "" or U.teil(teil).get("slot", "") != U.teil(id).slot: raum.blick(U.teil(id).slot)
	teil = id; _vt = .14
func _vorschau_zeigen() -> void:
	if raum == null or seite != "Umbauen" or raum.einbau_laeuft(): return
	var k := teil if teil != "" and teil != _drin(U.teil(teil).slot) else ""; if k == _vorschau: return
	_vorschau = k; var c := _cfg_vor(); if k != "": c = U.mit(c, U.kette(c, [k], _habe))
	raum.moped(_bike(), c); if _mt <= 0.0: _text.text = "Vorschau: %s" % U.teil(k).name if k != "" else ""; _text.modulate.a = 1.0

# ------------------------------------------------------------------ Kaufen und anbauen: ein Klick
func _anbauen(ids: Array, karte: String, text := "") -> void:
	klicks += 1; if not _kann(): return
	if kunde != "": _kunde_anbauen(ids, karte); return
	var vorher := _stat(_cfg()); var r := U.montiere(eco, moped, ids, text, _rabatt())
	if not r.ok: _melde(r.grund + (" Einen Job findest du im Handy." if int(r.fehlt) > 0 else ""), "ui_fehler"); return
	if int(r.preis) > 0: Stil.ton("kasse")
	_nach_einbau(r.teile, karte); var st := _stat(_cfg()); var id: String = r.teile[-1]; var plus := float(st.ps) - float(vorher.ps); var ab := id.ends_with("_ohne")
	_melde((text + " ist fertig angebaut." if text != "" else "%s ist ab." % U.slot_name(U.teil(id).slot) if ab else "%s ist dran." % U.teil(karte if U.teil(karte).size() > 0 else id).name) + (" %s PS." % (("+" if plus > 0 else "−") + Stil.komma(absf(plus))) if absf(plus) >= .1 else ""))
func _nach_einbau(l: Array, karte: String) -> void:
	teil = ""; _raum_neu(); var slots := []; for i: String in l: if not i.ends_with("_ohne"): slots.append(str(U.teil(i).slot))
	slots.reverse(); if slots.is_empty(): raum.blick(U.teil(l[0]).slot); Stil.ton("ratsche")
	else: raum.einbau(slots, _helfer(slots[0]))
	_kopfzeile(); if seite == "Umbauen": _rechts("t:" + karte if gruppe != "pakete" else "p:" + karte, true)
## In der Spaetschicht packt jemand mit an und stellt gleich alles fein ein (kostet nichts, bringt 90 km lang etwas mehr Kraft)
func _helfer(s: String) -> String:
	if raum == null or not is_instance_valid(raum.spaet) or not raum.spaet.has_method("zustaendig"): return ""
	var c: Dictionary = _cfg(); if kunde == "" and s in U.LEISTUNG and c.get("pannen") is Dictionary: c.pannen.gut = maxf(float(c.pannen.get("gut", 0.0)), 90.0)
	return str(raum.spaet.zustaendig(s))

# ------------------------------------------------------------------ FERTIGE PAKETE
func _pakete() -> void:
	_nachtangebote(); _titel_rechts("Fertige Pakete", "Alles passt zusammen. Ein Klick, fertig."); if _rabatt() > 0.0: _rk.add_child(Stil.label("Die Spätschicht gibt dir %d %% Rabatt." % roundi(_rabatt() * 100), "hinweis", Stil.AKZENT))
	_kiste = B.spalte(10); _rv.add_child(_kiste)
	for q: Dictionary in U.pakete(_bike()): if not (q.teile as Array).is_empty(): _warte.append(_paket.bind(q))
	_warte.append(_kleinteile)
func _paket(q: Dictionary) -> void:
	if _kiste == null: return
	var c := _cfg(); var geld := _geld_da(); var l := U.kette(c, q.teile, _habe); var da := l.is_empty(); var k := T2.Teilkarte.new("p:" + q.art, RECHTS - 46.0); k.schluessel = "p:" + q.art; _kiste.add_child(k); var st := "frei"; for i: String in q.teile: var r: String = U.recht(i, _bike()).stufe; if r == "nie" or st == "frei": st = r
	k.kopf(q.name, q.text, {frei = "Erlaubt", pflicht = "Eintragen", nie = "Nur privat"}[st], _farbe_recht(st), da); _balken(k, "zylinder", c, c if da else U.mit(c, l))
	if q.art != "serie" and not da: var n := _namen(l); k.hinweis("Dabei: %s." % (_und(n) if n.size() < 5 else ", ".join(n.slice(0, 3)) + " und %d weitere Teile" % (n.size() - 3)), Stil.TEXT2)
	var preis := _preis(l); if preis > geld: k.hinweis("Dir fehlen %s." % Stil.geld(preis - geld), Stil.WARNUNG)
	if da: k.haupt("Ist dran", "leise", "haken").disabled = true
	else: k.haupt("Alles auf einmal anbauen", "haupt" if preis <= geld else "normal", "", Stil.geld(preis) if preis > 0 else "", _anbauen.bind(q.teile, q.art, q.name))
	k.gezeigt.connect(func() -> void: if not _maus: _sichtbar.call_deferred(k))
func _kleinteile() -> void:
	var l := U.klein(_cfg()); if l.is_empty(): return
	_rv.add_child(B.luft(4)); _rv.add_child(Stil.label("Kleinteile", "kopf2")); _rv.add_child(Stil.label("Ohne Kennzeichen und Spiegel meckert die Streife.", "hinweis", null, true)); var r := B.reihe(10); _rv.add_child(r); var ab := l.filter(func(s: String) -> bool: return U.abnehmbar(_cfg(), s))
	_knopf(r, "Alles ab", "normal", _klein.bind(l, false), "minus").disabled = ab.is_empty(); _knopf(r, "Alles dran", "normal", _klein.bind(l, true), "plus").disabled = ab.size() == l.size()
	for s: String in l: var z := B.schalter({blinker = "Blinker", spiegel = "Spiegel", kennzeichen = "Kennzeichen", gepaeck = "Gepäckträger"}[s], "", s in ab, func(an: bool) -> void: _klein([s], an)); z.custom_minimum_size = Vector2(300, 52); z.set_meta("klein", s); _rv.add_child(z)
func _klein(l: Array, an: bool) -> void:
	klicks += 1; if not _kann(): return
	var ok: bool = U.klein_dran(eco, moped, l) if an else U.klein_ab(eco, moped, l); if not ok: return
	teil = ""; _raum_neu(); if an: raum.einbau(l)
	else: raum.blick(l[0] if l.size() == 1 else "ganz"); Stil.ton("ratsche")
	var fo := get_viewport().gui_get_focus_owner(); var m := str(fo.get_meta("klein", "")) if fo else ""; _kopfzeile(); _rechts("", true); _melde(("%s ist %s." % [{blinker = "Der Blinker", spiegel = "Der Spiegel", kennzeichen = "Das Kennzeichen", gepaeck = "Der Gepäckträger"}[l[0]], "dran" if an else "ab"]) if l.size() == 1 else "Alles dran." if an else "Alles ab.")
	for c in _rv.get_children(): if m != "" and str(c.get_meta("klein", "")) == m: _ziel = c
## Angebote der Spaetschicht (nur nachts im Keller)
func _nachtangebote() -> void:
	var sp: Node = raum.spaet if raum else null; if sp == null or frei or kunde != "" or not sp.has_method("nachtangebote"): return
	var l: Array = sp.nachtangebote(); if l.is_empty(): return
	_rv.add_child(Stil.label("NUR HEUTE NACHT", "klein", Stil.AKZENT))
	for o: Dictionary in l:
		var pr := int(o.get("preis", 0)); var alt := int(o.get("alt", 0)); var arm := _geld_da() < pr; var k := T2.Teilkarte.new("n:" + str(o.get("id", "")), RECHTS - 46.0); k.schluessel = k.id; _rv.add_child(k); k.kopf(str(o.get("titel", "Nachtangebot")), "%s: „%s“" % [WER_NAME.get(str(o.get("wer", "")), "Spätschicht"), str(o.get("text", ""))], "Statt %s" % Stil.geld(alt) if alt > pr else "", Stil.AKZENT)
		if arm: k.hinweis("Dir fehlen %s." % Stil.geld(pr - _geld_da()), Stil.WARNUNG)
		k.haupt("Annehmen", "normal" if arm else "haupt", "", Stil.geld(pr), _nacht_nehmen.bind(o))
func _nacht_nehmen(o: Dictionary) -> void:
	klicks += 1; if not _kann(): return
	if _geld_da() < int(o.get("preis", 0)): _melde("Dir fehlen %s." % Stil.geld(int(o.preis) - _geld_da()), "ui_fehler"); return
	var ok: bool = raum.spaet.annehmen(o.id); _melde("Abgemacht." if ok else "Das geht gerade nicht.", "kasse" if ok else "ui_fehler"); if ok: _stats.clear(); _raum_neu(); if str(o.get("slot", "")) != "": raum.einbau([o.slot])
	if ok: _geaendert()
	_kopfzeile(); _rechts()

# ------------------------------------------------------------------ FUER PROFIS: wenige Stufen, klare Worte. Nichts davon ist noetig.
const STUFEN := {
	duese = ["Benzin", "Wenig: Motor wird heiß", ["Viel weniger", "Weniger", "Passt genau", "Mehr", "Viel mehr"], 1.0],
	zuendung = ["Zündung", "Früh: Kraft von unten", ["Viel später", "Später", "Passt genau", "Früher", "Viel früher"], 1.5],
}
func _einstellen() -> void:
	var c := _cfg(); var s: Dictionary = c.get("setup") if c.get("setup") is Dictionary else {}
	for k: String in STUFEN:
		var d: Array = STUFEN[k]; if _drin({duese = "vergaser", zuendung = "zuendung"}[k]) == "": continue
		var z := B.regler(d[0], d[1], clampf(roundf(float(s.get(k, 0.0)) / d[3]), -2.0, 2.0), -2.0, 2.0, 1.0, func(x: float) -> void: _stelle(k, x * float(d[3])), func(x: float) -> String: return d[2][clampi(roundi(x) + 2, 0, 4)]); z.custom_minimum_size = Vector2(300, 74); z.set_meta("profi", k); _rv.add_child(z)
	var l := U.uebersetzungen(moped, c)
	if not l.is_empty():
		var i := maxi(0, l.map(func(q: Array) -> String: return q[0]).find(_drin("ritzel"))); var z := B.regler("Übersetzung", "Lang: mehr Spitze", i, 0.0, l.size() - 1.0, 1.0, func(x: float) -> void: _uebersetzen(l[clampi(roundi(x), 0, l.size() - 1)][0]), func(x: float) -> String: return l[clampi(roundi(x), 0, l.size() - 1)][1]); z.custom_minimum_size = Vector2(300, 74); z.set_meta("profi", "ritzel"); _rv.add_child(z)
	_dreier = T2.Dreier.new(BALKEN.motor); _rv.add_child(_dreier); _dreier_neu(c); _knopf(_rv, "Alles auf Automatik", "normal", _automatik, "zustand").disabled = U.abgestimmt(c); _rv.add_child(B.luft(6))
var _dreier: T2.Dreier
func _dreier_neu(a: Dictionary) -> void:
	if not is_instance_valid(_dreier): return
	var x := _stat(a); var y := _stat(_cfg()); for i in 3: var w: Array = _balkenwert(BALKEN.motor[i], x); var v: Array = _balkenwert(BALKEN.motor[i], y); _dreier.setze(i, w[0], v[0], v[1], 0 if w[1] == v[1] else (1 if v[0] > w[0] else -1))
func _stelle(k: String, x: float) -> void:
	if not _kann(): return
	var a := _cfg().duplicate(true); var c: Dictionary = Game.state.bikes[moped]; if not c.get("setup") is Dictionary: c.setup = {}
	c.setup[k] = x; _geaendert(); _kopfzeile(); _dreier_neu(a); _auto_knopf()
func _uebersetzen(id: String) -> void:
	if not _kann() or id == _drin("ritzel"): return
	var a := _cfg().duplicate(true); if U.uebersetze(eco, moped, id): _kopfzeile(); _dreier_neu(a); _auto_knopf()
func _auto_knopf() -> void: for c in _rv.get_children(): if c is B.Knopf and c.titel == "Alles auf Automatik": c.disabled = U.abgestimmt(_cfg()); c.queue_redraw()
func _automatik() -> void:
	if not _kann(): return
	Game.state.bikes[moped].setup = {}; _geaendert(); _kopfzeile(); _rechts("s:einstellen", true); _melde("Alles wieder automatisch eingestellt.", "ratsche")

# ------------------------------------------------------------------ LACK: Farbe, Muster, Kennzeichen, Startnummer, gemerkte Looks
func _farbwert(b: String) -> String: var c: Dictionary = _cfg_vor().colors; return str(c.get(b, {rahmen = "#141414", motor = "#a7a9ab", feder = "#c9cbcd"}.get(b, "#888888")))
static func _farbname(h: String) -> String:
	for f: Array in FARBEN: if Color(f[0]).is_equal_approx(Color(h)): return f[1]
	return "Eigene Farbe"
func _lack() -> void:
	_titel_rechts("Lack", "Erst ausprobieren, dann bezahlen."); var c := _cfg_vor(); var kz: Dictionary = c.kennzeichen if c.get("kennzeichen") is Dictionary else {}
	if kunde != "": _farbe_waehlen(); _lack_kasse(); return
	if offen == "": offen = "farbe"
	var unter := {farbe = _farbname(_farbwert("lack")), muster = str(U.teil(_drin("design")).get("name", "Ohne")), schild = str(kz.get("text", "")) if str(kz.get("text", "")) != "" else "Keins", nummer = str(c.get("startnummer", "")) if str(c.get("startnummer", "")) != "" else "Keine", looks = "%d gemerkt" % _looks().filter(func(x: Variant) -> bool: return x is Dictionary).size()}
	var tu := {farbe = _farbe_waehlen, muster = _muster, schild = _schild, nummer = _startnummer, looks = _gemerkte}
	for q: Array in LACK_TEILE:
		if q[0] == "muster" and U.karten("design", _bike()).is_empty(): continue
		_abschnitt(q[0], q[1], q[2], unter[q[0]], tu[q[0]])
	_lack_kasse()
func _farbe_waehlen() -> void:
	var g := GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); _rv.add_child(g); var l := BEREICHE.filter(func(b: Array) -> bool: return kunde == "" or b[0] in ["lack", "lack2", "felge", "sitz"])
	for b: Array in l: var p := T2.Posten.new("", b[1], "", Stil.geld(b[2] if kunde == "" else 15), 46); p.custom_minimum_size.x = 200; p.farbe = Color(_farbwert(b[0])); p.schluessel = "b:" + b[0]; p.an = b[0] == bereich; p.rechts_farbe = Stil.AKZENT if (_vor.get("colors", {}) as Dictionary).has(b[0]) else Stil.TEXT3; p.pressed.connect(_bereich_an.bind(b[0])); g.add_child(p)
	_palette(_farbwert(bereich), func(f: String) -> void: _probier("colors", bereich, f); _lack_kasse())
	if kunde != "": return
	var fi := B.auswahl("Glanz", "", str(_cfg_vor().colors.get("finish", "uni")), FINISH, func(w: String) -> void: _probier("colors", "finish", w); _lack_kasse()); fi.custom_minimum_size = Vector2(300, 58); _rv.add_child(fi); var r := B.reihe(10); _rv.add_child(r); _knopf(r, "Zufall", "normal", _zufall, "wuerfel")
	var werk: Dictionary = U.bike_daten(moped).get("colors", {}); var original: bool = _cfg().colors.get("lack", "") == werk.get("lack", "") and str(_cfg().colors.get("finish", "uni")) == str(werk.get("finish", "uni")); _knopf(r, "Wie ab Werk", "normal", _serienlack, "stern_leer", Stil.geld(60)).disabled = original
func _bereich_an(b: String) -> void: klicks += 1; bereich = b; raum.blick(BEREICHE.filter(func(q: Array) -> bool: return q[0] == b)[0][3]); _rechts("b:" + b, true)
func _palette(jetzt: String, tu: Callable) -> void:
	var g := GridContainer.new(); g.columns = 8; g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); _rv.add_child(g); var n := Stil.label(_farbname(jetzt), "kopf2"); var regler: Array = []; var setze := func(h: String, von_regler: bool) -> void:
		n.text = _farbname(h); for c: T2.Farbfeld in g.get_children(): c.an = c.farbe.is_equal_approx(Color(h)); c.queue_redraw()
		if not von_regler and regler.size() == 3: var q := Color(h); regler[0].wert = snappedf(q.h, .02); regler[1].wert = snappedf(q.s, .02); regler[2].wert = snappedf(q.v, .02)
		tu.call(h)
	for f: Array in FARBEN: var k := T2.Farbfeld.new(Color(f[0]), f[1], 58); k.an = Color(f[0]).is_equal_approx(Color(jetzt)); k.pressed.connect(func() -> void: setze.call(f[0], false); Stil.ton("spraydose")); k.focus_entered.connect(func() -> void: n.text = f[1]); g.add_child(k)
	var r := B.reihe(10); _rv.add_child(r); n.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(n); r.add_child(B.fuell()); var mi := B.Knopf.new("Farbe mischen", "leise", "minus" if _mischen else "plus"); mi.messen(); mi.set_meta("mischen", 1); mi.pressed.connect(func() -> void: _mischen = not _mischen; _rechts("", true)); r.add_child(mi); if not _mischen: return
	var j := Color(jetzt)
	for q: Array in [["Farbton", j.h], ["Kräftig", j.s], ["Hell", j.v]]:
		var z := B.regler(q[0], "", snappedf(q[1], .02), 0.0, 1.0, .02, func(_x: float) -> void: setze.call("#" + Color.from_hsv(regler[0].wert, regler[1].wert, regler[2].wert).to_html(false), true), func(x: float) -> String: return "%d %%" % roundi(x * 100)); z.custom_minimum_size = Vector2(300, 50); _rv.add_child(z); regler.append(z)
func _probier(fach: String, k: String, w: String) -> void:
	if not _vor.has(fach): _vor[fach] = {}
	var ist: Dictionary = _cfg().get(fach, {}) if _cfg().get(fach) is Dictionary else {}; if str(ist.get(k, "uni" if k == "finish" else "")) == w: _vor[fach].erase(k)
	else: _vor[fach][k] = w
	if (_vor[fach] as Dictionary).is_empty(): _vor.erase(fach)
	if fach == "colors": raum.farben(_cfg_vor().colors)
	else: _raum_neu()
	for g in _rv.get_children(): if g is GridContainer: for p in g.get_children(): if p is T2.Posten: var b := str(p.schluessel).trim_prefix("b:"); p.farbe = Color(_farbwert(b)); p.rechts_farbe = Stil.AKZENT if (_vor.get("colors", {}) as Dictionary).has(b) else Stil.TEXT3; p.queue_redraw()
	var kopf_ := _finde("s:farbe") as T2.Posten; if kopf_: kopf_.unter = _farbname(_farbwert("lack")); kopf_.queue_redraw()
func _kosten_vor() -> int:
	var x := 0
	if kunde != "":
		for k: String in _vor.get("colors", {}): x += 15
		return x
	for k: String in _vor.get("colors", {}): x += PREIS_FINISH if k == "finish" else int(BEREICHE.filter(func(q: Array) -> bool: return q[0] == k)[0][2])
	return x + (_vor.get("design", {}) as Dictionary).size() * PREIS_DESIGN + (PREIS_NUMMER if _vor.has("startnummer") else 0)
func _lack_kasse() -> void:
	var fo := get_viewport().gui_get_focus_owner(); if fo and _ru.is_ancestor_of(fo): return
	B.leeren(_ru); if _vor.is_empty(): return
	var k := _kosten_vor(); var arm := _geld_da() < k; if arm: _ru.add_child(Stil.label("Dir fehlen %s." % Stil.geld(k - _geld_da()), "hinweis", Stil.WARNUNG))
	var r := B.reihe(10); _ru.add_child(r); _knopf(r, "Lackieren" if _vor.has("colors") or _vor.has("design") else "Aufkleben", "normal" if arm else "haupt", _lackieren, "pinsel", Stil.geld(k)); var weg := _knopf(r, "Doch nicht", "leise", func() -> void: _vor.clear(); _raum_neu(); _rechts("", true)); weg.size_flags_horizontal = SIZE_SHRINK_END
func _lackieren() -> void:
	klicks += 1; if not _kann(): return
	var k := _kosten_vor(); if _geld_da() < k: _melde("Dir fehlen %s." % Stil.geld(k - _geld_da()), "ui_fehler"); return
	if kunde != "":
		for q: String in _vor.get("colors", {}): jobs.kunden.lackieren(kunde, q, _vor.colors[q])
	else:
		if k > 0: eco.bezahle(k, "Lackierung", "lack")
		var c: Dictionary = Game.state.bikes[moped]; var n := _cfg_vor(); for f: String in ["colors", "design", "startnummer"]: if n.has(f): c[f] = n[f]
		_geaendert()
	_vor.clear(); _raum_neu(); raum.blick("ganz"); _melde("Frisch lackiert. Nicht anfassen, noch nass.", "spraydose"); B.leeren(_ru); _rechts("b:" + bereich if offen == "farbe" or kunde != "" else "s:" + offen, true)
func _zufall() -> void:
	var h := randf(); var art := randi() % 4; var hell := randf() < .5; var haupt := Color.from_hsv(h, randf_range(.45, .9), randf_range(.28, .85)); if art == 3: haupt = Color(FARBEN.pick_random()[0])
	var zweit := [Color("#efe9da"), Color("#1a1a1a"), Color.from_hsv(fposmod(h + .5, 1.0), .55, .5), Color("#b9bcc0")][randi() % 4] as Color; var c := {lack = haupt, lack2 = zweit, felge = Color("#d0d0d0") if hell else Color("#1c1d20"), sitz = [Color("#151515"), Color("#4c3426"), Color("#efe9da")][randi() % 3], rahmen = Color("#151515") if randf() < .75 else zweit}
	for k: String in c: _probier("colors", k, "#" + (c[k] as Color).to_html(false))
	_probier("colors", "finish", ["uni", "uni", "metallic", "perl", "matt"].pick_random()); if _cfg().parts.get("design", "") != _serienteil("design"): _probier("design", "farbe", "#" + zweit.to_html(false)); _probier("design", "farbe2", "#" + haupt.darkened(.5).to_html(false))
	raum.blick("ganz"); Stil.ton("spraydose"); B.leeren(_ru); _lack_kasse()
func _serienlack() -> void:
	klicks += 1; if not _kann(): return
	if not eco.bezahle(60, "Lack wie ab Werk", "lack"): _melde("Dir fehlt Geld.", "ui_fehler"); return
	var c: Dictionary = Game.state.bikes[moped]; c.colors = U.bike_daten(moped).colors.duplicate(true); _vor.clear(); _geaendert(); _raum_neu(); _melde("Lack wie ab Werk.", "spraydose"); _rechts("s:farbe", true)
func _designfarbe(k: String) -> String: var d: Variant = _cfg_vor().get("design"); return str(d.get(k, "") if d is Dictionary and str(d.get(k, "")) != "" else {farbe = "#f0f0ec", farbe2 = "#141414"}[k])
func _muster() -> void:
	if _drin("design") != U.ohne("design", _bike()):
		for q: Array in [["farbe", "Farbe 1"], ["farbe2", "Farbe 2"]]:
			var h := _designfarbe(q[0]); var l := FARBEN.map(func(f: Array) -> Array: return [f[0], f[1]]); if _farbname(h) == "Eigene Farbe": l.push_front([h, "Ab Werk"])
			var z := B.auswahl(q[1], "", h if _farbname(h) == "Eigene Farbe" else str(FARBEN.filter(func(f: Array) -> bool: return Color(f[0]).is_equal_approx(Color(h)))[0][0]), l, func(w: String) -> void: _probier("design", q[0], w); _lack_kasse()); z.custom_minimum_size = Vector2(300, 58); _rv.add_child(z)
	_karten("design")
func _startnummer() -> void:
	_rv.add_child(Stil.label("Klebt vorn und an den Seiten. Null heißt: keine Nummer.", "hinweis", null, true)); var z := B.regler("Nummer", "", float(str(_cfg_vor().get("startnummer", "0")).to_int()), 0, 99, 1, func(x: float) -> void: _nummer(roundi(x)), func(x: float) -> String: return "keine" if x < .5 else str(roundi(x))); z.custom_minimum_size = Vector2(300, 62); _rv.add_child(z); _knopf(_rv, "Zufall", "normal", func() -> void: z.wert = float(randi_range(1, 99)); _nummer(int(z.wert)), "wuerfel")
func _nummer(n: int) -> void:
	var t := "" if n <= 0 else str(n)
	if str(_cfg().get("startnummer", "")) == t: _vor.erase("startnummer")
	else: _vor.startnummer = t
	_raum_neu(); _lack_kasse(); var p := _finde("s:nummer") as T2.Posten; if p: p.unter = t if t != "" else "Keine"; p.queue_redraw()
func _schild() -> void:
	raum.blick("heck"); var s := Zul.status(moped); var c := _cfg(); var kz: Dictionary = c.kennzeichen if c.get("kennzeichen") is Dictionary else {}
	if s.art == "keine": _rv.add_child(Stil.label("Dein Moped ist nicht angemeldet. Melde es im Rathaus an, dann bekommst du ein Kennzeichen.", "text", Stil.WARNUNG, true)); return
	var gross: bool = s.art == "gross"; var art := "gross" if gross else "versicherung"; var farbe := str(kz.get("farbe", "blau")); var bild := T2.Schild.new(str(kz.get("text", "")), farbe, gross, 130); bild.size_flags_horizontal = SIZE_SHRINK_CENTER; _rv.add_child(bild)
	var f := T2.feld("Dein Wunsch-Text", str(kz.get("text", "")), "PF ZT 71" if gross else "071 ZWT", 10); _rv.add_child(f[0]); var e: LineEdit = f[1]; var grund := Stil.label("", "hinweis", Stil.WARNUNG, true); _rv.add_child(grund)
	var los := B.Knopf.new("Anbringen", "haupt", "kennzeichen"); los.preis = Stil.geld(PREIS_SCHILD); los.messen()
	var pruef := func(t: String) -> void: var q := Kz.pruefen(t, art); grund.text = "" if q.ok or t.strip_edges() == "" else str(q.grund); bild.setze(q.text if q.ok else t.to_upper().left(10), farbe, gross); los.disabled = not (q.ok and q.text != str(kz.get("text", ""))) or _geld_da() < PREIS_SCHILD
	var r := B.reihe(10); _rv.add_child(r); e.text_changed.connect(pruef); e.text_submitted.connect(func(_t: String) -> void: if not los.disabled: los.grab_focus()); _knopf(r, "Zufall", "normal", func() -> void: e.text = Kz.neu(art); pruef.call(e.text), "wuerfel")
	los.pressed.connect(func() -> void: _schild_an(e.text, art, farbe)); los.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(los); pruef.call(e.text)
func _schild_an(t: String, art: String, farbe: String) -> void:
	klicks += 1; if not _kann(): return
	var q := Kz.pruefen(t, art); if not q.ok: _melde(q.grund, "ui_fehler"); return
	for b: String in Game.state.bikes: if b != moped and Game.state.bikes[b].get("kennzeichen") is Dictionary and str(Game.state.bikes[b].kennzeichen.get("text", "")) == q.text: _melde("Das hängt schon an einem anderen Moped von dir.", "ui_fehler"); return
	if not eco.bezahle(PREIS_SCHILD, "Neues Kennzeichen", "amt"): _melde("Dir fehlt Geld.", "ui_fehler"); return
	var c: Dictionary = Game.state.bikes[moped]; c.kennzeichen = {text = q.text, farbe = farbe}; if c.get("zulassung") is Dictionary and str(c.zulassung.get("art", "keine")) != "keine": c.zulassung.letztes = q.text
	_geaendert(); _raum_neu(); raum.einbau(["kennzeichen"]); _melde("Neues Schild: " + str(q.text)); _rechts("s:schild", true)
func _looks() -> Array:
	if not Game.state.get("looks") is Dictionary: Game.state.looks = {}
	if not Game.state.looks.get(moped) is Array: Game.state.looks[moped] = []
	return Game.state.looks[moped]
func _gemerkte() -> void:
	_rv.add_child(Stil.label("Merke dir Farbe, Muster und Nummer. Später ziehst du den Look mit einem Klick wieder an.", "hinweis", null, true)); var l := _looks()
	for i in l.size():
		if not l[i] is Dictionary: continue
		var da: Dictionary = l[i]; var k := _look_preis(da); var t := T2.Teilkarte.new("l:%d" % i, RECHTS - 46.0, true); t.schluessel = "l:%d" % i; _rv.add_child(t); t.kopf("Look %d" % (i + 1), str(da.get("name", "")), "", Color.WHITE, k == 0); var fr := B.reihe(6); t._v.add_child(fr)
		for b: Array in BEREICHE: if (da.get("colors", {}) as Dictionary).has(b[0]): var q := ColorRect.new(); q.color = Color(str(da.colors[b[0]])); q.custom_minimum_size = Vector2(26, 26); fr.add_child(q)
		if k == 0: t.haupt("Ist dran", "leise", "haken").disabled = true
		else: t.haupt("Anziehen", "haupt" if _geld_da() >= k else "normal", "", Stil.geld(k), _look_an.bind(i))
		t.zusatz("Löschen", "", "", func() -> void: _looks()[i] = null; Game.save(); _rechts("s:looks", true))
	if l.filter(func(x: Variant) -> bool: return x is Dictionary).size() < LOOKS: _knopf(_rv, "Diesen Look merken", "normal", _look_merken, "speichern")
func _look_preis(da: Dictionary) -> int: var c := _cfg(); return 0 if hash(da.get("colors", {})) == hash(c.colors) and hash(da.get("design", {})) == hash(c.get("design", {})) and str(da.get("startnummer", "")) == str(c.get("startnummer", "")) else 35
func _look_merken() -> void:
	klicks += 1; if not _kann(): return
	var l := _looks(); var i := 0; while i < l.size() and l[i] is Dictionary: i += 1
	if i >= LOOKS: return
	if i >= l.size(): l.append(null)
	var c := _cfg(); l[i] = {name = "%s, %s" % [_farbname(str(c.colors.get("lack", ""))), U.teil(_drin("design")).get("name", "Ohne Design")], colors = c.colors.duplicate(true), design = c.get("design", {}).duplicate(true) if c.get("design") is Dictionary else {}, startnummer = str(c.get("startnummer", "")), teil = _drin("design")}; Game.save(); _melde("Look gemerkt.", "ui_erfolg"); _rechts("s:looks", true)
func _look_an(i: int) -> void:
	klicks += 1; if not _kann(): return
	var da: Dictionary = _looks()[i]; var k := _look_preis(da); if k > 0 and not eco.bezahle(k, "Look umlackiert", "lack"): _melde("Dir fehlt Geld.", "ui_fehler"); return
	var c: Dictionary = Game.state.bikes[moped]; c.colors = da.colors.duplicate(true); c.design = da.get("design", {}).duplicate(true); c.startnummer = da.get("startnummer", ""); if str(da.get("teil", "")) != "" and eco.besitzt(da.teil, moped): c.parts.design = da.teil
	_vor.clear(); _geaendert(); _raum_neu(); raum.funken("design"); _melde("Neuer Look, gleiches Moped.", "spraydose"); _rechts("s:looks", true)

# ------------------------------------------------------------------ REPARIEREN: ein Knopf fuer alles, darunter die Liste
## Was geht, machst du selbst (nur Material). Muss der Motor auseinander, hilft die Spaetschicht. Ein Preis, keine Auswahl
static func _rep_art(t: Dictionary) -> String: return "selbst" if t.geht_selbst else "werkstatt"
static func _rep_preis(t: Dictionary) -> int: return int(t.selbst) if t.geht_selbst else int(t.werkstatt)
static func _rep_noetig(t: Dictionary) -> bool: return not t.defekt.is_empty() or float(t.zustand) < .8
func _rep_liste() -> Array: return [] if str(_pan().modus()) == "aus" else _pan().teile(moped).filter(func(t: Dictionary) -> bool: return not U.teil(_drin(t.slot)).is_empty() or not t.defekt.is_empty())
func _reparaturen() -> void:
	raum.blick("ganz"); if str(_pan().modus()) == "aus": _titel_rechts("Reparieren", "Dein Moped geht nicht kaputt. Das hast du in den Einstellungen so gewählt."); return
	var l := _rep_liste(); var tun := l.filter(_rep_noetig); var kaputt := l.filter(func(t: Dictionary) -> bool: return not t.defekt.is_empty()).size(); var preis := 0; for t: Dictionary in tun: preis += _rep_preis(t)
	_titel_rechts("Reparieren", "Alles in Ordnung. Du musst nichts machen." if tun.is_empty() else "Ein Teil ist kaputt." if kaputt == 1 else "%d Teile sind kaputt." % kaputt if kaputt > 1 else "Nichts ist kaputt. Aber ein paar Teile sind müde.")
	if not tun.is_empty():
		var arm := _geld_da() < preis; var k := _knopf(_rk, "Alles reparieren", "normal" if arm else "haupt", _reparieren.bind(tun), "werkzeug", Stil.geld(preis) if preis > 0 else ""); k.custom_minimum_size.y = 60; _alles = k; if arm: _rk.add_child(Stil.label("Dir fehlen %s." % Stil.geld(preis - _geld_da()), "hinweis", Stil.WARNUNG))
	_kiste = B.spalte(8); _rv.add_child(_kiste)
	for t: Dictionary in l:
		var z := float(t.zustand); var re := "%d %%" % roundi(z * 100)
		if t in tun:
			var k := T2.Teilkarte.new("z:" + t.slot, RECHTS - 46.0, true); k.schluessel = "z:" + t.slot; _kiste.add_child(k); k.kopf(t.name, str(t.defekt.get("text", "")) if not t.defekt.is_empty() else "Zustand %s. %s" % [re, "Bald kaputt." if z < .4 else "Etwas müde."], "Kaputt" if not t.defekt.is_empty() else "", Stil.schlecht()); var p := _rep_preis(t); k.haupt("Reparieren", "haupt" if tun.size() == 1 and _geld_da() >= p else "normal", "", Stil.geld(p) if p > 0 else "", _reparieren.bind([t])); k.gezeigt.connect(func() -> void: raum.blick(t.slot))
		else: var p := T2.Posten.new(Sym_von(t.slot), t.name, "", re, 50); p.balken = z; p.rechts_farbe = Stil.status(z); p.schluessel = "z:" + t.slot; p.focus_entered.connect(func() -> void: raum.blick(t.slot)); _kiste.add_child(p)
	if _alles and is_instance_valid(_alles) and not _neu: _ziel = _alles
var _alles: B.Knopf
func _reparieren(l: Array) -> void:
	klicks += 1; if not _kann(): return
	var preis := 0; for t: Dictionary in l: preis += _rep_preis(t)
	if _geld_da() < preis: _melde("Dir fehlen %s. Einen Job findest du im Handy." % Stil.geld(preis - _geld_da()), "ui_fehler"); return
	var v := _pan(); var war: bool = v.stumm; v.stumm = true; var gut := true; for t: Dictionary in l: gut = v.reparieren(t.slot, _rep_art(t), moped) and gut
	v.stumm = war; _stats.clear(); _raum_neu(); raum.einbau([l[0].slot] if l.size() == 1 else l.slice(0, 5).map(func(t: Dictionary) -> String: return t.slot), _helfer(l[0].slot)); Game.save()
	_melde(("%s ist wieder in Ordnung." % l[0].name if l.size() == 1 else "Alles wieder in Ordnung.") if gut else "Nicht alles ging. Reicht dein Geld?", "kasse" if preis > 0 else ""); _seite("Reparieren")

# ------------------------------------------------------------------ PRUEFSTAND
static func _wheelie(c: Dictionary) -> String: return "Wheelie: %s halten, Gas geben, loslassen." % load("res://scripts/core/input_setup.gd").label("kupplung") if Game.elektrisch(str(c.get("bike", ""))) else ["Wheelie geht nur mit der Kupplung.", "Wheelie geht mit Gas und Gewicht nach hinten.", "Wheelie geht allein mit Gas."][Dyno.wheelie_stufe(c)]
func _pruefstand() -> void:
	_titel_links("Prüfstand", "So stark ist dein Moped."); _r.custom_minimum_size.x = 780.0 if size.x > 1500 else 660.0; var c := _cfg(); var st := _stat(c); var alt := _gegen_cfg(); var se := _stat(alt)
	for k: Array in WERTE:
		var w := T2.Wert.new(k[1]); _ll.add_child(w); var u := float(st[k[0]]) - float(se[k[0]]); w.setze(se[k[0]] / k[5], st[k[0]] / k[5], _wt(k, se[k[0]]), _wt(k, st[k[0]]), 0 if absf(u) < k[6] else int(signf(u)) * k[4], true)
	_ll.add_child(B.trenner()); _ll.add_child(T2.punkt("moped", _wheelie(c), [Stil.TEXT3, Stil.WARNUNG, Stil.gut()][Dyno.wheelie_stufe(c)]))
	var rat := []; if kunde == "" and not frei: for s: String in ["zylinder", "auspuff"]: if rat.is_empty() and _drin(s) != "": rat = U.passt_dazu(c, _drin(s), _habe)
	if rat.is_empty(): _ll.add_child(T2.punkt("haken", "Alles passt gut zusammen.", Stil.gut()))
	else: var m := _preis(U.kette(c, rat, _habe)); _ll.add_child(T2.punkt("stern", "Da geht noch mehr. Es fehlt: %s." % _und(_namen(rat)), Stil.WARNUNG)); _knopf(_ll, "Passend machen", "normal", _passend_machen.bind(rat), "", Stil.geld(m) if m > 0 else "")
	_lu.add_child(Stil.label("Vergleichen mit", "hinweis")); var v := B.auswahl("", "", _gegen, [["serie", "Serie"], ["letzter", "Letzter Lauf"]], func(w: String) -> void: _gegen = w; _seite("Prüfstand", "v")); v.custom_minimum_size = Vector2(300, 52); v.accessibility_name = "Vergleichen mit"; _lu.add_child(v); _knopf(_lu, "Prüflauf starten", "haupt", _lauf_an, "kurve")
	_rr.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; (_rr.get_child(0) as Control).size_flags_vertical = SIZE_EXPAND_FILL; _rv.size_flags_vertical = SIZE_EXPAND_FILL; _kurve = T2.Kurve.new(); _rv.add_child(_kurve); _kurve.setze(Dyno.curve(c), Dyno.curve(alt), "Jetzt", "Serie" if _gegen == "serie" else "Letzter Lauf"); raum.blick("auspuff")
func _passend_machen(l: Array) -> void: _anbauen(l, l[0]); _seite("Prüfstand")
func _gegen_cfg() -> Dictionary:
	var c := _cfg(); var p: Variant = c.get("pruefung"); if _gegen == "letzter" and p is Dictionary and p.has("parts"): return {bike = c.bike, parts = p.parts, setup = p.get("setup", {})}
	return {bike = c.bike, parts = Game.catalog.bikes[c.bike].stock}
class Rolle extends Node3D:                       ## engine_audio.gd fragt sein Elternteil, ob es ein fremdes Moped ist
	var remote := false
	var motor: Node3D
func _lauf_an() -> void:
	if _kurve == null or _lauf >= 0.0: return
	_lauf = 0.0; _kurve.lauf = 0.0; raum.blick("auspuff"); var kl := _cfg(); _st = load("res://scripts/bike/bike_state.gd").new(); _st.engine_on = true; _st.elektro = Game.elektrisch(str(kl.bike)); _st.rpm = 1300.0; _st.rpm_max = float(_stat(kl).n_max); _st.gear = 2; _ton = Rolle.new(); raum.visual.add_child(_ton); _ton.motor = load("res://scripts/audio/engine_audio.gd").new(); _ton.add_child(_ton.motor); _ton.motor.setup(kl.bike, kl); Stil.ton("kick"); raum.visual.kick()
func _lauf_schritt(dt: float) -> void:
	_lauf += dt; var d := 5.2; var x := clampf((_lauf - .6) / d, 0.0, 1.0); if _kurve: _kurve.lauf = x
	if _st and is_instance_valid(_ton): _st.throttle = 1.0 if x > 0.0 and x < 1.0 else 0.0; _st.load = _st.throttle; _st.rpm = lerpf(1300.0, _st.rpm_max, x) if _lauf < d + .7 else lerpf(_st.rpm_max, 1300.0, clampf(_lauf - d - .7, 0, 1)); _ton.motor.update_state(_st, dt)
	if _lauf > d + 1.7: _lauf_ende(true)
func _lauf_ende(ganz := false) -> void:
	if _lauf < 0.0: return
	_lauf = -1.0; if _kurve and is_instance_valid(_kurve): _kurve.lauf = 1.0
	_ton_weg(); if not ganz: return
	var c := _cfg(); var s := _stat(c); _melde("%s PS und %d km/h Spitze. %s" % [Stil.komma(s.ps), roundi(s.vmax), _wheelie(c)]); if not frei and kunde == "": c.pruefung = {parts = c.parts.duplicate(), setup = c.get("setup", {}).duplicate() if c.get("setup") is Dictionary else {}}; Game.save()
func _ton_weg() -> void:
	if is_instance_valid(_ton): _ton.queue_free()
	_ton = null; _st = null

# ------------------------------------------------------------------ KUNDEN: fremde Mopeds nach Wunsch umbauen
func _kunden() -> void:
	_titel_links("Kunden", "Leute bringen dir ihr Moped. Du baust um, sie zahlen."); raum.blick("ganz"); var l: Array = jobs.kunden.orders() if jobs and jobs.get("kunden") else []
	if l.is_empty(): _ll.add_child(Stil.label("Gerade steht niemand vor der Tür. Schau später noch mal rein.", "text", Stil.TEXT2, true)); return
	for o: Dictionary in l: var p := _posten({leistung = "blitz", look = "pinsel", reparatur = "werkzeug"}.get(o.typ, "person"), o.titel, "%s · %s" % [o.name, o.moped_name], Stil.geld(o.lohn), 66); p.schluessel = "k:" + o.id; p.an = o.status == "an"; p.focus_entered.connect(_kunde_info.bind(o)); p.pressed.connect(_nach_rechts)
	_kunde_info(l[0])
func _ziele(o: Dictionary) -> void: for z: Dictionary in o.ziele: _rv.add_child(T2.punkt("haken" if z.ok else "los", "%s (%s)" % [z.text, z.ist], Stil.gut() if z.ok else Stil.TEXT3))
func _kunde_info(o: Dictionary) -> void:
	_rechts_leer(); _rv.add_child(Stil.label(o.titel, "titel2", null, true)); _rv.add_child(Stil.label("%s, %s" % [o.name, o.info], "hinweis", null, true)); _rv.add_child(Stil.label("„%s“" % o.text, "text", Stil.TEXT, true)); _rv.add_child(B.trenner()); _ziele(o); _rv.add_child(B.trenner()); _rv.add_child(T2.zeile("Dein Lohn", Stil.geld(o.lohn), Stil.AKZENT)); _rv.add_child(T2.zeile("Geld für Teile", Stil.geld(o.rest))); _rv.add_child(T2.zeile("Zeit", "noch %d Tage" % o.frist if o.frist != 1 else "noch 1 Tag"))
	_knopf(_ru, "Moped annehmen" if o.status != "an" else "Weitermachen", "haupt", _kunde_auf.bind(o.id), "werkzeug"); if o.status != "an": _knopf(_ru, "Ablehnen", "leise", func() -> void: jobs.kunden.ablehnen(o.id); _seite("Kunden"))
func _order() -> Dictionary:
	if jobs == null or not jobs.get("kunden"): return {}
	for o: Dictionary in jobs.kunden.orders(): if o.id == kunde: return o
	return {}
func _kunde_auf(id: String) -> void:
	if not _kann(): return
	for o: Dictionary in jobs.kunden.orders(): if o.id == id and o.status != "an" and not jobs.kunden.annehmen(id): _melde(str(jobs.kunden.get("meldung")), "ui_fehler"); return
	kunde = id; gruppe = "motor"; offen = ""; _seiten = ["Auftrag", "Umbauen"]; _reiter.namen = _seiten; _reiter.i = 0; _reiter._b = 0.0; _reiter.neu(); _vor.clear(); _stats.clear(); _raum_neu(); raum.blick("ganz"); _seite("Auftrag")
func _kunde_zu() -> void: var id := kunde; kunde = ""; _seiten = SEITEN; _reiter.namen = _seiten; _reiter.i = SEITEN.find("Kunden"); _reiter._b = 0.0; _reiter.neu(); gruppe = "pakete"; offen = ""; _vor.clear(); _raum_neu(); raum.blick("ganz"); _seite("Kunden", "k:" + id)
func _auftrag() -> void:
	var o := _order(); if o.is_empty(): _kunde_zu.call_deferred(); return
	_titel_links("Auftrag", o.name); raum.blick("ganz")
	if o.typ == "reparatur":
		for v: Dictionary in jobs.kunden.verdacht(kunde): var p := _posten(v.slot, v.name, "Schon geprüft" if v.geprueft else "Noch nicht geprüft", Stil.geld(v.preis), 62); p.schluessel = "v:" + v.slot; p.focus_entered.connect(_verdacht_info.bind(v, "")); p.pressed.connect(_nach_rechts)
	else:
		for z: Dictionary in o.ziele: _ll.add_child(T2.punkt("haken" if z.ok else "los", z.text, Stil.gut() if z.ok else Stil.TEXT3))
		_ll.add_child(Stil.label("Geh auf „Umbauen“, bis alles einen Haken hat.", "hinweis", null, true))
	var fertig := _knopf(_lu, "Moped zurückgeben", "haupt", _abgeben, "geld", Stil.geld(o.lohn)); fertig.disabled = not o.ok; _knopf(_lu, "Später weitermachen", "leise", _kunde_zu); _rv.add_child(Stil.label(o.titel, "titel2", null, true)); _rv.add_child(Stil.label("„%s“" % o.text, "text", Stil.TEXT, true)); _rv.add_child(B.trenner()); _ziele(o); _rv.add_child(T2.zeile("Geld für Teile", Stil.geld(o.rest)))
func _verdacht_info(v: Dictionary, fund: String) -> void:
	_rechts_leer(); raum.blick(v.slot); var o := _order(); _rv.add_child(Stil.label(v.name, "titel2")); _rv.add_child(Stil.label("„%s“" % o.get("text", ""), "text", Stil.TEXT2, true)); if fund != "": _rv.add_child(T2.punkt("suche", fund, Stil.AKZENT))
	_knopf(_ru, "Prüfen", "haupt", func() -> void: Stil.ton("ratsche"); raum.funken(v.slot); _verdacht_info(v, jobs.kunden.pruefen(kunde, v.slot)); var f := erster(_ru); if f: f.grab_focus(), "suche"); _knopf(_ru, "Austauschen", "normal", _tauschen.bind(v), "werkzeug", Stil.geld(v.preis)); _ru.add_child(Stil.label("Prüfen kostet nichts. Wer gleich das richtige Teil tauscht, bekommt mehr Trinkgeld.", "hinweis", null, true))
func _tauschen(v: Dictionary) -> void:
	klicks += 1; var ok: bool = jobs.kunden.tauschen(kunde, v.slot); if ok: raum.einbau([v.slot], _helfer(v.slot)); _melde("%s ist getauscht." % v.name)
	else: _melde(str(jobs.kunden.get("meldung")), "ui_fehler")
	_seite("Auftrag", "v:" + v.slot)
## Kundenteile: Serienteile kosten den Ersatzteil-Preis, Teile aus deinem Regal nichts
func _anfang_von(s: String) -> String: return str((jobs.kunden._hol(kunde).get("anfang", {}) as Dictionary).get(s, ""))
func _kundenpreis(id: String) -> int:
	var p := U.teil(id); var s := str(p.slot); if s in jobs.kunden.eingebaut(kunde) and _anfang_von(s) == id: return 0
	if _im_lager(id): return 0
	return int(p.get("price", 0)) if int(p.get("price", 0)) > 0 else int(jobs.kunden.W.ersatz(s))
func _kann_ab(s: String, ohne: String) -> bool: return s in jobs.kunden.eingebaut(kunde) and _anfang_von(s) == ohne
func _kunde_anbauen(ids: Array, karte: String) -> void:
	var l := U.kette(_cfg(), ids, _habe); if l.is_empty(): _melde("Das ist schon dran."); return
	if _preis(l) > _geld_da(): _melde("Dir fehlen %s." % Stil.geld(_preis(l) - _geld_da()), "ui_fehler"); return
	for i: String in l:
		for q: Dictionary in Mot.missing(_cfg(), i): jobs.kunden.einbauen(kunde, q.id, "neu")                  # gleiches Fach: Zwischenstufe wird gleich wieder verrechnet
		var s := str(U.teil(i).slot); var ok: bool = jobs.kunden.ausbauen(kunde, s) if s in jobs.kunden.eingebaut(kunde) and _anfang_von(s) == i else jobs.kunden.einbauen(kunde, i, "lager" if _im_lager(i) else "neu")
		if not ok: _melde(str(jobs.kunden.get("meldung")), "ui_fehler"); _stats.clear(); _raum_neu(); _rechts("t:" + karte, true); return
	_stats.clear(); _nach_einbau(l, karte); _melde("Alles erfüllt. Gib das Moped zurück!" if jobs.kunden.check(kunde).ok else "%s ist dran." % U.teil(l[-1]).name)
func _abgeben() -> void: klicks += 1; if jobs.kunden.deliver(kunde): Stil.ton("kasse"); _melde("Moped übergeben. Der Lohn ist auf deinem Konto."); _kunde_zu()
