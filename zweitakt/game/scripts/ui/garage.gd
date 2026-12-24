extends "res://scripts/ui/schirm.gd"
## WERKSTATT: Moped gross im Raum, Kamera faehrt zum gewaehlten Bauteil.
##   ui.open_garage()   Daten: {seite = "Umbauen"|"Einstellen"|"Lack"|"Look"|"Zustand"|"Prüfstand"|"Serie"|"Kunden", slot = "auspuff", moped = "s51", kunde = "auftrags-id"}
## Umbauen: Gruppen und Slots kommen aus dem Katalog; Teil anwaehlen = Vorschau am Moped, Vorher -> Nachher, Voraussetzungen, legal oder nicht. Selbst einbauen (schraube.gd) oder machen lassen.
## Geld laeuft immer ueber economy.gd bzw. kunden.gd, Zustand ueber verschleiss.gd. Innenraum: raum3d.gd (Spaetschicht-Keller, wenn gebaut).
const T2 := preload("res://scripts/ui/teil2.gd")
const Raum := preload("res://scripts/ui/raum3d.gd")
const Schraube := preload("res://scripts/ui/schraube.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Zul := preload("res://scripts/law/zulassung.gd")
const Kz := preload("res://scripts/law/kennzeichen.gd")
const SEITEN := ["Umbauen", "Einstellen", "Lack", "Look", "Zustand", "Prüfstand", "Serie", "Kunden"]
const GRUPPE_SYM := {"Motor": "motor", "Gemisch & Auspuff": "mischung", "Antrieb": "getriebe", "Fahrwerk": "daempfer", "Haltung & Cockpit": "lenker", "Licht & Hupe": "scheinwerfer", "Anbau & Look": "design", "Wahnsinn": "blitz"}
const WER_NAME := {toni = "Toni", jessi = "Jessi", olaf = "Olaf"}
## [Schluessel, Name, Einheit, Nachkommastellen, 1 = mehr ist besser / -1 = weniger, voller Balken, kleinster Unterschied, der zaehlt]
const WERTE := [
	["ps", "Leistung", "PS", 1, 1, 24.0, .05], ["nm", "Drehmoment", "Nm", 1, 1, 24.0, .05], ["vmax", "Spitze", "km/h", 0, 1, 150.0, .5], ["t50", "0 auf 50 km/h", "s", 1, -1, 16.0, .05], ["wheelie", "Wheelie-Kraft", "%", 0, 1, 1.4, .005], ["grip", "Halt auf der Straße", "%", 0, 1, 1.6, .005], ["grip_off", "Halt im Gelände", "%", 0, 1, 1.6, .005],
	["grip_nass", "Halt bei Nässe", "%", 0, 1, 1.6, .005], ["bremsweg50", "Bremsweg aus 50", "m", 1, -1, 24.0, .05], ["wendig", "Wendigkeit", "%", 0, 1, 1.4, .005], ["gewicht", "Gewicht", "kg", 1, -1, 110.0, .05], ["komfort", "Bequemlichkeit", "%", 0, 1, 1.6, .005], ["hitze", "Hitze im Motor", "%", 0, -1, 1.2, .005],
	["stil", "Stil", "Punkte", 0, 1, 60.0, .5], ["licht", "Licht", "%", 0, 1, 2.6, .005], ["schutz", "Sturzschutz", "%", 0, 1, 1.4, .005], ["laden", "Ladeplatz", "", 0, 1, 4.0, .5], ["polizei", "Fällt der Polizei auf", "%", 0, -1, 1.2, .005], ["passung", "Abstimmung", "%", 0, 1, 1.0, .005]]
## Serienfarben aus der Simson-Zeit und passende dazu
const FARBEN := [["#7a1f1c", "Kirschrot"], ["#b3231c", "Flammrot"], ["#c75a1c", "Orange"], ["#e2a72c", "Rapsgelb"], ["#efe9da", "Pastellweiß"], ["#f4f5f6", "Reinweiß"], ["#2f6b3c", "Billardgrün"], ["#1d4a33", "Tannengrün"], ["#5d6b3a", "Olivgrün"], ["#9fb98a", "Lindgrün"], ["#2f8f86", "Türkis"], ["#8fb7c9", "Pastellblau"],
	["#3c6e9e", "Atlantikblau"], ["#1f4f9c", "Olympiablau"], ["#17264a", "Nachtblau"], ["#5a3a78", "Pflaume"], ["#8a5a35", "Saharabraun"], ["#4c3426", "Biberbraun"], ["#8d8f86", "Tundragrau"], ["#4a4f57", "Schiefergrau"], ["#b9bcc0", "Silber"], ["#d0d0d0", "Alu blank"], ["#2a2a2c", "Anthrazit"], ["#151515", "Schwarz"]]
const BEREICHE := [["lack", "Lack", 40, "tank", "Tank und Seitendeckel"], ["lack2", "Zweitfarbe", 25, "hinten", "Schutzbleche und Kleinteile"], ["felge", "Felgen", 25, "vorderrad", "Ringe und Naben"], ["sitz", "Sitzbank", 20, "sitz", "Bezug"], ["rahmen", "Rahmen", 45, "unten", "Rahmen und Schwinge"], ["motor", "Motorblock", 30, "motor", "Gehäuse und Deckel"], ["feder", "Federn", 15, "daempfer", "Federn an den Stoßdämpfern"]]
const FINISH := [["uni", "Glanz"], ["metallic", "Metallic"], ["perl", "Perleffekt"], ["matt", "Matt"]]
const PREIS_FINISH := 30; const PREIS_DESIGN := 15; const PREIS_NUMMER := 5; const PREIS_SCHILD := 10; const SELBST_KM := 45.0; const LOOKS := 5
var seite := "Umbauen"; var moped := "s51"; var kunde := ""; var slot := ""; var teil := ""; var bereich := "lack"
var raum: Node3D; var eco: Node; var jobs: Node; var frei := false                     ## frei = nur anschauen (Hauptmenue ohne Spielstand)
var _reiter: B.Reiter; var _l: B.Glas; var _r: B.Glas; var _lk: VBoxContainer; var _ll: VBoxContainer; var _lu: VBoxContainer; var _rr: ScrollContainer; var _rv: VBoxContainer; var _ru: VBoxContainer; var _text: Label; var _mit: Control
var _wahl: B.Knopf; var _fahr: B.Knopf; var _kurz: Label; var _gruppe := ""; var _offen := false; var _vor := {}; var _sch: Control; var _rechne: Array = []; var _vorschau := ""; var _vt := 0.0; var _stats := {}; var _pannen: Node; var _seiten: Array = SEITEN; var _mt := 0.0; var _neu := true
var _kurve: T2.Kurve; var _lauf := -1.0; var _ton: Node3D; var _st: RefCounted; var _gegen := "serie"; var _nichts := false; var _ziel: Control; var _lr: ScrollContainer; var _anfang := 3

func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Zurück"], ["blaettern", "Bereich"], ["schieben", "Moped drehen"]]
func bauen() -> void:
	add_child(T2.Saum.new())
	eco = get_tree().get_first_node_in_group("economy"); jobs = get_tree().get_first_node_in_group("jobs"); frei = not Game.has_save() and not ui.im_spiel; moped = str(Game.state.get("current", "s51"))
	if eco == null: eco = load("res://scripts/career/economy.gd").new(); add_child(eco); eco.process_mode = Node.PROCESS_MODE_DISABLED
	var kr := B.reihe(12); _kurz = Stil.label("", "zahl2", Stil.TEXT); _kurz.size_flags_vertical = SIZE_SHRINK_CENTER; kr.add_child(_kurz); kr.add_child(B.luft(0, 10)); _fahr = B.Knopf.new("Damit fahren", "haupt"); _fahr.pressed.connect(_damit_fahren); kr.add_child(_fahr); _wahl = B.Knopf.new("", "normal", "moped"); _wahl.pressed.connect(_naechstes); kr.add_child(_wahl)
	kopf("Werkstatt", "", true, kr); _reiter = B.Reiter.new(SEITEN, 24); _reiter.gewechselt.connect(_wechsel); inhalt.add_child(_reiter); var r := B.reihe(24); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r)
	_l = B.Glas.new(18); _l.custom_minimum_size.x = 452; r.add_child(_l); var lv := B.spalte(12); _l.add_child(lv); _lk = B.spalte(2); lv.add_child(_lk); var lr := B.rolle(); _lr = lr; lv.add_child(lr); var lm := B.rand(0, 2, 10, 6); lm.size_flags_horizontal = SIZE_EXPAND_FILL; lr.add_child(lm); _ll = B.spalte(6); lm.add_child(_ll); _lu = B.spalte(8); lv.add_child(_lu)
	_mit = B.spalte(8); _mit.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(_mit); _mit.add_child(B.fuell()); _text = Stil.label("", "kopf2", Stil.TEXT, true); _text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _text.add_theme_constant_override("outline_size", 8); _text.add_theme_color_override("font_outline_color", Color(0, 0, 0, .7)); _mit.add_child(_text); _mit.add_child(B.luft(18))
	_r = B.Glas.new(22); _r.custom_minimum_size.x = 520; r.add_child(_r); var rv := B.spalte(14); _r.add_child(rv); _rr = B.rolle(); rv.add_child(_rr); var rm := B.rand(0, 0, 10, 0); rm.size_flags_horizontal = SIZE_EXPAND_FILL; _rr.add_child(rm); _rv = B.spalte(10); rm.add_child(_rv); _ru = B.spalte(10); rv.add_child(_ru); _ll.child_entered_tree.connect(_fest.bind(404.0)); _rv.child_entered_tree.connect(_fest.bind(464.0)); _ru.child_entered_tree.connect(_fest.bind(474.0)); _lu.child_entered_tree.connect(_fest.bind(414.0))
## Umbrechende Texte gleich in der richtigen Breite messen, sonst ruckelt die Tafel beim Aufbauen
static func _fest(n: Node, b: float) -> void:
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = b
	elif n is HBoxContainer: for c in n.get_children(): if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: c.custom_minimum_size.x = b - 34.0
