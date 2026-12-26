extends RefCounted
## GESTALTUNG an einer Stelle: Farben, Schriften, Zahlenformate, Bewegung. Alles statisch.
##   const Stil := preload("res://scripts/ui/stil.gd")
## Wie man Knoepfe, Listen, Tafeln, Hinweise und Balken benutzt: Kopf von bausteine.gd und zeichnen.gd.
## Seit 0.2.2 gilt der Entwurf "Rennspiel": VIER Farben (Papier, Russ, Ortsschild, Rot), eine Schraege von 11 Grad, sonst nichts.
##   Keine Rundungen, keine Rahmen, keine durchsichtigen Kaesten, keine Verlaeufe, keine Sperrschrift, kein Symbol neben jedem Wort.
##   Gewaehlt = fester Balken in Papier mit Schrift in Russ. Gelb nur fuer Weg und Ziel, Rekord, Gewinn. Rot nur fuer Verlust, Geld weg, roten Drehzahlbereich.
## Bezugsgroesse 1920x1080 (canvas_items streckt).

const PAPIER := Color("#f6f3ea")         ## Schrift auf Bild, gewaehlter Balken, Taste
const RUSS := Color("#15140f")           ## Schrift auf Papier und Gelb, feste Menueflaechen
const SCHILD := Color("#ffd400")         ## Ortsschild: Weg und Ziel, Rekord, Gewinn im Balken
const ROT := Color("#e5341d")            ## Verlust, Geld weg, roter Drehzahlbereich
const SCHRAEGE := .194                    ## tan 11 Grad: jede schraege Kante, gleich schraeg wie die Schrift
const LEISE := .56                        ## Deckkraft fuer Nebensachen auf fester Flaeche
const AUS := .36                          ## Deckkraft fuer das, was nicht geht

const NACHT := Color("#0d0c09")          ## hinter allem
const GRUND := RUSS                      ## Bildschirmgrund
const FLAECHE := Color("#1e1d17")        ## Tafel auf Grund
const FLAECHE2 := Color("#2a2821")       ## Knopf in Ruhe
const FLAECHE3 := Color("#46443a")       ## Schiene hinter Balken und Reglern
const LINIE := Color(.965, .953, .918, .12)
const TEXT := PAPIER
const TEXT2 := Color("#c0bcae")          ## Saetze neben der Hauptsache
const TEXT3 := Color("#827f73")          ## gesperrt
const AKZENT := SCHILD
const AKZENT_HELL := SCHILD
const AUF_AKZENT := RUSS                 ## Schrift auf Gelb oder Papier
const GUT := PAPIER                      ## alles in Ordnung braucht keine Farbe
const GEWINN := SCHILD                   ## was dazukommt
const SCHLECHT := Color("#ff5a41")       ## Rot als Schrift auf Dunkel (ROT ist fuer Flaechen)
const WARNUNG := SCHILD
const POLIZEI := Color("#3f7fe0")        ## nur der Punkt auf der Karte

const R := 0                              ## Ecken sind hart
const KURZ := .09                         ## Balken wandert zur naechsten Zeile
const MITTEL := .14                       ## Balken oder Meldung kommt vom Rand
const LANG := .18                         ## Vergleichsbalken

## Barrierefreiheit, gesetzt aus Game.settings (einstellungen.gd: anwenden)
static var ruhig := false                 ## weniger Bewegung: Uebergaenge ohne Verschieben, kein Blinken
static var kontrast := false              ## dunklere Flaechen hinter Schrift
static var farben := "normal"             ## normal | rot_gruen | blau_gelb  (andere Statusfarben bei Farbsehschwaeche)
static func gut() -> Color: return GUT
static func gewinn() -> Color: return GEWINN if farben != "blau_gelb" else Color("#7fe0ff")
static func schlecht() -> Color: return SCHLECHT if farben != "rot_gruen" else Color("#ff8a3a")
static func verlust() -> Color: return ROT if farben != "rot_gruen" else Color("#d8620f")          ## Flaeche
static func status(x: float) -> Color: return schlecht().lerp(WARNUNG, clampf(x * 2.0, 0, 1)).lerp(gut(), clampf(x * 2.0 - 1.0, 0, 1))

