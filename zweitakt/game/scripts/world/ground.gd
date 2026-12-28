extends Node3D
## BODEN: Gelaende, Strassen, Gehwege, Bordsteine, Markierungen, A8-Bruecke, Wasser + Kollision.
## Vorgerechnet von tools/bake_ground.py -> game/dev/bake_ground.gd -> res://baked/ground/.
##
## Fuer andere Module:
##   ground_y(x, z, y_hint := INF) -> float   Oberkante inkl. Strasse/Gehweg/Bruecke, ohne Raycast (0,5-m-Raster). y_hint = eigene Hoehe -> unter der A8-Bruecke die untere Ebene
##   surface(x, z, y_hint := INF) -> String   asphalt|cobble|concrete|grass|gravel|dirt|forest
##   normal(x, z) -> Vector3
##   ensure_collision(pos, radius)            Kollision sofort (synchron) laden, z.B. nach teleport()
##   ortho() / tint() / control() / detail_color() / detail_normal() -> Texture   gemeinsame Texturen
##   Luftbild-Array: ebene = floor((z+2048)/512)*6 + floor((x+1536)/512), uv = fract((vec2(x,z)+vec2(1536,2048))/512)
##   Farbton/Steuerkarte: uv = (vec2(x,z)+vec2(1536,2048))/vec2(3072,4096); Steuerkarte r Gras, g Acker/Erde, b Hof/befestigt, a Wald
const DIR := "res://baked/ground/"
const NC := 24
const NR := 32
const TS := 128.0
const NAMES: PackedStringArray = ["grass", "asphalt", "cobble", "concrete", "gravel", "dirt"]
const ARTEN: PackedStringArray = ["grass", "asphalt", "cobble", "concrete", "gravel", "dirt", "forest"]
const PRESETS := {
	niedrig = {near = 120.0, mid = 340.0, dn = 22.0, df = 75.0, par = false},
	mittel = {near = 230.0, mid = 760.0, dn = 45.0, df = 170.0, par = true},
	hoch = {near = 320.0, mid = 1000.0, dn = 60.0, df = 235.0, par = true},
	ultra = {near = 430.0, mid = 1400.0, dn = 85.0, df = 320.0, par = true},
}
const Himmel := preload("res://scripts/world/sky.gd")
const KARG := [{}, {near = 110.0, mid = 320.0}, {near = 95.0, mid = 280.0, dn = 16.0, df = 55.0}, {near = 80.0, mid = 240.0, dn = 10.0, df = 40.0}]          ## Sparschritte der Automatik auf "niedrig" (sky.gd karg())
var preset := "hoch"
var _p: Dictionary = PRESETS.hoch
var _mats: Array[ShaderMaterial] = []
var _far_mat: ShaderMaterial
var _tex := {}
var _near := {}                       ## Vector2i -> MeshInstance3D
var _want := {}                       ## Vector2i -> Ladepfad (laeuft im Hintergrund)
var _mid: Array[MeshInstance3D] = []
var _far: Array[MeshInstance3D] = []
var _col := {}                        ## Vector2i -> Node3D mit StaticBody3D
var _col_want := {}
var _last := Vector2.INF
var _base: PackedByteArray
var _art: PackedByteArray
var _fine := {}                       ## Vector2i -> komprimierte 0,5-m-Kachel
var _open := {}                       ## Vector2i -> entpackt
var _deck: PackedFloat32Array
var _deck_r := Rect2i()
var _phys_mat := {}
var _ok := false

func build(_w: Node) -> void:
	if not ResourceLoader.exists(DIR + "fields.res"): push_warning("Boden nicht gebacken: tools/bake_all.sh ausfuehren"); return
	var se = Game.get("settings"); if se is Dictionary and PRESETS.has(se.get("preset", "")): preset = se.preset      # wie nature.gd: sonst laedt auch die niedrige Stufe erst einmal so viele Kacheln wie hoch
	_p = PRESETS.get(preset, PRESETS.hoch); _load_fields(); _materials(); Events.graphics_changed.connect(_preset); add_to_group("spart")
	var i := 0
	for m: ArrayMesh in load(DIR + "mid.res").get_meta("netze"): _mid.append(_mesh(m, _far_mat, false)); i += 1
	for m: ArrayMesh in load(DIR + "far.res").get_meta("netze"): _far.append(_mesh(m, _far_mat, false))
	await get_tree().process_frame
	var br := _mesh(load(DIR + "bridge.res"), null, false); br.name = "A8Bruecke"; br.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED; br.visible = true; _surf_mats(br)
	var wa := _mesh(load(DIR + "water.res"), _tex.water, false); wa.name = "Wasser"; wa.visible = true
	if ResourceLoader.exists(DIR + "umland.res"):
		var um := ShaderMaterial.new(); um.shader = load("res://shaders/ground_umland.gdshader"); um.set_shader_parameter("bild", load(DIR + "umland.dds")); var u := _mesh(load(DIR + "umland.res"), um, true); u.name = "Umland"
	_add_shapes(load(DIR + "c_bridge.res"), self); _border(); _ok = true
	var c := Vector3.ZERO; var cam := get_viewport().get_camera_3d()
	if cam: c = cam.global_position
	_update(Vector2(c.x, c.z)); set_physics_process(true)

