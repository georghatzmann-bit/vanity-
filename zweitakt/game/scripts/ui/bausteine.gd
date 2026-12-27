extends RefCounted
## BAUSTEINE der Oberflaeche. Jeder Bildschirm wird nur hieraus gebaut, dann sieht alles gleich aus. Aussehen: stil.gd (vier Farben, eine Schraege).
##   const B := preload("res://scripts/ui/bausteine.gd")
##   B.MenueZeile.new("Weiter")                        Zeile im Menue: Wort; gewaehlt = Papierbalken vom linken Bildrand. Hoechstens 9 untereinander, B.spalte(0)
##   B.Listenzeile.new("Rennauspuff", "320 €")         Liste mit Wert rechts (Teile, Spielstaende, Leute). .gesperrt = "Grund" -> blass und nicht waehlbar, .marke = "Drin"
##   B.Tun.new("Kaufen", "interagieren")               was man jetzt tun kann, unten rechts: Wort und Taste, auch anklickbar. Signal pressed
##   B.Knopf.new("Kaufen", "haupt", "geld")            Knopf in Rueckfragen und Reihen; Arten: haupt | normal | leise | gefahr. Signal pressed
##   B.schalter / regler / auswahl / aktion(...)       Einstellungs-Zeile mit einem Satz, Signal geaendert(wert); links/rechts aendert, Maus auch
##       auswahl: Optionen [wert, "Name"] oder [wert, "Name", "Satz, was dann passiert"] · zeile.gesperrt = "Grund" · B.TonZeile.new("vol_music", "Musik", "Satz") Lautstaerke, B.RadioZeile.new()
##   B.Vergleich.new("Spitze")                         Wert vorher -> nachher mit Balken: setze(alt 0..1, neu 0..1, "63", "76 km/h") · B.Balken.new() nur der Balken
##   B.Spalte.new(560)                                 feste russschwarze Menuespalte links, rechte Kante schraeg (liegt hinter dem Inhalt)
##   B.Schild.new("Rekord")                            gelbes Schildchen (oder Stil.ROT)
##   B.Reiter.new(["Motor", ...])                      Reiter oben, Signal gewechselt(i), blaettern(+1/-1) kommt von ui.gd (Q/E, LB/RB)
##   B.Taste.new("interagieren", "Kaufen", 34)         Taste mit Wort dahinter, wechselt von selbst zwischen Tastatur und Gamepad
##   B.Karten.new([[wert, "Leicht", "Satz"], ...], w)  eins von wenigen waehlen, Signal gewaehlt(wert)
##   B.Glas.new(24) / B.Flaeche.new(16)                feste Tafel (Glas = Rueckfrage, faengt die Maus; Flaeche nicht)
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
static func trenner(a := .16) -> ColorRect: var c := ColorRect.new(); c.color = Color(Stil.PAPIER, a); c.custom_minimum_size = Vector2(0, 1); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; return c
static func leeren(n: Node) -> void: for c in n.get_children(): n.remove_child(c); c.queue_free()

## Feste Tafel. Frueher Milchglas (hat das ganze Bild dahinter noch einmal gerechnet), jetzt einfach Russ
class Glas extends PanelContainer:
	func _init(innen := 24, _radius := 0.0) -> void: innen_rand(innen); resized.connect(queue_redraw); mouse_filter = Control.MOUSE_FILTER_STOP
	func innen_rand(l: int, o := -1) -> void: add_theme_stylebox_override("panel", Stil.leer(l, o if o >= 0 else l, l, o if o >= 0 else l))
	func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), Stil.RUSS)

class Flaeche extends PanelContainer:
	var farbe := Stil.RUSS: set = _f
	var linie := Color(0, 0, 0, 0)                 ## alter Name, ohne Wirkung
	var radius := 0
	func _init(innen := 16, f := Stil.RUSS, _r := 0) -> void: farbe = f; add_theme_stylebox_override("panel", Stil.leer(innen, innen, innen, innen)); mouse_filter = Control.MOUSE_FILTER_IGNORE; resized.connect(queue_redraw)
	func _f(c: Color) -> void: farbe = c; queue_redraw()
	func innen_rand(l: int, o: int) -> void: add_theme_stylebox_override("panel", Stil.leer(l, o, l, o))
	func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), farbe if not Stil.kontrast or farbe.a < .3 else Color(farbe, 1.0))

