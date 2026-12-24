extends RefCounted
## GESTALTUNG an einer Stelle: Farben, Abstaende, Schriften, Zahlenformate, Bewegung. Alles statisch.
##   const Stil := preload("res://scripts/ui/stil.gd")
## Raster 8 px, Ecken 8 px, EINE Akzentfarbe, Gruen/Rot/Gelb nur fuer Status. Bezugsgroesse 1920x1080 (canvas_items streckt).

const NACHT := Color("#0a0c10")          ## hinter allem
const GRUND := Color("#0f1115")          ## Bildschirmgrund
const FLAECHE := Color("#171b21")        ## Karten
const FLAECHE2 := Color("#1f242c")       ## Karten auf Karten, Hover
const FLAECHE3 := Color("#2a303a")       ## Schienen, Regler
const LINIE := Color(1, 1, 1, .07)
const TEXT := Color("#e8eaf0")
const TEXT2 := Color("#a3aab8")          ## Erklaerzeilen
const TEXT3 := Color("#6c7484")          ## Nebensache, gesperrt
const AKZENT := Color("#ffb020")         ## Zweitakt-Gemisch
const AKZENT_HELL := Color("#ffc65a")
const AUF_AKZENT := Color("#15110a")     ## Schrift auf Akzent
const GUT := Color("#4fd18b")
const SCHLECHT := Color("#ff5a55")
const WARNUNG := Color("#ff9d3c")
const POLIZEI := Color("#4c8dff")

const R := 8                              ## Eckenradius
const KURZ := .14
const MITTEL := .2
const LANG := .25

## Barrierefreiheit, gesetzt aus Game.settings (einstellungen.gd: anwenden)
static var ruhig := false                 ## weniger Bewegung: Uebergaenge ohne Verschieben, kein Blinken
static var kontrast := false              ## dunklere Flaechen hinter Schrift
static var farben := "normal"             ## normal | rot_gruen | blau_gelb  (andere Statusfarben bei Farbsehschwaeche)
static func gut() -> Color: return GUT if farben == "normal" else (Color("#4aa8ff") if farben == "rot_gruen" else Color("#35d0c0"))
static func schlecht() -> Color: return SCHLECHT if farben == "normal" else (Color("#ff8a1f") if farben == "rot_gruen" else Color("#ff5f8f"))
static func status(x: float) -> Color: return schlecht().lerp(WARNUNG if farben == "normal" else TEXT2, clampf(x * 2.0, 0, 1)).lerp(gut(), clampf(x * 2.0 - 1.0, 0, 1))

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
static func inter(staerke := 450) -> Font: return _var("inter", staerke)
static func inter_zahl(staerke := 550) -> Font: return _var("inter", staerke, true)
static func gross() -> Font: return _var("barlow_condensed_900i")                  ## Logo, Bildschirmtitel
static func schraeg() -> Font: return _var("barlow_condensed_600i")
static func kopf() -> Font: return _var("barlow_condensed_700")
static func zahl() -> Font: return _var("barlow_condensed_600", 0, true)          ## Ziffern gleich breit
static func zahl_fett() -> Font: return _var("barlow_condensed_700", 0, true)
static func klein() -> Font: return _var("barlow_condensed_600", 0, false, 1)       ## kleine Zwischentitel

## art -> [Font, Groesse, Farbe]
static func schnitt(art: String) -> Array:
	match art:
		"riesig": return [gross(), 84, TEXT]
		"titel": return [gross(), 52, TEXT]
		"titel2": return [gross(), 36, TEXT]
		"kopf": return [kopf(), 28, TEXT]
		"kopf2": return [kopf(), 23, TEXT]
		"fett": return [inter(620), 19, TEXT]
		"text": return [inter(), 19, TEXT]
		"leise": return [inter(), 17, TEXT2]
		"hinweis": return [inter(), 17, TEXT2]
		"klein": return [klein(), 19, TEXT2]
		"zahl": return [zahl(), 30, TEXT]
		"zahl2": return [zahl(), 23, TEXT]
	return [inter(), 19, TEXT]

