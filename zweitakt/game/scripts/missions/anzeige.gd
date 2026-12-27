extends CanvasLayer
## EINBLENDUNGEN der Missionen: Ansage beim Start, Countdown, Zwischenzeiten. Das Ergebnis kommt als heller Zettel oben links (ui/meldungen.gd zeige()). Alles Uebrige zeigt das HUD.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const MED := ["", "Bronze", "Silber", "Gold"]
var m: Node; var pad := false
var _b: Bild; var _bl: ColorRect
class Bild extends Control:
	var a: CanvasLayer; var zahl := ""; var zahl_t := 9.0; var titel := ""; var unter := ""; var titel_t := 9.0; var zw := ""; var zw2 := ""; var zw_f := Color.WHITE; var zw_t := 9.0; var erg := {}; var erg_t := 99.0; var _voll := 1.0
	func _draw() -> void:
		var mitte := size.x * .5
		if zahl_t < 1.0:                    # 3, 2, 1, Los
			var al := (1.0 - smoothstep(.75, 1.0, zahl_t)) * clampf(zahl_t / .05, 0, 1); var k := 1.0 if Stil.ruhig else lerpf(1.12, 1.0, clampf(zahl_t / .08, 0, 1)); draw_set_transform(Vector2(mitte, size.y * .205), 0.0, Vector2(k, k)); Z.auf_bild(self, "Los" if zahl == "LOS" else zahl, Vector2(0, 80), Stil.wort(), 230, Color(Stil.PAPIER, al), 1); draw_set_transform(Vector2.ZERO)
		if titel_t < 3.2 and zahl_t > 1.0:   # Name der Mission, darunter was fuer eine
			var al := smoothstep(0.0, .1, titel_t) * (1.0 - smoothstep(3.0, 3.2, titel_t)); var g := Z.passend(titel, Stil.wort(), 88, size.x - 1240.0, 44); var tb := maxf(Z.breite(titel, Stil.wort(), g), Z.breite(unter, Stil.satz(), 34)); Z.hof(self, Rect2(mitte - tb * .5, 130.0 - g * .75, tb, 62.0 + g * .75), .24 * al); Z.auf_bild(self, titel, Vector2(mitte, 130), Stil.wort(), g, Color(Stil.PAPIER, al), 1); Z.auf_bild(self, unter, Vector2(mitte, 182), Stil.satz(), 34, Color(Stil.PAPIER, al), 1)
		if zw_t < 2.2 and zahl_t > 1.0:      # Zwischenzeit und Unterschied, "3 von 5"
			var al := smoothstep(0.0, .07, zw_t) * (1.0 - smoothstep(2.0, 2.2, zw_t)); var y := 252.0; var zb := maxf(Z.breite(zw, Stil.liste(), 64), Z.breite(zw2, Stil.liste(), 44)); Z.hof(self, Rect2(mitte - zb * .5, y - 48.0, zb, 58.0 + (50.0 if zw2 != "" else 0.0)), .22 * al); Z.auf_bild(self, zw, Vector2(mitte, y), Stil.liste(), 64, Color(Stil.PAPIER, al), 1); if zw2 != "": Z.auf_bild(self, zw2, Vector2(mitte, y + 54), Stil.liste(), 44, Color(zw_f, al), 1)
func _ready() -> void:
	layer = 19; _b = Bild.new(); _b.a = self; _b.set_anchors_preset(Control.PRESET_FULL_RECT); _b.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_b); _bl = ColorRect.new(); _bl.set_anchors_preset(Control.PRESET_FULL_RECT); _bl.color = Color(.02, .025, .03, 0.0); _bl.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_bl)
func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion and absf(e.axis_value) > .5: pad = true
	elif e is InputEventKey or e is InputEventMouseButton: pad = false
func neu() -> void: _b.zahl_t = 9.0; _b.titel_t = 9.0; _b.zw_t = 9.0; _b.erg_t = 99.0; _b.queue_redraw()
func zahl(t: String) -> void: _b.zahl = t; _b.zahl_t = 0.0
func ansage(t: String, u: String) -> void: _b.titel = t; _b.unter = u; _b.titel_t = 0.0; _b.erg_t = 99.0
func zwischen(z: float, diff: Variant, platz: String) -> void:
	_b.zw = (load("res://scripts/missions/lauf.gd") as GDScript).zeit(z); _b.zw2 = platz; _b.zw_f = Stil.TEXT2; _b.zw_t = 0.0
	if diff != null: _b.zw2 = ("%+.2f" % float(diff)).replace(".", ","); _b.zw_f = Stil.SCHILD if float(diff) <= 0.0 else Stil.schlecht()
func zwischen_text(t: String) -> void: _b.zw = t; _b.zw2 = ""; _b.zw_t = 0.0
func ergebnis(e: Dictionary) -> void:
	_b.erg = e; _b.erg_t = 0.0; _b._voll = 6.5; _b.titel_t = 9.0; _b.zw_t = 9.0; _b.queue_redraw(); var ui := get_tree().get_first_node_in_group("ui") if is_inside_tree() else null; if ui == null or ui.get("meldungen") == null: return
	var med: int = e.get("medaille", 0); var sch := []; if e.ok and med > 0: sch.append([MED[med], Stil.SCHILD if med == 3 else Stil.RUSS])
	if e.get("rekord", false): sch.append(["Bestzeit" if e.get("best") != null else "Rekord", Stil.SCHILD])
	var s := [str(e.text)]; var u := []; if not e.get("rekord", false) and e.get("best") != null: u.append("Deine Bestzeit: " + (load("res://scripts/missions/lauf.gd") as GDScript).zeit(float(e.best)))
	if str(e.get("nochmal", "")) != "": u.append(str(e.nochmal))
	if str(e.get("neu", "")) != "": u.append("Neu dabei: " + str(e.neu))
	ui.meldungen.zeige(ui.meldungen.Zettel.new({titel = str(e.titel), g = 60, vor = s, saetze = u, schilder = sch}), 6.5)
func blende() -> void:
	if DisplayServer.get_name() == "headless": return
	_bl.color.a = 1.0; var t := create_tween(); t.tween_interval(.12); t.tween_property(_bl, "color:a", 0.0, .55)
func _process(dt: float) -> void:
	visible = not get_tree().paused and not Game.in_menu
	var war: bool = _b.zahl_t < 1.0 or _b.titel_t < 3.2 or _b.zw_t < 2.2; _b.zahl_t += dt; _b.titel_t += dt; _b.zw_t += dt; _b.erg_t += dt
	if war: _b.queue_redraw()
