extends Node3D
## GELDREGEN (fx/admin_show.gd ruft). Scheine taumeln vom Himmel, wer hinfaehrt oder hinlaeuft, sammelt sie ein.
##   los(wert, sek, same, ich_mit)     wert = so viel gibt es hoechstens fuer mich · halt() es faellt nichts mehr, was liegt, bleibt noch REST Sekunden · weg() sofort weg
##   signal geholt(euro)               bei jedem Schein; Summe nie ueber wert (admin_show bucht) · signal voll · signal vorbei(summe)
## Die Bewegung rechnet shaders/admin_schein.gdshader aus einer Formel; hier wird nur entschieden, wohin ein Schein faellt und wer ihn beruehrt.
## Faehrt jemand, faellt es dort, wo er gleich ist. Nie auf Daecher oder in Haeuser. Was ein Mitspieler beruehrt, ist auch bei mir weg.
signal geholt(euro: int)
signal voll
signal vorbei(summe: int)
const Strecke := preload("res://scripts/jobs/strecke.gd"); const Stil := preload("res://scripts/ui/stil.gd"); const Sym := preload("res://scripts/ui/symbole.gd")
const WERTE := [5, 10, 20, 50, 100]; const FARBEN := [Color("#8d9a94"), Color("#c4604f"), Color("#4d7fb4"), Color("#d58a3a"), Color("#5f9c5b")]
const REGEN := {50: [17.0, [0]], 150: [23.0, [0, 0, 0, 1]], 500: [30.0, [1, 1, 1, 2, 2, 3]]}          ## Wert -> [Scheine je Sekunde und Spieler, welche]
const VORRAT := {niedrig = 260, mittel = 460, hoch = 620, ultra = 700}; const DICHT := {niedrig = .5, mittel = .85, hoch = 1.0, ultra = 1.0}
const NAH := 2.0; const REST := 14.0; const MASS := Vector2(.40, .205)
var show: Node; var t := 0.0; var summe := 0; var hoechstens := 0; var gefallen := 0
var _mm: MultiMesh; var _ma: ShaderMaterial; var _k: MultiMeshInstance3D; var _s: Array = []; var _n := 0; var _bis := 0.0; var _rate := 6.0; var _sorten := [0]; var _wart := {}; var _r := RandomNumberGenerator.new(); var _dicht := 1.0; var _mit := true; var _ende := -1.0; var _scheibe := 0; var _schub := 0.0; var _gesagt := false; var _tex: Texture2D; var _vp: SubViewport

class Blatt extends Control:
	func _draw() -> void:
		var P := Stil.PAPIER
		for i in 5:
			var o := Vector2(0, i * 256); var f: Color = FARBEN[i]; var d := f.darkened(.55); draw_rect(Rect2(o, Vector2(512, 256)), P.lerp(f, .58)); draw_rect(Rect2(o + Vector2(10, 10), Vector2(492, 236)), d, false, 3.0)
			for k in 26: draw_line(o + Vector2(14 + k * 19, 14), o + Vector2(14 + k * 19 - 60 + 24 * sin(k * .6), 242), Color(f, .22), 2.0)
			draw_rect(Rect2(o + Vector2(30, 14), Vector2(58, 228)), Color(f, .75)); draw_rect(Rect2(o + Vector2(30, 14), Vector2(6, 228)), d)
			for k in 6: draw_arc(o + Vector2(262, 128), 46.0 + k * 9.0, 0, TAU, 60, Color(d, .30 - .03 * k), 2.0)
			Sym.male(self, "moped", o + Vector2(262, 128), 104.0, d)
			var z := str(WERTE[i]); var fo: Font = Stil.titel(); draw_string(fo, o + Vector2(338, 128), z, HORIZONTAL_ALIGNMENT_RIGHT, 150, 104, d); draw_string(fo, o + Vector2(102, 226), z, HORIZONTAL_ALIGNMENT_LEFT, 110, 58, d); draw_string(Stil.satz(), o + Vector2(330, 214), "HEIMSHEIM", HORIZONTAL_ALIGNMENT_RIGHT, 158, 24, d); draw_string(Stil.satz(), o + Vector2(102, 46), "SPIELGELD", HORIZONTAL_ALIGNMENT_LEFT, 160, 20, d)

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; top_level = true; global_transform = Transform3D.IDENTITY; var st: String = show.stufe() if show else "hoch"; _dicht = DICHT.get(st, 1.0)
	_mm = MultiMesh.new(); _mm.transform_format = MultiMesh.TRANSFORM_3D; _mm.use_colors = true; _mm.use_custom_data = true; _mm.mesh = _netz(); _mm.instance_count = int(VORRAT.get(st, 380)); _mm.custom_aabb = AABB(Vector3.ONE * -6000, Vector3.ONE * 12000)
	_ma = ShaderMaterial.new(); _ma.shader = load("res://shaders/admin_schein.gdshader"); _k = MultiMeshInstance3D.new(); _k.multimesh = _mm; _k.material_override = _ma; _k.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _k.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; _k.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(_k); _leeren(); set_process(false); visible = false
	if DisplayServer.get_name() == "headless": return
	_vp = SubViewport.new(); _vp.size = Vector2i(512, 1280); _vp.disable_3d = true; _vp.render_target_update_mode = SubViewport.UPDATE_ONCE; var b := Blatt.new(); b.size = Vector2(512, 1280); _vp.add_child(b); add_child(_vp); _drucken()