## Feste Menuespalte am linken Bildrand. breite = oben, nach unten wird sie schmaler (11 Grad). Hinter den Inhalt legen
class Spalte extends Control:
	var breit := 560.0
	func _init(b := 560.0) -> void: breit = b; set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; resized.connect(queue_redraw)
	func _draw() -> void: Z.balken(self, Rect2(-2, -2, breit + 2, size.y + 4), Stil.RUSS)
	## rechte Kante auf dieser Hoehe
	func kante(y: float) -> float: return breit - y * Stil.SCHRAEGE
	## so breit darf ein Element sein, damit es genau an der Kante endet
	func bis(c: Control) -> float:
		if not c.is_transform_notification_enabled(): c.set_notify_transform(true)          ## rutscht es, malt es sich neu (Druck)
		var t := c.get_global_transform(); var o := t.origin / maxf(.01, t.get_scale().x); return kante(o.y - get_global_transform().origin.y) - o.x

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
	func _notification(w: int) -> void: if w == NOTIFICATION_TRANSFORM_CHANGED: queue_redraw()
	func _wach() -> void: set_process(true)
	func aktiv() -> bool: return not disabled and (has_focus() or is_hovered())
	func _process(dt: float) -> void:
		var zi := 1.0 if aktiv() else 0.0; var g := 1.0 if button_pressed or get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED else 0.0
		dt = minf(dt / maxf(Engine.time_scale, .05), .05); h = move_toward(h, zi, dt / Stil.KURZ); gedr = move_toward(gedr, g, dt / .07); queue_redraw()
		if h == zi and gedr == g: set_process(false)
	func weich() -> float: return Stil.sanft(h)

class Knopf extends Druck:
	const G := 26
	var titel := "": set = _t
	var art := "normal": set = _a
	var symbol := ""; var aktion := ""; var hoehe := 54.0; var preis := ""      ## symbol: alter Name, wird nicht mehr gezeichnet (nur ohne Titel)
	func _init(t := "", a := "normal", sym := "", akt := "") -> void: super(); symbol = sym; aktion = akt; art = a; titel = t
	func _t(t: String) -> void: titel = t; accessibility_name = t; messen()
	func _a(a: String) -> void: art = a; queue_redraw()
	func messen() -> void:
		var b := B_breite(titel) + 46.0 + hoehe * Stil.SCHRAEGE
		if aktion != "": b += Z.kappenbreite(Z.taste_name(aktion), 28.0) + 14.0
		if preis != "": b += B_breite(preis) + 18.0
		custom_minimum_size = Vector2(maxf(b, 120.0 if titel != "" else hoehe), hoehe); queue_redraw()
	static func B_breite(t: String) -> float: return Z.breite(t, Stil.schmal(), G)
	func _draw() -> void:
		var e := weich(); var fl := Stil.FLAECHE2; var tx := Stil.TEXT.lerp(Stil.RUSS, e); var an := Stil.PAPIER
		match art:
			"haupt": fl = Stil.FLAECHE3
			"gefahr": an = Stil.verlust(); tx = Stil.schlecht().lerp(Stil.PAPIER, e)
			"leise": fl = Color(Stil.PAPIER, 0.0)
		if disabled: fl = Color(Stil.PAPIER, .05); tx = Stil.TEXT3; e = 0.0
		var s := size.y * Stil.SCHRAEGE; Z.schraege(self, Rect2(0, 2.0 * gedr, size.x - s, size.y - 2.0 * gedr), fl.lerp(an, e))
		if titel == "" and symbol != "": Sym.male(self, symbol, size * .5, 26, tx); return
		var ges := B_breite(titel); var kap := Z.taste_name(aktion) if aktion != "" else ""; if kap != "": ges += Z.kappenbreite(kap, 28.0) + 14.0
		if preis != "": ges += B_breite(preis) + 18.0
		var x := (size.x - ges) * .5 if alignment == HORIZONTAL_ALIGNMENT_CENTER else 22.0; var y := size.y * .5 + G * .345 + 2.0 * gedr
		x += Z.schreibe(self, titel, Vector2(x, y), Stil.schmal(), G, tx, 0, size.x - x - (B_breite(preis) + 20.0 if preis != "" else 8.0))
		if preis != "": x += 18.0 + Z.schreibe(self, preis, Vector2(x + 18, y), Stil.schmal(), G, tx)
		if kap != "": Z.taste(self, kap, Vector2(x + 14, size.y * .5 - 14), 28, e > .5)

