extends RefCounted
## BAUSTEINE TEIL 2: was Werkstatt, Haendler, Handy, Rathaus und Lobby zusaetzlich zu bausteine.gd brauchen.
##   T2.Posten.new(symbol, titel, unter, rechts)   Listenzeile mit zweiter Zeile (waehlbar, gewaehlt = Papierbalken); Felder: marke, marke_farbe, balken 0..1, an, gesperrt, farbe (Farbstrich), einzug, kopfzeile
##   T2.Wert.new(name)  setze(alt, neu, alt_text, neu_text, besser)      Zahl vorher -> nachher mit Balken
##   T2.Kurve.new()     setze(neu, alt, name_neu, name_alt)              Pruefstand: PS oben, Nm unten, gemeinsame Drehzahl; lauf 0..1 zeichnet sie nach und nach
##   T2.Farbfeld.new(farbe, name) · T2.Schild.new(text, farbe, gross) · T2.Kachel.new(symbol, name, farbe, zahl) · T2.Marke.new(text, farbe)
##   T2.Dreier.new(namen)  setze(i, vorher, nachher, text, besser)      drei Balken nebeneinander: Kraft, Spitze, Wheelie
##   T2.Teilkarte.new(id, breite)  Werkstatt-Karte: kopf(name, satz, marke, farbe, dran) · balken(namen) · hinweis(text, farbe) · haupt(text, ...) · zusatz(text, ...); Signal gezeigt
##   T2.Kartchen.new()  zeige(punkte, route)                             kleine Karte mit Punkten [{ort, farbe, symbol}]
##   T2.absatz(titel, text) · T2.zeile(links, rechts) · T2.kasten(titel) -> [Tafel, Spalte] · T2.feld(titel, wert, platzhalter, laenge) -> [Spalte, LineEdit]
const Stil := preload("res://scripts/ui/stil.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const Bild := preload("res://scripts/ui/kartenbild.gd")

# ------------------------------------------------------------------ Behaelter mit Text
static func absatz(titel: String, text: String, farbe: Variant = null) -> VBoxContainer:
	var v := B.spalte(4); if titel != "": v.add_child(Stil.label(titel, "kopf2"))
	if text != "": v.add_child(Stil.label(text, "text", farbe if farbe != null else Stil.TEXT2, true))
	return v
static func zeile(links: String, rechts: String, farbe: Variant = null, art := "zahl2") -> HBoxContainer:
	var r := B.reihe(12); r.size_flags_horizontal = Control.SIZE_EXPAND_FILL; var l := Stil.label(links, "text", Stil.TEXT2); l.size_flags_vertical = Control.SIZE_SHRINK_CENTER; r.add_child(l); r.add_child(B.fuell()); r.add_child(Stil.label(rechts, art, farbe)); return r
static func kasten(titel := "", innen := 22) -> Array:
	var k := B.Glas.new(innen); k.size_flags_horizontal = Control.SIZE_EXPAND_FILL; var v := B.spalte(10); k.add_child(v); if titel != "": v.add_child(Stil.label(titel, "kopf2"))
	return [k, v]
## Ein Satz in einer Liste. Nur ein Zustand bekommt ein Zeichen davor (Haken, Kreuz, Warnung, dafuer, dagegen), alles andere ist nur Text: Symbole vor jeder Zeile sagen nichts
const ZEICHEN := ["haken", "zu", "warnung", "plus", "minus"]
static func punkt(symbol: String, text: String, farbe: Color, art := "text") -> HBoxContainer:
	var r := B.reihe(12); r.size_flags_horizontal = Control.SIZE_EXPAND_FILL; if symbol in ZEICHEN: var s := Sym.rect(symbol, 22, farbe); s.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; r.add_child(s)
	r.add_child(Stil.label(text, art, null, true)); return r
static func feld(titel: String, wert: String, platz: String, laenge: int, hilfe := "") -> Array:
	var v := B.spalte(6); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; if titel != "": v.add_child(Stil.label(titel, "kopf2"))
	var e := LineEdit.new(); e.text = wert; e.placeholder_text = platz; e.max_length = laenge; e.custom_minimum_size.y = 50; e.accessibility_name = titel; e.select_all_on_focus = true
	e.add_theme_font_override("font", Stil.kopf()); e.add_theme_font_size_override("font_size", 24); e.context_menu_enabled = false; v.add_child(e); if hilfe != "": v.add_child(Stil.label(hilfe, "hinweis", null, true))
	return [v, e]

## Weicher Schatten oben und unten, damit Titel und Tasten ueber einem 3D-Bild lesbar bleiben (als erstes Kind einsetzen)
class Saum extends Control:
	func _init() -> void: set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; resized.connect(queue_redraw)
	func _draw() -> void:
		var v := size.y * .11; var o := size.y * .27; var u := size.y * .16; var a := Color(.02, .024, .03, .80); var n := Color(a, 0.0); draw_rect(Rect2(0, 0, size.x, v), a); draw_polygon(PackedVector2Array([Vector2(0, v), Vector2(size.x, v), Vector2(size.x, o), Vector2(0, o)]), PackedColorArray([a, a, n, n])); draw_polygon(PackedVector2Array([Vector2(0, size.y - u), Vector2(size.x, size.y - u), size, Vector2(0, size.y)]), PackedColorArray([n, n, a, a]))

# ------------------------------------------------------------------ Listenzeile mit zweiter Zeile
class Posten extends "res://scripts/ui/bausteine.gd".Druck:
	var titel := ""; var symbol := ""; var unter := ""; var rechts := ""; var rechts_farbe := Stil.TEXT; var unter_farbe := Stil.TEXT2; var marke := ""; var marke_farbe := Stil.TEXT2
	var balken := -1.0; var an := false; var gesperrt := false; var farbe := Color(0, 0, 0, 0); var einzug := 0; var kopfzeile := false; var offen := false; var pfeil := false; var schluessel: Variant = ""; var x_links := 0.0; var spalte: Spalte = null          ## x_links: so weit beginnt der Balken links vor der Zeile. spalte: er endet an ihrer schraegen Kante
	func _init(sym := "", t := "", u := "", re := "", hoch := 66.0) -> void: super(); symbol = sym; titel = t; unter = u; rechts = re; accessibility_name = t; accessibility_description = u; custom_minimum_size = Vector2(300, hoch); size_flags_horizontal = Control.SIZE_EXPAND_FILL
	## Schrift auf dem Papierbalken wird dunkel. Farben (Warnung, gut) bleiben als Farbe erkennbar, nur eben dunkler
	static func _tinte(f: Color, e: float) -> Color: return f if e < .45 else (Stil.RUSS if f.s < .25 else f.darkened(.5))
	func _draw() -> void:
		var wb: float = spalte.bis(self) if spalte else size.x
		var e := weich(); var hell := e > .45; var m := size.y * .5; var s := size.y * Stil.SCHRAEGE; var x := (18.0 if x_links <= 0.0 else 0.0) + einzug; var blass := gesperrt or disabled; var ti := Stil.RUSS if hell else (Stil.TEXT3 if blass else Stil.TEXT); var hat := unter != "" or balken >= 0.0
		if an and not hell: Z.balken(self, Rect2(einzug, 0, size.x - einzug, size.y), Stil.FLAECHE3)
		if an: Z.schraege(self, Rect2(einzug - 2.0, 0, 5, size.y), Stil.PAPIER if not hell else Stil.RUSS, 0.0)
		if e > .003: Z.balken(self, Rect2(einzug - x_links, 0, wb - einzug + x_links, size.y), Color(Stil.PAPIER, minf(1.0, e * 1.6)))
		if farbe.a > 0.0: Z.schraege(self, Rect2(x, m - 17, 20, 34), farbe); x += 46
		elif symbol != "" and kopfzeile: Sym.male(self, symbol, Vector2(x + 12, m), 24, ti); x += 42
		var re := wb - 16.0 - s; if kopfzeile or pfeil: Sym.male(self, ("pfeil_o" if offen else "pfeil_u") if kopfzeile else "pfeil_r", Vector2(re - 6, m), 18, ti); re -= 28
		var g := 26 if size.y >= 60.0 else 24; var y := m - 3.0 if hat else m + g * .345
		if rechts != "": re -= Z.schreibe(self, rechts, Vector2(re, m + g * .345), Stil.schmal(), g, _tinte(rechts_farbe if not blass else Stil.TEXT3, e), 2) + 16.0
		if marke != "": re -= Z.schreibe(self, marke, Vector2(re, m + 8.0), Stil.satz(), 22, _tinte(marke_farbe if not blass else Stil.TEXT3, e), 2) + 16.0
		Z.schreibe(self, titel, Vector2(x, y), Stil.titel() if hell else Stil.liste(), Z.passend(titel, Stil.titel(), g, re - x, 21), ti, 0, re - x)
		if unter != "": Z.schreibe(self, unter, Vector2(x, m + 22.0), Stil.satz(), 21, _tinte(unter_farbe if not blass else Stil.TEXT3, e), 0, re - x)
		if balken >= 0.0: var br := Rect2(x, m + 11 if unter == "" else size.y - 7, re - x, 6 if unter == "" else 4); draw_rect(br, Stil.FLAECHE3 if not hell else Color(Stil.RUSS, .25)); if balken > .01: draw_rect(Rect2(br.position, Vector2(br.size.x * balken, br.size.y)), _tinte(Stil.status(balken), e))

# ------------------------------------------------------------------ Vorher -> Nachher
## Balken wie B.Balken; umgekehrt = weniger ist besser (Gewicht, Bremsweg): mehr wird dann rot, weniger gruen
class Strich extends "res://scripts/ui/bausteine.gd".Balken:
	func _init(h := 8.0) -> void: super(h)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Stil.FLAECHE3); var a := size.x * _a; var n := size.x * _n; var gu := Stil.gut() if not umgekehrt else Stil.schlecht(); var sl := Stil.schlecht() if not umgekehrt else Stil.gut()
		if n > a + .5: draw_rect(Rect2(0, 0, n, size.y), gu)
		if n < a - .5: draw_rect(Rect2(0, 0, a, size.y), sl)
		if minf(a, n) > .5: draw_rect(Rect2(0, 0, minf(a, n), size.y), Stil.TEXT)