func _drucken() -> void:                                       # einmal malen, dann ein festes Bild mit Verkleinerungen daraus (sonst flimmert es in der Ferne)
	for i in 3: await RenderingServer.frame_post_draw
	if not is_instance_valid(_vp): return
	var im := _vp.get_texture().get_image(); _vp.queue_free(); _vp = null; if im == null: return
	im.convert(Image.FORMAT_RGBA8); im.generate_mipmaps(); _tex = ImageTexture.create_from_image(im); _ma.set_shader_parameter("bild", _tex)
static func _netz() -> ArrayMesh:
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var no := PackedVector3Array(); var ix := PackedInt32Array(); var n := 6
	for i in n + 1: for j in 2: var u := float(i) / n; v.append(Vector3((u - .5) * MASS.x, 0, (j - .5) * MASS.y)); uv.append(Vector2(u, float(j))); no.append(Vector3.UP)
	for i in n: var a := i * 2; ix.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var q := []; q.resize(Mesh.ARRAY_MAX); q[Mesh.ARRAY_VERTEX] = v; q[Mesh.ARRAY_TEX_UV] = uv; q[Mesh.ARRAY_NORMAL] = no; q[Mesh.ARRAY_INDEX] = ix; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q); return m
func _leeren() -> void: _s.clear(); _s.resize(_mm.instance_count); _n = 0; for i in _mm.instance_count: _mm.set_instance_custom_data(i, Color(1e6, 1, 0, 0))

func los(wert: int, sek: float, same: int, ich_mit := true, schon := 0) -> void:
	hoechstens = wert; summe = schon; _mit = ich_mit; _gesagt = false; _r.seed = same; var q: Array = REGEN.get(wert, REGEN[150]); _rate = float(q[0]) * _dicht; _sorten = q[1]; _bis = t + sek; _ende = -1.0; _wart.clear(); _schub = 1.6; set_process(true); visible = true
func laeuft() -> bool: return t < _bis
func halt() -> void:
	if _ende >= 0.0 or not is_processing(): return
	_bis = minf(_bis, t); _ende = t + REST; for i in _s.size(): if _s[i] != null: _weg_ab(i, float(_s[i].an) + maxf(float(_s[i].T), t - float(_s[i].an)) + _r.randf_range(REST - 5.0, REST - .5) - (t - float(_s[i].an) if t < float(_s[i].an) else 0.0))
func weg() -> void: _bis = t; _leeren(); set_process(false); visible = false; if _ende != -2.0: _ende = -2.0; vorbei.emit(summe)
func _weg_ab(i: int, z: float) -> void: var c := _mm.get_instance_color(i); c.a = maxf(z - float(_s[i].an), .1) / 512.0; _s[i].weg = z; _mm.set_instance_color(i, c)

