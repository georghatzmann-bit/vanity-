extends Node3D
## KLEINKRAM: Laternen, Schilder, Zaeune, Tonnen, Moebel. Platzierung aus baked/props.bin (tools/bake_props.py), Modelle aus kleinkram.glb.
## Zeichnen: je Art und LOD ein MultiMesh, das beim Fahren aus 32-m-Zellen neu befuellt wird (wenige Zeichenaufrufe).
## Physik: feste Koerper und lose Teile nur in Spielernaehe. Schilder/Laternen/Zaeune brechen ab Mindesttempo.
## Oeffentlich: signal_state(idx, dir) 0 rot 1 rot-gelb 2 gruen 3 gelb · signals() · signal_near(pos, dir) · hit(pos, vel, radius) · lamp_positions() · ortstafeln
const DIR := "res://assets/models/kleinkram/"
const ROT := 0
const ROTGELB := 1
const GRUEN := 2
const GELB := 3
const PRESET := {niedrig = [.38, 4, 0, 26.0], mittel = [.8, 10, 0, 32.0], hoch = [1.0, 16, 2, 38.0], ultra = [1.45, 22, 4, 44.0]}  ## Sichtweite, Lichter, davon mit Schatten, Radius loser Teile
const Himmel := preload("res://scripts/world/sky.gd")
const KARG := [.38, .30, .24, .18]         ## Sichtweite auf "niedrig" je Sparschritt der Automatik (sky.gd karg())
const GROSS := 100.0                       ## auf "niedrig" werfen nur Teile ab dieser Schattenweite Schatten (Laternen, Masten, Buswartehaus), Schilder und Zaeune nicht
const LAMPEN_EBENE := 1 << 19
const STEIN := ["mauer_putz", "mauer_stein", "mauer_quader", "mauer_beton", "mauer_sockel", "gabione", "betonwand", "steinblock", "blumenkuebel", "stromkasten", "poller_alt", "wegkreuz", "grenzstein"]

class Art:
	var name := ""
	var i := 0
	var meta := {}
	var buf := PackedFloat32Array()      ## 16 Werte je Teil (3x4-Matrix zeilenweise + 4 Zusatzwerte)
	var ref := PackedFloat32Array()      ## Bezugspunkt x, z, gebackene Bodenhoehe, Gruppe
	var zellen := PackedInt32Array()     ## Zellnummer, Start, Anzahl
	var nach := {}                       ## Zellnummer -> Index in zellen
	var mesh: Array[Mesh] = []
	var mm: Array[RID] = []
	var inst: Array[RID] = []
	var mm2: Array[RID] = []             ## Stufe 0..2 noch einmal, verdeckt: wird neu gefuellt und zwei Bilder spaeter gegen das sichtbare Netz getauscht
	var inst2: Array[RID] = []
	var cap2: Array[int] = [0, 0, 0]
	var tausch := -1                     ## ab diesem Bild tauschen, -1 = nichts
	var voll: Array[bool] = [false, false, false]
	var cap: Array[int] = [0, 0, 0, 0]  ## 3 = nur Schatten: grobes Netz, und nur so weit, wie ein Schatten ueberhaupt zu sehen ist
	var r := [0.0, 0.0, 0.0, 0.0]
	var bei := Vector3.INF                 ## Kameraort beim letzten Fuellen
	var gerade := {}                     ## Zellen, deren Hoehe schon angepasst ist
	var lose := false
	var knick := false
	var brech := 0.0

var arten: Array[Art] = []
var art := {}
var ampeln: Array = []
var ortstafeln: Array = []
var _cell := 32.0
var _nx := 96
var _nz := 128
var _next := 0
var _dirty := {}
var _preset := "hoch"
var _mat := {}
var _nacht := 0.0
var _hour := 15.0
var _nass := 0.0
var _ground: Node = null
var _cam := Vector3.ZERO
var _cam_alt := Vector3(1e9, 0, 0)
var _boden_ok := false
var _gruppen := {}                        ## Gruppe -> PackedInt32Array [Art, Teil, ...] (nur knick)
# Lichter
var _lampen: Array = []                   ## [pos, art-index, teil, typ, dir]
var _lgrid := {}
var _licht: Array[Light3D] = []
var _licht_l: PackedInt32Array = []       ## Lampe je Licht (-1 frei)
var _licht_e: PackedFloat32Array = []
var _lt := 0.0
var _sprung := true                        ## Kamerasprung oder ploetzlich Nacht: Lichter ohne Ueberblenden setzen
var _nacht_alt := 0.0
var _mm_glow: MultiMesh
var _mm_vol: MultiMesh
var _glow: MultiMeshInstance3D
var _vol: MultiMeshInstance3D
# Physik
var _koerper := {}                        ## Zelle -> [StaticBody3D metall, StaticBody3D stein]
var _teile := {}                          ## Vector2i(art, teil) -> [body_rid, zelle, shape_idx ...]
var _formen := {}
var _lose := {}                           ## Vector2i(art, teil) -> RigidBody3D
var _lose_q: Array = []
var _lose_form := {}
var _kzelle := {}
var _pruefen := {}                        ## aufgewachte Teile, die sich noch nicht sichtbar bewegt haben
var _pt := 0.0
var _wracks: Array = []
var _latten: Array[RigidBody3D] = []
var _latte_i := 0
var _latte_mesh: Mesh
var _weg := {}                            ## umgefahrene Gruppen
var _amp_bits := PackedInt32Array()
var _amp_t := 0.0
var statistik := {}

