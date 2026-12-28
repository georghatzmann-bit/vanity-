extends "res://scripts/ui/schirm.gd"
## WERKSTATT UND LADEN: Teile aussuchen, kaufen, einbauen, lackieren, pflegen, reparieren, Pruefstand, Mopeds von Kunden. Buehne: raum3d.gd.
##   ui.open_garage()   Daten: {seite = "Werkstatt"|"Laden"|"Pflege"|"Prüfstand"|"Kunden", gruppe = "motor", slot = "vergaser", teil = "ver_19", moped = "schwalbe", kunde = Auftrags-id}      alte Seitennamen gehen weiter (ALT)
## AUFBAU: links eine feste Spalte mit der Liste, in der Mitte das Moped, rechts eine Tafel zu dem, was gerade gewaehlt ist (hoechstens fuenf Dinge und EIN Knopf unten rechts).
##   Liste in drei Stufen: Baugruppe (gruppe) -> Platz (offen) -> Teil (teil). Hat eine Gruppe nur einen Platz, faellt die mittlere Stufe weg. Esc geht eine Stufe zurueck.
##   Werkstatt = nur Teile, die dir gehoeren. Laden = kaufen, nur was heute auf Lager ist (umbau.gd lager). Gekauftes liegt im Regal, der naechste Klick baut es ein.
## NICHT RUCKELN: Zeilen sind einzelne gezeichnete Knoepfe (keine Karten), die Tafel wird nie neu gebaut, nur neu beschriftet. Gerechnet wird genau EIN Teil, im Nebenfaden (_rechne). Modelle holt raum3d.gd im Hintergrund, umgebaut wird erst, wenn sie da sind.
##   Die Maus waehlt mit einem Klick, nicht beim Drueberfahren: sonst springt die Liste und jedes Teil wuerde geladen. Messen: dev/pruef_garage.gd
const T2 := preload("res://scripts/ui/teil2.gd")
const Raum := preload("res://scripts/ui/raum3d.gd")
const U := preload("res://scripts/ui/umbau.gd")
const Satz := preload("res://scripts/bike/motorsatz.gd")
const Best := preload("res://scripts/career/bestellung.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Mot := preload("res://scripts/bike/engine.gd")
const Zul := preload("res://scripts/law/zulassung.gd")
const Kz := preload("res://scripts/law/kennzeichen.gd")
const SEITEN := ["Werkstatt", "Laden", "Pflege", "Prüfstand", "Kunden"]
const ALT := {"Umbauen": ["Werkstatt", ""], "Reparieren": ["Pflege", ""], "Einstellen": ["Werkstatt", "profi"], "Lack": ["Werkstatt", "lack"], "Look": ["Werkstatt", "lack"], "Serie": ["Werkstatt", "motor"], "Zustand": ["Pflege", ""]}
const WER_NAME := {toni = "Toni", jessi = "Jessi", olaf = "Olaf"}
const SPALTE := 600.0; const TAFEL := 430.0; const OBEN := 132.0
## [Schluessel, Name, Einheit, Nachkommastellen, 1 = mehr ist besser / -1 = weniger, voller Balken, kleinster Unterschied, der zaehlt]
const WERTE := [["ps", "Kraft", "PS", 1, 1, 24.0, .05], ["nm", "Drehmoment", "Nm", 1, 1, 18.0, .05], ["vmax", "Spitze", "km/h", 0, 1, 150.0, .5], ["t50", "0 auf 50 km/h", "s", 1, -1, 16.0, .05], ["bremsweg50", "Bremsweg aus 50", "m", 1, -1, 24.0, .05], ["gewicht", "Gewicht, fahrfertig", "kg", 1, -1, 110.0, .05]]
const BALKEN := ["Spitze", "Beschleunigung", "Bremsen", "Haltbarkeit"]
## Serienfarben aus der Simson-Zeit und passende dazu
const FARBEN := [["#7a1f1c", "Kirschrot"], ["#b3231c", "Flammrot"], ["#c75a1c", "Orange"], ["#e2a72c", "Rapsgelb"], ["#efe9da", "Pastellweiß"], ["#f4f5f6", "Reinweiß"], ["#2f6b3c", "Billardgrün"], ["#1d4a33", "Tannengrün"], ["#5d6b3a", "Olivgrün"], ["#9fb98a", "Lindgrün"], ["#2f8f86", "Türkis"], ["#8fb7c9", "Pastellblau"],
	["#3c6e9e", "Atlantikblau"], ["#1f4f9c", "Olympiablau"], ["#17264a", "Nachtblau"], ["#5a3a78", "Pflaume"], ["#8a5a35", "Saharabraun"], ["#4c3426", "Biberbraun"], ["#8d8f86", "Tundragrau"], ["#4a4f57", "Schiefergrau"], ["#b9bcc0", "Silber"], ["#d0d0d0", "Alu blank"], ["#2a2a2c", "Anthrazit"], ["#151515", "Schwarz"]]
const BEREICHE := [["lack", "Tank und Seitendeckel", 40, "tank"], ["lack2", "Schutzbleche", 25, "hinten"], ["felge", "Felgen", 25, "vorderrad"], ["sitz", "Sitzbank", 20, "sitz"], ["rahmen", "Rahmen", 45, "unten"], ["motor", "Motorblock", 30, "motor"], ["feder", "Federn", 15, "daempfer"]]
const FINISH := [["uni", "Glanz"], ["metallic", "Metallic"], ["perl", "Perleffekt"], ["matt", "Matt"]]
const PREIS_FINISH := 30; const PREIS_DESIGN := 15; const PREIS_NUMMER := 5; const PREIS_SCHILD := 10; const LOOKS := 5
const LACK_TEILE := [["farbe", "Farbe"], ["design", "Muster"], ["musterfarbe", "Farben vom Muster"], ["schild", "Kennzeichen"], ["nummer", "Startnummer"], ["looks", "Gemerkte Looks"]]
const FILTER := [["geld", "Bezahlbar"], ["passt", "Passt sofort"], ["erlaubt", "Erlaubt"]]
var seite := "Werkstatt"; var moped := "s51"; var kunde := ""; var gruppe := ""; var offen := ""; var teil := ""; var bereich := "lack"
var raum: Node3D; var eco: Node; var jobs: Node; var frei := false                     ## frei = nur anschauen (Hauptmenue ohne Spielstand)
var klicks := 0                           ## gezaehlt fuer den Test: vom Oeffnen bis zum gekauften Teil hoechstens 4
var filter := {}; var suche := ""
var _reiter: B.Reiter; var _sp: B.Spalte; var _titel: Label; var _unter: Label; var _lr: ScrollContainer; var _ll: VBoxContainer; var _konto: Label; var _such: LineEdit; var _filter: HBoxContainer; var _text: Label
var _band: Band; var _leiste: Leiste; var _tafel: Tafel; var _tv: VBoxContainer; var _t_name: Label; var _t_satz: Label; var _t_balken: VBoxContainer; var _t_zeilen: VBoxContainer; var _rr: ScrollContainer; var _rv: VBoxContainer; var _tu: HBoxContainer; var _t_preis: Label; var _tun_: B.Tun; var _tb := []
var _haupt := Callable(); var _tb_breit := TAFEL; var _seiten: Array = SEITEN; var _vor := {}; var _vorschau := ""; var _vt := 0.0; var _pannen: Node; var _mt := 0.0; var _maus := false; var _enter_t := 0; var _mischen := false; var _ziel: Control; var _spaet: Node
var _warte: Array = []; var _task := -1; var _paket := {}; var _naechst := {}; var _rtask := -1; var _rpaket := {}; var _rat := {}; var _plan := {}; var _kauf_dann := ""; var _besitz_ := {}; var _zuletzt := ""
var _kurve: T2.Kurve; var _lauf := -1.0; var _ton: Node3D; var _st: RefCounted; var _gegen := "serie"; var _pflegt := -1.0
static var _stats := {}; static var _fertig := {}; static var _raete := {}      ## Werte je Ausstattung und je Teil, bleiben ueber das Schliessen hinweg

# ================================================================== Bausteine nur fuer diesen Bildschirm
## Zeile der linken Spalte: Wort, darunter ein kleiner Satz, rechts ein Wert. Der Balken endet genau an der schraegen Kante der Spalte
class Zeile extends B.Druck:
	signal dran                                                              ## Tastatur, Pad oder Klick steht jetzt auf dieser Zeile
	var titel := ""; var unter := ""; var rechts := ""; var schluessel := ""; var g := 34; var matt := false; var rot := false; var breit := SPALTE; var hier := false: set = _h; var farbe := Color(0, 0, 0, 0)      ## farbe: kleines Farbfeld rechts (Lack)
	func _h(b: bool) -> void: hier = b; queue_redraw()
	func _init(t := "", u := "", re := "", gr := 34, hoch := 0.0) -> void:
		super(); titel = t; unter = u; rechts = re; g = gr; accessibility_name = t; accessibility_description = u; size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(100, hoch if hoch > 0.0 else roundf(gr * 1.58) if u == "" else roundf(gr * 1.18 + 36.0)); focus_entered.connect(func() -> void: dran.emit())
	func _ende() -> float: return breit - global_position.y * Stil.SCHRAEGE - global_position.x
	func _draw() -> void:
		var e := weich(); var fest := has_focus() or folgt_maus; var an := e > .45 and fest; var ende := _ende(); if hier and not an: Z.balken(self, Rect2(0, 0, ende, size.y), Stil.FLAECHE3)
		if e > .003: Z.balken(self, Rect2(0, 0, ende if not fest else lerpf(0.0, ende, e), size.y), Color(Stil.PAPIER, minf(1.0, e * 3.0)) if fest else Color(Stil.FLAECHE3, e))
		_schreibe(an, ende - 64.0 - 18.0 - size.y * Stil.SCHRAEGE)
	func _schreibe(an: bool, b: float) -> void:
		var fa := Stil.RUSS if an else Stil.TEXT3 if matt or disabled else Stil.TEXT; var y := size.y * .5 + g * .345 if unter == "" else g * 1.08; var br := 0.0; var gu := 24
		if rechts != "": br = Z.schreibe(self, rechts, Vector2(64.0 + b, size.y * .5 + 26 * .345), Stil.schmal(), 26, Stil.schlecht() if rot and not an else fa, 2) + 16.0
		if farbe.a > 0.0: Z.schraege(self, Rect2(64.0 + b - br - 46.0, size.y * .5 - 13, 40, 26), farbe); br += 62.0
		var f := Stil.titel() if an else Stil.liste(); Z.schreibe(self, titel, Vector2(64, y), f, Z.passend(titel, f, g, b - br, 22), fa, 0, b - br)
		if unter != "": Z.schreibe(self, unter, Vector2(64, y + 31.0), Stil.satz(), Z.passend(unter, Stil.satz(), gu, b - br, 21), Color(Stil.RUSS, .8) if an else (Stil.schlecht() if rot else Stil.TEXT3 if matt else Stil.TEXT2), 0, b - br)
## "Als Naechstes sinnvoll": Schildchen, Teil und ein Satz, warum
class Rat extends Zeile:
	var schild := "Als Nächstes sinnvoll"
	func _init(t: String, u: String) -> void: super(t, u, "", 32, 158.0)
	func _schreibe(an: bool, b: float) -> void:
		var fa := Stil.RUSS if an else Stil.TEXT; var f := Stil.titel(); Z.schild(self, schild, Vector2(64, 10), 34.0); if rechts != "": Z.schreibe(self, rechts, Vector2(64.0 + b, 38), f, 32, fa, 2)          # der Preis steht fuer sich und wird nie abgeschnitten
		Z.schreibe(self, titel, Vector2(64, 80), f, Z.passend(titel, f, g, b, 24), fa, 0, b)
		var y := 112.0; var l := Z.zeilen(unter, Stil.satz(), 24, b - 8.0, 4); for z: String in l: Z.schreibe(self, z, Vector2(64, y), Stil.satz(), 24, Color(Stil.RUSS, .85) if an else Stil.TEXT2, 0, b); y += 30.0
		var h := 98.0 + 30.0 * maxi(2, l.size()); if absf(h - custom_minimum_size.y) > 1.0: set_deferred("custom_minimum_size", Vector2(100, h))
## Feste Flaeche rechts, Kante gleich schraeg wie links
class Tafel extends Control:
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_STOP; resized.connect(queue_redraw)
	func _has_point(p: Vector2) -> bool: return p.x >= (size.y - p.y) * Stil.SCHRAEGE
	func _draw() -> void: Z.viereck(self, Rect2(0, 0, size.x + 2, size.y), Stil.RUSS, size.y * Stil.SCHRAEGE, 0.0)
## Fester Streifen oben hinter den Reitern: verbindet Spalte und Tafel, damit die Worte nie auf Lampe oder Tank stehen
class Band extends Control:
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE; resized.connect(queue_redraw)
	func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), Stil.RUSS)
## Wo man in einer langen Liste steht: schmaler Strich ganz links
class Leiste extends Control:
	var rolle: ScrollContainer
	func _init(r: ScrollContainer) -> void: rolle = r; mouse_filter = Control.MOUSE_FILTER_IGNORE; var v := r.get_v_scroll_bar(); v.changed.connect(queue_redraw); v.value_changed.connect(func(_x: float) -> void: queue_redraw())
	func _draw() -> void:
		var v := rolle.get_v_scroll_bar(); if v.max_value <= v.page + 1.0: return
		draw_rect(Rect2(0, 0, 4, size.y), Stil.FLAECHE2); draw_rect(Rect2(0, size.y * v.value / v.max_value, 4, size.y * v.page / v.max_value), Stil.TEXT3)
## An oder aus: ein Wort auf einer schraegen Flaeche
class Wort extends B.Druck:
	var titel := ""; var an := false: set = _s
	func _s(b: bool) -> void: an = b; queue_redraw()
	func _init(t: String, a: bool) -> void: super(); titel = t; an = a; accessibility_name = t; custom_minimum_size = Vector2(Z.breite(t, Stil.schmal(), 24) + 34.0, 40)
	func _draw() -> void:
		var e := weich(); var s := size.y * Stil.SCHRAEGE; Z.schraege(self, Rect2(0, 0, size.x - s, size.y), Stil.PAPIER if an else Stil.FLAECHE2.lerp(Stil.FLAECHE3, e)); if e > .01 and an: Z.schraege(self, Rect2(0, size.y - 4, size.x - s, 4), Color(Stil.SCHILD, 0.0))
		if e > .01: Z.schraege(self, Rect2(-2, size.y + 3, size.x - 8, 3), Color(Stil.PAPIER, e))
		Z.schreibe(self, titel, Vector2(17, size.y * .5 + 24 * .345), Stil.schmal(), 24, Stil.RUSS if an else Stil.TEXT)

# ================================================================== Rahmen
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["ui_cancel", "Zurück"], ["schieben", _wort("Moped drehen")]]
func bauen() -> void:
	eco = get_tree().get_first_node_in_group("economy"); jobs = get_tree().get_first_node_in_group("jobs"); frei = not Game.has_save() and not ui.im_spiel; moped = str(Game.state.get("current", "s51"))
	if eco == null: eco = load("res://scripts/career/economy.gd").new(); add_child(eco); eco.process_mode = Node.PROCESS_MODE_DISABLED
	load("res://scripts/bike/verschleiss.gd").set("pflege_seite", true)            # ab jetzt gibt es die Pflegeseite: vergessene Pflege darf man merken
	_band = Band.new(); add_child(_band); _sp = B.Spalte.new(SPALTE); add_child(_sp); _titel = Stil.label("", "titel"); add_child(_titel); _unter = Stil.label("", "satz", Stil.TEXT2, true); _unter.add_theme_font_size_override("font_size", 25); add_child(_unter)
	_such = LineEdit.new(); _such.placeholder_text = "Teil suchen"; _such.clear_button_enabled = true; _such.custom_minimum_size = Vector2(300, 46); add_child(_such); _such.text_changed.connect(_suche); _such.text_submitted.connect(func(_t: String) -> void: _ziel = _erste_zeile())
	_filter = B.reihe(4); add_child(_filter); for f: Array in FILTER: var w := Wort.new(f[1], false); w.pressed.connect(_filter_an.bind(f[0], w)); _filter.add_child(w)
	_lr = B.rolle(); _lr.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER; add_child(_lr); _leiste = Leiste.new(_lr); add_child(_leiste); _ll = B.spalte(0); _ll.size_flags_horizontal = SIZE_EXPAND_FILL; _lr.add_child(_ll); _lr.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: for c in _ll.get_children(): c.queue_redraw())
	_konto = Stil.label(Stil.geld(int(Game.state.get("money", 0))), "titel2"); add_child(_konto); _geld = _konto; Events.money_changed.connect(_geld_neu)
	_text = Stil.label("", "titel2", Stil.TEXT, true); _text.add_theme_font_size_override("font_size", 32); _text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM; _text.add_theme_constant_override("outline_size", 10); _text.add_theme_color_override("font_outline_color", Color(Stil.NACHT, .9)); add_child(_text)
	_fuss = B.reihe(28); _fuss_bild = true; add_child(_fuss); fuss_neu()
	_tafel = Tafel.new(); add_child(_tafel); _tv = B.spalte(8); add_child(_tv); _t_name = Stil.label("", "titel2", null, true); _tv.add_child(_t_name); _t_satz = Stil.label("", "satz", Stil.TEXT2, true); _t_satz.add_theme_font_size_override("font_size", 26); _tv.add_child(_t_satz)
	_t_balken = B.spalte(6); _tv.add_child(_t_balken); _t_balken.add_child(B.luft(0, 8)); for n: String in BALKEN: var v := B.Vergleich.new(n); _t_balken.add_child(v); _tb.append(v)
	_t_zeilen = B.spalte(8); _tv.add_child(_t_zeilen); _rr = B.rolle(); _tv.add_child(_rr); _rv = B.spalte(10); _rv.size_flags_horizontal = SIZE_EXPAND_FILL; _rr.add_child(_rv); _rv.child_entered_tree.connect(_fest)
	_tu = B.reihe(22); _tu.alignment = BoxContainer.ALIGNMENT_END; add_child(_tu); _t_preis = Stil.label("", "titel"); _t_preis.size_flags_vertical = SIZE_SHRINK_CENTER; _tu.add_child(_t_preis); _tun_ = B.Tun.new("Kaufen", "ui_accept", 44, true); _tun_.size_flags_vertical = SIZE_SHRINK_CENTER; _tun_.pressed.connect(_tu_es); _tu.add_child(_tun_)
	_reiter = B.Reiter.new(SEITEN, 24); _reiter.gewechselt.connect(_wechsel); add_child(_reiter); kopf_frei = Control.new(); kopf_frei.mouse_filter = MOUSE_FILTER_IGNORE; add_child(kopf_frei); resized.connect(_ordne);          # hier stehen Meldungen: unter der Kopfzeile, zwischen Spalte und Tafel
	_tv.minimum_size_changed.connect(_luft_schaffen)
	_tafel_aus(); _ordne()
## Umbrechende Texte gleich in der richtigen Breite messen, sonst springt die Tafel beim Aufbauen
func _fest(n: Node) -> void: if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = _tb_breit - 12.0
func fuss_neu() -> void: super(); _fuss_passt()
## Fusszeile nur so lang, wie zwischen Spalte und Tafel Platz ist
func _fuss_passt() -> void:
	var platz := (_tafel.position.x if _tafel and _tafel.visible else size.x) - _fuss.position.x - 24.0; for c: Control in _fuss.get_children(): platz -= c.get_combined_minimum_size().x + 28.0; c.visible = platz > -28.0
## Kleiner Bildschirm und viel zu sagen: "Zeig mir" faellt weg, bevor etwas unter den grossen Knopf rutscht ("Alles kaufen" nimmt die Teile ja mit). Reicht das nicht, wird die Tafel etwas kleiner
func _luft_schaffen() -> void:
	var platz := size.y - OBEN - 140.0; var h := _tv.get_combined_minimum_size().y
	if h > platz:
		for c: Node in _t_zeilen.get_children(): if c.has_meta("zeig") and (c as Control).visible: (c as Control).visible = false; return
	_tv.scale = Vector2.ONE * clampf((platz - 6.0) / maxf(h, 1.0), .7, 1.0)