## Menue: ein Wort je Zeile. Gewaehlt = fester Papierbalken, der am linken Bildrand beginnt und kurz hinter dem Wort endet (oder bei breit_bis, z. B. an der Kante der Menuespalte)
class MenueZeile extends Druck:
	var titel := "": set = _t
	var hilfe := ""; var gross := 40; var symbol := ""; var breit_bis := 0.0; var bis_rand := true      ## hilfe, symbol: alte Namen, werden nicht mehr gezeichnet
	var spalte: Spalte = null; var auf_bild := false; var hier := false: set = _h      ## spalte: Balken endet genau an ihrer schraegen Kante. auf_bild: Wort liegt direkt auf dem Bild (Schatten). hier = diese Seite ist gerade offen, der Fokus ist aber woanders
	func _h(b: bool) -> void: hier = b; queue_redraw()
	func groesse(g: int) -> void: gross = g; _t(titel)
	func _init(t := "", hi := "", g := 40, sym := "") -> void: super(); hilfe = hi; gross = g; symbol = sym; titel = t; accessibility_description = hi
	func _t(t: String) -> void: titel = t; accessibility_name = t; custom_minimum_size = Vector2(maxf(300, Z.breite(t, Stil.titel(), gross) + 60), roundf(gross * 1.5)); queue_redraw()
	func _draw() -> void:
		var e := weich(); var an := e > .45; var f := Stil.titel() if an else Stil.liste(); var y := size.y * .5 + gross * .345
		if e > .003 or hier:
			var o := get_global_transform().origin / maxf(.01, get_global_transform().get_scale().x); var x0 := -o.x if bis_rand else -18.0; var ende := breit_bis if breit_bis > 0.0 else Z.breite(titel, Stil.titel(), gross) + 30.0 + size.y * Stil.SCHRAEGE
			if spalte: ende = spalte.bis(self)
			if hier and e < 1.0: Z.balken(self, Rect2(x0, 0, ende - x0, size.y), Stil.FLAECHE3)
			if e > .003: Z.balken(self, Rect2(x0, 0, lerpf(0.0, ende - x0, e), size.y), Color(Stil.PAPIER, minf(1.0, e * 3.0)))
		var fa := Stil.TEXT3 if disabled else (Stil.RUSS if an else Stil.TEXT)
		if auf_bild and not an: Z.auf_bild(self, titel, Vector2(0, y), f, gross, Color(Stil.TEXT, Stil.AUS if disabled else 1.0))
		else: Z.schreibe(self, titel, Vector2(0, y), f, gross, fa)

## Liste mit Wert rechts: Teile mit Preis, Spielstaende, Leute. Gewaehlt = Papierbalken ueber die ganze Breite
class Listenzeile extends Druck:
	var titel := "": set = _t
	var rechts := "": set = _r
	var marke := ""; var gesperrt := ""; var g := 30; var rand := 20.0; var x_links := 0.0; var spalte: Spalte = null      ## marke: Wort vor dem Wert ("Drin"). x_links: so weit beginnt der Balken links vor der Zeile. spalte: Balken und Wert enden an ihrer schraegen Kante
	func _init(t := "", re := "", gr := 30) -> void: super(); g = gr; titel = t; rechts = re; size_flags_horizontal = Control.SIZE_EXPAND_FILL; custom_minimum_size = Vector2(260, roundf(gr * 1.6))
	func _t(t: String) -> void: titel = t; accessibility_name = t; queue_redraw()
	func _r(t: String) -> void: rechts = t; accessibility_description = t; queue_redraw()
	func sperre(grund: String) -> void: gesperrt = grund; disabled = grund != ""; focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL; queue_redraw()
	func _draw() -> void:
		var e := weich(); var an := e > .45; var y := size.y * .5 + g * .345; var fa := Stil.TEXT3 if disabled else (Stil.RUSS if an else Stil.TEXT); var s := size.y * Stil.SCHRAEGE; var w := spalte.bis(self) if spalte else size.x
		if e > .003: Z.balken(self, Rect2(-x_links, 0, w + x_links, size.y), Color(Stil.PAPIER, minf(1.0, e * 1.6)))
		var br := Z.schreibe(self, rechts, Vector2(w - rand - s, y), Stil.schmal(), g - 2, fa, 2); if br > 0.0: br += 18.0
		if marke != "": br += Z.schreibe(self, marke, Vector2(w - rand - s - br, y), Stil.satz(), g - 5, Color(fa, .72), 2) + 18.0
		var f := Stil.titel() if an else Stil.liste(); var platz := w - rand * 2.0 - s - br; Z.schreibe(self, titel, Vector2(rand if x_links <= 0.0 else 0.0, y), f, Z.passend(titel, Stil.titel(), g, platz, 22), fa, 0, platz)          # lange Namen werden kleiner statt abgeschnitten

