extends RefCounted
## BAUSTEINE der Oberflaeche. Jeder Bildschirm (auch Garage, Haendler, Handy) wird nur hieraus gebaut, dann sieht alles gleich aus.
##   const B := preload("res://scripts/ui/bausteine.gd")
##   B.Knopf.new("Kaufen", "haupt", "geld")           Knopf; Arten: haupt | normal | leise | gefahr. Signal pressed
##   B.MenueZeile.new("Weiterspielen", "Erklaerung")   grosse schraege Menuezeile
##   B.schalter / regler / auswahl / aktion(...)       Einstellungs-Zeile mit Erklaerung, Signal geaendert(wert); links/rechts aendert, Maus auch
##       auswahl: Optionen [wert, "Name"] oder [wert, "Name", "Satz, was dann passiert"] · zeile.gesperrt = "Grund" sperrt mit Schloss · B.TonZeile.new("vol_music", "Musik", "Satz") Lautstaerke mit Stumm-Symbol und Hoerprobe, B.RadioZeile.new()
##   B.Karten.new([[wert, "Leicht", "Satz", "symbol"], ...], wert)      grosse Karten nebeneinander, Signal gewaehlt(wert)
##   B.Glas.new(24)                                    Milchglas-Tafel (PanelContainer) · B.Flaeche.new(16) ohne Unschaerfe (HUD, Karten auf Glas)
##   B.Reiter.new(["Motor", ...])                      Reiter oben, Signal gewechselt(i), blaettern(+1/-1) kommt von ui.gd (Q/E, LB/RB)
##   B.Taste.new("interagieren")                       Tastenkappe, wechselt von selbst zwischen Tastatur und Gamepad
##   B.Balken.new()                                    Vorher/Nachher-Balken: setze(alt, neu) 0..1
##   B.spalte(8) / B.reihe(8) / B.luft(h) / B.rolle()  Behaelter
const Stil := preload("res://scripts/ui/stil.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")

# ------------------------------------------------------------------ Behaelter
static func spalte(abstand := 8) -> VBoxContainer: var v := VBoxContainer.new(); v.add_theme_constant_override("separation", abstand); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; return v
static func reihe(abstand := 8) -> HBoxContainer: var v := HBoxContainer.new(); v.add_theme_constant_override("separation", abstand); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; return v
static func luft(h := 0.0, b := 0.0) -> Control: var c := Control.new(); c.custom_minimum_size = Vector2(b, h); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; return c
static func fuell() -> Control: var c := luft(); c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c.size_flags_vertical = Control.SIZE_EXPAND_FILL; return c
static func rand(l := 0, o := -1, r := -1, u := -1) -> MarginContainer:
	var m := MarginContainer.new(); m.add_theme_constant_override("margin_left", l); m.add_theme_constant_override("margin_top", o if o >= 0 else l); m.add_theme_constant_override("margin_right", r if r >= 0 else l); m.add_theme_constant_override("margin_bottom", u if u >= 0 else (o if o >= 0 else l)); m.mouse_filter = Control.MOUSE_FILTER_IGNORE; return m
static func rolle() -> ScrollContainer:
	var s := ScrollContainer.new(); s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; s.follow_focus = true; s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; s.size_flags_vertical = Control.SIZE_EXPAND_FILL; s.scroll_deadzone = 8; return s
static func trenner(a := .08) -> ColorRect: var c := ColorRect.new(); c.color = Color(1, 1, 1, a); c.custom_minimum_size = Vector2(0, 1); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; return c
static func leeren(n: Node) -> void: for c in n.get_children(): n.remove_child(c); c.queue_free()

class Glas extends PanelContainer:
	const SH := preload("res://shaders/ui_glas.gdshader")
	func _init(innen := 24, radius := 10.0) -> void:
		var m := ShaderMaterial.new(); m.shader = SH; m.set_shader_parameter("radius", radius); material = m; innen_rand(innen); resized.connect(_neu); mouse_filter = Control.MOUSE_FILTER_STOP
		if Stil.kontrast: m.set_shader_parameter("ton", Color(.03, .035, .045, .95))
	func innen_rand(l: int, o := -1) -> void: add_theme_stylebox_override("panel", Stil.leer(l, o if o >= 0 else l, l, o if o >= 0 else l))
	func _neu() -> void: (material as ShaderMaterial).set_shader_parameter("groesse", size); queue_redraw()
	func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)