func _ordne() -> void:
	if _reiter == null: return
	for l: Label in [_t_name, _t_satz]: l.custom_minimum_size.x = _tb_breit
	var eng := size.y < 900.0; _tv.add_theme_constant_override("separation", 4 if eng else 8); _t_zeilen.add_theme_constant_override("separation", 4 if eng else 8); _t_balken.add_theme_constant_override("separation", 2 if eng else 6)          # grosse Schrift auf kleinem Bild
	var w := size.x; var h := size.y; var sch := Stil.SCHRAEGE; var x0 := w - 64.0 - _tb_breit; var laden: bool = _such.visible
	_titel.position = Vector2(64, 40); _unter.position = Vector2(64, 112); _unter.size = Vector2(SPALTE - 64 - 150 * sch - 34, 64); var y := 190.0 if _unter.text != "" else 128.0
	if laden: _such.position = Vector2(64, y); _such.size = Vector2(SPALTE - (y + 46) * sch - 64 - 24, 46); _filter.position = Vector2(64, y + 58); y += 112.0
	_lr.position = Vector2(0, y); _lr.size = Vector2(SPALTE, h - y - 136.0); _konto.position = Vector2(64, h - 104.0)
	var xl := x0 - 30.0 - (h - 150.0) * sch; _tafel.position = Vector2(xl, 0); _tafel.size = Vector2(w - xl, h); _tv.position = Vector2(x0, OBEN); _tv.size = Vector2(_tb_breit, h - OBEN - 140.0); _tu.position = Vector2(x0 - 130.0, h - 56.0 - 68.0); _tu.size = Vector2(_tb_breit + 130.0, 68)
	_band.position = Vector2(SPALTE - 100.0 * sch, 0); _band.size = Vector2(w - _band.position.x, 100); _leiste.position = Vector2(26, y); _leiste.size = Vector2(4, _lr.size.y)
	var rg := 24 if w > 1650.0 else 20; if _reiter.g != rg: _reiter.g = rg; _reiter._b = 0.0; _reiter._messen(); _reiter.reset_size()
	_reiter.position = Vector2(SPALTE - 60 * sch + 26.0, 26); _fuss.position = Vector2(SPALTE - (h - 70) * sch + 30.0, h - 84.0); _fuss_passt(); var mi := _mitte(); _text.size = Vector2(minf(mi.y - mi.x - 40.0, 700.0), 120); _text.position = Vector2((mi.x + mi.y) * .5 - _text.size.x * .5, h - 250.0)
	var ml := SPALTE - 104.0 * sch + 12.0; var mr := (x0 - 30.0 - 40.0 * sch - 12.0) if _tafel.visible else w - 64.0; kopf_frei.position = Vector2(ml, 104); kopf_frei.size = Vector2(maxf(mr - ml, 0.0), 84)
	if raum: raum.versatz = _versatz()
## Freier Streifen zwischen Spalte und Tafel, auf halber Hoehe
func _mitte() -> Vector2: var sch := size.y * .5 * Stil.SCHRAEGE; return Vector2(SPALTE - sch, size.x - 64.0 - _tb_breit - 30.0 + 150.0 * Stil.SCHRAEGE - sch if _tafel.visible else size.x)
func _versatz() -> Vector2: var m := _mitte(); return Vector2(((m.x + m.y) * .5 - size.x * .5) / maxf(size.x * .5, 1.0), .02)
func auf(d: Dictionary) -> void:
	if d.has("moped") and Game.state.bikes.has(d.moped): moped = d.moped
	_spaet = Raum.finde("spaetschicht"); if _spaet and not (_spaet.has_method("platz") and _spaet.has_method("open")): _spaet = null
	raum = Raum.new(); raum.auf(self, "spaet" if _spaet and _spaet.has_method("drin") and _spaet.drin() else "studio"); move_child(raum, 0); raum.weite = 1.0          # im Keller der Spaetschicht nur, wenn man wirklich dort ist: sonst ruhiger, dunkler Raum
	_aufraeumen(); U.bereit(_bike()); var s := str(d.get("seite", "Werkstatt")); if ALT.has(s): gruppe = ALT[s][1]; s = ALT[s][0]
	if d.has("gruppe"): gruppe = str(d.gruppe)
	if d.has("teil") and not U.teil(str(d.teil)).is_empty(): d = d.duplicate(); d.slot = U.teil(d.teil).slot
	if d.has("slot"): offen = str(d.slot); gruppe = _gruppe_von(offen); if not s in ["Laden"]: s = "Laden" if not d.has("seite") else "Werkstatt"
	_raum_neu(); if d.has("kunde"): _kunde_auf(d.kunde); return
	_seiten = _meine_seiten(); _reiter.namen = _seiten; var i := maxi(_seiten.find(s), 0); _reiter.i = i; _reiter._b = 0.0; _reiter.neu(); _seite(_seiten[i], "t:" + str(d.teil) if d.has("teil") else "")
	_kartons.call_deferred(); Best.hol().geaendert.connect(_paket_da); Game.regeln_neu.connect(_regeln_neu)
	Stil.herein(_lr, Vector2(-30, 0)); Stil.herein(_reiter, Vector2(0, -10), .02)
func _paket_da() -> void: _paket_neu = true
func zu() -> void:
	var sz := _szene; _szene = null; if sz != null and is_instance_valid(sz): sz.abbrechen()                          # Bildschirm zu mitten in der Bewegung: nichts buchen
	_warte.clear(); _ton_weg(); _rpaket.aus = true; _paket.aus = true; for t: int in [_task, _rtask]: if t >= 0: _rest.append(t)
	_aufraeumen(); _task = -1; _rtask = -1; if raum: raum.zu(); raum = null
## Rechnungen, die beim Schliessen noch liefen. Nie im Hauptfaden darauf warten: Haengt gerade ein Modell beim Laden, stuende sonst das ganze Spiel
static var _rest: Array = []
static func _aufraeumen() -> void:
	for t: int in _rest.duplicate():
		if WorkerThreadPool.is_task_completed(t): WorkerThreadPool.wait_for_task_completion(t); _rest.erase(t)
func wieder() -> void: _alles_neu()
func blaettern(d: int) -> void: if not _such.has_focus(): _reiter.blaettern(d)
func taste(e: InputEvent) -> bool:
	if _such.has_focus() and e.is_action_pressed("ui_cancel"): _ziel = _erste_zeile(); return true
	return false
func zurueck() -> bool:
	if _szene_da(): _szene.abbrechen(); return true
	if raum and raum.einbau_laeuft(): raum.einbau_ende(); return true
	if _lauf >= 0.0: _lauf_ende(); return true
	if not _vor.is_empty(): _vor.clear(); _raum_neu(); _seite(seite, _zuletzt); return true
	if suche != "": _such.text = ""; _suche(""); return true
	if (offen != "" or gruppe != "") and seite in ["Werkstatt", "Laden"]: _stufe_zurueck(); return true        # auf den anderen Seiten ist die Auswahl gar nicht zu sehen
	if kunde != "": _kunde_zu(); return true
	return false
func _stufe_zurueck() -> void:
	var war := "s:" + offen if offen != "" and _platz_stufe() else "g:" + gruppe; if offen != "" and _platz_stufe(): offen = ""
	else: offen = ""; gruppe = ""
	teil = ""; _zeige_echt(); _seite(seite, war); raum.blick("ganz" if gruppe == "" else _blick_von(gruppe))
func _input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_accept") and _enter_los(): get_viewport().set_input_as_handled(); return
	if e is InputEventMouse:
		_maus = _maus or e is InputEventMouseButton or _enter_t <= 0; if e is InputEventMouseButton and e.pressed and raum and raum.einbau_laeuft(): raum.einbau_ende()
	elif (e is InputEventKey or e is InputEventJoypadButton) and e.is_pressed(): _maus = false
	if e.is_action("ui_accept"): _enter_t = 2 if e.is_pressed() else _enter_t; if not e.is_pressed(): set.call_deferred("_enter_t", 0)
	_lr.follow_focus = not _maus                                             # die Liste rollt nur fuer Tasten und Pad mit, nie unter der Maus weg
## Unten rechts steht "Kaufen [Enter]": Dann muss Enter das auch tun, egal wie das Teil gewaehlt wurde. Bis 0.2.2 ging es nach einem Mausklick oft nicht: Die Maus hatte im Vorbeifahren den Fokus auf etwas anderes gezogen,
## oder sie bewegte sich ein wenig, waehrend Enter gedrueckt war, und der Druck zaehlte als Klick, der nur waehlt. Wer mit den Pfeiltasten unterwegs ist, drueckt weiter genau das, worauf er steht
func _enter_los() -> bool:
	var f := get_viewport().gui_get_focus_owner(); if ui == null or ui.oberster() != self or ui.dialog_offen() or _szene_da() or f is LineEdit or not _tun_.is_visible_in_tree(): return false
	if not _maus and f != null: return false
	_maus = false; _tu_es(); return true
func fokus_start() -> Control: return _erste_zeile()
func _erste_zeile() -> Control:
	for c in _ll.get_children(): if c is Zeile and c.hier and c.focus_mode == FOCUS_ALL: return c
	var f := erster(_ll); return f if f else erster(_rv)

# ================================================================== Daten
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
static func _stat_schl(c: Dictionary) -> int: return hash([c.get("bike"), c.get("parts"), c.get("setup"), c.get("pannen")])
func _stat(c: Dictionary) -> Dictionary:
	var h := _stat_schl(c); if _stats.size() > 300: _stats.clear()
	if not _stats.has(h): _stats[h] = Dyno.stats(c)
	return _stats[h]
func _name(id := "") -> String: return str(Game.catalog.bikes.get(id if id != "" else _bike(), {}).get("name", "Moped"))
func _kurz(id := "") -> String: return _name(id).trim_prefix("Simson ").trim_prefix("Peugeot ").trim_prefix("Kawasaki ")
func _serienteil(s: String) -> String: return U.serienteil(s, _bike())
func _drin(s: String) -> String: return U.drin(_cfg(), s)
func _gruppe_von(s: String) -> String:
	if s == "ersatz": return "ersatz"
	for g: Dictionary in U.gruppen(_bike()): if s in g.slots: return g.id
	return ""
func _gruppe() -> Dictionary:
	for g: Dictionary in U.gruppen(_bike()): if g.id == gruppe: return g
	return {}
func _slots(id := "") -> Array:
	for g: Dictionary in U.gruppen(_bike()): if g.id == (id if id != "" else gruppe): return (g.slots as Array).filter(func(s: String) -> bool: return s != "design" and (s != "ritzel" or kunde != ""))
	return []
## Rabatt der Spaetschicht auf jedes Teil (nachts 8 % mehr)
func _rabatt() -> float: return snappedf(float(_spaet.rabatt()), .01) if kunde == "" and is_instance_valid(_spaet) and _spaet.has_method("rabatt") else 0.0
func _geld_da() -> int: var g := int(Game.state.get("money", 0)); return g + int(_order().get("rest", 0)) if kunde != "" else g
func _habe(id: String) -> bool:
	if kunde == "": return eco.besitzt(id, moped) or str(U.teil(id).get("slot", "")) == "ritzel"
	return id == _drin(U.teil(id).slot) or _im_lager(id)
func _im_lager(id: String) -> bool:                 ## gehoert dir und haengt nicht gerade an deinem eigenen Moped
	var b := _bike(); return (Game.state.get("owned", {}).get(b, {}) as Dictionary).has(id) and str((Game.state.bikes.get(b, {}) as Dictionary).get("parts", {}).get(U.teil(id).get("slot", ""), "")) != id
## Alles, was dir an diesem Moped gehoert, fuer den Nebenfaden: {id: true}
func _besitz() -> Dictionary:
	if _besitz_.is_empty(): for s: Dictionary in Game.catalog.get("slots", []): for id: String in U.passende(s.id, _bike()): if _habe(id): _besitz_[id] = true
	return _besitz_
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
## Moped, das noch nie gefahren wurde (frisch vom Haendler): Heft fuer Verschleiss, Pflege und Ersatzteile anlegen, sonst laesst sich dafuer nichts kaufen und nichts pflegen
func _heft() -> void:
	var c: Variant = Game.state.bikes.get(moped); if frei or not c is Dictionary or c.get("pannen") is Dictionary and c.pannen.has("ersatz"): return
	var v: Node = load("res://scripts/bike/verschleiss.gd").new(); v.process_mode = Node.PROCESS_MODE_DISABLED; v.stumm = true; add_child(v); if v.has_method("_binde"): v._binde(c)
	v.queue_free()
func _schaden_an() -> bool: return kunde == "" and str(_pan().modus()) != "aus"
func _defekte() -> Array: return _pan().defekte(moped) if _schaden_an() else []
static func _wt(k: Array, x: float) -> String: return (Stil.komma(x, k[3]) if k[3] > 0 else str(roundi(x))) + " " + k[2]
func _namen(ids: Array) -> Array: return ids.map(U.name_von)

# ================================================================== Takt
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05)
	if _mt > 0.0: _mt -= dt; if _mt <= 0.0: var t := Stil.zug(_text, .3); t.tween_property(_text, "modulate:a", 0.0, .3)
	if not _warte.is_empty(): var t0 := Time.get_ticks_usec(); while not _warte.is_empty() and Time.get_ticks_usec() - t0 < 5000: (_warte.pop_front() as Callable).call()
	if _ziel != null and _warte.is_empty():
		var z := _ziel; _ziel = null; if is_instance_valid(z) and z.is_visible_in_tree(): z.grab_focus(); _sichtbar.call_deferred(z)
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task): _gerechnet()
	if _rtask >= 0 and WorkerThreadPool.is_task_completed(_rtask): _rat_da()
	if raum and offen != "": raum.vorladen(_bike(), offen)
	if _vt > 0.0: _vt -= dt; if _vt <= 0.0: _vorschau_zeigen()
	if _lauf >= 0.0: _lauf_schritt(dt)
	if _pflegt >= 0.0: _pflege_schritt(dt)
	if not frei: _paket_takt(dt)
func ruhig() -> bool: return (raum == null or raum._vor == null) and _warte.is_empty() and _task < 0 and _vt <= 0.0 and _ziel == null          ## alles gebaut, gerechnet und gezeigt (fuer Pruefung und Bilder)
func _sichtbar(c: Control) -> void: if is_instance_valid(c) and c.is_inside_tree() and _lr.is_ancestor_of(c) and not _maus: _lr.ensure_control_visible(c)
func _melde(t: String, ton := "") -> void: _text.text = _wort(t); _text.modulate.a = 1.0; _mt = 4.5; if ton != "": Stil.ton(ton)
func _kann() -> bool:
	if frei: _melde("Starte zuerst ein Spiel. Dann gehört dir das Moped.", "ui_fehler"); return false
	return true
func _geaendert() -> void: Game.save(); if moped == str(Game.state.current) and kunde == "": Events.bike_config_changed.emit()
func _wechsel(i: int) -> void: klicks += 1; teil = ""; _vor.clear(); _lauf_ende(); _zeige_echt(); _seite(_seiten[i])
func _alles_neu() -> void: _stats.clear(); _besitz_.clear(); _pannen = null; teil = ""; _raum_neu(); _seite(seite, _zuletzt)
## Vorschau weg: erst im naechsten freien Bild, damit der Klick selbst sofort da ist
func _zeige_echt() -> void: if raum and _vorschau != "": _vt = .04
func _raum_neu() -> void:
	if kunde == "" and not frei: _pan().umgebaut(moped)
	_vorschau = ""; if raum: raum.moped(_bike(), _cfg_vor())
const BLICK := {motor = "motor", auspuff = "auspuff", getriebe = "kette", raeder = "vorderrad", bremsen = "bremsen", fahrwerk = "gabel", haltung = "lenker", aussehen = "licht", akku = "motor", controller = "motor"}
## Beim Auto (Opel Rocks) heisst alles etwas anders: "Moped" wird "Auto", eigene Lackflaechen und Kameraorte (umbau_auto.gd)
func _wagen() -> bool: return U.Fahrzeug.auto(_bike())
func _wort(t: String) -> String: return U.Fahrzeug.text(t, _bike())
func _flaechen() -> Array: return U.Wagen.FLAECHEN if _wagen() else BEREICHE
func _blick_von(g: String) -> String: return U.Wagen.blick(g) if _wagen() else BLICK.get(g, "ganz")

# ================================================================== Linke Spalte
func _add(z: Zeile, k: String, tu: Callable) -> Zeile: z.schluessel = k; z.pressed.connect(tu); _ll.add_child(z); return z
func _finde(k: String) -> Control:
	for v: Node in [_ll, _rv, _t_zeilen]: for c in v.get_children(): if c.get("schluessel") is String and c.schluessel == k: return c
	return null
func _kopf_links(t: String, u := "") -> void: u = _wort(u); _titel.text = t; _titel.add_theme_font_size_override("font_size", Z.passend(t, Stil.titel(), 56, SPALTE - 64 - 110 * Stil.SCHRAEGE - 26, 32)); _unter.text = u
## Seite (neu) zeigen. merke = Zeile, auf der man danach steht ("g:motor", "s:vergaser", "t:ver_19")
## Reiter, die es gerade gibt: In einer Runde, in der nichts kaputtgeht, faellt "Pflege" weg
func _meine_seiten() -> Array: return SEITEN if _schaden_an() else SEITEN.filter(func(n: String) -> bool: return n != "Pflege")
func _regeln_neu() -> void:
	if kunde != "" or _seiten == _meine_seiten(): return
	_seiten = _meine_seiten(); _reiter.namen = _seiten; if not seite in _seiten: seite = "Werkstatt"; gruppe = ""; offen = ""
	_reiter.i = _seiten.find(seite); _reiter._b = 0.0; _reiter.neu(); _seite(seite)
func _seite(n: String, merke := "") -> void:
	seite = n; _kurve = null; _warte.clear(); _ziel = null; B.leeren(_ll); _lr.scroll_vertical = 0; _haupt = Callable(); _pflegt = -1.0
	if n != "Laden": _such.visible = false; _filter.visible = false
	match n:
		"Werkstatt", "Laden": _bauteile()
		"Pflege": _pflege()
		"Prüfstand": _pruefstand()
		"Kunden": _kunden()
		"Auftrag": _auftrag()
	_ordne(); var f := _finde(merke) if merke != "" else null; if f == null: f = _erste_zeile()
	_ziel = f
func _bauteile() -> void:
	if gruppe == "korb" and (seite != "Laden" or _korb().is_empty()): gruppe = ""
	var g := _gruppe(); if not gruppe in ["ersatz", "korb"] and g.is_empty(): gruppe = ""; offen = ""
	if gruppe != "" and offen == "" and not _platz_stufe(): var l := _slots(); offen = l[0] if not l.is_empty() else ""
	_such.visible = seite == "Laden"; _filter.visible = _such.visible
	if suche != "": _treffer(); return
	if gruppe == "": _baugruppen()
	elif gruppe == "ersatz": _ersatz()
	elif gruppe == "korb": _korb_seite()
	elif gruppe == "lack" and offen != "design": _lack()
	elif gruppe == "profi": _profi()
	elif offen == "klein": _kleinteile()
	elif offen == "": _plaetze()
	else: _teile(offen)
## Hat die Gruppe mehrere Plaetze? Sonst gibt es die mittlere Stufe nicht
func _platz_stufe() -> bool: return gruppe in ["lack", "ersatz", "korb"] or _slots().size() > 1 or gruppe == "aussehen"
# ------------------------------------------------------------------ Stufe 1: Baugruppen
func _baugruppen() -> void:
	var st := _stat(_cfg()); var bau: Array = Satz.baustelle(_cfg()) if kunde == "" and not frei else []; _kopf_links("Laden" if seite == "Laden" else _kurz(), "Fährt noch nicht" if not bau.is_empty() and seite != "Laden" else "%s PS, %d km/h Spitze" % [Stil.komma(st.ps), roundi(st.vmax)] if seite != "Laden" else "Alles hier passt an dein Moped (%s)." % _kurz()); _tafel_aus()
	if not bau.is_empty(): _bau_zeile(bau)
	if seite == "Werkstatt": _paketzeilen()
	if kunde == "" and not frei and bau.is_empty(): _rat_zeile()
	if seite == "Laden" and not _korb().is_empty(): var kz := _add(Zeile.new("Warenkorb", _teile_wort(_korb().size()), "", 34, 52), "g:korb", _gruppe_an.bind("korb")); kz.rechts = Stil.geld(int(_holen(_korb()).summe)); kz.custom_minimum_size.y = 84
	if seite == "Laden" and kunde == "": _nachtangebote()
	var kaputt := {}; for d: Dictionary in _defekte(): kaputt[d.slot] = true
	var weg := {}; for q: Dictionary in bau: weg[q.slot] = true
	for g: Dictionary in U.gruppen(_bike()):
		if g.id == "profi" and (kunde != "" or seite == "Laden") or seite == "Laden" and g.id != "lack" and _slots(g.id).all(func(s: String) -> bool: return _ware(s).is_empty()) or seite == "Laden" and g.id == "lack" and _ware("design").is_empty(): continue
		var z := _add(Zeile.new(g.name if not (seite == "Laden" and g.id == "lack") else "Aufkleber und Muster", "", "", 34, 52), "g:" + g.id, _gruppe_an.bind(g.id)); if g.slots.any(func(s: String) -> bool: return kaputt.has(s)): z.rechts = "kaputt"; z.rot = true
		if g.slots.any(func(s: String) -> bool: return weg.has(s)): z.rechts = "fehlt noch"; z.rot = true
	if not bau.is_empty(): _bau_info()
	if seite == "Laden" and kunde == "" and _schaden_an(): _add(Zeile.new("Pflege und Ersatzteile", "", "", 34, 52), "g:ersatz", _gruppe_an.bind("ersatz"))
	if kunde == "" and seite == "Werkstatt":
		var n: int = Game.state.bikes.size(); if n > 1: _add(Zeile.new("Anderes Fahrzeug" if (Game.state.bikes as Dictionary).keys().any(func(i: String) -> bool: return U.Fahrzeug.auto(i)) else "Anderes Moped", "", "%d von %d" % [(Game.state.bikes as Dictionary).keys().find(moped) + 1, n], 26, 46), "moped", _naechstes)
		if moped != str(Game.state.current): _add(Zeile.new("Damit fahren", "", "", 26, 46), "fahren", _damit_fahren)