func auf(d: Dictionary) -> void:
	if d.has("moped") and Game.state.bikes.has(d.moped): moped = d.moped
	raum = Raum.new(); raum.auf(self, "spaet"); move_child(raum, 0); raum.versatz = Vector2(-.02, .02); raum.moped(moped, _cfg())
	if d.has("slot"): slot = d.slot; _gruppe = _gruppe_von(slot); _offen = true
	if d.has("kunde"): _kunde_auf(d.kunde); return
	var i := SEITEN.find(d.get("seite", "Umbauen")); if i > 0: _reiter.setze(i)
	else: _seite("Umbauen")
	Stil.herein(_l, Vector2(-40, 0), .05); Stil.herein(_r, Vector2(40, 0), .1); Stil.herein(_reiter, Vector2(0, -10), .02)
func zu() -> void:
	_ton_weg(); if raum: raum.zu(); raum = null
func wieder() -> void: _alles_neu()
func blaettern(d: int) -> void: if _sch == null: _reiter.blaettern(d)
func zurueck() -> bool:
	if _sch: _sch.ueberspringen(); return true
	if _lauf >= 0.0: _lauf_ende(); return true
	if seite == "Umbauen" and _offen: _offen = false; teil = ""; _zeige_echt(); raum.blick("ganz"); _seite(seite); return true
	if kunde != "": _kunde_zu(); return true
	return false
func fokus_start() -> Control: return _erstes_links()
func _erstes_links() -> Control: var c := erster(_ll); return c if c else erster(_r)

# ------------------------------------------------------------------ Daten
func _cfg() -> Dictionary:
	if kunde != "" and jobs and jobs.kunden: return jobs.kunden.moped(kunde)
	return Game.state.bikes.get(moped, Game.stock_config(moped))
func _cfg_vor() -> Dictionary:
	var c := _cfg().duplicate(true)
	for k: String in ["colors", "design"]:
		if _vor.has(k): var q: Dictionary = c[k] if c.get(k) is Dictionary else {}; q.merge(_vor[k], true); c[k] = q
	if _vor.has("startnummer"): c.startnummer = _vor.startnummer
	return c
func _stat(c: Dictionary) -> Dictionary:
	var h := hash([c.get("bike"), c.get("parts"), c.get("setup")]); if not _stats.has(h): _stats[h] = Dyno.stats(c)
	return _stats[h]
func _mit_teil(id: String) -> Dictionary: var c := _cfg().duplicate(true); c.parts[Game.part(id).slot] = id; return c
func _name(id := "") -> String: return str(Game.catalog.bikes.get(id if id != "" else str(_cfg().get("bike", moped)), {}).get("name", "Moped"))
func _serienteil(s: String) -> String: return str(Game.catalog.bikes.get(str(_cfg().get("bike", moped)), {}).get("stock", {}).get(s, ""))
func _drin(s: String) -> String: return str(_cfg().parts.get(s, _serienteil(s)))
func _slot_daten(s: String) -> Dictionary:
	for q: Dictionary in Game.catalog.slots: if q.id == s: return q
	return {id = s, name = s.capitalize(), group = "", desc = ""}
func _gruppen() -> Array:
	var o := []; var b := str(_cfg().get("bike", moped))
	for s: Dictionary in Game.catalog.slots:
		if _passende(s.id, b).size() < 2: continue
		if o.is_empty() or o[-1][0] != s.group: o.append([s.group, []])
		o[-1][1].append(s.id)
	return o
func _gruppe_von(s: String) -> String: return str(_slot_daten(s).group)
func _passende(s: String, b := "") -> Array:
	if b == "": b = str(_cfg().get("bike", moped))
	var l: Array = Game.catalog.parts.filter(func(p: Dictionary) -> bool: return p.slot == s and ((p.fits as Array).is_empty() or b in p.fits)); var st := _serienteil(s); l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (-1 if x.id == st else int(x.price)) < (-1 if y.id == st else int(y.price))); return l
func _wer(s: String) -> String:
	var t: Array = Pan.daten().get("teile", {}).get(s, []); if t.size() > 1: return t[1]
	return {"Motor": "toni", "Antrieb": "toni", "Gemisch & Auspuff": "jessi", "Licht & Hupe": "jessi"}.get(_gruppe_von(s), "olaf")
const Pan := preload("res://scripts/ui/pannen_daten.gd")
func _rabatt(wer := "") -> float: return float(jobs.spaet.rabatt(wer)) if jobs and jobs.get("spaet") and jobs.spaet.has_method("rabatt") else 0.0
func _lohn(id: String) -> int:
	var p := Game.part(id); var x := clampf(8.0 + float(p.get("price", 0)) * .11, 10.0, 130.0); x = float(raum.spaet.lohn(p.slot, x)) if raum and raum.spaet and raum.spaet.has_method("lohn") else x * (1.0 - _rabatt(_wer(p.slot)))      # unten mit Nachtrabatt
	return maxi(5, int(roundf(x / 5.0)) * 5)
func _geld_da() -> int: return int(Game.state.get("money", 0))
## Verschleiss-Knoten: der vom Fahrer, sonst ein eigener (Hauptmenue)
func _pan() -> Node:
	if is_instance_valid(_pannen): return _pannen
	var p: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null
	if p is Node and p.has_method("reparieren_alles"): _pannen = p
	else: _pannen = load("res://scripts/bike/verschleiss.gd").new(); _pannen.process_mode = Node.PROCESS_MODE_DISABLED; add_child(_pannen)
	return _pannen
func _zustand(s: String) -> float: return float(_pan().zustand(s, moped)) if kunde == "" else 1.0
func _defekt(s: String) -> bool:
	if kunde != "": return false
	for d: Dictionary in _pan().defekte(moped): if d.get("slot", "") == s: return true
	return false
static func _anteil(k: Array, x: float) -> float: return x * 100.0 if k[2] == "%" else x
static func _wt(k: Array, x: float) -> String: var t := Stil.komma(_anteil(k, x), k[3]) if k[3] > 0 else str(roundi(_anteil(k, x))); return t + (" " + k[2] if k[2] != "" else "")

# ------------------------------------------------------------------ Rahmen
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05)
	if _mt > 0.0: _mt -= dt; if _mt <= 0.0: var t := Stil.zug(_text, .3); t.tween_property(_text, "modulate:a", 0.0, .3)
	if _anfang > 0: _anfang -= 1; _lr.scroll_vertical = 0
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus()
		_ziel = null
	if _vt > 0.0: _vt -= dt; if _vt <= 0.0: _vorschau_zeigen()
	if not _rechne.is_empty(): _rechne_eins()
	if _lauf >= 0.0: _lauf_schritt(dt)
func _melde(t: String, ton := "") -> void: _text.text = t; _text.modulate.a = 1.0; _mt = 5.0; if ton != "": Stil.ton(ton)
func _wechsel(i: int) -> void: _offen = false; teil = ""; _vor.clear(); _lauf_ende(); _zeige_echt(); _seite(_seiten[i])
func _alles_neu() -> void: _stats.clear(); _zeige_echt(); _seite(seite)
func _zeige_echt() -> void: if raum and _vorschau != "": _vorschau = ""; raum.moped(_cfg().get("bike", moped), _cfg_vor())
func _raum_neu() -> void: _vorschau = ""; if raum: raum.moped(_cfg().get("bike", moped), _cfg_vor())
func _seite(n: String, merke := "") -> void:
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var war := fo == null or is_ancestor_of(fo); seite = n; _rechne.clear(); _kurve = null
	B.leeren(_lk); B.leeren(_ll); B.leeren(_lu); _rechts_leer(); _r.custom_minimum_size.x = 520; _rr.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO; (_rr.get_child(0) as Control).size_flags_vertical = SIZE_FILL; _rv.size_flags_vertical = SIZE_FILL; _kopfzeile()
	match n:
		"Umbauen":
			if _offen: _teileliste()
			else: _slotliste()
		"Einstellen": _einstellen()
		"Lack": _lack()
		"Look": _look()
		"Zustand": _zustandsliste()
		"Prüfstand": _pruefstand()
		"Serie": _serie()
		"Kunden": _kunden()
		"Auftrag": _auftrag()
	_text.text = "" if _mt <= 0.0 else _text.text; raum.versatz = Vector2(-.02, .02) if n != "Prüfstand" else Vector2(-.30, .02)
	if war and not _neu:
		var f := _finde(merke) if merke != "" else null; if f == null: f = _erstes_links()
		if f: _ziel = f
	_neu = false
## Enter auf einer Listenzeile: weiter zu den Knoepfen rechts
func _nach_rechts() -> void:
	var f := erster(_rv); if f == null: f = erster(_ru)
	if f: f.grab_focus()
	else: Stil.ton("ui_fehler")
func _finde(k: String) -> Control:
	for v: Node in [_ll, _lu, _ru, _rv]: for c in v.get_children(): if c.get("schluessel") is String and c.schluessel == k: return c
	return null
func _rechts_leer() -> void: B.leeren(_rv); B.leeren(_ru); _rr.scroll_vertical = 0
func _titel_links(t: String, u := "") -> void: _lk.add_child(Stil.label(t, "kopf")); if u != "": _lk.add_child(Stil.label(u, "hinweis", null, true))
func _kopfzeile() -> void:
	var c := _cfg(); var st := _stat(c); _kurz.text = "%s PS   %s Nm   %d km/h" % [Stil.komma(st.ps), Stil.komma(st.nm), roundi(st.vmax)]; var n: int = Game.state.bikes.size(); _wahl.titel = _name() if kunde == "" else "Kunde: " + _name(); var i := (Game.state.bikes as Dictionary).keys().find(moped); _wahl.preis = "%d/%d" % [i + 1, n] if n > 1 and kunde == "" else ""; _wahl.messen(); var fest: bool = n < 2 or kunde != ""; _wahl.art = "leise" if fest else "normal"; _wahl.focus_mode = FOCUS_NONE if fest else FOCUS_ALL; _wahl.mouse_filter = MOUSE_FILTER_IGNORE if fest else MOUSE_FILTER_STOP
	_fahr.visible = kunde == "" and moped != str(Game.state.current)
func _naechstes() -> void:
	var l: Array = (Game.state.bikes as Dictionary).keys(); moped = l[(l.find(moped) + 1) % l.size()]; _vor.clear(); _offen = false; _raum_neu(); raum.blick("ganz"); _seite(seite); _ziel = _wahl