static var _f := {}
static var _boxen := {}
static var _thema: Theme

# ---------------------------------------------------------------- Schriften
static func _tag(s: String) -> int: return TextServerManager.get_primary_interface().name_to_tag(s)
static func _var(datei: String, staerke := 0, ziffern := false, sperr := 0) -> Font:
	var k := "%s/%d/%s/%d" % [datei, staerke, ziffern, sperr]
	if _f.has(k): return _f[k]
	var v := FontVariation.new(); var p := "res://assets/ui/fonts/%s.ttf" % datei
	v.base_font = load(p) if ResourceLoader.exists(p) else ThemeDB.fallback_font
	if staerke > 0: v.variation_opentype = {_tag("wght"): staerke}
	if ziffern: v.opentype_features = {_tag("tnum"): 1}
	if sperr != 0: v.spacing_glyph = sperr
	_f[k] = v; return v
## ANYBODY (schraeg, breit): Zahlen, Woerter zum Anwaehlen, Ueberschriften. Achsen: breit 50..150, stark 100..900. Ziffern immer gleich breit.
static func any(breit := 96, stark := 800) -> Font:
	var k := "any/%d/%d" % [breit, stark]
	if _f.has(k): return _f[k]
	var v := FontVariation.new(); v.base_font = load("res://assets/ui/fonts/anybody_italic.ttf"); v.variation_opentype = {_tag("wdth"): breit, _tag("wght"): stark}; v.opentype_features = {_tag("tnum"): 1}
	v.fallbacks = [satz()] as Array[Font]; _f[k] = v; return v
static func wort() -> Font: return any(108, 900)                                  ## Wheelie, Ortsname, Schriftzug
static func titel() -> Font: return any(96, 900)                                   ## Ueberschrift, gewaehlte Zeile
static func liste() -> Font: return any(96, 800)                                   ## Zeilen, Zahlen, was man tun kann
static func schmal() -> Font: return any(84, 800)                                  ## lange Woerter, Preise in Listen
## BLINKER: kurze Saetze, Strassennamen, Einheiten. Neue Bildschirme: nie unter 24 px
static func satz() -> Font: return _var("blinker_600", 0, true)
static func satz_leise() -> Font: return _var("blinker_400", 0, true)
## Alte Namen (Garage, Haendler, Handy ... bis sie neu gebaut sind). Sie zeigen auf dieselben zwei Schriften und bringen einen Ausgleich fuer
## die andere Zeichenbreite mit, den zeichnen.gd beim Schreiben einrechnet: Groesse 15 sieht aus wie frueher 15. In neuem Code nicht benutzen.
static func _alt(name_: String, f: Font, faktor: float) -> Font:
	var k := "alt/" + name_
	if _f.has(k): return _f[k]
	var v := f.duplicate() as Font; v.set_meta("mal", faktor); _f[k] = v; return v
static func mal(f: Font) -> float: return f.get_meta("mal", 1.0)
static func inter(staerke := 450) -> Font: return _alt("inter", satz_leise(), 1.12) if staerke < 540 else _alt("inter_fett", satz(), 1.12)
static func inter_zahl(staerke := 550) -> Font: return inter(staerke)
static func gross() -> Font: return _alt("gross", titel(), .80)
static func schraeg() -> Font: return _alt("schraeg", liste(), .80)
static func kopf() -> Font: return _alt("kopf", satz(), 1.0)
static func zahl() -> Font: return _alt("zahl", schmal(), .80)
static func zahl_fett() -> Font: return _alt("zahl_fett", schmal(), .82)
static func klein() -> Font: return _alt("klein", satz(), 1.0)