func _gruppe_an(id: String) -> void:
	klicks += 1; gruppe = id; offen = ""; teil = ""; _mischen = false; _suche_weg(); if not _vor.is_empty(): _vor.clear(); _raum_neu()
	_zeige_echt(); if seite == "Laden" and id == "lack": offen = "design"
	raum.blick(_blick_von(id)); _seite(seite)
func _naechstes() -> void:
	var l: Array = (Game.state.bikes as Dictionary).keys(); moped = l[(l.find(moped) + 1) % l.size()]; _vor.clear(); teil = ""; _besitz_.clear(); U.bereit(moped); _raum_neu(); raum.blick("ganz"); _seite(seite, "moped")
func _damit_fahren() -> void: if eco.wechseln(moped): _pannen = null; _seite(seite); _melde("%s steht bereit." % _name(), "ui_erfolg")
# ------------------------------------------------------------------ Stufe 2: Plaetze einer Baugruppe
func _plaetze() -> void:
	var g := _gruppe(); _kopf_links(g.name, g.text + "."); _tafel_aus(); var kaputt := {}; for d: Dictionary in _defekte(): kaputt[d.slot] = true
	var weg := {}; if kunde == "" and not frei: for q: Dictionary in Satz.baustelle(_cfg()): weg[q.slot] = q
	for s: String in _slots():
		var da := _drin(s); var satz := ("Drin: " + U.name_von(da)) if da != "" and not da.ends_with("_ohne") else "Nichts dran"
		if seite == "Laden":
			var w := _ware(s); if w.is_empty(): continue
			satz = "%d Teile, ab %s" % [w.size(), Stil.geld(w.map(func(i: String) -> int: return _preis_von(i)).min())] if w.size() > 1 else "Ein Teil, %s" % Stil.geld(_preis_von(w[0]))
		var z := _add(Zeile.new(U.platz_name(s, _bike()), satz, "", 32), "s:" + s, _platz_an.bind(s)); if kaputt.has(s): z.rechts = "kaputt"; z.rot = true
		if weg.has(s): z.unter = "Es fehlt: " + str(weg[s].name); z.rechts = ""; z.rot = true
	if gruppe == "motor" and kunde == "" and not frei and seite == "Werkstatt" and not U.motor_original(_cfg()): _wahl(Zeile.new("Zurück auf Original", "Der alte Motor kommt wieder rein", "", 28), "original", _original_info)
	if gruppe == "aussehen" and kunde == "" and seite == "Werkstatt" and not U.klein(_cfg()).is_empty(): _add(Zeile.new("Alles an oder ab", "Blinker, Spiegel, Kennzeichen", "", 32), "s:klein", _platz_an.bind("klein"))
func _platz_an(s: String) -> void:
	klicks += 1; teil = ""; _zeige_echt(); offen = s; if gruppe != "lack" and s != "klein": raum.blick(s)
	_seite(seite)
# ------------------------------------------------------------------ Stufe 3: Teile an einem Platz
## Alle Sorten fuer einen Platz. Kolben, Kopf und Welle in der Groesse, die zu deinem Zylinder passt, dazu die fuer Zylinder, die du gerade anschaust oder die schon im Regal liegen
func _karten(s: String) -> Array:
	var l := U.karten(s, _bike(), _cfg()); if not s in Satz.PLATZ.values(): return l
	for z: String in U.passende("zylinder", _bike()):
		if z == _drin("zylinder") or not (z == _fuer_z or _im_lager(z)): continue
		for id: String in U.karten(s, _bike(), {bike = _bike(), parts = {zylinder = z}}): if not id in l and Satz.passt(id, {bike = _bike(), parts = {zylinder = z}}): l.append(id)
	return l
## Was es im Laden fuer diesen Platz gibt: alles, was passt und Geld kostet, gefiltert
func _ware(s: String) -> Array:
	return _karten(s).filter(func(id: String) -> bool: return int(U.teil(id).get("price", 0)) > 0 and s != "ritzel" and _durch(id))
func _durch(id: String) -> bool:
	if filter.get("geld", false) and _preis_von(id) > _geld_da(): return false
	if filter.get("erlaubt", false) and U.recht(id, _bike()).stufe == "nie": return false
	if filter.get("passt", false) and (not U.braucht(_cfg(), id, _habe).is_empty() or U.lager(id) <= 0): return false
	return true
func _preis_von(id: String) -> int: return roundi(float(U.teil(id).get("price", 0)) * (1.0 - _rabatt())) if kunde == "" else _kundenpreis(id)
func _teile(s: String) -> void:
	var da := _drin(s); _kopf_links(U.platz_name(s, _bike()) if s != "design" else "Folie" if _wagen() else "Muster", U.hilfe(s, _bike())); var l: Array
	if seite == "Laden": l = _ware(s)
	else: l = _karten(s).filter(func(id: String) -> bool: return id == da or _habe(id)); if da != "" and not da in l and not U.teil(da).is_empty(): l.append(da)
	for id: String in l: _teilzeile(id)
	if seite == "Werkstatt":
		var n := _karten(s).filter(func(id: String) -> bool: return not _habe(id) and int(U.teil(id).get("price", 0)) > 0).size()
		if n > 0: _add(Zeile.new("Im Laden", "%d weitere Teile, die passen" % n if n > 1 else "Ein weiteres Teil, das passt", "", 28), "laden", _in_laden.bind(s))
	if l.is_empty(): _tafel_aus(); _t_leer("Gerade nichts dabei. Nimm einen Filter weg." if seite == "Laden" and not filter.values().all(func(b: Variant) -> bool: return not b) else "Hier gibt es gerade nichts.")
func _t_leer(t: String) -> void: var n := Stil.label(_wort(t), "satz", Stil.TEXT2, true); var m := B.rand(64, 12, 130, 0); m.add_child(n); _ll.add_child(m)
func _in_laden(s: String) -> void: klicks += 1; offen = s; teil = ""; _zeige_echt(); _reiter.setze(_seiten.find("Laden"), false); _seite("Laden")
func _teilzeile(id: String) -> void:
	var p := U.teil(id); var da: bool = _drin(p.slot) == id; var hab := _habe(id); var z := Zeile.new(p.name, "", "", 30); z.folgt_maus = false; z.hier = id == teil; _zeile_text(z, id, da, hab)
	z.custom_minimum_size.y = 72; z.dran.connect(_waehle.bind(id)); _add(z, "t:" + id, _geklickt.bind(id))
func _zeile_text(z: Zeile, id: String, da: bool, hab: bool) -> void:
	z.matt = false; z.rot = false
	var heil := kunde != "" or frei or not _schaden_an(); if da: z.rot = not heil and _defekte().any(func(d: Dictionary) -> bool: return d.slot == p_slot(id)); z.unter = "Drin, kaputt" if z.rot else "Drin"
	elif hab and not heil and not _pan().regal_schaden(moped, id).is_empty(): z.unter = "Kaputt, liegt im Regal"; z.rot = true
	elif hab: z.unter = "Liegt im Regal" if int(U.teil(id).get("price", 0)) > 0 and seite == "Werkstatt" else "Gehört dir" if seite == "Laden" else "Ab Werk"
	elif seite == "Laden" and kunde == "" and U.lager(id) <= 0:
		var e: Dictionary = Best.hol().fuer("teil", moped, id); z.unter = "%s, nur bestellen" % Stil.geld(_preis_von(id)) if e.is_empty() else "Paket ist da" if e.da else Best.hol().rest_wort(e); z.matt = e.is_empty() and _preis_von(id) > _geld_da(); if not e.is_empty(): z.set_meta("paket", e.nr)
	else: z.unter = Stil.geld(_preis_von(id)); z.matt = _preis_von(id) > _geld_da()
	z.queue_redraw()
## Maus: der erste Klick waehlt, gekauft wird unten rechts. Tastatur und Pad: die Zeile ist schon gewaehlt, Enter heisst "mach es"
func _geklickt(id: String) -> void:
	if _maus: klicks += 1; _waehle(id)
	else: _tu_es()
# ------------------------------------------------------------------ Suchen und Filtern (Laden)
func _suche_weg() -> void: suche = ""; if _such and _such.text != "": _such.text = ""
func _suche(t: String) -> void:
	var neu := t.strip_edges().to_lower(); if neu == suche: return
	suche = neu; teil = ""; _zeige_echt(); var tippt := _such.has_focus(); _seite("Laden"); if tippt: _ziel = null
func _filter_an(k: String, w: Wort) -> void: filter[k] = not filter.get(k, false); w.an = filter[k]; teil = ""; _zeige_echt(); _seite("Laden"); _ziel = w
## Suchtreffer aus allen Baugruppen: Name, Platz und Beschreibung zaehlen
func _treffer() -> void:
	_kopf_links("Laden", ""); var worte := suche.split(" ", false); var l := []
	for g: Dictionary in U.gruppen(_bike()):
		for s: String in g.slots:
			for id: String in _ware(s):
				var heu := ("%s %s %s %s" % [U.name_von(id), U.slot_name(s), g.name, U.satz(id)]).to_lower(); var ok := true; for w in worte: if not w in heu: ok = false
				if ok: l.append([0 if U.name_von(id).to_lower().contains(worte[0]) else 1, id])
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); if l.is_empty(): _tafel_aus(); _t_leer("Dafür gibt es an deinem Moped kein Teil."); return
	_unter.text = "%d Treffer" % l.size() if l.size() > 1 else "Ein Treffer"
	for i in l.size():
		if i < 7: _teilzeile(l[i][1])
		else: _warte.append(_teilzeile.bind(l[i][1]))

# ================================================================== Rechte Tafel
func _tafel_aus() -> void: _tafel.visible = false; _tv.visible = false; _tu.visible = false; _haupt = Callable(); teil = ""
## Tafel beschriften. breit = Textbreite; balken = die vier Vergleichsbalken zeigen
func _tafel_an(t: String, satz_: String, balken := false, breit := TAFEL) -> void:
	satz_ = _wort(satz_); var neu := not _tafel.visible; if breit != _tb_breit: _tb_breit = breit; neu = true
	_tafel.visible = true; _tv.visible = true; _tu.visible = true; _t_name.text = t; _t_name.add_theme_font_size_override("font_size", Z.passend(t, Stil.titel(), 40, breit * (1.0 if t.length() < 18 else 1.7), 28)); _t_satz.text = satz_; _t_satz.visible = satz_ != ""; _t_balken.visible = balken; B.leeren(_t_zeilen); B.leeren(_rv); _rr.scroll_vertical = 0; _tun("")
	if neu: _ordne()
func _tun(wort: String, tu := Callable(), preis := "", an := true) -> void:
	_tun_.visible = wort != ""; _tun_.titel = wort; _tun_.disabled = not an; _tun_.queue_redraw(); _haupt = tu if an else Callable(); _t_preis.text = preis; _t_preis.visible = preis != ""; _t_preis.add_theme_font_size_override("font_size", Z.passend(preis, Stil.titel(), 56, _tb_breit + 120.0 - Z.breite(wort, Stil.liste(), 44) - 130.0, 34)); _t_preis.add_theme_color_override("font_color", Stil.TEXT if an else Stil.TEXT3)
func _tu_es() -> void:
	if Time.get_ticks_msec() < _sperre: return
	if _haupt.is_valid(): _haupt.call()
	elif seite == "Laden" and teil != "" and not _habe(teil): Stil.ton("ui_fehler")
## Ein Satz auf der Tafel. art: "" ruhig, "schlecht" rot, "wichtig" hell
func _satz(t: String, art := "", ziel: Node = null) -> Label:
	var l := Stil.label(_wort(t), "satz", Stil.schlecht() if art == "schlecht" else Stil.TEXT if art == "wichtig" else Stil.TEXT2, true); l.add_theme_font_size_override("font_size", 25); l.custom_minimum_size.x = _tb_breit - (12.0 if ziel == _rv else 0.0); (ziel if ziel else _t_zeilen).add_child(l); return l
func _knopf(ziel: Node, t: String, art: String, tu: Callable, preis := "") -> B.Knopf: var k := B.Knopf.new(t, art); k.preis = preis; k.messen(); k.size_flags_horizontal = SIZE_SHRINK_BEGIN; k.pressed.connect(tu); ziel.add_child(k); return k

# ------------------------------------------------------------------ Ein Teil ist gewaehlt
func _waehle(id: String) -> void:
	if teil == id and _tafel.visible: return
	var s := str(U.teil(id).slot); if teil != "" and str(U.teil(teil).get("slot", "")) != s or suche != "" and teil == "": raum.blick(s)
	teil = id; _zuletzt = "t:" + id; for c in _ll.get_children(): if c is Zeile and c.hier != (c.schluessel == "t:" + id): c.hier = not c.hier
	_teil_tafel(id); _vt = .16
static func p_slot(id: String) -> String: return str(U.teil(id).get("slot", ""))
## Das eingebaute Teil ist kaputt: hier steht dieselbe Tafel wie auf der Seite Pflege, mit Bestellen, Auspacken oder Anbauen
func _kaputt_tafel(id: String) -> bool:
	var s := p_slot(id); if kunde != "" or frei or _drin(s) != id or not _schaden_an() or not _defekte().any(func(d: Dictionary) -> bool: return d.slot == s): return false
	for t: Dictionary in _pan().teile(moped): if t.slot == s: _rep_info(t); return true
	return false
func _zur_pflege(s: String) -> void: klicks += 1; _reiter.setze(_seiten.find("Pflege"), false); _seite("Pflege", "z:" + s)
## Nach Bestellen, Auspacken, Anbauen wieder dort landen, wo man war
func _wieder(s: String) -> void: teil = ""; _seite(seite, _merk(s))          # teil leer: sonst bliebe die alte Tafel stehen
func _merk(s: String) -> String: return "z:" + s if seite == "Pflege" or _drin(s) == "" else "t:" + _drin(s)
func _teil_tafel(id: String) -> void:
	if _kaputt_tafel(id): return
	var p := U.teil(id); var s := str(p.slot); _tafel_an(p.name, U.satz(id), U.ist_leistung(s) or s == "akku"); var ist := _fertig.get(_schl(id), {}) as Dictionary
	if ist.is_empty(): _rechne_an(id)
	_teil_werte(id, ist); _teil_worte(id, ist)
static func _bw(n: String, s: Dictionary) -> Array:                    ## [0..1 fuer den Balken, Zahl, Einheit]
	match n:
		"Spitze": return [clampf(float(s.vmax) / 160.0, .03, 1.0), str(roundi(s.vmax)), " km/h"]
		"Beschleunigung": return [clampf(1.0 - (float(s.t50) - 2.0) / 14.0, .03, 1.0), Stil.komma(s.t50) if float(s.t50) < 59.0 else "über 60", " s"]
	return [clampf((24.0 - float(s.bremsweg50)) / 15.0, .04, 1.0), Stil.komma(s.bremsweg50), " m"]
func _teil_werte(id: String, ist: Dictionary) -> void:
	if not _t_balken.visible: return
	var a := _stat(_cfg()); var n: Dictionary = ist.b if ist.has("b") else a
	for i in 3: var x := _bw(BALKEN[i], a); var y := _bw(BALKEN[i], n); _tb[i].setze(x[0], y[0], x[1] + (x[2] if x[1] == y[1] else ""), y[1] + y[2] if x[1] != y[1] else "")
	var ver: GDScript = load("res://scripts/bike/verschleiss.gd"); var da := _drin(U.teil(id).slot); var h0: float = ver.haltbarkeit(da) if da != "" else 1.0; var h1: float = ver.haltbarkeit(id); var k0: int = ver.haelt_km(da) if da != "" else 0; var k1: int = ver.haelt_km(id)
	var platz := str(U.teil(id).slot); _tb[3].titel = "Kolben hält" if platz == "zylinder" else "Haltbarkeit"
	if platz in ["kolben", "zylinder"]:                                    # wie lange der Kolben haelt, haengt an der Leistung aus jedem Kubik, nicht nur am Teil
		if platz == "zylinder": var kol := _drin("kolben"); h0 = ver.haltbarkeit(kol) if kol != "" else 1.0; h1 = h0; k0 = ver.haelt_km(kol) if kol != "" else 0; k1 = k0
		var vier: bool = Dyno.Motor.params(_cfg()).antrieb == "viertakt"; var l0: float = ver.last(a.ps, a.ccm, vier); var l1: float = ver.last(n.ps, n.ccm, vier); h0 *= l0; h1 *= l1; k0 = roundi(k0 * l0 / 10.0) * 10; k1 = roundi(k1 * l1 / 10.0) * 10
	_tb[3].visible = k1 > 0; if k1 > 0: _tb[3].setze(clampf(sqrt(h0) / 1.9, .03, 1.0), clampf(sqrt(h1) / 1.9, .03, 1.0), "%s km" % Stil.tausender(k0) if k0 == k1 else Stil.tausender(k0), "%s km" % Stil.tausender(k1) if k0 != k1 else "")
## Hoechstens drei Saetze und EIN Knopf: erlaubt?, was fehlt oder warum es nichts bringt, was dazu passt
func _teil_worte(id: String, ist: Dictionary) -> void:
	B.leeren(_t_zeilen); var p := U.teil(id); var s := str(p.slot); var c := _cfg(); var da := U.drin(c, s) == id; var hab := _habe(id); var geld := _geld_da(); var preis := _preis_von(id); var laden := seite == "Laden"; var re := U.recht(id, _bike()); var n := 0
	_t_zeilen.add_child(B.luft(0, 4)); if kunde == "" and (U.ist_leistung(s) or re.stufe != "frei"): _satz({frei = "Auf der Straße erlaubt.", pflicht = "Auf der Straße erlaubt, wenn du es im Rathaus eintragen lässt.", nie = "Auf der Straße verboten."}[re.stufe], "schlecht" if re.stufe == "nie" else "")
	if da and _schaden_an():
		var z := _zustand(s); if z < .8: _satz("Zustand %d %%. %s" % [roundi(z * 100), "Hält nicht mehr lange." if z < .5 else "Etwas müde."], "schlecht" if z < .5 else ""); if z < .5: _knopf(_t_zeilen, "Neues besorgen", "normal", _zur_pflege.bind(s))
	if hab and not da and kunde == "" and _schaden_an(): var rs: Dictionary = _pan().regal_schaden(moped, id); if not rs.is_empty(): _satz("Das Teil ist kaputt: %s. Es bleibt auch eingebaut kaputt, bis du es reparierst." % rs.name, "schlecht")
	var braucht := U.braucht(c, id, _habe) if not da else []; var nicht: Dictionary = ist.get("nicht", {}); var plan := _plan_rest(id) if kunde == "" else []; var doch: bool = not nicht.is_empty() and not nicht.get("gut", false) and plan.is_empty()
	if not da and Satz.dabei(id) != "": _satz(Satz.dabei(id))
	if not braucht.is_empty() and kunde != "": _satz("Wird gleich mit eingebaut: %s." % U.und(braucht.map(_mit_preis)))
	elif not braucht.is_empty():
		_satz("Dazu brauchst du noch: %s." % U.und(braucht.map(_mit_preis)), "wichtig"); var k := _knopf(_t_zeilen, "Zeig mir: " + U.slot_name(U.teil(braucht[0]).slot), "normal", _zum_teil.bind(braucht[0])); k.set_meta("zeig", braucht[0]); n += 2; if doch: _satz(nicht.satz, "schlecht")
	elif not plan.is_empty():                                                    # gehoert zum Rat: nur zusammen mit den anderen Teilen
		var offen_ := _zum_kaufen(plan); var namen := U.und(offen_.map(U.name_kurz)) if offen_.size() < 4 else "%s, %s und %d mehr" % [U.name_kurz(offen_[0]), U.name_kurz(offen_[1]), offen_.size() - 2]; var liegt := offen_.all(_habe); n += 1
		if offen_.is_empty(): _satz(("Stell jetzt noch die Übersetzung um, das kostet nichts. " if da else "Die Übersetzung wird gleich mit umgestellt, das kostet nichts. ") + _plan.satz, "wichtig")
		else: _satz(("Jetzt fehlt noch: %s. %s" if da else "Wird zusammen eingebaut mit: %s. %s" if liegt and hab else "Gehört zusammen mit: %s. %s") % [namen, _plan.satz], "wichtig")
		if not liegt: offen_ = offen_.filter(func(i: String) -> bool: return not _habe(i))
		if not offen_.is_empty() and (da or not liegt): var k := _knopf(_t_zeilen, "Zeig mir: " + U.name_kurz(offen_[0]), "normal", _zum_teil.bind(offen_[0])); k.set_meta("zeig", offen_[0])
	elif not da:
		var mit: Array = U.kette(c, [id], _habe).filter(func(i: String) -> bool: return i != id); if not mit.is_empty(): _satz("Wird gleich mit eingebaut: %s." % U.und(_namen(mit))); n += 1
		var rat: Array = ist.get("rat", [])
		if not nicht.is_empty():
			_satz(nicht.satz, "schlecht" if doch else ""); n += 1; if nicht.teil != "" and kunde == "": var k := _knopf(_t_zeilen, "Zeig mir: " + U.name_von(nicht.teil), "normal", _zum_teil.bind(nicht.teil)); k.set_meta("zeig", nicht.teil)
		elif not rat.is_empty() and kunde == "" and n < 2 and (hab or U.lager(id) > 0 and preis <= geld): _satz("Dazu passt gut: %s." % U.und(_namen(rat.slice(0, 2)))); n += 1; var k := _knopf(_t_zeilen, "Zeig mir: " + U.slot_name(U.teil(rat[0]).slot), "normal", _zum_teil.bind(rat[0])); k.set_meta("zeig", rat[0])
		if n < 2: var weg: Array = ist.get("faellt", []); if not weg.is_empty(): _satz("Dafür kommt ab: %s." % U.und(_namen(weg)))
	# --- der eine Knopf
	if frei: _tun(""); _satz("Starte zuerst ein Spiel, dann kannst du umbauen."); return
	if da:
		var ohne := U.ohne(s, _bike()); if ohne != "" and ohne != id and (kunde == "" or _kann_ab(s, ohne)): _tun("Abnehmen", _anbauen.bind([ohne], id), "Drin")
		else: _tun("", Callable(), "Drin"); _tu.visible = true
	elif not braucht.is_empty() and kunde == "": _dazu(id, braucht, hab, doch)
	elif kunde != "": _tun("Einbauen", _kunde_anbauen.bind([id], id), Stil.geld(_preis(U.kette(c, [id], _habe))), _preis(U.kette(c, [id], _habe)) <= geld)
	elif hab: _tun("Einbauen", _anbauen.bind([id], id), "Gehört dir")
	elif U.lager(id) <= 0: _teil_bestellen(id)
	elif preis > geld: _satz("Dir fehlen %s." % Stil.geld(preis - geld), "schlecht"); _tun("Kaufen", _kaufen.bind(id), Stil.geld(preis), false)
	elif not laden: _tun("Im Laden", _in_laden.bind(s), Stil.geld(preis))
	else: _tun("Doch kaufen" if doch else "Kaufen", _kaufen.bind(id), Stil.geld(preis))
	if laden and kunde == "" and not da and not hab and Best.hol().fuer("teil", moped, id).is_empty():
		if id in _korb(): _knopf(_t_zeilen, "Aus dem Warenkorb", "normal", _aus_korb.bind(id))
		else: _knopf(_t_zeilen, "In den Warenkorb", "normal", _in_korb.bind(id)).set_meta("korb", id)