## Was man jetzt tun kann: Wort und Taste, gehoert unten rechts hin. Auch mit der Maus zu druecken
class Tun extends Druck:
	var titel := "": set = _t
	var aktion := ""; var g := 48; var fest := false                       ## fest = liegt auf einer festen Flaeche (ohne Schatten)
	func _init(t := "", akt := "interagieren", gr := 48, auf_flaeche := false) -> void: super(); aktion = akt; g = gr; fest = auf_flaeche; focus_mode = Control.FOCUS_NONE; folgt_maus = false; titel = t
	func _enter_tree() -> void: add_to_group("zt_tasten")
	func neu() -> void: _t(titel)
	func _t(t: String) -> void: titel = t; accessibility_name = t; custom_minimum_size = Vector2(Z.breite(t, Stil.liste(), g) + g * .36 + Z.kappenbreite(Z.taste_name(aktion), roundf(g * .97)) + 28.0, roundf(g * 1.36)); queue_redraw()
	func _draw() -> void:
		var h := roundf(g * .97); var n := Z.taste_name(aktion); var kb := Z.kappenbreite(n, h); var y := size.y * .5 + g * .345; var e := weich() if not disabled else 0.0; var xk := size.x - kb - 14.0; var xw := xk - g * .36 - Z.breite(titel, Stil.liste(), g); var a := Stil.AUS if disabled else 1.0
		if e > .01: Z.schraege(self, Rect2(0, 0, size.x - size.y * Stil.SCHRAEGE, size.y), Color(Stil.PAPIER, e))
		if fest or e > .3: Z.schreibe(self, titel, Vector2(xw, y), Stil.liste(), g, Color(Stil.TEXT.lerp(Stil.RUSS, 1.0 if e > .3 else 0.0), a))
		else: Z.auf_bild(self, titel, Vector2(xw, y), Stil.liste(), g, Color(Stil.TEXT, a))
		Z.taste(self, n, Vector2(xk, (size.y - h) * .5), h, e > .3, a)

## Gelbes Schildchen (Ortsname, Rekord) oder rotes (Stil.ROT)
class Schild extends Control:
	var text := "": set = _t
	var farbe := Stil.SCHILD; var hoch := 48.0
	func _init(t := "", h := 48.0, f := Stil.SCHILD) -> void: hoch = h; farbe = f; text = t; mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _t(t: String) -> void: text = t; custom_minimum_size = Vector2(Z.schildbreite(t, hoch), hoch); queue_redraw()
	func _draw() -> void: Z.schild(self, text, Vector2.ZERO, hoch, farbe)