func _mesh(m: Mesh, mat: Material, vis: bool) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.mesh = m; n.material_override = mat; n.visible = vis; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(n); return n

func _materials() -> void:
	for k in ["layers_a", "layers_n", "cracks", "atlas_a", "atlas_n", "ctrl", "tint", "nrm"]: _tex[k] = load(DIR + k + ".dds")
	_tex.ortho = load("res://baked/ortho_array.dds")
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU: _soft()
	var lm: Array[Vector4] = []
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://baked/ground_layers.json")): lm.append(Vector4(l.mean[0], l.mean[1], l.mean[2], l.size))
	for s in ["terrain", "road", "paving", "curb", "mark", "steel", "far", "water"]:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/ground_%s.gdshader" % s); m.set_shader_parameter("tex_a", _tex.layers_a); m.set_shader_parameter("tex_n", _tex.layers_n); m.set_shader_parameter("ortho", _tex.ortho)
		m.set_shader_parameter("tint_tex", _tex.tint); m.set_shader_parameter("ctrl_tex", _tex.ctrl); m.set_shader_parameter("nrm_tex", _tex.nrm); m.set_shader_parameter("crack_tex", _tex.cracks); m.set_shader_parameter("layer_mean", lm)
		m.set_shader_parameter("atlas_a", _tex.atlas_a); m.set_shader_parameter("atlas_n", _tex.atlas_n)
		if s == "far": _far_mat = m
		elif s == "water": _tex.water = m
		else: _mats.append(m)
	_mats[4].render_priority = 1; _apply_preset()

## Software-Vulkan (Testrechner ohne Grafikkarte): BC7 dort extrem langsam -> halbe Groesse, unkomprimiert, ohne anisotrope Filterung. --voll (Fotostrecke): volle Groesse wie beim Spieler
func _soft() -> void:
	var voll := OS.get_cmdline_user_args().has("--voll")
	if not voll: get_viewport().anisotropic_filtering_level = Viewport.ANISOTROPY_DISABLED
	var half := func(im: Image) -> Image:
		var o := 0 if voll else im.get_mipmap_offset(1); var k := 1 if voll else 2; var h := Image.create_from_data(im.get_width() / k, im.get_height() / k, true, im.get_format(), im.get_data().slice(o)); h.decompress(); h.convert(Image.FORMAT_RGBA8); return h
	for k in ["layers_a", "layers_n"]:
		var l: Array[Image] = []
		for i in 16: l.append(half.call((_tex[k] as Texture2DArray).get_layer_data(i)))
		var t := Texture2DArray.new(); t.create_from_images(l); _tex[k] = t
	for k in ["cracks", "atlas_a", "atlas_n", "ctrl", "nrm"]: _tex[k] = ImageTexture.create_from_image(half.call((_tex[k] as Texture2D).get_image()))

func _apply_preset() -> void:
	for i in 2: _mats[i].shader = load("res://shaders/ground_%s%s.gdshader" % [["terrain", "road"][i], "_spar" if preset == "niedrig" else ""])          # auf "niedrig" die schlanke Fassung, gleiche Parameter
	for m in _mats: m.set_shader_parameter("detail_near", _p.dn); m.set_shader_parameter("detail_far", _p.df); m.set_shader_parameter("parallax", _p.par)
func _preset(n: String) -> void:
	preset = n; _p = PRESETS.get(n, PRESETS.hoch)
	if n == "niedrig": _p = _p.merged(KARG[clampi(Himmel.karg(), 0, KARG.size() - 1)], true)
	if _ok: _apply_preset(); _last = Vector2.INF

func sparen() -> void: if preset == "niedrig": _preset(preset)