class Wert extends Control:
	var name_ := ""; var at := ""; var nt := ""; var gut := 0; var balken: Control
	func _init(n := "") -> void: name_ = n; custom_minimum_size = Vector2(240, 40); size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_IGNORE; balken = Strich.new(6); balken.set_anchors_preset(Control.PRESET_BOTTOM_WIDE); balken.offset_top = -10; balken.offset_bottom = -4; add_child(balken)
	## besser: 1 = Verbesserung (gruen), -1 = Verschlechterung (rot), 0 = gleich
	func setze(a: float, n: float, alt_text: String, neu_text: String, besser := 0, sofort := false) -> void: at = alt_text; nt = neu_text; gut = besser; balken.setze(a, n, sofort); queue_redraw()
	func _draw() -> void:
		var y := 23.0; Z.schreibe(self, name_, Vector2(0, y), Stil.satz(), 22, Stil.TEXT2); var x := size.x; var gleich := at == nt or gut == 0
		x -= Z.schreibe(self, nt, Vector2(x, y), Stil.schmal(), 24, Stil.TEXT if gleich else (Stil.gut() if gut > 0 else Stil.schlecht()), 2) + 8
		if at != nt: Sym.male(self, "pfeil_r", Vector2(x - 8, y - 8), 14, Stil.TEXT3); x -= 22; Z.schreibe(self, at, Vector2(x, y), Stil.schmal(), 22, Stil.TEXT2, 2)