## Warenkorb (0.2.3): im Laden alles sammeln und dann auf einmal holen. Was da ist, gibt es sofort, der Rest kommt zusammen in einem Paket mit einem Versand. Je Moped einer, liegt im Spielstand
func _korb() -> Array:
	if kunde != "" or frei: return []
	var k: Variant = Game.state.get("korb"); var l: Variant = (k as Dictionary).get(moped) if k is Dictionary else null
	return (l as Array).filter(func(i: Variant) -> bool: return i is String and i in U.passende(p_slot(i), moped) and not _habe(i) and Best.hol().fuer("teil", moped, i).is_empty()) if l is Array else []
func _korb_setzen(l: Array) -> void:
	if not Game.state.get("korb") is Dictionary: Game.state.korb = {}
	Game.state.korb[moped] = l; Game.save()
static func _teile_wort(n: int) -> String: return "Ein Teil" if n == 1 else "%d Teile" % n
## Kommt mit allem in den Korb, was es braucht, damit es laeuft (Kolben, Kopf, Welle ...)
func _in_korb(id: String) -> void:
	klicks += 1; if not _kann(): return
	var l := _korb(); var neu := ([id] + U.braucht(_cfg(), id, func(i: String) -> bool: return _habe(i) or i in l or not Best.hol().fuer("teil", moped, i).is_empty())).filter(func(i: String) -> bool: return not i in l)
	_korb_setzen(l + neu); _wieder_teil(id); Stil.ton("ratsche"); _melde("Im Warenkorb%s. Zusammen %s." % ["" if neu.size() < 2 else ", dazu " + U.und(_namen(neu.slice(1))), Stil.geld(int(_holen(_korb()).summe))])
func _aus_korb(id: String, merke := "") -> void:
	klicks += 1; var l := _korb(); l.erase(id); var hab := func(i: String) -> bool: return _habe(i)
	var mit: Array = U.braucht(_cfg(), id, hab); var noch := []; for q: String in l: if not q in mit: noch.append_array(U.braucht(_cfg(), q, hab))
	for i: String in mit: if not i in noch: l.erase(i)                 # was nur fuer dieses Teil dabei war, geht mit raus
	_korb_setzen(l); if merke != "": _seite(seite, merke)
	else: _wieder_teil(id)
	_melde("Nicht mehr im Warenkorb.")
func _wieder_teil(id: String) -> void: teil = ""; _waehle(id)
func _korb_seite() -> void:
	var l := _korb(); var h := _holen(l); _kopf_links("Warenkorb", "Für deine %s. Alles zusammen %s." % [_kurz(), Stil.geld(int(h.summe))]); _tafel_aus()
	_wahl(Zeile.new("Alles auf einmal holen", _teile_wort(l.size()), "", 34, 52), "korb", _korb_info).custom_minimum_size.y = 84
	for id: String in l: var z := _wahl(Zeile.new(U.name_von(id), Stil.geld(_preis_von(id)) + (", liegt im Laden" if U.lager(id) > 0 else ", kommt als Paket"), "", 28), "k:" + id, _korb_teil.bind(id)); z.custom_minimum_size.y = 72
	_add(Zeile.new("Warenkorb leeren", "", "", 26, 46), "leeren", func() -> void: klicks += 1; _korb_setzen([]); gruppe = ""; _seite("Laden"); _melde("Der Warenkorb ist leer."))
func _korb_info() -> void:
	var l := _korb(); if l.is_empty(): return
	var h := _holen(l); raum.blick("ganz"); _tafel_an("Alles auf einmal", U.und(_namen(l)) + "." if l.size() < 5 else "%s und %d mehr." % [", ".join(_namen(l.slice(0, 3))), l.size() - 3]); _t_zeilen.add_child(B.luft(0, 4))
	var fehlt := []; for id: String in l:
		for i: String in U.braucht(_cfg(), id, func(q: String) -> bool: return _habe(q) or q in l or not Best.hol().fuer("teil", moped, q).is_empty()): if not i in fehlt: fehlt.append(i)
	if not fehlt.is_empty(): _satz("Damit alles läuft, fehlt noch: %s." % U.und(fehlt.map(_mit_preis)), "wichtig"); _knopf(_t_zeilen, "Dazulegen", "normal", func() -> void: klicks += 1; _korb_setzen(_korb() + fehlt); _seite("Laden", "korb"))
	if not h.kauf.is_empty() and not h.best.is_empty(): _satz("Sofort dabei: %s." % U.und(_namen(h.kauf)) if h.kauf.size() < 4 else "%d Teile bekommst du sofort." % h.kauf.size())
	_holen_knopf(h, l, "", "Alles holen")
func _korb_teil(id: String) -> void:
	raum.blick(p_slot(id)); _tafel_an(U.name_von(id), U.satz(id)); _t_zeilen.add_child(B.luft(0, 4)); _satz("Liegt im Laden, bekommst du sofort." if U.lager(id) > 0 else "Kommt in rund 5 Minuten als Paket.")
	_knopf(_t_zeilen, "Genau ansehen", "normal", _zum_teil.bind(id)); _tun("Herausnehmen", _aus_korb.bind(id, "korb"), Stil.geld(_preis_von(id)))
## Der Laden hat es heute nicht: bestellen (voller Preis und Versand), abbestellen oder auspacken
func _teil_bestellen(id: String) -> void:
	var b: Node = Best.hol(); var e: Dictionary = b.fuer("teil", moped, id); if not e.is_empty():
		if e.da: _satz("Dein Paket ist da.", "wichtig"); _tun("Auspacken", _auspacken.bind(e.nr)); return
		_satz("Ist unterwegs. %s." % b.rest_wort(e), "wichtig").set_meta("paket", e.nr); _knopf(_t_zeilen, "Abbestellen", "normal", _abbestelle.bind(e.nr, "t:" + id)); _tun(""); return
	var a: Dictionary = b.angebot({art = "teil", moped = moped, id = id}); _satz("Heute nicht im Laden. Bestellt ist es in rund 5 Minuten da, %d € Versand sind dabei." % a.versand); if a.grund != "": _satz(a.grund, "schlecht")
	_tun("Bestellen", _bestelle.bind({art = "teil", moped = moped, id = id}, "t:" + id), Stil.geld(a.summe), a.ok)
# ------------------------------------------------------------------ Motorteile einzeln (0.2.3): was noch dazu gehoert, alles zusammen holen, unfertiges Moped, zurueck auf Original
func _mit_preis(id: String) -> String: return "%s (%s)" % [U.name_von(id), Stil.geld(_preis_von(id)).replace(" ", "\u00a0")]
## Was von ids noch nicht dir gehoert: im Laden, zu bestellen, unterwegs oder als Paket da. summe = alles zusammen mit einem Versand
func _holen(ids: Array) -> Dictionary:
	var b: Node = Best.hol(); var o := {kauf = [], best = [], weg = [], da = 0, summe = 0, versand = 0}
	for id: String in ids:
		if _habe(id): continue
		var e: Dictionary = b.fuer("teil", moped, id); if not e.is_empty(): o.weg.append(e); o.da = e.nr if e.da else o.da
		elif U.lager(id) > 0: o.kauf.append(id)
		else: o.best.append({art = "teil", moped = moped, id = id})
	o.summe = _preis(o.kauf); if not o.best.is_empty(): var s: Dictionary = b.summe_alle(o.best); o.summe += int(s.summe); o.versand = int(s.versand)
	return o
## Der grosse Knopf dazu: auspacken, warten oder alles auf einmal kaufen
func _holen_knopf(h: Dictionary, ids: Array, merke: String, wort := "Alles kaufen") -> void:
	if h.da > 0: _satz("Dein Paket ist da.", "wichtig"); _tun("Auspacken", _auspacken.bind(h.da)); return
	if h.kauf.is_empty() and h.best.is_empty(): _satz("Ist unterwegs. %s." % Best.hol().rest_wort(h.weg[-1]), "wichtig").set_meta("paket", h.weg[-1].nr); _tun(""); return
	if h.kauf.size() + h.best.size() == 1: wort = "Kaufen" if h.best.is_empty() else "Bestellen"
	elif h.kauf.is_empty(): wort = "Alles bestellen"
	if not h.best.is_empty(): _satz("%s nicht im Laden. Kommt in rund 5 Minuten als Paket, %d € Versand sind dabei." % ["Heute" if h.kauf.is_empty() else U.und(h.best.map(func(w: Dictionary) -> String: return U.name_von(w.id))) + (" ist" if h.best.size() == 1 else " sind") + " heute", h.versand])
	if h.summe > _geld_da(): _satz("Dir fehlen %s." % Stil.geld(h.summe - _geld_da()), "schlecht")
	_tun(wort, _alles_holen.bind(ids, merke), Stil.geld(h.summe), h.summe <= _geld_da())
func _alles_holen(ids: Array, merke: String) -> void:
	klicks += 1; if not _kann(): return
	var h := _holen(ids); if h.summe > _geld_da(): _melde("Dir fehlen %s. Einen Job findest du im Handy." % Stil.geld(h.summe - _geld_da()), "ui_fehler"); return
	for id: String in h.kauf: var r := U.kaufe(eco, moped, id, _rabatt()); if not r.ok: _melde(r.grund, "ui_fehler"); break
	var b: Node = Best.hol(); if not h.best.is_empty() and b.bestelle_alle(h.best).is_empty(): _melde(b.letzter_grund, "ui_fehler")
	_besitz_.clear(); _stats.clear(); Stil.ton("kasse"); teil = ""; _seite(seite, merke); if _maus and merke.begins_with("t:") and _finde(merke): _waehle(merke.trim_prefix("t:"))
	_melde("Gekauft. Jetzt einbauen?" if h.best.is_empty() else "Bestellt. Kommt in rund 5 Minuten." if h.kauf.is_empty() else "Gekauft. Der Rest kommt in rund 5 Minuten.")
## Ein Teil ist gewaehlt, zu dem noch etwas fehlt. Grosser Knopf: alles zusammen. Klein darunter: nur dieses Teil, oder schon mal einbauen (dann steht das Moped)
func _dazu(id: String, braucht: Array, hab: bool, doch: bool) -> void:
	if p_slot(id) == "zylinder": _fuer_z = id
	var ids := braucht if hab else [id] + braucht; var h := _holen(ids); _holen_knopf(h, ids, "t:" + id, "Trotzdem alles kaufen" if doch else "Alles kaufen")
	if not hab and h.kauf.has(id) and ids.size() > 1 and _preis_von(id) <= _geld_da(): _knopf(_t_zeilen, "Nur dieses Teil kaufen", "normal", _kaufen.bind(id), Stil.geld(_preis_von(id)))
	if hab and (braucht + [id]).all(func(i: String) -> bool: return p_slot(i) in U.motor_plaetze(moped)): _knopf(_t_zeilen, "Schon mal einbauen", "normal", _halb_einbauen.bind(id)); _satz("Dein Moped fährt dann erst wieder, wenn der Rest drin ist.")
func _halb_einbauen(id: String) -> void:
	klicks += 1; if not _kann(): return
	if not _habe(id): _melde("Das Teil hast du noch nicht.", "ui_fehler"); return
	_einbaufilm([id], _halb_buchen.bind(id))
func _halb_buchen(id: String) -> void:
	var r := U.baue_ein(eco, moped, [id]); if not r.ok: _melde(r.grund, "ui_fehler"); return
	_nach_einbau(r.teile, id); _melde("Eingebaut. Es fehlt noch: %s." % U.und((r.fehlt as Array).map(func(q: Dictionary) -> String: return str(q.name))) if not r.fehlt.is_empty() else "Eingebaut: %s." % U.name_von(id))
## Zu welchem Zylinder gehoert diese Groesse? Der zuletzt angeschaute zaehlt, sonst der guenstigste
var _fuer_z := ""
func _zylinder_fuer(id: String) -> String:
	var l: Array = U.passende("zylinder", _bike()).filter(func(z: String) -> bool: return Satz.passt(id, {bike = _bike(), parts = {zylinder = z}})); return _fuer_z if _fuer_z in l or l.is_empty() else l[0]
## Diese Teile fehlen am unfertigen Moped: das passende aus dem Regal, sonst das guenstigste
func _bau_teile() -> Array: return Satz.baustelle(_cfg()).map(func(q: Dictionary) -> String: return U._nimm(q, _cfg(), _habe))
func _bau_zeile(l: Array) -> void:
	var n := U.und(l.map(func(q: Dictionary) -> String: return str(q.name))); var z := Rat.new("Es fehlt ein Teil" if l.size() == 1 else "Es fehlen %d Teile" % l.size(), n + (". Vorher fährt dein Auto nicht." if _wagen() else ". Vorher springt dein Moped nicht an.")); z.schild = "Noch nicht fertig"; _wahl(z, "bau", _bau_info)
func _bau_info() -> void:
	var ids := _bau_teile(); if ids.is_empty(): return
	raum.blick("motor"); _tafel_an("Das fehlt noch", "So fährt dein Auto nicht." if _wagen() else "So springt dein Moped nicht an."); _t_zeilen.add_child(B.luft(0, 4))
	for i: String in ids: _satz("%s: %s" % [U.name_von(i), "liegt im Regal" if _habe(i) else Stil.geld(_preis_von(i))], "wichtig")
	if ids.any(_habe) and not ids.all(_habe): _knopf(_t_zeilen, "Einbauen, was da ist", "normal", _bau_ein.bind(ids.filter(_habe)))
	if ids.all(_habe): _tun("Einbauen", _bau_ein.bind(ids), "Gehört dir")
	else: _holen_knopf(_holen(ids), ids, "bau")
	_satz("Oder du baust den alten Motor wieder ein. Das kostet nichts. Deine neuen Teile bleiben im Regal."); _knopf(_t_zeilen, "Zurück auf Original", "normal", _original)
func _bau_ein(ids: Array) -> void:
	klicks += 1; if not _kann(): return
	_einbaufilm(ids, _bau_buchen.bind(ids))
func _bau_buchen(ids: Array) -> void:
	var r := U.baue_ein(eco, moped, ids); if not r.ok: _melde(r.grund, "ui_fehler"); return
	_nach_einbau(r.teile, ""); _seite(seite, "bau"); _melde("Fertig. Dein Moped läuft wieder." if r.fehlt.is_empty() else "Eingebaut. Der Rest fehlt noch.", "ui_erfolg")
func _original_info() -> void: raum.blick("motor"); _tafel_an("Zurück auf Original", "Der alte Motor kommt wieder rein."); _satz("Kostet nichts. Zylinder, Kolben und Kopf von jetzt liegen danach im Regal."); _tun("Zurückbauen", _original, "Gehört dir")
func _original() -> void:
	klicks += 1; if not _kann(): return
	_einbaufilm(U.motor_plaetze(moped).map(func(s: String) -> String: return U.serienteil(s, moped)).filter(func(i: String) -> bool: return _drin(str(U.teil(i).slot)) != i), _original_buchen)
func _original_buchen() -> void:
	var r := U.original(eco, moped); if not r.ok: _melde(r.grund, "ui_fehler"); return
	_nach_einbau(r.teile, ""); _seite(seite, ""); _melde("Der alte Motor ist wieder drin. Die anderen Teile liegen im Regal.", "ui_erfolg")
func _zustand(s: String) -> float: return float(_pan().zustand(s, moped)) if _pan().has_method("zustand") else 1.0
## Zum passenden Teil springen: richtige Seite (gehoert es dir? sonst Laden), Platz auf, Teil gewaehlt
func _zum_teil(id: String) -> void:
	klicks += 1; var s := str(U.teil(id).slot); _suche_weg(); if s in Satz.PLATZ.values() and not Satz.passt(id, _cfg()): _fuer_z = _zylinder_fuer(id)
	gruppe = _gruppe_von(s); offen = s; teil = ""; filter.clear(); for w in _filter.get_children(): w.an = false
	_zeige_echt(); var n := "Werkstatt" if _habe(id) or kunde != "" and not "Laden" in _seiten else "Laden"; if not n in _seiten: n = _seiten[-1]
	_reiter.setze(_seiten.find(n), false); raum.blick(s); _seite(n, "t:" + id); if _maus: _waehle(id)

# ------------------------------------------------------------------ Rechnen im Nebenfaden: genau ein Teil
func _schl(id: String) -> int: var c := _cfg(); return hash([c.get("bike"), c.get("parts"), c.get("setup"), id, _besitz().size(), kunde != ""])
func _rechne_an(id: String) -> void:
	var p := {k = _schl(id), id = id, cfg = _cfg().duplicate(true), hab = _besitz().duplicate(), a = _stat(_cfg())}
	if _task >= 0: _naechst = p
	else: _paket = p; _task = WorkerThreadPool.add_task(_rechne.bind(p), true)
static func _rechne(p: Dictionary) -> void:
	_nebenfaden()
	var hab := func(i: String) -> bool: return p.hab.has(i)
	var l := U.kette(p.cfg, [p.id], hab); var danach := U.mit(p.cfg, l); p.b = Dyno.stats(danach); p.h = _stat_schl(danach); p.faellt = U.faellt(p.cfg, l); p.rat = U.passt_dazu(p.cfg, p.id, hab) if U.ist_leistung(U.teil(p.id).slot) and U.drin(p.cfg, U.teil(p.id).slot) != p.id else []; p.nicht = U.lohnt_nicht(p.cfg, p.id, p.a, p.b, p.rat, hab)
func _gerechnet() -> void:
	WorkerThreadPool.wait_for_task_completion(_task); _task = -1; var p := _paket; _paket = {}; if _fertig.size() > 600: _fertig.clear()
	_stats[p.h] = p.b; _fertig[p.k] = {b = p.b, rat = p.rat, nicht = p.nicht, faellt = p.faellt}
	if not _naechst.is_empty(): _paket = _naechst; _naechst = {}; _task = WorkerThreadPool.add_task(_rechne.bind(_paket), true)
	if p.id == teil and _schl(teil) == p.k: _teil_werte(teil, _fertig[p.k]); _teil_worte(teil, _fertig[p.k])
	if _kauf_dann != "":                                                         # auf "Kaufen" gedrueckt, bevor die Rechnung da war
		var id := _kauf_dann; if id != p.id: return
		_kauf_dann = ""; if id != teil: return
		if not p.nicht.is_empty() and not p.nicht.get("gut", false) and _plan_rest(id).is_empty(): _melde(str(p.nicht.satz), "ui_fehler")          # noch nicht gelesen: der Knopf heisst jetzt "Doch kaufen"
		else: klicks -= 1; _kaufen(id)          # derselbe Klick wie eben
