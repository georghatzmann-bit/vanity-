extends "res://scripts/ui/schirm.gd"
## HANDY: links das Geraet mit Startseite und Apps, rechts die Einzelheiten zum gewaehlten Eintrag.
##   ui.open_phone(app)   app = "" | jobs | missionen | markt | teile | karte | nachrichten | konto | mopeds | crew   (auch "kunden", "sponsor" als Abkuerzung in die Jobs-App)
## Alle Zahlen und Knoepfe kommen aus jobs/handy_api.gd; hier steht nur Anzeige.
const T2 := preload("res://scripts/ui/teil2.gd")
const Api := preload("res://scripts/jobs/handy_api.gd")
const Arten := preload("res://scripts/jobs/arten.gd")
const Orte := preload("res://scripts/ui/orte.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Papiere := preload("res://scripts/ui/papiere.gd")
const Heim := preload("res://scripts/shop/heimreise.gd")
const Zuhause := preload("res://scripts/shop/zuhause.gd")
const Best := preload("res://scripts/career/bestellung.gd")
const APPS := [["jobs", "Jobs", "koffer", "#c9861f"], ["missionen", "Missionen", "stern", "#b5447a"], ["markt", "Markt", "einkauf", "#2f8f6b"], ["teile", "Teile", "kiste", "#94663a"], ["karte", "Karte", "karte", "#3a7fc4"], ["nachrichten", "Nachrichten", "nachricht", "#4aa04f"], ["konto", "Konto", "konto", "#6a5bc2"], ["mopeds", "Mopeds", "moped", "#b8453a"], ["crew", "Crew", "leute", "#7a828f"]]
const TABS := {jobs = ["Brett", "Kunden", "Wetten", "Sponsor", "Betrieb"], markt = ["Teile", "Mopeds", "Gesuche", "Verkaufen"]}
const KM_ART := {fahrt = "Fahrten", laden = "Einkäufe", markt = "Markt", trinkgeld = "Trinkgeld", sonstiges = "Sonstiges", kunden = "Kunden", sponsor = "Sponsor", wette = "Wetten", betrieb = "Betrieb", werkstatt = "Werkstatt", strafe = "Strafen", ziel = "Meilensteine"}
var app := ""; var _tab := {}; var _g: Geraet; var _kopf: HBoxContainer; var _reiterplatz: MarginContainer; var _reiter: B.Reiter; var _rolle: ScrollContainer; var _l: VBoxContainer; var _d: B.Glas; var _dr: ScrollContainer; var _dv: VBoxContainer; var _du: VBoxContainer; var _ziel: Control; var _text: Label; var _mt := 0.0; var _wahl := ""; var _z: Node; var _neu := false; var _gebot := 0; var _erst := true; var _fertig := ""

## Das Handy ist ein Gegenstand, darum hat es als einziges runde Ecken. Kasten mit Radius, einmal gebaut und gemerkt
static var _rk := {}
static func rund(f: Color, r: int) -> StyleBoxFlat:
	var k := "%s%d" % [f.to_html(), r]; if not _rk.has(k): var s := StyleBoxFlat.new(); s.bg_color = f; s.set_corner_radius_all(r); s.corner_detail = 12; _rk[k] = s
	return _rk[k]
## Gehaeuse: Metallrand, schwarzer Rahmen, Kamera, Statuszeile
class Geraet extends PanelContainer:
	var uhr := 0.0; var tag := 1
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE; var s := Stil.leer(28, 74, 28, 40); add_theme_stylebox_override("panel", s)
	func _draw() -> void:
		var H := (load("res://scripts/ui/handy.gd") as GDScript); var r := Rect2(Vector2.ZERO, size); draw_style_box(H.rund(Color("#6d695f"), 62), r.grow(4)); draw_style_box(H.rund(Color("#2b2924"), 60), r.grow(2.5)); draw_style_box(H.rund(Color("#050504"), 58), r); draw_style_box(H.rund(Color("#171612"), 46), r.grow(-12))
		draw_rect(Rect2(size.x + 3, 190, 4, 96), Color("#4b4840")); draw_rect(Rect2(-7, 170, 4, 54), Color("#4b4840")); draw_rect(Rect2(-7, 240, 4, 54), Color("#4b4840"))
		draw_style_box(H.rund(Color("#050504"), 17), Rect2(size.x * .5 - 62, 24, 124, 34)); draw_circle(Vector2(size.x * .5 + 42, 41), 6.0, Color("#16202b"), true, -1, true)
		Z.schreibe(self, Stil.uhr(uhr), Vector2(50, 50), Stil.satz(), 25, Stil.TEXT); var x := size.x - 52.0
		draw_style_box(H.rund(Color(Stil.TEXT, .5), 6), Rect2(x - 34, 33, 34, 17)); draw_style_box(H.rund(Color("#171612"), 5), Rect2(x - 32.5, 34.5, 31, 14)); draw_style_box(H.rund(Stil.TEXT, 3), Rect2(x - 31, 36, 21, 11)); draw_rect(Rect2(x + 1.5, 38, 2.5, 7), Color(Stil.TEXT, .5))
		for i in 4: draw_rect(Rect2(x - 72 + i * 7, 50 - 5 - i * 4, 5, 5 + i * 4), Stil.TEXT if i < 3 else Color(Stil.TEXT, .3))
		draw_style_box(H.rund(Color(Stil.TEXT, .7), 3), Rect2(size.x * .5 - 76, size.y - 27, 152, 5))
## App auf der Startseite: runde Kachel, Name darunter, rote Zahl fuer Neues. Gewaehlt = heller Rand
class App extends T2.Kachel:
	func _init(s := "", t := "", f := Stil.AKZENT, z := 0) -> void: super(s, t, f, z); custom_minimum_size = Vector2(126, 138)
	func _draw() -> void:
		var H := (load("res://scripts/ui/handy.gd") as GDScript); var e := weich(); var g := 88.0 - 4.0 * gedr; var c := Vector2(size.x * .5, 52); var r := Rect2(c - Vector2(g, g) * .5, Vector2(g, g)); if e > .01: draw_style_box(H.rund(Color(Stil.PAPIER, snappedf(e, .1)), 26), r.grow(5)); draw_style_box(H.rund(Color("#171612"), 23), r.grow(2))
		draw_style_box(H.rund(farbe, 21), r); Sym.male(self, symbol, c, 46, Stil.PAPIER); Z.schreibe(self, titel, Vector2(size.x * .5, 125), Stil.satz(), 22, Stil.PAPIER if e > .5 else Stil.TEXT, 1)
		if zahl > 0: var p := r.position + Vector2(g - 6, 6); draw_circle(p, 15, Stil.ROT, true, -1, true); Z.schreibe(self, str(mini(zahl, 99)), p + Vector2(0, 8), Stil.satz(), 22, Stil.PAPIER, 1)
## Zeile in einer App. In Ruhe nur Schrift auf dem Bildschirm, gewaehlt ein heller Balken mit dunkler Schrift
class Zeile extends T2.Posten:
	func _draw() -> void:
		var H := (load("res://scripts/ui/handy.gd") as GDScript); var e := weich(); var m := size.y * .5; var g := .5 if gesperrt else 1.0; var x := 16.0 + einzug; var re := size.x - 16.0; var tx := Stil.TEXT.lerp(Stil.RUSS, e); var leise := Stil.TEXT2.lerp(Color(Stil.RUSS, .78), e)
		if e > .003: draw_style_box(H.rund(Color(Stil.PAPIER, snappedf(minf(1.0, e * 1.6), .05)), 14), Rect2(Vector2.ZERO, size))
		else: draw_rect(Rect2(x + (52.0 if symbol != "" or farbe.a > 0.0 else 0.0), size.y - 1, size.x, 1).intersection(Rect2(Vector2.ZERO, size)), Stil.LINIE)
		if an and e < .5: draw_rect(Rect2(0, 12, 4, size.y - 24), Stil.PAPIER)
		if farbe.a > 0.0 and symbol != "": draw_style_box(H.rund(Color(farbe, g), 11), Rect2(x - 2, m - 20, 40, 40)); Sym.male(self, symbol, Vector2(x + 18, m), 27, Stil.RUSS if farbe.get_luminance() > .3 else Stil.PAPIER); x += 54
		elif farbe.a > 0.0: draw_circle(Vector2(x + 16, m), 15, farbe, true, -1, true); x += 48
		elif symbol != "": Sym.male(self, symbol, Vector2(x + 18, m), 30, Color(tx, g)); x += 54
		if kopfzeile or pfeil: Sym.male(self, ("pfeil_o" if offen else "pfeil_u") if kopfzeile else "pfeil_r", Vector2(re - 9, m), 20, leise); re -= 30
		if rechts != "":
			var rf := Color(rechts_farbe.lerp(Stil.RUSS, e), g); var vz := rechts.left(1) in ["+", "-"]; re -= Z.schreibe(self, rechts.substr(1) if vz else rechts, Vector2(re, m + 9), Stil.schmal(), 27, rf, 2)
			if vz: draw_rect(Rect2(re - 15, m - 2, 11, 3), rf); re -= 17          # Plus und Minus der Zahlenschrift sind zu klein
			if rechts.left(1) == "+": draw_rect(Rect2(re + 6, m - 6, 3, 11), rf)
			re -= 14
		if marke != "": re -= Z.schreibe(self, marke, Vector2(re, m + 8), Stil.satz(), 22, marke_farbe.lerp(Stil.RUSS, e), 2) + 14
		var hat := unter != "" or balken >= 0.0; Z.schreibe(self, titel, Vector2(x, m - 4 if hat else m + 9), Stil.satz(), 26, Color(tx, g), 0, re - x)
		if unter != "": Z.schreibe(self, unter, Vector2(x, m + 22), Stil.satz_leise(), 21, Color(unter_farbe.lerp(Color(Stil.RUSS, .78), e), g), 0, re - x)
		if balken >= 0.0: var br := Rect2(x, size.y - 9 if unter != "" else m + 12, re - x, 4); draw_rect(br, Color(tx, .2)); if balken > .01: draw_rect(Rect2(br.position, Vector2(br.size.x * balken, 4)), Stil.verlust() if balken < .35 else tx)

## Schwierigkeit als drei Balken
class Schwer extends Control:
	var n := 1
	func _init(x := 1) -> void: n = x; custom_minimum_size = Vector2(66, 22); mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void: for i in 3: Z.schraege(self, Rect2(i * 22, 6, 16, 11), Stil.PAPIER if i < n else Color(Stil.PAPIER, .2))

func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Zurück"]] + ([["blaettern", "Bereich"]] if TABS.has(app) else [])
func bauen() -> void:
	var g := grundriss(); var r := B.reihe(28); r.alignment = BoxContainer.ALIGNMENT_CENTER; r.size_flags_vertical = SIZE_EXPAND_FILL; g.add_child(r); _g = Geraet.new(); _g.custom_minimum_size.x = 690; r.add_child(_g); var v := B.spalte(12); _g.add_child(v); _kopf = B.reihe(12); v.add_child(_kopf); _reiterplatz = B.rand(0, 0, 0, 0); v.add_child(_reiterplatz)
	_rolle = B.rolle(); v.add_child(_rolle); var m := B.rand(0, 2, 10, 8); m.size_flags_horizontal = SIZE_EXPAND_FILL; _rolle.add_child(m); _l = B.spalte(8); m.add_child(_l)
	_d = B.Glas.new(26); _d.custom_minimum_size.x = 640; r.add_child(_d); var dv := B.spalte(14); _d.add_child(dv); _dr = B.rolle(); dv.add_child(_dr); var dm := B.rand(0, 0, 10, 0); dm.size_flags_horizontal = SIZE_EXPAND_FILL; _dr.add_child(dm); _dv = B.spalte(12); dm.add_child(_dv); _text = Stil.label("", "fett", Stil.AKZENT, true); _text.custom_minimum_size.x = 588; _text.visible = false; dv.add_child(_text); _du = B.spalte(10); dv.add_child(_du)
	_l.child_entered_tree.connect(_fest.bind(614.0)); _dv.child_entered_tree.connect(_fest.bind(576.0)); _du.child_entered_tree.connect(_fest.bind(588.0)); _fuss = B.reihe(28); _fuss.custom_minimum_size.y = 32; g.add_child(_fuss); fuss_neu()
static func _fest(n: Node, b: float) -> void:
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = b
	elif n is HBoxContainer: for c in n.get_children(): if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: c.custom_minimum_size.x = b - 34.0
func auf(d: Dictionary) -> void:
	_z = Api.zentrale(); if _z and _z.has_signal("changed"): _z.changed.connect(_geaendert)
	Best.hol().geaendert.connect(_geaendert)
	var a := str(d.get("app", "")); if a in ["kunden", "sponsor"]: _tab.jobs = 1 if a == "kunden" else 3; a = "jobs"
	if not APPS.any(func(x: Array) -> bool: return x[0] == a): a = ""
	_zeige(a); Stil.herein(_g, Vector2(0, 60), .0); Stil.herein(_d, Vector2(-30, 0), .08)
func zu() -> void:
	if is_instance_valid(_z) and _z.has_signal("changed") and _z.changed.is_connected(_geaendert): _z.changed.disconnect(_geaendert)
	if Best.hol().geaendert.is_connected(_geaendert): Best.hol().geaendert.disconnect(_geaendert)
func wieder() -> void: _zeige(app)
func zurueck() -> bool:
	_fertig = ""; if app == "": return false
	var a := app; Stil.ton("ui_zurueck"); _wahl = ""; _zeige(""); for k in _l.find_children("*", "", true, false): if k is T2.Kachel and k.get_meta("app", "") == a: _ziel = k
	return true
func blaettern(d: int) -> void: if _reiter: _reiter.blaettern(d)
func fokus_start() -> Control: return erster(_l)
func _geaendert() -> void: _neu = true
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05); if _mt > 0.0: _mt -= dt; if _mt <= 0.0: _text.visible = false
	if app == "teile" and not _neu: _teile_takt(dt)
	if _neu: _neu = false; _merke_zeige()
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus()
		_ziel = null
	var h := float(Game.state.get("hour", 12.0)); if absf(h - _g.uhr) > .015: _g.uhr = h; _g.queue_redraw()