# ------------------------------------------------------------------ Pruefstandskurve. Zwei Felder uebereinander, gemeinsame Drehzahl: nie zwei Massstaebe in einem Feld.
class Kurve extends Control:
	var neu_: Array = []; var alt_: Array = []; var name_neu := "Jetzt"; var name_alt := "Serie"; var lauf := 1.0: set = _l
	var _maus := -1.0; var _pmax := 5.0; var _nmax := 8.0; var _dmax := 8000.0
	func _init() -> void: custom_minimum_size = Vector2(420, 380); size_flags_horizontal = Control.SIZE_EXPAND_FILL; size_flags_vertical = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_PASS; mouse_exited.connect(func() -> void: _maus = -1.0; queue_redraw()); resized.connect(queue_redraw)
	func _l(x: float) -> void: lauf = x; queue_redraw()
	func setze(n: Array, a: Array, nn := "Jetzt", na := "Serie") -> void:
		neu_ = n; alt_ = a; name_neu = nn; name_alt = na; var p := 1.0; var m := 1.0; var d := 6000.0; for q: Vector3 in n + a: p = maxf(p, q.y); m = maxf(m, q.z); d = maxf(d, q.x)
		_pmax = _rund(p * 1.12); _nmax = _rund(m * 1.12); _dmax = ceilf(d / 1000.0) * 1000.0; queue_redraw()
	static func _rund(x: float) -> float:
		for s: float in [4, 6, 8, 10, 12, 16, 20, 24, 30, 40, 50, 60, 80, 100, 120, 160, 200]: if x <= s: return s
		return ceilf(x / 50.0) * 50.0
	func _gui_input(e: InputEvent) -> void: if e is InputEventMouseMotion: _maus = e.position.x; queue_redraw()
	static func bei(k: Array, n: float) -> Vector3:
		if k.is_empty() or n < k[0].x or n > k[-1].x: return Vector3.ZERO
		for i in range(1, k.size()): if k[i].x >= n: return (k[i - 1] as Vector3).lerp(k[i], (n - k[i - 1].x) / maxf(k[i].x - k[i - 1].x, .01))
		return k[-1]
	func _draw() -> void:
		var oben := 34.0; var li := 46.0; var unten := 30.0; var luecke := 34.0; var h := (size.y - oben - unten - luecke) * .5; var b := size.x - li - 8.0; var x := 0.0
		# Legende
		draw_rect(Rect2(li, 12, 22, 3), Stil.AKZENT); x = li + 30 + Z.schreibe(self, name_neu, Vector2(li + 30, 20), Stil.inter(560), 16, Stil.TEXT) + 26
		if not alt_.is_empty(): _strich([Vector2(x, 13), Vector2(x + 22, 13)], Stil.TEXT2, 2.0); Z.schreibe(self, name_alt, Vector2(x + 30, 20), Stil.inter(), 16, Stil.TEXT2)
		var ganz := lauf >= .999
		for f in 2:
			var r := Rect2(li, oben + f * (h + luecke), b, h); var mx := _pmax if f == 0 else _nmax; var stufen := 4 if h > 110 else 2
			for i in stufen + 1:
				var y := r.end.y - r.size.y * i / stufen; draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, .16 if i == 0 else .055), 1.0); var w := mx * i / stufen; Z.schreibe(self, Stil.komma(w, 0 if absf(w - roundf(w)) < .01 else 1), Vector2(r.position.x - 9, y + 5), Stil.inter_zahl(), 14, Stil.TEXT3, 2)
			for n in range(0, int(_dmax) + 1, 1000 if _dmax < 9000 else 2000):
				var xx := r.position.x + r.size.x * n / _dmax; if n > 0: draw_line(Vector2(xx, r.position.y), Vector2(xx, r.end.y), Color(1, 1, 1, .035), 1.0)
				if f == 1: Z.schreibe(self, Stil.tausender(n), Vector2(clampf(xx, li + 10, size.x - 22), r.end.y + 20), Stil.inter_zahl(), 14, Stil.TEXT3, 1)
			Z.schreibe(self, "Kraft (PS)" if f == 0 else "Zug (Nm)", Vector2(r.position.x + 10, r.position.y + 20), Stil.kopf(), 20, Stil.TEXT2)
			_linie(alt_, f, r, mx, Stil.TEXT2, 1.0, true); _linie(neu_, f, r, mx, Stil.AKZENT, lauf, false)
			if ganz: _gipfel(alt_, f, r, mx, false); _gipfel(neu_, f, r, mx, true)
		# Fadenkreuz: Maus oder laufender Prueflauf
		var n := lauf * _dmax if not ganz else ((_maus - li) / b * _dmax if _maus >= li and _maus <= li + b else -1.0)
		if n >= 0.0:
			var xx := li + b * n / _dmax; draw_line(Vector2(xx, oben), Vector2(xx, size.y - unten), Color(1, 1, 1, .4), 1.0); var a := bei(neu_, n); var v := bei(alt_, n)
			if a != Vector3.ZERO:
				for f in 2: var y := oben + f * (h + luecke) + h * (1.0 - a[1 + f] / (_pmax if f == 0 else _nmax)); draw_circle(Vector2(xx, y), 6, Stil.GRUND); draw_circle(Vector2(xx, y), 4.5, Stil.AKZENT, true, -1, true)
			var t := "%s U/min    %s PS    %s Nm" % [Stil.tausender(roundi(n / 50.0) * 50), Stil.komma(a.y), Stil.komma(a.z)]; if v != Vector3.ZERO and ganz: t += "    vorher %s / %s" % [Stil.komma(v.y), Stil.komma(v.z)]
			var tb := Z.breite(t, Stil.inter_zahl(), 15) + 20; var tx := clampf(xx - tb * .5, li, size.x - tb); draw_style_box(Stil.box(Stil.FLAECHE2, 6, Color(1, 1, 1, .12)), Rect2(tx, oben + h + 4, tb, 26)); Z.schreibe(self, t, Vector2(tx + 10, oben + h + 22), Stil.inter_zahl(), 15, Stil.TEXT)
	func _linie(k: Array, f: int, r: Rect2, mx: float, c: Color, bis: float, gestrichelt: bool) -> void:
		var p := PackedVector2Array(); for q: Vector3 in k: if q.x <= bis * _dmax + .1: p.append(Vector2(r.position.x + r.size.x * q.x / _dmax, r.end.y - r.size.y * clampf(q[1 + f] / mx, 0, 1)))
		if p.size() < 2: return
		if gestrichelt: _strich(p, c, 2.0); return
		var fl := PackedVector2Array(p); fl.append(Vector2(p[-1].x, r.end.y)); fl.append(Vector2(p[0].x, r.end.y)); if Geometry2D.triangulate_polygon(fl).size() > 0: draw_colored_polygon(fl, Color(c, .10))
		draw_polyline(p, c, 2.5, true)
	func _strich(p: Array, c: Color, d: float) -> void:
		var rest := 7.0; var an := true
		for i in range(1, p.size()):
			var a: Vector2 = p[i - 1]; var l := a.distance_to(p[i]); var ri: Vector2 = (p[i] - a) / maxf(l, .001); var s := 0.0
			while s < l:
				var w := minf(rest, l - s); if an: draw_line(a + ri * s, a + ri * (s + w), c, d, true)
				s += w; rest -= w; if rest <= .001: an = not an; rest = 7.0 if an else 5.0
	func _gipfel(k: Array, f: int, r: Rect2, mx: float, vorn: bool) -> void:
		if k.is_empty(): return
		var g: Vector3 = k[0]; for q: Vector3 in k: if q[1 + f] > g[1 + f]: g = q
		var p := Vector2(r.position.x + r.size.x * g.x / _dmax, r.end.y - r.size.y * g[1 + f] / mx)
		if vorn: draw_circle(p, 6.5, Stil.GRUND, true, -1, true); draw_circle(p, 4.5, Stil.AKZENT, true, -1, true); var t := "%s %s" % [Stil.komma(g[1 + f]), "PS" if f == 0 else "Nm"]; var tb := Z.breite(t, Stil.zahl_fett(), 21); Z.schreibe(self, t, Vector2(clampf(p.x, r.position.x + tb * .5 + 28 + Z.breite("Kraft (PS)" if f == 0 else "Zug (Nm)", Stil.kopf(), 20), r.end.x - tb * .5), maxf(p.y - 13, r.position.y + 14)), Stil.zahl_fett(), 21, Stil.TEXT, 1)