func build(_world) -> void:
	if not FileAccess.file_exists("res://baked/props.bin"): push_warning("props.bin fehlt - tools/bake_props.py ausfuehren"); return
	var kopf: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://baked/props.json")); var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "kleinkram.json"))
	_cell = kopf.cell; _nx = int(kopf.nx); _nz = int(kopf.nz); ampeln = kopf.ampeln; ortstafeln = kopf.ort; _amp_bits.resize(maxi(32, ampeln.size() + 1)); _amp_bits.fill(-1)
	var f := FileAccess.open("res://baked/props.bin", FileAccess.READ); var n := int(kopf.n)
	var a := f.get_buffer(n * 64).to_float32_array(); var g := f.get_buffer(n * 16).to_float32_array(); var c := f.get_buffer(int(kopf.cells) * 12).to_int32_array()
	_materialien(); var sc: Node = load(DIR + "kleinkram.glb").instantiate(); var ms := {}
	for ch in sc.find_children("*", "MeshInstance3D", true, false): ms[str(ch.name)] = _bestuecken(ch.mesh)
	sc.free(); _latte_mesh = ms.get("zaunlatte_0"); await get_tree().process_frame
	for t in kopf.types:
		var h: Dictionary = kopf.types[t]; var o := Art.new(); o.name = t; o.i = arten.size(); o.meta = meta[t]; var s := int(h.o); var k := int(h.n)
		o.buf = a.slice(s * 16, (s + k) * 16); o.ref = g.slice(s * 4, (s + k) * 4); o.zellen = c.slice(int(h.c) * 3, (int(h.c) + int(h.cn)) * 3); o.lose = o.meta.art == "lose"; o.knick = o.meta.art == "knick"; o.brech = float(o.meta.get("brech", 0.0))
		for q in range(0, o.zellen.size(), 3): o.nach[o.zellen[q]] = q
		var sch := float(o.meta.get("schatten", 0))
		for l in 4:
			var netz: Mesh = ms.get("%s_%d" % [t, l]) if l < 3 else (o.mesh[2] if o.mesh[2] and not _durchsichtig(o.mesh[2]) else o.mesh[1])
			o.mesh.append(netz)
			for zwei in (2 if l < 3 else 1):
				var rid := RenderingServer.multimesh_create(); var ins := RenderingServer.instance_create2(rid, get_world_3d().scenario)
				if netz: RenderingServer.multimesh_set_mesh(rid, netz.get_rid())
				RenderingServer.instance_set_visible(ins, false); RenderingServer.instance_geometry_set_cast_shadows_setting(ins, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY if l == 3 else (RenderingServer.SHADOW_CASTING_SETTING_ON if l == 0 and sch > 0.0 else RenderingServer.SHADOW_CASTING_SETTING_OFF))
				if o.name.begins_with("lamp_"): RenderingServer.instance_set_layer_mask(ins, LAMPEN_EBENE)   # wirft im Laternenlicht selbst keinen Schatten
				if zwei: o.mm2.append(rid); o.inst2.append(ins)
				else: o.mm.append(rid); o.inst.append(ins)
		if o.knick:
			for q in k:
				var id := int(o.ref[q * 4 + 3])
				if not _gruppen.has(id): _gruppen[id] = PackedInt32Array()
				_gruppen[id].append(o.i); _gruppen[id].append(q)
		arten.append(o); art[t] = o
	_lampen_bauen(); _lichter_bauen()
	Events.time_changed.connect(_zeit); Events.weather_changed.connect(_wetter); Events.graphics_changed.connect(_grafik)
	add_to_group("spart"); _grafik(str(Game.settings.get("preset", "hoch"))); _zeit(_hour)
	var ca := get_viewport().get_camera_3d(); _cam = ca.global_position if ca else Vector3.ZERO

func _exit_tree() -> void:
	for o in arten:
		for x in o.inst + o.inst2: RenderingServer.free_rid(x)
		for x in o.mm + o.mm2: RenderingServer.free_rid(x)
	for x in _formen.values(): PhysicsServer3D.free_rid(x)
	arten.clear(); _formen.clear()

func _materialien() -> void:
	for k in ["pbr", "schild", "netz", "glas"]:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/prop_%s.gdshader" % k); _mat[k] = m
	_mat.namen = _mat.schild.duplicate()
	for k in ["alb", "nor", "orm"]: _mat.pbr.set_shader_parameter("tex_" + k, load(DIR + "prop_%s.jpg" % k))
	_mat.schild.set_shader_parameter("atlas", load(DIR + "schilder.png")); _mat.namen.set_shader_parameter("atlas", load(DIR + "namen.png")); _mat.netz.set_shader_parameter("tex_netz", load(DIR + "prop_netz.png"))
func _bestuecken(m: Mesh) -> Mesh:
	for s in m.get_surface_count():
		var n := m.surface_get_material(s).resource_name if m.surface_get_material(s) else "main"
		m.surface_set_material(s, _mat[{main = "pbr", schild = "schild", namen = "namen", netz = "netz", glas = "glas"}.get(n, "pbr")])
	return m
## Ueberblendete Netze werfen keinen Schatten: Dann nimmt der Schatten das Modell eine Stufe naeher
func _durchsichtig(m: Mesh) -> bool: return range(m.get_surface_count()).any(func(s: int) -> bool: return m.surface_get_material(s) == _mat.netz)
func _param(n: String, v: Variant) -> void:
	for k in ["pbr", "schild", "namen"]: _mat[k].set_shader_parameter(n, v)

# ------------------------------------------------------------------ Zeichnen
func stream(cam: Vector3) -> void:
	if arten.is_empty(): return
	_cam = cam; var dt := get_process_delta_time()
	if _ground == null and Game.world and Game.world.get("sys") is Dictionary: _ground = Game.world.sys.get("ground"); _boden_ok = _ground != null and _ground.has_method("ground_y")
	if cam.distance_to(_cam_alt) > 25.0: _sprung = true
	if cam.distance_to(_cam_alt) > 60.0:
		for o in arten: _fuellen(o, true)                                # Start, Teleport
		_cam_alt = cam; _physik_zellen(99)
	else:
		var weg := cam.distance_to(_cam_alt); _cam_alt = cam
		for i in range(_wartet.size() - 1, -1, -1): if _tauschen(_wartet[i]): _wartet.remove_at(i)
		for k: int in _dirty: _fuellen(arten[k], true)
		for k in clampi(ceili(arten.size() * weg / 11.0), 2, 8):          # reihum: nach 11 m Fahrt ist jede Art wieder neu gefuellt, auch bei 100 km/h und 30 Bildern (sonst ploppen Zaeune halb gewachsen auf). Steht die Kamera, gibt es nichts zu tun
			_next = (_next + 1) % arten.size(); var o := arten[_next]
			if o.tausch < 0 and o.bei.distance_squared_to(cam) > .6: _fuellen(o)
	_bewegte()
	_dirty.clear(); _wrack_schritt(dt); _licht_schritt(dt); _ampel_schritt(dt); _scheinwerfer()
	_pt -= dt
	if _pt <= 0.0: _pt = .12; if _pz_offen or _mitte().distance_squared_to(_pz_bei) > 1.0: _physik_zellen(1)

