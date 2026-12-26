extends Control
## Beim Tanken klein im Bild: Liter und Euro wie auf der Saeule, darunter der Tank als Balken. tanken.gd legt es ins HUD und ruft setze() und takt().
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
var _l := ""; var _e := ""; var _s := 0.0; var _n := ""; var _p := 0.0; var _a := 0.0
func _init() -> void: set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; modulate.a = 0.0
func setze(l: String, e: String, stand: float, name_: String, preis: float) -> void: _l = l; _e = e; _s = stand; _n = name_; _p = preis; queue_redraw()
func takt(dt: float, an: bool) -> void: _a = move_toward(_a, 1.0 if an else 0.0, dt / .18); modulate.a = _a; visible = _a > 0.0
func _draw() -> void:
	var w := 430.0; var h := 132.0; var o := Vector2(size.x * .5 - w * .5, size.y - 330.0); var f := Stil.satz(); draw_style_box(_kasten(), Rect2(o, Vector2(w, h)))
	draw_string(f, o + Vector2(24, 34), "%s, %s € je Liter" % [_n, ("%.3f" % _p).replace(".", ",")], HORIZONTAL_ALIGNMENT_LEFT, w - 48, 22, Color(1, 1, 1, .72))
	draw_string(f, o + Vector2(24, 86), _l, HORIZONTAL_ALIGNMENT_LEFT, 190, 44, Stil.PAPIER); draw_string(f, o + Vector2(w - 224, 86), _e, HORIZONTAL_ALIGNMENT_RIGHT, 200, 44, Stil.PAPIER)
	var r := Rect2(o + Vector2(24, 106), Vector2(w - 48, 8)); draw_rect(r, Color(1, 1, 1, .20)); r.size.x *= clampf(_s, 0.0, 1.0); draw_rect(r, Stil.PAPIER)
func _kasten() -> StyleBoxFlat: var s := StyleBoxFlat.new(); s.bg_color = Color(.05, .055, .06, .78); s.set_corner_radius_all(14); return s