# ------------------------------------------------------------------ Kleinteile
class Farbfeld extends "res://scripts/ui/bausteine.gd".Druck:
	var farbe := Color.WHITE; var an := false; var titel := ""
	func _init(f := Color.WHITE, n := "", g := 54.0) -> void: super(); farbe = f; titel = n; tooltip_text = n; accessibility_name = n; custom_minimum_size = Vector2(g, g)
	func _draw() -> void:
		var e := weich(); var r := Rect2(3, 2.0 - 2.0 * e, size.x - 12, size.y - 12); if farbe.get_luminance() < .09 or e > .45: Z.schraege(self, r.grow(2), Stil.FLAECHE3 if e < .45 else Stil.PAPIER)
		Z.schraege(self, r, farbe)
		if an or e > .01: Z.schraege(self, Rect2(1, size.y - 6, size.x - 8, 5), Color(Stil.PAPIER, 1.0 if an else e))
		if an: Sym.male(self, "haken", r.get_center() + Vector2(3, 0), minf(22.0, r.size.x * .7), Color.BLACK if farbe.get_luminance() > .45 else Color.WHITE)

## Echtes Kennzeichen im Kleinen: Versicherungskennzeichen (Ziffern oben, Buchstaben unten) oder zweizeiliges Motorradschild
class Schild extends Control:
	const FARBE := {blau = Color("#1c3f94"), gruen = Color("#0f6b3a"), schwarz = Color("#15171a")}
	var text := ""; var farbe := "blau"; var gross := false; var jahr := ""
	func _init(t := "", f := "blau", g := false, h := 120.0) -> void: text = t; farbe = f; gross = g; custom_minimum_size = Vector2(h * (1.4 if g else .78), h); mouse_filter = Control.MOUSE_FILTER_IGNORE; resized.connect(queue_redraw)
	func setze(t: String, f: String, g: bool) -> void: text = t; farbe = f; gross = g; custom_minimum_size.x = custom_minimum_size.y * (1.4 if g else .78); queue_redraw()
	func _draw() -> void:
		var h := custom_minimum_size.y; var r := Rect2(Vector2.ZERO, Vector2(custom_minimum_size.x, h)); r.position = (size - r.size) * .5; var c: Color = FARBE.get(farbe, FARBE.blau); var leer := text.strip_edges() == ""
		if leer: draw_rect(r, Stil.FLAECHE3); Sym.male(self, "zu", r.get_center() - Vector2(0, h * .08), h * .3, Stil.TEXT3); Z.schreibe(self, "ohne", Vector2(r.get_center().x, r.end.y - h * .14), Stil.kopf(), int(h * .16), Stil.TEXT3, 1); return
		draw_style_box(Stil.box(Color("#f3f2ec"), int(h * .07)), r); draw_style_box(Stil.rahmen(c if not gross else Color("#15171a"), int(h * .055), maxi(2, int(h * .022))), r.grow(-h * .025)); var t := text.split(" ", false); var f := Stil.kopf()
		if gross:
			var oben := t[0] if t.size() > 0 else ""; var unten := " ".join(t.slice(1)); draw_style_box(Stil.box(Color("#1d4ea3"), 3), Rect2(r.position + Vector2(h * .06, h * .08), Vector2(h * .15, h * .38))); Z.schreibe(self, "D", r.position + Vector2(h * .135, h * .40), f, int(h * .14), Color.WHITE, 1)
			_passend(oben, Vector2(r.get_center().x + h * .08, r.position.y + h * .46), f, int(h * .42), r.size.x * .6, c if farbe == "schwarz" else Color("#15171a")); _passend(unten, Vector2(r.get_center().x, r.position.y + h * .90), f, int(h * .42), r.size.x * .86, Color("#15171a"))
		else:
			_passend(t[0] if t.size() > 0 else "", Vector2(r.get_center().x, r.position.y + h * .47), f, int(h * .44), r.size.x * .84, c); _passend(t[1] if t.size() > 1 else "", Vector2(r.get_center().x, r.position.y + h * .83), f, int(h * .40), r.size.x * .84, c); Z.schreibe(self, "ZWEITAKT", Vector2(r.get_center().x, r.position.y + h * .945), f, maxi(8, int(h * .075)), c, 1)
	func _passend(t: String, p: Vector2, f: Font, g: int, b: float, c: Color) -> void:
		while g > 8 and Z.breite(t, f, g) > b: g -= 1
		Z.schreibe(self, t, p, f, g, c, 1)