## Eine Einstellung: links Name + graue Erklaerung, rechts das Bedienelement. Bau ueber B.schalter / regler / auswahl / aktion / kopfzeile
class Zeile extends Druck:
	signal geaendert(wert: Variant)
	var titel := ""; var hilfe := ""; var typ := "aktion"; var wert: Variant = null: set = _w
	var von := 0.0; var bis := 1.0; var schritt := .05; var optionen: Array = []; var form := Callable(); var symbol := ""; var rechts := ""; var gesperrt := ""
	var _zieht := false; var _lauf := 0.0; var _da := -1.0
	var mit_ton := false; var stumm := false: set = _s                          ## Lautstaerkeregler: Lautsprecher links vom Regler schaltet stumm
	var bund := false                                                          ## Schrift beginnt genau an der linken Kante, der Balken 18 davor
	var feld_max := 430.0                                                      ## so breit darf der Wert rechts werden: kleiner = mehr Platz fuer den Satz
	var flach := false; var _rad_ms := -9999; static var _rolle_ms := -9999
	var still := false                                                         ## ohne Satz unter dem Namen: den zeigt der Bildschirm an einer Stelle (satz() der Zeile, die gerade dran ist)
	func satz() -> String: return gesperrt if gesperrt != "" else _satz()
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
	func _feld() -> Rect2: var b := clampf(size.x * (.72 if mit_ton and size.x < 700.0 else .42), 210.0, feld_max); return Rect2(size.x - b - 20, 0, b, size.y)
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
	func _schiene() -> Rect2: var f := _feld(); var l := 48.0 if mit_ton else 4.0; return Rect2(f.position.x + l, size.y * .5 - 4, f.size.x - 108 - l, 8)
	func _draw() -> void:
		var e := weich(); var an := e > .45; var f := _feld(); var m := size.y * .5; var zu := gesperrt != "" or disabled; var x0 := 0.0 if bund else 20.0; var vf := Stil.RUSS if an else Stil.TEXT; var vf2 := Color(Stil.RUSS, .72) if an else Stil.TEXT2
		if e > .003: Z.balken(self, Rect2(-18.0 if bund else 0.0, 0, size.x + (18.0 if bund else 0.0), size.y), Color(Stil.PAPIER, minf(1.0, e * 1.6)))
		var schiene := Color(Stil.RUSS, .26) if an else Stil.FLAECHE3; var tf := vf if not zu else Color(vf, .45); var ende := size.x - 20.0 - size.y * Stil.SCHRAEGE * .5
		if still: _male_still(e, an, f, m, zu, schiene, tf, ende, x0); return
		var hilfe := _satz(); var bt := (f.position.x if typ != "aktion" or rechts != "" else size.x - 40) - x0 - 20; var hi := gesperrt if gesperrt != "" else hilfe
		Z.schreibe(self, titel, Vector2(x0, m - 4 if hi != "" else m + 8), Stil.satz(), 25, tf, 0, bt)
		if hi != "": Z.schreibe(self, hi, Vector2(x0, m + 23), Stil.satz(), 21, (Stil.ROT if an else Stil.WARNUNG) if gesperrt != "" else vf2, 0, bt)
		match typ:
			"schalter":
				var r := Rect2(ende - 58, m - 11, 52, 22); Z.schraege(self, r, schiene); Z.schraege(self, Rect2(lerpf(r.position.x, r.end.x - 24, _da), r.position.y - 3, 24, 28), Color(tf, tf.a * lerpf(.55, 1.0, _da)))
				Z.schreibe(self, "An" if wert else "Aus", Vector2(r.position.x - 16, m + 8), Stil.schmal(), 22, tf, 2)
			"regler":
				if mit_ton: zu = zu or stumm; tf = Color(vf, .45) if zu else tf; Lautsprecher.male(self, _tonfeld().get_center(), 24, stumm or float(wert) < .005, tf)
				var r := _schiene(); draw_rect(r, schiene); var x := r.position.x + r.size.x * _da
				if _da > .01: draw_rect(Rect2(r.position, Vector2(r.size.x * _da, r.size.y)), tf)
				Z.schraege(self, Rect2(x - 7, m - 14, 9, 28), tf)
				Z.schreibe(self, "Stumm" if mit_ton and stumm else form.call(wert) if form.is_valid() else "%d %%" % roundi(float(wert) * 100), Vector2(ende, m + 8), Stil.schmal(), 22, tf, 2)
			"auswahl":
				Sym.male(self, "pfeil_l", Vector2(f.position.x + 14, m), 20, Color(tf, tf.a * .8)); Sym.male(self, "pfeil_r", Vector2(ende - 8, m), 20, Color(tf, tf.a * .8))
				Z.schreibe(self, str(optionen[index()][1]) if not optionen.is_empty() else "–", Vector2((f.position.x + ende) * .5, m + 8), Stil.schmal(), 22, tf, 1, ende - f.position.x - 60)
			_:
				if rechts != "": Z.schreibe(self, rechts, Vector2(ende - 24, m + 8), Stil.schmal(), 22, tf, 2, f.size.x - 26)
				if gesperrt == "": Sym.male(self, "pfeil_r", Vector2(ende - 6, m), 20, Color(tf, tf.a * .7))

	## Nur Name links und Wert rechts, gross genug zum Lesen vom Sofa
	func _male_still(_e: float, an: bool, f: Rect2, m: float, zu: bool, schiene: Color, tf: Color, ende: float, x0: float) -> void:
		var g := 28; var y := m + g * .345; var w := Stil.schmal(); var bt := (f.position.x if typ != "aktion" or rechts != "" else size.x - 40) - x0 - 24; Z.schreibe(self, titel, Vector2(x0, y), Stil.titel() if an else Stil.liste(), g, tf, 0, bt)
		match typ:
			"schalter":
				var r := Rect2(ende - 60, m - 9, 54, 18); Z.schraege(self, r, schiene); Z.schraege(self, Rect2(lerpf(r.position.x, r.end.x - 24, _da), m - 14, 24, 28), Color(tf, tf.a * lerpf(.5, 1.0, _da))); Z.schreibe(self, "An" if wert else "Aus", Vector2(r.position.x - 18, y), w, g, tf, 2)
			"regler":
				if mit_ton: tf = Color(tf, .45) if stumm else tf; Lautsprecher.male(self, _tonfeld().get_center(), 26, stumm or float(wert) < .005, tf)
				var r := _schiene(); var x := r.position.x + r.size.x * _da; draw_rect(r, schiene)
				if _da > .01: draw_rect(Rect2(r.position, Vector2(r.size.x * _da, r.size.y)), tf)
				Z.schraege(self, Rect2(x - 7, m - 14, 10, 28), tf); Z.schreibe(self, "Stumm" if mit_ton and stumm else form.call(wert) if form.is_valid() else "%d %%" % roundi(float(wert) * 100), Vector2(ende, y), w, g, tf, 2)
			"auswahl":
				var pf := Color(tf, tf.a * (.35 if zu else 1.0)); Sym.male(self, "pfeil_l", Vector2(f.position.x + 14, m), 24, pf); Sym.male(self, "pfeil_r", Vector2(ende - 8, m), 24, pf)
				Z.schreibe(self, str(optionen[index()][1]) if not optionen.is_empty() else "–", Vector2((f.position.x + ende) * .5, y), w, g, tf, 1, ende - f.position.x - 62)
			_:
				if rechts != "": Z.schreibe(self, rechts, Vector2(ende - 6, y), w, g, tf, 2, f.size.x - 26)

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

