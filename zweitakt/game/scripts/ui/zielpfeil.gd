extends Control
## Kleiner ruhiger Richtungspfeil mit Entfernung. Ersetzt Lichtsaeulen, schwebende Symbole und Leuchtringe.
## Ziel im Bild: Spitze zeigt auf die Stelle. Ziel ausserhalb: Pfeil am linken oder rechten Rand. Wer nah dran ist, sieht ihn verschwinden; beim Anhalten laeuft dort ein kleiner Kreis voll.
## Haengt sich selbst in die Fahranzeige (Gruppe "hud"), sobald der erste Zielpunkt da ist. Liest die Gruppe "weltmarken" (jobs/marker.gd, missions/tor.gd): kraft, ziel, radius, hoehe, fuell, gut
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const RAND := 74.0; const GR := 25
var _p := Vector2.ZERO; var _w := 0.0; var _a := 0.0; var _t := ""; var _f := 0.0; var _gut := 0.0; var _da: Node3D; var _innen := false

static func sicher(baum: SceneTree) -> void:
	var h := baum.get_first_node_in_group("hud") if baum else null; if h == null or h.has_node("Zielpfeil"): return
	var z: Control = (load("res://scripts/ui/zielpfeil.gd") as GDScript).new(); z.name = "Zielpfeil"; h.add_child(z); h.move_child(z, 0)
func _init() -> void: set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE

## Welcher Punkt ist dran? Der, zu dem auch die Fahranzeige fuehrt, sonst der naechste
func _wahl(hier: Vector3) -> Node3D:
	var h := get_parent(); var soll: Vector2 = h.ziel_halt() if h and h.has_method("ziel_halt") else Vector2.INF; var best: Node3D = null; var bw := INF
	for n: Node in get_tree().get_nodes_in_group("weltmarken"):
		var m := n as Node3D; if m == null or m.is_queued_for_deletion() or not m.is_visible_in_tree() or not bool(m.get("ziel")) or float(m.get("kraft")) < .9: continue
		var w := m.global_position.distance_to(hier); if soll != Vector2.INF and soll.distance_to(Vector2(m.global_position.x, m.global_position.z)) < 30.0: w -= 100000.0
		if w < bw: bw = w; best = m
	return best

func _process(dt: float) -> void:
	var c := get_viewport().get_camera_3d(); var b: Variant = Game.ich()          # zu Fuss zaehlt der Spieler, nicht das abgestellte Moped
	if Game.in_menu or c == null or not is_instance_valid(b) or not (b as Node3D).is_inside_tree() or str(Game.settings.get("hud", "voll")) == "aus":
		if _a > 0.0: _a = 0.0; queue_redraw()
		return
	dt = minf(dt / maxf(Engine.time_scale, .05), .1); var hier: Vector3 = b.global_position; var m := _wahl(hier)
	if m == null:
		_da = null; if _a > 0.0: _a = maxf(0.0, _a - dt * 5.0); queue_redraw()
		return
	var neu := m != _da; _da = m; var o := m.global_position; var weit := Vector2(o.x - hier.x, o.z - hier.z).length(); var r := maxf(float(m.get("radius")), 2.0); _innen = weit < r
	var strasse := weit; var h := get_parent()
	if weit > 60.0 and h.has_method("ziel_halt") and h.ziel_halt() != Vector2.INF and (h.ziel_halt() as Vector2).distance_to(Vector2(o.x, o.z)) < 30.0 and float(h.get("rest")) > weit: strasse = float(h.get("rest"))          # dieselbe Zahl wie oben in der Auftragszeile
	_t = Stil.strecke(strasse); _f = float(m.get("fuell")); _gut = move_toward(_gut, float(m.get("gut")), dt * 9.0)
	var a_soll := 0.0 if _innen and _f <= 0.0 else (.9 if _innen else lerpf(.35, .92, smoothstep(r + 2.0, r + 26.0, weit))); _a = move_toward(_a, a_soll, dt * 4.0)
	# Wo am Bildschirm?
	var v := c.global_transform.affine_inverse() * (o + Vector3.UP * float(m.get("hoehe"))); var w := atan2(v.x, -v.z); var halb := atan(tan(deg_to_rad(c.fov) * .5) * size.x / maxf(1.0, size.y)) * .93; var p: Vector2; var dreh := 0.0
	if absf(w) < halb and v.z < -.5:
		p = c.unproject_position(o + Vector3.UP * float(m.get("hoehe"))); p = Vector2(clampf(p.x, RAND, size.x - RAND), clampf(p.y, size.y * .2, size.y * .66))
	else: var s := signf(w) if w != 0.0 else 1.0; p = Vector2(RAND if s < 0.0 else size.x - RAND, size.y * lerpf(.40, .56, clampf((absf(w) - halb) / maxf(.1, PI - halb), 0.0, 1.0))); dreh = -s * PI * .5
	if neu or absf(p.x - _p.x) > size.x * .5: _p = p; _w = dreh; if neu: _a = 0.0
	var k := 1.0 - exp(-dt * 16.0); _p = _p.lerp(p, k); _w = lerp_angle(_w, dreh, 1.0 - exp(-dt * 12.0)); queue_redraw()

func _draw() -> void:
	if _a <= .01 or _da == null and _a < .05: return
	var hell := Color.WHITE.lerp(Stil.gut(), _gut); var dkl := Color(.03, .035, .045, .55 * _a); hell.a = _a
	if _innen:
		draw_arc(_p, 15.0, 0.0, TAU, 40, dkl, 7.0, true); draw_arc(_p, 15.0, 0.0, TAU, 40, Color(1, 1, 1, .28 * _a), 3.5, true); draw_arc(_p, 15.0, -PI * .5, -PI * .5 + TAU * clampf(_f, 0.0, 1.0), 40, hell, 3.5, true); return
	var l := PackedVector2Array(); for q: Vector2 in [Vector2(-9, -13), Vector2(0, -8.5), Vector2(9, -13), Vector2(0, 3)]: l.append(_p + q.rotated(_w))
	var rand := l.duplicate(); rand.append(l[0]); draw_polyline(rand, dkl, 5.0, true); draw_colored_polygon(l, hell); draw_polyline(rand, hell, 1.0, true)
	var f := Stil.zahl_fett(); var y := _p.y - 20.0 if absf(_w) < .5 else _p.y + 34.0
	draw_string_outline(f, Vector2(_p.x - Z.breite(_t, f, GR) * .5, y), _t, HORIZONTAL_ALIGNMENT_LEFT, -1, GR, 7, dkl); Z.schreibe(self, _t, Vector2(_p.x, y), f, GR, Color(1, 1, 1, _a), 1)