## App auf dem Handy: Flaeche in einer Farbe mit Zeichen, darunter der Name. Gewaehlt = Papier
class Kachel extends "res://scripts/ui/bausteine.gd".Druck:
	var symbol := ""; var titel := ""; var farbe := Stil.AKZENT; var zahl := 0
	func _init(s := "", t := "", f := Stil.AKZENT, z := 0) -> void: super(); symbol = s; titel = t; farbe = f; zahl = z; accessibility_name = t; custom_minimum_size = Vector2(118, 128)
	func _draw() -> void:
		var e := weich(); var g := 84.0 - 4.0 * gedr; var c := Vector2(size.x * .5, 48); var r := Rect2(c - Vector2(g, g) * .5, Vector2(g, g)); draw_rect(r, farbe.darkened(.35).lerp(Stil.PAPIER, minf(1.0, e * 1.6)))
		Sym.male(self, symbol, c, 44, Stil.RUSS if e > .45 else Color.WHITE); Z.schreibe(self, titel, Vector2(size.x * .5, 118), Stil.satz(), 21, Stil.TEXT, 1, size.x)
		if zahl > 0: var t := str(mini(zahl, 99)); var b := maxf(28.0, Z.breite(t, Stil.schmal(), 20) + 14.0); draw_rect(Rect2(r.end.x - b + 6, r.position.y - 6, b, 28), Stil.SCHILD); Z.schreibe(self, t, Vector2(r.end.x - b * .5 + 6, r.position.y + 15), Stil.schmal(), 20, Stil.RUSS, 1)