static func label(t: String, art := "text", farbe: Variant = null, umbruch := false) -> Label:
	var s := schnitt(art); var l := Label.new(); l.text = t
	l.add_theme_font_override("font", s[0]); l.add_theme_font_size_override("font_size", s[1]); l.add_theme_color_override("font_color", farbe if farbe != null else s[2])
	if umbruch: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.add_theme_constant_override("line_spacing", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l

# ---------------------------------------------------------------- Flaechen
static func box(farbe: Color, radius := R, rand := Color(0, 0, 0, 0), dicke := 1) -> StyleBoxFlat:
	var k := [farbe, radius, rand, dicke]
	if _boxen.has(k): return _boxen[k]
	var b := StyleBoxFlat.new(); b.bg_color = farbe; b.set_corner_radius_all(radius); b.corner_detail = 6; b.anti_aliasing_size = 1.0
	if rand.a > 0.0: b.border_color = rand; b.set_border_width_all(dicke); b.border_blend = false
	if _boxen.size() > 400: _boxen.clear()
	_boxen[k] = b; return b
static func rahmen(farbe: Color, radius := R, dicke := 2) -> StyleBoxFlat:
	var k := ["r", farbe, radius, dicke]
	if _boxen.has(k): return _boxen[k]
	var b := StyleBoxFlat.new(); b.draw_center = false; b.set_corner_radius_all(radius); b.corner_detail = 6; b.border_color = farbe; b.set_border_width_all(dicke); _boxen[k] = b; return b
static func leer(l := 0, o := 0, r := 0, u := 0) -> StyleBoxEmpty:
	var b := StyleBoxEmpty.new(); b.content_margin_left = l; b.content_margin_top = o; b.content_margin_right = r; b.content_margin_bottom = u; return b

## Grundthema fuer alles, was Godot selbst zeichnet (Rollbalken, Eingabefelder, Kurzhinweise)
static func thema() -> Theme:
	if _thema: return _thema
	var t := Theme.new(); t.default_font = inter(); t.default_font_size = 19
	t.set_color("font_color", "Label", TEXT)
	for a in ["VScrollBar", "HScrollBar"]:
		var s := box(Color(1, 1, 1, .04), 3).duplicate() as StyleBoxFlat
		if a == "VScrollBar": s.content_margin_left = 3; s.content_margin_right = 3
		else: s.content_margin_top = 3; s.content_margin_bottom = 3
		t.set_stylebox("scroll", a, s); t.set_stylebox("scroll_focus", a, s)
		t.set_stylebox("grabber", a, box(Color(1, 1, 1, .18), 3)); t.set_stylebox("grabber_highlight", a, box(Color(1, 1, 1, .32), 3)); t.set_stylebox("grabber_pressed", a, box(AKZENT, 3))
	var e := box(Color("#12151a"), R, Color(1, 1, 1, .12)).duplicate() as StyleBoxFlat; e.content_margin_left = 16; e.content_margin_right = 16; e.content_margin_top = 11; e.content_margin_bottom = 11
	var ef := e.duplicate() as StyleBoxFlat; ef.border_color = AKZENT; ef.set_border_width_all(2)
	t.set_stylebox("normal", "LineEdit", e); t.set_stylebox("focus", "LineEdit", ef); t.set_stylebox("read_only", "LineEdit", e)
	t.set_color("font_color", "LineEdit", TEXT); t.set_color("font_placeholder_color", "LineEdit", TEXT3); t.set_color("caret_color", "LineEdit", AKZENT); t.set_color("selection_color", "LineEdit", Color(AKZENT, .35)); t.set_constant("caret_width", "LineEdit", 2)
	var tt := box(FLAECHE2, 6, Color(1, 1, 1, .1)).duplicate() as StyleBoxFlat; tt.content_margin_left = 12; tt.content_margin_right = 12; tt.content_margin_top = 7; tt.content_margin_bottom = 7
	t.set_stylebox("panel", "TooltipPanel", tt); t.set_font("font", "TooltipLabel", inter()); t.set_font_size("font_size", "TooltipLabel", 16); t.set_color("font_color", "TooltipLabel", TEXT)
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
