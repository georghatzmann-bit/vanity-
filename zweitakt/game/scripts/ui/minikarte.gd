extends Control
## KLEINE KARTE in der linken unteren Ecke, ohne Abstand, rechte Kante schraeg. Dreht mit (oder Norden oben), zoomt mit dem Tempo, zeigt Weg, Ziel, Orte und Streife.
## Mit Ziel liegt ein gelber Streifen darueber: wohin und wie weit noch. Ohne Ziel kein Streifen und kein gelber Weg. Netze aus kartenbild.gd, bewegt wird nur ein Transform.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Bild := preload("res://scripts/ui/kartenbild.gd")
const Orte := preload("res://scripts/ui/orte.gd")
const G := Vector2(344, 240); const STREIFEN := 48.0
var ziel := Vector2.INF; var ziel_farbe := Stil.SCHILD; var ziel_symbol := "ziel"; var weg := PackedVector2Array()
var ziel_text := ""; var ziel_weit := ""; var streif := 0.0          ## Streifen: Text, Entfernung, 0..1 eingeschoben (hud.gd)
var _maske := Control.new(); var _welt := Node2D.new(); var _auf := Control.new(); var _oben := Control.new(); var _mat: Array[ShaderMaterial] = []; var _zoom := 2.2; var _x := Transform2D(); var _b: Node3D; var _dreh := 0.0; var _t := 0.0; var _alt := 0; var _ich := Vector2(150, 170); var _wo := Vector3.INF
static func form(y := 0.0) -> PackedVector2Array: return PackedVector2Array([Vector2(0, y), Vector2(G.x, y), Vector2(G.x - G.y * Stil.SCHRAEGE, G.y + y), Vector2(0, G.y + y)])
func _init(_rad := 0.0) -> void:
	custom_minimum_size = G; size = G; mouse_filter = MOUSE_FILTER_IGNORE; _maske.set_anchors_preset(PRESET_FULL_RECT); _maske.mouse_filter = MOUSE_FILTER_IGNORE; _maske.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW; add_child(_maske)
	_maske.draw.connect(func() -> void: _maske.draw_colored_polygon(form(), Color("#3d443a")); _maske.draw_line(Vector2(G.x, 0), Vector2(G.x - G.y * Stil.SCHRAEGE, G.y), Color("#3d443a"), 1.0, true))
	_maske.add_child(_welt); for c: Control in [_auf, _oben]: c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE
	_maske.add_child(_auf); add_child(_oben); _auf.draw.connect(_marken); _oben.draw.connect(_streifen_malen)
func aktualisiere(b: Node3D, dt: float) -> void:
	if _mat.is_empty():
		if not Bild.fertig(): return
		_mat = Bild.ebenen(_welt, true, 1.3)
	_b = b; _t += dt; var v: float = absf(b.st.speed) if b.get("st") != null else 0.0; if b == Game.fuss: v = 0.0
	var mit := bool(Game.settings.get("karte_dreht", true)); _blick = b.st.transform.basis if b == Game.fuss else b.global_basis; _zoom = lerpf(_zoom, lerpf(2.5, 1.35, clampf(v / 26.0, 0, 1)), 1.0 - exp(-dt * 1.4)); var f := Vector3.UP.cross(_blick.x); var w := -PI * .5 - atan2(f.z, f.x) if mit else 0.0
	_dreh = lerp_angle(_dreh, w, 1.0 - exp(-dt * 10.0)); var p := Vector2(b.global_position.x, b.global_position.z); _ich = Vector2(152, 176) if mit else Vector2(152, 122); _x = Transform2D(_dreh, Vector2(_zoom, _zoom), 0.0, _ich) * Transform2D(0.0, -p); _welt.transform = _x
	for m in _mat: m.set_shader_parameter("px", 1.0 / _zoom)
	_auf.queue_redraw(); var n := hash([ziel_text, ziel_weit, snappedf(streif, .02)]); if n != _alt: _alt = n; _oben.queue_redraw()
## Bleibt im Bild: Punkte ausserhalb rutschen an den Rand der Karte
func _am_rand(p: Vector2, rand: float) -> Vector2:
	var d := p - _ich; var k := 1.0; var u := rand; var o := rand; var l := rand
	if d.y < 0.0: k = minf(k, (_ich.y - o) / -d.y)
	if d.y > 0.0: k = minf(k, (G.y - u - _ich.y) / d.y)
	if d.x < 0.0: k = minf(k, (_ich.x - l) / -d.x)
	var s := d.x + d.y * Stil.SCHRAEGE; var frei := G.x - rand - (_ich.x + _ich.y * Stil.SCHRAEGE); if s > 0.0: k = minf(k, frei / s)          # rechts die schraege Kante
	return _ich + d * clampf(k, 0.0, 1.0)
