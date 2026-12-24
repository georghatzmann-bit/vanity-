extends Node3D
## Sichtbares Wetter rund um die Kamera: Regen, Aufschlaege, Ringe, Nebelschwaden, Blitzkanal. Wird von sky.gd angelegt.
## Dachkarte: 64 x 64 Zellen zu 0,75 m rund um die Kamera, nach und nach per Strahl gefuellt - unter Bruecken und Vordaechern bleibt es trocken.
##   dach(x, z) -> float        Hoehe der obersten Flaeche (nur bei Regen gepflegt)
const N := 64
const Z := .75
var _h: Node3D; var _reg: MeshInstance3D; var _spr: MeshInstance3D; var _nebel: FogVolume; var _nm: ShaderMaterial; var _rm: ShaderMaterial; var _sm: ShaderMaterial
var _karte := PackedFloat32Array(); var _key := PackedInt32Array(); var _tex: ImageTexture; var _todo: Array[Vector2i] = []; var _mitte := Vector2i(1 << 20, 0); var _fall := Vector3.ZERO; var _t := 0.0; var _kam := Vector3.ZERO; var _kv := Vector3.ZERO; var _stark := 1.0; var _q := PhysicsRayQueryParameters3D.new(); var _blitz: MeshInstance3D; var _bt := 0.0

var vor := 0                               ## so viele Bilder lang Regen zeigen, damit seine Shader vor der Fahrt uebersetzt sind (core/vorzeichnen.gd)
func setup(h: Node3D) -> void:
	_h = h; _karte.resize(N * N); _karte.fill(-1000.0); _key.resize(N * N); _key.fill(1 << 30); _tex = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RF, _karte.to_byte_array())); _q.collision_mask = 3
	_rm = _mat("res://shaders/fx_regen.gdshader"); _sm = _mat("res://shaders/fx_spritzer.gdshader"); _reg = _netz(6400, _rm, 0); _spr = _netz(1500, _sm, 1); _reg.visible = false; _spr.visible = false
	_nebel = FogVolume.new(); _nebel.shape = RenderingServer.FOG_VOLUME_SHAPE_WORLD; _nm = ShaderMaterial.new(); _nm.shader = load("res://shaders/sky_nebel.gdshader"); _nm.set_shader_parameter("wolken", h.textur("wolken")); _nebel.material = _nm; add_child(_nebel)
func _mat(p: String) -> ShaderMaterial: var m := ShaderMaterial.new(); m.shader = load(p); m.set_shader_parameter("dach", _tex); m.set_shader_parameter("dach_lage", Vector4(N, Z, 0, 0)); m.render_priority = 5; return m
func _netz(n: int, m: Material, art: int) -> MeshInstance3D:
	var r := RandomNumberGenerator.new(); r.seed = 7 + art; var v := PackedVector3Array(); var no := PackedVector3Array(); var u := PackedVector2Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
	for i in n:
		var p := Vector3(r.randf(), r.randf(), r.randf()) * 2.0 - Vector3.ONE; var f := Color((1.0 if i % 3 == 0 else 0.0) if art == 1 else r.randf(), r.randf(), r.randf()); var o := i * 4
		for k in 4: v.append(Vector3.ZERO); no.append(p); u.append(Vector2(k & 1, k >> 1)); c.append(f)
		ix.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_INDEX] = ix; var bf := PackedFloat32Array(); for p in no: bf.append_array([p.x, p.y, p.z])
	a[Mesh.ARRAY_NORMAL] = null; a[Mesh.ARRAY_CUSTOM0] = bf; var me := ArrayMesh.new(); me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT); me.custom_aabb = AABB(Vector3.ONE * -9000, Vector3.ONE * 18000)
	var mi := MeshInstance3D.new(); mi.mesh = me; mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(mi); return mi
func stufe(p: Dictionary) -> void: _stark = p.regen
func nebel(vol: float, morgen: float, grund: float, dicht: float) -> void:
	var nb := clampf(dicht / .0105, 0.0, 1.0); _nm.set_shader_parameter("dichte", vol); _nm.set_shader_parameter("grund", grund - 2.0); _nm.set_shader_parameter("hoehe", lerpf(8.0, 26.0, nb)); _nm.set_shader_parameter("schwaden", lerpf(.45 + .3 * morgen, .8, nb)); _nm.set_shader_parameter("kopf", lerpf(.42, .7, nb))
func dach(x: float, z: float) -> float:
	var c := Vector2i(floori(x / Z), floori(z / Z)); return _karte[posmod(c.y, N) * N + posmod(c.x, N)]

