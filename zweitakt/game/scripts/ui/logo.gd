extends Control
## Schriftzug ZWEITAKT: HEIMSHEIM. setze(0..1) laesst den Funken daran entlanglaufen (Ladebalken), fertig() = ganz an, ohne Funken.
const Stil := preload("res://scripts/ui/stil.gd")
const SH := preload("res://shaders/ui_logo.gdshader")
const SF := preload("res://shaders/ui_funke.gdshader")
var g := 190
var a := Label.new(); var b := Label.new(); var linie := ColorRect.new(); var funke := ColorRect.new()
var ma := ShaderMaterial.new(); var mb := ShaderMaterial.new(); var mf := ShaderMaterial.new(); var ml := ShaderMaterial.new()
var weite := 0.0; var p := 0.0

func _init(groesse := 190, mit_funke := true) -> void:
	g = groesse; mouse_filter = MOUSE_FILTER_IGNORE; var fa := Stil.gross(); weite = fa.get_string_size("ZWEITAKT", HORIZONTAL_ALIGNMENT_LEFT, -1, g).x
	var gb := int(g * .30); var roh := Stil.schraeg().get_string_size("HEIMSHEIM", HORIZONTAL_ALIGNMENT_LEFT, -1, gb).x; var fb := FontVariation.new(); fb.base_font = load("res://assets/ui/fonts/barlow_condensed_600i.ttf"); fb.spacing_glyph = int((weite * .60 - roh) / 8.0)
	for q: Array in [[a, "ZWEITAKT", fa, g, 0.0, ma], [b, "HEIMSHEIM", fb, gb, 0.0, mb]]:
		var l: Label = q[0]; l.text = q[1]; l.add_theme_font_override("font", q[2]); l.add_theme_font_size_override("font_size", q[3]); l.mouse_filter = MOUSE_FILTER_IGNORE; (q[5] as ShaderMaterial).shader = SH; l.material = q[5]; add_child(l)
	var ho := fa.get_ascent(g); var o := -(ho - g * .72) + 0.0; a.position = Vector2(-g * .02, o); b.position = Vector2(weite * .365, g * .80); custom_minimum_size = Vector2(weite, g * 1.14); size = custom_minimum_size
	ma.set_shader_parameter("hoehe", float(g) * 1.2); mb.set_shader_parameter("hoehe", float(gb) * 1.2); mb.set_shader_parameter("fertig", Stil.AKZENT)
	linie.position = Vector2(weite * .02, g * .945); linie.size = Vector2(weite * .32, maxf(3.0, g * .032)); linie.color = Stil.AKZENT; linie.mouse_filter = MOUSE_FILTER_IGNORE; linie.material = ml; ml.shader = SH; ml.set_shader_parameter("fertig", Stil.AKZENT); add_child(linie)
	funke.size = Vector2(g, g) * 3.0; mf.shader = SF; funke.material = mf; funke.mouse_filter = MOUSE_FILTER_IGNORE; add_child(funke); funke.visible = mit_funke; setze(0.0 if mit_funke else 2.0)
func setze(x: float) -> void:
	p = x; var f := x * (weite + 10.0) - 5.0; if x > 1.5: f = 99999.0
	ma.set_shader_parameter("front", f - a.position.x); mb.set_shader_parameter("front", f - b.position.x); ml.set_shader_parameter("front", f - linie.position.x)
	funke.position = Vector2(f, g * .52) - funke.size * .5
func hitze(x: float) -> void: for m: ShaderMaterial in [ma, mb, ml]: m.set_shader_parameter("hitze", x)
func funkt(x: float) -> void: mf.set_shader_parameter("kraft", x); funke.visible = x > .01
func funken_ort() -> Vector2: return get_global_transform() * (funke.position + funke.size * .5)