## Ein Wort in Farbe, das den Zustand sagt: Legal, Angebot. voll = auf Farbflaeche
class Marke extends Control:
	var text := ""; var farbe := Stil.AKZENT; var g := 20; var voll := false
	func _init(t := "", f := Stil.AKZENT, gr := 20, v := false) -> void: g = maxi(20, gr); farbe = f; voll = v; mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; size_flags_vertical = Control.SIZE_SHRINK_CENTER; setze(t, f)
	func setze(t: String, f: Color) -> void: text = t; farbe = f; custom_minimum_size = Vector2(Z.breite(t, Stil.liste(), g) + (g * 1.2 if voll else 2.0), g * 1.5); queue_redraw()
	func _draw() -> void:
		if voll: Z.schraege(self, Rect2(0, 0, custom_minimum_size.x - g * .3, custom_minimum_size.y), farbe)
		Z.schreibe(self, text, Vector2(g * .6 if voll else 0.0, custom_minimum_size.y * .5 + g * .345), Stil.liste(), g, (Stil.RUSS if farbe.get_luminance() > .3 else Stil.PAPIER) if voll else farbe)

# ------------------------------------------------------------------ Werkstatt: eine Karte je Teil, genau ein Hauptknopf
class Dreier extends Control:
	var n: Array = []; var w: Array = []; var _t := 1.0
	func _init(namen: Array) -> void: n = namen; custom_minimum_size = Vector2(200, 48); size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_IGNORE; for i in n.size(): w.append([0.0, 0.0, "", 0])
	## a, b = 0..1; besser: 1 gruen, -1 rot, 0 gleich
	func setze(i: int, a: float, b: float, text: String, besser: int) -> void: w[i] = [clampf(a, 0, 1), clampf(b, 0, 1), text, besser]; _t = 1.0 if Stil.ruhig else 0.0; set_process(true); queue_redraw()
	func _process(dt: float) -> void: _t = minf(_t + dt * 4.0 / maxf(Engine.time_scale, .05), 1.0); queue_redraw(); if _t >= 1.0: set_process(false)
	func _draw() -> void:
		var luft := 22.0; var b := (size.x - luft * (n.size() - 1)) / n.size()
		for i in n.size():
			var x := i * (b + luft); var q: Array = w[i]; var f: Color = Stil.TEXT if q[3] == 0 else (Stil.gut() if q[3] > 0 else Stil.schlecht()); Z.schreibe(self, n[i], Vector2(x, 20), Stil.inter(), 16, Stil.TEXT2); Z.schreibe(self, q[2], Vector2(x + b, 21), Stil.zahl_fett(), 21, f, 2)
			var y := 31.0; var a: float = q[0]; var e: float = lerpf(a, q[1], Stil.sanft(_t)); draw_rect(Rect2(x, y, b, 8), Stil.FLAECHE3); var mi := maxf(minf(a, e) * b, 2.0)
			if absf(e - a) * b > .8: draw_rect(Rect2(x, y, maxf(a, e) * b, 8), f)
			draw_rect(Rect2(x, y, mi, 8), Stil.TEXT)

