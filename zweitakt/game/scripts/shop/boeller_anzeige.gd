extends Control
## Kleine Zeile im HUD, nur wenn man Boeller hat: Taste, Sorte, Stueckzahl. Blendet beim Fahren nach ein paar Sekunden aus.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
var b: Node = null
var a := 0.0
var _an := 6.0; var _alt := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; name = "BoellerAnzeige"
	b.vorrat_neu.connect(func() -> void: _an = 5.0)
func _process(dt: float) -> void:
	if not is_instance_valid(b) or b.anzahl() == 0: a = move_toward(a, 0.0, dt * 4.0)
	else:
		var p: Node3D = Game.player; var langsam := is_instance_valid(p) and p.get("st") != null and absf(p.st.speed) < 3.0; _an = maxf(_an - dt, 1.0 if langsam else 0.0); a = move_toward(a, 1.0 if _an > 0.0 and not Game.in_menu and str(Game.settings.get("hud", "voll")) != "aus" else 0.0, dt * 4.0)
	visible = a > .01; var t := "" if not is_instance_valid(b) or b.wahl() == 0 else "%d/%d/%.2f" % [b.wahl(), b.anzahl(b.wahl()), a]
	if t != _alt: _alt = t; queue_redraw()
func _draw() -> void:
	if not is_instance_valid(b) or b.wahl() == 0: return
	var w: int = b.wahl(); var n: int = b.anzahl(w); var ta := Z.taste_name("boeller"); var kb := Z.kappenbreite(ta, 28); var t: String = "%s  %d" % [b.VIELE[w] if n != 1 else b.NAMEN[w], n]; var p := Vector2(358, size.y - 176);          # ueber Strassenname und Tempolimit (hud.gd _strasse_malen)
	var sorten := 0; for s: int in [1, 2, 3]: sorten += int(b.anzahl(s) > 0)
	draw_set_transform(Vector2.ZERO); modulate.a = Stil.sanft(a); var br := kb + 26.0 + Stil.kopf().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 14.0; draw_style_box(Stil.box(Color(.050, .057, .071, .80), 10), Rect2(p, Vector2(br, 44)))
	Z.tastenkappe(self, ta, p + Vector2(10, 8), 28); Z.schreibe(self, t, p + Vector2(22 + kb, 29), Stil.kopf(), 19, Stil.TEXT)
	if sorten > 1 and _an > 0.0: Z.schreibe(self, "halten: andere Sorte", p + Vector2(4, -8), Stil.inter(450), 14, Color(Stil.TEXT2, .9))
