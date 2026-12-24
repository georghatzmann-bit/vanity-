extends RefCounted
## Zeichenhilfen fuer alle Oberflaechen: Text mit Kuerzung, schraege Balken, Tastenkappen. Alles statisch.
const Stil := preload("res://scripts/ui/stil.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
static var gamepad := false                ## zuletzt benutztes Geraet (setzt ui.gd)
static var zu_eng: Array[String] = []      ## Texte, die gekuerzt werden mussten (fuer dev/test_ui.gd)

# ------------------------------------------------------------------ Zeichnen
static func breite(t: String, f: Font, g: int) -> float: return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, g).x
## Text mit Grundlinie bei y; max > 0 kuerzt mit "…". ausr: 0 links, 1 Mitte, 2 rechts (p.x = Bezugspunkt). Gibt die Breite zurueck.
static func schreibe(ci: CanvasItem, t: String, p: Vector2, f: Font, g: int, farbe: Color, ausr := 0, max_b := 0.0) -> float:
	if t == "": return 0.0
	var b := breite(t, f, g)
	if max_b > 0.0 and b > max_b:
		if not t in zu_eng: zu_eng.append(t)
		while t.length() > 1 and breite(t + "…", f, g) > max_b: t = t.left(-1)
		t = t.strip_edges(false) + "…"; b = breite(t, f, g)
	ci.draw_string(f, Vector2(p.x - b * .5 * ausr, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, g, farbe); return b
static func schraege(ci: CanvasItem, r: Rect2, farbe: Color, neig := .21) -> void:
	var s := r.size.y * neig; ci.draw_colored_polygon(PackedVector2Array([r.position + Vector2(s, 0), r.position + Vector2(r.size.x + s, 0), r.position + Vector2(r.size.x, r.size.y), r.position + Vector2(0, r.size.y)]), farbe)
static func tastenkappe(ci: CanvasItem, t: String, p: Vector2, h := 28.0, hell := false) -> float:
	var f := Stil.kopf(); var g := int(h * .66); var b := maxf(h, breite(t, f, g) + h * .56); var r := Rect2(p, Vector2(b, h)); var rund := gamepad and t.length() <= 2
	ci.draw_style_box(Stil.box(Color(1, 1, 1, .16) if not hell else Color(0, 0, 0, .22), int(h * .5) if rund else 5, Color(1, 1, 1, .26) if not hell else Color(0, 0, 0, .3)), r)
	schreibe(ci, t, Vector2(p.x + b * .5, p.y + h * .5 + f.get_ascent(g) * .5 - f.get_descent(g) * .42), f, g, Stil.TEXT if not hell else Stil.AUF_AKZENT, 1); return b
static func kappenbreite(t: String, h := 28.0) -> float: return maxf(h, breite(t, Stil.kopf(), int(h * .66)) + h * .56)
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