## art -> [Font, Groesse, Farbe]. Neu: wort titel titel2 liste preis satz satz_leise. Der Rest sind alte Namen, deren Groesse schon stimmt
static func schnitt(art: String) -> Array:
	match art:
		"wort", "riesig": return [wort(), 96, TEXT]
		"titel": return [titel(), 56, TEXT]
		"titel2": return [titel(), 40, TEXT]
		"liste": return [liste(), 42, TEXT]
		"preis": return [titel(), 60, TEXT]
		"satz": return [satz(), 28, TEXT]
		"satz_leise": return [satz(), 26, TEXT2]
		"kopf": return [liste(), 27, TEXT]
		"kopf2": return [satz(), 25, TEXT]
		"fett": return [satz(), 22, TEXT]
		"text": return [satz(), 22, TEXT]
		"leise", "hinweis": return [satz(), 20, TEXT2]
		"klein": return [satz(), 20, TEXT2]
		"zahl": return [schmal(), 28, TEXT]
		"zahl2": return [schmal(), 22, TEXT]
	return [satz(), 22, TEXT]

static func label(t: String, art := "text", farbe: Variant = null, umbruch := false) -> Label:
	var s := schnitt(art); var l := Label.new(); l.text = t
	l.add_theme_font_override("font", s[0]); l.add_theme_font_size_override("font_size", s[1]); l.add_theme_color_override("font_color", farbe if farbe != null else s[2])
	if umbruch: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.add_theme_constant_override("line_spacing", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l

# ---------------------------------------------------------------- Flaechen
## Feste Flaeche. radius und rand gibt es nur noch als Angabe alter Aufrufer: die Ecken bleiben hart, Rahmen faellt weg
static func box(farbe: Color, _radius := R, _rand := Color(0, 0, 0, 0), _dicke := 1) -> StyleBoxFlat:
	if _boxen.has(farbe): return _boxen[farbe]
	var b := StyleBoxFlat.new(); b.bg_color = farbe; b.anti_aliasing = false
	if _boxen.size() > 400: _boxen.clear()
	_boxen[farbe] = b; return b
static func rahmen(farbe: Color, _radius := R, dicke := 2) -> StyleBoxFlat:
	var k := ["r", farbe, dicke]
	if _boxen.has(k): return _boxen[k]
	var b := StyleBoxFlat.new(); b.draw_center = false; b.anti_aliasing = false; b.border_color = farbe; b.set_border_width_all(dicke); _boxen[k] = b; return b
static func leer(l := 0, o := 0, r := 0, u := 0) -> StyleBoxEmpty:
	var b := StyleBoxEmpty.new(); b.content_margin_left = l; b.content_margin_top = o; b.content_margin_right = r; b.content_margin_bottom = u; return b

## Grundthema fuer alles, was Godot selbst zeichnet (Rollbalken, Eingabefelder, Kurzhinweise)
static func thema() -> Theme:
	if _thema: return _thema
	var t := Theme.new(); t.default_font = satz(); t.default_font_size = 22
	t.set_color("font_color", "Label", TEXT)
	for a in ["VScrollBar", "HScrollBar"]:
		var s := box(Color(PAPIER, .10)).duplicate() as StyleBoxFlat
		if a == "VScrollBar": s.content_margin_left = 3; s.content_margin_right = 3
		else: s.content_margin_top = 3; s.content_margin_bottom = 3
		t.set_stylebox("scroll", a, s); t.set_stylebox("scroll_focus", a, s)
		t.set_stylebox("grabber", a, box(Color(PAPIER, .45))); t.set_stylebox("grabber_highlight", a, box(Color(PAPIER, .75))); t.set_stylebox("grabber_pressed", a, box(PAPIER))
	var e := box(NACHT).duplicate() as StyleBoxFlat; e.content_margin_left = 16; e.content_margin_right = 16; e.content_margin_top = 11; e.content_margin_bottom = 11; e.border_color = FLAECHE3; e.border_width_bottom = 3
	var ef := e.duplicate() as StyleBoxFlat; ef.border_color = PAPIER
	t.set_stylebox("normal", "LineEdit", e); t.set_stylebox("focus", "LineEdit", ef); t.set_stylebox("read_only", "LineEdit", e)
	t.set_color("font_color", "LineEdit", TEXT); t.set_color("font_placeholder_color", "LineEdit", TEXT3); t.set_color("caret_color", "LineEdit", PAPIER); t.set_color("selection_color", "LineEdit", Color(PAPIER, .35)); t.set_constant("caret_width", "LineEdit", 3)
	var tt := box(PAPIER).duplicate() as StyleBoxFlat; tt.content_margin_left = 12; tt.content_margin_right = 12; tt.content_margin_top = 6; tt.content_margin_bottom = 6
	t.set_stylebox("panel", "TooltipPanel", tt); t.set_font("font", "TooltipLabel", satz()); t.set_font_size("font_size", "TooltipLabel", 20); t.set_color("font_color", "TooltipLabel", RUSS)
	t.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new()); t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new()); t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	_thema = t; return t