func _surf_mats(n: MeshInstance3D) -> void:
	for i in n.mesh.get_surface_count(): n.set_surface_override_material(i, _mats[int((n.mesh as ArrayMesh).surface_get_name(i))])

# ---------------------------------------------------------------- Nachladen
func stream(cam: Vector3) -> void:
	if not _ok: return
	var p := Vector2(cam.x, cam.z)
	var j := p.distance_to(_last)
	if j > 12.0:
		_update(p)
		if j > 200.0: flush()              # Sprung (Teleport, Kameraschnitt): sofort scharf
	if _want.size(): _finish(2)

func _dist(p: Vector2, x: int, z: int, s: float) -> float:
	var a := Vector2(-1536.0 + x * s, -2048.0 + z * s); return p.distance_to(p.clamp(a, a + Vector2(s, s)))

## Sichtbarkeit nah/mittel/fern um p; fehlende nahe Kacheln im Hintergrund anfordern
func _update(p: Vector2) -> void:
	_last = p; var fv := PackedByteArray(); fv.resize(48)
	for b in 8:
		for a in 6: fv[b * 6 + a] = 1 if _dist(p, a, b, 512.0) > _p.mid else 0; _far[b * 6 + a].visible = fv[b * 6 + a] == 1
	for r in NR:
		for c in NC:
			var k := Vector2i(c, r); var d := _dist(p, c, r, TS); var far: bool = fv[(r >> 2) * 6 + (c >> 2)] == 1; var near: bool = d < _p.near
			if near and _vorrat.has(k): _place(k, _vorrat[k]); _vorrat.erase(k)
			if near and not _near.has(k) and not _want.has(k): _want[k] = DIR + "t_%d_%d.res" % [c, r]; ResourceLoader.load_threaded_request(_want[k], "", false, ResourceLoader.CACHE_MODE_IGNORE)
			var have := _near.has(k)
			if have:
				if d > _p.near + 140.0: _near[k].queue_free(); _near.erase(k); have = false
				else: _near[k].visible = near
			_mid[r * NC + c].visible = not far and not (near and have)