## gleich = true: sofort zeigen (Start, Sprung, ein Teil wurde umgefahren). Sonst wird ein verdecktes Netz gefuellt und zwei Bilder spaeter gezeigt: Auf Platz i steht nach dem
## Fuellen ein anderes Teil, das hielten Kantenglaettung (FSR) und Bewegungsunschaerfe fuer eine Bewegung quer durchs Bild und verwischten stehende Zaeune und Schilder.
var _wartet: Array[Art] = []
func _fuellen(o: Art, gleich := false) -> void:
	o.bei = _cam
	var b0 := PackedFloat32Array(); var b1 := PackedFloat32Array(); var b2 := PackedFloat32Array(); var bs := PackedFloat32Array(); var rs: float = o.r[3]; var r0: float = o.r[0]; var r1: float = o.r[1]; var r2: float = o.r[2]; var cx := _cam.x + _nx * _cell * .5; var cz := _cam.z + _nz * _cell * .5
	for q in range(0, o.zellen.size(), 3):
		var k := o.zellen[q]; var x := (k % _nx) * _cell; var z := (k / _nx) * _cell; var dx := maxf(maxf(x - cx, cx - x - _cell), 0.0); var dz := maxf(maxf(z - cz, cz - z - _cell), 0.0); var d2 := dx * dx + dz * dz
		if d2 > r2 * r2: continue
		if _boden_ok and d2 < 32400.0 and not o.gerade.has(k): _boden(o, q)
		var s := o.zellen[q + 1] * 16; var e := s + o.zellen[q + 2] * 16
		if d2 > r1 * r1:
			b2.append_array(o.buf.slice(s, e))
			if d2 < rs * rs: bs.append_array(o.buf.slice(s, e))
		elif d2 > r0 * r0 and Vector2(dx + _cell, dz + _cell).length() < r1:
			b1.append_array(o.buf.slice(s, e))
			if d2 < rs * rs: bs.append_array(o.buf.slice(s, e))
		else:
			for p in range(s, e, 16):
				var ax := o.buf[p + 3] - _cam.x; var az := o.buf[p + 11] - _cam.z; var a2 := ax * ax + az * az
				if a2 >= r0 * r0 and a2 < rs * rs: bs.append_array(o.buf.slice(p, p + 16))
				if a2 < r0 * r0: b0.append_array(o.buf.slice(p, p + 16))
				elif a2 < r1 * r1: b1.append_array(o.buf.slice(p, p + 16))
				else: b2.append_array(o.buf.slice(p, p + 16))
	_setzen(o, 3, bs); var b := [b0, b1, b2]
	if gleich:
		o.tausch = -1; for l in 3: _setzen(o, l, b[l])
		return
	for l in 3: _drehen(o, l); _setzen(o, l, b[l], false); _drehen(o, l)
	o.tausch = Engine.get_frames_drawn() + 2; _wartet.append(o)
func _drehen(o: Art, l: int) -> void:
	var m := o.mm[l]; o.mm[l] = o.mm2[l]; o.mm2[l] = m; var i := o.inst[l]; o.inst[l] = o.inst2[l]; o.inst2[l] = i; var c := o.cap[l]; o.cap[l] = o.cap2[l]; o.cap2[l] = c
func _tauschen(o: Art) -> bool:
	if o.tausch < 0: return true                                          # inzwischen sofort gefuellt
	if Engine.get_frames_drawn() < o.tausch: return false
	for l in 3: _drehen(o, l); RenderingServer.instance_set_visible(o.inst[l], o.voll[l]); RenderingServer.instance_set_visible(o.inst2[l], false)
	o.tausch = -1; return true
func _setzen(o: Art, l: int, b: PackedFloat32Array, zeigen := true) -> void:
	var n := b.size() / 16
	if l < 3: o.voll[l] = n > 0 and o.mesh[l] != null
	if n == 0 or o.mesh[l] == null: RenderingServer.instance_set_visible(o.inst[l], false); return
	if n > o.cap[l]:
		o.cap[l] = maxi(8, n + n / 3); RenderingServer.multimesh_allocate_data(o.mm[l], o.cap[l], RenderingServer.MULTIMESH_TRANSFORM_3D, false, true); RenderingServer.multimesh_set_mesh(o.mm[l], o.mesh[l].get_rid())
	b.resize(o.cap[l] * 16); RenderingServer.multimesh_set_buffer(o.mm[l], b); RenderingServer.multimesh_set_visible_instances(o.mm[l], n)
	var r := float(o.r[l]) + 60.0; RenderingServer.multimesh_set_custom_aabb(o.mm[l], AABB(Vector3(_cam.x - r, -60, _cam.z - r), Vector3(r * 2, 260, r * 2))); RenderingServer.instance_set_visible(o.inst[l], zeigen)
func _boden(o: Art, q: int) -> void:
	o.gerade[o.zellen[q]] = true
	for t in range(o.zellen[q + 1], o.zellen[q + 1] + o.zellen[q + 2]):
		var y: float = _ground.ground_y(o.ref[t * 4], o.ref[t * 4 + 1], o.ref[t * 4 + 2] + .5)
		if is_finite(y) and absf(y - o.ref[t * 4 + 2]) < 3.0: o.buf[t * 16 + 7] += y - o.ref[t * 4 + 2]; o.ref[t * 4 + 2] = y

static func _xf(b: PackedFloat32Array, t: int) -> Transform3D:
	var p := t * 16
	return Transform3D(Vector3(b[p], b[p + 4], b[p + 8]), Vector3(b[p + 1], b[p + 5], b[p + 9]), Vector3(b[p + 2], b[p + 6], b[p + 10]), Vector3(b[p + 3], b[p + 7], b[p + 11]))
func _xf_set(o: Art, t: int, x: Transform3D) -> void:
	var p := t * 16; var b := x.basis
	o.buf[p] = b.x.x; o.buf[p + 1] = b.y.x; o.buf[p + 2] = b.z.x; o.buf[p + 3] = x.origin.x; o.buf[p + 4] = b.x.y; o.buf[p + 5] = b.y.y; o.buf[p + 6] = b.z.y; o.buf[p + 7] = x.origin.y; o.buf[p + 8] = b.x.z; o.buf[p + 9] = b.y.z; o.buf[p + 10] = b.z.z; o.buf[p + 11] = x.origin.z
	_dirty[o.i] = true
func _verstecken(o: Art, t: int) -> void:
	var x := _xf(o.buf, t); _xf_set(o, t, Transform3D(Basis.from_scale(Vector3.ONE * .0001), x.origin - Vector3(0, 2, 0)))

