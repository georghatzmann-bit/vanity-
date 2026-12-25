extends Control
## Runde Minikarte: dreht mit (oder Norden oben), zoomt mit dem Tempo, zeigt Weg, Ziel, Orte und Streife. Netze aus kartenbild.gd, bewegt wird nur ein Transform.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Bild := preload("res://scripts/ui/kartenbild.gd")
const Orte := preload("res://scripts/ui/orte.gd")
var r := 132.0; var ziel := Vector2.INF; var ziel_farbe := Stil.AKZENT; var ziel_symbol := "ziel"; var weg := PackedVector2Array()
var _maske := Control.new(); var _welt := Node2D.new(); var _auf := Control.new(); var _ring := Control.new(); var _mat: Array[ShaderMaterial] = []; var _zoom := 1.4; var _x := Transform2D(); var _b: Node3D; var _dreh := 0.0; var _t := 0.0
func _init(rad := 132.0) -> void:
	r = rad; custom_minimum_size = Vector2(r, r) * 2.0; size = custom_minimum_size; mouse_filter = MOUSE_FILTER_IGNORE; _maske.set_anchors_preset(PRESET_FULL_RECT); _maske.mouse_filter = MOUSE_FILTER_IGNORE; _maske.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW; _maske.draw.connect(func() -> void: _maske.draw_circle(Vector2(r, r), r - 1.0, Color("#0e1116"), true, -1, true)); add_child(_maske)
	_maske.add_child(_welt); for c: Control in [_auf, _ring]: c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE
	_maske.add_child(_auf); add_child(_ring); _auf.draw.connect(_marken); _ring.draw.connect(_rand)
func aktualisiere(b: Node3D, dt: float) -> void:
	if _mat.is_empty():
		if not Bild.fertig(): return
		_mat = Bild.ebenen(_welt, true, 1.3)
	_b = b; _t += dt; var v: float = absf(b.st.speed) if b.get("st") != null else 0.0; if b == Game.fuss: v = 0.0
	_blick = b.st.transform.basis if b == Game.fuss else b.global_basis; _zoom = lerpf(_zoom, lerpf(1.55, .72, clampf(v / 26.0, 0, 1)), 1.0 - exp(-dt * 1.4)); var f := -_blick.z; var w := -PI * .5 - atan2(f.z, f.x) if bool(Game.settings.get("karte_dreht", true)) else 0.0
	_dreh = lerp_angle(_dreh, w, 1.0 - exp(-dt * 10.0)); var p := Vector2(b.global_position.x, b.global_position.z); _x = Transform2D(_dreh, Vector2(_zoom, _zoom), 0.0, Vector2(r, r + (r * .26 if bool(Game.settings.get("karte_dreht", true)) else 0.0))) * Transform2D(0.0, -p); _welt.transform = _x
	for m in _mat: m.set_shader_parameter("px", 1.0 / _zoom)
	_auf.queue_redraw(); _ring.queue_redraw()
func _am_rand(p: Vector2, rand: float) -> Vector2: var d := p - Vector2(r, r); return Vector2(r, r) + d.limit_length(r - rand)
var _wichtig: Array[Dictionary] = []; var _orte_t := 0.0; var _blick := Basis()
func _marken() -> void:
	if _b == null: return
	if weg.size() > 1: var q := _x * weg; _auf.draw_polyline(q, Color(0, 0, 0, .55), 9.0, true); _auf.draw_polyline(q, ziel_farbe, 5.0, true)
	var m := Vector2(r, r)
	if _t >= _orte_t or _t < _orte_t - 2.0: _orte_t = _t + 1.0; _wichtig = Orte.liste().filter(func(o: Dictionary) -> bool: return o.wichtig)          # einmal je Sekunde reicht
	for o in _wichtig:
		var p: Vector2 = _x * o.pos; if p.distance_to(m) > r + 8.0: continue
		_punkt(p, str(o.symbol), o.farbe, 11.5)
	for w in streifen(): var p := _am_rand(_x * Vector2(w.global_position.x, w.global_position.z), 13.0); if (_x * Vector2(w.global_position.x, w.global_position.z)).distance_to(m) < r * 1.35: var an := fmod(_t, .5) < .25 and not Stil.ruhig; _auf.draw_circle(p, 9.5, Color(0, 0, 0, .6), true, -1, true); _auf.draw_circle(p, 7.5, Stil.POLIZEI if not an else Color("#bcd3ff"), true, -1, true); Sym.male(_auf, "polizei", p, 11, Color.WHITE if not an else Stil.POLIZEI)
	if ziel != Vector2.INF: _punkt(_am_rand(_x * ziel, 17.0), ziel_symbol, ziel_farbe, 14.0, true)
	var c := _x * Vector2(_b.global_position.x, _b.global_position.z); var f := -_blick.z; var a := atan2(f.z, f.x) + _dreh; var h := Vector2(cos(a), sin(a)); var n := Vector2(-h.y, h.x)
	for q: Array in [[4.0, Color(0, 0, 0, .65)], [0.0, Color.WHITE]]: var e: float = q[0]; _auf.draw_colored_polygon(PackedVector2Array([c + h * (15 + e), c - h * (10 + e) + n * (10 + e), c - h * 5, c - h * (10 + e) - n * (10 + e)]), q[1])
func _punkt(p: Vector2, sym: String, f: Color, g: float, voll := false) -> void:
	_auf.draw_circle(p, g + 1.5, Color(0, 0, 0, .55), true, -1, true); _auf.draw_circle(p, g, f if voll else Color("#171b22"), true, -1, true)
	if not voll: _auf.draw_circle(p, g - .5, Color(f, .85), false, 1.5, true)
	Sym.male(_auf, sym, p, g * 1.3, Stil.AUF_AKZENT if voll else f)
func _rand() -> void:
	var m := Vector2(r, r); _ring.draw_circle(m, r - 1.0, Color(0, 0, 0, .5), false, 6.0, true); _ring.draw_circle(m, r - 1.0, Color(1, 1, 1, .20), false, 2.0, true)
	var n := m + Vector2(sin(_dreh), -cos(_dreh)) * (r - 1.0); _ring.draw_circle(n, 11.0, Color("#12151b"), true, -1, true); _ring.draw_circle(n, 11.0, Color(1, 1, 1, .22), false, 1.5, true); Z.schreibe(_ring, "N", n + Vector2(0, 5.4), Stil.kopf(), 15, Stil.AKZENT, 1)
static func streifen() -> Array:
	var w: Variant = Game.world; if not is_instance_valid(w) or not w.get("sys") is Dictionary: return []
	var l: Variant = w.sys.get("life"); var p: Variant = w.sys.get("police", l.get("police") if is_instance_valid(l) else null); if not is_instance_valid(p) or not p.get("wagen") is Array: return []
	return (p.wagen as Array).filter(func(x: Variant) -> bool: return is_instance_valid(x) and x is Node3D and x.is_inside_tree())
