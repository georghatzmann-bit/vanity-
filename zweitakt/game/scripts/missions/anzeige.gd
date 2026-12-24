extends CanvasLayer
## EINBLENDUNGEN der Missionen: Ansage beim Start, Countdown, Zwischenzeiten, Ergebnis mit Medaille, Leonies Laune. Alles Uebrige zeigt das HUD.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Symbole := preload("res://scripts/ui/symbole.gd")
const MED := [Color("#a3aab8"), Color("#d08a52"), Color("#cfd6e2"), Color("#ffca4a")]
var m: Node; var pad := false
var _b: Bild; var _bl: ColorRect
class Bild extends Control:
	var a: CanvasLayer; var zahl := ""; var zahl_t := 9.0; var titel := ""; var unter := ""; var titel_t := 9.0; var zw := ""; var zw2 := ""; var zw_f := Color.WHITE; var zw_t := 9.0; var erg := {}; var erg_t := 99.0; var laune := .6; var laune_da := 0.0; var _voll := 1.0
	func _draw() -> void:
		var w := size.x; var h := size.y; var mitte := w * .5
		if zahl_t < 1.0:
			var los := zahl == "LOS"; var k := 1.0 - pow(1.0 - clampf(zahl_t / .16, 0, 1), 3.0); var al := (1.0 - smoothstep(.65, 1.0, zahl_t)) * clampf(zahl_t / .06, 0, 1); var g := int(lerpf(250.0, 190.0, k)); var f: Font = Stil.kopf(); var b := Z.breite(zahl, f, g); var y := h * .40
			draw_string_outline(f, Vector2(mitte - b * .5, y), zahl, HORIZONTAL_ALIGNMENT_LEFT, -1, g, 14, Color(0, 0, 0, .35 * al)); draw_string(f, Vector2(mitte - b * .5, y), zahl, HORIZONTAL_ALIGNMENT_LEFT, -1, g, Color(Stil.GUT if los else Stil.TEXT, al))
			for i in 3: var an := los or 3 - int(zahl) >= i; draw_circle(Vector2(mitte - 44 + i * 44, y + 46), 9.0, Color(Stil.GUT if los else (Stil.SCHLECHT if an else Stil.FLAECHE3), al), true, -1.0, true)
		if titel_t < 3.2 and zahl_t > 1.0:
			var al := smoothstep(0.0, .25, titel_t) * (1.0 - smoothstep(2.7, 3.2, titel_t)); var f: Font = Stil.kopf(); var g := 66; var b := Z.breite(titel, f, g); var y := h * .25; var x := mitte - b * .5 + (1.0 - smoothstep(0.0, .3, titel_t)) * -24.0 * float(not Stil.ruhig)
			draw_string_outline(f, Vector2(x, y), titel, HORIZONTAL_ALIGNMENT_LEFT, -1, g, 10, Color(0, 0, 0, .40 * al)); draw_string(f, Vector2(x, y), titel, HORIZONTAL_ALIGNMENT_LEFT, -1, g, Color(Stil.TEXT, al)); var u := unter.to_upper(); var b2 := Z.breite(u, f, 24); draw_string_outline(f, Vector2(mitte - b2 * .5, y - 62), u, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 7, Color(0, 0, 0, .4 * al)); draw_string(f, Vector2(mitte - b2 * .5, y - 62), u, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(Stil.AKZENT, al))
		if zw_t < 2.2 and zahl_t > 1.0:
			var al := smoothstep(0.0, .1, zw_t) * (1.0 - smoothstep(1.8, 2.2, zw_t)); var f: Font = Stil.kopf(); var b := Z.breite(zw, f, 46); var b2 := Z.breite(zw2, f, 30); var y := h * .19
			draw_string_outline(f, Vector2(mitte - b * .5, y), zw, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, 8, Color(0, 0, 0, .42 * al)); draw_string(f, Vector2(mitte - b * .5, y), zw, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Color(Stil.TEXT, al)); if zw2 != "": draw_string_outline(f, Vector2(mitte - b2 * .5, y + 36), zw2, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 7, Color(0, 0, 0, .42 * al)); draw_string(f, Vector2(mitte - b2 * .5, y + 36), zw2, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(zw_f, al))
		if erg_t < _voll: _ergebnis(w, h)
		if laune_da > .01: _laune(w, h)
	func _ergebnis(w: float, h: float) -> void:
		var al := smoothstep(0.0, .22, erg_t) * (1.0 - smoothstep(_voll - .4, _voll, erg_t)); var f: Font = Stil.kopf(); var tx := Stil.kopf(); var br := 560.0; var ho := 150.0 + (34.0 if str(erg.neu) != "" else 0.0); var p := Vector2(w * .5 - br * .5, h * .16 + (1.0 - smoothstep(0.0, .25, erg_t)) * -18.0 * float(not Stil.ruhig)); var r := Rect2(p, Vector2(br, ho))
		draw_style_box(Stil.box(Color(Stil.FLAECHE, .92 * al), 14, Color(1, 1, 1, .08 * al)), r); var med: int = erg.medaille; var c: Color = MED[med] if erg.ok and med > 0 else (Stil.GUT if erg.ok else Stil.SCHLECHT); var mp := p + Vector2(74, 75)
		var pop := 1.0 if Stil.ruhig else 1.0 + .35 * exp(-erg_t * 7.0) * cos(erg_t * 16.0); draw_circle(mp, 42.0 * pop, Color(c.darkened(.45), al), true, -1, true); draw_circle(mp, 36.0 * pop, Color(c, al), true, -1, true); draw_arc(mp, 30.0 * pop, 0, TAU, 48, Color(c.lightened(.45), .8 * al), 1.6, true); Symbole.male(self, "pokal" if erg.ok and med > 0 else ("haken" if erg.ok else "zu"), mp, 34.0, Color(.09, .07, .03, .92 * al))
		var x := p.x + 142.0; draw_string(tx, Vector2(x, p.y + 42), str(erg.titel).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, br - 170, 22, Color(Stil.TEXT2, al)); draw_string(f, Vector2(x, p.y + 80), str(erg.text), HORIZONTAL_ALIGNMENT_LEFT, br - 160, 33 if str(erg.text).length() < 34 else 24, Color(Stil.TEXT, al))
		var u := []; if int(erg.geld) > 0: u.append("+" + Stil.geld(erg.geld))
		if erg.rekord: u.append("Neue Bestzeit" if erg.best != null else "Neuer Rekord")
		elif erg.best != null: u.append("Bestzeit " + (load("res://scripts/missions/lauf.gd") as GDScript).zeit(float(erg.best)))
		draw_string(f, Vector2(x, p.y + 118), "   ·   ".join(u), HORIZONTAL_ALIGNMENT_LEFT, br - 160, 26, Color(Stil.GUT if erg.ok else Stil.TEXT2, al))
		if str(erg.neu) != "": draw_line(p + Vector2(24, 146), p + Vector2(br - 24, 146), Color(1, 1, 1, .08 * al)); draw_string(f, p + Vector2(28, 173), "Neu frei: " + str(erg.neu), HORIZONTAL_ALIGNMENT_LEFT, br - 56, 21, Color(Stil.AKZENT_HELL, al))
	func _laune(w: float, h: float) -> void:
		var r := Rect2(Vector2(w - 262, h - 372), Vector2(222, 34)); var al := laune_da; draw_style_box(Stil.box(Color(Stil.FLAECHE, .82 * al), 17), r); var c := Stil.SCHLECHT.lerp(Stil.AKZENT, clampf(laune * 2.0, 0, 1)).lerp(Stil.GUT, clampf(laune * 2.0 - 1.0, 0, 1))
		Symbole.male(self, "herz", r.position + Vector2(20, 17), 18.0, Color(c, al)); draw_string(Stil.kopf(), r.position + Vector2(37, 24), "Leonie", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(Stil.TEXT, al)); var s := Rect2(r.position + Vector2(98, 14), Vector2(106, 6)); draw_style_box(Stil.box(Color(Stil.FLAECHE3, al), 3), s); s.size.x *= maxf(.06, laune); draw_style_box(Stil.box(Color(c, al), 3), s)