func _grafik(p: String) -> void:
	_preset = p if PRESET.has(p) else "hoch"; var f: float = PRESET[_preset][0]; var tief := _preset == "niedrig"; if tief: f = KARG[clampi(Himmel.karg(), 0, KARG.size() - 1)]
	for o in arten:
		var sch := float(o.meta.get("schatten", 0)); if tief and sch < GROSS: sch = 0.0
		var l: Array = o.meta.lod; o.r = [float(l[0]) * lerpf(1.0, f, .7), float(l[1]) * f, float(l[2]) * f, sch * f]
		for q: RID in [o.inst[0], o.inst2[0]]: RenderingServer.instance_geometry_set_cast_shadows_setting(q, RenderingServer.SHADOW_CASTING_SETTING_ON if sch > 0.0 else RenderingServer.SHADOW_CASTING_SETTING_OFF)
		if o.name.begins_with("lamp_"): o.r[2] = maxf(o.r[2], 700.0 * f if tief else 500.0)
		# Am Rand der Sichtweite waechst das Teil auf den letzten 30 m aus dem Boden, statt zellenweise (32 m) auf einen Schlag dazustehen. 12 m Luft: so weit faehrt man, bis die Art wieder neu gefuellt ist
		var weich: bool = o.r[2] - o.r[1] > 60.0
		if weich: o.r[2] += 15.0
		for q: RID in [o.inst[2], o.inst2[2]]: RenderingServer.instance_geometry_set_shader_parameter(q, "weit", o.r[2] - 12.0 if weich else 0.0)
	_cam_alt = Vector3(1e9, 0, 0); _lichter_bauen()
	if _vol: _vol.visible = _preset != "niedrig" and _nacht > .01; _vol.material_override.set_shader_parameter("fern", {mittel = 240.0, hoch = 380.0, ultra = 560.0}.get(_preset, 240.0))
func sparen() -> void: if _preset == "niedrig": _grafik(_preset)
func _wetter(k: String) -> void: _nass = {regen = 1.0, gewitter = 1.0, nebel = .25}.get(k, 0.0); _param("naesse", _nass); _mat.netz.set_shader_parameter("naesse", _nass); _zeit(_hour)
func _zeit(h: float) -> void:
	_hour = fposmod(h, 24.0); var n := maxf(1.0 - smoothstep(5.6, 6.6, _hour), smoothstep(19.4, 20.3, _hour)); _nacht = maxf(n, .75 if _nass >= 1.0 and (_hour < 8.5 or _hour > 17.0) else 0.0); _param("nacht", _nacht)
	if _glow: _glow.material_override.set_shader_parameter("nacht", _nacht); _vol.material_override.set_shader_parameter("nacht", _nacht); _glow.visible = _nacht > .01; _vol.visible = _nacht > .01 and _preset != "niedrig"

# ------------------------------------------------------------------ Licht
func _lampen_bauen() -> void:
	for o in arten:
		var l = o.meta.get("licht")
		if not l is Array: continue
		for t in o.buf.size() / 16:
			var x := _xf(o.buf, t); var p := x * Vector3(float(l[0]), float(l[2]), -float(l[1])); var c := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
			if not _lgrid.has(c): _lgrid[c] = PackedInt32Array()
			_lgrid[c].append(_lampen.size()); _lampen.append([p, o.i, t, str(l[3]), -x.basis.z.normalized()])
	_mm_glow = MultiMesh.new(); _mm_vol = MultiMesh.new(); var q := QuadMesh.new(); q.size = Vector2(2, 2); var bx := BoxMesh.new(); bx.size = Vector3(1, 1, 1)
	for m in [_mm_glow, _mm_vol]: m.transform_format = MultiMesh.TRANSFORM_3D; m.use_custom_data = true
	_mm_glow.mesh = q; _mm_vol.mesh = bx; _mm_glow.instance_count = _lampen.size(); _mm_vol.instance_count = _lampen.size()
	for i in _lampen.size():
		var L: Array = _lampen[i]; var fa := _farbe(L[3], L[1]); var r := _reichweite(L[3]); _mm_glow.set_instance_transform(i, Transform3D(Basis(), L[0])); _mm_glow.set_instance_custom_data(i, Color(fa.r, fa.g, fa.b, 1))
		var hh := 26.0 if L[3] == "flut" else (15.0 if L[3] == "spot" else 9.5); _mm_vol.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(r * 1.7, hh, r * 1.7)), L[0] + Vector3(0, .5 - hh * .5, 0))); _mm_vol.set_instance_custom_data(i, Color(fa.r, fa.g, fa.b, r))
	_glow = MultiMeshInstance3D.new(); _glow.multimesh = _mm_glow; _vol = MultiMeshInstance3D.new(); _vol.multimesh = _mm_vol
	for a in [[_glow, "glow"], [_vol, "licht"]]:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/prop_%s.gdshader" % a[1]); a[0].material_override = m; a[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; a[0].physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(a[0])
	_vol.material_override.render_priority = -10
func _farbe(typ: String, ai: int) -> Color:
	if arten[ai].name.contains("altstadt") or arten[ai].name.contains("wand"): return Color(1.0, .72, .42)
	return Color(1.0, .97, .92) if typ == "flut" else Color(1.0, .87, .70)
func _lichter_bauen() -> void:
	for i in _licht.size(): _licht[i].queue_free(); _kegel(_licht_l[i] if _licht_l[i] >= 0 else -2 - _licht_l[i], 1.0)
	_sprung = true; _licht.clear(); _licht_l.clear(); _licht_e.clear(); var n: int = PRESET[_preset][1]
	for i in n:
		var s := SpotLight3D.new(); s.rotation.x = -PI / 2; s.spot_range = 18; s.spot_angle = 74; s.spot_angle_attenuation = 7.0; s.spot_attenuation = .25; s.light_energy = 0; s.light_specular = .6; s.light_size = .12; s.shadow_enabled = false; s.shadow_caster_mask = 0xFFFFFFFF & ~LAMPEN_EBENE; s.shadow_bias = .06; s.visible = false; s.light_volumetric_fog_energy = 1.4
		s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(s); _licht.append(s); _licht_l.append(-1); _licht_e.append(0.0)      # ohne Zwischenbilder, sonst fliegt das Licht beim Umsetzen von Laterne zu Laterne