func bild(dt: float, cam: Camera3D) -> void:
	if _bt > 0.0: _bt -= dt if vor <= 0 else 0.0; if _blitz: _blitz.visible = _h._bl > .12 or vor > 0; if _bt <= 0.0 and _blitz: _blitz.queue_free(); _blitz = null
	var r: float = _h.regen; if vor > 0: vor -= 1; r = maxf(r, .03)
	var an := r > .02 and cam != null; _reg.visible = an; _spr.visible = an; if not an: _kam = cam.global_position if cam else _kam; return
	var p := cam.global_position; if dt > 0.0: var v := (p - _kam) / dt; _kv = _kv.lerp(v if v.length() < 70.0 else Vector3.ZERO, 1.0 - exp(-dt * 14.0))
	_kam = p; _t += dt; _dachkarte(p, 4096 if _h._sofort > 0 else 70)
	var wi: Vector3 = _h.wind; var fv := Vector3(wi.x * .55, -9.2, wi.z * .55); var ka := Vector3(17, 11, 17); _fall += fv * dt / ka; for i in 3: _fall[i] = fposmod(_fall[i], 4.0)
	var e: Environment = _h.env; var hl: Color = e.ambient_light_color.srgb_to_linear() * e.ambient_light_energy; var l: Vector3 = Vector3(hl.r, hl.g, hl.b) * .85 + Vector3.ONE * (.004 + _h._bl * .5); var la: Light3D = _lampe()
	for m: ShaderMaterial in [_rm, _sm]:
		m.set_shader_parameter("licht", l * (1.9 if m == _rm else 1.5)); m.set_shader_parameter("menge", clampf(r * _stark, 0.0, 1.0)); m.set_shader_parameter("lampe_an", 1.0 if la else 0.0)
		if la: m.set_shader_parameter("lampe_pos", la.global_position); m.set_shader_parameter("lampe_dir", -la.global_basis.z.normalized())
	_rm.set_shader_parameter("fall", _fall); _rm.set_shader_parameter("tempo_v", fv); _rm.set_shader_parameter("kam_v", _kv); _sm.set_shader_parameter("zeit", _t); _sm.set_shader_parameter("glanz", l * 1.2)
func _lampe() -> Light3D:
	var b: Node3D = Game.player; if b == null or not is_instance_valid(b): return null
	var v: Variant = b.get("visual"); if v is Node3D and "lampe" in v and v.lampe and (v.lampe as Light3D).visible: return v.lampe
	return null
func _dachkarte(p: Vector3, n: int) -> void:
	var c := Vector2i(floori(p.x / Z), floori(p.z / Z))
	if c != _mitte:
		_mitte = c; _todo.clear()
		for y in range(c.y - N / 2 + 1, c.y + N / 2):
			for x in range(c.x - N / 2 + 1, c.x + N / 2): if _key[posmod(y, N) * N + posmod(x, N)] != x * 73856 + y: _todo.append(Vector2i(x, y))
		if _todo.size() > n: _todo.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	if _todo.is_empty(): return
	var sp := get_world_3d().direct_space_state; var k := mini(n, _todo.size())
	for i in k:
		var a := _todo[i]; var x := (a.x + .5) * Z; var z := (a.y + .5) * Z; _q.from = Vector3(x, p.y + 60.0, z); _q.to = Vector3(x, p.y - 45.0, z); var r := sp.intersect_ray(_q) if sp else {}; var o := posmod(a.y, N) * N + posmod(a.x, N); _karte[o] = r.position.y if not r.is_empty() else Geo.height(x, z); _key[o] = a.x * 73856 + a.y
	_todo = _todo.slice(k); _tex.update(Image.create_from_data(N, N, false, Image.FORMAT_RF, _karte.to_byte_array()))

## Blitzkanal am Himmel: verzweigter Streckenzug, sehr hell, nur solange es blitzt
func blitzstrahl(d: Vector3, weit: float) -> void:
	var cam := get_viewport().get_camera_3d(); if cam == null or weit < 700.0: return
	if _blitz: _blitz.queue_free()
	var im := ImmediateMesh.new(); im.surface_begin(Mesh.PRIMITIVE_TRIANGLES); var fl := Vector3(d.x, 0, d.z).normalized(); var ob := cam.global_position + fl * minf(weit, 3600.0) + Vector3.UP * (650.0 + randf() * 250.0); var un := Vector3(ob.x, 0, ob.z) + fl.cross(Vector3.UP) * randf_range(-160, 160); un.y = Geo.height(un.x, un.z); _ast(im, ob, un, 3.2 * minf(weit, 3600.0) / 2000.0, 7, fl.cross(Vector3.UP)); im.surface_end()
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(5.5, 6.4, 9.0); m.disable_fog = true; m.cull_mode = BaseMaterial3D.CULL_DISABLED; _blitz = MeshInstance3D.new(); _blitz.mesh = im; _blitz.material_override = m; _blitz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_blitz); _bt = .5
func _ast(im: ImmediateMesh, a: Vector3, b: Vector3, w: float, n: int, s: Vector3) -> void:
	var p: Array[Vector3] = [a, b]
	for i in n:
		var q: Array[Vector3] = []
		for k in p.size() - 1: var l: float = p[k].distance_to(p[k + 1]); q.append(p[k]); q.append((p[k] + p[k + 1]) * .5 + s * randf_range(-.17, .17) * l + Vector3.UP * randf_range(-.06, .06) * l)
		q.append(p[-1]); p = q
	for k in p.size() - 1:
		var f := w * (1.0 - .6 * float(k) / p.size()); var u := s * f; im.surface_add_vertex(p[k] - u); im.surface_add_vertex(p[k] + u); im.surface_add_vertex(p[k + 1] - u); im.surface_add_vertex(p[k] + u); im.surface_add_vertex(p[k + 1] + u); im.surface_add_vertex(p[k + 1] - u)
		if n > 5 and randf() < .05: _ast(im, p[k], p[k] + (b - a) * randf_range(.12, .35) + s * randf_range(-200, 200), w * .45, n - 2, s)
