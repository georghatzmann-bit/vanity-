extends RefCounted
## ZEICHENHILFEN fuer alles, was selbst malt (Anzeige beim Fahren, Listen, Karte). Alles statisch, p = Grundlinie der Schrift.
##   Z.schreibe(ci, "Text", p, Stil.liste(), 42, Stil.PAPIER, ausr, hoechstbreite)    Text auf fester Flaeche. ausr 0 links, 1 Mitte, 2 rechts
##   Z.auf_bild(...)            dasselbe mit Schatten: Text direkt auf dem Spielbild
##   Z.balken(ci, Rect2)        fester Balken, rechts schraeg (gewaehlte Zeile, Meldung) · Z.schraege(ci, Rect2) beidseitig schraeg
##   Z.schild(ci, "Rekord", p, hoehe)      Schildchen in Gelb (oder ROT), gibt die Breite zurueck
##   Z.taste(ci, "F", p, hoehe)            Taste: Quadrat in Papier. Z.tun(ci, "Aufsteigen", "interagieren", rechts_unten)   Wort und Taste
const Stil := preload("res://scripts/ui/stil.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
static var gamepad := false                ## zuletzt benutztes Geraet (setzt ui.gd)
static var zu_eng: Array[String] = []      ## Texte, die gekuerzt werden mussten (fuer dev/test_ui.gd)

# ------------------------------------------------------------------ Schrift
## Schriftgroesse mit dem Ausgleich der alten Schriftnamen (stil.gd: mal)
static func gr(f: Font, g: int) -> int: var m := Stil.mal(f); return g if m == 1.0 else maxi(8, roundi(g * m))
static func breite(t: String, f: Font, g: int) -> float: return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, gr(f, g)).x
## Text mit Grundlinie bei y; max_b > 0 kuerzt mit "…". ausr: 0 links, 1 Mitte, 2 rechts (p.x = Bezugspunkt). Gibt die Breite zurueck.
static func schreibe(ci: CanvasItem, t: String, p: Vector2, f: Font, g: int, farbe: Color, ausr := 0, max_b := 0.0) -> float:
	if t == "": return 0.0
	var b := breite(t, f, g)
	if max_b > 0.0 and b > max_b: t = kuerze(t, f, g, max_b); b = breite(t, f, g)
	ci.draw_string(f, Vector2(p.x - b * .5 * ausr, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, gr(f, g), farbe); return b
static func kuerze(t: String, f: Font, g: int, max_b: float) -> String:
	if breite(t, f, g) <= max_b: return t
	if not t in zu_eng: zu_eng.append(t)
	while t.length() > 1 and breite(t + "…", f, g) > max_b: t = t.left(-1)
	return t.strip_edges(false) + "…"
## Groesse, bei der t in max_b passt (nie unter min_g). Erst kleiner, dann erst kuerzen
static func passend(t: String, f: Font, g: int, max_b: float, min_g := 20) -> int:
	var b := breite(t, f, g); return g if b <= max_b else maxi(min_g, int(g * max_b / b))
## Text direkt auf dem Spielbild. Drei Lagen dunkel dahinter (eng, mittel, weich), damit er vor Himmel und Hauswand lesbar bleibt
static func auf_bild(ci: CanvasItem, t: String, p: Vector2, f: Font, g: int, farbe: Color, ausr := 0, max_b := 0.0) -> float:
	if t == "" or farbe.a <= .004: return 0.0
	if max_b > 0.0: t = kuerze(t, f, g, max_b)
	var s := gr(f, g); var b := breite(t, f, g); var o := Vector2(p.x - b * .5 * ausr, p.y); var a := farbe.a * farbe.a; var stark := 1.6 if Stil.kontrast else 1.0; var w := clampf(s * .11, 5.0, 16.0)
	var kl := 1.0 - smoothstep(34.0, 70.0, float(s))          # kleine Schrift hat duenne Striche: dort ist der Schein kraeftiger, sonst verschwindet sie vor Wolken und heller Wand
	for q: Array in [[w * 1.5, .14 + .10 * kl, w * .30], [w * .8, .23 + .13 * kl, w * .22], [w * .32, .55 + .10 * kl, 1.5]]: ci.draw_string_outline(f, o + Vector2(0, q[2]), t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, int(q[0]), Color(.047, .043, .031, minf(1.0, q[1] * stark) * a))
	ci.draw_string(f, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, farbe); return b

## Weicher dunkler Schein hinter Schrift auf hellem Bild (Markise, Pflaster, weisse Wand). Laeuft nach allen Seiten auf null aus, darum sieht man keinen Rand. a = Kraft in der Mitte
static var _schein: GradientTexture2D
static func schein(ci: CanvasItem, r: Rect2, a := .5) -> void:
	if _schein == null:
		var g := Gradient.new(); g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC; g.offsets = PackedFloat32Array([0.0, .5, 1.0]); g.colors = PackedColorArray([Color(.047, .043, .031, 1), Color(.047, .043, .031, .66), Color(.047, .043, .031, 0)])
		_schein = GradientTexture2D.new(); _schein.gradient = g; _schein.fill = GradientTexture2D.FILL_RADIAL; _schein.fill_from = Vector2(.5, .5); _schein.fill_to = Vector2(1, .5); _schein.width = 128; _schein.height = 128
	ci.draw_texture_rect(_schein, r, false, Color(1, 1, 1, minf(1.0, a * (1.3 if Stil.kontrast else 1.0))))

## Derselbe Schein passend zu einem Stueck Text: r = Rahmen um die Schrift. Schwach halten: vor blauem Himmel saehe man sonst einen dunklen Fleck. Fuer Saetze, die vor Himmel oder heller Wand stehen koennen
static func hof(ci: CanvasItem, r: Rect2, a := .24) -> void: schein(ci, r.grow_individual(r.size.x * .20 + 50.0, r.size.y * .35 + 34.0, r.size.x * .20 + 50.0, r.size.y * .35 + 34.0), a)

## Grosse Ziffern und Woerter schon beim Laden in den Zwischenspeicher, damit das Spiel beim ersten "7" nicht stockt
static func vorwaermen(f: Font, g: int, zeichen: String, bild := true) -> void:
	var s := gr(f, g); var ts := TextServerManager.get_primary_interface(); var w := clampf(s * .11, 5.0, 16.0); var gross: Array[int] = [0]; if bild: gross.append_array([int(w * 1.5), int(w * .8), int(w * .32)] as Array[int])
	var id: RID = f.get_rids()[0]; for o in gross: for c in zeichen: ts.font_render_glyph(id, Vector2i(s, o), ts.font_get_glyph_index(id, s, c.unicode_at(0), 0))

## Text auf hoechstens n Zeilen verteilt (gemerkt, damit es nicht jedes Bild neu gerechnet wird). Zu lang: die letzte Zeile endet mit "…"
static var _umbr := {}
static func zeilen(t: String, f: Font, g: int, max_b: float, n := 2) -> PackedStringArray:
	if t == "": return PackedStringArray()
	var k := "%s|%d|%d|%d|%d" % [t, f.get_instance_id(), g, int(max_b), n]; if _umbr.has(k): return _umbr[k]
	var l := PackedStringArray(); var z := ""; var w := t.split(" ", false)
	for i in w.size():
		var v := w[i] if z == "" else z + " " + w[i]
		if z != "" and breite(v, f, g) > max_b:
			if l.size() == n - 1: z = kuerze(" ".join(w.slice(i - z.split(" ").size())), f, g, max_b); break
			l.append(z); z = w[i]
		else: z = v
	if z != "": l.append(z)
	if l.size() > 1 and not l[-1].ends_with("…"):          # keine einzelnen Woerter in der letzten Zeile: so schmal wie moeglich bei gleicher Zahl von Zeilen
		var m := max_b
		while m > max_b * .55:
			m -= max_b * .05; var o := PackedStringArray(); z = ""
			for q in w:
				if z != "" and breite(z + " " + q, f, g) > m: o.append(z); z = q
				else: z = q if z == "" else z + " " + q
			o.append(z); if o.size() > l.size(): break
			l = o
	if _umbr.size() > 60: _umbr.clear()
	_umbr[k] = l; return l

# ------------------------------------------------------------------ Flaechen
## Viereck mit einer oder zwei schraegen Kanten (11 Grad). Die schraegen Kanten sind geglaettet
static func viereck(ci: CanvasItem, r: Rect2, farbe: Color, links: float, rechts: float) -> void:
	if r.size.x <= .5 or r.size.y <= .5 or farbe.a <= .004: return
	var a := r.position + Vector2(links, 0); var b := Vector2(r.end.x, r.position.y); var c := r.end - Vector2(rechts, 0); var d := Vector2(r.position.x, r.end.y); if c.x < d.x: c.x = d.x
	ci.draw_colored_polygon(PackedVector2Array([a, b, c, d]), farbe)
	if rechts != 0.0: ci.draw_line(b, c, farbe, 1.0, true)
	if links != 0.0: ci.draw_line(a, d, farbe, 1.0, true)
## Fester Balken: links gerade (beginnt meist am Bildrand), rechts schraeg
static func balken(ci: CanvasItem, r: Rect2, farbe := Stil.PAPIER) -> void: viereck(ci, r, farbe, 0.0, r.size.y * Stil.SCHRAEGE)
## Schildchen, Regler, Drehzahlstrich: beide Seiten schraeg. r.size.x ist die Breite der Grundlinie, oben ragt es nach rechts hinaus
static func schraege(ci: CanvasItem, r: Rect2, farbe: Color, neig := Stil.SCHRAEGE) -> void: var s := r.size.y * neig; viereck(ci, Rect2(r.position, Vector2(r.size.x + s, r.size.y)), farbe, s, s)
static func schildbreite(t: String, h := 58.0) -> float: return (h * .43 + breite(t.substr(1), Stil.titel(), int(h * .66)) if t.left(1) in ["+", "-", "−"] else breite(t, Stil.titel(), int(h * .66))) + h * .72
## Gelbes (oder rotes) Schildchen, p = links oben. ausr wie bei schreibe. Gibt die Breite zurueck. Plus und Minus sind selbst gezeichnet, die der Schrift sind zu klein
static func schild(ci: CanvasItem, t: String, p: Vector2, h := 58.0, farbe := Stil.SCHILD, ausr := 0, a := 1.0) -> float:
	var b := schildbreite(t, h); var x := p.x - b * .5 * ausr; var s := h * Stil.SCHRAEGE; viereck(ci, Rect2(x, p.y, b, h), Color(farbe, farbe.a * a), s, s); var f := Color(Stil.PAPIER if farbe.get_luminance() < .35 else Stil.RUSS, a); var g := int(h * .66)
	if t.left(1) in ["+", "-", "−"]:
		var l := h * .32; var d := h * .115; var m := Vector2(x + h * .36 + l * .5, p.y + h * .72 - g * .345); ci.draw_rect(Rect2(m.x - l * .5, m.y - d * .5, l, d), f); if t.left(1) == "+": schraege(ci, Rect2(m.x - d * .5 - l * .5 * Stil.SCHRAEGE, m.y - l * .5, d, l), f)
		schreibe(ci, t.substr(1), Vector2(x + h * .79, p.y + h * .72), Stil.titel(), g, f)
	else: schreibe(ci, t, Vector2(x + b * .5, p.y + h * .72), Stil.titel(), g, f, 1)
	return b

# ------------------------------------------------------------------ Tasten
static func kappenbreite(t: String, h := 28.0) -> float: return maxf(h, breite(t, Stil.liste(), int(h * .64)) + h * .5)
## Taste: Quadrat in Papier, harte Ecken. dunkel = auf hellem Balken. Knopf am Controller: rund
static func taste(ci: CanvasItem, t: String, p: Vector2, h := 58.0, dunkel := false, a := 1.0) -> float:
	var g := int(h * .64); var b := kappenbreite(t, h); var f := Color(Stil.RUSS if dunkel else Stil.PAPIER, a); var sf := Color(Stil.PAPIER if dunkel else Stil.RUSS, a)
	if gamepad and t.length() <= 1: ci.draw_circle(p + Vector2(b, h) * .5, h * .5, f, true, -1, true)
	else: ci.draw_rect(Rect2(p, Vector2(b, h)), f)
	schreibe(ci, t, Vector2(p.x + b * .5 - h * .015, p.y + h * .725), Stil.liste(), g, sf, 1); return b
## Alter Name, gleiche Taste
static func tastenkappe(ci: CanvasItem, t: String, p: Vector2, h := 28.0, hell := false) -> float: return taste(ci, t, p, h, hell)
## Was man tun kann: ein Wort und die Taste. p = rechts unten. Gibt die Breite zurueck
static func tun(ci: CanvasItem, t: String, aktion: String, p: Vector2, g := 56, a := 1.0, ausr := 2) -> float:
	var n := taste_name(aktion); var h := roundf(g * .97); var kb := kappenbreite(n, h); var bt := breite(t, Stil.liste(), g); var ges := bt + g * .36 + kb; var x := p.x - ges * .5 * ausr
	auf_bild(ci, t, Vector2(x, p.y - h * .20), Stil.liste(), g, Color(Stil.PAPIER, a)); var r := Rect2(x + ges - kb, p.y - h, kb, h)
	if not (gamepad and n.length() <= 1): ci.draw_rect(r.grow(2.0), Color(.047, .043, .031, .35 * a))
	taste(ci, n, r.position, h, false, a); return ges
static func taste_name(aktion: String) -> String:
	match aktion:
		"ui_accept": return "A" if gamepad else "Enter"
		"ui_cancel": return "B" if gamepad else "Esc"
		"blaettern": return "LB / RB" if gamepad else "Q / E"
		"zoomen": return "LT / RT" if gamepad else "Mausrad"
		"klick": return "A" if gamepad else "Klick"
		"schieben": return "Stick" if gamepad else "Maus"
		"x": return "X" if gamepad else "X"
		"y": return "Y" if gamepad else "C"
		"rauf_runter": return "↑ ↓"
		"links_rechts": return "← →"
	return Eingabe.label(aktion, gamepad)