## Kacheln um p schon holen, ohne ein Bild anzuhalten (Ladebild, Losfahren, Schnellreise): Springt die Kamera danach dorthin, liegt alles bereit.   await ground.vorladen(p)
var _vorrat := {}
func vorladen(p: Vector2) -> void:
	if not _ok: return
	var will := {}; _vorrat.clear()
	for r in NR:
		for c in NC:
			var k := Vector2i(c, r); if _dist(p, c, r, TS) >= _p.near or _near.has(k) or _want.has(k): continue
			var f := DIR + "t_%d_%d.res" % [c, r]; if ResourceLoader.load_threaded_request(f, "", false, ResourceLoader.CACHE_MODE_IGNORE) == OK: will[k] = f
	for k: Vector2i in will:
		while ResourceLoader.load_threaded_get_status(will[k]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS and is_inside_tree(): await get_tree().process_frame
		var m := ResourceLoader.load_threaded_get(will[k]) as ArrayMesh; if m: _vorrat[k] = m
	_last = Vector2(INF, INF)

func _finish(n: int) -> void:
	for k: Vector2i in _want.keys():
		var st := ResourceLoader.load_threaded_get_status(_want[k])
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		var m := ResourceLoader.load_threaded_get(_want[k]) as ArrayMesh; _want.erase(k)
		if m: _place(k, m)
		n -= 1
		if n <= 0: return
func _place(k: Vector2i, m: ArrayMesh) -> void:
	var i := _mesh(m, null, true); _surf_mats(i); _near[k] = i; _mid[k.y * NC + k.x].visible = false

## Alle angeforderten Kacheln sofort fertigstellen (Ladebildschirm, Teleport)
func flush() -> void:
	for k: Vector2i in _want.keys(): var m := ResourceLoader.load_threaded_get(_want[k]) as ArrayMesh; _want.erase(k); if m: _place(k, m)

# ---------------------------------------------------------------- Kollision
const KOL_WEIT := 150.0                 ## so weit voraus wird Kollision im Hintergrund geladen
const KOL_STUECK := 600                 ## hoechstens so viele Dreiecke je Koerper: Jolt baut den Suchbaum beim Einsetzen im Hauptfaden (etwa 1 ms je 1000)
var _kol_t := 0.0
var _kol_weg := 0.0
var _kol_bei: Array[Vector3] = [Vector3.INF, Vector3.INF]      ## Kamera, Moped: hier wurde zuletzt nachgesehen
func _physics_process(d: float) -> void:
	if not _ok: return
	_kol_t -= d; _kol_weg -= d; var c := get_viewport().get_camera_3d(); var m := Game.player; var pk := c.global_position if c else Vector3.INF; var pm := m.global_position if is_instance_valid(m) and m.is_inside_tree() else Vector3.INF
	if _kol_t <= 0.0 or c and pk.distance_squared_to(_kol_bei[0]) > 16.0 or pm != Vector3.INF and pm.distance_squared_to(_kol_bei[1]) > 16.0:
		_kol_t = .25; _kol_bei[0] = pk; _kol_bei[1] = pm; var pts: PackedVector3Array = []
		if Game.in_menu and pm == Vector3.INF: pts.append(_startort())          # im Hauptmenue faehrt niemand: nur der Ort, an dem es gleich losgeht
		elif c: pts.append(pk)
		if pm != Vector3.INF: pts.append(pm)
		for q: Node3D in get_tree().get_nodes_in_group("boden_anker"): pts.append(q.global_position)
		for q in pts: ensure_collision(q, 20.0); _col_request(q, KOL_WEIT)
		if _kol_weg <= 0.0 and not _col_keep:
			_kol_weg = 1.0
			for k: Vector2i in _col.keys():
				var keep := false
				for q in pts: keep = keep or _dist(Vector2(q.x, q.z), k.x, k.y, TS) < 290.0
				if not keep: _col[k].queue_free(); _col.erase(k); break                            # hoechstens eine Kachel auf einmal
	if not _col_want.is_empty(): _kol_holen()
	if not _col_queue.is_empty():         # je Physikschritt hoechstens etwa 0,8 ms fuer neue Koerper: kein Ruckeln beim Fahren
		var bis := Time.get_ticks_usec() + 500
		while not _col_queue.is_empty():
			var e: Array = _col_queue.pop_front()
			if is_instance_valid(e[2]): _body(e[0], e[1], e[2])
			if Time.get_ticks_usec() > bis: break
func _startort() -> Vector3:
	var p: Variant = Game.state.get("pos", []); var q := Vector2(p[0], p[1]) if p is Array and p.size() == 3 else Vector2(15, 975)          # wie START in main.gd
	return Vector3(q.x, 0.0, q.y)
## Fertig geladene Kacheln im Hintergrund in kleine Stuecke teilen, dann Stueck fuer Stueck einsetzen
var _kol_auf := {}                      ## Kachel -> Auftrag im Hintergrund
var _kol_stk := {}                      ## Kachel -> [[Art, Form], ...]
func _kol_holen() -> void:
	for k: Vector2i in _col_want.keys():
		if _kol_auf.has(k):
			if not WorkerThreadPool.is_task_completed(_kol_auf[k]): continue
			WorkerThreadPool.wait_for_task_completion(_kol_auf[k]); _kol_auf.erase(k); _col_want.erase(k); _col_place(k, null)
			for e: Array in _kol_stk[k]: _col_queue.append([e[0], e[1], _col[k]])
			_kol_stk.erase(k); return
		if ResourceLoader.load_threaded_get_status(_col_want[k]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		var r := ResourceLoader.load_threaded_get(_col_want[k]); var l := []; _kol_stk[k] = l
		if r == null: _kol_stk.erase(k); _col_want.erase(k); _col_place(k, null); return
		_kol_auf[k] = WorkerThreadPool.add_task(_zerteilen.bind(r.get_meta("formen"), l), false, "Bodenstuecke"); return
func _exit_tree() -> void:
	for id: int in _kol_auf.values(): WorkerThreadPool.wait_for_task_completion(id)
	_kol_auf.clear()
static func _zerteilen(formen: Dictionary, o: Array) -> void:
	for i: int in formen:
		if not formen[i] is ConcavePolygonShape3D: o.append([i, formen[i]]); continue
		var f: PackedVector3Array = formen[i].get_faces()
		if f.size() <= KOL_STUECK * 3: o.append([i, formen[i]]); continue
		var st := [f]; while not st.is_empty():
			var g: PackedVector3Array = st.pop_back()
			if g.size() <= KOL_STUECK * 3: var s := ConcavePolygonShape3D.new(); s.backface_collision = formen[i].backface_collision; s.set_faces(g); o.append([i, s]); continue
			var bb := AABB(g[0], Vector3.ZERO); for j in range(0, g.size(), 3): bb = bb.expand(g[j])
			var ax := 0 if bb.size.x > bb.size.z else 2; var mitte := PackedFloat32Array(); for j in range(0, g.size(), 3): mitte.append(g[j][ax] + g[j + 1][ax] + g[j + 2][ax])
			var so := mitte.duplicate(); so.sort(); var t := so[so.size() / 2]; var a := PackedVector3Array(); var b := PackedVector3Array()
			for j in mitte.size():
				if mitte[j] < t: a.append(g[j * 3]); a.append(g[j * 3 + 1]); a.append(g[j * 3 + 2])
				else: b.append(g[j * 3]); b.append(g[j * 3 + 1]); b.append(g[j * 3 + 2])
			if a.is_empty() or b.is_empty(): var s := ConcavePolygonShape3D.new(); s.backface_collision = formen[i].backface_collision; s.set_faces(g); o.append([i, s]); continue
			st.append(a); st.append(b)
var _col_keep := false
func _cells(p: Vector3, r: float) -> Array[Vector2i]:
	var o: Array[Vector2i] = []
	for z in range(maxi(0, int((p.z - r + 2048.0) / TS)), mini(NR - 1, int((p.z + r + 2048.0) / TS)) + 1):
		for x in range(maxi(0, int((p.x - r + 1536.0) / TS)), mini(NC - 1, int((p.x + r + 1536.0) / TS)) + 1): o.append(Vector2i(x, z))
	return o
func _col_path(k: Vector2i) -> String: return DIR + "c_%d_%d.res" % [k.x, k.y]
func _col_request(p: Vector3, r: float) -> void:
	for k in _cells(p, r): if not _col.has(k) and not _col_want.has(k): _col_want[k] = _col_path(k); ResourceLoader.load_threaded_request(_col_want[k], "", false, ResourceLoader.CACHE_MODE_IGNORE)
## Kollision um p sofort bereitstellen
func ensure_collision(p: Vector3, r := 60.0) -> void:
	if not _ok: return
	for k in _cells(p, r):
		if _col.has(k):
			if _col_queue.size() and _col_pending(k): for e in _col_queue.duplicate(): if e[2] == _col[k]: _col_queue.erase(e); _body(e[0], e[1], e[2])
			continue
		if _kol_auf.has(k):                   # wird gerade im Hintergrund geteilt: abwarten und ganz einsetzen
			WorkerThreadPool.wait_for_task_completion(_kol_auf[k]); _kol_auf.erase(k); _col_want.erase(k); _col_place(k, null); for e: Array in _kol_stk[k]: _body(e[0], e[1], _col[k])
			_kol_stk.erase(k)
		elif _col_want.has(k): _col_place(k, ResourceLoader.load_threaded_get(_col_want[k])); _col_want.erase(k)
		else: _col_place(k, ResourceLoader.load(_col_path(k), "", ResourceLoader.CACHE_MODE_IGNORE))
## Ganze Karte (Tests)
func load_all_collision() -> void: _col_keep = true; ensure_collision(Vector3.ZERO, 4000.0)
var _col_queue: Array = []
func _col_pending(k: Vector2i) -> bool: return _col_queue.any(func(e): return e[2] == _col[k])
func _col_place(k: Vector2i, r: Resource, later := false) -> void:
	var n := Node3D.new(); n.name = "Kol_%d_%d" % [k.x, k.y]; add_child(n); _col[k] = n
	if r: _add_shapes(r, n, later)
func _add_shapes(r: Resource, to: Node3D, later := false) -> void:
	var d: Dictionary = r.get_meta("formen")
	for i: int in d:
		if later: _col_queue.append([i, d[i], to])
		else: _body(i, d[i], to)
func _body(i: int, form: Shape3D, to: Node3D) -> void:
	var s := StaticBody3D.new(); s.collision_layer = 1; s.collision_mask = 0; s.set_meta("surface", NAMES[i]); s.physics_material_override = _pm(i); s.shape_owner_add_shape(s.create_shape_owner(s), form); to.add_child(s)          # Form ohne eigenen Knoten
func _pm(i: int) -> PhysicsMaterial:
	if not _phys_mat.has(i): var m := PhysicsMaterial.new(); m.friction = [.55, .95, .85, .9, .65, .6][i]; m.bounce = 0.0; _phys_mat[i] = m
	return _phys_mat[i]
## Unsichtbare Wand am Kartenrand
func _border() -> void:
	var s := StaticBody3D.new(); s.name = "Kartenrand"; s.collision_layer = 1; s.collision_mask = 0; s.set_meta("surface", "concrete"); add_child(s)
	for w in [[Vector3(-1537, 70, 0), Vector3(20, 400, 4096)], [Vector3(1537, 70, 0), Vector3(20, 400, 4096)], [Vector3(0, 70, -2049), Vector3(3072, 400, 20)], [Vector3(0, 70, 2049), Vector3(3072, 400, 20)]]: var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = w[1]; c.shape = b; c.position = w[0]; s.add_child(c)

# ---------------------------------------------------------------- Abfragen
func _load_fields() -> void:
	var r: Resource = load(DIR + "fields.res"); _base = (r.get_meta("hoehe") as PackedByteArray).decompress(1537 * 2049 * 2, FileAccess.COMPRESSION_ZSTD); _art = (r.get_meta("art") as PackedByteArray).decompress(3072 * 4096, FileAccess.COMPRESSION_ZSTD)
	_fine = r.get_meta("fein"); _deck = r.get_meta("deck"); _deck_r = r.get_meta("deck_lage")
func _tile(k: Vector2i) -> PackedByteArray:
	if _open.has(k): return _open[k]
	if not _fine.has(k): return PackedByteArray()
	var b := (_fine[k] as PackedByteArray).decompress(257 * 257 * 3, FileAccess.COMPRESSION_ZSTD); _open[k] = b; return b
func _deck_y(x: float, z: float) -> float:
	var i := int(x) - _deck_r.position.x if x >= 0.0 else -1; var j := int(floorf(z)) - _deck_r.position.y; var n := _deck_r.size.x
	if i < 0 or j < 0 or i >= n - 1 or j >= _deck_r.size.y - 1: return -INF
	var a := x - floorf(x); var b := z - floorf(z); var o := j * n + i; var q := [_deck[o], _deck[o + 1], _deck[o + n], _deck[o + n + 1]]
	for v: float in q: if v < -500.0: return -INF
	return lerpf(lerpf(q[0], q[1], a), lerpf(q[2], q[3], a), b)
func ground_y(x: float, z: float, y_hint := INF) -> float:
	if _base.is_empty(): return Geo.height(x, z)
	if x > 400.0 and x < 540.0 and z > -1760.0 and z < -1650.0: var d := _deck_y(x, z); if d > -INF and y_hint > d - 1.6: return d
	var fx := clampf((x + 1536.0) * .5, 0.0, 1535.999); var fz := clampf((z + 2048.0) * .5, 0.0, 2047.999); var i := int(fx); var j := int(fz); var a := fx - i; var b := fz - j; var o := (j * 1537 + i) * 2
	var y := lerpf(lerpf(_base.decode_s16(o), _base.decode_s16(o + 2), a), lerpf(_base.decode_s16(o + 3074), _base.decode_s16(o + 3076), a), b)
	var t := _tile(Vector2i(i >> 6, j >> 6))
	if t.size():
		fx = (fx - (i >> 6) * 64) * 4.0; fz = (fz - (j >> 6) * 64) * 4.0; i = int(fx); j = int(fz); a = fx - i; b = fz - j; o = (j * 257 + i) * 2
		y += lerpf(lerpf(t.decode_s16(o), t.decode_s16(o + 2), a), lerpf(t.decode_s16(o + 514), t.decode_s16(o + 516), a), b)
	return y * .005
func surface(x: float, z: float, y_hint := INF) -> String:
	if _art.is_empty(): return "grass"
	if x > 400.0 and x < 540.0 and z > -1760.0 and z < -1650.0: var d := _deck_y(x, z); if d > -INF and y_hint > d - 1.6: return "asphalt"
	var fx := clampf(x + 1536.0, 0.0, 3071.99); var fz := clampf(z + 2048.0, 0.0, 4095.99); var k := Vector2i(int(fx) >> 7, int(fz) >> 7); var t := _tile(k)
	if t.size(): return ARTEN[t[257 * 257 * 2 + int((fz - k.y * 128) * 2.0 + .5) * 257 + int((fx - k.x * 128) * 2.0 + .5)]]
	return ARTEN[_art[int(fz) * 3072 + int(fx)]]
func normal(x: float, z: float) -> Vector3: return Vector3(ground_y(x - .5, z) - ground_y(x + .5, z), 1.0, ground_y(x, z - .5) - ground_y(x, z + .5)).normalized()
func ortho() -> Texture2DArray: return _tex.get("ortho")
func tint() -> Texture2D: return _tex.get("tint")
func control() -> Texture2D: return _tex.get("ctrl")
func detail_color() -> Texture2DArray: return _tex.get("layers_a")
func detail_normal() -> Texture2DArray: return _tex.get("layers_n")
