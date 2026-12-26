extends Control
## Schriftzug "Zweitakt" mit dem gelben Ortsschild darunter. setze(0..1) fuellt das Wort von links nach rechts (Ladebalken mit schraeger Kante), 1 oder mehr = ganz da.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const SH := preload("res://shaders/ui_logo.gdshader")
var g := 132
var weite := 0.0; var p := 1.0
var _wort := Control.new(); var _m := ShaderMaterial.new()

func _init(groesse := 132) -> void:
	g = groesse; mouse_filter = MOUSE_FILTER_IGNORE; weite = Z.breite("Zweitakt", Stil.wort(), g); custom_minimum_size = Vector2(weite, g * 1.46); size = custom_minimum_size
	_m.shader = SH; _wort.material = _m; _wort.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_wort); _wort.draw.connect(func() -> void: Z.auf_bild(_wort, "Zweitakt", Vector2(-g * .04, g * .78), Stil.wort(), g, Stil.PAPIER)); setze(1.0)
func _draw() -> void: Z.schild(self, "Heimsheim", Vector2(g * .02, g), g * .46)
func setze(x: float) -> void: p = x; _m.set_shader_parameter("front", weite * x if x < 1.0 else 99999.0); _m.set_shader_parameter("unten", g * .78)
## Platz oben links, gleich im Ladebild und im Hauptmenue: position und (als size) der Massstab
static func platz(bild: Vector2) -> Rect2: var s := 1.0 if bild.y > 950.0 else .78; return Rect2(Vector2(64, 56 if s > .9 else 40), Vector2(s, s))
## wo die Kante gerade steht (Bildschirm)
func funken_ort() -> Vector2: return get_global_transform() * Vector2(weite * clampf(p, 0.0, 1.0), g * .5)