## Neu aufbauen, ohne dass Auswahl und Rollstand springen
func _merke_zeige() -> void:
	var f := get_viewport().gui_get_focus_owner(); if f is LineEdit: return
	var rechts := f != null and _d.is_ancestor_of(f); var s := _rolle.scroll_vertical; var w := _wahl; _zeige(app, false); var p := _finde(w) if w != "" else null
	if p and rechts: p.focus_entered.emit()
	elif p: _ziel = p
	_halte.call_deferred(s); if rechts: _ziel = erster(_du) if erster(_du) else _finde(w)
func _halte(s: int) -> void: _rolle.scroll_vertical = s
func _finde(k: String) -> Control:
	for c in _l.get_children(): if c is T2.Posten and c.schluessel == k: return c
	return null
func _melde(t: String, gut := true) -> void:
	if t == "": return
	_text.text = t; _text.add_theme_color_override("font_color", Stil.gut() if gut else Stil.WARNUNG); _text.visible = true; _mt = 7.0
func _tu(was: String, id := "", wert: Variant = null, gut := "", ton := "kasse") -> bool:
	var r: Dictionary = Api.tu(was, id, wert); Stil.ton(ton if r.ok else "ui_fehler"); _melde(gut if r.ok else (str(r.text) if str(r.text) != "" else "Das geht gerade nicht."), r.ok); if r.ok: _wahl = ""; Game.save(); _neu = true
	return r.ok

## Wie _tu, danach steht rechts gross: angenommen, wohin es geht, und der Knopf "Losfahren"
func _nimm(was: String, id := "", name_ := "Angenommen") -> void: if _tu(was, id, null, "", "ui_erfolg"): _fertig = name_; _rolle.scroll_vertical = 0; ui.meldungen.leeren()      # die Seite sagt es schon gross
func _angenommen() -> void:
	var c := Api.laeuft(); var z: Vector2 = ui.hud.ziel_ort(); if z == Vector2.INF: z = c.get("ziel", Vector2.INF)
	var n: String = ui.hud.ziel_text(); if n == "": n = str(c.get("ziel_name", ""))
	_leer_rechts(); _dv.set_meta("k", "fertig"); var r := B.reihe(14); r.add_child(Sym.rect("haken", 40, Stil.gut())); r.add_child(Stil.label("Angenommen", "titel2", Stil.gut())); _dv.add_child(r); if _fertig != "Angenommen": _dv.add_child(Stil.label(_fertig, "kopf", null, true))
	if z != Vector2.INF:
		_dv.add_child(Stil.label("Der Weg ist auf der Karte.", "text", null, true)); var ich := _ich(); var w := Strecke.route(ich[0].ort, z) if not ich.is_empty() else {}; var k := T2.Kartchen.new(300); _dv.add_child(k); k.zeige([{ort = z, farbe = c.get("farbe", Stil.AKZENT), symbol = c.get("symbol", "ziel")}] + ich, w.get("pts", PackedVector2Array())); _dv.add_child(T2.zeile(Orte.hin(n), Stil.strecke(float(w.get("m", 0.0))), Stil.AKZENT))
	else: _dv.add_child(Stil.label("Dafür musst du nirgends hin. Es geht überall.", "text", null, true))
	if str(c.get("hinweis", "")) != "": _dv.add_child(T2.punkt("info", c.hinweis, Stil.TEXT2))
	_knopf("Losfahren", "haupt", func() -> void: ui.schliesse_alle(), "los"); if not c.is_empty(): _knopf("Auftrag abbrechen", "leise", _brich_ab, "zu")
func _brich_ab() -> void: _fertig = ""; _tu("abbrechen", "", null, "Abgebrochen. Es kostet dich nichts.", "ui_zurueck")

# ------------------------------------------------------------------ Bausteine
func _posten(k: String, sym: String, t: String, u := "", re := "", f: Variant = null, zeige := Callable(), hoch := 70) -> T2.Posten:
	var p := Zeile.new(sym, t, u, re, hoch); p.schluessel = k; if f is Color: p.farbe = f
	p.focus_entered.connect(func() -> void:
		if _wahl == k and _dv.get_child_count() > 0 and _dv.get_meta("k", "") == k: return
		_wahl = k; _fertig = ""; _leer_rechts(); _dv.set_meta("k", k); if zeige.is_valid(): zeige.call())
	p.pressed.connect(func() -> void: var e := erster(_du); if e: e.grab_focus()); _l.add_child(p); return p
func _knopf(t: String, art: String, tu: Callable, sym := "", pr := "") -> B.Knopf: var k := B.Knopf.new(t, art, sym); k.preis = pr; k.messen(); k.size_flags_horizontal = SIZE_EXPAND_FILL; k.pressed.connect(tu); _du.add_child(k); return k
func _leer_rechts() -> void: B.leeren(_dv); B.leeren(_du); _dr.scroll_vertical = 0; _dv.set_meta("k", ""); _gebot = 0
func _titel(t: String, u := "", farbe: Variant = null) -> void: _dv.add_child(Stil.label(t, "titel2", farbe, true)); if u != "": _dv.add_child(Stil.label(u, "text", Stil.TEXT2, true))
func _nichts(t: String) -> void: _l.add_child(B.luft(8)); _l.add_child(Stil.label(t, "text", Stil.TEXT2, true)); if _dv.get_child_count() == 0: _leer_rechts(); _heute()
func _wort(t: String) -> void: var l := Stil.label(t, "klein"); l.custom_minimum_size.y = 34; l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM; _l.add_child(l)
func _hin(ort: Vector2, n: String, tu := "") -> void: ui.hud.setze_ziel(ort, n, tu); Stil.ton("ui_klick"); ui.schliesse_alle(); Events.toast.emit("Ziel gesetzt", n, "ziel")
func _balken(x: float, h := 8) -> B.Balken: var b := B.Balken.new(h); b.setze(x, x, true); return b