class Teilkarte extends PanelContainer:
	signal gezeigt
	var id := ""; var dran := false; var knopf: B.Knopf; var zweiter: B.Knopf; var werte: Dreier; var breite := 500.0; var schluessel := ""; var kompakt := false
	var _v: VBoxContainer; var _rechts: VBoxContainer; var _hell := false
	func _init(id_: String, breite_: float, eng := false) -> void:
		id = id_; schluessel = "t:" + id_; breite = breite_ - 36.0; kompakt = eng; mouse_filter = Control.MOUSE_FILTER_PASS; size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_theme_stylebox_override("panel", Stil.leer(18, 13, 18, 14))
		_v = B.spalte(8); _v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if eng: var r := B.reihe(14); add_child(r); r.add_child(_v); _v.size_flags_vertical = Control.SIZE_SHRINK_CENTER; _rechts = B.spalte(0); _rechts.alignment = BoxContainer.ALIGNMENT_CENTER; r.add_child(_rechts); breite -= 256.0
		else: add_child(_v)
		mouse_entered.connect(func() -> void: gezeigt.emit()); resized.connect(queue_redraw)
	func kopf(name_: String, satz: String, marke := "", farbe := Color.WHITE, dran_ := false) -> void:
		dran = dran_; var r := B.reihe(10); _v.add_child(r); if dran: var h := Sym.rect("haken", 22, Stil.AKZENT); h.size_flags_vertical = Control.SIZE_SHRINK_CENTER; r.add_child(h)
		var l := Stil.label(name_, "kopf2", null, true); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.custom_minimum_size.x = breite - (Z.breite(marke, Stil.kopf(), 16) + 32.0 if marke != "" and not kompakt else 0.0) - (34.0 if dran else 0.0); r.add_child(l)
		if marke != "": var m := Marke.new(marke, farbe, 16); (r if not kompakt else _v).add_child(m)
		if satz != "": var s := Stil.label(satz, "leise", Stil.TEXT2, true); s.custom_minimum_size.x = breite; _v.add_child(s); if kompakt and marke != "": _v.move_child(s, 1)
	func balken(namen: Array) -> void: werte = Dreier.new(namen); _v.add_child(werte)
	func hinweis(text: String, farbe: Color, symbol := "") -> void:
		if symbol == "": var l := Stil.label(text, "hinweis", farbe, true); l.custom_minimum_size.x = breite; _v.add_child(l); return
		var p := B.reihe(10); var s := Sym.rect(symbol, 20, farbe); s.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; p.add_child(s); var t := Stil.label(text, "leise", farbe, true); t.custom_minimum_size.x = breite - 32.0; p.add_child(t); _v.add_child(p)
	func _knopf(t: String, art: String, sym: String, preis: String, tu: Callable) -> B.Knopf:
		var k := B.Knopf.new(t, art, sym); k.preis = preis; k.hoehe = 48.0; k.messen(); k.size_flags_horizontal = Control.SIZE_EXPAND_FILL; if kompakt: k.custom_minimum_size.x = 256.0
		k.set_meta("teil", id)
		if tu.is_valid(): k.pressed.connect(tu)
		k.focus_entered.connect(func() -> void: _hell = true; queue_redraw(); gezeigt.emit()); k.focus_exited.connect(func() -> void: _hell = false; queue_redraw()); (_rechts if kompakt else _v).add_child(k); return k
	func haupt(t: String, art := "haupt", sym := "", preis := "", tu := Callable()) -> B.Knopf: knopf = _knopf(t, art, sym, preis, tu); return knopf
	func zusatz(t: String, sym := "", preis := "", tu := Callable()) -> B.Knopf: zweiter = _knopf(t, "normal", sym, preis, tu); return zweiter
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size); draw_style_box(Stil.box(Color(1, 1, 1, .085 if _hell else (.065 if dran else .038)), 10), r)
		if dran: draw_style_box(Stil.rahmen(Color(Stil.AKZENT, .6), 10, 2), r)
		elif _hell: draw_style_box(Stil.rahmen(Color(1, 1, 1, .22), 10, 1), r)