class Flaeche extends PanelContainer:
	var farbe := Color(.058, .066, .082, .80): set = _f
	var linie := Color(1, 1, 1, .08)
	var radius := 8
	func _init(innen := 16, f := Color(.058, .066, .082, .80), r := 8) -> void: radius = r; farbe = f; add_theme_stylebox_override("panel", Stil.leer(innen, innen, innen, innen)); mouse_filter = Control.MOUSE_FILTER_IGNORE; resized.connect(queue_redraw)
	func _f(c: Color) -> void: farbe = c; queue_redraw()
	func innen_rand(l: int, o: int) -> void: add_theme_stylebox_override("panel", Stil.leer(l, o, l, o))
	func _draw() -> void: draw_style_box(Stil.box(farbe if not Stil.kontrast else Color(farbe.r * .6, farbe.g * .6, farbe.b * .6, .96), radius, linie), Rect2(Vector2.ZERO, size))

# ------------------------------------------------------------------ Knoepfe
## Gemeinsame Grundlage: weicher Uebergang h (0..1) fuer Fokus/Hover, Maus holt den Fokus (nur EIN Element leuchtet)
class Druck extends Button:
	var h := 0.0; var gedr := 0.0; var folgt_maus := true
	func _init() -> void:
		focus_mode = Control.FOCUS_ALL; flat = true
		for s in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]: add_theme_stylebox_override(s, StyleBoxEmpty.new())
		mouse_entered.connect(_maus); focus_entered.connect(_wach); focus_exited.connect(_wach); mouse_exited.connect(_wach); button_down.connect(_wach); button_up.connect(_wach); set_process(false); resized.connect(queue_redraw)
	func _maus() -> void:
		_wach(); if not folgt_maus or disabled or focus_mode == Control.FOCUS_NONE or not is_inside_tree(): return
		var o := get_viewport().gui_get_focus_owner(); if not o is LineEdit and o != self: grab_focus()
	func _wach() -> void: set_process(true)
	func aktiv() -> bool: return not disabled and (has_focus() or is_hovered())
	func _process(dt: float) -> void:
		var zi := 1.0 if aktiv() else 0.0; var g := 1.0 if button_pressed or get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED else 0.0
		dt = minf(dt / maxf(Engine.time_scale, .05), .05); h = move_toward(h, zi, dt / Stil.KURZ); gedr = move_toward(gedr, g, dt / .07); queue_redraw()
		if h == zi and gedr == g: set_process(false)
	func weich() -> float: return Stil.sanft(h)

class Knopf extends Druck:
	var titel := "": set = _t
	var art := "normal": set = _a
	var symbol := ""; var aktion := ""; var hoehe := 52.0; var preis := ""
	func _init(t := "", a := "normal", sym := "", akt := "") -> void: super(); symbol = sym; aktion = akt; art = a; titel = t
	func _t(t: String) -> void: titel = t; accessibility_name = t; messen()
	func _a(a: String) -> void: art = a; queue_redraw()
	func messen() -> void:
		var b := B_breite(titel) + 48.0; if symbol != "": b += 32.0
		if aktion != "": b += Z.kappenbreite(Z.taste_name(aktion), 26.0) + 14.0
		if preis != "": b += B_breite(preis) + 24.0
		custom_minimum_size = Vector2(maxf(b, 120.0 if titel != "" else hoehe), hoehe); queue_redraw()
	static func B_breite(t: String) -> float: return Z.breite(t, Stil.kopf(), 22)
	func _draw() -> void:
		var e := weich(); var r := Rect2(Vector2.ZERO, size); r = r.grow(-1.5 * gedr); var fl: Color; var tx := Stil.TEXT; var ra := Color(1, 1, 1, .10)
		match art:
			"haupt": fl = Stil.AKZENT.lerp(Stil.AKZENT_HELL, e); tx = Stil.AUF_AKZENT; ra = Color(1, 1, 1, .35 * e)
			"gefahr": fl = Color(Stil.schlecht(), lerpf(.16, .92, e)); tx = Stil.schlecht().lerp(Color.WHITE, .35).lerp(Color("#1a0706"), e); ra = Color(Stil.schlecht(), .5)
			"leise": fl = Color(1, 1, 1, .10 * e); ra = Color(1, 1, 1, .0)
			_: fl = Color(1, 1, 1, .07).lerp(Color(1, 1, 1, .17), e)
		if disabled: fl = Color(1, 1, 1, .04); tx = Stil.TEXT3; ra = Color(1, 1, 1, .05)
		draw_style_box(Stil.box(fl, 8, ra), r)
		if e > .01 and art != "haupt": draw_style_box(Stil.rahmen(Color(Stil.AKZENT if art != "gefahr" else Color.WHITE, e * .95), 8, 2), r)
		elif e > .01: draw_style_box(Stil.rahmen(Color(1, 1, 1, e * .85), 11, 2), r.grow(3.0))
		var ges := B_breite(titel); if symbol != "": ges += 24.0 + (10.0 if titel != "" else 0.0)
		var kap := Z.taste_name(aktion) if aktion != "" else ""; if kap != "": ges += Z.kappenbreite(kap, 26.0) + 12.0
		if preis != "": ges += B_breite(preis) + 14.0
		var x := (size.x - ges) * .5 if alignment == HORIZONTAL_ALIGNMENT_CENTER else 20.0; var y := size.y * .5 + 7.5
		if symbol != "": Sym.male(self, symbol, Vector2(x + 12, size.y * .5), 24, tx); x += 34
		x += Z.schreibe(self, titel, Vector2(x, y), Stil.kopf(), 22, tx, 0, size.x - x - (B_breite(preis) + 20.0 if preis != "" else 8.0))
		if preis != "": x += 14.0 + Z.schreibe(self, preis, Vector2(x + 14, y), Stil.zahl_fett(), 22, tx if art == "haupt" or disabled else Stil.AKZENT)
		if kap != "": Z.tastenkappe(self, kap, Vector2(x + 12, size.y * .5 - 13), 26, art == "haupt" and not disabled)