## Moped mit dem gewaehlten Teil zeigen. Erst wenn die Auswahl kurz ruht und das Modell geladen ist
func _vorschau_zeigen() -> void:
	if raum == null: return
	if raum.einbau_laeuft() or _szene_da(): _vt = .05; return          # gleich nochmal: sonst fehlt die Vorschau, und beim Einbauen wird das ganze Moped neu gebaut (45 statt 4 ms)
	var k := teil if seite in ["Werkstatt", "Laden"] and teil != "" and teil != _drin(U.teil(teil).slot) else ""; if k == _vorschau: return
	if k != "" and not raum.bereit(_bike(), str(U.teil(k).slot), k): _vt = .05; return
	_vorschau = k; var c := _cfg_vor(); if k != "": c = U.mit(c, U.kette(c, [k], _habe))
	raum.moped(_bike(), c)

# ------------------------------------------------------------------ "Als Naechstes sinnvoll"
func _rat_schl() -> int: var c := _cfg(); return hash([c.get("bike"), c.get("parts"), _besitz().size(), int(_geld_da() / 25), Zul.tag(), U.lager_stand()])
func _rat_zeile() -> void:
	var d := _defekte(); if not d.is_empty(): var x: Dictionary = d[0]; _add(Rat.new("%s reparieren" % x.slot_name, str(x.text)), "rat", _zur_pflege.bind(str(x.slot))); return
	_rat = _plan_weiter(); if not _rat.is_empty(): _rat_bauen(); return
	var k := _rat_schl(); if _raete.has(k): _rat = _raete[k]; _rat_bauen(); return
	_rat_bauen()
	if _rtask >= 0:
		if _rpaket.k != k: _rpaket.aus = true
		return          # rechnet noch fuer den Stand davor: abbrechen, _rat_da faengt mit dem jetzigen neu an
	_rat_los(k)
func _rat_los(k: int) -> void:
	var lg: Dictionary = Game.state.get("lager") if Game.state.get("lager") is Dictionary else {}
	_rpaket = {k = k, cfg = _cfg().duplicate(true), hab = _besitz().duplicate(), tag = Zul.tag(), weg = (lg.get("weg", {}) as Dictionary).duplicate() if int(lg.get("tag", -1)) == Zul.tag() else {}, geld = _geld_da(), rabatt = _rabatt()}; _rtask = WorkerThreadPool.add_task(_rat_rechne.bind(_rpaket), true)          # true = nicht hinter ladenden Modellen anstehen
## engine.gd _catalog() holt sich den Knoten "Game" aus dem Baum. Nur gelesen, deshalb hier erlaubt. Kann weg, sobald engine.gd den Katalog selbst merkt (Bitte steht in n_fahren.md)
static func _nebenfaden() -> void: if OS.get_thread_caller_id() != OS.get_main_thread_id(): Thread.set_thread_safety_checks_enabled(false)
static func _rat_rechne(p: Dictionary) -> void: _nebenfaden(); var se := {bike = p.cfg.bike, parts = Game.catalog.bikes[p.cfg.bike].stock}; p.serie = [_stat_schl(se), Dyno.stats(se)]; p.erg = U.vorschlag(p.cfg, p.hab, U.lager_alles(p.cfg.bike, p.tag, p.weg), p.geld, p.rabatt, p)
func _rat_da() -> void:
	WorkerThreadPool.wait_for_task_completion(_rtask); _rtask = -1; var p := _rpaket; _rpaket = {}; if not p.get("aus", false): _raete[p.k] = p.get("erg", {})
	if p.has("serie"): _stats[p.serie[0]] = p.serie[1]
	if gruppe == "" and suche == "" and seite in ["Werkstatt", "Laden"] and kunde == "" and _finde("rat") != null and _defekte().is_empty() and not _rat.get("weiter", false):
		var k := _rat_schl(); if _raete.has(k): _rat = _raete[k]; _rat_bauen()
		else: _rat_los(k)
func _rat_bauen() -> void:
	var z := _finde("rat") as Rat; if z == null: z = Rat.new("", ""); _add(z, "rat", _rat_an); _ll.move_child(z, 0)
	if _rat.is_empty(): z.titel = "Ich schaue kurz ..." if _rtask >= 0 or not _raete.has(_rat_schl()) else _wort("Dein Moped ist gut so"); z.unter = "Was dir am meisten bringt." if not _raete.has(_rat_schl()) else "Kein Teil macht es noch spürbar schneller."
	else: z.titel = _rat.titel; z.unter = _rat.satz + ("" if _zum_kaufen(_rat.teile).is_empty() else " Liegt schon im Regal." if _rat.art == "einbauen" else " Dir fehlen %s." % Stil.geld(_rat.fehlt) if _rat.art == "sparen" else "")
	z.rechts = Stil.geld(_rat.preis) if int(_rat.get("preis", 0)) > 0 else ""; z.accessibility_name = "Als Nächstes sinnvoll: " + z.titel; z.accessibility_description = z.unter + (" Kostet %s." % z.rechts if z.rechts != "" else ""); z.queue_redraw()
func _rat_an() -> void:
	if _rat.is_empty(): return
	if not _rat.get("weiter", false): _plan = {teile = _rat.teile, satz = _rat.satz, moped = moped, sonst = _plan_sonst(_rat.teile), hatte = _rat.teile.filter(_habe), vmax = float(_stat(_cfg()).vmax)} if _rat.teile.size() > 1 else {}
	if str(U.teil(_rat.teil).slot) == "ritzel": klicks += 1; _gruppe_an("profi")          # Uebersetzung: kein Teil zum Kaufen, sondern der Regler in der Feineinstellung
	else: _zum_teil(_rat.teil)
## Was am Moped haengt, ohne die Plaetze des Plans. Aendert sich das, stimmt der Satz nicht mehr und der Plan ist vorbei
func _plan_sonst(teile: Array) -> int:
	var q: Dictionary = (_cfg().get("parts", {}) as Dictionary).duplicate(); for i: String in teile: q.erase(str(U.teil(i).slot))
	return hash(q)
## Der Rat war "diese Teile zusammen": die anderen davon, die noch nicht dran sind
func _plan_rest(id: String) -> Array:
	if _plan.is_empty() or _plan.moped != moped or not id in _plan.teile or _plan_sonst(_plan.teile) != _plan.sonst: return []
	return _plan.teile.filter(func(i: String) -> bool: return i != id and _drin(str(U.teil(i).slot)) != i)
## Ohne die Uebersetzung: die kostet nichts und wird beim Einbauen gleich mit umgestellt
static func _zum_kaufen(l: Array) -> Array: return l.filter(func(i: String) -> bool: return str(U.teil(i).slot) != "ritzel")
## Ist ein Teil vom Rat schon gekauft oder drin, geht es mit genau dem weiter, was noch fehlt. Sonst staende da ploetzlich etwas anderes, und die versprochenen km/h kaemen nie
func _plan_weiter() -> Dictionary:
	if _plan.is_empty() or _plan.moped != moped or kunde != "" or _plan_sonst(_plan.teile) != _plan.sonst: return {}
	if not _plan.teile.any(func(i: String) -> bool: return _drin(str(U.teil(i).slot)) == i or _habe(i) and not i in _plan.hatte): return {}
	var l: Array = _plan.teile.filter(func(i: String) -> bool: return _drin(str(U.teil(i).slot)) != i); if l.is_empty(): _plan = {}; return {}
	var kauf := _zum_kaufen(l).filter(func(i: String) -> bool: return not _habe(i)); var pr := U.kosten(l, _habe, _rabatt()); var da := _zum_kaufen(l); var t: String = kauf[0] if not kauf.is_empty() else da[0] if not da.is_empty() else l[0]
	return {teil = t, teile = l, titel = "Noch dazu: " + ("Übersetzung" if da.is_empty() else U.und(da.map(U.name_kurz)) if da.size() < 3 else "%d Teile" % da.size()), satz = _plan.satz, preis = pr, fehlt = pr - _geld_da(), art = "einbauen" if kauf.is_empty() else "sparen" if pr > _geld_da() else "kaufen", weiter = true}

# ================================================================== Kaufen und einbauen
func _kaufen(id: String) -> void:
	klicks += 1; if not _kann(): return
	if teil == id and U.ist_leistung(str(U.teil(id).slot)) and not _fertig.has(_schl(id)): _kauf_dann = id; return          # erst rechnen, ob es etwas bringt (Bruchteil einer Sekunde), dann kaufen
	var r := U.kaufe(eco, moped, id, _rabatt()); if not r.ok: _melde(r.grund + (" Einen Job findest du im Handy." if int(r.fehlt) > 0 else ""), "ui_fehler"); return
	_besitz_.clear(); Stil.ton("kasse"); var noch := _plan_rest(id).filter(func(i: String) -> bool: return not _habe(i)); _melde("Gekauft. Jetzt einbauen?" if noch.is_empty() else "Gekauft. Dazu fehlt noch: %s." % U.name_kurz(noch[0])); _nach_kauf(id)
func _nach_kauf(id: String) -> void:
	for c in _ll.get_children(): if c is Zeile and c.schluessel.begins_with("t:"): var i: String = c.schluessel.trim_prefix("t:"); _zeile_text(c, i, _drin(U.teil(i).slot) == i, _habe(i))
	_konto.text = Stil.geld(int(Game.state.money)); _teil_tafel(id)
func _anbauen(ids: Array, zeile: String) -> void:
	klicks += 1; if not _kann(): return
	if kunde != "": _kunde_anbauen(ids, zeile); return
	var rest := _plan_rest(ids[0]) if ids.size() == 1 else []; if not rest.is_empty() and rest.all(_habe): ids = ids + rest          # alles vom Rat ist da: zusammen einbauen, samt Uebersetzung. Nur so stimmt "zusammen 15 km/h schneller"
	var l0 := U.kette(_cfg(), ids, _habe); if l0.any(func(i: String) -> bool: return not _habe(i) and not i.ends_with("_ohne")): _melde("Das fehlt dir noch: %s." % U.und(_namen(l0.filter(func(i: String) -> bool: return not _habe(i)))), "ui_fehler"); return
	if l0.is_empty(): _melde("Das ist schon dran.", "ui_fehler"); return
	_einbaufilm(l0, _anbauen_buchen.bind(ids, zeile))
func _anbauen_buchen(ids: Array, zeile: String) -> void:
	var vorher := _stat(_cfg()); var r := U.montiere(eco, moped, ids, "", 0.0); if not r.ok: _melde(r.grund, "ui_fehler"); return
	var id: String = r.teile[-1]; var im_plan: bool = not _plan.is_empty() and _plan.moped == moped and ids[0] in _plan.teile; if im_plan: _plan.sonst = _plan_sonst(_plan.teile)          # was beim Einbauen von selbst abgeht, gehoert dazu
	var noch := _zum_kaufen(_plan_rest(ids[0])) if im_plan else []; _nach_einbau(r.teile, zeile); var st := _stat(_cfg()); var plus := roundi(float(st.vmax) - float(_plan.vmax if im_plan else vorher.vmax)); if im_plan and _plan_rest(ids[0]).is_empty(): _plan = {}
	_melde(("%s ist ab." % U.slot_name(U.teil(id).slot) if id.ends_with("_ohne") else "Eingebaut: %s." % U.name_von(zeile if zeile != "" else id)) + (" Jetzt fehlt noch: %s." % U.und(noch.map(U.name_kurz)) if not noch.is_empty() else " %d km/h %s." % [absi(plus), "schneller" if plus > 0 else "langsamer"] if absi(plus) >= 2 else ""))
func _nach_einbau(l: Array, zeile: String) -> void:
	_besitz_.clear(); _raum_neu(); var slots := []; for i: String in l: if not i.ends_with("_ohne"): slots.append(str(U.teil(i).slot))
	slots.reverse(); if slots.is_empty(): raum.blick(U.teil(l[0]).slot); Stil.ton("ratsche")
	elif _gefilmt: raum.blick(slots[0]); _helfer(slots[0]); raum.funken(slots[0]); Stil.ton("teil_einbau")          # den Einbau hat man gerade gesehen
	else: raum.einbau(slots, _helfer(slots[0]))
	if seite in ["Werkstatt", "Laden"] and offen != "" and suche == "":
		var y := _lr.scroll_vertical; teil = ""; _seite(seite, "t:" + zeile); _lr.set_deferred("scroll_vertical", y)
		if U.teil(zeile).size() > 0 and _finde("t:" + zeile): _waehle(zeile)
	elif suche != "" and zeile != "": _nach_kauf(zeile)
## In der Spaetschicht packt jemand mit an und stellt gleich alles fein ein (kostet nichts, bringt 90 km lang etwas mehr Kraft)
func _helfer(s: String) -> String:
	if raum == null or not is_instance_valid(raum.spaet) or not raum.spaet.has_method("zustaendig"): return ""
	var c: Dictionary = _cfg(); if kunde == "" and s in U.LEISTUNG and c.get("pannen") is Dictionary: c.pannen.gut = maxf(float(c.pannen.get("gut", 0.0)), 90.0)
	return str(raum.spaet.zustaendig(s))

# ------------------------------------------------------------------ Kleinteile an oder ab, Angebote der Nacht
func _kleinteile() -> void:
	_kopf_links("Alles an oder ab", ""); var l := U.klein(_cfg()); var ab := l.filter(func(s: String) -> bool: return U.abnehmbar(_cfg(), s)); _tafel_an("Kleinteile", "Ohne Kennzeichen und Spiegel schaut die Streife genauer hin.")
	for s: String in l: _add(Zeile.new({blinker = "Blinker", spiegel = "Spiegel", kennzeichen = "Kennzeichen", gepaeck = "Gepäckträger"}[s], "Dran" if s in ab else "Ab", "", 32), "k:" + s, func() -> void: _klein([s], not s in ab))
	if not ab.is_empty(): _add(Zeile.new("Alles ab", "", "", 28, 52), "k:ab", _klein.bind(l, false))
	if ab.size() < l.size(): _add(Zeile.new("Alles dran", "", "", 28, 52), "k:dran", _klein.bind(l, true))
	_tun("")
func _klein(l: Array, an: bool) -> void:
	klicks += 1; if not _kann(): return
	var ok: bool = U.klein_dran(eco, moped, l) if an else U.klein_ab(eco, moped, l); if not ok: return
	_besitz_.clear(); _raum_neu(); if an: raum.einbau(l)
	else: raum.blick(l[0] if l.size() == 1 else "ganz"); Stil.ton("ratsche")
	if offen == "klein": _seite(seite, "k:" + (l[0] if l.size() == 1 else "dran" if not an else "ab"))
	_melde(("%s ist %s." % [{blinker = "Der Blinker", spiegel = "Der Spiegel", kennzeichen = "Das Kennzeichen", gepaeck = "Der Gepäckträger"}[l[0]], "dran" if an else "ab"]) if l.size() == 1 else "Alles dran." if an else "Alles ab.")
## Angebote der Spaetschicht (nur nachts im Keller)
func _nachtangebote() -> void:
	if not raum or not is_instance_valid(raum.spaet) or frei or not raum.spaet.has_method("nachtangebote"): return
	for o: Dictionary in raum.spaet.nachtangebote(): var z := _add(Zeile.new(str(o.get("titel", "Nachtangebot")), "Nur heute Nacht", Stil.geld(int(o.get("preis", 0))), 30), "n:" + str(o.get("id", "")), _wahl_klick); z.folgt_maus = false; z.dran.connect(_nacht_info.bind(o))
func _nacht_info(o: Dictionary) -> void:
	var pr := int(o.get("preis", 0)); var alt := int(o.get("alt", 0)); _tafel_an(str(o.get("titel", "Nachtangebot")), "%s: „%s“" % [WER_NAME.get(str(o.get("wer", "")), "Spätschicht"), str(o.get("text", ""))]); if alt > pr: _satz("Sonst %s." % Stil.geld(alt))
	if pr > _geld_da(): _satz("Dir fehlen %s." % Stil.geld(pr - _geld_da()), "schlecht")
	_tun("Annehmen", _nacht_nehmen.bind(o), Stil.geld(pr), pr <= _geld_da())
func _nacht_nehmen(o: Dictionary) -> void:
	klicks += 1; if not _kann(): return
	if _geld_da() < int(o.get("preis", 0)): _melde("Dir fehlen %s." % Stil.geld(int(o.preis) - _geld_da()), "ui_fehler"); return
	var ok: bool = raum.spaet.annehmen(o.id); _melde("Abgemacht." if ok else "Das geht gerade nicht.", "kasse" if ok else "ui_fehler"); if not ok: return
	_stats.clear(); _besitz_.clear(); _raum_neu(); if str(o.get("slot", "")) != "": raum.einbau([o.slot])
	_geaendert(); _seite(seite)

# ------------------------------------------------------------------ Feineinstellung: wenige Stufen, klare Worte. Nichts davon ist noetig
const STUFEN := {
	duese = ["Benzin", ["Viel weniger", "Weniger", "Passt genau", "Mehr", "Viel mehr"], 1.0],
	zuendung = ["Zündung", ["Viel später", "Später", "Passt genau", "Früher", "Viel früher"], 1.5],
}
var _p_vorher := {}
func _profi() -> void:
	_kopf_links("Feineinstellung", "Du kannst alles so lassen."); offen = "einstellen"; var c := _cfg(); _p_vorher = c.duplicate(true); var s: Dictionary = c.get("setup") if c.get("setup") is Dictionary else {}; _tafel_an("Einstellen", "Dein Moped stellt sich beim Einbauen selbst ein. Hier drehst du nach, kostet nichts.", true)
	for k: String in STUFEN:
		var d: Array = STUFEN[k]; if _drin({duese = "vergaser", zuendung = "zuendung"}[k]) == "": continue
		_regler(k, d[0], clampf(roundf(float(s.get(k, 0.0)) / d[2]), -2.0, 2.0), -2.0, 2.0, func(x: float) -> void: _stelle(k, x * float(d[2])), func(x: float) -> String: return d[1][clampi(roundi(x) + 2, 0, 4)])
	var l := U.uebersetzungen(moped, c)
	if not l.is_empty(): _regler("ritzel", "Übersetzung", maxi(0, l.map(func(q: Array) -> String: return q[0]).find(_drin("ritzel"))), 0.0, l.size() - 1.0, func(x: float) -> void: _uebersetzen(l[clampi(roundi(x), 0, l.size() - 1)][0]), func(x: float) -> String: return l[clampi(roundi(x), 0, l.size() - 1)][1])
	_satz("Wenig Benzin macht den Motor heiß. Kurze Übersetzung zieht besser, lange fährt schneller.", "", _rv); _add(Zeile.new("Alles auf Automatik", "", "", 30, 56), "auto", _automatik); _profi_werte()
func _regler(k: String, t: String, w: float, von: float, bis: float, tu: Callable, wort: Callable) -> void: var z := B.regler(t, "", w, von, bis, 1.0, tu, wort); z.custom_minimum_size = Vector2(300, 58); z.set_meta("profi", k); _rv.add_child(z)
func _profi_werte() -> void:
	var a := _stat(_p_vorher); var n := _stat(_cfg()); for i in 3: var x := _bw(BALKEN[i], a); var y := _bw(BALKEN[i], n); _tb[i].setze(x[0], y[0], x[1] + (x[2] if x[1] == y[1] else ""), y[1] + y[2] if x[1] != y[1] else "")
	_tb[3].visible = false; var z := _finde("auto") as Zeile; if z: z.matt = U.abgestimmt(_cfg()); z.queue_redraw()
	_tun("")
func _stelle(k: String, x: float) -> void:
	if not _kann(): return
	var c: Dictionary = Game.state.bikes[moped]; if not c.get("setup") is Dictionary: c.setup = {}
	c.setup[k] = x; _geaendert(); _profi_werte()
func _uebersetzen(id: String) -> void: if _kann() and id != _drin("ritzel") and U.uebersetze(eco, moped, id): _profi_werte()
func _automatik() -> void:
	klicks += 1; if not _kann(): return
	Game.state.bikes[moped].setup = {}; _geaendert(); _seite(seite, "auto"); _melde("Alles wieder automatisch eingestellt.", "ratsche")

# ================================================================== Zeilen, die nur waehlen: Tafel rechts beschriften, Enter oder der Knopf unten rechts macht es
func _wahl(z: Zeile, k: String, info: Callable) -> Zeile:
	z.folgt_maus = false; z.dran.connect(func() -> void: _markiere(k); info.call()); return _add(z, k, _wahl_klick)
func _wahl_klick() -> void:
	if _maus: klicks += 1
	else: _tu_es()
func _markiere(k: String) -> void: _zuletzt = k; for c in _ll.get_children(): if c is Zeile and c.hier != (c.schluessel == k): c.hier = not c.hier

# ================================================================== LACK: Farbe, Muster, Kennzeichen, Startnummer, gemerkte Looks
func _farbwert(b: String) -> String: var c: Dictionary = _cfg_vor().colors; return str(c.get(b, {rahmen = "#141414", motor = "#a7a9ab", feder = "#c9cbcd"}.get(b, "#888888")))
static func _farbname(h: String) -> String:
	for f: Array in FARBEN: if Color(f[0]).is_equal_approx(Color(h)): return f[1]
	return "Eigene Farbe"