# ---------------------------------------------------------------- Zahlen
static func tausender(n: int) -> String:
	var s := str(absi(n)); var o := ""
	while s.length() > 3: o = "." + s.right(3) + o; s = s.left(-3)
	return ("−" if n < 0 else "") + s + o
static func geld(n: int) -> String: return tausender(n) + " €"
static func plus(n: int) -> String: return ("+" if n > 0 else "") + tausender(n) + " €"
static func komma(x: float, stellen := 1) -> String:
	var s := String.num(x, stellen); if stellen > 0 and not "." in s: s += "." + "0".repeat(stellen)
	return s.replace(".", ",").replace("-", "−")
static func strecke(m: float) -> String: return "%d m" % (roundi(m / 10.0) * 10 if m >= 100.0 else roundi(m)) if m < 950.0 else komma(m / 1000.0, 1) + " km"
static func dauer(s: float) -> String: var n := maxi(0, ceili(s)); return "%d:%02d" % [n / 60, n % 60]
static func uhr(h: float) -> String: var m := int(fposmod(h, 24.0) * 60.0); return "%02d:%02d" % [m / 60, m % 60]

# ---------------------------------------------------------------- Bewegung
static func sanft(x: float) -> float: x = clampf(x, 0.0, 1.0); return 1.0 - pow(1.0 - x, 3.0)
static func zug(n: Node, dauer_s := MITTEL) -> Tween:
	var t := n.create_tween(); t.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS); t.set_parallel(true); t.set_meta("d", dauer_s); return t
## Element weich hereinholen (verschiebt nur optisch, stoert keine Container)
static func herein(c: Control, von := Vector2(0, 14), warte := 0.0, d := LANG) -> void:
	if ruhig: von = Vector2.ZERO; warte = 0.0
	c.offset_transform_enabled = true; c.offset_transform_position = von; c.modulate.a = 0.0
	var t := zug(c); t.tween_property(c, "offset_transform_position", Vector2.ZERO, d).set_delay(warte); t.tween_property(c, "modulate:a", 1.0, d * .8).set_delay(warte)
static func hinaus(c: Control, nach := Vector2(0, 8), d := KURZ, weg := true) -> void:
	c.offset_transform_enabled = true; var t := zug(c); t.tween_property(c, "offset_transform_position", nach, d); t.tween_property(c, "modulate:a", 0.0, d)
	if weg: t.chain().tween_callback(c.queue_free)
	else: t.chain().tween_callback(c.hide)
## Kinder nacheinander
static func staffel(eltern: Node, von := Vector2(-18, 0), schritt := .03, warte := 0.0) -> void:
	var i := 0
	for c in eltern.get_children(): if c is Control and c.visible: herein(c, von, warte + i * schritt); i += 1
static func ton(n: String) -> void:
	var s := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("sfx")
	if s: s.play(n)
