extends Node3D
## DISCO (fx/admin_show.gd ruft): der Himmel zieht in Farben, ueber jedem Spieler haengt eine Spiegelkugel mit bunten Lichtkegeln.
##   an() · aus() blendet in 1,5 s aus · weg() sofort
## KEIN Stroboskop: Eine Farbe geht in WECHSEL Sekunden weich in die naechste ueber, die Helligkeit bleibt dabei fast gleich, die Kegel drehen langsam (eine Runde in 14 s).
const FARBEN := [Color(1.0, .10, .55), Color(.16, .30, 1.0), Color(.05, .85, .75), Color(1.0, .52, .06), Color(.62, .14, 1.0), Color(.20, .90, .22)]
const WECHSEL := 2.4; const KEGEL := 6
var show: Node; var t := 0.0; var staerke := 0.0; var _soll := 0.0; var _dom: MeshInstance3D; var _dm: ShaderMaterial; var _ku: Array[Node3D] = []; var _sm: Array[ShaderMaterial] = []; var _spots: Array[SpotLight3D] = []; var _dir: DirectionalLight3D; var _cl: CanvasLayer; var _re: ColorRect; var _mu: AudioStreamPlayer; var _gl: ShaderMaterial
static func farbe(z: float) -> Color: var i := int(floor(z)); return FARBEN[posmod(i, 6)].lerp(FARBEN[posmod(i + 1, 6)], smoothstep(0.0, 1.0, z - floor(z)))
static func _kegel(r0: float, r1: float, l: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var n := 20
	for j in 5: for i in n + 1: var w := TAU * i / n; var v := j / 4.0; var r := lerpf(r0, r1, v); st.set_uv(Vector2(float(i) / n, v)); st.set_normal(Vector3(cos(w), (r1 - r0) / l, sin(w)).normalized()); st.add_vertex(Vector3(cos(w) * r, -v * l, sin(w) * r))
	for j in 4: for i in n: var a := j * (n + 1) + i; for k: int in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]: st.add_index(k)
	return st.commit()
static func _kugel(r: float) -> ArrayMesh:                      # lauter kleine ebene Spiegel, wie eine echte Discokugel
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var ri := 13
	for j in ri:
		var a0 := PI * j / ri; var a1 := PI * (j + .92) / ri; var n := maxi(5, int(26 * sin((a0 + a1) * .5)))
		for i in n:
			var w0 := TAU * i / n; var w1 := TAU * (i + .92) / n; var p := []; for q: Array in [[a0, w0], [a0, w1], [a1, w1], [a1, w0]]: p.append(Vector3(sin(q[0]) * cos(q[1]), cos(q[0]), sin(q[0]) * sin(q[1])) * r)
			var no: Vector3 = (p[0] + p[2]).normalized(); for k: int in [0, 1, 2, 0, 2, 3]: st.set_normal(no); st.add_vertex(p[k])
	return st.commit()
func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; top_level = true; global_transform = Transform3D.IDENTITY; visible = false; set_process(false); var st: String = show.stufe() if show else "hoch"
	_dom = MeshInstance3D.new(); var sp := SphereMesh.new(); sp.radius = 40.0; sp.height = 80.0; sp.radial_segments = 24; sp.rings = 12; _dom.mesh = sp; _dm = ShaderMaterial.new(); _dm.shader = load("res://shaders/admin_disco.gdshader"); _dm.render_priority = -20; _dom.material_override = _dm; _dom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _dom.extra_cull_margin = 16000.0; _dom.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(_dom)
	var ke := _kegel(.05, 1.15, 8.5); var ko := _kugel(.36); var sh: Shader = load("res://shaders/admin_strahl.gdshader")
	for i in KEGEL: var m := ShaderMaterial.new(); m.shader = sh; m.render_priority = 5; _sm.append(m)
	_gl = ShaderMaterial.new(); _gl.shader = load("res://shaders/admin_kugel.gdshader")
	for k in (1 if st == "niedrig" else 3):
		var n := Node3D.new(); n.visible = false; add_child(n); _ku.append(n); var b := MeshInstance3D.new(); b.mesh = ko; b.material_override = _gl; b.name = "Kugel"; n.add_child(b)
		var se := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = .008; cy.bottom_radius = .008; cy.height = 60.0; cy.radial_segments = 5; se.mesh = cy; se.position.y = 30.3; var sm := StandardMaterial3D.new(); sm.albedo_color = Color(.12, .12, .13); se.material_override = sm; se.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(se)
		for i in KEGEL: var c := MeshInstance3D.new(); c.mesh = ke; c.material_override = _sm[i]; c.name = "K%d" % i; c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(c)
	for i in {niedrig = 1, mittel = 2}.get(st, 3): var s := SpotLight3D.new(); s.spot_range = 15.0; s.spot_angle = 13.0; s.spot_angle_attenuation = .6; s.shadow_enabled = false; s.light_volumetric_fog_energy = 1.4; s.visible = false; add_child(s); _spots.append(s)
	_dir = DirectionalLight3D.new(); _dir.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY; _dir.shadow_enabled = false; _dir.light_energy = 0.0; _dir.visible = false; _dir.rotation = Vector3(deg_to_rad(-62), .7, 0); add_child(_dir)
	_cl = CanvasLayer.new(); _cl.layer = -40; _cl.visible = false; add_child(_cl); _re = ColorRect.new(); _re.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _re.mouse_filter = Control.MOUSE_FILTER_IGNORE; var ci := CanvasItemMaterial.new(); ci.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL; _re.material = ci; _cl.add_child(_re)