func _lack() -> void:
	if kunde != "" and offen == "": offen = "farbe"
	if offen == "farbe": _lack_farben(); return
	if offen == "musterfarbe": _muster_farben(); return
	_kopf_links("Lack", "Erst ausprobieren, dann bezahlen."); var c := _cfg_vor(); var kz: Dictionary = c.kennzeichen if c.get("kennzeichen") is Dictionary else {}; var hat_muster: bool = _drin("design") != "" and _drin("design") != U.ohne("design", _bike())
	var unter := {farbe = _farbname(_farbwert("lack")), design = U.name_von(_drin("design")) if hat_muster else "Ohne", musterfarbe = "Zwei Farben", schild = str(kz.get("text", "")) if str(kz.get("text", "")) != "" else "Keins", nummer = str(c.get("startnummer", "")) if str(c.get("startnummer", "")) != "" else "Keine", looks = "%d gemerkt" % _looks().filter(func(x: Variant) -> bool: return x is Dictionary).size()}
	for q: Array in LACK_TEILE:
		if q[0] == "design" and U.karten("design", _bike()).is_empty() or q[0] == "musterfarbe" and not hat_muster or _wagen() and q[0] in ["musterfarbe", "nummer"]: continue
		var z := _add(Zeile.new(q[1], unter[q[0]], "", 32), "s:" + q[0], _platz_an.bind(q[0])); z.hier = offen == q[0]
	match offen:
		"schild": _schild()
		"nummer": _startnummer()
		"looks": _gemerkte()
		_: _tafel_aus()
	if offen != "": _zuletzt = "s:" + offen
func _lack_farben() -> void:
	_kopf_links("Farbe", "Was willst du lackieren?"); var l := _flaechen().filter(func(b: Array) -> bool: return kunde == "" or b[0] in ["lack", "lack2", "felge", "sitz"])
	for b: Array in l: var z := _wahl(Zeile.new(b[1], "", Stil.geld(b[2] if kunde == "" else 15), 30, 56), "b:" + b[0], _bereich_an.bind(b[0])); z.farbe = Color(_farbwert(b[0])); z.hier = b[0] == bereich
	if kunde == "": _add(Zeile.new("Zufall", "", "", 28, 50), "zufall", _zufall); _add(Zeile.new("Wie ab Werk", "", Stil.geld(60), 28, 50), "werk", _serienlack)
	_zuletzt = "b:" + bereich
func _bereich_an(b: String) -> void:
	bereich = b; var q: Array = _flaechen().filter(func(x: Array) -> bool: return x[0] == b)[0]; raum.blick(q[3]); _tafel_an(q[1], "")
	_palette(_farbwert(b), func(f: String) -> void: _probier("colors", bereich, f))
	if b == "lack" and kunde == "": var fi := B.auswahl("Glanz", "", str(_cfg_vor().colors.get("finish", "uni")), FINISH, func(w: String) -> void: _probier("colors", "finish", w)); fi.custom_minimum_size = Vector2(300, 58); _rv.add_child(fi)
	_lack_kasse()
func _palette(jetzt: String, tu: Callable) -> void:
	var g := GridContainer.new(); g.columns = 6; g.add_theme_constant_override("h_separation", 6); g.add_theme_constant_override("v_separation", 6); var n := _satz(_farbname(jetzt), "wichtig", _rv); _rv.add_child(g); var regler: Array = []
	var setze := func(h: String, von_regler: bool) -> void:
		n.text = _farbname(h); for c: T2.Farbfeld in g.get_children(): c.an = c.farbe.is_equal_approx(Color(h)); c.queue_redraw()
		if not von_regler and regler.size() == 3: var q := Color(h); regler[0].wert = snappedf(q.h, .02); regler[1].wert = snappedf(q.s, .02); regler[2].wert = snappedf(q.v, .02)
		tu.call(h)
	for f: Array in FARBEN: var k := T2.Farbfeld.new(Color(f[0]), f[1], 62); k.an = Color(f[0]).is_equal_approx(Color(jetzt)); k.folgt_maus = false; k.pressed.connect(func() -> void: setze.call(f[0], false); Stil.ton("spraydose")); k.focus_entered.connect(func() -> void: n.text = f[1]); g.add_child(k)
	var mi := _knopf(_rv, "Farbe mischen" if not _mischen else "Fertig gemischt", "normal", func() -> void: _mischen = not _mischen; _bereich_an(bereich) if offen == "farbe" else _seite(seite, _zuletzt)); mi.set_meta("mischen", 1); if not _mischen: return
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
	for c in _ll.get_children(): if c is Zeile and c.schluessel.begins_with("b:"): c.farbe = Color(_farbwert(c.schluessel.trim_prefix("b:"))); c.queue_redraw()
	_lack_kasse()
func _kosten_vor() -> int:
	var x := 0
	if kunde != "":
		for k: String in _vor.get("colors", {}): x += 15
		return x
	for k: String in _vor.get("colors", {}): x += PREIS_FINISH if k == "finish" else int(_flaechen().filter(func(q: Array) -> bool: return q[0] == k)[0][2])
	return x + (_vor.get("design", {}) as Dictionary).size() * PREIS_DESIGN + (PREIS_NUMMER if _vor.has("startnummer") else 0)
func _lack_kasse() -> void:
	if not _tafel.visible: return
	B.leeren(_t_zeilen); if _vor.is_empty(): _tun(""); return
	var k := _kosten_vor(); var arm := _geld_da() < k; if arm: _satz("Dir fehlen %s." % Stil.geld(k - _geld_da()), "schlecht")
	_tun("Lackieren" if _vor.has("colors") or _vor.has("design") else "Aufkleben", _lackieren, Stil.geld(k), not arm)
func _lackieren() -> void:
	klicks += 1; if not _kann(): return
	var k := _kosten_vor(); if _geld_da() < k: _melde("Dir fehlen %s." % Stil.geld(k - _geld_da()), "ui_fehler"); return
	if kunde != "":
		for q: String in _vor.get("colors", {}): jobs.kunden.lackieren(kunde, q, _vor.colors[q])
	else:
		if k > 0: eco.bezahle(k, "Lackierung", "lack")
		var c: Dictionary = Game.state.bikes[moped]; var n := _cfg_vor(); for f: String in ["colors", "design", "startnummer"]: if n.has(f): c[f] = n[f]
		_geaendert()
	_vor.clear(); _raum_neu(); raum.blick("ganz"); _seite(seite, _zuletzt); _melde("Frisch lackiert.", "spraydose")
func _zufall() -> void:
	var h := randf(); var art := randi() % 4; var hell := randf() < .5; var haupt := Color.from_hsv(h, randf_range(.45, .9), randf_range(.28, .85)); if art == 3: haupt = Color(FARBEN.pick_random()[0])
	var zweit := [Color("#efe9da"), Color("#1a1a1a"), Color.from_hsv(fposmod(h + .5, 1.0), .55, .5), Color("#b9bcc0")][randi() % 4] as Color; var c := {lack = haupt, lack2 = zweit, felge = Color("#d0d0d0") if hell else Color("#1c1d20"), sitz = [Color("#151515"), Color("#4c3426"), Color("#efe9da")][randi() % 3], rahmen = Color("#151515") if randf() < .75 else zweit}
	for k: String in c: _probier("colors", k, "#" + (c[k] as Color).to_html(false))
	_probier("colors", "finish", ["uni", "uni", "metallic", "perl", "matt"].pick_random()); if _cfg().parts.get("design", "") != _serienteil("design"): _probier("design", "farbe", "#" + zweit.to_html(false)); _probier("design", "farbe2", "#" + haupt.darkened(.5).to_html(false))
	raum.blick("ganz"); Stil.ton("spraydose"); _tafel_an("Zufall", "Gefällt dir das?"); _lack_kasse()
func _serienlack() -> void:
	klicks += 1; if not _kann(): return
	if not eco.bezahle(60, "Lack wie ab Werk", "lack"): _melde("Dir fehlt Geld.", "ui_fehler"); return
	var c: Dictionary = Game.state.bikes[moped]; c.colors = U.bike_daten(moped).colors.duplicate(true); _vor.clear(); _geaendert(); _raum_neu(); _seite(seite, "werk"); _melde("Lack wie ab Werk.", "spraydose")
func _designfarbe(k: String) -> String: var d: Variant = _cfg_vor().get("design"); return str(d.get(k, "") if d is Dictionary and str(d.get(k, "")) != "" else (preload("res://scripts/bike/bike_visual.gd").DESIGN_AB_WERK.get(_drin("design"), ["#f0f0ec", "#141414"]) as Array)[0 if k == "farbe" else 1])
func _muster_farben() -> void:
	_kopf_links("Farben vom Muster", U.name_von(_drin("design")) + "."); for q: Array in [["farbe", "Farbe 1"], ["farbe2", "Farbe 2"]]: var z := _wahl(Zeile.new(q[1], "", Stil.geld(PREIS_DESIGN), 30, 56), "m:" + q[0], _muster_farbe.bind(q[0], q[1])); z.farbe = Color(_designfarbe(q[0]))
func _muster_farbe(k: String, t: String) -> void:
	raum.blick("ganz"); _tafel_an(t, ""); _palette(_designfarbe(k), func(f: String) -> void: _probier("design", k, f); var z := _finde("m:" + k) as Zeile; if z: z.farbe = Color(f); z.queue_redraw()); _lack_kasse()
func _startnummer() -> void:
	_tafel_an("Startnummer", "Klebt vorn und an den Seiten. Null heißt: keine Nummer."); var z := B.regler("Nummer", "", float(str(_cfg_vor().get("startnummer", "0")).to_int()), 0, 99, 1, func(x: float) -> void: _nummer(roundi(x)), func(x: float) -> String: return "keine" if x < .5 else str(roundi(x))); z.custom_minimum_size = Vector2(300, 62); _rv.add_child(z)
	_knopf(_rv, "Zufall", "normal", func() -> void: z.wert = float(randi_range(1, 99)); _nummer(int(z.wert))); _lack_kasse()
func _nummer(n: int) -> void:
	var t := "" if n <= 0 else str(n)
	if str(_cfg().get("startnummer", "")) == t: _vor.erase("startnummer")
	else: _vor.startnummer = t
	_raum_neu(); _lack_kasse(); var p := _finde("s:nummer") as Zeile; if p: p.unter = t if t != "" else "Keine"; p.queue_redraw()
func _schild() -> void:
	raum.blick("heck"); var s := Zul.status(moped); var c := _cfg(); var kz: Dictionary = c.kennzeichen if c.get("kennzeichen") is Dictionary else {}
	if s.art == "keine": _tafel_an("Kennzeichen", "Dein Moped ist nicht angemeldet. Melde es im Rathaus an, dann bekommst du ein Kennzeichen."); return
	_tafel_an("Kennzeichen", "Such dir aus, was draufsteht."); var gross: bool = s.art == "gross"; var art := "gross" if gross else "versicherung"; var farbe := str(kz.get("farbe", "blau")); var bild := T2.Schild.new(str(kz.get("text", "")), farbe, gross, 130); bild.size_flags_horizontal = SIZE_SHRINK_BEGIN; _rv.add_child(bild)
	var f := T2.feld("Dein Wunsch-Text", str(kz.get("text", "")), "PF ZT 71" if gross else "071 ZWT", 10); _rv.add_child(f[0]); var e: LineEdit = f[1]; var grund := _satz("", "schlecht", _rv)
	var pruef := func(t: String) -> void: var q := Kz.pruefen(t, art); grund.text = "" if q.ok or t.strip_edges() == "" else str(q.grund); bild.setze(q.text if q.ok else t.to_upper().left(10), farbe, gross); _tun("Anbringen", func() -> void: _schild_an(e.text, art, farbe), Stil.geld(PREIS_SCHILD), q.ok and q.text != str(kz.get("text", "")) and _geld_da() >= PREIS_SCHILD)
	e.text_changed.connect(pruef); e.text_submitted.connect(func(_t: String) -> void: _tu_es()); _knopf(_rv, "Zufall", "normal", func() -> void: e.text = Kz.neu(art); pruef.call(e.text)); pruef.call(e.text)
func _schild_an(t: String, art: String, farbe: String) -> void:
	klicks += 1; if not _kann(): return
	var q := Kz.pruefen(t, art); if not q.ok: _melde(q.grund, "ui_fehler"); return
	for b: String in Game.state.bikes: if b != moped and Game.state.bikes[b].get("kennzeichen") is Dictionary and str(Game.state.bikes[b].kennzeichen.get("text", "")) == q.text: _melde("Das hängt schon an einem anderen Moped von dir.", "ui_fehler"); return
	if not eco.bezahle(PREIS_SCHILD, "Neues Kennzeichen", "amt"): _melde("Dir fehlt Geld.", "ui_fehler"); return
	var c: Dictionary = Game.state.bikes[moped]; c.kennzeichen = {text = q.text, farbe = farbe}; if c.get("zulassung") is Dictionary and str(c.zulassung.get("art", "keine")) != "keine": c.zulassung.letztes = q.text
	_geaendert(); _raum_neu(); raum.einbau(["kennzeichen"]); if gruppe == "lack": _seite(seite, "s:schild")
	_melde("Neues Schild: " + str(q.text))
func _looks() -> Array:
	if not Game.state.get("looks") is Dictionary: Game.state.looks = {}
	if not Game.state.looks.get(moped) is Array: Game.state.looks[moped] = []
	return Game.state.looks[moped]
func _gemerkte() -> void:
	_tafel_an("Gemerkte Looks", "Merke dir Farbe, Muster und Nummer. Später ziehst du den Look mit einem Klick wieder an."); var l := _looks()
	for i in l.size():
		if not l[i] is Dictionary: continue
		var da: Dictionary = l[i]; var k := _look_preis(da); var fr := B.reihe(2); for b: Array in _flaechen(): if (da.get("colors", {}) as Dictionary).has(b[0]): var q := ColorRect.new(); q.color = Color(str(da.colors[b[0]])); q.custom_minimum_size = Vector2(34, 22); fr.add_child(q)
		_satz("%s%s" % [str(da.get("name", "Look %d" % (i + 1))), ", hast du an" if k == 0 else ""], "wichtig", _rv); _rv.add_child(fr); var r := B.reihe(6); _rv.add_child(r)
		if k > 0: var an := _knopf(r, "Anziehen", "haupt", _look_an.bind(i), Stil.geld(k)); an.disabled = _geld_da() < k
		_knopf(r, "Löschen", "leise", func() -> void: _looks()[i] = null; Game.save(); _seite(seite, "s:looks"))
	if l.filter(func(x: Variant) -> bool: return x is Dictionary).size() < LOOKS: _knopf(_rv, "Diesen Look merken", "normal", _look_merken)
func _look_preis(da: Dictionary) -> int: var c := _cfg(); return 0 if hash(da.get("colors", {})) == hash(c.colors) and hash(da.get("design", {})) == hash(c.get("design", {})) and str(da.get("startnummer", "")) == str(c.get("startnummer", "")) else 35
func _look_merken() -> void:
	klicks += 1; if not _kann(): return
	var l := _looks(); var i := 0; while i < l.size() and l[i] is Dictionary: i += 1
	if i >= LOOKS: return
	if i >= l.size(): l.append(null)
	var c := _cfg(); l[i] = {name = "%s, %s" % [_farbname(str(c.colors.get("lack", ""))), U.teil(_drin("design")).get("name", "ohne Muster")], colors = c.colors.duplicate(true), design = c.get("design", {}).duplicate(true) if c.get("design") is Dictionary else {}, startnummer = str(c.get("startnummer", "")), teil = _drin("design")}; Game.save()
	if gruppe == "lack": offen = "looks"; _seite(seite, "s:looks")
	_melde("Look gemerkt.", "ui_erfolg")
func _look_an(i: int) -> void:
	klicks += 1; if not _kann(): return
	var da: Dictionary = _looks()[i]; var k := _look_preis(da); if k > 0 and not eco.bezahle(k, "Look umlackiert", "lack"): _melde("Dir fehlt Geld.", "ui_fehler"); return
	var c: Dictionary = Game.state.bikes[moped]; c.colors = da.colors.duplicate(true); c.design = da.get("design", {}).duplicate(true); c.startnummer = da.get("startnummer", ""); if str(da.get("teil", "")) != "" and eco.besitzt(da.teil, moped): c.parts.design = da.teil
	_vor.clear(); _geaendert(); _raum_neu(); raum.funken("design"); _seite(seite, "s:looks"); _melde("Look übernommen.", "spraydose")

# ================================================================== PFLEGE: Pakete, was kaputt ist, was faellig ist. Zu allem EIN Wort (Gut, Bald dran, Überfällig, Kaputt), ein Satz, EIN naechster Knopf
## Weg eines kaputten Teils: Bestellen (Best, career/bestellung.gd) -> Paket kommt -> Auspacken -> Anbauen. Hat der Laden es da, geht auch Laden -> Anbauen. Nur einstellen: Machen. Motor auseinander: Machen lassen
static func _rep_noetig(t: Dictionary) -> bool: return Best.noetig(t)
static func _rep_wort(t: Dictionary) -> String: return Best.wort(t)
func _rep_liste() -> Array: return _pan().teile(moped).filter(func(t: Dictionary) -> bool: return not U.teil(_drin(t.slot)).is_empty() or not t.defekt.is_empty() or t.slot == "rahmen" and _rep_noetig(t)) if _schaden_an() else []
func _rep_wunsch(slot: String, guete := "normal") -> Dictionary: return {art = "ersatz", moped = moped, slot = slot, guete = guete}
## Der eine naechste Schritt fuer dieses Teil: {wort, preis, tu, paket (unterwegs oder da), satz}
func _schritt(t: Dictionary) -> Dictionary:
	var b: Node = Best.hol(); var v := _pan(); var s: String = t.slot; var geld := _geld_da(); var p: Dictionary = b.fuer("ersatz", moped, s); var o := {wort = "", preis = 0, tu = Callable(), paket = p, satz = "", art = ""}
	if not _rep_noetig(t): return o
	var selbst: int = v.kosten(s, "selbst", moped); var lassen: int = v.kosten(s, "werkstatt", moped)
	if not p.is_empty():
		if p.da: o.wort = "Auspacken"; o.art = "paket"; o.tu = _auspacken.bind(p.nr); o.satz = "Das neue Teil ist da."
		else: o.art = "warten"; o.satz = "Das neue Teil ist unterwegs. %s." % b.rest_wort(p)
		return o
	if not v.braucht_teil(s, moped):
		if t.geht_selbst and selbst <= geld: o.wort = "Machen"; o.art = "machen"; o.preis = selbst; o.tu = _machen.bind([t]); o.satz = "Dafür brauchst du kein neues Teil." if selbst <= 0 else "Das Kleinzeug dafür hast du in der Werkzeugkiste."; return o
	elif t.geht_selbst:
		if (b.fehlende(s, moped) as Array).is_empty(): o.wort = "Anbauen"; o.art = "bauen"; o.tu = _machen.bind([t]); o.satz = "Das neue Teil liegt im Regal."; return o
		var a: Dictionary = b.angebot(_rep_wunsch(s, _guete)); if a.grund.begins_with("Dir fehlen"): a = b.angebot(_rep_wunsch(s, "gebraucht")); o.satz = "Für ein neues reicht dein Geld nicht. Ein gebrauchtes geht auch, was fehlt, wird angeschrieben."
		o.wort = "Bestellen"; o.art = "bestellen"; o.preis = a.summe; o.tu = _bestelle.bind(_rep_wunsch(s, "gebraucht" if o.satz != "" else _guete), _merk(s)); return o
	o.wort = "Machen lassen"; o.art = "lassen"; o.preis = lassen; o.tu = _reparieren.bind([t]); o.satz = ("Dafür muss der Motor auseinander. Das macht die Werkstatt für dich." if not t.geht_selbst else "Die Werkstatt macht das für dich.") + (" Was dir fehlt, wird angeschrieben." if lassen > geld else ""); return o