func _licht_schritt(dt: float) -> void:
	if _licht.is_empty(): return
	if _nacht > .01 and _nacht_alt <= .01: _sprung = true
	_nacht_alt = _nacht; _lt -= dt
	var sprung := _sprung and _nacht > .01
	if sprung:                                                            # sonst leuchten Ersatzkegel und spaete Lichter rund 1 s lang doppelt
		_sprung = false; _lt = 0.0
		for i in _licht.size(): _kegel(_licht_l[i] if _licht_l[i] >= 0 else -2 - _licht_l[i], 1.0); _licht_l[i] = -1; _licht_e[i] = 0.0; _licht[i].visible = false
	if _lt <= 0.0 and _nacht > .01:
		_lt = .25; var ca := get_viewport().get_camera_3d(); var z := _cam + (-ca.global_basis.z * 13.0 if ca else Vector3.ZERO); var c := Vector2i(floori(z.x / 64.0), floori(z.z / 64.0)); var nah: Array = []
		for j in range(-1, 2):
			for i in range(-1, 2):
				for k in _lgrid.get(c + Vector2i(i, j), PackedInt32Array()): if _lampen[k] != null: nah.append([_lampen[k][0].distance_squared_to(z), k])
		nah.sort(); nah.resize(mini(nah.size(), _licht.size())); var soll := {}
		for e in nah: soll[e[1]] = true
		var frei: Array = []
		for i in _licht.size():
			if soll.has(_licht_l[i]): soll.erase(_licht_l[i])
			else: frei.append(i)
		for k in soll:
			for j in frei.size():
				if _licht_e[frei[j]] < .02: _licht_an(frei[j], k); frei.remove_at(j); break
		for i in frei: if _licht_l[i] >= 0: _licht_l[i] = -2 - _licht_l[i] if _licht_l[i] >= 0 else _licht_l[i]
		var sch: int = PRESET[_preset][2]; var rang := 0
		for e in nah: var li := _licht_l.find(e[1]); if li >= 0: _licht[li].shadow_enabled = rang < sch; rang += 1
	if sprung:
		for i in _licht.size(): if _licht_l[i] >= 0: _licht_e[i] = 1.0; _kegel(_licht_l[i], 0.0)
	for i in _licht.size():
		var an := _licht_l[i] >= 0 and _nacht > .01; var ev := _licht_e[i]; _licht_e[i] = move_toward(ev, 1.0 if an else 0.0, dt * 3.0); var l := _licht[i]
		if ev != _licht_e[i]: _kegel(_licht_l[i] if _licht_l[i] >= 0 else -2 - _licht_l[i], 1.0 - _licht_e[i])
		if _licht_e[i] <= 0.0: l.visible = false; continue
		l.visible = true; l.light_energy = float(l.get_meta("e", 6.0)) * _licht_e[i] * _nacht
## Ferner Lichtkegel einer Laterne: blendet aus, solange dort ein echtes Licht steht
func _kegel(k: int, a: float) -> void:
	if k < 0 or k >= _lampen.size() or _lampen[k] == null: return
	var L: Array = _lampen[k]; var fa := _farbe(L[3], L[1]) * a; _mm_vol.set_instance_custom_data(k, Color(fa.r, fa.g, fa.b, _reichweite(L[3])))
func _reichweite(typ: String) -> float: return 44.0 if typ == "flut" else (30.0 if typ == "spot" else 23.0)
func _licht_an(i: int, k: int) -> void:   # Quelle etwas ueber der Leuchte: gleichmaessigere Ausleuchtung, wie mit LED-Optik
	var L: Array = _lampen[k]; var s := _licht[i] as SpotLight3D; _licht_l[i] = k; s.position = L[0] + Vector3(0, {spot = 1.0, flut = 0.0}.get(L[3], 1.6), 0); s.light_color = _farbe(L[3], L[1]); s.rotation = Vector3(-PI / 2, 0, 0)
	match L[3]:
		"spot": s.spot_range = 34.0; s.spot_angle = 74.0; s.set_meta("e", 10.0); s.look_at(s.position + Vector3(0, -1, 0) + (L[4] as Vector3) * .16, L[4])
		"flut": s.spot_range = 48.0; s.spot_angle = 60.0; s.set_meta("e", 14.0); s.look_at(s.position + Vector3(0, -1, 0) + (L[4] as Vector3) * .9, Vector3.UP)
		_: s.spot_range = 29.0; s.spot_angle = 79.0; s.set_meta("e", 11.0)
func lamp_positions() -> PackedVector3Array:
	var o := PackedVector3Array()
	for l in _lampen: if l != null: o.append(l[0])
	return o
func _scheinwerfer() -> void:
	var p := Game.player; var an := 0.0
	if p and is_instance_valid(p) and p.get("st") != null:
		var st = p.st; an = 1.0 if st.headlight else 0.0
		if an == 0.0 and _sw_alt == 0.0: return
		var x: Transform3D = st.transform; _param("scheinwerfer_pos", x * Vector3(0, .85, -.6)); _param("scheinwerfer_dir", (-x.basis.z).rotated(x.basis.y.normalized(), -float(st.steer) * .8).normalized())
	var kraft := an * (.35 + .65 * _nacht)
	if kraft != _sw_alt: _sw_alt = kraft; _param("scheinwerfer", kraft)
var _sw_alt := -1.0

# ------------------------------------------------------------------ Ampeln
## Zustand der Ampel idx fuer Fahrtrichtung dir (Vector2 oder Vector3); andere Richtungen sehen immer Gruen.
func signal_state(idx: int, dir: Variant = null) -> int:
	if idx < 0 or idx >= ampeln.size(): return GRUEN
	var a: Dictionary = ampeln[idx]
	if dir != null:
		var d := Vector2(dir.x, dir.z) if dir is Vector3 else dir as Vector2
		if d.length_squared() > .001 and d.normalized().dot(Vector2(a.d[0], a.d[1])) < .3: return GRUEN
	var g := int(a.g)
	if g == 2: var t2 := fposmod(_amp_t, 11.0); return GRUEN if t2 < 5.0 else (GELB if t2 < 6.5 else (ROT if t2 < 10.2 else ROTGELB))
	var t := fposmod(_amp_t + float(a.get("k", 0)) * 21.0, 62.0)
	if g == 3: return GRUEN if t < 45.0 else (GELB if t < 48.0 else (ROT if t < 61.0 else ROTGELB))   # Fussgaengerampel: Strasse hat meist Gruen
	if g == 0: return GRUEN if t < 31.0 else (GELB if t < 34.0 else (ROT if t < 61.0 else ROTGELB))
	return ROT if t < 36.0 else (ROTGELB if t < 37.0 else (GRUEN if t < 55.0 else (GELB if t < 58.0 else ROT)))
func signals() -> Array:
	var o: Array = []
	for a in ampeln: o.append({idx = int(a.i), pos = Vector2(a.p[0], a.p[1]), dir = Vector2(a.d[0], a.d[1])})
	return o
## Naechste Ampel voraus: {idx, dist, state} oder {}
func signal_near(pos: Vector3, dir: Vector3, max_d := 45.0) -> Dictionary:
	var best := {}; var bd := max_d; var d := Vector2(dir.x, dir.z).normalized(); var p := Vector2(pos.x, pos.z)
	for i in ampeln.size():
		var q := Vector2(ampeln[i].p[0], ampeln[i].p[1]) - p; var l := q.dot(d)
		if l > -1.0 and l < bd and absf(q.cross(d)) < 6.0 and d.dot(Vector2(ampeln[i].d[0], ampeln[i].d[1])) > .3: bd = l; best = {idx = i, dist = l, state = signal_state(i)}
	return best