func _wirf(p: Dictionary, r: RandomNumberGenerator) -> void:
	var v: Vector3 = p.v * Vector3(1, 0, 1); var tempo := v.length(); var h := r.randf_range(5.0, 12.0) if tempo < 4.0 else r.randf_range(4.0, 8.0); var T := h / r.randf_range(1.6, 2.5); var o: Vector3 = p.o; var gut := false; var z := Vector3.ZERO; var fern := r.randf() < .75
	for i in 5:                                                 # jeder vierte faellt zum Einsammeln vor die Fuesse, der Rest weiter draussen: So regnet es ueberall, aber die Taschen sind nicht nach fuenf Sekunden voll
		var w := r.randf() * TAU; var weit := (sqrt(r.randf_range(.10, 1.0)) * 27.0) if fern else sqrt(r.randf()) * (9.0 if tempo < 4.0 else 4.6) + .3; z = o + v * (T * (.75 if tempo > 4.0 else .3)) + Vector3(cos(w), 0, sin(w)) * weit
		if tempo > 4.0: var fw := v / tempo; z += fw * (r.randf_range(-3.0, 16.0) if not fern else r.randf_range(4.0, 40.0))
		if not Strecke.im_haus(Vector2(z.x, z.z), .5): gut = true; break
	if not gut: return
	var g: Node = show.boden_knoten() if show else null; z.y = (g.ground_y(z.x, z.z, o.y + 1.5) if g and g.has_method("ground_y") else o.y) + .014; if absf(z.y - o.y) > 6.0: return
	var no: Vector3 = (g.normal(z.x, z.z) as Vector3) if g and g.has_method("normal") else Vector3.UP; if no.y < .7: no = Vector3.UP
	var sorte: int = _sorten[r.randi() % _sorten.size()]; var i := _n; _n = (_n + 1) % _mm.instance_count; gefallen += 1
	_s[i] = {o = z, an = t, T = T, h = h, w = WERTE[sorte], weg = t + T + 15.0}; _mm.set_instance_transform(i, Transform3D(Basis(Quaternion(Vector3.UP, no)) if no.y < .9999 else Basis.IDENTITY, z)); _mm.set_instance_color(i, Color(sorte / 8.0, h / 40.0, 0.0 if r.randf() < .45 else 1.0, (T + 15.0) / 512.0)); _mm.set_instance_custom_data(i, Color(t, T, r.randf(), 0))
func _nimm(i: int, ich: bool) -> void:
	var s: Dictionary = _s[i]; _s[i] = null; var c := _mm.get_instance_custom_data(i); c.a = t if ich else 0.0; if not ich: c.r = 1e6
	_mm.set_instance_custom_data(i, c); if not ich: return
	var e := mini(int(s.w), hoechstens - summe); summe += e; geholt.emit(e); if summe >= hoechstens and not _gesagt: _gesagt = true; voll.emit()
func _process(dt: float) -> void:
	t += dt; var alle: Array = show.spieler() if show else []; var me := {}
	for p: Dictionary in alle: if p.ich: me = p
	_schub -= dt          # am Anfang gleich ein ganzer Schwall
	if t < _bis:
		for p: Dictionary in alle:
			if not p.ich and (me.is_empty() or (p.o as Vector3).distance_to(me.o) > 90.0 or (p.o as Vector3).distance_to(me.o) < 7.0): continue          # steht er direkt neben mir, reicht mein Regen fuer beide
			var nr: int = p.nr; _wart[nr] = float(_wart.get(nr, 0.0)) + dt * _rate * (1.0 if p.ich else .6) * (2.2 if _schub > 0.0 else 1.0); while float(_wart[nr]) >= 1.0: _wart[nr] = float(_wart[nr]) - 1.0; _wirf(p, _r)
	_ma.set_shader_parameter("jetzt", t); if show: _ma.set_shader_parameter("leucht", .02 + .10 * show.nacht()); var hi: Node3D = show.himmel(); if hi: _ma.set_shader_parameter("luft", hi.wind * .10)
	if not me.is_empty(): _ma.set_shader_parameter("ziel", me.o + Vector3.UP * .8)
	_scheibe = (_scheibe + 1) % 2                               # die Haelfte je Bild reicht: 2 m Reichweite sind auch bei 100 km/h kein Loch, weil der Weg dazwischen mitzaehlt
	for i in range(_scheibe, _s.size(), 2):
		var s: Variant = _s[i]; if s == null: continue
		if t > float(s.weg): _s[i] = null; continue
		var y: float = s.o.y + float(s.h) * maxf(0.0, 1.0 - (t - float(s.an)) / float(s.T))
		for p: Dictionary in alle:
			var o: Vector3 = p.o; if y > o.y + 2.7 or absf(s.o.x - o.x) > 4.0 or absf(s.o.z - o.z) > 4.0: continue
			var q := Vector2(s.o.x, s.o.z); var a := Vector2(o.x, o.z); if Geometry2D.get_closest_point_to_segment(q, a, a - Vector2(p.v.x, p.v.z) * dt * 2.0).distance_to(q) > NAH: continue
			if p.ich and (not _mit or summe >= hoechstens): continue
			_nimm(i, p.ich); break
	if t >= _bis and _ende < 0.0: halt()
	if _ende >= 0.0 and t >= _ende: weg()