## Eins von wenigen waehlen (Vorlage der Runde, Spielart): nur die Woerter nebeneinander, das gewaehlte liegt auf dem hellen Balken. Darunter EIN Satz zu dem Wort, auf dem man gerade steht. Keine Kaertchen. sperre(grund): geht gerade nicht
class Karte extends Druck:
	const G := 38
	var wert: Variant; var titel := ""; var satz := ""; var an := false: set = _an_; var zu := ""
	func _init(w: Variant, t: String, s: String) -> void: super(); wert = w; titel = t; satz = s; accessibility_name = t + ". " + s; custom_minimum_size = Vector2(Z.breite(t, Stil.titel(), G) + 48.0, 66)
	func _an_(b: bool) -> void: an = b; queue_redraw()
	func sperre(grund: String) -> void: zu = grund; queue_redraw()
	func _draw() -> void:
		var e := weich(); var s := 58.0 * Stil.SCHRAEGE; var r := Rect2(0, 0, size.x - s, 58)
		if an: Z.schraege(self, r, Stil.PAPIER)
		elif e > .01: Z.schraege(self, r, Color(Stil.FLAECHE3, e))
		if an and e > .01: Z.schraege(self, Rect2(-7.0 * Stil.SCHRAEGE, 62, (size.x - s) * e, 4), Stil.PAPIER)
		Z.schreibe(self, titel, Vector2(size.x * .5, 29 + G * .345), Stil.titel() if an else Stil.liste(), G, Stil.TEXT3 if zu != "" else (Stil.RUSS if an else Stil.TEXT), 1)