func _damit_fahren() -> void: if eco.wechseln(moped): _melde("%s steht bereit." % _name(), "ui_erfolg"); _pannen = null; _seite(seite); _ziel = _wahl
func _knopf(ziel: Node, t: String, art: String, tu: Callable, sym := "", preis := "") -> B.Knopf: var k := B.Knopf.new(t, art, sym); k.preis = preis; k.messen(); k.size_flags_horizontal = SIZE_EXPAND_FILL; k.pressed.connect(tu); ziel.add_child(k); return k
func _posten(sym: String, t: String, u := "", re := "", hoch := 62.0) -> T2.Posten: var p := T2.Posten.new(sym, t, u, re, hoch); _ll.add_child(p); return p
func _kann() -> bool:
	if frei: _melde("Starte zuerst ein Spiel. Dann gehört dir das Moped.", "ui_fehler"); return false
	return true

# ------------------------------------------------------------------ UMBAUEN: Slots
## 22 bis 5 Uhr hat die Spaetschicht eigene Angebote (shop/spaetschicht.gd): Restposten, Nachtrabatt
func _nachtangebote() -> void:
	var sp: Node = raum.spaet if raum else null; if sp == null or frei or kunde != "" or not sp.has_method("nachtangebote"): return
	for o: Dictionary in sp.nachtangebote():
		var pr := int(o.get("preis", 0)); var p := _posten(str(o.get("slot", "kerze")), str(o.get("titel", "Nachtangebot")), "Nur heute Nacht", Stil.geld(pr), 62); p.schluessel = "n:" + str(o.get("id", "")); p.farbe = Stil.AKZENT; p.focus_entered.connect(_nacht_info.bind(o)); p.pressed.connect(func() -> void: var f := erster(_ru); if f: f.grab_focus())
func _nacht_info(o: Dictionary) -> void:
	_rechts_leer(); var pr := int(o.get("preis", 0)); var alt := int(o.get("alt", 0)); if str(o.get("slot", "")) != "": raum.blick(o.slot)
	_rv.add_child(Stil.label(str(o.get("titel", "Nachtangebot")), "titel2")); _rv.add_child(Stil.label("„%s“" % str(o.get("text", "")), "text", Stil.TEXT2, true)); _rv.add_child(T2.zeile("Von", str(o.get("wer", "")).capitalize(), null, "text")); if alt > pr: _rv.add_child(T2.zeile("Sonst", Stil.geld(alt))); _rv.add_child(T2.zeile("Du sparst", Stil.geld(alt - pr), Stil.gut()))
	var k := _knopf(_ru, "Annehmen", "haupt", func() -> void:
		var ok: bool = raum.spaet.annehmen(o.id); Stil.ton("kasse" if ok else "ui_fehler"); if ok: raum.moped(moped, _cfg()); _geaendert()
		_melde("Abgemacht." if ok else "Das geht gerade nicht."); _seite(seite), "haken", Stil.geld(pr)); k.disabled = _geld_da() < pr
func _slotliste() -> void:
	_titel_links("Bauteile", "Wähle eine Stelle am Moped. Teile kannst du ansehen, bevor du kaufst."); var g := _gruppen(); if _gruppe == "": _gruppe = g[0][0]
	_nachtangebote()
	for q: Array in g:
		var n := 0; var kaputt := false; for s: String in q[1]: if _drin(s) != _serienteil(s): n += 1
		for s: String in q[1]: kaputt = kaputt or _defekt(s)
		var k := _posten(GRUPPE_SYM.get(q[0], "zahnrad"), q[0], "", "", 54); k.kopfzeile = true; k.offen = q[0] == _gruppe; k.schluessel = "g:" + q[0]; k.marke = "Defekt" if kaputt else ("%d umgebaut" % n if n > 0 else ""); k.marke_farbe = Stil.schlecht() if kaputt else Stil.AKZENT
		k.pressed.connect(func() -> void: _gruppe = q[0] if _gruppe != q[0] else "-"; _seite(seite, "g:" + q[0])); if not k.offen: continue
		for s: String in q[1]:
			var d := _slot_daten(s); var id := _drin(s); var p := _posten(s, d.name, Game.part(id).get("name", "Serienteil"), "", 58); p.einzug = 18; p.pfeil = true; p.an = id != _serienteil(s); p.schluessel = "s:" + s; if _defekt(s): p.marke = "Defekt"; p.marke_farbe = Stil.schlecht()
			elif _zustand(s) < .6: p.marke = "%d %%" % roundi(_zustand(s) * 100); p.marke_farbe = Stil.status(_zustand(s))
			p.focus_entered.connect(_slot_an.bind(s)); p.pressed.connect(_slot_auf.bind(s))
	if slot == "" or _gruppe_von(slot) != _gruppe: _ueberblick()
	else: _slot_info()
func _slot_an(s: String) -> void: if slot != s or _rv.get_child_count() == 0 or _nichts: slot = s; raum.blick(s); _slot_info()
func _slot_auf(s: String) -> void: slot = s; _offen = true; teil = ""; raum.blick(s); _seite("Umbauen", "t:" + _drin(s))
func _ueberblick() -> void:
	_rechts_leer(); _nichts = true; var c := _cfg(); var st := _stat(c); var se := _stat({bike = c.bike, parts = Game.catalog.bikes[c.bike].stock}); _rv.add_child(Stil.label(_name(), "titel2")); _rv.add_child(Stil.label("Serie im Vergleich zu deinem Umbau", "hinweis")); _werte_zeilen(se, st, ["ps", "nm", "vmax", "t50", "gewicht", "bremsweg50"], true); _rv.add_child(B.trenner()); _wheelie_zeile(c)
	for h: Dictionary in Dyno.hinweise(c).slice(0, 3): _rv.add_child(_hinweis(h))
	if kunde == "": _papier_zeile()
func _hinweis(h: Dictionary) -> Control: return T2.punkt({ok = "haken", warn = "warnung", bad = "warnung"}.get(h.art, "info"), h.text, {ok = Stil.gut(), warn = Stil.WARNUNG, bad = Stil.schlecht()}.get(h.art, Stil.TEXT2))
func _wheelie_zeile(c: Dictionary) -> void: var x := Dyno.wheelie_stufe(c); _rv.add_child(T2.punkt("moped", ["Wheelie: Vorderrad steigt nur mit der Kupplung.", "Wheelie: Gas und Gewicht nach hinten reichen.", "Wheelie: Gas allein reicht. Festhalten!"][x], [Stil.TEXT3, Stil.WARNUNG, Stil.gut()][x]))
func _papier_zeile() -> void:
	if not Zul.hat(moped): return
	var s := Zul.status(moped); _rv.add_child(T2.punkt("schild" if s.legal else "warnung", "Legal auf der Straße." if s.legal else str(s.gruende[0]) if not s.gruende.is_empty() else "Nicht legal.", Stil.gut() if s.legal else Stil.WARNUNG))
func _slot_info() -> void:
	_rechts_leer(); _nichts = false; var d := _slot_daten(slot); var id := _drin(slot); var p := Game.part(id); _rv.add_child(Stil.label(d.name.to_upper(), "klein", Stil.AKZENT)); _rv.add_child(Stil.label(p.get("name", "Serienteil"), "titel2", null, true)); _rv.add_child(Stil.label(p.get("desc", d.desc), "text", Stil.TEXT2, true)); _rv.add_child(B.trenner()); _rv.add_child(Stil.label(d.desc, "leise", null, true))
	if kunde == "" and Pan.daten().get("teile", {}).has(slot): _zustand_balken(slot)
	_gesetz(p); var n := _passende(slot).size(); _knopf(_ru, "%d Teile ansehen" % n, "haupt", _slot_auf.bind(slot), "pfeil_r"); if _defekt(slot) or _zustand(slot) < .7: _knopf(_ru, "Reparieren", "normal", func() -> void: _reiter.setze(_seiten.find("Zustand")), "werkzeug")
func _zustand_balken(s: String) -> void: var z := _zustand(s); _rv.add_child(T2.zeile("Zustand", "%d %%" % roundi(z * 100), Stil.status(z))); var b := B.Balken.new(8); b.setze(z, z, true); _rv.add_child(b)
func _gesetz(p: Dictionary) -> void:
	match Zul.regel(p, Game.catalog.bikes[_cfg().bike].stock):
		"pflicht": _rv.add_child(T2.punkt("schild", "Muss eingetragen werden. Das macht das Rathaus.", Stil.WARNUNG, "leise"))
		"nie": _rv.add_child(T2.punkt("warnung", "Auf der Straße nie erlaubt. Wer dich damit anhält, kassiert.", Stil.schlecht(), "leise"))
		_:
			if float((p.get("mods", {}) as Dictionary).get("polizei_p", 0.0)) > 0.0: _rv.add_child(T2.punkt("warnung", "Geht, aber die Streife hält dich damit etwas öfter an.", Stil.WARNUNG, "leise"))
			else: _rv.add_child(T2.punkt("haken", "Erlaubt, ohne Eintragung.", Stil.gut(), "leise"))

# ------------------------------------------------------------------ UMBAUEN: Teile eines Slots
func _teileliste() -> void:
	var d := _slot_daten(slot); var r := B.reihe(12); _lk.add_child(r); var z := B.Knopf.new("", "normal", "pfeil_l"); z.hoehe = 46; z.messen(); z.accessibility_name = "Zurück zu den Bauteilen"; z.pressed.connect(func() -> void: zurueck()); r.add_child(z); var t := Stil.label(d.name, "kopf"); t.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(t); _lk.add_child(Stil.label(d.desc, "hinweis", null, true)); var drin := _drin(slot)
	for p: Dictionary in _passende(slot):
		var q := _posten(slot, p.name, "", "", 64); q.schluessel = "t:" + p.id; q.an = p.id == drin; _teil_stand(q, p); q.focus_entered.connect(_teil_an.bind(p.id)); q.pressed.connect(_teil_los.bind(p.id)); if p.id != drin: _rechne.append([q, p.id])
		else: q.unter = "Eingebaut"; q.unter_farbe = Stil.AKZENT
	_teil_an(teil if teil != "" else drin)
func _teil_stand(q: T2.Posten, p: Dictionary) -> void:
	if p.id == _drin(slot): return
	if _habe(p.id): q.rechts = "Im Regal" if p.id != _serienteil(slot) else "Serie"; q.rechts_farbe = Stil.TEXT2
	else: q.rechts = Stil.geld(int(p.price)); q.rechts_farbe = Stil.AKZENT if _geld_da() >= int(p.price) or kunde != "" else Stil.TEXT3
	q.gesperrt = not _fehlend(p.id).is_empty()
func _habe(id: String) -> bool:
	if kunde != "": return id == _serienteil(Game.part(id).slot) or (Game.state.get("owned", {}).get(_cfg().bike, {}) as Dictionary).has(id) and str(Game.state.bikes.get(_cfg().bike, {}).get("parts", {}).get(Game.part(id).slot, "")) != id
	return eco.besitzt(id, moped)