var _amp_pruef := 0.0
func _ampel_schritt(dt: float) -> void:
	_amp_t += dt; _amp_pruef -= dt
	if _amp_pruef > 0.0: return
	_amp_pruef = .1
	if not art.has("ampelkopf"): return
	var o: Art = art.ampelkopf
	for t in o.buf.size() / 16:
		var i := int(o.buf[t * 16 + 13]); var b: int = [1, 3, 4, 2][signal_state(i)]
		if int(o.buf[t * 16 + 12]) != b: o.buf[t * 16 + 12] = float(b); _dirty[o.i] = true
	var fu: Art = art.get("fussampel")
	if fu:
		for t in fu.buf.size() / 16:
			var b2 := 4 if signal_state(int(fu.buf[t * 16 + 13])) == ROT else 1
			if int(fu.buf[t * 16 + 12]) != b2: fu.buf[t * 16 + 12] = float(b2); _dirty[fu.i] = true

# ------------------------------------------------------------------ Physik
func _mitte() -> Vector3: var p := Game.ich(); return p.global_position if p and is_instance_valid(p) and p.is_inside_tree() else _cam
func _physik_zellen(neu: int) -> void:
	if not Game.player or not is_instance_valid(Game.player): return
	var p := _mitte(); var soll := {}; var cx := floori((p.x + _nx * _cell * .5) / _cell); var cz := floori((p.z + _nz * _cell * .5) / _cell)
	for j in range(-2, 3):
		for i in range(-2, 3):
			var x := (cx + i) * _cell - _nx * _cell * .5; var z := (cz + j) * _cell - _nz * _cell * .5; var d := Vector2(maxf(maxf(x - p.x, p.x - x - _cell), 0), maxf(maxf(z - p.z, p.z - z - _cell), 0)).length()
			if d < 46.0 and cx + i >= 0 and cx + i < _nx and cz + j >= 0 and cz + j < _nz: soll[(cz + j) * _nx + cx + i] = d
	for k in _koerper.keys():
		if not soll.has(k):
			for b in _koerper[k]: if b: b.queue_free()
			_koerper.erase(k)
			for t in _teile.keys(): if _teile[t][1] == k: _teile.erase(t)
	_pz_bei = p; _pz_offen = false; var keys := soll.keys(); keys.sort_custom(func(a, b): return soll[a] < soll[b])
	for k in keys:
		if _koerper.has(k): continue
		_zelle_fest(k); neu -= 1
		if neu <= 0: _pz_offen = true; break
	if neu > 0: _lose_pflegen(p)          # nicht im selben Bild wie eine neue Zelle
var _pz_bei := Vector3.INF
var _pz_offen := false
func _zelle_fest(k: int) -> void:
	var b: Array = [null, null]
	for o in arten:
		if o.lose or not o.nach.has(k) or (o.meta.col as Array).is_empty(): continue
		var q: int = o.nach[k]
		if _boden_ok and not o.gerade.has(k): _boden(o, q)
		var w := 1 if o.name in STEIN else 0
		for t in range(o.zellen[q + 1], o.zellen[q + 1] + o.zellen[q + 2]):
			if _weg.has(int(o.ref[t * 4 + 3])): continue
			if b[w] == null: var s := StaticBody3D.new(); s.collision_layer = 2; s.collision_mask = 0; s.set_meta("surface", ["metal", "concrete"][w]); b[w] = s
			var x := _xf(o.buf, t); var s3 := x.basis.get_scale(); var bas := Basis(x.basis.x.normalized(), Vector3.UP, Vector3.ZERO); bas.z = bas.x.cross(Vector3.UP).normalized(); bas.y = bas.z.cross(bas.x).normalized(); var rid := (b[w] as StaticBody3D).get_rid()
			for c in o.meta.col:
				var sh := _form(c, s3); var m := Vector3(float(c[1]) * s3.x, float(c[3]) * s3.y, -float(c[2]) * s3.z); var tk := Vector2i(o.i, t)
				if not _teile.has(tk): _teile[tk] = [rid, k]
				_teile[tk].append(PhysicsServer3D.body_get_shape_count(rid)); PhysicsServer3D.body_add_shape(rid, sh, Transform3D(bas, x.origin + bas * m))
	for s: StaticBody3D in b: if s: add_child(s)          # erst mit allen Formen in die Welt: sonst baut Jolt den Koerper bei jeder Form neu
	_koerper[k] = b
func _form(c: Array, s: Vector3) -> RID:
	var key := "%s %.2f %.2f %.2f" % [c[0], float(c[4]) * s.x, float(c[5]) * s.y if c[0] == "c" else float(c[6]) * s.y, 0.0 if c[0] == "c" else float(c[5]) * s.z]
	if _formen.has(key): return _formen[key]
	var r: RID
	if c[0] == "c": r = PhysicsServer3D.cylinder_shape_create(); PhysicsServer3D.shape_set_data(r, {radius = maxf(float(c[4]) * s.x, .03), height = maxf(float(c[5]) * s.y, .1)})
	else: r = PhysicsServer3D.box_shape_create(); PhysicsServer3D.shape_set_data(r, Vector3(maxf(float(c[4]) * s.x, .06), maxf(float(c[6]) * s.y, .06), maxf(float(c[5]) * s.z, .06)) * .5)
	_formen[key] = r; return r

# lose Teile: schlafende RigidBodies in Spielernaehe; das Bild bleibt im MultiMesh, bis sie angestossen werden
func _lose_pflegen(p: Vector3) -> void:
	var r: float = PRESET[_preset][3]
	for key in _lose.keys():
		var b: RigidBody3D = _lose[key]; var d := b.global_position.distance_to(p)
		if d > r + 12.0 or b.global_position.y < float(arten[key.x].ref[key.y * 4 + 2]) - 4.0: _lose_ablegen(key, b)
	if _lose.size() > 110: return
	var cx := floori((p.x + _nx * _cell * .5) / _cell); var cz := floori((p.z + _nz * _cell * .5) / _cell); var neu := 0
	for o in arten:
		if not o.lose: continue
		for j in range(-1, 2):
			for i in range(-1, 2):
				var q: int = o.nach.get((cz + j) * _nx + cx + i, -1)
				if q < 0: continue
				for t in range(o.zellen[q + 1], o.zellen[q + 1] + o.zellen[q + 2]):
					var dx := o.buf[t * 16 + 3] - p.x; var dz := o.buf[t * 16 + 11] - p.z
					if dx * dx + dz * dz > r * r or _lose.has(Vector2i(o.i, t)): continue
					_lose_holen(o, t); neu += 1
					if neu > 4: _pz_offen = true; return