class Karten extends VBoxContainer:
	signal gewaehlt(wert: Variant)
	var wert: Variant; var _r := HFlowContainer.new(); var _l: Label
	func _init(l: Array, w: Variant) -> void:
		add_theme_constant_override("separation", 10); size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_IGNORE; _r.mouse_filter = Control.MOUSE_FILTER_IGNORE; _r.add_theme_constant_override("h_separation", 8); _r.add_theme_constant_override("v_separation", 6); var m := MarginContainer.new(); m.add_theme_constant_override("margin_left", -18); m.mouse_filter = Control.MOUSE_FILTER_IGNORE; m.add_child(_r); add_child(m)
		for q: Array in l: var k := Karte.new(q[0], q[1], q[2]); _r.add_child(k); k.pressed.connect(_druck.bind(k)); k.focus_entered.connect(_satz); k.focus_exited.connect(_satz)
		_l = Stil.label("", "satz", null, true); add_child(_l); setze(w)
	func karten() -> Array: return _r.get_children()
	func _ready() -> void:
		var q := karten(); for i in q.size():
			var k: Control = q[i]; if i > 0: k.focus_neighbor_left = k.get_path_to(q[i - 1])
			if i < q.size() - 1: k.focus_neighbor_right = k.get_path_to(q[i + 1])
	func _satz() -> void:
		var z: Karte = gewaehlte(); for k: Karte in karten(): if k.has_focus(): z = k
		if z: _l.text = z.zu if z.zu != "" else z.satz
	func setze(w: Variant) -> void:
		wert = w; for k: Karte in karten(): k.an = k.wert == w
		_satz()
	func _druck(k: Karte) -> void:
		if k.zu != "": Stil.ton("ui_fehler"); return
		setze(k.wert); gewaehlt.emit(k.wert)
	func gewaehlte() -> Control:
		for k: Karte in karten(): if k.an: return k
		return karten()[0] if karten().size() else null

# ------------------------------------------------------------------ Kleinteile
## Kleines Lautsprecher-Symbol, durchgestrichen = stumm
class Lautsprecher extends Control:
	var aus := false: set = _aus
	func _init(a := false) -> void: aus = a; custom_minimum_size = Vector2(26, 26); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _aus(a: bool) -> void: aus = a; queue_redraw()
	static func male(ci: CanvasItem, mitte: Vector2, g: float, durch: bool, farbe: Color) -> void:
		Sym.male(ci, "ton", mitte, g, farbe if not durch else Color(farbe, farbe.a * .7)); if durch: var h := g * .42; ci.draw_line(mitte + Vector2(-h, h), mitte + Vector2(h, -h), farbe, 2.4, true)
	func _draw() -> void: male(self, size * .5, 24, aus, Stil.WARNUNG if aus else Stil.TEXT)
class Reiter extends Control:
	signal gewechselt(i: int)
	var namen: Array = []; var i := 0; var _x := 0.0; var _b := 0.0; var _r: Array = []; var g := 24; var _maus := -1; var tasten := true          ## tasten: Kappen links und rechts daneben (sonst stehen sie in der Fusszeile)
	func _init(n: Array = [], gr := 24) -> void: namen = n; g = gr; custom_minimum_size = Vector2(0, g * 2.1); mouse_filter = Control.MOUSE_FILTER_STOP; mouse_exited.connect(func() -> void: _maus = -1; queue_redraw()); _messen(); set_process(false)
	func _messen() -> void:
		_r.clear(); var x := Z.kappenbreite(Z.taste_name("blaettern").get_slice(" ", 0), 26) + 22.0 if tasten else 21.0
		for n: String in namen: var b := Z.breite(n, Stil.liste(), g); _r.append(Rect2(x, 0, b, custom_minimum_size.y)); x += b + g * 1.83
		custom_minimum_size.x = x + (Z.kappenbreite(Z.taste_name("blaettern").get_slice(" ", 2), 26) - 14 if tasten else -g * 1.83 + 21.0); if i < _r.size() and _b == 0.0: _x = _r[i].position.x; _b = _r[i].size.x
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
			elif not tasten: pass
			elif e.position.x < 40: blaettern(-1)
			elif e.position.x > custom_minimum_size.x - 40: blaettern(1)
	func _draw() -> void:
		var t := Z.taste_name("blaettern"); var m := size.y * .5; var h := roundf(g * 1.62)
		if tasten: Z.taste(self, t.get_slice(" ", 0), Vector2(0, m - 13), 26); Z.taste(self, t.get_slice(" ", 2), Vector2(custom_minimum_size.x - Z.kappenbreite(t.get_slice(" ", 2), 26), m - 13), 26)
		if not _r.is_empty(): var s := h * Stil.SCHRAEGE; Z.schraege(self, Rect2(_x - 17 - s * .5, m - h * .5, _b + 34, h), Stil.PAPIER)
		for k in _r.size(): Z.schreibe(self, namen[k], Vector2(_r[k].position.x, m + g * .345), Stil.liste(), g, Stil.RUSS if k == i else (Stil.TEXT if k == _maus else Stil.TEXT2))