func _fehlend(id: String) -> Array: return Mot.missing(_cfg(), id)
const Mot := preload("res://scripts/bike/engine.gd")
## je Bild ein Teil durchrechnen (9 ms): Kurztext in der Liste
func _rechne_eins() -> void:
	var e: Array = _rechne.pop_front(); if not is_instance_valid(e[0]): return
	var a := _stat(_cfg()); var n := _stat(_mit_teil(e[1])); var l := _aenderungen(a, n); var vorn := l.filter(func(q: Array) -> bool: return q[0][2] in ["PS", "Nm", "km/h", "s"]); l = vorn + l.filter(func(q: Array) -> bool: return not q in vorn); var t := []; for k: Array in l.slice(0, 2 if vorn.is_empty() else 3): var u: float = _anteil(k[0], float(n[k[0][0]]) - float(a[k[0][0]])); t.append("%s%s %s" % ["+" if u > 0 else "−", Stil.komma(absf(u), k[0][3]) if k[0][3] > 0 else str(maxi(1, roundi(absf(u)))), (k[0][2] if not k[0][2] in ["%", "Punkte", ""] else (k[0][2] + " " if k[0][2] == "%" else "") + str(k[0][1])).strip_edges()])
	(e[0] as T2.Posten).unter = "Braucht noch ein anderes Teil" if e[0].gesperrt else ("   ".join(t) if not t.is_empty() else "Nur fürs Auge" if _slot_daten(slot).get("sichtbar", true) else "Kein messbarer Unterschied"); e[0].queue_redraw()
func _aenderungen(a: Dictionary, n: Dictionary) -> Array:
	var o := []; for k: Array in WERTE: var u := float(n.get(k[0], 0)) - float(a.get(k[0], 0)); if absf(u) >= float(k[6]): o.append([k, absf(u) / float(k[5])])
	o.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1]); return o
func _werte_zeilen(a: Dictionary, n: Dictionary, schl: Array, sofort := false) -> void:
	for k: Array in WERTE:
		if not k[0] in schl: continue
		var w := T2.Wert.new(k[1]); _rv.add_child(w); var x := float(a.get(k[0], 0)); var y := float(n.get(k[0], 0)); var u := y - x; w.setze(x / k[5], y / k[5], _wt(k, x), _wt(k, y), 0 if absf(u) < k[6] else int(signf(u)) * k[4], sofort); w.balken.set("umgekehrt", k[4] < 0)
func _teil_an(id: String) -> void:
	if teil == id and _rv.get_child_count() > 0: return
	teil = id; _vt = .14; _rechts_leer(); var p := Game.part(id); var drin := _drin(slot) == id; var a := _stat(_cfg()); var n := _stat(_mit_teil(id)); _rv.add_child(Stil.label(p.name, "titel2", null, true)); _rv.add_child(Stil.label(p.desc, "text", Stil.TEXT2, true)); _rv.add_child(B.trenner())
	var l := _aenderungen(a, n).slice(0, 6).map(func(k: Array) -> String: return k[0][0]); if l.is_empty(): l = ["ps", "nm", "vmax"]
	_werte_zeilen(a, n, l); var wa := Dyno.wheelie_stufe(_cfg()); var wn := Dyno.wheelie_stufe(_mit_teil(id)); if wa != wn: _wheelie_zeile(_mit_teil(id))
	_gesetz(p); for h: Dictionary in Dyno.hinweise(_mit_teil(id)): if h.art != "ok" and not Dyno.hinweise(_cfg()).any(func(q: Dictionary) -> bool: return q.text == h.text): _rv.add_child(_hinweis(h))
	_teil_knoepfe(p, drin)
func _teil_knoepfe(p: Dictionary, drin: bool) -> void:
	var id := str(p.id); var fehlt := _fehlend(id); var habe := _habe(id); var preis := 0 if habe else int(p.price); var wer := _wer(p.slot)
	if drin:
		_ru.add_child(T2.punkt("haken", "Ist eingebaut.", Stil.AKZENT)); if id != _serienteil(slot): _knopf(_ru, "Serienteil einbauen", "normal", _einbau.bind(_serienteil(slot), ""), "zustand")
		return
	if not fehlt.is_empty():
		_ru.add_child(Stil.label("Braucht zuerst:", "leise")); for q: Dictionary in fehlt.slice(0, 2): _knopf(_ru, q.name, "normal", func() -> void: _gruppe = _gruppe_von(q.slot); _slot_auf(q.slot); _teil_an.call_deferred(q.id); _finde_spaeter("t:" + str(q.id)), str(q.slot), Stil.geld(int(q.price)) if not _habe(q.id) else "Im Regal")
		return
	if kunde != "": _knopf(_ru, "Einbauen", "haupt", _kunde_einbau.bind(id), "werkzeug", "" if habe else Stil.geld(int(p.price))); return
	var g := _geld_da(); var a := _knopf(_ru, "Selbst einbauen" if habe else "Kaufen und selbst einbauen", "haupt", _einbau.bind(id, ""), "werkzeug", Stil.geld(preis) if preis > 0 else ""); a.disabled = g < preis; var b := _knopf(_ru, "%s einbauen lassen" % WER_NAME[wer], "normal", _einbau.bind(id, wer), "person", Stil.geld(preis + _lohn(id))); b.disabled = g < preis + _lohn(id)
	_ru.add_child(Stil.label("Dir fehlen %s. Jobs findest du im Handy." % Stil.geld(preis - g) if g < preis else "%s stellt gleich alles sauber ein." % WER_NAME[wer], "hinweis", Stil.WARNUNG if g < preis else null, true))
func _finde_spaeter(k: String) -> void: await get_tree().process_frame; var c := _finde(k); if c: c.grab_focus()
func _teil_los(id: String) -> void:
	if teil != id: _teil_an(id)
	for c in _ru.get_children(): if c is B.Knopf and not c.disabled: c.grab_focus(); return
	Stil.ton("ui_fehler")
func _vorschau_zeigen() -> void:
	if raum == null or seite != "Umbauen" or not _offen or teil == "": return
	var k := teil if teil != _drin(slot) else ""; if k == _vorschau: return
	_vorschau = k; var c := _cfg_vor() if k == "" else _mit_teil(k); raum.moped(c.get("bike", moped), c)

# ------------------------------------------------------------------ Kaufen und einbauen
func _einbau(id: String, wer: String) -> void:
	if not _kann() or _sch: return
	var p := Game.part(id); var lohn := _lohn(id) if wer != "" else 0; var preis := 0 if _habe(id) else int(p.price)
	if not _fehlend(id).is_empty(): _melde(eco.pruefe(id, moped).grund, "ui_fehler"); return
	if _geld_da() < preis + lohn: _melde("Dir fehlen %s." % Stil.geld(preis + lohn - _geld_da()), "ui_fehler"); return
	if preis > 0:
		if not eco.kaufen(id, moped): _melde(eco.letzter_grund, "ui_fehler"); return
		Stil.ton("kasse")
	if lohn > 0: eco.bezahle(lohn, "Einbau: " + str(p.name), "werkstatt")
	_schrauben(p.name, wer, p.slot, _eingebaut.bind(id, wer), 2.6)
func _schrauben(name_: String, wer: String, s: String, danach: Callable, sek := 2.6) -> void:
	raum.blick(s); raum.eingabe(false); if wer != "": raum.arbeite(s, wer, sek)
	_sch = Schraube.new(name_, wer if wer != "" else "selbst", sek); add_child(_sch); _sch.schraube.connect(func(_n: int) -> void: raum.funken(s)); _sch.fertig.connect(func(g: float) -> void: _sch.queue_free(); _sch = null; raum.eingabe(true); danach.call(g))
func _eingebaut(g: float, id: String, wer: String) -> void:
	var p := Game.part(id); if not eco.einbauen(id, moped): _melde(eco.letzter_grund, "ui_fehler"); _seite(seite, "t:" + id); return
	_gut_eingestellt(g, wer); _stats.clear(); _raum_neu(); raum.einflug(p.slot); teil = ""; var w := Dyno.wheelie_art(_cfg()); _melde("%s sitzt. %s" % [p.name, "Sauber angezogen, das bringt 45 km lang Bestform." if wer == "" and g >= .6 else ("%s hat gleich alles eingestellt." % WER_NAME[wer] if wer != "" else "") if g > 0.0 else w + "."]); _seite("Umbauen", "t:" + id)
func _gut_eingestellt(g: float, wer: String) -> void:
	var c: Dictionary = Game.state.bikes[moped]; if not c.get("pannen") is Dictionary: return
	var km := 90.0 if wer != "" else SELBST_KM if g >= .6 else 0.0; c.pannen.gut = maxf(float(c.pannen.get("gut", 0.0)), km); Game.save()

# ------------------------------------------------------------------ EINSTELLEN
func _einstellen() -> void:
	_titel_links("Einstellen", "Kostet nichts. Links und rechts verstellen, die Wirkung siehst du sofort."); var c := _cfg(); var s: Dictionary = c.get("setup", {}) if c.get("setup") is Dictionary else {}; var gr := ""
	for t: Dictionary in Game.catalog.tuning:
		if t.group != gr: gr = t.group; _ll.add_child(Stil.label(gr.to_upper(), "klein", Stil.AKZENT))
		var st := 1 if float(t.step) < 1.0 else 0; var z := B.regler(t.name, "", float(s.get(t.id, t.default)), t.min, t.max, t.step, _tuning.bind(t), func(x: float) -> String: return (Stil.komma(x, st) if st > 0 else ("+%d" % roundi(x) if x > 0 else str(roundi(x)))) + (" bar" if t.unit == "bar" else "")); z.custom_minimum_size = Vector2(300, 62); _ll.add_child(z); z.focus_entered.connect(_tuning_info.bind(t))
	_knopf(_lu, "Alles auf Standard", "normal", func() -> void: if _kann(): _cfg().erase("setup"); _tuning_fertig(); _seite(seite), "zustand"); _tuning_info(Game.catalog.tuning[0]); raum.blick("motor")
func _tuning(x: float, t: Dictionary) -> void:
	if frei: _kann(); return
	var c := _cfg(); if not c.get("setup") is Dictionary: c.setup = {}
	c.setup[t.id] = x; _tuning_fertig(); _tuning_info(t)