func _drin(p: Vector2, luft := 8.0) -> bool: return p.x > -luft and p.y > -luft and p.y < G.y + luft and p.x < G.x - p.y * Stil.SCHRAEGE + luft
var _wichtig: Array[Dictionary] = []; var _orte_t := 0.0; var _blick := Basis()
func _marken() -> void:
	if _b == null: return
	if weg.size() > 1 and streif > .3: var q := _x * weg; _auf.draw_polyline(q, Color("#1d2420"), 13.0, true); _auf.draw_polyline(q, ziel_farbe, 8.0, true)
	if _t >= _orte_t or _t < _orte_t - 2.0: _orte_t = _t + 1.0; _wichtig = Orte.liste().filter(func(o: Dictionary) -> bool: return o.wichtig)          # einmal je Sekunde reicht
	for o in _wichtig: if o.has("umkreis"): _auf.draw_circle(_x * o.pos, float(o.umkreis) * _zoom, Color(Stil.SCHILD, .22), true, -1, true)
	for o in _wichtig: var p: Vector2 = _x * o.pos; if _drin(p): _auf.draw_rect(Rect2(p - Vector2(11, 11), Vector2(22, 22)), Stil.RUSS); Sym.male(_auf, str(o.symbol), p, 16, Stil.PAPIER)
	for w in streifen():
		var r: Vector2 = _x * Vector2(w.global_position.x, w.global_position.z); if r.distance_to(_ich) > 260.0: continue
		var p := _am_rand(r, 14.0); var an := fmod(_t, .5) < .25 and not Stil.ruhig; _auf.draw_circle(p, 9.5, Stil.RUSS, true, -1, true); _auf.draw_circle(p, 7.0, Stil.POLIZEI if not an else Stil.PAPIER, true, -1, true)
	if ziel != Vector2.INF: var p := _am_rand(_x * ziel, 16.0); _auf.draw_circle(p, 13.0, Stil.RUSS, true, -1, true); _auf.draw_circle(p, 10.5, ziel_farbe, true, -1, true); Sym.male(_auf, ziel_symbol, p, 14, Stil.RUSS)
	var c := _x * Vector2(_b.global_position.x, _b.global_position.z); var f := Vector3.UP.cross(_blick.x); var a := atan2(f.z, f.x) + _dreh; var h := Vector2(cos(a), sin(a)); var n := Vector2(-h.y, h.x)
	for q: Array in [[4.0, Stil.RUSS], [0.0, Stil.PAPIER]]: var e: float = q[0]; _auf.draw_colored_polygon(PackedVector2Array([c + h * (17 + e * 1.6), c - h * (12 + e) + n * (12 + e), c - h * (6.0 - e * .3), c - h * (12 + e) - n * (12 + e)]), q[1])
## Gelber Streifen: Ziel links, Entfernung rechts. Schiebt sich vom linken Rand herein
func _streifen_malen() -> void:
	if streif <= .01: return
	var s := STREIFEN * Stil.SCHRAEGE; var x := -(1.0 - streif) * (G.x + s + 4.0) if not Stil.ruhig else 0.0; Z.balken(_oben, Rect2(x, -STREIFEN, G.x + s, STREIFEN + .5), Color(ziel_farbe, 1.0 if not Stil.ruhig else streif))
	var bw := Z.schreibe(_oben, ziel_weit, Vector2(x + G.x - 18, -14), Stil.titel(), 30, Stil.RUSS, 2); var platz := G.x - 18 - 32 - 16 - bw; var g := Z.passend(ziel_text, Stil.satz(), 28, platz, 22); Z.schreibe(_oben, ziel_text, Vector2(x + 32, -15), Stil.satz(), g, Stil.RUSS, 0, platz)
static func streifen() -> Array:
	var w: Variant = Game.world; if not is_instance_valid(w) or not w.get("sys") is Dictionary: return []
	var l: Variant = w.sys.get("life"); var p: Variant = w.sys.get("police", l.get("police") if is_instance_valid(l) else null); if not is_instance_valid(p) or not p.get("wagen") is Array: return []
	return (p.wagen as Array).filter(func(x: Variant) -> bool: return is_instance_valid(x) and x is Node3D and x.is_inside_tree())