## Kleine Karte fuer Handy: Punkte und Route aus der grossen Karte, passt den Ausschnitt selbst an
class Kartchen extends Control:
	var _k := Node2D.new(); var _m: Array = []; var _p: Array = []; var _r := PackedVector2Array(); var _s := 1.0; var _zeichen := Control.new()
	func _init(hoch := 240.0) -> void:
		custom_minimum_size = Vector2(200, hoch); clip_contents = true; size_flags_horizontal = Control.SIZE_EXPAND_FILL; mouse_filter = Control.MOUSE_FILTER_IGNORE; var g := ColorRect.new(); g.color = Color("#12171a"); g.set_anchors_preset(Control.PRESET_FULL_RECT); g.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(g); add_child(_k); _zeichen.set_anchors_preset(Control.PRESET_FULL_RECT); _zeichen.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_zeichen); _zeichen.draw.connect(_male); resized.connect(_passe)
	func _ready() -> void: _m = Bild.ebenen(_k, true, 1.1); _passe()
	func zeige(punkte: Array, route := PackedVector2Array()) -> void: _p = punkte; _r = route; _passe()
	func _passe() -> void:
		if _p.is_empty() or size.x < 10: return
		var r := Rect2(_p[0].ort, Vector2.ZERO); for q: Dictionary in _p: r = r.expand(q.ort)
		for q in _r: r = r.expand(q)
		r = r.grow(90.0); _s = clampf(minf(size.x / maxf(r.size.x, 1), size.y / maxf(r.size.y, 1)), .1, 1.4); _k.scale = Vector2.ONE * _s; _k.position = size * .5 - r.get_center() * _s
		for m in _m: if m is ShaderMaterial: m.set_shader_parameter("px", 1.0 / _s)
		_zeichen.queue_redraw()
	func _male() -> void:
		if _r.size() > 1:
			var l := PackedVector2Array(); for q in _r: l.append(_k.position + q * _s)
			_zeichen.draw_polyline(l, Color(Stil.GRUND, .8), 8.0, true); _zeichen.draw_polyline(l, Stil.AKZENT, 4.0, true)
		for q: Dictionary in _p:
			var o: Vector2 = _k.position + q.ort * _s; var f: Color = q.get("farbe", Stil.AKZENT); _zeichen.draw_circle(o, 17, Stil.GRUND, true, -1, true); _zeichen.draw_circle(o, 15, f, true, -1, true); Sym.male(_zeichen, str(q.get("symbol", "ziel")), o, 20, Stil.AUF_AKZENT if f.get_luminance() > .35 else Color.WHITE)