func _tuning_fertig() -> void: _stats.clear(); _kopfzeile(); _geaendert()
## Spielstand sichern und das gefahrene Moped umbauen
func _geaendert() -> void: Game.save(); if moped == str(Game.state.current) and kunde == "": Events.bike_config_changed.emit()
func _tuning_info(t: Dictionary) -> void:
	_rechts_leer(); raum.blick({"Motor": "motor", "Reifen": "vorderrad" if t.id == "druck_v" else "hinterrad", "Federung": "vorderrad" if t.id == "feder_v" else "daempfer"}.get(t.group, "ganz")); _rv.add_child(Stil.label(t.name, "titel2")); _rv.add_child(Stil.label(t.desc, "text", Stil.TEXT2, true)); _rv.add_child(T2.zeile("Links", t.links)); _rv.add_child(T2.zeile("Rechts", t.rechts)); _rv.add_child(B.trenner())
	var c := _cfg(); var o := c.duplicate(true); o.erase("setup"); var a := _stat(o); var n := _stat(c); _werte_zeilen(a, n, {"Motor": ["ps", "nm", "vmax", "hitze", "t50"], "Reifen": ["grip", "grip_off", "grip_nass", "vmax", "wendig"], "Federung": ["wheelie", "komfort", "wendig", "bremsweg50"]}.get(t.group, ["ps"]), true)
	if t.risiko: _rv.add_child(T2.punkt("warnung", "Vorsicht: Zu weit gedreht kann der Motor ausgehen.", Stil.WARNUNG, "leise"))
	for h: Dictionary in Dyno.hinweise(c).slice(0, 2): _rv.add_child(_hinweis(h))

# ------------------------------------------------------------------ LACK
func _farbwert(b: String) -> String: var c: Dictionary = _cfg_vor().colors; return str(c.get(b, {rahmen = "#141414", motor = "#a7a9ab", feder = "#c9cbcd"}.get(b, "#888888")))
func _lack() -> void:
	_titel_links("Lack", "Erst ausprobieren, dann bezahlen. Vorher kostet es nichts.")
	for b: Array in BEREICHE:
		var p := _posten("", b[1], _farbname(_farbwert(b[0])), "", 58); p.farbe = Color(_farbwert(b[0])); p.schluessel = "b:" + b[0]; p.an = (_vor.get("colors", {}) as Dictionary).has(b[0]); p.focus_entered.connect(_bereich_an.bind(b[0])); p.pressed.connect(_nach_rechts)
	var fi := B.auswahl("Lackart", "", str(_cfg_vor().colors.get("finish", "uni")), FINISH, func(w: String) -> void: _probier("colors", "finish", w); _lack_kasse()); fi.custom_minimum_size = Vector2(300, 62); _ll.add_child(fi); _knopf(_lu, "Zufalls-Look", "normal", _zufall, "wuerfel"); _bereich_an(bereich)
static func _farbname(h: String) -> String:
	for f: Array in FARBEN: if Color(f[0]).is_equal_approx(Color(h)): return f[1]
	return "Eigene Farbe"
func _bereich_an(b: String) -> void:
	bereich = b; _rechts_leer(); var d: Array = BEREICHE.filter(func(q: Array) -> bool: return q[0] == b)[0]; raum.blick(d[3]); _rv.add_child(Stil.label(d[1], "titel2")); _rv.add_child(Stil.label(d[4], "hinweis")); _palette(_farbwert(b), func(f: String) -> void: _probier("colors", b, f); _lack_kasse()); _lack_kasse()
func _palette(jetzt: String, tu: Callable) -> void:
	var g := GridContainer.new(); g.columns = 6; g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); _rv.add_child(g); var n := Stil.label(_farbname(jetzt), "kopf2"); var regler: Array = []; var setze := func(h: String, von_regler: bool) -> void:
		n.text = _farbname(h); for c: T2.Farbfeld in g.get_children(): c.an = c.farbe.is_equal_approx(Color(h)); c.queue_redraw()
		if not von_regler: var q := Color(h); regler[0].wert = snappedf(q.h, .01); regler[1].wert = snappedf(q.s, .01); regler[2].wert = snappedf(q.v, .01)
		tu.call(h)
	for f: Array in FARBEN: var k := T2.Farbfeld.new(Color(f[0]), f[1], 66); k.an = Color(f[0]).is_equal_approx(Color(jetzt)); k.pressed.connect(func() -> void: setze.call(f[0], false); Stil.ton("spraydose")); k.focus_entered.connect(func() -> void: n.text = f[1]); g.add_child(k)
	_rv.add_child(n); var j := Color(jetzt); var i := 0
	for q: Array in [["Farbton", j.h], ["Sättigung", j.s], ["Helligkeit", j.v]]:
		var z := B.regler(q[0], "", snappedf(q[1], .01), 0.0, 1.0, .02, func(_x: float) -> void: setze.call("#" + Color.from_hsv(regler[0].wert, regler[1].wert, regler[2].wert).to_html(false), true), func(x: float) -> String: return "%d°" % roundi(x * 360) if q[0] == "Farbton" else "%d %%" % roundi(x * 100)); z.custom_minimum_size = Vector2(300, 50); _rv.add_child(z); regler.append(z); i += 1
func _probier(fach: String, k: String, w: String) -> void:
	if not _vor.has(fach): _vor[fach] = {}
	var ist: Dictionary = _cfg().get(fach, {}) if _cfg().get(fach) is Dictionary else {}; if str(ist.get(k, "uni" if k == "finish" else "")) == w: _vor[fach].erase(k)
	else: _vor[fach][k] = w
	if (_vor[fach] as Dictionary).is_empty(): _vor.erase(fach)
	if fach == "colors": raum.farben(_cfg_vor().colors)
	else: _raum_neu()
	for b: Array in BEREICHE: var p := _finde("b:" + b[0]) as T2.Posten; if p: p.farbe = Color(_farbwert(b[0])); p.unter = _farbname(_farbwert(b[0])); p.an = (_vor.get("colors", {}) as Dictionary).has(b[0]); p.queue_redraw()
	for q: String in ["farbe", "farbe2"]: var p := _finde("d:" + q) as T2.Posten; if p: p.farbe = Color(_designfarbe(q)); p.unter = _farbname(_designfarbe(q)); p.queue_redraw()
func _kosten_vor() -> int:
	var x := 0; for k: String in _vor.get("colors", {}): x += PREIS_FINISH if k == "finish" else int(BEREICHE.filter(func(q: Array) -> bool: return q[0] == k)[0][2])
	return x + (_vor.get("design", {}) as Dictionary).size() * PREIS_DESIGN + (PREIS_NUMMER if _vor.has("startnummer") else 0)
func _lack_kasse() -> void:
	var fo := get_viewport().gui_get_focus_owner(); if fo and _ru.is_ancestor_of(fo): return
	B.leeren(_ru); if _vor.is_empty(): _ru.add_child(Stil.label("Noch nichts geändert.", "hinweis")); return
	var k := _kosten_vor(); if kunde != "": k = 0; for q: String in _vor.get("colors", {}): if q != "finish" and not q in ["rahmen", "motor", "feder"]: k += 15
	var a := _knopf(_ru, "Lackieren", "haupt", _lackieren, "pinsel", Stil.geld(k)); a.disabled = kunde == "" and _geld_da() < k; _knopf(_ru, "Verwerfen", "leise", func() -> void: _vor.clear(); _raum_neu(); _seite(seite)); if a.disabled: _ru.add_child(Stil.label("Dir fehlen %s." % Stil.geld(k - _geld_da()), "hinweis", Stil.WARNUNG))
func _lackieren() -> void:
	if not _kann(): return
	if kunde != "":
		for q: String in _vor.get("colors", {}): jobs.kunden.lackieren(kunde, q, _vor.colors[q])
	else:
		var k := _kosten_vor(); if _geld_da() < k: _melde("Dir fehlen %s." % Stil.geld(k - _geld_da()), "ui_fehler"); return
		if k > 0: eco.bezahle(k, "Lackierung", "lack")
		var c: Dictionary = Game.state.bikes[moped]; var n := _cfg_vor(); for f: String in ["colors", "design", "startnummer"]: if n.has(f): c[f] = n[f]
		_geaendert()
	_vor.clear(); _raum_neu(); raum.blick("ganz"); _melde("Frisch lackiert. Nicht anfassen, noch nass.", "spraydose"); _seite(seite)
func _zufall() -> void:
	var h := randf(); var art := randi() % 4; var hell := randf() < .5; var haupt := Color.from_hsv(h, randf_range(.45, .9), randf_range(.28, .85)); if art == 3: haupt = Color(FARBEN.pick_random()[0])
	var zweit := [Color("#efe9da"), Color("#1a1a1a"), Color.from_hsv(fposmod(h + .5, 1.0), .55, .5), Color("#b9bcc0")][randi() % 4] as Color; var c := {lack = haupt, lack2 = zweit, felge = Color("#d0d0d0") if hell else Color("#1c1d20"), sitz = [Color("#151515"), Color("#4c3426"), Color("#efe9da")][randi() % 3], rahmen = Color("#151515") if randf() < .75 else zweit}
	for k: String in c: _probier("colors", k, "#" + (c[k] as Color).to_html(false))
	_probier("colors", "finish", ["uni", "uni", "metallic", "perl", "matt"].pick_random()); if _cfg().parts.get("design", "") != _serienteil("design"): _probier("design", "farbe", "#" + zweit.to_html(false)); _probier("design", "farbe2", "#" + haupt.darkened(.5).to_html(false))
	raum.blick("ganz"); Stil.ton("spraydose"); B.leeren(_ru); _lack_kasse(); if seite == "Lack": _bereich_ruhig()
func _bereich_ruhig() -> void: var b := bereich; _bereich_an(b); raum.blick("ganz")