# ------------------------------------------------------------------ Seiten
func _zeige(a: String, neu := true) -> void:
	var fo := get_viewport().gui_get_focus_owner(); var war := fo == null or is_ancestor_of(fo); app = a; if neu: _wahl = ""
	for n: Node in [_kopf, _l, _reiterplatz]: B.leeren(n)
	_reiter = null; _leer_rechts(); _rolle.scroll_vertical = 0; _g.tag = int(_z.tag) if is_instance_valid(_z) else 1; _g.queue_redraw(); _reiterplatz.visible = TABS.has(a); fuss_neu()
	if a == "": _start()
	else:
		var i := APPS.filter(func(x: Array) -> bool: return x[0] == a)[0] as Array; var k := B.Knopf.new("", "leise", "pfeil_l"); k.accessibility_name = "Zurück"; k.pressed.connect(zurueck); k.focus_mode = FOCUS_NONE; _kopf.add_child(k); var t := Stil.label(i[1], "titel2"); t.size_flags_vertical = SIZE_SHRINK_CENTER; _kopf.add_child(t); _kopf.add_child(B.fuell()); var g := Stil.label(Stil.geld(int(Game.state.get("money", 0))), "zahl2", Stil.TEXT); g.size_flags_vertical = SIZE_SHRINK_CENTER; _kopf.add_child(g)
		if TABS.has(a): _reiter = B.Reiter.new(TABS[a], 20); _reiterplatz.add_child(_reiter); _reiter.setze(int(_tab.get(a, 0)), false); _reiter.gewechselt.connect(func(n: int) -> void: _tab[a] = n; _zeige(a))
		if not Api.da(): _nichts("Starte erst ein Spiel. Dann ist hier mehr los.")
		else: call("_a_" + a)
	if erster(_l) == null: var zk := B.Knopf.new("Zur Startseite", "normal", "handy"); zk.size_flags_horizontal = SIZE_SHRINK_BEGIN; zk.pressed.connect(zurueck); _l.add_child(zk)
	if _fertig != "": _angenommen()
	if war and neu and not _erst: _ziel = fokus_start()
	if _dv.get_child_count() == 0: var p := fokus_start(); if p is T2.Posten: p.focus_entered.emit()
	if _dv.get_child_count() == 0: _heute()
	_erst = false
func _start() -> void:
	var t := Stil.label(Stil.uhr(float(Game.state.get("hour", 12.0))), "riesig"); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _l.add_child(t); var j: Dictionary = Api.jobs().ruf; var u := Stil.label("%s, Tag %d" % [str(j.get("tageszeit", "Schöner Tag")).capitalize(), int(j.get("tag", 1))], "leise"); u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _l.add_child(u); _l.add_child(B.luft(10))
	var zahl := Api.zahlen(); var g := GridContainer.new(); g.columns = 5; g.size_flags_horizontal = SIZE_SHRINK_CENTER; g.add_theme_constant_override("h_separation", 2); g.add_theme_constant_override("v_separation", 14); _l.add_child(g)
	for a: Array in APPS: var k := App.new(a[2], a[1], Color(a[3]), int(zahl.get(a[0], 0))); k.custom_minimum_size.x = 118; k.set_meta("app", a[0]); k.pressed.connect(_zeige.bind(a[0])); g.add_child(k)
	_l.add_child(B.luft(14)); if not Api.da(): _heute(); return
	var c := Api.laeuft(); var br: Array = Api.jobs().brett.filter(func(o: Dictionary) -> bool: return o.dabei); br.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x.lohn) > int(y.lohn)); var w: Dictionary = c if not c.is_empty() else (br[0] if not br.is_empty() else {})
	if not w.is_empty(): _wort("Läuft gerade" if not c.is_empty() else "Bestes Angebot"); var p := Zeile.new(str(w.get("symbol", "ziel")), str(w.get("titel", "")), str(w.get("hinweis", "")) if not c.is_empty() else "%s · %s km" % [w.art_name, Stil.komma(w.km)], Stil.geld(int(w.lohn)) if int(w.get("lohn", 0)) > 0 else "", 72); p.farbe = w.get("farbe", Stil.AKZENT); p.rechts_farbe = Stil.AKZENT; p.pressed.connect(func() -> void: _tab.jobs = 0; _zeige("missionen" if c.get("von", "") == "mission" else "jobs"); _ziel = _finde("aktuell" if not c.is_empty() else "j:" + str(w.id))); _l.add_child(p)
	for x: Dictionary in Api.mopeds():
		if not x.aktiv: continue
		var satz: String = x.papiere.text if (x.defekte as Array).is_empty() else "%d Sachen sind kaputt" % (x.defekte as Array).size(); var gut: bool = x.papiere.legal and (x.defekte as Array).is_empty()
		if Tank.hat(x.id) and not Tank.aus() and Tank.stand(x.id) <= .15: gut = false; satz = "Fast kein Benzin mehr" if Tank.stand(x.id) > 0.0 else "Tank leer. Lass dir einen Kanister bringen."
		_wort("Dein Moped"); var q := Zeile.new("moped", x.name, satz, "", 72); q.balken = x.zustand; q.unter_farbe = Stil.gut() if gut else Stil.WARNUNG; q.pressed.connect(_zeige.bind("mopeds")); _l.add_child(q)
	_heute()
## Rechte Seite der Startseite: Ruf, laufender Auftrag, Tagesziele
func _heute() -> void:
	if not Api.da(): _titel("Kein Spiel", "Starte ein Spiel, dann klingelt es hier."); return
	var j := Api.jobs(); var r: Dictionary = j.ruf; _dv.add_child(Stil.label("Dein Ruf: %s" % r.stufe_name, "titel2")); _dv.add_child(_balken(r.fortschritt)); _dv.add_child(Stil.label("Noch %d Punkte bis zur nächsten Stufe. Besserer Ruf bringt bessere Aufträge." % maxi(0, int(r.naechste) - int(r.ruf)) if int(r.naechste) > 0 else "Höchste Stufe.", "leise", null, true)); _dv.add_child(B.trenner())
	var c := Api.laeuft(); if not c.is_empty(): _dv.add_child(Stil.label("Läuft gerade", "klein")); _dv.add_child(Stil.label(str(c.get("titel", "Auftrag")), "kopf")); _dv.add_child(T2.punkt(str(c.get("symbol", "ziel")), str(c.get("hinweis", "")), Stil.AKZENT)); _dv.add_child(B.trenner())
	_dv.add_child(Stil.label("Heute zu schaffen", "kopf"))
	for q: Dictionary in j.tages.liste: var z := T2.zeile(q.text, "Fertig" if q.fertig else Stil.geld(q.lohn), Stil.gut() if q.fertig else Stil.AKZENT); _dv.add_child(z); _dv.add_child(_balken(float(q.stand) / maxf(.001, float(q.ziel)), 6))
	_dv.add_child(Stil.label("Alle geschafft? Dann gibt es %s extra." % Stil.geld(int(j.tages.bonus)) + (" Serie: %d Tage." % int(j.tages.serie) if int(j.tages.serie) > 1 else ""), "leise", null, true))

# ------------------------------------------------------------------ Jobs
func _a_jobs() -> void:
	var j := Api.jobs(); match int(_tab.get("jobs", 0)):
		0:
			_laeuft_oben()
			if not (j.crew as Array).is_empty(): _wort("Von der Spätschicht"); for o: Dictionary in j.crew: _angebot(o, j)
			_wort("Aufträge für jetzt"); for o: Dictionary in j.brett: _angebot(o, j)
			if (j.brett as Array).is_empty(): _nichts("Gerade braucht niemand etwas. Zu einer anderen Tageszeit sieht das anders aus.")
		1:
			for q: Dictionary in j.kunden: var p := _posten("q:" + str(q.id), "werkzeug" if q.typ == "reparatur" else ("pinsel" if q.typ == "look" else "blitz"), q.name, q.titel, Stil.geld(q.lohn), null, _kunde.bind(q)); p.an = q.status == "an"; if p.an: p.marke = "Angenommen"
			if (j.kunden as Array).is_empty(): _nichts("Heute will niemand etwas repariert haben. Morgen schon.")
		2: for w: Dictionary in j.wetten: var p := _posten("w:" + str(w.id), "geld", w.name, "%s · %s" % [w.wer, w.ziel_text], "×" + Stil.komma(w.quote), w.farbe, _wette.bind(w)); p.gesperrt = not w.offen
		3: _sponsoren(j.sponsor)
		4: _betrieb(j.werkstatt)
func _angebot(o: Dictionary, j: Dictionary) -> void: var p := _posten("j:" + str(o.id), str(o.symbol), o.titel, "%s · %s km" % [o.art_name, Stil.komma(o.km)], Stil.geld(o.lohn), o.farbe, _job.bind(o, not Api.laeuft().is_empty())); p.rechts_farbe = Stil.AKZENT; p.gesperrt = not o.dabei; if float(o.zeit) > 0.0: p.marke = Stil.dauer(o.zeit); p.marke_farbe = Stil.TEXT2
func _laeuft_oben() -> void: var c := Api.laeuft(); if not c.is_empty(): _wort("Läuft gerade"); var p := _posten("aktuell", c.symbol, c.titel, c.hinweis, Stil.geld(c.lohn) if c.lohn > 0 else "", c.farbe, _laeuft.bind(c)); p.an = true
func _laeuft(c: Dictionary) -> void:
	_titel(str(c.get("titel", "Auftrag")), str(c.get("hinweis", ""))); if c.get("ziel") is Vector2 and c.ziel != Vector2.INF: var k := T2.Kartchen.new(230); _dv.add_child(k); k.zeige([{ort = c.ziel, farbe = c.get("farbe", Stil.AKZENT), symbol = c.get("symbol", "ziel")}] + _ich()); _dv.add_child(Stil.label("Der Weg ist auf der Karte.", "leise"))
	_knopf("Losfahren", "haupt", func() -> void: ui.hud.setze_ziel(Vector2.INF); ui.schliesse_alle(), "los"); _knopf("Auftrag abbrechen", "gefahr", _brich_ab, "zu"); _du.add_child(Stil.label("Abbrechen kostet nichts. Nur den Lohn gibt es dann nicht.", "hinweis", null, true))