## Hauptmenue/Pause: grosse schraege Schrift, Akzentbalken schiebt sich beim Anwaehlen dahinter
class MenueZeile extends Druck:
	var titel := ""; var hilfe := ""; var gross := 40; var symbol := ""
	func _init(t := "", hi := "", g := 40, sym := "") -> void: super(); titel = t; hilfe = hi; gross = g; symbol = sym; accessibility_name = t; custom_minimum_size = Vector2(maxf(420, Z.breite(t.to_upper(), Stil.gross(), g) + 90), g * 1.34)
	func _draw() -> void:
		var e := weich(); var f := Stil.gross(); var t := titel.to_upper(); var b := Z.breite(t, f, gross); var y := size.y * .5 + gross * .355; var x := 6.0 + 20.0 * e
		if e > .003: Z.schraege(self, Rect2(0, 3, (b + 46.0 + (34.0 if symbol != "" else 0.0)) * e, size.y - 6), Color(Stil.AKZENT, minf(1.0, e * 2.0)))
		if e < .6 and not disabled: Z.schreibe(self, t, Vector2(x + 1.5, y + 2), f, gross, Color(0, 0, 0, .35))
		Z.schreibe(self, t, Vector2(x, y), f, gross, Stil.TEXT3 if disabled else Stil.TEXT.lerp(Stil.AUF_AKZENT, smoothstep(.15, .7, e)))
		if symbol != "" and e > .3: Sym.male(self, symbol, Vector2(x + b + 26, size.y * .5), 26, Color(Stil.AUF_AKZENT, (e - .3) / .7))