# ------------------------------------------------------------------ LOOK: Design, Kennzeichen, Startnummer, gespeicherte Looks
func _designfarbe(k: String) -> String: var d: Variant = _cfg_vor().get("design"); return str(d.get(k, "") if d is Dictionary and str(d.get(k, "")) != "" else {farbe = "#f0f0ec", farbe2 = "#141414"}[k])
func _look() -> void:
	_titel_links("Look", "Design, Nummer und Kennzeichen. Bis zu %d Looks kannst du dir merken." % LOOKS); var c := _cfg_vor(); var kz: Dictionary = c.kennzeichen if c.get("kennzeichen") is Dictionary else {}
	var d := _posten("design", "Design", Game.part(_drin("design")).get("name", "Ohne Design"), "", 58); d.pfeil = true; d.schluessel = "design"; d.focus_entered.connect(_look_design); d.pressed.connect(_zum_slot.bind("design"))
	for q: Array in [["farbe", "Designfarbe 1"], ["farbe2", "Designfarbe 2"]]: var p := _posten("", q[1], _farbname(_designfarbe(q[0])), "", 58); p.farbe = Color(_designfarbe(q[0])); p.schluessel = "d:" + q[0]; p.focus_entered.connect(_look_farbe.bind(q[0], q[1])); p.pressed.connect(_nach_rechts)
	var k := _posten("kennzeichen", "Kennzeichen", str(kz.get("text", "")) if str(kz.get("text", "")) != "" else "Keins montiert", "", 58); k.schluessel = "kz"; k.focus_entered.connect(_look_schild); k.pressed.connect(_nach_rechts)
	var n := _posten("flagge", "Startnummer", str(c.get("startnummer", "")) if str(c.get("startnummer", "")) != "" else "Keine", "", 58); n.schluessel = "nr"; n.focus_entered.connect(_look_nummer); n.pressed.connect(_nach_rechts)
	_ll.add_child(Stil.label("GEMERKTE LOOKS", "klein", Stil.AKZENT)); var l := _looks()
	for i in LOOKS: var da: Dictionary = l[i] if i < l.size() and l[i] is Dictionary else {}; var p := _posten("" if not da.is_empty() else "plus", "Look %d" % (i + 1), da.get("name", "Leer") if not da.is_empty() else "Hier kannst du deinen Look merken", "", 58); p.schluessel = "l:%d" % i; p.focus_entered.connect(_look_fach.bind(i)); p.pressed.connect(_nach_rechts); if not da.is_empty(): p.farbe = Color(str(da.get("colors", {}).get("lack", "#888888")))
	_knopf(_lu, "Zufalls-Look", "normal", _zufall, "wuerfel"); _look_design()
func _zum_slot(s: String) -> void: slot = s; _gruppe = _gruppe_von(s); _reiter.setze(_seiten.find("Umbauen"), false); _slot_auf(s)
func _look_design() -> void: _rechts_leer(); raum.blick("tank"); _rv.add_child(Stil.label(Game.part(_drin("design")).get("name", "Ohne Design"), "titel2")); _rv.add_child(Stil.label("Streifen, Flammen oder Tarnmuster: Designs kaufst du einmal und änderst die Farben, so oft du willst.", "text", Stil.TEXT2, true)); _knopf(_ru, "%d Designs ansehen" % _passende("design").size(), "haupt", _zum_slot.bind("design"), "pfeil_r"); if not _vor.is_empty(): _lack_kasse()
func _look_farbe(k: String, t: String) -> void:
	_rechts_leer(); raum.blick("tank"); _rv.add_child(Stil.label(t, "titel2")); _rv.add_child(Stil.label("Wirkt nur, wenn ein Design drauf ist." if _drin("design") == _serienteil("design") else "Farbe des Musters", "hinweis")); _palette(_designfarbe(k), func(f: String) -> void: _probier("design", k, f); _lack_kasse()); _lack_kasse()
func _look_nummer() -> void:
	_rechts_leer(); raum.blick("ganz"); _rv.add_child(Stil.label("Startnummer", "titel2")); _rv.add_child(Stil.label("Klebt vorn und an den Seiten. Null heißt: keine Nummer. Kostet %s." % Stil.geld(PREIS_NUMMER), "text", Stil.TEXT2, true)); var z := B.regler("Nummer", "", float(str(_cfg_vor().get("startnummer", "0")).to_int()), 0, 99, 1, func(x: float) -> void: _nummer(roundi(x)), func(x: float) -> String: return "keine" if x < .5 else str(roundi(x))); z.custom_minimum_size = Vector2(300, 66); _rv.add_child(z); _knopf(_rv, "Würfeln", "normal", func() -> void: z.wert = float(randi_range(1, 99)); _nummer(int(z.wert)), "wuerfel"); _lack_kasse()
func _nummer(n: int) -> void:
	var t := "" if n <= 0 else str(n)
	if str(_cfg().get("startnummer", "")) == t: _vor.erase("startnummer")
	else: _vor.startnummer = t
	_raum_neu(); _lack_kasse(); var p := _finde("nr") as T2.Posten; if p: p.unter = t if t != "" else "Keine"; p.queue_redraw()
func _look_schild() -> void:
	_rechts_leer(); raum.blick("heck"); var s := Zul.status(moped); var c := _cfg(); var kz: Dictionary = c.kennzeichen if c.get("kennzeichen") is Dictionary else {}; var gross: bool = s.art == "gross" or s.art == "keine" and Kz.art_von(str(kz.get("text", ""))) == "gross"; var art := "gross" if gross else "versicherung"; var bild := T2.Schild.new(str(kz.get("text", "")), str(kz.get("farbe", "blau")), gross, 150)
	_rv.add_child(Stil.label("Kennzeichen", "titel2")); _rv.add_child(Stil.label("Dein Wunsch-Text kostet %s. Angemeldet wird im Rathaus." % Stil.geld(PREIS_SCHILD) if s.art != "keine" else "Dein Moped ist nicht angemeldet. Ein Schild allein macht es nicht legal.", "text", Stil.TEXT2 if s.art != "keine" else Stil.WARNUNG, true)); bild.size_flags_horizontal = SIZE_SHRINK_CENTER; _rv.add_child(bild)
	var f := T2.feld("Text", str(kz.get("text", "")), "PF ZT 71" if gross else "071 ZWT", 10); _rv.add_child(f[0]); var e: LineEdit = f[1]; var grund := Stil.label("", "hinweis", Stil.WARNUNG, true); _rv.add_child(grund)
	var los := B.Knopf.new("Schild anbringen", "haupt", "kennzeichen"); los.preis = Stil.geld(PREIS_SCHILD); los.messen(); var farbe := [str(kz.get("farbe", "blau"))]
	var pruef := func(t: String) -> void: var q := Kz.pruefen(t, art); var neu: bool = q.ok and (q.text != str(kz.get("text", "")) or farbe[0] != str(kz.get("farbe", "blau"))); grund.text = "" if q.ok or t.strip_edges() == "" else str(q.grund); bild.setze(q.text if q.ok else t.to_upper().left(10), farbe[0], gross); los.disabled = not neu or _geld_da() < PREIS_SCHILD
	e.text_changed.connect(pruef); e.text_submitted.connect(func(_t: String) -> void: if not los.disabled: los.grab_focus()); _knopf(_rv, "Würfeln", "normal", func() -> void: e.text = Kz.neu(art); pruef.call(e.text), "wuerfel")
	if s.art == "keine" and not gross: var fa := B.auswahl("Farbe", "", farbe[0], Kz.FARBEN.map(func(x: String) -> Array: return [x, Kz.FARBNAME[x]]), func(w: String) -> void: farbe[0] = w; pruef.call(e.text)); fa.custom_minimum_size = Vector2(300, 62); _rv.add_child(fa)
	los.pressed.connect(func() -> void: _schild_an(e.text, art, farbe[0])); los.size_flags_horizontal = SIZE_EXPAND_FILL; _ru.add_child(los); pruef.call(e.text)
func _schild_an(t: String, art: String, farbe: String) -> void:
	if not _kann(): return
	var q := Kz.pruefen(t, art); if not q.ok: _melde(q.grund, "ui_fehler"); return
	for b: String in Game.state.bikes: if b != moped and Game.state.bikes[b].get("kennzeichen") is Dictionary and str(Game.state.bikes[b].kennzeichen.get("text", "")) == q.text: _melde("Das hängt schon an einem anderen Moped von dir.", "ui_fehler"); return
	if not eco.bezahle(PREIS_SCHILD, "Neues Kennzeichen", "amt"): _melde("Dir fehlt Geld.", "ui_fehler"); return
	var c: Dictionary = Game.state.bikes[moped]; c.kennzeichen = {text = q.text, farbe = farbe}; if c.get("zulassung") is Dictionary and str(c.zulassung.get("art", "keine")) != "keine": c.zulassung.letztes = q.text
	_geaendert()
	_raum_neu(); raum.einflug("kennzeichen"); _melde("Neues Schild: " + str(q.text)); _seite("Look", "kz")
func _looks() -> Array:
	if not Game.state.get("looks") is Dictionary: Game.state.looks = {}
	if not Game.state.looks.get(moped) is Array: Game.state.looks[moped] = []
	return Game.state.looks[moped]
func _look_fach(i: int) -> void:
	_rechts_leer(); raum.blick("ganz"); var l := _looks(); var da: Dictionary = l[i] if i < l.size() and l[i] is Dictionary else {}; _rv.add_child(Stil.label("Look %d" % (i + 1), "titel2"))
	if da.is_empty(): _rv.add_child(Stil.label("Noch leer. Merke dir hier Lack, Design und Startnummer, so wie das Moped gerade aussieht.", "text", Stil.TEXT2, true)); _knopf(_ru, "Hier merken", "haupt", _look_merken.bind(i), "speichern"); return
	_rv.add_child(Stil.label(str(da.get("name", "")), "text", Stil.TEXT2, true)); var g := B.reihe(8); _rv.add_child(g); for b: Array in BEREICHE: if (da.get("colors", {}) as Dictionary).has(b[0]): var q := ColorRect.new(); q.color = Color(str(da.colors[b[0]])); q.custom_minimum_size = Vector2(46, 46); q.tooltip_text = b[1]; g.add_child(q)
	_rv.add_child(T2.zeile("Startnummer", str(da.get("startnummer", "")) if str(da.get("startnummer", "")) != "" else "keine")); var k := _look_preis(da); _knopf(_ru, "Anziehen", "haupt", _look_an.bind(i), "pinsel", Stil.geld(k) if k > 0 else "").disabled = _geld_da() < k; _knopf(_ru, "Überschreiben", "normal", _look_merken.bind(i), "speichern"); _knopf(_ru, "Löschen", "gefahr", func() -> void: _looks()[i] = null; Game.save(); _seite(seite, "l:%d" % i), "zu")
	_rv.add_child(Stil.label("Umlackieren kostet pauschal %s." % Stil.geld(k) if k > 0 else "Den Look trägst du gerade.", "hinweis"))