# ------------------------------------------------------------------ Missionen: alles nur Angebote
func _a_missionen() -> void:
	_laeuft_oben(); var l := Api.missionen(); var kap := l.filter(func(q: Dictionary) -> bool: return q.art == "geschichte" and not q.fertig); var m := l.filter(func(q: Dictionary) -> bool: return q.art != "geschichte"); if not kap.is_empty(): _wort("Geschichte, nur wenn du magst"); _mposten(kap[0])
	var ich := _ich(); if not ich.is_empty(): m.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ich[0].ort.distance_squared_to(a.pos) < ich[0].ort.distance_squared_to(b.pos))
	_wort("Rennen"); _posten("rennen", "flagge", "Drag Race", "Gegen Freunde oder allein, mit deinem eigenen Moped", "", Stil.SCHILD, func() -> void: _titel("Drag Race", "201 oder 402 Meter, eine Ampel, zwei Mopeds."); _knopf("Einstellen", "haupt", func() -> void: ui.schliesse_alle(); ui.oeffne("rennen", {}), "haken"))
	for t: Array in [["In deiner Nähe zuerst", func(q: Dictionary) -> bool: return q.offen and not q.fertig], ["Schon geschafft, geht auch nochmal", func(q: Dictionary) -> bool: return q.offen and q.fertig], ["Noch zu", func(q: Dictionary) -> bool: return not q.offen]]: var x := m.filter(t[1]); if not x.is_empty(): _wort(t[0]); for q: Dictionary in x: _mposten(q)
	if l.is_empty(): _nichts("Gerade gibt es keine Missionen.")
func _mposten(q: Dictionary) -> void:
	var weit := "" if _ich().is_empty() else Stil.strecke((_ich()[0].ort as Vector2).distance_to(q.pos)); var p := _posten("m:" + str(q.id), str(q.symbol), q.name, q.art_name if q.offen else q.grund, weit, q.farbe, _mission.bind(q)); p.gesperrt = not q.offen; if int(q.medaille) > 0: p.marke = ["", "Bronze", "Silber", "Gold"][int(q.medaille)]
func _mission(q: Dictionary) -> void:
	_titel(q.name, q.text); var k := T2.Kartchen.new(230); _dv.add_child(k); k.zeige([{ort = q.pos, farbe = q.farbe, symbol = q.symbol}] + _ich()); var geld := 0; for x: Variant in (q.lohn if q.lohn is Array else [q.lohn]): geld = maxi(geld, int(x))
	if geld > 0: _dv.add_child(T2.zeile("Belohnung", ("bis " if q.lohn is Array and q.lohn.size() > 1 else "") + Stil.geld(geld), Stil.AKZENT))
	_tankt_reicht(300.0, 0.0); if int(q.ab_ps) > 0: _dv.add_child(T2.punkt("info", "Geht am besten ab %d PS." % int(q.ab_ps), Stil.TEXT2))
	_dv.add_child(T2.punkt("haken", "Du musst das nicht machen und kannst jederzeit abbrechen.", Stil.TEXT2)); var belegt := not Api.laeuft().is_empty(); var a := _knopf("Nochmal fahren" if q.fertig else "Annehmen", "haupt", _nimm.bind("mission", q.id, q.name), "haken"); a.disabled = belegt or not q.offen
	if not q.offen: _du.add_child(Stil.label(q.grund, "hinweis", Stil.WARNUNG, true))
	elif belegt: _du.add_child(Stil.label("Mach erst fertig, was gerade läuft. Oder brich es ab.", "hinweis", Stil.WARNUNG, true))
func _ich() -> Array: return [{ort = Vector2(Game.ich().global_position.x, Game.ich().global_position.z), farbe = Stil.TEXT, symbol = "person" if Game.zu_fuss() else "moped"}] if is_instance_valid(Game.player) and Game.player is Node3D and Game.player.is_inside_tree() else []
func _job(o: Dictionary, belegt: bool) -> void:
	_titel(o.titel, o.text); var k := T2.Kartchen.new(210); _dv.add_child(k); var orte := _ich(); if o.ort is Vector2: orte.append({ort = o.ort, farbe = o.farbe, symbol = o.symbol})
	for h: Variant in (o.halte if o.halte is Array else []): var q: Variant = h.get("ort") if h is Dictionary else h; if q is Vector2 and not q.is_equal_approx(o.ort): orte.append({ort = q, farbe = Stil.TEXT2, symbol = "pin"})
	k.zeige(orte); _dv.add_child(T2.zeile("Lohn", Stil.geld(o.lohn), Stil.AKZENT)); _dv.add_child(T2.zeile("Strecke", Stil.komma(o.km) + " km")); _dv.add_child(T2.zeile("Zeit", Stil.dauer(o.zeit) + " Minuten" if float(o.zeit) > 0.0 else "Lass dir Zeit")); var s := B.reihe(8); s.add_child(Stil.label("Schwierigkeit", "leise")); s.add_child(B.fuell()); s.add_child(Schwer.new(int(o.schwer))); _dv.add_child(s)
	if str(o.get("kunde", "")) != "": _dv.add_child(T2.zeile("Kunde", o.kunde, null, "text"))
	if str(o.get("wunsch", "")) != "": _dv.add_child(T2.punkt("info", "Extra-Wunsch: " + Arten.setze(str(Arten.WUENSCHE.get(o.wunsch, {text = o.wunsch}).text), {v = int(o.get("vziel", 50))}), Stil.AKZENT))
	if int(o.get("vertrauen", 0)) > 0: _dv.add_child(T2.punkt("leute", "Bringt bis zu %d Vertrauen bei der Spätschicht." % int(o.vertrauen), Stil.gut()))
	_tankt_reicht(float(o.zeit), float(o.km)); var a := _knopf("Annehmen", "haupt", _nimm.bind("annehmen", o.id, o.titel), "haken", Stil.geld(o.lohn)); a.disabled = belegt or not o.dabei
	if belegt: _du.add_child(Stil.label("Mach erst fertig, was gerade läuft. Oder brich es ab.", "hinweis", Stil.WARNUNG, true))
	elif not o.dabei: _du.add_child(Stil.label("Dafür brauchst du: %s" % str(o.get("braucht", "mehr Platz")), "hinweis", Stil.WARNUNG, true))
func _kunde(q: Dictionary) -> void:
	_titel(q.name, "„%s“" % q.text); _dv.add_child(Stil.label(q.titel, "kopf")); for z: Dictionary in q.ziele: _dv.add_child(T2.punkt("haken" if z.ok else "minus", z.text + (" (jetzt: %s)" % str(z.ist) if str(z.ist) != "" else ""), Stil.gut() if z.ok else Stil.TEXT3))
	_dv.add_child(B.trenner()); _dv.add_child(T2.zeile("Moped", q.moped_name)); _dv.add_child(T2.zeile("Lohn", Stil.geld(q.lohn), Stil.AKZENT)); _dv.add_child(T2.zeile("Geld für Teile", Stil.geld(q.rest))); _dv.add_child(T2.zeile("Frist", "heute" if q.frist < 1 else ("bis morgen" if q.frist == 1 else "%d Tage" % q.frist)))
	if q.status == "an": _knopf("In der Werkstatt daran arbeiten", "haupt", func() -> void: ui.oeffne("garage", {kunde = q.id}), "werkzeug")
	else: _knopf("Annehmen", "haupt", func() -> void: _tu("kunde_annehmen", q.id, null, "Angenommen. Das Moped steht in deiner Werkstatt.", "ui_erfolg"), "haken", Stil.geld(q.lohn))
	_knopf("Ablehnen", "leise", func() -> void: _tu("kunde_ablehnen", q.id, null, "Abgesagt.", "ui_klick"), "zu")
func _wette(w: Dictionary) -> void:
	_titel(w.name, "„%s“" % w.text); _dv.add_child(T2.punkt("ziel", w.ziel_text, Stil.AKZENT)); _dv.add_child(T2.zeile("Gegner", w.wer, null, "text")); _dv.add_child(T2.zeile("Gewinn", "Einsatz × " + Stil.komma(w.quote), Stil.AKZENT)); if not (w.einsaetze as Array).is_empty(): _dv.add_child(T2.zeile("Einsätze", " / ".join((w.einsaetze as Array).map(func(x: Variant) -> String: return Stil.geld(int(x)))))); if float(w.rekord) > 0.0: _dv.add_child(T2.zeile("Dein Rekord", Stil.komma(w.rekord)))
	var k := T2.Kartchen.new(210); _dv.add_child(k); k.zeige([{ort = w.ort, farbe = w.farbe, symbol = "geld"}] + _ich()); _dv.add_child(Stil.label("Den Einsatz machst du vor Ort aus.", "leise", null, true)); if not w.offen: _dv.add_child(T2.punkt("schloss_zu", w.grund, Stil.WARNUNG))
	_knopf("Dorthin führen", "haupt", _hin.bind(w.ort, w.name), "ziel")