func _lose_holen(o: Art, t: int) -> void:
	var b := RigidBody3D.new(); var x := _xf(o.buf, t); var s := x.basis.get_scale(); b.mass = float(o.meta.masse); b.collision_layer = 4; b.collision_mask = 1 | 2 | 4 | 8 | 16; b.transform = Transform3D(x.basis.orthonormalized(), x.origin + Vector3(0, .006, 0)); b.sleeping = true; b.linear_damp = .15; b.angular_damp = .6; b.continuous_cd = false
	var m := PhysicsMaterial.new() if not _lose_form.has("m") else _lose_form.m as PhysicsMaterial; m.friction = .62; m.bounce = .12; _lose_form.m = m; b.physics_material_override = m; b.set_meta("surface", "metal"); b.set_meta("prop", o.name)
	for c in o.meta.col:
		var k := "%s%s" % [o.name, str(c)]
		if not _lose_form.has(k):
			var sh: Shape3D
			if c[0] == "c": sh = CylinderShape3D.new(); sh.radius = float(c[4]); sh.height = float(c[5])
			elif o.name.ends_with("ballen"): sh = CylinderShape3D.new(); sh.radius = float(c[5]) * .5; sh.height = float(c[4])
			else: sh = BoxShape3D.new(); sh.size = Vector3(float(c[4]), float(c[6]), float(c[5]))
			_lose_form[k] = sh
		var cs := CollisionShape3D.new(); cs.shape = _lose_form[k]; cs.position = Vector3(float(c[1]), float(c[3]), -float(c[2])) * s
		if o.name.ends_with("ballen"): cs.rotation.z = PI / 2
		b.add_child(cs)
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; b.freeze = true; add_child(b); b.set_meta("wer", Vector2i(o.i, t)); _lose[Vector2i(o.i, t)] = b
## Teile dicht am Fahrer freigeben (vorher stehen sie fest und kosten nichts)
func _loesen(p: Vector3, r: float) -> void:
	var r2 := r * r
	for b: RigidBody3D in _lose.values():
		if b.freeze and b.global_position.distance_squared_to(p) < r2: _frei(b)
func _frei(b: RigidBody3D) -> void:
	b.freeze = false; b.sleeping = false; _pruefen[b] = b.get_meta("wer")
	for c: RigidBody3D in _lose.values(): if c.freeze and c.global_position.distance_squared_to(b.global_position) < 1.7: _frei(c)
func _bewegte() -> void:
	for b in _pruefen.keys():
		if not is_instance_valid(b) or b.has_meta("bild"): _pruefen.erase(b); continue
		var w: Vector2i = _pruefen[b]; var o := arten[w.x]; var t := w.y
		if b.sleeping: b.freeze = true; _pruefen.erase(b); continue
		if b.linear_velocity.length_squared() > .09 or b.global_position.distance_squared_to(Vector3(o.buf[t * 16 + 3], o.buf[t * 16 + 7], o.buf[t * 16 + 11])) > .0016: _pruefen.erase(b); _bild(b, o, t); _verstecken(o, t)