func _abschnitt(t: String) -> void: var n := Stil.label(t, "kopf", Stil.TEXT2); var m := B.rand(64, 10 if _ll.get_child_count() == 0 else 22, 130, 4); m.add_child(n); _ll.add_child(m)
func _pflege() -> void:
	_heft(); _tafel_aus(); raum.blick("ganz"); if not _schaden_an(): _kopf_links("Pflege", ""); _t_leer("In dieser Runde geht nichts kaputt."); return
	var l := _rep_liste(); var tun := l.filter(_rep_noetig); var kaputt := tun.filter(func(t: Dictionary) -> bool: return _rep_wort(t) == "Kaputt"); var bald := tun.filter(func(t: Dictionary) -> bool: return not t in kaputt)
	var pf: Array = _pan().pflege(moped); var dran := pf.filter(func(x: Dictionary) -> bool: return int(x.stand) > 0)
	var bau: Array = Satz.baustelle(_cfg()) if kunde == "" and not frei else []
	_kopf_links("Pflege", "Fährt noch nicht." if not bau.is_empty() else "%d Teile sind kaputt." % kaputt.size() if kaputt.size() > 1 else "Ein Teil ist kaputt." if kaputt.size() == 1 else "Nichts kaputt, aber etwas ist fällig." if not dran.is_empty() or not bald.is_empty() else "Alles in Ordnung.")
	if not bau.is_empty(): _bau_zeile(bau)
	_paketzeilen(true)
	if not kaputt.is_empty():
		_abschnitt("Kaputt"); var viele := _bestellbar(kaputt); if viele.size() > 1: _wahl(Zeile.new("Alles bestellen", "%d Teile, einmal Versand" % viele.size(), Stil.geld(int(Best.hol().summe_alle(viele).summe)), 30), "alles", _alles_info.bind(viele))
	var klein := kaputt.filter(func(t: Dictionary) -> bool: return t.schoenheit and _schritt(t).art == "machen"); if klein.size() > 1: _wahl(Zeile.new("Sturzschäden", "Kaputt", Stil.geld(_summe_selbst(klein)), 30), "klein", _klein_info.bind(klein)).rot = true
	for t: Dictionary in kaputt: if klein.size() < 2 or not t in klein: _rep_zeile(t)
	_abschnitt("Pflege"); for x: Dictionary in pf.filter(func(y: Dictionary) -> bool: return int(y.stand) == 2): _pflege_zeile(x)
	var klein2 := bald.filter(func(t: Dictionary) -> bool: return t.schoenheit and _schritt(t).art == "machen"); if klein2.size() > 1: _wahl(Zeile.new("Kratzer und Krummes", "Bald dran", Stil.geld(_summe_selbst(klein2)), 30), "klein2", _klein_info.bind(klein2))
	for t: Dictionary in bald: if klein2.size() < 2 or not t in klein2: _rep_zeile(t)
	for w: int in [1, 0]: for x: Dictionary in pf: if int(x.stand) == w: _pflege_zeile(x)
	for t: Dictionary in l: if not t in tun and not pf.any(func(x: Dictionary) -> bool: return t.slot in x.slots): _rep_zeile(t)
	var s: Dictionary = _pan().schrott(); if int(s.wert) > 0: _wahl(Zeile.new("Altteile verkaufen", "%d Stück in der Kiste" % int(s.n) if int(s.n) > 1 else "Ein Stück in der Kiste", "+" + Stil.geld(int(s.wert)), 30), "schrott", func() -> void: _tafel_an("Altteile verkaufen", "Der Schrotthändler nimmt alles mit."); _tun("Verkaufen", _schrott_weg, "+" + Stil.geld(int(s.wert))))
func _schrott_weg() -> void: klicks += 1; if _kann(): var n: int = _pan().schrott_verkaufen(); Game.save(); _seite("Pflege"); _melde("%s für die Altteile." % Stil.geld(n))
func _summe_selbst(l: Array) -> int:
	var n := 0; for t: Dictionary in l: n += int(_pan().kosten(t.slot, "selbst", moped))
	return n
func _bestellbar(l: Array) -> Array: return l.filter(func(t: Dictionary) -> bool: return _schritt(t).art == "bestellen").map(func(t: Dictionary) -> Dictionary: return _rep_wunsch(t.slot))
func _pflege_zeile(x: Dictionary) -> void: var z := _wahl(Zeile.new("Kette schmieren" if x.id == "kette" else str(x.name), x.wort, "", 30), "p:" + x.id, _pflege_info.bind(x)); z.rot = int(x.stand) == 2
func _rep_zeile(t: Dictionary) -> void:
	var s := _schritt(t); var w := _rep_wort(t); var z := Zeile.new(t.name, w, Stil.geld(int(s.preis)) if int(s.preis) > 0 else "", 30); if s.paket.size() > 0: z.set_meta("paket", s.paket.nr); z.set_meta("wort", w)
	z.unter = _mit_paket(w, s.paket) if s.paket.size() > 0 else w + ", neues Teil liegt da" if s.art == "bauen" else w; _wahl(z, "z:" + t.slot, _rep_info.bind(t)).rot = w == "Kaputt"
static func _mit_paket(w: String, p: Dictionary) -> String: return w + (", Paket ist da" if p.da else ", " + _klein_an(Best.hol().rest_wort(p)))
static func _klein_an(t: String) -> String: return t.left(1).to_lower() + t.substr(1)
func _rep_info(t: Dictionary) -> void:
	raum.blick(t.slot); var w := _rep_wort(t); var s := _schritt(t); var d: Dictionary = t.defekt
	_tafel_an(str(d.name) if not d.is_empty() else str(t.name), str(d.text) if not d.is_empty() else {"Gut": "Alles gut, du musst nichts machen.", "Bald dran": Best.muede(t)}[w])
	_t_zeilen.add_child(B.luft(0, 4)); var v := B.Vergleich.new("Zustand"); _t_zeilen.add_child(v); var x := minf(float(t.zustand), .12) if w == "Kaputt" else float(t.zustand); v.setze(x, x, w, "", true)
	if not d.is_empty(): _satz("Nur geflickt. Das hält bis nach Hause, mehr nicht." if d.stufe == "geflickt" else str(d.get("erklaerung", "")))
	if s.art == "": return
	if s.satz != "": var satz_ := _satz(s.satz, "wichtig" if s.paket.size() > 0 or s.art == "bauen" else ""); if s.paket.size() > 0 and not s.paket.da: satz_.set_meta("paket", s.paket.nr)
	if frei: _tun(""); return
	if s.art == "warten": _knopf(_t_zeilen, "Abbestellen", "normal", _abbestelle.bind(s.paket.nr, _merk(t.slot))); _tun(""); return
	if s.art == "bestellen": _bestell_wahl(t, s)
	_tun(s.wort, s.tu, Stil.geld(int(s.preis)) if int(s.preis) > 0 else "")
## Beim Bestellen: Qualitaet waehlen, wann es kommt, und ob der Laden es heute auch da hat
func _bestell_wahl(t: Dictionary, s: Dictionary) -> void:
	var b: Node = Best.hol(); var a: Dictionary = b.angebot(_rep_wunsch(t.slot, _guete)); if s.satz != "" and a.name != t.name: _satz("Du brauchst: %s." % a.name, "wichtig")
	if s.satz == "":
		_satz("%s: in rund 5 Minuten da. %d € Versand sind dabei." % [b.bestell_wort(t.slot, moped), a.versand], "wichtig"); if ([t.slot] + a.dazu).any(func(q: String) -> bool: return _pan().im_tausch(q, moped)): _satz("Im Tausch gegen dein altes Teil. Darum kostet es viel weniger als neu.")
		var l: Array = _pan().angebote(t.slot, moped)
		var w := B.auswahl("Qualität", "", _guete, l.map(func(q: Dictionary) -> Array: return [q.guete, q.name]), func(x: String) -> void: _guete = x; _rep_info.call_deferred(t)); w.custom_minimum_size = Vector2(300, 58); _rv.add_child(w)
	if b.auf_lager("ersatz", t.slot, moped): _knopf(_t_zeilen, "Heute auch im Laden", "normal", _ersatz_laden.bind(t.slot)).set_meta("zeig", t.slot)
func _alles_info(l: Array) -> void:
	var b: Node = Best.hol(); var s: Dictionary = b.summe_alle(l); raum.blick("ganz"); _tafel_an("Alles bestellen", "%s." % U.und(l.slice(0, 6).map(func(w: Dictionary) -> String: return b.angebot(w).name))); _satz("Kommt zusammen in rund 5 Minuten. %d € Versand sind dabei." % s.versand); var geht: bool = s.summe <= _geld_da(); if not geht: _satz("Dir fehlen %s." % Stil.geld(s.summe - _geld_da()), "schlecht")
	_tun("Bestellen", func() -> void: klicks += 1; if _kann(): var n: Array = b.bestelle_alle(l); _seite("Pflege"); _melde("%d Teile sind unterwegs." % n.size() if not n.is_empty() else b.letzter_grund, "" if not n.is_empty() else "ui_fehler"), Stil.geld(s.summe), geht)
func _klein_info(l: Array) -> void:
	raum.blick("lenker"); _tafel_an("Sturzschäden", "Du biegst alles gerade und polierst die Kratzer raus."); _satz(U.und(l.map(func(t: Dictionary) -> String: return str(t.name))) + "."); var p := _summe_selbst(l); if p > _geld_da(): _satz("Dir fehlen %s." % Stil.geld(p - _geld_da()), "schlecht")
	if not frei: _tun("Machen", _machen.bind(l), Stil.geld(p) if p > 0 else "", p <= _geld_da())
## Motor auseinander: macht die Werkstatt, kostet Teil und Arbeit, was fehlt, wird angeschrieben
func _reparieren(l: Array) -> void:
	klicks += 1; if not _kann() or l.is_empty(): return
	var v := _pan(); var war: bool = v.stumm; v.stumm = true; var gut := true; for t: Dictionary in l: gut = v.reparieren(t.slot, "werkstatt", moped) and gut
	v.stumm = war; _stats.clear(); _raum_neu(); Game.save(); if seite == "Pflege": _seite(seite)
	else: _wieder(l[0].slot)
	raum.einbau([l[0].slot] if l.size() == 1 else l.slice(0, 5).map(func(t: Dictionary) -> String: return t.slot), _helfer(l[0].slot))
	_melde("%s ist wieder in Ordnung." % l[0].name if gut else "Das ging nicht. Verdien erst ein bisschen was.", "kasse" if gut else "ui_fehler")
## Selbst machen: neues Teil anbauen oder nur einstellen, mit Bewegung am Moped (ui/schraub_szene.gd)
func _machen(l: Array) -> void:
	if not _kann() or l.is_empty(): return
	var s: String = l[0].slot; var neu: bool = _pan().braucht_teil(s, moped); var punkt: String = {kette = "kette", kerze = "kerze", vergaser = "filter", luftfilter = "filter", bremsen = "bremsen", reifen = "reifen", felgen = "reifen", regler = "strom"}.get(s, "") if not neu else ""
	_handgriff({art = "pflege", punkt = punkt, slot = s, teil = _drin(s)} if punkt != "" else {art = "anbauen", slot = s, teil = _drin(s), neu = neu, hinten = not str(l[0].defekt.get("art_id", "")).ends_with("_v")}, "Anbauen" if neu else "Einstellen", 4.0, func() -> void:
		var v := _pan(); var war: bool = v.stumm; v.stumm = true; var gut := true; for t: Dictionary in l: gut = v.reparieren(t.slot, "selbst", moped) and gut
		v.stumm = war; _stats.clear(); _raum_neu(); Game.save(); _wieder(s); _melde(("%s ist wieder in Ordnung." % l[0].name if l.size() == 1 else "Alles wieder gerade.") if gut else "Das ging nicht. Reicht dein Geld?", "" if gut else "ui_fehler"))
func _pflege_info(x: Dictionary) -> void:
	raum.blick((x.slots as Array).filter(func(s: String) -> bool: return _drin(s) != "")[0] if (x.slots as Array).any(func(s: String) -> bool: return _drin(s) != "") else "ganz"); _tafel_an(x.name, x.was + "."); _satz(x.folge)
	_t_zeilen.add_child(B.luft(0, 4)); var v := B.Vergleich.new("Zustand"); _t_zeilen.add_child(v); var h := clampf(1.0 - float(x.anteil) / 1.6, .06, 1.0); v.setze(h, h, x.wort, "", true); if frei: return
	if x.mittel == "": _satz("Kostet nichts, dauert ein paar Sekunden.")
	elif x.da: _satz("%s reicht noch für %d Mal." % [x.mittel_name, _pan().mittel(x.mittel)])
	else:
		var m: Array = load("res://scripts/bike/verschleiss.gd").daten().mittel[x.mittel]; var p := int(m[1]); _satz("Dafür brauchst du %s. Einmal kaufen reicht für %d Mal." % [x.mittel_name, int(m[2])], "wichtig"); if p > _geld_da(): _satz("Dir fehlen %s." % Stil.geld(p - _geld_da()), "schlecht")
		_tun("Kaufen", _mittel_kauf.bind(x.mittel, "Pflege", "p:" + x.id), Stil.geld(p), p <= _geld_da()); return
	_tun("Machen", _pflegen.bind(x))
func _pflegen(x: Dictionary) -> void:
	if not _kann(): return
	_handgriff({art = "pflege", punkt = x.id, slot = (x.slots as Array)[0], teil = _drin((x.slots as Array)[0])}, x.was, clampf(float(x.sekunden) * .5, 2.0, 4.0), func() -> void:
		var ok: bool = _pan().pflegen(x.id, moped); Game.save(); _seite("Pflege", "p:" + x.id); if ok: Stil.ton("ui_erfolg"); _melde("Erledigt. Das hält wieder eine Weile."))
## EIN Weg fuer jede Handarbeit: Bewegung zeigen, danach buchen. Bricht jemand ab, ist nichts passiert. Solange die Szene fehlt, laeuft ein einfacher Balken
const SZENE := "res://scripts/ui/schraub_szene.gd"
var _szene: Object; var _pflege_dauer := 3.0; var _pflege_balken: B.Balken; var _buchen := Callable()
func _szene_da() -> bool: return _szene != null and is_instance_valid(_szene)
func _handgriff(auftrag: Dictionary, was: String, sek: float, buchen: Callable) -> void:
	if _pflegt >= 0.0 or _szene_da(): return
	klicks += 1; var S: Variant = load(SZENE) if ResourceLoader.exists(SZENE) else null
	if S is GDScript and S.can_instantiate():
		var n: Object = S.new(); _szene = n; n.fertig.connect(func(ok: bool) -> void:
			if _szene != n: return
			_szene = null; if ok: buchen.call()
			else: _text_weg(); teil = ""; _seite(seite, _zuletzt)
			_kartons(), CONNECT_ONE_SHOT)
		n.gleich = false; n.start(raum, moped, auftrag); return
	_buchen = buchen; _pflegt = 0.0; _pflege_dauer = sek; _tun("", Callable(), ""); B.leeren(_t_zeilen); _satz(was + " ...", "wichtig"); _pflege_balken = B.Balken.new(12); _t_zeilen.add_child(_pflege_balken); Stil.ton("ratsche")
## Tuning geht denselben Weg wie jede Handarbeit: erst der Film, dann wird gebucht (Esc: nichts passiert, Taste: gleich fertig). Das groesste Teil ganz, hoechstens
## vier weitere im Schnitt mit je unter 4 s. Ohne Film: weniger Bewegung, nur abgenommen, Raum ohne Moped
const WUCHT: Array[String] = ["zylinder", "motor", "verkleidung", "auspuff", "kruemmer", "endtopf", "akku", "felgen", "reifen", "gabel", "daempfer", "schwinge", "vergaser", "getriebe", "kupplung", "controller", "lenker", "sitzbank", "tank", "bremsen", "luftfilter", "scheinwerfer", "kette", "kerze", "ritzel", "primaer"]
var _gefilmt := false; var _im_film := false
const AUTO_FILM := ["reifen", "felgen", "bremsen", "stabi", "spoiler", "scheinwerfer", "ruecklicht", "spiegel", "kennzeichen"]          ## beim Auto nur, wo er davor stehen kann. Fuer Sitz und Lenkrad muesste er durch die Tuer
func _einbaufilm(l: Array, buchen: Callable, slot := "") -> void:
	var t := []; for i: String in l: var q := slot if slot != "" else str(U.teil(i).get("slot", "")); if q != "" and not i.ends_with("_ohne") and (_bike() != "rocks" or q in AUTO_FILM): t.append([q, i])
	if t.is_empty() or Stil.ruhig or raum == null or raum.visual == null or not raum.is_inside_tree() or not ResourceLoader.exists(SZENE) or not (load(SZENE) as GDScript).can_instantiate(): buchen.call(); return
	if _pflegt >= 0.0 or _szene_da(): return
	t.sort_custom(func(x: Array, y: Array) -> bool: var p := WUCHT.find(x[0]); var o := WUCHT.find(y[0]); return (p if p >= 0 else 99) < (o if o >= 0 else 99)); if raum.einbau_laeuft(): raum.einbau_ende()
	if _vorschau != "": _vorschau = ""; raum.moped(_bike(), _cfg_vor())          # die Vorschau haette das neue Teil schon dran
	_vt = 0.0; _einbau_teil(t.slice(0, 5), 0, buchen)
func _einbau_teil(t: Array, k: int, buchen: Callable) -> void:
	raum.bereit(_bike(), t[k][0], t[k][1]); var n: Object = load(SZENE).new(); _szene = n; _im_film = true; n.fertig.connect(func(ok: bool) -> void:
		if _szene != n: return
		_szene = null; _im_film = false
		if not ok: _raum_zurueck(); _text_weg(); teil = ""; _seite(seite, _zuletzt)          # teil leer: sonst haelt _seite die Zeile fuer schon gewaehlt, und der Knopf bleibt tot
		elif k + 1 < t.size() and not n.uebersprungen: _einbau_teil(t, k + 1, buchen); return
		else: _gefilmt = true; buchen.call(); _gefilmt = false; _sperre = Time.get_ticks_msec() + 400
		_kartons(), CONNECT_ONE_SHOT)
	var c := U.mit(_cfg_vor(), t.slice(0, k).map(func(q: Array) -> String: return q[1])); if k > 0: raum.moped(_bike(), c)          # innen. Was im Schnitt davor dran kam, ist jetzt dran
	n.gleich = k > 0; n.start(raum, _bike(), {art = "anbauen", slot = t[k][0], teil = t[k][1], neu = true, mini = k > 0, cfg = c})
var _sperre := 0          ## Wer den Film mit Enter ueberspringt und einmal zu oft drueckt, nimmt das neue Teil sonst gleich wieder ab
## Der Film merkt sich, wie hell der Text unten war. War seine Zeit inzwischen um, macht ihn sonst keiner mehr aus
func _text_weg() -> void: if _mt <= 0.0: _text.modulate.a = 0.0
func _raum_zurueck() -> void: _vorschau = ""; if raum: raum.moped(_bike(), _cfg_vor()); if teil != "": _vt = .16
func _pflege_schritt(dt: float) -> void:
	_pflegt += dt; if is_instance_valid(_pflege_balken): _pflege_balken.setze(_pflegt / _pflege_dauer, _pflegt / _pflege_dauer, true)
	if _pflegt < _pflege_dauer: return
	_pflegt = -1.0; var b := _buchen; _buchen = Callable(); if b.is_valid(): b.call(); _kartons()

# ------------------------------------------------------------------ Pakete: Zeilen, Auspacken, Bestellen, Abbestellen
## Zeilen fuer Pakete. alles = false: nur was da ist und ausgepackt werden will (Werkstatt), sonst auch, was unterwegs ist und in keiner anderen Zeile steht
func _paketzeilen(alles := false) -> void:
	if frei or kunde != "": return
	var b: Node = Best.hol(); for e: Dictionary in b.da(): var z := _wahl(Zeile.new("Paket auspacken", _paketname(e), "", 30), "k:%d" % e.nr, _paket_info.bind(e.nr)); z.set_meta("paket_da", true)
	if alles: for e: Dictionary in b.unterwegs(): if e.art != "ersatz" or e.moped != moped: _wahl(Zeile.new(_paketname(e), b.rest_wort(e), "", 30), "k:%d" % e.nr, _paket_info.bind(e.nr)).set_meta("paket", e.nr)
static func _paketname(e: Dictionary) -> String: return e.name + (" (%s)" % Best.kurz(e.moped) if e.moped != "" and Game.state.bikes.size() > 1 else "")
func _paket_info(nr: int) -> void:
	var b: Node = Best.hol(); var e: Dictionary = b.finde(nr); if e.is_empty(): _tafel_aus(); return
	raum.blick("ganz"); _tafel_an(e.name, "Für %s." % _name(e.moped) if e.moped != "" else "Zum Pflegen."); if e.da: _satz("Dein Paket ist da. Danach liegt alles im Regal."); _tun("Auspacken", _auspacken.bind(nr)); return
	_satz("%s. Du kannst so lange fahren, dein Handy meldet sich." % b.rest_wort(e)).set_meta("paket", nr); _knopf(_t_zeilen, "Abbestellen", "normal", _abbestelle.bind(nr, "")); _tun("")
func _auspacken(nr: int) -> void:
	var b: Node = Best.hol(); var e: Dictionary = b.finde(nr); if not _kann() or e.is_empty() or not e.da: return
	if e.moped != "" and e.moped != moped and Game.state.bikes.has(e.moped): moped = e.moped; _vor.clear(); teil = ""; _besitz_.clear(); U.bereit(moped); _raum_neu()          # dort wird es gleich gebraucht
	_handgriff({art = "auspacken", slot = e.slot, teil = e.id if e.art == "teil" else _drin(e.slot), mittel = e.id if e.art == "mittel" else "", groesse = e.groesse}, "Auspacken", 3.0, func() -> void:
		if not b.ausgepackt(nr): _seite(seite); return
		_besitz_.clear(); if e.art == "teil" and seite != "Pflege": _zum_teil(e.id); _melde("Liegt im Regal. Jetzt einbauen?"); return
		teil = ""; _seite(seite, _merk(e.slot) if e.art == "ersatz" else ""); _melde({ersatz = "Ausgepackt. Jetzt kannst du es anbauen.", teil = "Liegt im Regal. Einbauen kannst du es in der Werkstatt.", mittel = "Steht im Regal."}[e.art]))
func _bestelle(w: Dictionary, merke: String) -> void:
	klicks += 1; if not _kann(): return
	var b: Node = Best.hol(); var nr: int = b.bestelle(w); if nr == 0: _melde(b.letzter_grund, "ui_fehler"); return
	teil = ""; _seite(seite, merke); _melde("Bestellt. Kommt in rund 5 Minuten.")