func _sponsoren(s: Dictionary) -> void:
	var v: Dictionary = s.vertrag; if not v.is_empty(): var p := _posten("vertrag", "stern", v.name, "Noch %d Tage" % v.tage_rest, Stil.geld(v.verdient), v.farbe, func() -> void:
		_titel(v.name, "Dein Vertrag läuft noch %d Tage." % v.tage_rest); _dv.add_child(T2.punkt("haken" if v.pflicht_ok else "warnung", "Heute: " + str(v.pflicht), Stil.gut() if v.pflicht_ok else Stil.WARNUNG)); _dv.add_child(T2.zeile("Heute gefahren", Stil.komma(v.km_heute) + " km")); _dv.add_child(T2.zeile("Punkte heute", str(v.punkte_heute))); _dv.add_child(T2.zeile("Stürze heute", str(v.stuerze_heute))); _dv.add_child(T2.zeile("Verdient", Stil.geld(v.verdient), Stil.AKZENT))
		_knopf("Vertrag kündigen", "gefahr", func() -> void: _tu("kuendigen", "", null, "Gekündigt.", "ui_warnung"), "zu")); p.an = true
	for f: Dictionary in s.angebote: var p := _posten("f:" + str(f.id), "stern_leer", f.name, f.unter, "%d Tage" % f.tage, f.farbe, func() -> void:
		_titel(f.name, "„%s“" % f.text); _dv.add_child(T2.zeile("Pro Kilometer", Stil.komma(float(f.km_lohn), 2) + " €", Stil.AKZENT)); _dv.add_child(T2.zeile("Pro Stunt-Punkt", Stil.komma(float(f.stunt_lohn), 3) + " €", Stil.AKZENT)); _dv.add_child(T2.zeile("Laufzeit", "%d Tage" % f.tage)); _dv.add_child(T2.punkt("info", "Pflicht jeden Tag: " + str(f.pflicht), Stil.TEXT2)); var k := _knopf("Unterschreiben", "haupt", func() -> void: _tu("sponsor", f.id, null, "Vertrag mit %s läuft." % f.name, "ui_erfolg"), "haken"); k.disabled = not f.geht; if f.grund != "": _du.add_child(Stil.label(f.grund, "hinweis", Stil.WARNUNG, true))); p.gesperrt = not f.geht
func _betrieb(b: Dictionary) -> void:
	var u: Dictionary = b.uebersicht; _wort("Deine Werkstatt%s" % (": %s am Tag" % Stil.geld(int(u.pro_tag)) if u.get("hat", false) else ""))
	for a: Dictionary in b.ausbauten: var p := _posten("a:" + str(a.id), "haus", a.name, "Gebaut" if a.hat else ("Bringt %s am Tag" % Stil.geld(int(a.pro_tag)) if int(a.pro_tag) > 0 else "Ausbau"), "" if a.hat else Stil.geld(a.preis), null, func() -> void:
		_titel(a.name, a.text); if int(a.pro_tag) > 0: _dv.add_child(T2.zeile("Einnahmen am Tag", Stil.geld(int(a.pro_tag)), Stil.gut())); _dv.add_child(T2.zeile("Bezahlt nach", "%d Tagen" % ceili(float(a.preis) / float(a.pro_tag))))
		if a.hat: _dv.add_child(T2.punkt("haken", "Das hast du schon gebaut.", Stil.gut()))
		else: var k := _knopf("Bauen", "haupt", func() -> void: _tu("ausbauen", a.id, null, "Gebaut: %s." % a.name), "haus", Stil.geld(a.preis)); k.disabled = not a.geht; if a.grund != "": _du.add_child(Stil.label(a.grund, "hinweis", Stil.WARNUNG, true))); p.an = a.hat; p.gesperrt = not a.hat and not a.geht

# ------------------------------------------------------------------ Markt
func _a_markt() -> void:
	var m := Api.markt(); match int(_tab.get("markt", 0)):
		0:
			for o: Dictionary in m.teile: var p := _posten("t:" + str(o.id), str(o.slot), o.name, "%s · %s" % [o.moped_name, o.slot_name], Stil.geld(o.preis), null, _teil.bind(o)); p.balken = float(o.zustand) / 100.0; p.an = o.vorhanden
			if (m.teile as Array).is_empty(): _nichts("Heute bietet niemand Teile an.")
		1:
			if not (m.meine_wracks as Array).is_empty(): _wort("In deiner Werkstatt"); for w: Dictionary in m.meine_wracks: var p := _posten("m:" + str(w.id), "moped", w.name, "Fertig" if w.fertig else "Es fehlen %d Teile" % (w.fehlt as Array).size(), Stil.geld(w.wert), null, _mein_wrack.bind(w)); p.balken = float(w.zustand) / 100.0
			_wort("Wracks und Scheunenfunde"); for w: Dictionary in m.wracks: var p := _posten("v:" + str(w.id), "kiste" if w.scheune else "moped", w.name, w.ortsname, Stil.geld(w.preis), null, _wrack.bind(w)); p.balken = float(w.zustand) / 100.0; if w.scheune: p.marke = "Scheunenfund"
		2:
			for g: Dictionary in m.gesuche: var p := _posten("g:" + str(g.id), "suche", g.name, "%s · %s" % [g.kunde, g.ortsname], Stil.geld(g.preis), null, _gesuch.bind(g)); p.gesperrt = not g.moeglich
			if (m.gesuche as Array).is_empty(): _nichts("Heute sucht niemand etwas.")
		3:
			var ms := Api.mopeds(); if ms.size() > 1: _wort("Mopeds"); for x: Dictionary in ms: if not x.aktiv and not Game.ist_original(x.id): _posten("x:" + str(x.id), "moped", x.name, x.papiere.text, Stil.geld(x.preis), null, func() -> void: _titel(x.name, "Teile und Lack sind dann auch weg."); _dv.add_child(T2.zeile("Du bekommst", Stil.geld(x.preis), Stil.AKZENT)); _knopf("Verkaufen", "gefahr", func() -> void: ui.frage("%s verkaufen?" % x.name, "Du bekommst %s. Das lässt sich nicht rückgängig machen." % Stil.geld(x.preis), [["Verkaufen", "gefahr", func() -> void: _tu("moped_verkaufen", x.id, null, "Verkauft.")], ["Behalten", "normal", Callable()]]), "geld", Stil.geld(x.preis)))
			_wort("Deine Teile"); for t: Dictionary in m.verkaufbar: var p := _posten("s:%s/%s" % [t.bike, t.part_id], str(t.slot), t.name, t.moped_name + (", eingebaut" if t.eingebaut else ""), Stil.geld(t.preis), null, _verkauf.bind(t)); p.balken = float(t.zustand) / 100.0
			if (m.verkaufbar as Array).is_empty(): _l.add_child(Stil.label("Du hast keine Teile übrig.", "text", Stil.TEXT2, true))
func _handeln(o: Dictionary, preis: int) -> void:
	if int(o.get("verhandelt", 0)) >= 3: _du.add_child(Stil.label("Der Preis ist ausgehandelt.", "hinweis", null, true)); return
	if _gebot <= 0 or _gebot > preis: _gebot = int(roundf(preis * .85 / 5.0)) * 5
	var r := B.regler("Dein Gebot", "", _gebot, int(preis * .5 / 5.0) * 5, preis, 5, func(x: float) -> void: _gebot = int(x), func(x: float) -> String: return Stil.geld(int(x))); r.custom_minimum_size = Vector2(300, 60); _du.add_child(r); _knopf("Gebot abschicken", "normal", _biete.bind(o.id), "nachricht")
func _biete(id: String) -> void:
	var r: Dictionary = Api.tu("verhandeln", id, _gebot); var t := {ja = "Abgemacht. Der neue Preis gilt.", gegen = "Er macht dir ein Gegenangebot. Schau auf den Preis.", nein = "Nein, der Preis bleibt.", weg = "Zu wenig geboten. Das Angebot ist weg."}; Stil.ton({ja = "ui_erfolg", gegen = "ui_klick"}.get(r.text, "ui_fehler")); _melde(t.get(r.text, str(r.text)), r.text in ["ja", "gegen"]); _neu = true
func _teil(o: Dictionary) -> void:
	_titel(o.name, "„%s“" % o.text); _dv.add_child(T2.zeile("Verkauft von", o.verkaeufer, null, "text")); _dv.add_child(T2.zeile("Passt an", o.moped_name, null, "text")); _dv.add_child(T2.zeile("Zustand", "%d %%" % o.zustand, Stil.status(o.zustand / 100.0))); _dv.add_child(_balken(o.zustand / 100.0)); _dv.add_child(T2.zeile("Neu im Laden", Stil.geld(int(o.neu)))); var s := int(o.neu) - int(o.preis); if s > 0: _dv.add_child(T2.zeile("Du sparst", Stil.geld(s), Stil.gut()))
	if o.vorhanden: _dv.add_child(T2.punkt("info", "Das Teil hast du schon.", Stil.WARNUNG))
	var k := _knopf("Kaufen", "haupt", func() -> void: _tu("kaufen", o.id, null, "Gekauft. Einbauen kannst du es in der Werkstatt."), "einkauf", Stil.geld(o.preis)); k.disabled = int(Game.state.money) < int(o.preis); _handeln(o, int(o.preis))
func _wrack(w: Dictionary) -> void:
	_titel(w.name, "„%s“" % w.text); _dv.add_child(T2.zeile("Verkauft von", w.verkaeufer, null, "text")); _dv.add_child(T2.zeile("Steht", w.ortsname, null, "text")); _dv.add_child(T2.zeile("Zustand", "%d %%" % w.zustand, Stil.status(w.zustand / 100.0))); if str(w.fehlt_text) != "": _dv.add_child(T2.punkt("warnung", w.fehlt_text, Stil.WARNUNG))
	var abh := 0 if w.vor_ort else int(w.transport); _dv.add_child(T2.zeile("Fehlende Teile kosten", Stil.geld(int(w.teile_kosten)))); _dv.add_child(T2.zeile("Abholung", "gratis, du stehst davor" if w.vor_ort else Stil.geld(abh))); _dv.add_child(T2.zeile("Fertig ist es wert", Stil.geld(int(w.wert)), Stil.gut())); var gew := int(w.wert) - int(w.teile_kosten) - int(w.preis) - abh; _dv.add_child(T2.zeile("Bleibt übrig", Stil.plus(gew), Stil.gut() if gew > 0 else Stil.schlecht()))
	var k := _knopf("Kaufen und liefern lassen" if abh > 0 else "Kaufen", "haupt", func() -> void: _tu("kaufen", w.id, null, "Gekauft. Du findest es hier unter „In deiner Werkstatt“."), "einkauf", Stil.geld(int(w.preis) + abh)); k.disabled = int(Game.state.money) < int(w.preis) + abh; _handeln(w, int(w.preis)); _knopf("Hinfahren", "leise", _hin.bind(w.ort, w.name), "ziel")