func an() -> void: _soll = 1.0; visible = true; set_process(true); _musik(true)
func aus() -> void: _soll = 0.0
func weg() -> void:
	_soll = 0.0; staerke = 0.0; visible = false; set_process(false); _musik(false); if _cl: _cl.visible = false
	if _dir: _dir.visible = false
func _musik(an_: bool) -> void:
	if not an_: if _mu: _mu.stop()
	if not an_ or DisplayServer.get_name() == "headless": return
	if _mu == null:
		var p := "res://assets/audio/musik/beats_1.ogg"; if not ResourceLoader.exists(p) or AudioServer.get_bus_index(&"Musik") < 0: return
		_mu = AudioStreamPlayer.new(); _mu.stream = load(p); _mu.bus = &"Musik"; add_child(_mu)
	_mu.volume_db = -40.0; _mu.play()
func _process(dt: float) -> void:
	t += dt; staerke = move_toward(staerke, _soll, dt / 1.5); if staerke <= 0.0 and _soll <= 0.0: weg(); return
	var na: float = show.nacht() if show else 1.0; var ph := t / WECHSEL; var a := farbe(ph); var b := farbe(ph * .7 + 2.0); var cam := get_viewport().get_camera_3d(); if cam: _dom.position = cam.global_position
	_dm.set_shader_parameter("a", a); _dm.set_shader_parameter("b", b); _dm.set_shader_parameter("jetzt", t); _dm.set_shader_parameter("hell", lerpf(.85, .20, na)); _dm.set_shader_parameter("stark", staerke * lerpf(.62, .85, na))
	if _mu and _mu.playing: _mu.volume_db = linear_to_db(maxf(staerke, .01)) - 9.0
	_cl.visible = true; var g := a.get_luminance(); var tg := Color(a.r - g, a.g - g, a.b - g) * lerpf(.26, .34, na); _re.color = Color(1, 1, 1).lerp(Color(clampf(.90 + tg.r, .55, 1.0), clampf(.90 + tg.g, .55, 1.0), clampf(.90 + tg.b, .55, 1.0)), staerke)
	_dir.visible = na > .15; _dir.light_color = b.lerp(Color.WHITE, .15); _dir.light_energy = .22 * na * staerke
	var l: Array = show.spieler() if show else []; var me := Vector3.INF; for p: Dictionary in l: if p.ich: me = p.o
	var k := 0
	for p: Dictionary in l:
		if k >= _ku.size(): break
		if me != Vector3.INF and not p.ich and ((p.o as Vector3).distance_to(me) > 60.0 or (p.o as Vector3).distance_to(me) < 6.0): continue
		var n := _ku[k]; var v: Vector3 = p.v; var vo := Vector3.ZERO
		if p.ich and cam: vo = -cam.global_basis.z * Vector3(1, 0, 1); vo = vo.normalized() * 2.6 if vo.length() > .1 else Vector3.ZERO
		var ziel: Vector3 = p.o + vo + Vector3(0, 4.7 + 14.0 * (1.0 - smoothstep(0.0, 1.0, staerke)), 0); n.global_position = ziel if not n.visible or n.global_position.distance_to(ziel) > 25.0 else (n.global_position + v * dt).lerp(ziel, 1.0 - exp(-dt * 4.0)); n.visible = true
		(n.get_node("Kugel") as Node3D).rotation.y = t * .5
		for i in KEGEL: var c: Node3D = n.get_node("K%d" % i); c.basis = Basis(Vector3.UP, TAU * i / KEGEL + t * .45) * Basis(Vector3.RIGHT, .62 + .22 * sin(t * .6 + i * 1.7)) * Basis.from_scale(Vector3.ONE * smoothstep(.2, 1.0, staerke))
		if k == 0 and staerke > .25: for i in _spots.size(): var s := _spots[i]; var c: Node3D = n.get_node("K%d" % (i * 2)); s.visible = true; s.global_transform = Transform3D(Basis.looking_at(-c.global_basis.y.normalized(), Vector3.RIGHT), n.global_position); s.light_color = farbe(ph * .8 + i * 1.6); s.light_energy = lerpf(14.0, 26.0, na) * staerke
		k += 1
	while k < _ku.size(): _ku[k].visible = false; k += 1
	_gl.set_shader_parameter("a", a); _gl.set_shader_parameter("b", b); _gl.set_shader_parameter("hell", lerpf(1.3, .55, na))
	for i in KEGEL: _sm[i].set_shader_parameter("boden", me.y if me != Vector3.INF else -1e5); _sm[i].set_shader_parameter("farbe", farbe(ph * .8 + i * .8)); _sm[i].set_shader_parameter("hell", staerke * lerpf(1.25, .75, na)); _sm[i].set_shader_parameter("jetzt", t)