func _ready() -> void:
	layer = 19; _b = Bild.new(); _b.a = self; _b.set_anchors_preset(Control.PRESET_FULL_RECT); _b.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_b); _bl = ColorRect.new(); _bl.set_anchors_preset(Control.PRESET_FULL_RECT); _bl.color = Color(.02, .025, .03, 0.0); _bl.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_bl)
func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion and absf(e.axis_value) > .5: pad = true
	elif e is InputEventKey or e is InputEventMouseButton: pad = false
func neu() -> void: _b.zahl_t = 9.0; _b.titel_t = 9.0; _b.zw_t = 9.0; _b.erg_t = 99.0; _b.laune_da = 0.0; _b.queue_redraw()
func zahl(t: String) -> void: _b.zahl = t; _b.zahl_t = 0.0
func ansage(t: String, u: String) -> void: _b.titel = t; _b.unter = u; _b.titel_t = 0.0; _b.erg_t = 99.0
func zwischen(z: float, diff: Variant, platz: String) -> void:
	_b.zw = (load("res://scripts/missions/lauf.gd") as GDScript).zeit(z); _b.zw2 = platz; _b.zw_f = Stil.TEXT2; _b.zw_t = 0.0
	if diff != null: _b.zw2 = ("%+.2f" % float(diff)).replace(".", ","); _b.zw_f = Stil.GUT if float(diff) <= 0.0 else Stil.SCHLECHT
func zwischen_text(t: String) -> void: _b.zw = t; _b.zw2 = ""; _b.zw_t = 0.0
func ergebnis(e: Dictionary) -> void: _b.erg = e; _b.erg_t = 0.0; _b._voll = 6.5; _b.titel_t = 9.0; _b.zw_t = 9.0
func blende() -> void:
	if DisplayServer.get_name() == "headless": return
	_bl.color.a = 1.0; var t := create_tween(); t.tween_interval(.12); t.tween_property(_bl, "color:a", 0.0, .55)
func _process(dt: float) -> void:
	var d: bool = m != null and m.leonie != null and m.leonie.dabei and not Game.in_menu; visible = not get_tree().paused and not Game.in_menu
	var war: bool = _b.zahl_t < 1.0 or _b.titel_t < 3.2 or _b.zw_t < 2.2 or _b.erg_t < _b._voll or _b.laune_da > .01; _b.zahl_t += dt; _b.titel_t += dt; _b.zw_t += dt; _b.erg_t += dt; _b.laune_da = move_toward(_b.laune_da, 1.0 if d else 0.0, dt * 3.0); if d: _b.laune = lerpf(_b.laune, m.leonie.laune, 1.0 - exp(-dt * 4.0))
	if war or _b.laune_da > .01: _b.queue_redraw()