func _mein_wrack(w: Dictionary) -> void:
	_titel(w.name, "Bezahlt: %s. %s" % [Stil.geld(int(w.bezahlt)), "Alles dran, es läuft." if w.fertig else "Bestell die fehlenden Teile, dann läuft es wieder."]); _dv.add_child(T2.zeile("Wert jetzt", Stil.geld(int(w.wert)), Stil.AKZENT)); if not w.fertig: _dv.add_child(Stil.label("Es fehlt noch", "kopf"))
	for f: Dictionary in w.fehlt: var p := Zeile.new(str(f.slot), f.name, "Neues Serienteil bestellen und einbauen", Stil.geld(int(f.preis)), 62); p.disabled = int(Game.state.money) < int(f.preis); p.gesperrt = p.disabled; p.pressed.connect(func() -> void: var ok: bool = _z.markt.wrack_teil(w.id, f.slot); Stil.ton("schlagschrauber" if ok else "ui_fehler"); _melde("Eingebaut: %s." % f.name if ok else str(_z.markt.meldung), ok); _neu = true); _dv.add_child(p)
	var k := _knopf("Behalten", "haupt", func() -> void: _tu("wrack_behalten", w.id, null, "Gehört jetzt zu deinen Mopeds. Denk ans Anmelden.", "ui_erfolg"), "moped"); k.disabled = not (w.fertig and w.behaltbar); _knopf("Verkaufen", "normal", func() -> void: _tu("wrack_verkaufen", w.id, null, "Verkauft."), "geld", Stil.geld(int(w.wert))); if w.fertig and not w.behaltbar: _du.add_child(Stil.label("So eins hast du schon. Du kannst es nur verkaufen.", "hinweis", null, true))
func _gesuch(g: Dictionary) -> void: _titel(g.name, "„%s“" % g.text); _dv.add_child(T2.zeile("Kunde", g.kunde, null, "text")); _dv.add_child(T2.zeile("Zahlt", Stil.geld(g.preis), Stil.AKZENT)); var k := T2.Kartchen.new(230); _dv.add_child(k); k.zeige([{ort = g.ort, farbe = Color("#7fe0c0"), symbol = "suche"}] + _ich()); var a := _knopf("Hinbringen", "haupt", _nimm.bind("gesuch", g.id, "Du bringst das Teil zu %s." % g.kunde), "haken", Stil.geld(g.preis)); a.disabled = not g.moeglich; if not g.moeglich: _du.add_child(Stil.label("Dafür brauchst du das Teil ausgebaut und in gutem Zustand.", "hinweis", Stil.WARNUNG, true))
func _verkauf(t: Dictionary) -> void:
	_titel(t.name, "Aus deinem Regal, passt an: %s." % t.moped_name); _dv.add_child(T2.zeile("Zustand", "%d %%" % t.zustand, Stil.status(t.zustand / 100.0))); _dv.add_child(_balken(t.zustand / 100.0)); if t.eingebaut: _dv.add_child(T2.punkt("info", "Das Teil ist eingebaut. Nach dem Verkauf kommt das Serienteil dran.", Stil.WARNUNG))
	_knopf("Verkaufen", "haupt", func() -> void: _tu("teil_verkaufen", t.part_id, t.bike, "Verkauft für %s." % Stil.geld(t.preis)), "geld", Stil.geld(t.preis))

# ------------------------------------------------------------------ Karte, Nachrichten, Konto, Mopeds, Crew
# ------------------------------------------------------------------ Teile: was an deinen Mopeds kaputt ist, bestellen. Rund 5 Minuten spaeter ist das Paket da (career/bestellung.gd)
var _teile_t := 0.0; var _teile_wort := ""
func _a_teile() -> void:
	var b: Node = Best.hol(); var v: Node = b.ver(); var geld := int(Game.state.get("money", 0)); _teile_wort = _teile_zeit()
	if _liegt(): _posten("hilfe", "warnung", "Dein Moped fährt nicht", "Lass dich abholen", Stil.geld(int(Api.pannenhilfe().preis)), Stil.schlecht(), func() -> void: _titel("Pannenhilfe", "Dein Moped fährt nicht mehr."); _hilfe(int(Api.pannenhilfe().preis)))
	var pk: Array = b.da() + b.unterwegs(); if not pk.is_empty(): _wort("Pakete")
	for e: Dictionary in pk: var p := _posten("k:%d" % e.nr, "kiste", e.name, b.rest_wort(e) + (" · " + Best.kurz(e.moped) if e.moped != "" else ""), "", null, _paket.bind(e.nr)); if e.da: p.marke = "Auspacken"; p.marke_farbe = Stil.gut()
	var ms: Array = Game.state.bikes.keys(); ms.sort_custom(func(x: String, y: String) -> bool: return x == str(Game.state.current) and y != x); var mittel := {}; var n := 0
	if Game.regel("verschleiss") == "aus": ms = []
	for m: String in ms:
		for x: Dictionary in v.pflege(m): if str(x.mittel) != "": mittel[x.mittel] = true
		var l: Array = v.teile(m).filter(func(t: Dictionary) -> bool: return Best.noetig(t) and (not t.schoenheit or v.braucht_teil(t.slot, m)) and b.fuer("ersatz", m, t.slot).is_empty()); if l.is_empty(): continue
		_wort(Best.kurz(m)); for t: Dictionary in l:
			var a := _teil_angebot(m, t); var p := _posten("t:%s:%s" % [m, t.slot], t.slot, t.name, Best.wort(t), Stil.geld(a.summe) if not a.is_empty() else "", null, _ersatzteil.bind(m, t.slot)); n += 1; p.unter_farbe = Stil.schlecht() if Best.wort(t) == "Kaputt" else Stil.WARNUNG
	var d: Dictionary = b._daten().mittel; if not mittel.is_empty(): _wort("Zum Pflegen")
	for k: String in d: if mittel.has(k): var da: int = v.mittel(k); var p := _posten("p:" + k, "werkzeug", d[k][0], "Reicht noch %d Mal" % da if da > 0 else "Ist leer", Stil.geld(int(b.angebot({art = "mittel", id = k}).summe)), null, _mittel.bind(k)); p.unter_farbe = Stil.TEXT2 if da > 0 else Stil.WARNUNG
	if n == 0 and pk.is_empty(): var l := Stil.label("Nichts ist kaputt." if not mittel.is_empty() else "In dieser Runde geht nichts kaputt." if Game.regel("verschleiss") == "aus" else "Nichts ist kaputt. Fahr eine Runde.", "text", Stil.TEXT2, true); _l.add_child(l); _l.move_child(l, 0)
## {} = da gibt es nichts zu bestellen (nur einstellen, Werkstatt noetig oder liegt schon im Regal). Ohne Geld ein gebrauchtes auf Kredit
func _teil_angebot(m: String, t: Dictionary) -> Dictionary:
	var b: Node = Best.hol(); if not t.geht_selbst or not b.ver().braucht_teil(t.slot, m) or (b.fehlende(t.slot, m) as Array).is_empty(): return {}
	var w := {art = "ersatz", moped = m, slot = t.slot, guete = "normal"}; var a: Dictionary = b.angebot(w); if a.grund.begins_with("Dir fehlen"): w.guete = "gebraucht"; a = b.angebot(w)
	a.wunsch = w; return a
func _ersatzteil(m: String, slot: String) -> void:
	var b: Node = Best.hol(); var l: Array = b.ver().teile(m).filter(func(q: Dictionary) -> bool: return q.slot == slot); if l.is_empty(): return
	var t: Dictionary = l[0]; var w := Best.wort(t); var d: Dictionary = t.defekt; _titel(str(d.name) if not d.is_empty() else str(t.name), str(d.text) if not d.is_empty() else Best.muede(t))
	_dv.add_child(T2.zeile("Zustand", w, Stil.schlecht() if w == "Kaputt" else Stil.WARNUNG)); var a := _teil_angebot(m, t)
	if a.is_empty(): _dv.add_child(Stil.label("Dafür muss der Motor auseinander. Das macht die Werkstatt für dich." if not t.geht_selbst else "Das neue Teil liegt schon in deiner Garage. Bau es dort an." if b.ver().braucht_teil(slot, m) else "Dafür brauchst du kein neues Teil. Das machst du in deiner Garage.", "text", null, true)); _zur_garage(); return
	var name_: String = b.bestell_wort(slot, m); _preisliste(name_ if a.wunsch.guete == "normal" else str(a.name) + ", gebraucht", a)
	if a.wunsch.guete != "normal": _dv.add_child(T2.punkt("info", "Für ein neues reicht dein Geld nicht. Ein gebrauchtes geht auch, was dir fehlt, wird angeschrieben.", Stil.WARNUNG))
	_bestellknopf((name_ if a.wunsch.guete == "normal" else "Gebraucht") + " bestellen", a.wunsch, a)
func _mittel(k: String) -> void:
	var b: Node = Best.hol(); var x: Array = b._daten().mittel[k]; var n: int = b.ver().mittel(k); _titel(x[0], "Eine Packung reicht für %d Mal." % int(x[2])); _dv.add_child(T2.zeile("Du hast noch", "%d Mal" % n if n > 0 else "nichts", null if n > 0 else Stil.WARNUNG))
	var w := {art = "mittel", id = k}; var a: Dictionary = b.angebot(w); if not b.fuer("mittel", "", k).is_empty(): _dv.add_child(Stil.label(a.grund, "text", null, true)); return
	_preisliste("Eine Packung", a); _bestellknopf(str(x[0]) + " bestellen", w, a)