func _look_preis(da: Dictionary) -> int: var c := _cfg(); return 0 if hash(da.get("colors", {})) == hash(c.colors) and hash(da.get("design", {})) == hash(c.get("design", {})) and str(da.get("startnummer", "")) == str(c.get("startnummer", "")) else 35
func _look_merken(i: int) -> void:
	if not _kann(): return
	var l := _looks(); while l.size() <= i: l.append(null)
	var c := _cfg(); l[i] = {name = "%s, %s" % [_farbname(str(c.colors.get("lack", ""))), Game.part(_drin("design")).get("name", "ohne Design")], colors = c.colors.duplicate(true), design = c.get("design", {}).duplicate(true) if c.get("design") is Dictionary else {}, startnummer = str(c.get("startnummer", "")), teil = _drin("design")}; Game.save(); _melde("Look gemerkt.", "ui_erfolg"); _seite(seite, "l:%d" % i)
func _look_an(i: int) -> void:
	if not _kann(): return
	var da: Dictionary = _looks()[i]; var k := _look_preis(da); if k > 0 and not eco.bezahle(k, "Look umlackiert", "lack"): _melde("Dir fehlt Geld.", "ui_fehler"); return
	var c: Dictionary = Game.state.bikes[moped]; c.colors = da.colors.duplicate(true); c.design = da.get("design", {}).duplicate(true); c.startnummer = da.get("startnummer", ""); if str(da.get("teil", "")) != "" and eco.besitzt(da.teil, moped): c.parts.design = da.teil
	_geaendert()
	_vor.clear(); _raum_neu(); raum.funken("design"); _melde("Neuer Look, gleiches Moped.", "spraydose"); _seite(seite, "l:%d" % i)

# ------------------------------------------------------------------ ZUSTAND
func _zustandsliste() -> void:
	_titel_links("Zustand", "Je schlechter ein Teil, desto eher geht es unterwegs kaputt."); raum.blick("ganz"); var l: Array = _pan().teile(moped) if not str(_pan().modus()) == "aus" else []; var da := {}
	if l.is_empty(): _ll.add_child(Stil.label("Der Verschleiß ist ausgeschaltet. Dein Moped geht nicht kaputt. Ändern kannst du das unter Einstellungen, Spiel.", "text", Stil.TEXT2, true)); _ueberblick(); return
	for t: Dictionary in l:
		if Game.part(_drin(t.slot)).is_empty() and t.defekt.is_empty(): continue
		var p := _posten(t.slot, t.name, "", "%d %%" % roundi(float(t.zustand) * 100), 56); p.balken = float(t.zustand); p.rechts_farbe = Stil.status(t.zustand); p.schluessel = "z:" + t.slot; if not t.defekt.is_empty(): p.marke = "Defekt"; p.marke_farbe = Stil.schlecht()
		p.focus_entered.connect(_zustand_info.bind(t)); p.pressed.connect(_nach_rechts); if da.is_empty(): da = t
	for a: Array in [["Alle Defekte beheben", true, "haupt"], ["Alles auf neu", false, "normal"]]:
		var k: int = _pan().kosten_alles("werkstatt", a[1], moped); var b := _knopf(_lu, a[0], a[2] if k > 0 else "normal", _alles_reparieren.bind(a[1]), "werkzeug", Stil.geld(k) if k > 0 else ""); b.disabled = k <= 0 or _geld_da() < k
	_zustand_info(da)
func _zustand_info(t: Dictionary) -> void:
	if t.is_empty(): return
	_rechts_leer(); raum.blick(t.slot); var z := float(t.zustand); _rv.add_child(Stil.label(t.name, "titel2")); _rv.add_child(Stil.label(Game.part(_drin(t.slot)).get("name", "Serienteil"), "hinweis")); _zustand_balken(t.slot)
	if not t.defekt.is_empty():
		_rv.add_child(T2.punkt("warnung", str(t.defekt.get("name", "Defekt")), Stil.schlecht(), "kopf2")); if str(t.defekt.get("text", "")) != "": _rv.add_child(Stil.label(str(t.defekt.text), "text", Stil.TEXT2, true))
	else: _rv.add_child(Stil.label("Fast wie neu. Hier musst du nichts machen." if z > .9 else "Läuft noch gut. Behalte es im Auge." if z > .6 else "Müde. Das hält nicht mehr lange." if z > .3 else "Kurz vor kaputt. Lieber jetzt als im Feld.", "text", Stil.TEXT2, true))
	if int(t.werkstatt) <= 0: return
	if int(t.ersatzteile) > 0: _rv.add_child(T2.punkt("paket", "Ersatzteil liegt im Regal. Du zahlst nur die Arbeit.", Stil.gut(), "leise"))
	var g := _geld_da(); var a := _knopf(_ru, "Selbst reparieren", "haupt", _reparieren.bind(t.slot, "selbst", ""), "werkzeug", Stil.geld(int(t.selbst)) if int(t.selbst) > 0 else "gratis"); a.disabled = not t.geht_selbst or g < int(t.selbst); var b := _knopf(_ru, "%s machen lassen" % WER_NAME.get(t.wer, "Toni"), "normal", _reparieren.bind(t.slot, "werkstatt", t.wer), "person", Stil.geld(int(t.werkstatt))); b.disabled = g < int(t.werkstatt)
	_ru.add_child(Stil.label("Dafür muss der Motor auseinander. Das geht nur mit Hilfe." if not t.geht_selbst else "Mit Hilfe wird es genau eingestellt und hält länger.", "hinweis", null, true))
func _reparieren(s: String, art: String, wer: String) -> void:
	if not _kann() or _sch: return
	_schrauben(str(_slot_daten(s).name), wer, s, func(g: float) -> void:
		if _pan().reparieren(s, art, moped): _gut_eingestellt(g, wer); raum.funken(s); _melde("%s ist wieder in Ordnung." % _slot_daten(s).name, "teil_einbau"); _raum_neu()
		else: _melde("Das hat nicht geklappt. Reicht dein Geld?", "ui_fehler")
		_seite("Zustand", "z:" + s), clampf(_pan().dauer(s, art, moped), 2.0, 5.0))
func _alles_reparieren(nur_defekt: bool) -> void:
	if not _kann() or _sch: return
	_schrauben("Alles auf Vordermann", "toni", "motor", func(_g: float) -> void: _melde("Alles wieder in Ordnung." if _pan().reparieren_alles("werkstatt", nur_defekt, moped) else "Nicht alles ging. Reicht dein Geld?", "teil_einbau"); raum.funken("motor"); _seite("Zustand"), 4.0)

# ------------------------------------------------------------------ PRUEFSTAND
func _pruefstand() -> void:
	_titel_links("Prüfstand", "Rolle dreht, Zeiger steigt: So viel kommt hinten an."); _r.custom_minimum_size.x = 780.0 if size.x > 1500 else 660.0; var c := _cfg(); var st := _stat(c); var alt := _gegen_cfg(); var se := _stat(alt)
	for k: Array in WERTE:
		if not k[0] in ["ps", "nm", "vmax", "t50", "gewicht", "bremsweg50"]: continue
		var w := T2.Wert.new(k[1]); _ll.add_child(w); var u := float(st[k[0]]) - float(se[k[0]]); w.setze(se[k[0]] / k[5], st[k[0]] / k[5], _wt(k, se[k[0]]), _wt(k, st[k[0]]), 0 if absf(u) < k[6] else int(signf(u)) * k[4], true)
	_ll.add_child(B.trenner()); _ll.add_child(T2.punkt("moped", Dyno.wheelie_art(c) + ".", [Stil.TEXT3, Stil.WARNUNG, Stil.gut()][Dyno.wheelie_stufe(c)])); for h: Dictionary in Dyno.hinweise(c).slice(0, 4): _ll.add_child(_hinweis(h))
	var v := B.auswahl("Vergleich", "", _gegen, [["serie", "Serie"], ["letzter", "Letzter Lauf"]], func(w: String) -> void: _gegen = w; _seite("Prüfstand", "v")); v.custom_minimum_size = Vector2(300, 62); v.set_meta("v", 1); _lu.add_child(v); _knopf(_lu, "Prüflauf starten", "haupt", _lauf_an, "kurve")
	_rr.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; (_rr.get_child(0) as Control).size_flags_vertical = SIZE_EXPAND_FILL; _rv.size_flags_vertical = SIZE_EXPAND_FILL; _kurve = T2.Kurve.new(); _rv.add_child(_kurve); _kurve.setze(Dyno.curve(c), Dyno.curve(alt), "Jetzt", "Serie" if _gegen == "serie" else "Letzter Lauf"); raum.blick("auspuff")
func _gegen_cfg() -> Dictionary:
	var c := _cfg(); var p: Variant = c.get("pruefung"); if _gegen == "letzter" and p is Dictionary and p.has("parts"): return {bike = c.bike, parts = p.parts, setup = p.get("setup", {})}
	return {bike = c.bike, parts = Game.catalog.bikes[c.bike].stock}
class Rolle extends Node3D:                       ## engine_audio.gd fragt sein Elternteil, ob es ein fremdes Moped ist
	var remote := false
	var motor: Node3D
func _lauf_an() -> void:
	if _kurve == null or _lauf >= 0.0: return
	_lauf = 0.0; _kurve.lauf = 0.0; raum.blick("auspuff"); var kl := _cfg(); _st = load("res://scripts/bike/bike_state.gd").new(); _st.engine_on = true; _st.rpm = 1300.0; _st.rpm_max = float(_stat(kl).n_max); _st.gear = 2; _ton = Rolle.new(); raum.visual.add_child(_ton); _ton.motor = load("res://scripts/audio/engine_audio.gd").new(); _ton.add_child(_ton.motor); _ton.motor.setup(kl.bike, kl); Stil.ton("kick"); raum.visual.kick()
func _lauf_schritt(dt: float) -> void:
	_lauf += dt; var d := 5.2; var x := clampf((_lauf - .6) / d, 0.0, 1.0); if _kurve: _kurve.lauf = x
	if _st and is_instance_valid(_ton): _st.throttle = 1.0 if x > 0.0 and x < 1.0 else 0.0; _st.load = _st.throttle; _st.rpm = lerpf(1300.0, _st.rpm_max, x) if _lauf < d + .7 else lerpf(_st.rpm_max, 1300.0, clampf(_lauf - d - .7, 0, 1)); _ton.motor.update_state(_st, dt)
	if _lauf > d + 1.7: _lauf_ende(true)