class Taste extends Control:
	var aktion := ""; var text := ""; var hoehe := 28.0; var farbe := Stil.TEXT; var auf_bild := false
	func _init(a := "", t := "", hoch := 28.0) -> void: aktion = a; text = t; hoehe = hoch; mouse_filter = Control.MOUSE_FILTER_IGNORE; neu()
	func _enter_tree() -> void: add_to_group("zt_tasten")
	func _g() -> int: return maxi(20, int(hoehe * .78))
	func neu() -> void: custom_minimum_size = Vector2(Z.kappenbreite(Z.taste_name(aktion), hoehe) + (Z.breite(text, Stil.satz(), _g()) + hoehe * .38 if text != "" else 0.0), hoehe); queue_redraw()
	func _draw() -> void:
		var b := Z.taste(self, Z.taste_name(aktion), Vector2(0, (size.y - hoehe) * .5), hoehe); if text == "": return
		var p := Vector2(b + hoehe * .38, size.y * .5 + _g() * .31)
		if auf_bild: Z.auf_bild(self, text, p, Stil.satz(), _g(), farbe)
		else: Z.schreibe(self, text, p, Stil.satz(), _g(), farbe)

## Wert vorher -> nachher in echten Zahlen, darunter der Balken. Kein Unterschied: nur ein Wert
class Vergleich extends Control:
	var titel := ""; var ta := ""; var tn := ""; var g := 26; var balken: Balken; var besser := 0
	func _init(t := "", gr := 26) -> void: titel = t; g = gr; custom_minimum_size = Vector2(300, gr * 1.25 + 18.0); size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_IGNORE; balken = Balken.new(12); add_child(balken); resized.connect(_ordne)
	func _ordne() -> void: balken.position = Vector2(0, size.y - 14.0); balken.size = Vector2(size.x, 12)
	## alt, neu: 0..1 fuer den Balken. text_alt "63", text_neu "76 km/h" (oder leer = wie vorher)
	func setze(alt: float, neu: float, text_alt: String, text_neu := "", sofort := false) -> void: ta = text_alt; tn = text_neu; besser = int(signf(snappedf(neu - alt, .002))) * (-1 if balken.umgekehrt else 1); balken.setze(alt, neu, sofort); queue_redraw()
	func _draw() -> void:
		var y := g * .95; Z.schreibe(self, titel, Vector2(0, y), Stil.satz(), g, Stil.TEXT); var x := size.x
		if tn != "" and tn != ta: x -= Z.schreibe(self, tn, Vector2(x, y), Stil.schmal(), g, Stil.gewinn() if besser > 0 else (Stil.schlecht() if besser < 0 else Stil.TEXT), 2) + 10.0; x -= Z.schreibe(self, "→", Vector2(x, y), Stil.satz(), g - 2, Stil.TEXT2, 2) + 10.0
		Z.schreibe(self, ta, Vector2(x, y), Stil.schmal(), g, Stil.TEXT2 if tn != "" and tn != ta else Stil.TEXT, 2)

class Balken extends Control:
	var alt := 0.0; var neu := 0.0; var _a := 0.0; var _n := 0.0; var umgekehrt := false          ## umgekehrt: weniger ist besser (Gewicht)
	func _init(h := 8.0) -> void: custom_minimum_size = Vector2(80, h); size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_IGNORE; set_process(false)
	func setze(a: float, n: float, sofort := false) -> void: alt = clampf(a, 0, 1); neu = clampf(n, 0, 1); set_process(true); if sofort: _a = alt; _n = neu; queue_redraw()
	func _process(dt: float) -> void:
		var k := 1.0 - exp(-minf(dt, .05) * 14.0); _a = lerpf(_a, alt, k); _n = lerpf(_n, neu, k); queue_redraw(); if absf(_a - alt) + absf(_n - neu) < .002: _a = alt; _n = neu; set_process(false)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Stil.FLAECHE3); var a := size.x * _a; var n := size.x * _n; var k := minf(a, n); if k > .5: draw_rect(Rect2(0, 0, k, size.y), Stil.PAPIER)
		if n > a + .5: draw_rect(Rect2(a, 0, n - a, size.y), Stil.verlust() if umgekehrt else Stil.gewinn())
		if n < a - .5: draw_rect(Rect2(n, 0, a - n, size.y), Stil.gewinn() if umgekehrt else Stil.verlust())