## Eine Einstellung: links Name + graue Erklaerung, rechts das Bedienelement. Bau ueber B.schalter / regler / auswahl / aktion / kopfzeile
class Zeile extends Druck:
	signal geaendert(wert: Variant)
	var titel := ""; var hilfe := ""; var typ := "aktion"; var wert: Variant = null: set = _w
	var von := 0.0; var bis := 1.0; var schritt := .05; var optionen: Array = []; var form := Callable(); var symbol := ""; var rechts := ""; var gesperrt := ""
	var _zieht := false; var _lauf := 0.0; var _da := -1.0
	var mit_ton := false; var stumm := false: set = _s                          ## Lautstaerkeregler: Lautsprecher links vom Regler schaltet stumm
	var flach := false; var _rad_ms := -9999; static var _rolle_ms := -9999
	signal stumm_neu(an: bool)
	func _s(an: bool) -> void: stumm = an; _wach()
	func _satz() -> String: return str(optionen[index()][2]) if typ == "auswahl" and not optionen.is_empty() and (optionen[index()] as Array).size() > 2 else hilfe
	func _tonfeld() -> Rect2: var f := _feld(); return Rect2(f.position.x - 6, size.y * .5 - 22, 44, 44)
	func _init() -> void: super(); custom_minimum_size = Vector2(520, 72); pressed.connect(_druck); action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	func _w(v: Variant) -> void:
		wert = v; _wach(); if _da < 0.0: _da = _ziel()
	func _ziel() -> float:
		match typ:
			"schalter": return 1.0 if wert else 0.0
			"regler": return clampf((float(wert) - von) / maxf(bis - von, .0001), 0, 1) if wert != null else 0.0
		return 0.0
	func _process(dt: float) -> void:
		var z := _ziel(); _da = lerpf(_da, z, 1.0 - exp(-minf(dt, .05) * 22.0)) if absf(_da - z) > .002 else z
		super(dt); if _da != z: set_process(true)
	func index() -> int:
		for i in optionen.size(): if optionen[i][0] == wert or (optionen[i][0] is float and wert is float and is_equal_approx(optionen[i][0], wert)): return i
		return 0
	func aendere(r: int) -> void:
		if gesperrt != "" or disabled: Stil.ton("ui_fehler"); return
		var alt: Variant = wert
		match typ:
			"schalter": wert = r > 0
			"regler":
				if mit_ton and stumm: stumm = false; stumm_neu.emit(false)
				wert = snappedf(clampf(float(wert) + r * schritt, von, bis), .001)
			"auswahl": wert = optionen[posmod(index() + r, optionen.size())][0]
			_: return
		if alt != wert: geaendert.emit(wert); Stil.ton("ui_klick")
	func _druck() -> void:
		if gesperrt != "": Stil.ton("ui_fehler"); return
		if typ == "schalter": wert = not wert; geaendert.emit(wert)
		elif mit_ton and not _maus_links(): stumm = not stumm; stumm_neu.emit(stumm)
		elif typ == "auswahl" and not _maus_links(): aendere(1)
	func _maus_links() -> bool: return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	func _feld() -> Rect2: var b := clampf(size.x * (.72 if mit_ton and size.x < 700.0 else .42), 210.0, 430.0); return Rect2(size.x - b - 20, 0, b, size.y)
	func _gui_input(e: InputEvent) -> void:
		if typ in ["regler", "auswahl", "schalter"]:
			if e.is_action_pressed("ui_left", true): aendere(-1); accept_event(); return
			if e.is_action_pressed("ui_right", true): aendere(1); accept_event(); return
		var f := _feld()
		if typ == "regler":
			if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				# Rad ueber dem Regler aendert ihn. Rollt gerade die Liste (Rad begann daneben), rollt sie weiter und verstellt nichts
				var jetzt := Time.get_ticks_msec()
				if e.position.x < f.position.x - 6 or jetzt - _rolle_ms < 450: _rolle_ms = jetzt; return
				aendere(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1); accept_event(); return
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
				if mit_ton and e.pressed and gesperrt == "" and _tonfeld().has_point(e.position): stumm = not stumm; stumm_neu.emit(stumm); return
				_zieht = e.pressed and e.position.x > f.position.x - 12
				if _zieht: _setze_maus(e.position.x)
			elif e is InputEventMouseMotion and _zieht: _setze_maus(e.position.x)
		elif e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: _rolle_ms = Time.get_ticks_msec()
		elif typ == "auswahl" and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and gesperrt == "": aendere(-1 if e.position.x > f.position.x and e.position.x < f.get_center().x else 1)
	func _setze_maus(x: float) -> void:
		if gesperrt != "": return
		var f := _schiene(); var n := snappedf(lerpf(von, bis, clampf((x - f.position.x) / f.size.x, 0, 1)), schritt); if mit_ton and stumm: stumm = false; stumm_neu.emit(false)
		if n != wert: wert = n; geaendert.emit(n)
	func _schiene() -> Rect2: var f := _feld(); var l := 48.0 if mit_ton else 4.0; return Rect2(f.position.x + l, size.y * .5 - 3, f.size.x - 88 - l, 6)
	func _draw() -> void:
		var e := weich(); var f := _feld(); var m := size.y * .5; var zu := gesperrt != "" or disabled; var x0 := 20.0
		draw_style_box(Stil.box(Color(1, 1, 1, lerpf(.035, .095, e)), 8), Rect2(Vector2.ZERO, size))
		if e > .01: draw_style_box(Stil.box(Color(Stil.AKZENT, e), 2), Rect2(0, 12, 4, size.y - 24))
		if symbol != "": Sym.male(self, symbol, Vector2(x0 + 13, m), 26, Stil.TEXT2.lerp(Stil.AKZENT, e)); x0 += 42
		var hilfe := _satz(); var bt := (f.position.x if typ != "aktion" or rechts != "" else size.x - 40) - x0 - 20; var hi := gesperrt if gesperrt != "" else hilfe
		Z.schreibe(self, titel, Vector2(x0, m - 5 if hi != "" else m + 7), Stil.inter(600), 18, Stil.TEXT if not zu else Stil.TEXT3, 0, bt)
		if gesperrt != "": Sym.male(self, "schloss_zu", Vector2(x0 + 8, m + 13.5), 17, Stil.WARNUNG); Z.schreibe(self, hi, Vector2(x0 + 24, m + 19), Stil.inter(), 15, Stil.WARNUNG, 0, bt - 24)
		elif hi != "": Z.schreibe(self, hi, Vector2(x0, m + 19), Stil.inter(), 15, Stil.TEXT2, 0, bt)
		var tf := Stil.TEXT if not zu else Stil.TEXT3
		match typ:
			"schalter":
				var r := Rect2(size.x - 20 - 52, m - 14, 52, 28); draw_style_box(Stil.box(Stil.FLAECHE3.lerp(Stil.AKZENT if not zu else Stil.FLAECHE3, _da), 14, Color(1, 1, 1, .10)), r)
				draw_circle(Vector2(lerpf(r.position.x + 14, r.end.x - 14, _da), m), 10, Color.WHITE if _da < .5 else Stil.AUF_AKZENT, true, -1, true)
				Z.schreibe(self, "An" if wert else "Aus", Vector2(r.position.x - 14, m + 6.5), Stil.kopf(), 20, Stil.TEXT2, 2)
			"regler":
				if mit_ton: zu = zu or stumm; tf = Stil.TEXT3 if zu else tf; Lautsprecher.male(self, _tonfeld().get_center(), 24, stumm or float(wert) < .005, Stil.WARNUNG if stumm else Stil.TEXT2.lerp(Stil.TEXT, e))
				var r := _schiene(); draw_style_box(Stil.box(Stil.FLAECHE3, 3), r); var x := r.position.x + r.size.x * _da
				if _da > .01: draw_style_box(Stil.box(Stil.AKZENT if not zu else Stil.TEXT3, 3), Rect2(r.position, Vector2(r.size.x * _da, 6)))
				draw_circle(Vector2(x, m), 9 + 2 * e, Color.WHITE, true, -1, true)
				Z.schreibe(self, "stumm" if mit_ton and stumm else form.call(wert) if form.is_valid() else "%d %%" % roundi(float(wert) * 100), Vector2(f.end.x, m + 7), Stil.zahl_fett(), 21, tf, 2)
			"auswahl":
				draw_style_box(Stil.box(Color(0, 0, 0, .28), 8, Color(1, 1, 1, .07)), Rect2(f.position.x, m - 21, f.size.x, 42)); var c := f.get_center().x
				Sym.male(self, "pfeil_l", Vector2(f.position.x + 20, m), 20, Stil.TEXT2.lerp(Stil.AKZENT, e)); Sym.male(self, "pfeil_r", Vector2(f.end.x - 20, m), 20, Stil.TEXT2.lerp(Stil.AKZENT, e))
				Z.schreibe(self, str(optionen[index()][1]) if not optionen.is_empty() else "–", Vector2(c, m + 3), Stil.kopf(), 20, tf, 1, f.size.x - 76)
				var n := optionen.size(); var w := minf(16.0, (f.size.x - 90) / maxf(n, 1)); for i in n: draw_rect(Rect2(c - w * n * .5 + i * w + 1.5, m + 13, w - 3, 2), Stil.AKZENT if i == index() else Color(1, 1, 1, .18))
			_:
				if rechts != "": Z.schreibe(self, rechts, Vector2(size.x - 46, m + 7), Stil.kopf(), 20, tf, 2, f.size.x - 26)
				Sym.male(self, "pfeil_r" if gesperrt == "" else "schloss_zu", Vector2(size.x - 28, m), 20, Stil.TEXT3.lerp(Stil.AKZENT, e))

