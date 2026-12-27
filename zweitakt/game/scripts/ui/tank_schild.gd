extends Control
## Beim Tanken klein im Bild: Liter und Euro wie auf der Saeule, darunter der Tank als Balken. tanken.gd legt es ins HUD und ruft setze() und takt().
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
var _l := ""; var _e := ""; var _s := 0.0; var _n := ""; var _p := 0.0; var _a := 0.0
func _init() -> void: set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; modulate.a = 0.0
func setze(l: String, e: String, stand: float, name_: String, preis: float) -> void: _l = l; _e = e; _s = stand; _n = name_; _p = preis; queue_redraw()
func takt(dt: float, an: bool) -> void: _a = move_toward(_a, 1.0 if an else 0.0, dt / .18); modulate.a = _a; visible = _a > 0.0
func _draw() -> void:
	# direkt auf dem Bild wie die uebrige Anzeige: gross Liter und Euro, darunter der Tank als schraeger Balken, ganz klein der Preis je Liter
	var w := 460.0; var x := size.x * .5 - w * .5; var y := size.y - 262.0; var f := Stil.liste(); Z.hof(self, Rect2(x, y - 48.0, w, 104.0), .5)
	Z.auf_bild(self, _l, Vector2(x, y), f, 58, Stil.PAPIER); Z.auf_bild(self, _e, Vector2(x + w, y), f, 58, Stil.PAPIER, 2)
	var r := Rect2(x, y + 16.0, w - 14.0 * Stil.SCHRAEGE, 14.0); Z.schraege(self, r, Color(Stil.PAPIER, .32)); r.size.x *= clampf(_s, 0.0, 1.0); if r.size.x > 1.0: Z.schraege(self, r, Stil.PAPIER)
	Z.auf_bild(self, "%s, %s € je Liter" % [_n, ("%.3f" % _p).replace(".", ",")], Vector2(size.x * .5, y + 62.0), Stil.satz(), 26, Stil.PAPIER, 1)