func _preisliste(n: String, a: Dictionary) -> void: _dv.add_child(B.trenner()); _dv.add_child(T2.zeile(n, Stil.geld(a.teil))); _dv.add_child(T2.zeile("Versand", Stil.geld(a.versand))); _dv.add_child(T2.zeile("Zusammen", Stil.geld(a.summe), Stil.AKZENT)); _dv.add_child(Stil.label("Kommt in rund 5 Minuten. Du kannst so lange fahren.", "text", null, true))
func _bestellknopf(t: String, w: Dictionary, a: Dictionary) -> void:
	if not a.ok: _dv.add_child(Stil.label(a.grund, "text", Stil.WARNUNG, true))
	_knopf(t, "haupt", func() -> void: var b: Node = Best.hol(); var nr: int = b.bestelle(w); _melde("Bestellt. Dein Handy meldet sich, wenn das Paket da ist." if nr > 0 else b.letzter_grund, nr > 0); if nr > 0: _wahl = "k:%d" % nr; _neu = true, "kiste", Stil.geld(a.summe)).disabled = not a.ok
func _paket(nr: int) -> void:
	var b: Node = Best.hol(); var e: Dictionary = b.finde(nr); if e.is_empty(): return
	_titel(e.name, "Für %s." % Best.kurz(e.moped) if e.moped != "" else "Zum Pflegen."); _dv.add_child(T2.zeile("Lieferung", b.rest_wort(e), Stil.gut() if e.da else Stil.AKZENT)); _dv.add_child(T2.zeile("Bezahlt", Stil.geld(e.preis + e.versand)))
	if e.da: _dv.add_child(Stil.label("Dein Paket liegt in deiner Garage. Pack es dort aus.", "text", null, true)); _zur_garage(); return
	_dv.add_child(Stil.label("Dein Handy meldet sich, wenn es da ist. Bis dahin kannst du abbestellen und bekommst alles zurück.", "text", null, true))
	_knopf("Abbestellen", "normal", func() -> void: var gut: bool = b.abbestellen(nr); Stil.ton("ui_zurueck" if gut else "ui_fehler"); _melde("Abbestellt. Du hast dein Geld wieder." if gut else b.letzter_grund, gut); _wahl = ""; _neu = true, "zu")
func _zur_garage() -> void:
	if not Heim.hat(): _knopf("Dorthin führen", "haupt", _hin.bind(Heim.ort(), "Weißer Schuppen", Heim.hupen()), "ziel"); return
	var g := Heim.grund(); if g != "": _dv.add_child(Stil.label(g, "text", Stil.WARNUNG, true))
	var hi := Heim.hilfe(); if not hi.is_empty(): _hilfe(int(hi.preis)); return
	_knopf("Zur Garage", "haupt", func() -> void: Heim.los(ui), "weg", Heim.preis_text()).disabled = g != ""
static func _liegt() -> bool: return Api.pannenhilfe().liegt and not Verwahrt.da(str(Game.state.current))
## Alle Restzeiten als Wort. Aendert sich eines, baut sich die Liste neu auf
func _teile_zeit() -> String:
	var o := ""; for e: Dictionary in Best.hol().offene(): o += str(e.nr) + Best.hol().rest_wort(e)
	return o
func _teile_takt(dt: float) -> void: _teile_t -= dt; if _teile_t <= 0.0: _teile_t = 1.0; if _teile_wort != _teile_zeit(): _neu = true

func _a_karte() -> void:
	var l := Api.karte(); var k := B.Knopf.new("Große Karte öffnen", "normal", "karte"); k.size_flags_horizontal = SIZE_EXPAND_FILL; k.pressed.connect(func() -> void: ui.open_map()); _l.add_child(k)
	var hi := Heim.hilfe(); var da := Heim.hat(); _posten("heim", "haus" if Zuhause.da() else "werkzeug", "Zur Garage", ("Schnellreise nach Hause" if da else "Die musst du erst finden") if hi.is_empty() else "Abschleppen lassen", (Heim.preis_text() if da else "") if hi.is_empty() else Stil.geld(int(hi.preis)), Orte.FARBE.eigen, _heim)
	for q: Dictionary in l: var p := _posten("k:" + str(q.id), str(q.symbol), q.name, q.text, Stil.strecke((_ich()[0].ort as Vector2).distance_to(q.ort)) if not _ich().is_empty() else "", q.farbe, func() -> void:
		_titel(q.name, q.text); var m := T2.Kartchen.new(420); _dv.add_child(m); m.zeige([{ort = q.ort, farbe = q.farbe, symbol = q.symbol}] + _ich()); if float(q.umkreis) > 0.0: _dv.add_child(Stil.label("Ungefähr hier, im Umkreis von %s." % Stil.strecke(q.umkreis), "leise", null, true))
		_knopf("Dorthin führen", "haupt", _hin.bind(q.ort, q.name), "ziel")); p.an = q.wichtig
	if l.is_empty(): _nichts("Gerade gibt es keine besonderen Orte.")
func _heim() -> void:
	var g := Heim.grund(); if not Heim.hat(): _titel("Zur Garage", "Du hast noch keine. Hinter dem McDonald's steht ein weißer Schuppen, und nachts brennt dort Licht. Stell dich vor das Tor und hup zweimal."); _knopf("Dorthin führen", "haupt", _hin.bind(Heim.ort(), "Weißer Schuppen", Heim.hupen()), "ziel"); _wohnen(); return
	var hi := Heim.hilfe(); if not hi.is_empty(): _titel("Zur Garage"); _dv.add_child(Stil.label(g if g != "" else "Dein Moped ist nicht bei dir.", "text", Stil.WARNUNG, true)); _hilfe(int(hi.preis)); return
	_titel("Zur Garage", "Du stehst sofort mit deinem Moped vor deiner Garage, %s." % Zuhause.name_() if Zuhause.da() else "Du stehst sofort mit deinem Moped vor dem weißen Schuppen."); _dv.add_child(T2.zeile("Preis", Heim.preis_text(), Stil.AKZENT)); _dv.add_child(Stil.label("Allein ist es kostenlos. Online kostet es %d €." % Heim.ONLINE, "leise", null, true)); if g != "": _dv.add_child(Stil.label(g, "text", Stil.WARNUNG, true))
	var k := _knopf("Zur Garage", "haupt", func() -> void: Heim.los(ui), "weg", Heim.preis_text()); k.disabled = g != ""
	if Zuhause.da(): _knopf("Dorthin führen", "normal", _hin.bind(Heim.ziel(), "Deine Garage", Heim.VOR_HAUS), "ziel")
	_wohnen()
func _wohnen() -> void: _knopf("Umziehen" if Zuhause.da() else "Haus aussuchen", "leise", func() -> void: ui.oeffne("hauswahl"), "haus"); _knopf("Charakter ändern", "leise", func() -> void: ui.oeffne("figur"), "person")
func _a_nachrichten() -> void:
	var l := Api.nachrichten(); for q: Dictionary in l: var p := _posten("n:" + str(q.id), "nachricht", q.wer, q.text, "", null, _brief.bind(q)); if q.neu: p.marke = "Neu"
	if l.is_empty(): _nichts("Keine Nachrichten. Fahr eine Runde, dann ändert sich das.")
	elif l.any(func(q: Dictionary) -> bool: return q.neu): var k := B.Knopf.new("Alle als gelesen markieren", "leise", "haken"); k.pressed.connect(func() -> void: Api.alle_gelesen(); _wahl = ""); _l.add_child(k)
func _brief(q: Dictionary) -> void:
	_titel(q.wer); var g := B.Flaeche.new(18, Color(1, 1, 1, .06), 14); var t := Stil.label(q.text, "text", null, true); t.custom_minimum_size.x = 530; g.add_child(t); _dv.add_child(g); if q.neu: q.neu = false; Api.gelesen(q.id)
	if q.app == "freund": return          # nur zum Lesen
	_knopf({jobs = "Zum Auftrag", kunden = "Zum Kunden", markt = "Zum Markt", teile = "Zum Paket", sponsor = "Zum Sponsor", schuppen = "Dorthin führen"}.get(q.app, "Öffnen"), "haupt", _springe.bind(q), "nachricht")
func _springe(q: Dictionary) -> void:
	if q.app == "schuppen": _hin(Heim.ort(), "Weißer Schuppen", Heim.hupen()); return
	if q.app == "teile": _zeige("teile"); var pa := _finde("k:" + str(q.ziel)); if pa: _ziel = pa
	if q.app == "teile": return
	var k := ""; match str(q.app):
		"jobs": _tab.jobs = 0; k = "j:" + str(q.ziel)
		"kunden": _tab.jobs = 1; k = "q:" + str(q.ziel)
		"sponsor": _tab.jobs = 3; k = "vertrag"
		"markt": _tab.markt = 2 if str(q.id).begins_with("g") else 1; k = ("g:" if str(q.id).begins_with("g") else "v:") + str(q.ziel)
	_zeige("markt" if q.app == "markt" else "jobs"); var p := _finde(k); if p: _ziel = p
func _a_konto() -> void:
	var k := Api.konto(); for s: Dictionary in k.schulden: _posten("s:" + str(s.wer), "warnung", s.wer, s.text, Stil.geld(-int(s.betrag)), null, _bilanz.bind(k)).rechts_farbe = Stil.schlecht()
	_wort("Letzte Buchungen"); var i := 0
	for q: Dictionary in (k.liste as Array).slice(0, 40): var p := _posten("b:%d" % i, "", q.text, "Tag %d, %s Uhr" % [int(q.t), Stil.uhr(q.h)], Stil.plus(int(q.betrag)), null, _bilanz.bind(k), 58); p.rechts_farbe = Stil.gut() if int(q.betrag) > 0 else Stil.TEXT; i += 1
	if i == 0: _l.add_child(Stil.label("Noch keine Buchungen.", "text", Stil.TEXT2, true)); _bilanz(k)