static func _zeile(typ: String, titel: String, hilfe: String) -> Zeile: var z := Zeile.new(); z.typ = typ; z.titel = titel; z.hilfe = hilfe; z.accessibility_name = titel; z.accessibility_description = hilfe; z.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return z
static func _an(s: Signal, tu: Callable, z: Zeile) -> Zeile:
	if tu.is_valid(): s.connect(tu)
	return z
static func schalter(titel: String, hilfe: String, an: bool, tu := Callable()) -> Zeile: var z := _zeile("schalter", titel, hilfe); z.wert = an; return _an(z.geaendert, tu, z)
static func regler(titel: String, hilfe: String, wert: float, von: float, bis: float, schritt: float, tu := Callable(), form := Callable()) -> Zeile:
	var z := _zeile("regler", titel, hilfe); z.von = von; z.bis = bis; z.schritt = schritt; z.form = form; z.wert = wert; return _an(z.geaendert, tu, z)
static func auswahl(titel: String, hilfe: String, wert: Variant, optionen: Array, tu := Callable()) -> Zeile: var z := _zeile("auswahl", titel, hilfe); z.optionen = optionen; z.wert = wert; return _an(z.geaendert, tu, z)
static func aktion(titel: String, hilfe: String, tu := Callable(), symbol := "", rechts := "") -> Zeile: var z := _zeile("aktion", titel, hilfe); z.symbol = symbol; z.rechts = rechts; return _an(z.pressed, tu, z)