func _abbestelle(nr: int, merke: String) -> void:
	klicks += 1; var b: Node = Best.hol(); var e: Dictionary = b.finde(nr); if not b.abbestellen(nr): _melde(b.letzter_grund, "ui_fehler"); return
	teil = ""; _seite(seite, merke); _melde("Abbestellt. %s sind zurück." % Stil.geld(e.preis + e.versand))
## Kartons stehen sichtbar in der Garage, solange sie nicht ausgepackt sind
func _kartons() -> void:
	if raum == null or frei or not ResourceLoader.exists(SZENE): return
	var S: Variant = load(SZENE); if S is GDScript and S.can_instantiate() and S.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "pakete"): S.pakete(raum, Best.hol().da().map(func(e: Dictionary) -> Dictionary: return {slot = e.slot, teil = e.id if e.art == "teil" else "", groesse = e.groesse}))
## Etwas ist gekommen, waehrend die Garage offen ist
var _paket_t := 0.0; var _paket_neu := false
func _paket_takt(dt: float) -> void:
	if raum == null: return                                                                    # Bildschirm geht gerade zu
	if _paket_neu and not _szene_da() and _pflegt < 0.0: _paket_neu = false; _kartons(); if kunde == "" and suche == "" and _lauf < 0.0 and (seite == "Pflege" or seite == "Laden" and (gruppe == "ersatz" or offen != "") or seite == "Werkstatt" and (gruppe == "" or teil != "" and _drin(p_slot(teil)) == teil)): var y := _lr.scroll_vertical; teil = ""; _seite(seite, _zuletzt); _lr.set_deferred("scroll_vertical", y)
	_paket_t -= dt; if _paket_t > 0.0: return
	_paket_t = 1.0; var b: Node = Best.hol(); if (b.unterwegs() as Array).is_empty(): return
	for c: Node in _ll.get_children() + _t_zeilen.get_children():
		if not c.has_meta("paket"): continue
		var e: Dictionary = b.finde(int(c.get_meta("paket"))); if e.is_empty(): continue
		if c is Zeile:
			var u: String = _mit_paket(c.get_meta("wort"), e) if c.has_meta("wort") else b.rest_wort(e)
			if c.unter != u: c.unter = u; c.queue_redraw()
		elif c is Label:
			var i: int = c.text.find("Kommt"); if i < 0: i = c.text.find("Gleich da")
			if i >= 0: c.text = c.text.left(i) + b.rest_wort(e) + c.text.substr(c.text.find(".", i))

# ------------------------------------------------------------------ Laden: Pflege und Ersatzteile. Was heute da ist, nimmst du gleich mit, der Rest wird bestellt
func _ersatz_laden(k: String) -> void: klicks += 1; gruppe = "ersatz"; offen = ""; teil = ""; _reiter.setze(_seiten.find("Laden"), false); _seite("Laden", "e:" + k)
func _ersatz() -> void:
	_heft(); _kopf_links("Pflege und Ersatzteile", "Alles, was sich abnutzt."); offen = ""; var ver: GDScript = load("res://scripts/bike/verschleiss.gd"); var m: Dictionary = ver.daten().mittel; var braucht := {}; var b: Node = Best.hol()
	for x: Dictionary in _pan().pflege(moped): if str(x.mittel) != "": braucht[x.mittel] = true
	for t: Dictionary in _rep_liste().filter(_rep_noetig): if not t.schoenheit or _pan().braucht_teil(t.slot, moped): _ersatz_zeile(t)                 # Kratzer und Krummes richtest du selbst, dafuer gibt es nichts zu kaufen
	for k: String in m: if braucht.has(k): _wahl(Zeile.new(m[k][0], "Du hast noch %d Mal" % _pan().mittel(k) if _pan().mittel(k) > 0 else "Ist leer", Stil.geld(int(m[k][1])), 30), "e:mittel:" + k, _mittel_info.bind(k, m[k]))
	for t: Dictionary in _rep_liste(): if not _rep_noetig(t): _ersatz_zeile(t)
func _ersatz_zeile(t: Dictionary) -> void:
	var b: Node = Best.hol(); var n := int(t.get("ersatzteile", 0)); var p: Dictionary = b.fuer("ersatz", moped, t.slot); var w := _rep_wort(t); var z := Zeile.new(t.name, w, Stil.geld(_ersatz_preis(t.slot, "normal")), 30)
	z.unter = "%s, %d im Regal" % [w, n] if n > 0 else _mit_paket(w, p) if not p.is_empty() else w if b.auf_lager("ersatz", t.slot, moped) else w + ", nur bestellen"; if not p.is_empty() and n <= 0: z.set_meta("paket", p.nr); z.set_meta("wort", w)
	z.matt = w == "Gut" and z.unter.ends_with("bestellen"); _wahl(z, "e:" + t.slot, _ersatz_info.bind(t)).rot = w == "Kaputt"
func _mittel_info(k: String, m: Array) -> void:
	_tafel_an(m[0], "Reicht für %d Mal." % int(m[2])); for x: Dictionary in _pan().pflege(moped): if str(x.mittel) == k: _satz("%s: %s." % [x.name, x.was])
	_satz("Du hast noch %d Mal." % _pan().mittel(k)); if int(m[1]) > _geld_da(): _satz("Dir fehlen %s." % Stil.geld(int(m[1]) - _geld_da()), "schlecht")
	_tun("Kaufen", _mittel_kauf.bind(k, "Laden", "e:mittel:" + k), Stil.geld(int(m[1])), int(m[1]) <= _geld_da())
func _mittel_kauf(k: String, zurueck_: String, merke: String) -> void:
	klicks += 1; if _kann() and _pan().mittel_kaufen(k): Game.save(); _seite(zurueck_, merke); _melde("%s gekauft." % load("res://scripts/bike/verschleiss.gd").daten().mittel[k][0])
var _guete := "normal"
## Alle Plaetze, die diese Reparatur braucht (zum Kolbenfresser gehoert der Zylinder), sonst nur der eine
func _ersatz_plaetze(slot: String) -> Array: var l: Array = Best.hol().fehlende(slot, moped); return l if not l.is_empty() else [slot]
func _ersatz_preis(slot: String, guete: String) -> int:
	var n := 0; for s: String in _ersatz_plaetze(slot): n += int(_pan().preis_ersatzteil(s, moped, guete))
	return n
func _ersatz_info(t: Dictionary) -> void:
	raum.blick(t.slot); var b: Node = Best.hol(); var l: Array = _pan().angebote(t.slot, moped); if l.is_empty(): _tafel_an(t.name, "Gibt es gerade nicht."); return
	if not l.any(func(a: Dictionary) -> bool: return a.guete == _guete): _guete = "normal"
	var p: Dictionary = b.fuer("ersatz", moped, t.slot); var lager: bool = b.auf_lager("ersatz", t.slot, moped); var name_: String = b.stueck(t.slot, moped); for s: String in _ersatz_plaetze(t.slot): if s != t.slot: name_ += " und " + U.slot_name(s)
	_tafel_an(name_, "Fährt sich gleich, hält nur verschieden lang."); var v := B.Vergleich.new("Haltbarkeit"); _rv.add_child(v); var zeige := func() -> void:
		var a: Dictionary = l.filter(func(q: Dictionary) -> bool: return q.guete == _guete)[0]; var h := clampf(sqrt(float(a.haltbar) * float(a.zustand)) / 1.5, .05, 1.0); v.setze(1.0 / 1.5, h, "", "%d %%" % roundi(float(a.haltbar) * float(a.zustand) * 100)); B.leeren(_t_zeilen)
		var preis := _ersatz_preis(t.slot, _guete); var o: Dictionary = b.angebot(_rep_wunsch(t.slot, _guete)); if not lager: preis = o.summe
		var arm: bool = preis > _geld_da() and not a.kredit; if arm: _satz("Dir fehlen %s." % Stil.geld(preis - _geld_da()), "schlecht")
		elif preis > _geld_da(): _satz("Was dir fehlt, wird angeschrieben.", "wichtig")
		if lager: _satz("Ist heute da. Du nimmst es gleich mit."); _tun("Kaufen", _ersatz_kauf.bind(t, a), Stil.geld(preis), not arm)
		elif not p.is_empty(): _satz("Dein Paket ist da." if p.da else "Ist unterwegs. %s." % b.rest_wort(p), "wichtig").set_meta("paket", p.nr); _tun("Auspacken" if p.da else "", _auspacken.bind(p.nr) if p.da else Callable())
		else: _satz("Heute nicht im Laden. Bestellt ist es in rund 5 Minuten da, %d € Versand sind dabei." % o.versand); _tun("Bestellen", _bestelle.bind(_rep_wunsch(t.slot, _guete), "e:" + t.slot), Stil.geld(preis), not arm)
	var w := B.auswahl("Qualität", "", _guete, l.map(func(a: Dictionary) -> Array: return [a.guete, a.name]), func(x: String) -> void: _guete = x; zeige.call()); w.custom_minimum_size = Vector2(300, 58); _rv.add_child(w); zeige.call()
func _ersatz_kauf(t: Dictionary, a: Dictionary) -> void:
	klicks += 1; if not _kann(): return
	var gut := true; for s: String in _ersatz_plaetze(t.slot): gut = _pan().teil_kaufen(s, moped, a.guete) and gut
	Game.save(); if gut: _seite("Laden", "e:" + t.slot); _melde("%s liegt im Regal. Anbauen kannst du es unter Pflege." % t.name)
	else: _melde("Das ging nicht. Reicht dein Geld?", "ui_fehler")

# ================================================================== PRUEFSTAND
static func _wheelie(c: Dictionary) -> String: var e: GDScript = load("res://scripts/core/input_setup.gd"); return Dyno.wheelie_art(c).replace("Shift", e.label("kupplung")) + "." + (" Zu steil? %s antippen." % e.label("bremse") if Game.elektrisch(str(c.get("bike", ""))) else " " + Dyno.wheelie_grund(c))
func _pruefstand() -> void:
	var bau: Array = Satz.baustelle(_cfg()) if kunde == "" and not frei else []                      # springt nicht an: kein Lauf, sondern zeigen, was fehlt
	if not bau.is_empty(): _kopf_links("Prüfstand", "Hier läuft es erst, wenn alles drin ist"); _bau_zeile(bau); _bau_info(); return
	_kopf_links("Prüfstand", "Verglichen mit %s." % ("Serie" if _gegen == "serie" else "dem letzten Lauf")); var c := _cfg(); var st := _stat(c); var alt := _gegen_cfg(); var se := _stat(alt); var y := 0.0
	for k: Array in WERTE:
		var w := B.Vergleich.new(k[1], 25); var m := B.rand(64, 5, int(70 + (190.0 + y) * Stil.SCHRAEGE), 5); m.add_child(w); _ll.add_child(m); y += 62.0; var a := _w01(k, se); var n := _w01(k, st); var gleich := _wt(k, se[k[0]]) == _wt(k, st[k[0]]); w.setze(a, n if not gleich else a, _wt(k, se[k[0]]) if gleich else _wt(k, se[k[0]]).get_slice(" ", 0), "" if gleich else _wt(k, st[k[0]]), true)
	_ll.add_child(B.luft(0, 14)); _add(Zeile.new("Prüflauf starten", "", "", 34, 58), "lauf", _lauf_an); _add(Zeile.new("Vergleichen mit", "", "Serie" if _gegen == "serie" else "Letzter Lauf", 28, 50), "v", func() -> void: _gegen = "letzter" if _gegen == "serie" and _cfg().get("pruefung") is Dictionary else "serie"; _seite("Prüfstand", "v"))
	var rat := []; if kunde == "" and not frei: for s: String in ["zylinder", "auspuff"]: if rat.is_empty() and _drin(s) != "": rat = U.passt_dazu(c, _drin(s), _habe)
	if not rat.is_empty(): _add(Zeile.new("Da geht noch mehr", "Es fehlt: " + U.name_von(rat[0]), "", 28), "rat", _zum_teil.bind(rat[0]))
	_tafel_an("%s PS, %d km/h" % [Stil.komma(st.ps), roundi(st.vmax)], _wheelie(c), false, minf(700.0, size.x - 1000.0)); _kurve = T2.Kurve.new(); _kurve.custom_minimum_size = Vector2(300, minf(560.0, size.y - 480.0)); _rv.add_child(_kurve); raum.blick("auspuff"); var ku := _kurve; _warte.append(func() -> void: ku.setze(Dyno.curve(c), Dyno.curve(alt), "Jetzt", "Serie" if _gegen == "serie" else "Letzter Lauf"))
static func _w01(k: Array, s: Dictionary) -> float: return clampf(float(s[k[0]]) / k[5], .02, 1.0) if k[4] > 0 else clampf(1.15 - float(s[k[0]]) / k[5], .02, 1.0)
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
	var c := _cfg(); var s := _stat(c); _melde("%s PS und %d km/h Spitze." % [Stil.komma(s.ps), roundi(s.vmax)]); if not frei and kunde == "": c.pruefung = {parts = c.parts.duplicate(), setup = c.get("setup", {}).duplicate() if c.get("setup") is Dictionary else {}}; Game.save()
func _ton_weg() -> void:
	if is_instance_valid(_ton): _ton.queue_free()
	_ton = null; _st = null

# ================================================================== KUNDEN: fremde Mopeds nach Wunsch umbauen
func _kunden() -> void:
	_kopf_links("Kunden", "Leute bringen dir ihr Moped. Du baust um, sie zahlen."); _tafel_aus(); raum.blick("ganz"); var l: Array = jobs.kunden.orders() if jobs and jobs.get("kunden") else []
	if l.is_empty(): _t_leer("Gerade steht niemand vor der Tür. Schau später noch mal rein."); return
	for o: Dictionary in l: _wahl(Zeile.new(o.titel, "%s, %s" % [o.name, o.moped_name], Stil.geld(o.lohn), 30), "k:" + o.id, _kunde_info.bind(o))
func _ziele(o: Dictionary) -> void: for z: Dictionary in o.ziele: _satz("%s %s (%s)" % ["Fertig:" if z.ok else "Offen:", z.text, z.ist], "" if z.ok else "wichtig")
func _kunde_info(o: Dictionary) -> void:
	_tafel_an(o.titel, "„%s“" % o.text); _satz("%s, %s" % [o.name, o.info]); _ziele(o); _satz("Geld für Teile: %s" % Stil.geld(o.rest)); _satz("Zeit: noch %d Tage" % o.frist if o.frist != 1 else "Zeit: noch 1 Tag")
	if o.status != "an": var k := _knopf(_t_zeilen, "Ablehnen", "leise", func() -> void: jobs.kunden.ablehnen(o.id); _seite("Kunden")); k.set_meta("zeig", "")
	_tun("Annehmen" if o.status != "an" else "Weitermachen", _kunde_auf.bind(o.id), Stil.geld(o.lohn), not frei)
func _order() -> Dictionary:
	if jobs == null or not jobs.get("kunden"): return {}
	for o: Dictionary in jobs.kunden.orders(): if o.id == kunde: return o
	return {}
func _kunde_auf(id: String) -> void:
	if not _kann(): return
	for o: Dictionary in jobs.kunden.orders(): if o.id == id and o.status != "an" and not jobs.kunden.annehmen(id): _melde(str(jobs.kunden.get("meldung")), "ui_fehler"); return
	kunde = id; gruppe = ""; offen = ""; teil = ""; _seiten = ["Auftrag", "Werkstatt", "Laden"]; _reiter.namen = _seiten; _reiter.i = 0; _reiter._b = 0.0; _reiter.neu(); _vor.clear(); _stats.clear(); _besitz_.clear(); U.bereit(_bike()); _raum_neu(); raum.blick("ganz"); _seite("Auftrag")
func _kunde_zu() -> void: var id := kunde; kunde = ""; _seiten = _meine_seiten(); _reiter.namen = _seiten; _reiter.i = _seiten.find("Kunden"); _reiter._b = 0.0; _reiter.neu(); gruppe = ""; offen = ""; teil = ""; _vor.clear(); _besitz_.clear(); _raum_neu(); raum.blick("ganz"); _seite("Kunden", "k:" + id)
func _auftrag() -> void:
	var o := _order(); if o.is_empty(): _kunde_zu.call_deferred(); return
	_kopf_links("Auftrag", "%s, %s" % [o.name, o.moped_name]); raum.blick("ganz")
	if o.typ == "reparatur": for v: Dictionary in jobs.kunden.verdacht(kunde): _wahl(Zeile.new(v.name, "Schon geprüft" if v.geprueft else "Noch nicht geprüft", Stil.geld(v.preis), 30), "v:" + v.slot, _verdacht_info.bind(v, ""))
	else: _add(Zeile.new("Umbauen", "Bis alles fertig ist", "", 32), "um", func() -> void: _reiter.setze(1))
	_wahl(Zeile.new("Moped zurückgeben", "Fertig" if o.ok else "Noch nicht fertig", "", 32), "ab", _auftrag_info.bind(o)); _add(Zeile.new("Später weitermachen", "", "", 28, 50), "zu", _kunde_zu); _auftrag_info(o)
func _auftrag_info(o: Dictionary) -> void: _tafel_an(o.titel, "„%s“" % o.text); _ziele(o); _satz("Geld für Teile: %s" % Stil.geld(o.rest)); _tun("Zurückgeben", _abgeben, Stil.geld(o.lohn), o.ok)
func _verdacht_info(v: Dictionary, fund: String) -> void:
	raum.blick(v.slot); var o := _order(); _tafel_an(v.name, "„%s“" % o.get("text", "")); if fund != "": _satz(fund, "wichtig")
	_satz("Prüfen kostet nichts. Wer gleich das richtige Teil tauscht, bekommt mehr Trinkgeld."); var k := _knopf(_t_zeilen, "Prüfen", "normal", func() -> void: Stil.ton("ratsche"); raum.funken(v.slot); _verdacht_info(v, jobs.kunden.pruefen(kunde, v.slot)); var f := erster(_t_zeilen); if f: f.grab_focus()); k.set_meta("zeig", ""); _tun("Austauschen", _tauschen.bind(v), Stil.geld(v.preis))
func _tauschen(v: Dictionary) -> void:
	klicks += 1; if int(v.preis) > _geld_da(): _tauschen_buchen(v)          # das Geld reicht nicht: gleich sagen, nicht erst schrauben
	else: _einbaufilm([_drin(v.slot)], _tauschen_buchen.bind(v), str(v.slot))
func _tauschen_buchen(v: Dictionary) -> void:
	var ok: bool = jobs.kunden.tauschen(kunde, v.slot); _seite("Auftrag", "v:" + v.slot)
	if ok:
		if _gefilmt: raum.blick(v.slot); raum.funken(v.slot); Stil.ton("teil_einbau")
		else: raum.einbau([v.slot], _helfer(v.slot))
		_melde("%s ist getauscht." % v.name)
	else: _melde(str(jobs.kunden.get("meldung")), "ui_fehler")
## Kundenteile: Serienteile kosten den Ersatzteil-Preis, Teile aus deinem Regal nichts
func _anfang_von(s: String) -> String: return str((jobs.kunden._hol(kunde).get("anfang", {}) as Dictionary).get(s, ""))
func _kundenpreis(id: String) -> int:
	var p := U.teil(id); var s := str(p.slot); if s in jobs.kunden.eingebaut(kunde) and _anfang_von(s) == id: return 0
	if _im_lager(id): return 0
	return int(p.get("price", 0)) if int(p.get("price", 0)) > 0 else int(jobs.kunden.W.ersatz(s))
func _kann_ab(s: String, ohne: String) -> bool: return s in jobs.kunden.eingebaut(kunde) and _anfang_von(s) == ohne
func _kunde_anbauen(ids: Array, zeile: String) -> void:
	var l := U.kette(_cfg(), ids, _habe); if l.is_empty(): _melde("Das ist schon dran."); return
	if _preis(l) > _geld_da(): _melde("Dir fehlen %s." % Stil.geld(_preis(l) - _geld_da()), "ui_fehler"); return
	_einbaufilm(l, _kunde_buchen.bind(l, zeile))
func _kunde_buchen(l: Array, zeile: String) -> void:
	for i: String in l:
		for q: Dictionary in Mot.missing(_cfg(), i): jobs.kunden.einbauen(kunde, q.id, "neu")                  # gleiches Fach: Zwischenstufe wird gleich wieder verrechnet
		var s := str(U.teil(i).slot); var ok: bool = jobs.kunden.ausbauen(kunde, s) if s in jobs.kunden.eingebaut(kunde) and _anfang_von(s) == i else jobs.kunden.einbauen(kunde, i, "lager" if _im_lager(i) else "neu")
		if not ok: _melde(str(jobs.kunden.get("meldung")), "ui_fehler"); _stats.clear(); _besitz_.clear(); _raum_neu(); _seite(seite, "t:" + zeile); return
	_stats.clear(); _nach_einbau(l, zeile); _melde("Alles erfüllt. Gib das Moped zurück!" if jobs.kunden.check(kunde).ok else "%s ist drin." % U.name_von(l[-1]))
func _abgeben() -> void: klicks += 1; if jobs.kunden.deliver(kunde): Stil.ton("kasse"); _kunde_zu(); _melde("Moped übergeben. Der Lohn ist auf deinem Konto.")