func _bilanz(k: Dictionary) -> void:
	_dv.add_child(Stil.label("Kontostand", "leise")); _dv.add_child(Stil.label(Stil.geld(int(k.stand)), "riesig")); _dv.add_child(T2.zeile("Heute eingenommen", Stil.plus(int(k.heute.ein)), Stil.gut())); _dv.add_child(T2.zeile("Heute ausgegeben", Stil.geld(-int(k.heute.aus)))); _dv.add_child(B.trenner()); _dv.add_child(Stil.label("Seit dem ersten Tag", "kopf")); var a: Dictionary = k.gesamt.arten; var l: Array = a.keys(); l.sort_custom(func(x: String, y: String) -> bool: return absi(int(a[x])) > absi(int(a[y]))); var gr := 1.0
	for n: String in l.slice(0, 7): gr = maxf(gr, absf(float(a[n])))
	for n: String in l.slice(0, 7): _dv.add_child(T2.zeile(KM_ART.get(n, str(n).capitalize()), Stil.plus(int(a[n])), Stil.gut() if int(a[n]) > 0 else Stil.TEXT)); _dv.add_child(_balken(absf(float(a[n])) / gr, 5))
func _a_mopeds() -> void:
	for x: Dictionary in Api.mopeds(): var p := _posten("x:" + str(x.id), "moped", x.name, x.papiere.text, "", null, _moped.bind(x), 74); p.an = x.aktiv; p.balken = x.zustand; p.unter_farbe = Stil.gut() if x.papiere.legal else Stil.WARNUNG; if x.aktiv or Verwahrt.da(x.id): p.marke = "Bei der Polizei" if Verwahrt.da(x.id) else ("Steht draußen" if Game.zu_fuss() else "Fährst du")
const Verwahrt := preload("res://scripts/law/verwahrung.gd")
## Benzin (bike/tank.gd, bike/tanken.gd): Warnung vor Auftraegen, Stand je Moped, Kanister bringen lassen
const Tank := preload("res://scripts/bike/tank.gd")
func _tankt_reicht(sek: float, km: float) -> void: var w := Tank.warnung(sek, km); if w != "": _dv.add_child(T2.punkt("warnung", w, Stil.WARNUNG))
func _benzin(x: Dictionary) -> void:
	if not Tank.hat(x.id) or Tank.aus(): return
	var s := Tank.stand(x.id); _dv.add_child(T2.zeile("Benzin", "leer" if s <= 0.0 else "%s von %s l" % [Stil.komma(s * Tank.liter(x.id)), Stil.komma(Tank.liter(x.id))], Stil.status(s))); _dv.add_child(_balken(s)); var t: Node = Game.fuss.tanken if x.aktiv and is_instance_valid(Game.fuss) else null
	if t == null or s > .3 and t.kanister.is_empty(): return
	var k := _knopf("Kanister bringen lassen", "haupt" if s <= .15 else "normal", _kanister, "tanken", Stil.geld(t.kanister_preis())); var g: String = t.kanister_geht(); k.disabled = g != ""
	_dv.add_child(Stil.label(g if g != "" else "2 Liter, in gut einer Minute da. Was dir fehlt, geht von deinen nächsten Einnahmen ab.", "hinweis", null, true))
func _kanister() -> void:
	var g: String = Game.fuss.tanken.kanister_rufen(); if g == "": ui.schliesse_alle()
	else: _melde(g, false)
func _bringen(x: Dictionary) -> void: if _tu("moped_holen", x.id, null, "Dein Moped steht jetzt neben dir."): ui.schliesse_alle()
## Bei der Polizei: abholen oder herbringen lassen. Was fehlt, wird angeschrieben
func _verwahrt(x: Dictionary) -> void:
	var p := Verwahrt.gebuehr(x.id); _dv.add_child(T2.punkt("warnung", "Es steht bei der Polizei. Abholen kostet %d €." % p, Stil.WARNUNG)); var mit: bool = x.aktiv and Game.zu_fuss()
	_knopf("Auslösen und herbringen lassen" if mit else "Auslösen", "haupt", _bringen.bind(x) if mit else func() -> void: _tu("ausloesen", x.id, null, "Ausgelöst. Du kannst es wieder fahren."), "moped", Stil.geld(int(Game.fuss.holen_preis()) if mit else p))
	if int(Game.state.get("money", 0)) < p: _dv.add_child(Stil.label("Was dir fehlt, wird angeschrieben und geht von deinen nächsten Einnahmen ab.", "hinweis", null, true))
func _moped(x: Dictionary) -> void:
	Papiere.oben(_dv, x.id, false); _dv.add_child(B.trenner()); _dv.add_child(T2.zeile("Zustand", "%d %%" % roundi(x.zustand * 100), Stil.status(x.zustand))); _dv.add_child(_balken(x.zustand))
	for q: Dictionary in x.defekte: _dv.add_child(T2.punkt("warnung", "%s: %s" % [q.name, q.text], Stil.WARNUNG if q.stufe == "warnung" else Stil.schlecht()))
	var bau: Array = load("res://scripts/bike/motorsatz.gd").baustelle(Game.state.bikes.get(x.id, {}))
	if not bau.is_empty(): _dv.add_child(T2.punkt("warnung", "Fährt noch nicht. " + load("res://scripts/bike/verschleiss.gd").baustelle_satz(bau), Stil.WARNUNG))
	elif (x.defekte as Array).is_empty(): _dv.add_child(T2.punkt("haken", "Nichts ist kaputt.", Stil.gut()))
	_benzin(x)
	if Verwahrt.da(x.id): _verwahrt(x)
	elif x.aktiv and Game.zu_fuss():
		var w := Game.fuss.global_position.distance_to(Game.fuss.moped_ort()) as float; _dv.add_child(T2.zeile("Steht", "gleich hier" if w < 15.0 else "%s weit weg" % Stil.strecke(w))); var liegt := _liegt()
		if liegt: _hilfe(int(Api.pannenhilfe().preis))
		if not liegt or w >= 15.0: _knopf("Moped herbringen lassen", "normal" if liegt else "haupt", _bringen.bind(x), "moped", Stil.geld(int(Game.fuss.holen_preis())))
	elif Game.zu_fuss(): _knopf("Herbringen lassen", "haupt", _bringen.bind(x), "moped", Stil.geld(int(Game.fuss.BRINGEN)))
	elif x.aktiv: var h := Api.pannenhilfe(); if h.da: var k := _knopf("Pannenhilfe rufen", "haupt" if h.liegt else "normal", func() -> void: if _tu("abschleppen", "", null, "Jemand ist unterwegs."): ui.schliesse_alle(), "werkzeug", Stil.geld(int(h.preis))); k.disabled = (h.defekte as Array).is_empty() and h.faehrt; if k.disabled: _dv.add_child(Stil.label("Pannenhilfe brauchst du nicht, es läuft ja.", "leise", null, true))
	Papiere.unten(_du, x.id, "handy", func(t: String) -> void: _melde(t); _neu = true); _du.add_child(Stil.label("Per Handy kostet es 30 % mehr. Im Rathaus und beim Händler ist es günstiger.", "hinweis", null, true))
## Moped faehrt nicht mehr oder du bist zu Fuss: abholen lassen. Sie nehmen dich und das Moped mit
func _hilfe(preis: int) -> void:
	_dv.add_child(Stil.label("Die Spätschicht holt euch beide ab. Was dir fehlt, wird angeschrieben.", "text", null, true))
	_knopf("Pannenhilfe rufen", "haupt", func() -> void: if _tu("abschleppen", "", null, "Jemand ist unterwegs."): ui.schliesse_alle(), "werkzeug", Stil.geld(preis))
	var t: Node = Game.fuss.tanken if is_instance_valid(Game.fuss) else null; if t and Tank.stand(str(Game.state.current)) == 0.0 and t.kanister_geht() == "": _knopf("Kanister bringen lassen", "normal", _kanister, "tanken", Stil.geld(t.kanister_preis()))
func _a_crew() -> void:
	var c := Api.crew(); if not c.entdeckt: _wort("Noch unbekannt"); _posten("schuppen", "frage", "Wer schraubt da nachts?", "Hinter dem McDonald's brennt noch Licht", "", Stil.AKZENT_HELL, _schuppen); return
	_wort("Spätschicht")
	for p: Dictionary in c.leute: _posten("c:" + str(p.id), "person", p.name, "%s · %s" % [p.rolle, p.stufe_name], "−%d %%" % roundi(p.rabatt * 100) if p.rabatt > 0 else "", null, func() -> void:
		_titel(p.name, p.rolle); _dv.add_child(T2.zeile("Vertrauen", p.stufe_name)); _dv.add_child(_balken(p.fortschritt)); if int(p.bis) > 0: _dv.add_child(Stil.label("Noch %d Punkte bis zur nächsten Stufe." % int(p.bis), "leise", null, true))
		if str(p.naechstes) != "": _dv.add_child(T2.punkt("schloss_zu", "Danach: " + str(p.naechstes), Stil.TEXT2))
		_dv.add_child(T2.punkt("werkzeug", "Rabatt auf Einbau und Reparatur: %d %%." % roundi(p.rabatt * 100), Stil.gut() if p.rabatt > 0 else Stil.TEXT3)); _dv.add_child(Stil.label("Lieferungen für die Spätschicht findest du bei den Jobs. Die bringen am meisten Vertrauen.", "leise", null, true))
		if p.trinkgeld_ok:
			for b: Variant in c.trinkgeld: var k := _knopf("Trinkgeld geben", "normal", func() -> void: _tu("trinkgeld", p.id, int(b), "%s freut sich." % p.name), "geld", Stil.geld(int(b))); k.disabled = int(Game.state.money) < int(b)
		else: _du.add_child(Stil.label("Heute gab es schon Trinkgeld.", "hinweis", null, true))).balken = p.fortschritt
func _schuppen() -> void:
	_titel("Wer schraubt da nachts?", "Hinter dem McDonald's steht ein weißer Schuppen, und nachts brennt dort Licht. Fahr hin und hup zweimal, wenn du magst."); var k := T2.Kartchen.new(420); _dv.add_child(k); k.zeige([{ort = Heim.ort(), farbe = Stil.AKZENT_HELL, symbol = "frage"}] + _ich())
	_knopf("Dorthin führen", "haupt", _hin.bind(Heim.ort(), "Weißer Schuppen", Heim.hupen()), "ziel")