## Lautstaerke-Regler, fertig verdrahtet: wirkt sofort, laesst die Quelle gleich hoeren, wird gespeichert. Taste "Musik aus" stellt ihn von aussen nach (Gruppe zt_ton)
class TonZeile extends Zeile:
	var k := ""
	func _init(schluessel: String, t: String, hi := "", klein := false) -> void:
		super(); k = schluessel; typ = "regler"; titel = t; hilfe = hi; mit_ton = true; accessibility_name = "Lautstärke " + t; accessibility_description = hi; size_flags_horizontal = Control.SIZE_EXPAND_FILL; if klein: custom_minimum_size = Vector2(420, 50)
		ton_neu(); geaendert.connect(_neu); stumm_neu.connect(_still)
	func _enter_tree() -> void: add_to_group("zt_ton")
	func ton_neu() -> void: stumm = Sfx.stumm(k); wert = float(Game.settings.get(k, .8))
	func _neu(v: Variant) -> void: Game.settings[k] = float(v); Sfx.uebernehmen(); _hoer()
	func _still(an: bool) -> void: Sfx.setze_stumm(k, an); if not an: _hoer()
	func _hoer() -> void: if is_inside_tree(): get_tree().call_group("sfx", "probe", k)
class RadioZeile extends Zeile:
	func _init(klein := false) -> void: super(); typ = "schalter"; titel = "Radio beim Fahren"; accessibility_name = titel; size_flags_horizontal = Control.SIZE_EXPAND_FILL; geaendert.connect(func(an: Variant) -> void: get_tree().call_group("music", "radio", bool(an)); ton_neu()); if klein: custom_minimum_size = Vector2(420, 62)
	func _enter_tree() -> void: add_to_group("zt_ton"); ton_neu()
	func ton_neu() -> void:
		var m := get_tree().get_first_node_in_group("music"); if m == null: return
		wert = m.radio_an(); hilfe = "Läuft: " + m.station_name() + (", „%s“ von %s" % [m.title(), m.von()] if m.title() != "" and not Game.in_menu else "") if wert else "Aus. Du hörst nur deinen Motor und den Ort."; queue_redraw()