func _bild(n: Node3D, o: Art, t: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = o.mesh[0]; var p := t * 16; mi.set_instance_shader_parameter("einzel", Vector4(o.buf[p + 12], o.buf[p + 13], o.buf[p + 14], o.buf[p + 15])); mi.scale = _xf(o.buf, t).basis.get_scale(); n.add_child(mi); n.set_meta("bild", mi); return mi
func _lose_ablegen(key: Vector2i, b: RigidBody3D) -> void:
	var o := arten[key.x]
	if b.has_meta("bild"):
		var gy: float = o.ref[key.y * 4 + 2]; var s: Vector3 = (b.get_meta("bild") as MeshInstance3D).scale; var x := b.global_transform
		if x.origin.y < gy - 4.0: x.origin.y = Geo.height(x.origin.x, x.origin.z)
		_xf_set(o, key.y, Transform3D(x.basis.orthonormalized() * Basis.from_scale(s), x.origin))
	b.queue_free(); _lose.erase(key)

# Knicken: vor dem Aufprall pruefen, ob das Teil dem Tempo standhaelt
func _physics_process(dt: float) -> void:
	var pl := Game.ich()
	if arten.is_empty() or not pl or not is_instance_valid(pl) or pl.get("st") == null: return
	var v: Vector3 = pl.st.velocity
	_loes_t -= dt; var o := pl.global_position
	if _loes_t <= 0.0: _loes_t = .03; _loesen(o + v * .075, 2.4 + v.length() * .075)          # 30-mal je Sekunde, dafuer etwas weiter voraus
	if v.length_squared() < 9.0: return
	var verl := _treffen(pl.global_position + Vector3(0, .5, 0), v, .42, dt)
	if verl > 0.0 and pl.has_method("add_impulse"): pl.add_impulse(-v * verl)
## Alles umfahren, was bei pos/vel getroffen wird. Liefert den Tempoverlust (0..1).
func hit(pos: Vector3, vel: Vector3, radius := .5, dt := .0083) -> float:
	if vel.length_squared() > 1.0: _loesen(pos + vel * .04, radius + 1.4)
	return _treffen(pos, vel, radius, dt)
var _loes_t := 0.0
func _treffen(pos: Vector3, vel: Vector3, radius: float, dt: float) -> float:
	var sp := vel.length(); var weit := pos + vel * (dt * 2.0 + .028); var verl := 0.0; var ziel: Array = []; var gx := (weit.x + _nx * _cell * .5) / _cell; var gz := (weit.z + _nz * _cell * .5) / _cell; var rd := 3.4 / _cell
	for zj in range(floori(gz - rd), floori(gz + rd) + 1):
		for zi in range(floori(gx - rd), floori(gx + rd) + 1):
			var liste := _knick_liste(zj * _nx + zi)
			for i in range(0, liste.size(), 2):
				var o := arten[liste[i]]; var t := liste[i + 1]
				if absf(o.buf[t * 16 + 3] - weit.x) > 3.4 or absf(o.buf[t * 16 + 11] - weit.z) > 3.4 or o.brech > sp or _weg.has(int(o.ref[t * 4 + 3])): continue
				var x := _xf(o.buf, t); var c: Array = o.meta.col[0]; var l := x.affine_inverse() * weit; var hx := float(c[4]) * (1.0 if c[0] == "c" else .5); var hz := (float(c[4]) if c[0] == "c" else float(c[5]) * .5); var hy := float(c[3]) + (float(c[5]) if c[0] == "c" else float(c[6])) * .5; var s := x.basis.get_scale()
				if absf(l.x - float(c[1])) * s.x < hx * s.x + radius and absf(l.z + float(c[2])) * s.z < hz * s.z + radius and l.y < hy + .5 and l.y > -1.0: ziel.append([o, t])
	for e in ziel: verl = maxf(verl, _umfahren(e[0], e[1], pos, vel))
	return verl
func _knick_liste(z: int) -> PackedInt32Array:
	if _kzelle.has(z): return _kzelle[z]
	var l := PackedInt32Array()
	for o in arten:
		if o.knick and o.nach.has(z) and not (o.meta.col as Array).is_empty():
			var q: int = o.nach[z]
			for t in range(o.zellen[q + 1], o.zellen[q + 1] + o.zellen[q + 2]): l.append(o.i); l.append(t)
	_kzelle[z] = l; return l
func _umfahren(o: Art, t: int, pos: Vector3, vel: Vector3) -> float:
	var id := int(o.ref[t * 4 + 3]); var sp := vel.length(); var fest := clampf(o.brech / maxf(sp, .1), 0.0, 1.0); var teile: PackedInt32Array = _gruppen.get(id, PackedInt32Array([o.i, t])); _weg[id] = true; var x := _xf(o.buf, t); var fuss := Vector3(x.origin.x, o.ref[t * 4 + 2], x.origin.z)
	for i in range(0, teile.size(), 2):
		var b: Array = _teile.get(Vector2i(teile[i], teile[i + 1]), [])
		for j in range(2, b.size()): PhysicsServer3D.body_set_shape_disabled(b[0], b[j], true)
	if o.meta.has("latte"): _latten_werfen(o, t, x, pos, vel); _verstecken(o, t); _melden(o, fuss, sp); return .05 + .10 * fest
	# ganze Gruppe als kippendes Wrack
	var w := Node3D.new(); w.position = fuss; w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(w); var hor := Vector3(vel.x, 0, vel.z).normalized(); var zaun := o.name.begins_with("zaun") or o.name == "gartentor"
	for i in range(0, teile.size(), 2):
		var a := arten[teile[i]]; var q := teile[i + 1]; var y := _xf(a.buf, q); var h := Node3D.new(); h.transform = Transform3D(Basis(), y.origin - fuss); w.add_child(h); var mi := _bild(h, a, q); mi.transform = Transform3D(y.basis, Vector3.ZERO)
		if a.name.begins_with("lamp_"): mi.set_instance_shader_parameter("einzel", Vector4(0, 0, 0, 1)); _lampe_aus(a.i, q)
		_verstecken(a, q)
	var gross := o.name.begins_with("lamp") or o.name.begins_with("ampel"); var ax := Vector3.UP.cross(hor).normalized()
	if zaun: ax = x.basis.x.normalized() * (1.0 if ax.dot(x.basis.x) > 0.0 else -1.0)
	_wracks.append({n = w, ax = ax, a = 0.0, v = clampf(sp * (.25 if gross else .75), 1.5, 9.0), ziel = (clampf(.45 + (sp - o.brech) * .07, .45, 1.52) if gross else clampf(.7 + sp * .05, .7, 1.45)), g = 1.1 if gross else 5.0, teile = teile, ruht = 0.0}); _melden(o, fuss, sp)
	return clampf(fest * (.42 if gross else .10), .015, .42)
func _melden(o: Art, p: Vector3, sp: float) -> void:
	var fx = Game.world.sys.get("fx") if Game.world and Game.world.get("sys") is Dictionary else null
	if fx and fx.has_method("impact"): fx.impact(p + Vector3(0, .5, 0), sp, "metal" if not o.meta.has("latte") else "wood")
	if o.name.begins_with("lamp_") or o.name.begins_with("ampel"): Events.stunt.emit("smash", 60, "Mast umgelegt")
func _lampe_aus(ai: int, t: int) -> void:
	for i in _lampen.size():
		if _lampen[i] != null and _lampen[i][1] == ai and _lampen[i][2] == t:
			_mm_glow.set_instance_custom_data(i, Color(0, 0, 0, -1)); _mm_vol.set_instance_custom_data(i, Color(0, 0, 0, -1)); var l := _licht_l.find(i)
			if l >= 0: _licht_l[l] = -1; _licht_e[l] = 0.0
			_lampen[i] = null; return
func _wrack_schritt(dt: float) -> void:
	for i in range(_wracks.size() - 1, -1, -1):
		var w: Dictionary = _wracks[i]; var n: Node3D = w.n
		if w.ruht < 1.2:
			w.v += w.g * sin(w.a) * dt * 2.0; w.a += w.v * dt
			if w.a > w.ziel: w.a = w.ziel; w.v = -w.v * .28 if absf(w.v) > .4 else 0.0; w.ruht += .25
			if w.v == 0.0: w.ruht += dt
			n.basis = Basis(w.ax, w.a)
		elif n.global_position.distance_to(_cam) > 45.0:
			for k in n.get_child_count():
				var h: Node3D = n.get_child(k); var mi: MeshInstance3D = h.get_child(0); var o := arten[w.teile[k * 2]]; _xf_set(o, w.teile[k * 2 + 1], mi.global_transform)
				if o.name.begins_with("lamp_"): o.buf[w.teile[k * 2 + 1] * 16 + 15] = 1.0
			n.queue_free(); _wracks.remove_at(i)
func _latten_werfen(o: Art, t: int, x: Transform3D, pos: Vector3, vel: Vector3) -> void:
	if _latte_mesh == null: return
	var p := t * 16; var fa := Vector4(o.buf[p + 12], o.buf[p + 13], o.buf[p + 14], 0); var br := float(o.meta.col[0][4]) * .5
	for i in 9:
		var b: RigidBody3D
		if _latten.size() < 72:
			b = RigidBody3D.new(); b.mass = .8; b.collision_layer = 4; b.collision_mask = 1 | 2; var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = Vector3(.085, .93, .022); cs.shape = sh; cs.position.y = .48; b.add_child(cs); var mi := MeshInstance3D.new(); mi.mesh = _latte_mesh; b.add_child(mi); b.set_meta("bild", mi); add_child(b); _latten.append(b)
		else: b = _latten[_latte_i % 72]; _latte_i += 1
		(b.get_meta("bild") as MeshInstance3D).set_instance_shader_parameter("einzel", fa); var u := -br + (i + .5) * br * 2.0 / 9.0; b.global_transform = Transform3D(x.basis.orthonormalized(), x * Vector3(u, .03, 0)); b.reset_physics_interpolation(); b.sleeping = false; var nah := 1.0 / (1.0 + (b.global_position - pos).length_squared())
		b.linear_velocity = vel * randf_range(.25, .8) * (.35 + nah) + Vector3(randf_range(-1, 1), randf_range(1.0, 4.5), randf_range(-1, 1)); b.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-6, 6), randf_range(-9, 9))