func _lauf_ende(ganz := false) -> void:
	if _lauf < 0.0: return
	_lauf = -1.0; if _kurve and is_instance_valid(_kurve): _kurve.lauf = 1.0
	_ton_weg(); if not ganz: return
	var c := _cfg(); var s := _stat(c); _melde("%s PS bei %s Umdrehungen. %s." % [Stil.komma(s.ps), Stil.tausender(int(s.n_ps)), Dyno.wheelie_art(c)]); if not frei and kunde == "": c.pruefung = {parts = c.parts.duplicate(), setup = c.get("setup", {}).duplicate() if c.get("setup") is Dictionary else {}}; Game.save()
func _ton_weg() -> void:
	if is_instance_valid(_ton): _ton.queue_free()
	_ton = null; _st = null

# ------------------------------------------------------------------ SERIE
func _serie() -> void:
	_titel_links("Serienzustand", "Alles, was nicht mehr original ist. Ausgebaute Teile bleiben in deinem Regal."); raum.blick("ganz"); var st: Dictionary = Game.catalog.bikes[_cfg().bike].stock; var n := 0
	for s: String in st:
		if _drin(s) == str(st[s]): continue
		n += 1; var p := _posten(s, _slot_daten(s).name, Game.part(_drin(s)).get("name", "?"), "", 58); p.schluessel = "r:" + s; p.focus_entered.connect(func() -> void: raum.blick(s)); p.pressed.connect(_auf_serie.bind([s])); p.marke = "zurück auf Serie"
	if n == 0: _ll.add_child(T2.punkt("haken", "Alle Teile sind original.", Stil.gut())); _knopf(_ll, "Teile ansehen", "normal", func() -> void: _reiter.setze(0), "pfeil_r")
	_rv.add_child(Stil.label("Zurück auf Anfang", "titel2")); _rv.add_child(Stil.label("Mit Serienteilen fährst du leise, sparsam und mit dem kleinen Kennzeichen legal. Der Umbau ist kostenlos, weil du die Serienteile noch hast.", "text", Stil.TEXT2, true)); _rv.add_child(B.trenner()); _werte_zeilen(_stat(_cfg()), _stat({bike = _cfg().bike, parts = st}), ["ps", "nm", "vmax", "t50"]); _papier_zeile()
	var a := _knopf(_ru, "Alle Teile auf Serie", "haupt", _auf_serie.bind(st.keys()), "zustand"); a.disabled = n == 0; var original: bool = _cfg().colors.get("lack", "") == Game.catalog.bikes[_cfg().bike].colors.get("lack", "") and str(_cfg().colors.get("finish", "uni")) == "uni"
	_knopf(_ru, "Serienlack", "normal", _serienlack, "pinsel", Stil.geld(60)).disabled = original or _geld_da() < 60
func _auf_serie(l: Array) -> void:
	if not _kann(): return
	for s: String in l: eco.serie(s, moped)
	_stats.clear(); _raum_neu(); raum.funken(l[0] if l.size() == 1 else "motor"); _melde("Wieder original." if l.size() > 1 else "%s ist wieder original." % _slot_daten(l[0]).name, "teil_einbau"); _seite("Serie")
func _serienlack() -> void:
	if not _kann() or not eco.bezahle(60, "Serienlack", "lack"): return
	var c: Dictionary = Game.state.bikes[moped]; c.colors = Game.catalog.bikes[moped].colors.duplicate(true); _geaendert()
	_raum_neu(); _melde("Lack wie ab Werk.", "spraydose"); _seite("Serie")

# ------------------------------------------------------------------ KUNDEN: fremde Mopeds nach Wunsch umbauen
func _kunden() -> void:
	_titel_links("Kunden", "Leute bringen dir ihr Moped. Du baust um, sie zahlen."); raum.blick("ganz"); var l: Array = jobs.kunden.orders() if jobs and jobs.get("kunden") else []
	if l.is_empty(): _ll.add_child(Stil.label("Gerade steht niemand vor der Tür. Schau später noch mal rein.", "text", Stil.TEXT2, true)); _ueberblick(); return
	for o: Dictionary in l: var p := _posten({leistung = "blitz", look = "pinsel", reparatur = "werkzeug"}.get(o.typ, "person"), o.titel, "%s · %s" % [o.name, o.moped_name], Stil.geld(o.lohn), 66); p.schluessel = "k:" + o.id; p.an = o.status == "an"; p.focus_entered.connect(_kunde_info.bind(o)); p.pressed.connect(_nach_rechts)
	_kunde_info(l[0])
func _ziele(o: Dictionary) -> void: for z: Dictionary in o.ziele: _rv.add_child(T2.punkt("haken" if z.ok else "los", "%s (%s)" % [z.text, z.ist], Stil.gut() if z.ok else Stil.TEXT3))
func _kunde_info(o: Dictionary) -> void:
	_rechts_leer(); _rv.add_child(Stil.label(o.titel, "titel2", null, true)); _rv.add_child(Stil.label("%s, %s" % [o.name, o.info], "hinweis", null, true)); _rv.add_child(Stil.label("„%s“" % o.text, "text", Stil.TEXT, true)); _rv.add_child(B.trenner()); _ziele(o); _rv.add_child(B.trenner()); _rv.add_child(T2.zeile("Dein Lohn", Stil.geld(o.lohn), Stil.AKZENT)); _rv.add_child(T2.zeile("Geld für Teile", Stil.geld(o.rest))); _rv.add_child(T2.zeile("Zeit", "noch %d Tage" % o.frist if o.frist != 1 else "noch 1 Tag"))
	_knopf(_ru, "Moped annehmen" if o.status != "an" else "Weiter schrauben", "haupt", _kunde_auf.bind(o.id), "werkzeug"); if o.status != "an": _knopf(_ru, "Ablehnen", "leise", func() -> void: jobs.kunden.ablehnen(o.id); _seite("Kunden"))
func _order() -> Dictionary:
	for o: Dictionary in jobs.kunden.orders(): if o.id == kunde: return o
	return {}
func _kunde_auf(id: String) -> void:
	if not _kann(): return
	for o: Dictionary in jobs.kunden.orders(): if o.id == id and o.status != "an" and not jobs.kunden.annehmen(id): _melde(str(jobs.kunden.get("meldung")), "ui_fehler"); return
	kunde = id; _seiten = ["Auftrag", "Umbauen", "Lack"]; _reiter.namen = _seiten; _reiter.i = 0; _reiter._b = 0.0; _reiter.neu(); _vor.clear(); _stats.clear(); _raum_neu(); raum.blick("ganz"); _seite("Auftrag")
func _kunde_zu() -> void: var id := kunde; kunde = ""; _seiten = SEITEN; _reiter.namen = _seiten; _reiter.i = SEITEN.find("Kunden"); _reiter._b = 0.0; _reiter.neu(); _vor.clear(); _offen = false; _raum_neu(); raum.blick("ganz"); _seite("Kunden", "k:" + id)
func _auftrag() -> void:
	var o := _order(); if o.is_empty(): _kunde_zu.call_deferred(); return
	_titel_links("Auftrag", o.name); raum.blick("ganz")
	if o.typ == "reparatur":
		for v: Dictionary in jobs.kunden.verdacht(kunde): var p := _posten(v.slot, v.name, "Schon geprüft" if v.geprueft else "Noch nicht geprüft", Stil.geld(v.preis), 62); p.schluessel = "v:" + v.slot; p.focus_entered.connect(_verdacht_info.bind(v, "")); p.pressed.connect(_nach_rechts)
	else:
		for z: Dictionary in o.ziele: _ll.add_child(T2.punkt("haken" if z.ok else "los", z.text, Stil.gut() if z.ok else Stil.TEXT3))
		_ll.add_child(Stil.label("Bau unter „Umbauen“ und „Lack“, bis alles einen Haken hat.", "hinweis", null, true))
	var fertig := _knopf(_lu, "Moped zurückgeben", "haupt", _abgeben, "geld", Stil.geld(o.lohn)); fertig.disabled = not o.ok; _knopf(_lu, "Später weitermachen", "leise", _kunde_zu); _rv.add_child(Stil.label(o.titel, "titel2", null, true)); _rv.add_child(Stil.label("„%s“" % o.text, "text", Stil.TEXT, true)); _rv.add_child(B.trenner()); _ziele(o); _rv.add_child(T2.zeile("Geld für Teile", Stil.geld(o.rest)))
func _verdacht_info(v: Dictionary, fund: String) -> void:
	_rechts_leer(); raum.blick(v.slot); var o := _order(); _rv.add_child(Stil.label(v.name, "titel2")); _rv.add_child(Stil.label("„%s“" % o.get("text", ""), "text", Stil.TEXT2, true)); if fund != "": _rv.add_child(T2.punkt("suche", fund, Stil.AKZENT))
	_knopf(_ru, "Prüfen", "haupt", func() -> void: Stil.ton("ratsche"); raum.funken(v.slot); _verdacht_info(v, jobs.kunden.pruefen(kunde, v.slot)); var f := erster(_ru); if f: f.grab_focus(), "suche"); _knopf(_ru, "Austauschen", "normal", _tauschen.bind(v), "werkzeug", Stil.geld(v.preis)); _ru.add_child(Stil.label("Prüfen kostet nichts. Wer gleich das richtige Teil tauscht, bekommt mehr Trinkgeld.", "hinweis", null, true))
func _tauschen(v: Dictionary) -> void: _schrauben(v.name, "", v.slot, func(_g: float) -> void: jobs.kunden.tauschen(kunde, v.slot); raum.einflug(v.slot); _seite("Auftrag", "v:" + v.slot))
func _kunde_einbau(id: String) -> void:
	var p := Game.part(id); var q := "lager" if _habe(id) and id != _serienteil(p.slot) else "neu"; _schrauben(p.name, "", p.slot, func(_g: float) -> void:
		var ok: bool = jobs.kunden.einbauen(kunde, id, q) if id != _serienteil(p.slot) else jobs.kunden.ausbauen(kunde, p.slot); _stats.clear(); _raum_neu(); if ok: raum.einflug(p.slot); _melde("Alles erfüllt. Gib das Moped zurück!" if jobs.kunden.check(kunde).ok else str(p.name) + " sitzt.")
		else: _melde(str(jobs.kunden.get("meldung")), "ui_fehler")
		teil = ""; _seite("Umbauen", "t:" + id))
func _abgeben() -> void: if jobs.kunden.deliver(kunde): Stil.ton("kasse"); _melde("Moped übergeben. Der Lohn ist auf deinem Konto."); _kunde_zu()