## Eine von mehreren grossen Karten waehlen (Fahrhilfe). Titel, ein Satz, Haken bei der gewaehlten. gesperrt: Werte, die gerade nicht gehen
class Karte extends Druck:
	var wert: Variant; var titel := ""; var satz := ""; var symbol := ""; var an := false: set = _an_; var zu := ""; var _l: Label
	func _init(w: Variant, t: String, s: String, sym := "") -> void:
		super(); wert = w; titel = t; satz = s; symbol = sym; accessibility_name = t + ". " + s; size_flags_horizontal = Control.SIZE_EXPAND_FILL; custom_minimum_size = Vector2(240, 188)
		_l = Stil.label(s, "text", Stil.TEXT2, true); _l.mouse_filter = Control.MOUSE_FILTER_IGNORE; _l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _l.offset_left = 22; _l.offset_right = -18; _l.offset_top = 82; _l.offset_bottom = -12; add_child(_l)
	func _an_(b: bool) -> void: an = b; queue_redraw()
	func sperre(grund: String) -> void: zu = grund; _l.text = grund if grund != "" else satz; _l.add_theme_color_override("font_color", Stil.WARNUNG if grund != "" else Stil.TEXT2); queue_redraw()
	func _draw() -> void:
		var e := weich(); var r := Rect2(Vector2.ZERO, size).grow(-1.5 * gedr); var f := Stil.TEXT3 if zu != "" else (Stil.AKZENT if an else Stil.TEXT)
		draw_style_box(Stil.box(Color(Stil.AKZENT, .13 + .05 * e) if an else Color(1, 1, 1, lerpf(.045, .11, e)), 10, Color(1, 1, 1, .08)), r)
		if an or e > .01: draw_style_box(Stil.rahmen(Color(Stil.AKZENT, 1.0 if an else e * .8), 10, 2), r)
		if symbol != "": Sym.male(self, "schloss_zu" if zu != "" else symbol, Vector2(36, 45), 30, f)
		Z.schreibe(self, titel, Vector2(62 if symbol != "" else 22, 54), Stil.kopf(), 30, f, 0, size.x - 110)
		var c := Vector2(size.x - 34, 44); draw_arc(c, 11, 0, TAU, 32, Stil.AKZENT if an else Color(1, 1, 1, .25), 2.0, true); if an: draw_circle(c, 6, Stil.AKZENT, true, -1, true)
class Karten extends HBoxContainer:
	signal gewaehlt(wert: Variant)
	var wert: Variant
	func _init(l: Array, w: Variant) -> void:
		add_theme_constant_override("separation", 14); size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_IGNORE
		for q: Array in l: var k := Karte.new(q[0], q[1], q[2], q[3] if q.size() > 3 else ""); add_child(k); k.pressed.connect(_druck.bind(k))
		setze(w)
	func _ready() -> void:
		for i in get_child_count():
			var k: Control = get_child(i); if i > 0: k.focus_neighbor_left = k.get_path_to(get_child(i - 1))
			if i < get_child_count() - 1: k.focus_neighbor_right = k.get_path_to(get_child(i + 1))
	func setze(w: Variant) -> void: wert = w; for k: Karte in get_children(): k.an = k.wert == w
	func _druck(k: Karte) -> void:
		if k.zu != "": Stil.ton("ui_fehler"); return
		setze(k.wert); gewaehlt.emit(k.wert)
	func gewaehlte() -> Control:
		for k: Karte in get_children(): if k.an: return k
		return get_child(0)

# ------------------------------------------------------------------ Kleinteile
## Kleines Lautsprecher-Symbol, durchgestrichen = stumm
class Lautsprecher extends Control:
	var aus := false: set = _aus
	func _init(a := false) -> void: aus = a; custom_minimum_size = Vector2(26, 26); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _aus(a: bool) -> void: aus = a; queue_redraw()
	static func male(ci: CanvasItem, mitte: Vector2, g: float, durch: bool, farbe: Color) -> void:
		Sym.male(ci, "ton", mitte, g, farbe if not durch else Color(farbe, .7)); if durch: var h := g * .42; ci.draw_line(mitte + Vector2(-h, h), mitte + Vector2(h, -h), farbe, 2.4, true)
	func _draw() -> void: male(self, size * .5, 24, aus, Stil.WARNUNG if aus else Stil.TEXT)
class Reiter extends Control:
	signal gewechselt(i: int)
	var namen: Array = []; var i := 0; var _x := 0.0; var _b := 0.0; var _r: Array = []; var g := 24; var _maus := -1
	func _init(n: Array = [], gr := 24) -> void: namen = n; g = gr; custom_minimum_size = Vector2(0, g * 2.1); mouse_filter = Control.MOUSE_FILTER_STOP; mouse_exited.connect(func() -> void: _maus = -1; queue_redraw()); _messen(); set_process(false)
	func _messen() -> void:
		_r.clear(); var x := Z.kappenbreite(Z.taste_name("blaettern").get_slice(" ", 0), 26) + 22.0
		for n: String in namen: var b := Z.breite(n, Stil.kopf(), g); _r.append(Rect2(x, 0, b, custom_minimum_size.y)); x += b + 36
		custom_minimum_size.x = x + Z.kappenbreite(Z.taste_name("blaettern").get_slice(" ", 2), 26) - 14; if i < _r.size() and _b == 0.0: _x = _r[i].position.x; _b = _r[i].size.x
		queue_redraw()
	func setze(n: int, melden := true) -> void:
		if namen.is_empty(): return
		n = posmod(n, namen.size()); if n == i: return
		i = n; set_process(true); if melden: gewechselt.emit(i)
	func blaettern(d: int) -> void: setze(i + d); Stil.ton("ui_klick")
	func neu() -> void: _messen()
	func _enter_tree() -> void: add_to_group("zt_tasten")
	func _process(dt: float) -> void:
		var z: Rect2 = _r[i]; var k := 1.0 - exp(-minf(dt, .05) * 18.0); _x = lerpf(_x, z.position.x, k); _b = lerpf(_b, z.size.x, k); queue_redraw(); if absf(_x - z.position.x) < .3 and absf(_b - z.size.x) < .3: _x = z.position.x; _b = z.size.x; set_process(false)
	func _gui_input(e: InputEvent) -> void:
		if not e is InputEventMouse: return
		var t := -1
		for k in _r.size(): if (_r[k] as Rect2).grow_individual(17, 0, 17, 0).has_point(e.position): t = k
		if t != _maus: _maus = t; queue_redraw()
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if t >= 0: setze(t); Stil.ton("ui_klick")
			elif e.position.x < 40: blaettern(-1)
			elif e.position.x > custom_minimum_size.x - 40: blaettern(1)
	func _draw() -> void:
		var t := Z.taste_name("blaettern"); var m := size.y * .5; Z.tastenkappe(self, t.get_slice(" ", 0), Vector2(0, m - 13), 26); Z.tastenkappe(self, t.get_slice(" ", 2), Vector2(custom_minimum_size.x - Z.kappenbreite(t.get_slice(" ", 2), 26), m - 13), 26)
		for k in _r.size(): Z.schreibe(self, namen[k], Vector2(_r[k].position.x, m + g * .34), Stil.kopf(), g, Stil.TEXT if k == i else (Stil.TEXT2.lerp(Stil.TEXT, .7) if k == _maus else Stil.TEXT2))
		if not _r.is_empty(): Z.schraege(self, Rect2(_x - 2, size.y - 5, _b, 4), Stil.AKZENT, .6)

class Taste extends Control:
	var aktion := ""; var text := ""; var hoehe := 28.0; var farbe := Stil.TEXT2
	func _init(a := "", t := "", hoch := 28.0) -> void: aktion = a; text = t; hoehe = hoch; mouse_filter = Control.MOUSE_FILTER_IGNORE; neu()
	func _enter_tree() -> void: add_to_group("zt_tasten")
	func neu() -> void: custom_minimum_size = Vector2(Z.kappenbreite(Z.taste_name(aktion), hoehe) + (Z.breite(text, Stil.inter(), int(hoehe * .6)) + 10 if text != "" else 0.0), hoehe); queue_redraw()
	func _draw() -> void:
		var b := Z.tastenkappe(self, Z.taste_name(aktion), Vector2(0, (size.y - hoehe) * .5), hoehe); if text != "": Z.schreibe(self, text, Vector2(b + 10, size.y * .5 + hoehe * .215), Stil.inter(), int(hoehe * .6), farbe)

class Balken extends Control:
	var alt := 0.0; var neu := 0.0; var _a := 0.0; var _n := 0.0
	func _init(h := 8.0) -> void: custom_minimum_size = Vector2(80, h); size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_IGNORE; set_process(false)
	func setze(a: float, n: float, sofort := false) -> void: alt = clampf(a, 0, 1); neu = clampf(n, 0, 1); set_process(true); if sofort: _a = alt; _n = neu; queue_redraw()
	func _process(dt: float) -> void:
		var k := 1.0 - exp(-minf(dt, .05) * 14.0); _a = lerpf(_a, alt, k); _n = lerpf(_n, neu, k); queue_redraw(); if absf(_a - alt) + absf(_n - neu) < .002: _a = alt; _n = neu; set_process(false)
	func _draw() -> void:
		var r := int(size.y * .5); draw_style_box(Stil.box(Stil.FLAECHE3, r), Rect2(Vector2.ZERO, size)); var a := size.x * _a; var n := size.x * _n; var mi := size.y
		if n > a + .5: draw_style_box(Stil.box(Stil.gut(), r), Rect2(0, 0, maxf(n, mi), size.y))
		if n < a - .5: draw_style_box(Stil.box(Stil.schlecht(), r), Rect2(0, 0, maxf(a, mi), size.y))
		if minf(a, n) > .5: draw_style_box(Stil.box(Stil.TEXT, r), Rect2(0, 0, maxf(minf(a, n), mi), size.y))
