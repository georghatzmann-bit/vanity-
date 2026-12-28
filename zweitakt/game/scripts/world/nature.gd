extends Node3D
## NATUR: 44 000 echte Bäume, Hecken, Waldrand, Gras, Blumen, Felder.
## Vorgerechnet von blender/baeume.py + tools/bake_nature.py -> res://assets/models/natur/ und res://baked/natur/.
##
## Fuer andere Module:
##   stammdichte(x, z, r) -> int       Anzahl Staemme im Umkreis (z.B. fuer Klangkulisse "Wald")
##   bewuchs(x, z) -> int              Bit0 Gras/Wiese, Bit1 Feldfrucht, Bit2 Wald (4-m-Raster)
##   anker : Node3D                    Fahrzeug, das Halme umknickt und um das Staemme fest sind (Standard: Game.player, sonst Kamera)
##   sofort()                          nach Teleport alles sofort aufbauen
## Staemme sind StaticBody3D auf Ebene 2 mit meta "surface" = "forest" und meta "baum" = true.
const ART := "res://assets/models/natur/"
const BAK := "res://baked/natur/"
const NCX := 96
const NCZ := 128
const ZELLE := 32.0
const GRAS_EBENE := 1 << 12            ## Halme und Blumen: eigene Ebene, damit bike/moped_sonde.gd sie nicht mit aufnimmt
const PRESETS := {
	niedrig = {l0 = 0.0, l1 = 25.0, l2 = 48.0, sch0 = 0.0, sch1 = 30.0, busch = 110.0, gras = 0.20, gn = 5.0, gm = 15.0, gf = 0.0, blumen = 0.0, haube = 1200.0, fern = 1100.0},          # 0.2.4.1: Laub war hier das Teuerste im ganzen Bild (vier Fuenftel)
	mittel = {l0 = 25.0, l1 = 75.0, l2 = 115.0, sch0 = 22.0, sch1 = 80.0, busch = 300.0, gras = 0.5, gn = 9.0, gm = 28.0, gf = 70.0, blumen = 22.0, haube = 2000.0},
	hoch = {l0 = 32.0, l1 = 92.0, l2 = 155.0, sch0 = 24.0, sch1 = 100.0, busch = 450.0, gras = 0.80, gn = 10.0, gm = 36.0, gf = 95.0, blumen = 30.0, haube = 3500.0},
	ultra = {l0 = 46.0, l1 = 140.0, l2 = 210.0, sch0 = 36.0, sch1 = 140.0, busch = 700.0, gras = 1.05, gn = 12.0, gm = 42.0, gf = 120.0, blumen = 40.0, haube = 6000.0},
}
## Sparschritte der Automatik auf "niedrig" (sky.gd karg()): was sich gegenueber PRESETS.niedrig aendert
const KARG := [{}, {l1 = 18.0, l2 = 36.0, sch1 = 18.0, busch = 80.0, gras = 0.0, fern = 800.0}, {l1 = 13.0, l2 = 28.0, sch1 = 0.0, busch = 60.0, gras = 0.0, fern = 600.0}, {l1 = 9.0, l2 = 20.0, sch1 = 0.0, busch = 45.0, gras = 0.0, fern = 420.0}]
const Himmel := preload("res://scripts/world/sky.gd")
## Wechsel der Baumstufen: so weit vor und hinter der Grenze werden beide Netze ineinander gestreut (Anteil der Grenze). Vorher 12 und 10 %: bei 60 km/h eine Viertelsekunde, das sah man als Sprung. "niedrig" spart sich das
const WECHSEL := {niedrig = [1.0, 1.12, 1.0, 1.10, 1.0, 1.10], mittel = [.86, 1.20, .90, 1.14, .92, 1.12], hoch = [.76, 1.30, .84, 1.20, .88, 1.18], ultra = [.76, 1.30, .84, 1.20, .88, 1.18]}
const RAND := 10.0                     ## Reserve um die Stufen, damit zwischen zwei Aufbauten nichts fehlt
var preset := "hoch"
var anker: Node3D = null
var P: Dictionary = PRESETS.hoch
var ok := false
var _arten: Array = []
var _busch := PackedByteArray()
var _netz := []                        ## [Art][Stufe] -> ArrayMesh
var _nah: PackedFloat32Array
var _start: PackedInt32Array
var _idx: PackedInt32Array
var _mm := {}                          ## "stufe_art" -> MultiMeshInstance3D (gerade zu sehen)
var _mm2 := {}                         ## dasselbe noch einmal, verdeckt: wird neu gefuellt und zwei Bilder spaeter gegen das sichtbare getauscht
var _tausch := {}                      ## "stufe_art" -> ab diesem Bild tauschen
var _mats := {}                        ## Stufenname -> ShaderMaterial
var _fern: Array[MultiMeshInstance3D] = []
var _fern_mat: ShaderMaterial
var _fern_mat_b: ShaderMaterial
var _hat_fern := false
var _auftrag := -1
var _erg := {}
var _pos := Vector3.INF
var _soll := Vector3.INF
# Gras
var _bel: PackedByteArray
var _gras_mats: Array[ShaderMaterial] = []
var _flur_mats: Array[ShaderMaterial] = []
var _alle_mats: Array[ShaderMaterial] = []
var _ringe: Array[Dictionary] = []
var _blumen_mat: ShaderMaterial
var _feld_mat: ShaderMaterial
var _hauben: Array[MeshInstance3D] = []
var _spur: Array[Vector4] = []
var _spur_t := PackedFloat32Array()
var _spur_p := Vector2.INF
var _boe := Vector2.ZERO               ## aufsummierter Windweg: das Boeenfeld laeuft mit dem Wind mit
var _boe_t := 0.0
# Staemme
var _st_i: PackedInt32Array
var _st: PackedFloat32Array
var _koerper := {}
var _frei: Array[StaticBody3D] = []
var _st_pos := Vector2.INF
var _kl: PackedFloat32Array            ## Totholz/Polter: x, y, z, Drehung, Laenge, Hoehe, Tiefe
var _kl_k := {}
var _kl_frei: Array[StaticBody3D] = []

func build(_w: Node = null) -> void:
	if not ResourceLoader.exists(ART + "blatt_farbe.res") or not FileAccess.file_exists(BAK + "nah.bin"): push_warning("Natur nicht gebacken: tools/bake_all.sh ausfuehren"); return
	_wind_sichern()
	var s = Game.get("settings"); if s is Dictionary and PRESETS.has(s.get("preset", "")): preset = s.preset
	P = _werte(); add_to_group("spart")
	_daten(); await get_tree().process_frame
	_materialien(); await get_tree().process_frame
	_fernfeld(); await get_tree().process_frame
	_flur(); await get_tree().process_frame
	_alle_mats.assign(_mats.values()); _alle_mats.append_array(_flur_mats)
	if _hat_fern: _alle_mats.append(_fern_mat); _alle_mats.append(_fern_mat_b)
	_preset_setzen(); Events.graphics_changed.connect(_preset); ok = true; add_to_group("bilder")
	var c := get_viewport().get_camera_3d()
	if c: stream(c.global_position); sofort()

func _wind_sichern() -> void:
	for g in [["wind", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(1.0, 0.0, 0.35)], ["wetness", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0]]:
		if not ProjectSettings.has_setting("shader_globals/" + g[0]): RenderingServer.global_shader_parameter_add(g[0], g[1], g[2])

func _feldtextur(n: String) -> Texture2DArray:
	return preload("res://scripts/core/bilder_lader.gd").feld(ART + n)

func _daten() -> void:
	_arten = JSON.parse_string(FileAccess.get_file_as_string(ART + "arten.json"))
	for a in _arten:
		var l := []
		for i in 3: l.append(load(ART + "netze/%s_%d.res" % [a.name, i]))
		_netz.append(l); _busch.append(1 if (a.name as String).begins_with("busch") or (a.name as String).begins_with("hecke") or a.name in ["farn", "stumpf", "totholz"] else 0)
	_nah = FileAccess.get_file_as_bytes(BAK + "nah.bin").to_float32_array()
	var b := FileAccess.get_file_as_bytes(BAK + "nah_index.bin").to_int32_array(); _start = b.slice(0, NCX * NCZ + 1); _idx = b.slice(NCX * NCZ + 1)
	var c := FileAccess.get_file_as_bytes(BAK + "staemme.bin"); var n := (NCX * NCZ + 1) * 4; _st_i = c.slice(0, n).to_int32_array(); _st = c.slice(n).to_float32_array()
	_bel = FileAccess.get_file_as_bytes(BAK + "belegung.bin"); _kl = FileAccess.get_file_as_bytes(BAK + "kloetze.bin").to_float32_array()

# ---------------------------------------------------------------- Bäume
func _materialien() -> void:
	var la := _feldtextur("blatt_farbe.res"); var ln := _feldtextur("blatt_normal.res"); var ra := _feldtextur("rinde_farbe.res"); var rn := _feldtextur("rinde_normal.res"); var sh := load("res://shaders/veg_baum.gdshader")
	for k in ["0", "1", "2", "s0", "s1", "0b", "1b", "2b", "s0b", "s1b"]:
		var m := ShaderMaterial.new(); m.shader = sh; m.set_shader_parameter("leaf_a", la); m.set_shader_parameter("leaf_n", ln); m.set_shader_parameter("bark_a", ra); m.set_shader_parameter("bark_n", rn)
		m.set_shader_parameter("far_mix", 0.0 if k.begins_with("0") else (0.6 if k.begins_with("1") else 1.0)); _mats[k] = m
	for a in _arten.size():
		for k in ["0", "1", "2", "s0", "s1"]:
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = _netz[a][{"0": 0, "1": 1, "2": 2, "s0": 1, "s1": 2}[k]]; mm.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
			var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = _mats[k + ("b" if _busch[a] else "")]; n.visible = false; n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if k.begins_with("s") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(n); _mm[k + "_" + str(a)] = n
			if k.begins_with("s"): continue
			var m2: MultiMesh = mm.duplicate(); var n2: MultiMeshInstance3D = n.duplicate(); n2.multimesh = m2; add_child(n2); _mm2[k + "_" + str(a)] = n2

func _fernfeld() -> void:
	_hat_fern = ResourceLoader.exists(ART + "fern_farbe.res") and FileAccess.file_exists(ART + "fern.json")
	if not _hat_fern: return
	var fa := _feldtextur("fern_farbe.res"); var fn := _feldtextur("fern_normal.res"); var ms: Array[Vector4] = []
	for v in JSON.parse_string(FileAccess.get_file_as_string(ART + "fern.json")): ms.append(Vector4(v[0], v[1], v[2], 0))
	ms.resize(40)
	for i in 2:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/veg_fern.gdshader"); m.set_shader_parameter("fern_a", fa); m.set_shader_parameter("fern_n", fn); m.set_shader_parameter("mass", ms)
		if i == 0: _fern_mat = m
		else: _fern_mat_b = m
	var q := QuadMesh.new(); q.size = Vector2.ONE
	var st := FileAccess.get_file_as_bytes(BAK + "fern_index.bin").to_int32_array(); var f := FileAccess.get_file_as_bytes(BAK + "fern.bin").to_float32_array()
	for t in 384:
		var n := st[t + 1] - st[t]
		if n == 0: _fern.append(null); continue
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = q; mm.instance_count = n; var b := f.slice(st[t] * 16, st[t + 1] * 16); mm.buffer = b
		var lo := 1e9; var hi := -1e9
		for i in range(0, n, maxi(1, n / 60)): lo = minf(lo, b[i * 16 + 7]); hi = maxf(hi, b[i * 16 + 7])
		var i := MultiMeshInstance3D.new(); i.multimesh = mm; i.material_override = _fern_mat if t < 192 else _fern_mat_b; i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; i.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var k := t % 192; mm.custom_aabb = AABB(Vector3(-1536.0 + (k % 12) * 256.0 - 8.0, lo - 8.0, -2048.0 + (k / 12) * 256.0 - 8.0), Vector3(272, hi - lo + 52.0, 272)); add_child(i); _fern.append(i)

## Stufen neu zusammenstellen (laeuft im Hintergrund). Stufe -> [von, bis, Einzelpruefung]
func _stufen() -> Dictionary:
	var l0: float = P.l0; var l1: float = P.l1; var l2: float = P.l2
	var W: Array = WECHSEL[preset]
	return {"0": [0.0, l0 * W[1], true], "1": [l0 * minf(W[0], 0.92), l1 * W[3], false], "2": [l1 * minf(W[2], 0.92), l2 * W[5], false], "s0": [0.0, P.sch0 * 1.12, true], "s1": [P.sch0 * 0.92 if P.sch0 > 0.0 else 0.0, P.sch1, false]}

func _sammeln(p: Vector3) -> void:
	var st := _stufen(); var bf := 0.6; var out := {}; var na := _arten.size(); var rmax := 0.0
	for k in st: rmax = maxf(rmax, st[k][1])
	rmax += RAND; var x0 := clampi(int((p.x - rmax + 1536.0) / ZELLE), 0, NCX - 1); var x1 := clampi(int((p.x + rmax + 1536.0) / ZELLE), 0, NCX - 1); var z0 := clampi(int((p.z - rmax + 2048.0) / ZELLE), 0, NCZ - 1); var z1 := clampi(int((p.z + rmax + 2048.0) / ZELLE), 0, NCZ - 1)
	var ks := st.keys(); var buf := {}
	for k in ks: var l := []; l.resize(na); buf[k] = l
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var c := z * NCX + x; var e0 := _start[c]; var e1 := _start[c + 1]
			if e0 == e1: continue
			var ax := -1536.0 + x * ZELLE; var az := -2048.0 + z * ZELLE; var nx := clampf(p.x, ax, ax + ZELLE) - p.x; var nz := clampf(p.z, az, az + ZELLE) - p.z; var dmin := sqrt(nx * nx + nz * nz)
			var fx := maxf(absf(ax - p.x), absf(ax + ZELLE - p.x)); var fz := maxf(absf(az - p.z), absf(az + ZELLE - p.z)); var dmax := sqrt(fx * fx + fz * fz)
			for k: String in ks:
				var r: Array = st[k]
				if r[1] <= 0.0 or dmin > r[1] + RAND or dmax < r[0] * bf - RAND: continue
				for e in range(e0, e1):
					var a := _idx[e * 4 + 1]; var fa := bf if _busch[a] else 1.0; var hi: float = r[1] * fa + RAND; var lo: float = r[0] * fa - RAND
					if dmin > hi or dmax < lo: continue
					var i0 := _idx[e * 4 + 2]; var n := _idx[e * 4 + 3]
					if buf[k][a] == null: buf[k][a] = PackedFloat32Array()
					if r[2] and dmax > hi:
						for i in range(i0, i0 + n):
							var dx := _nah[i * 16 + 3] - p.x; var dz := _nah[i * 16 + 11] - p.z
							if dx * dx + dz * dz < hi * hi: buf[k][a].append_array(_nah.slice(i * 16, i * 16 + 16))
					else: buf[k][a].append_array(_nah.slice(i0 * 16, (i0 + n) * 16))
	for k in ks:
		for a in na: out[k + "_" + str(a)] = buf[k][a]
	_erg = out

## Fertige Puffer an die Grafikkarte geben. budget = Mikrosekunden je Bild (Rest folgt im naechsten Bild, die Reserve RAND deckt das ab)
## Gefuellt wird immer das verdeckte Netz. Auf Platz i steht danach ein anderer Baum als vorher; im selben Bild gezeigt, halten Kantenglaettung (FSR) und
## Bewegungsunschaerfe das fuer eine Bewegung quer durchs Bild und verwischen stehende Baeume. Zwei Bilder spaeter weiss die Grafik, dass alles steht.
func _uebernehmen(budget := 1000000) -> void:
	var t0 := Time.get_ticks_usec()
	for k in _erg.keys():
		var n: MultiMeshInstance3D = _mm2.get(k, _mm[k]); var b = _erg[k]; _erg.erase(k)
		if b == null or b.is_empty(): (_mm[k] as MultiMeshInstance3D).visible = false; continue
		var m := n.multimesh; var c: int = b.size() / 16
		if c > m.instance_count or c * 4 < m.instance_count: m.instance_count = int(c * 1.35) + 4
		b.resize(m.instance_count * 16); m.buffer = b; m.visible_instance_count = c
		if n == _mm[k]: n.visible = true
		else: _tausch[k] = Engine.get_frames_drawn() + 2
		if Time.get_ticks_usec() - t0 > budget: break
	if _erg.is_empty(): _pos = _soll
func _tauschen(alle := false) -> void:
	for k: String in _tausch.keys():
		if not alle and Engine.get_frames_drawn() < _tausch[k]: continue
		var n: MultiMeshInstance3D = _mm2[k]; n.visible = true; (_mm[k] as MultiMeshInstance3D).visible = false; _mm2[k] = _mm[k]; _mm[k] = n; _tausch.erase(k)

## Wind, wie ihn die Shader sehen (m/s * 0,28); ohne Himmel der Grundwert aus dem Projekt
func _windvektor() -> Vector3:
	var h = Game.world.sys.get("sky") if Game.get("world") and is_instance_valid(Game.world) and "sys" in Game.world else null
	if h and is_instance_valid(h) and "wind" in h: return (h.wind as Vector3) * .28
	return Vector3(1.0, 0.0, 0.35)

func sofort() -> void:
	if not ok: return
	if _auftrag >= 0: WorkerThreadPool.wait_for_task_completion(_auftrag); _auftrag = -1
	_tauschen(true)
	if not _erg.is_empty(): _uebernehmen(); _tauschen(true)
	var c := get_viewport().get_camera_3d()
	if c and c.global_position.distance_to(_pos) > 0.5: _soll = c.global_position; _sammeln(_soll); _uebernehmen(); _tauschen(true)

var _wind := Vector3(1.0, 0.0, 0.35)
var _wind_t := 99.0
var _mat_cam := Vector3.INF
func stream(cam: Vector3) -> void:
	if not ok: return
	_boe_t += get_process_delta_time(); var takt := _boe_t >= .03          # Wind und Spuren aendern sich langsam: 30-mal je Sekunde reicht
	if takt:
		_wind_t += _boe_t; if _wind_t > .25: _wind_t = 0.0; _wind = _windvektor()
		_boe += Vector2(_wind.x, _wind.z) * 0.16 * minf(_boe_t, 0.1); _boe_t = 0.0
		if _boe.length_squared() > 4.0e6: _boe = Vector2.ZERO
		for m in _alle_mats: m.set_shader_parameter(&"boe_weg", _boe)
	if not _tausch.is_empty(): _tauschen()
	if cam.distance_squared_to(_mat_cam) > .0025: _mat_cam = cam; for m in _alle_mats: m.set_shader_parameter(&"cam_pos", cam)
	if _auftrag >= 0 and WorkerThreadPool.is_task_completed(_auftrag): WorkerThreadPool.wait_for_task_completion(_auftrag); _auftrag = -1
	if _auftrag == -1 and not _erg.is_empty(): _uebernehmen(900)
	var j := Vector2(cam.x - _pos.x, cam.z - _pos.z).length() if _pos.is_finite() else 1e9
	if j > 60.0: sofort()                 # Sprung: ohne Verzoegerung
	elif j > 3.5 and _auftrag == -1 and _erg.is_empty() and _tausch.is_empty(): _soll = cam; _auftrag = WorkerThreadPool.add_task(_sammeln.bind(cam), true, "Natur")
	_gras(cam)
	if takt: _spuren(cam)
	var a := _anker(); var q := a.global_position if a else cam
	if Vector2(q.x, q.z).distance_to(_st_pos) > 5.0: _staemme(q)

func _exit_tree() -> void:
	if _auftrag >= 0: WorkerThreadPool.wait_for_task_completion(_auftrag); _auftrag = -1

func _anker() -> Node3D:
	if anker and is_instance_valid(anker): return anker
	var b = Game.ich(); return b if b is Node3D and is_instance_valid(b) and b.is_inside_tree() else null

# ---------------------------------------------------------------- Qualität
func _preset(n: String) -> void:
	if not PRESETS.has(n) or n == preset: return
	preset = n; P = _werte()
	if ok: _preset_setzen(); _pos = Vector3.INF
func _werte() -> Dictionary:
	var p: Dictionary = PRESETS[preset].duplicate(); if preset == "niedrig": p.merge(KARG[clampi(Himmel.karg(), 0, KARG.size() - 1)], true)
	return p
## Die Automatik hat auf "niedrig" einen Sparschritt mehr oder weniger (Gruppe "spart", gerufen von sky.gd)
func sparen() -> void:
	if preset != "niedrig": return
	P = _werte(); if ok: _preset_setzen(); _pos = Vector3.INF
func _preset_setzen() -> void:
	var l0: float = P.l0; var l1: float = P.l1; var l2: float = P.l2; var W: Array = WECHSEL[preset]; var sh: Shader = load("res://shaders/veg_baum_spar.gdshader" if preset == "niedrig" else "res://shaders/veg_baum.gdshader")
	for m: ShaderMaterial in _mats.values(): if m.shader != sh: m.shader = sh
	for s in [["", 1.0], ["b", 0.6]]:
		var f: float = s[1]; var z: String = s[0]
		_mats["0" + z].set_shader_parameter("lod", Vector4(-2, -1, l0 * W[0] * f, l0 * W[1] * f)); _mats["1" + z].set_shader_parameter("lod", Vector4(l0 * W[0] * f, l0 * W[1] * f, l1 * W[2] * f, l1 * W[3] * f) if l0 > 0.0 else Vector4(-2, -1, l1 * W[2] * f, l1 * W[3] * f))
		_mats["2" + z].set_shader_parameter("lod", Vector4(l1 * W[2] * f, l1 * W[3] * f, l2 * W[4] * f, l2 * W[5] * f) if _hat_fern else Vector4(l1 * W[2] * f, l1 * W[3] * f, l2 * 1.05, l2 * 1.1))
		if l1 <= 0.0: _mats["2" + z].set_shader_parameter("lod", Vector4(-2, -1, l2 * W[4] * f, l2 * W[5] * f))
		_mats["s0" + z].set_shader_parameter("lod", Vector4(-2, -1, P.sch0 * f, P.sch0 * f + 1.0)); _mats["s1" + z].set_shader_parameter("lod", Vector4(P.sch0 * f, P.sch0 * f + 1.0, P.sch1 * f * 0.92, P.sch1 * f) if P.sch0 > 0.0 else Vector4(-2, -1, P.sch1 * f * 0.92, P.sch1 * f))
	if _hat_fern:
		_fern_mat.set_shader_parameter("nah", Vector2(l2 * W[4], l2 * W[5])); _fern_mat_b.set_shader_parameter("nah", Vector2(l2 * W[4], l2 * W[5]) * 0.6); _fern_mat_b.set_shader_parameter("weit", Vector2(P.busch * 0.8, P.busch))
		for t in range(192, 384): if _fern[t]: _fern[t].visibility_range_end = P.busch + 190.0
		var fw: float = P.get("fern", 0.0); _fern_mat.set_shader_parameter("weit", Vector2(fw * .85, fw) if fw > 0.0 else Vector2(90000, 90001)); for t in 192: if _fern[t]: _fern[t].visibility_range_end = fw + 190.0 if fw > 0.0 else 0.0
		var fs: Shader = load("res://shaders/veg_fern_spar.gdshader" if preset == "niedrig" else "res://shaders/veg_fern.gdshader"); for m: ShaderMaterial in [_fern_mat, _fern_mat_b]: if m.shader != fs: m.shader = fs
	_gras_bauen()
	for h in _hauben: h.visibility_range_end = P.haube

# ---------------------------------------------------------------- Gras, Blumen, Felder
func _flur() -> void:
	var tint: Texture2D = load("res://baked/ground/tint.dds") if ResourceLoader.exists("res://baked/ground/tint.dds") else _ersatzton()
	var g := {karte = load(_karte()), hoehe = load(BAK + "hoehe.res"), tint_tex = tint}
	for s in ["gras", "gras", "gras", "blume", "feld", "gras"]:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/veg_%s.gdshader" % s)
		for k in g: m.set_shader_parameter(k, g[k])
		_flur_mats.append(m)
	_gras_mats = [_flur_mats[0], _flur_mats[1], _flur_mats[2], _flur_mats[5]]; _blumen_mat = _flur_mats[3]; _feld_mat = _flur_mats[4]
	if FileAccess.file_exists(BAK + "haube.json"):
		for k in JSON.parse_string(FileAccess.get_file_as_string(BAK + "haube.json")):
			var hd := BAK + "haube_%d_%d.res" % [k[0], k[1]]
			if not ResourceLoader.exists(hd): continue
			var n := MeshInstance3D.new(); n.mesh = load(hd); n.material_override = _feld_mat; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; n.extra_cull_margin = 2.0; add_child(n); _hauben.append(n)
	for i in 12: _spur.append(Vector4(0, 0, 0.6, 0)); _spur_t.append(-99.0)
## Bewuchskarte: auf Karten mit wenig Speicher die mit 2 m statt 1 m je Bildpunkt (12 statt 48 MB). bilder_neu() ruft core/bilder_lader.gd nach einem Stufenwechsel
func _karte() -> String: var L: GDScript = load("res://scripts/core/bilder_lader.gd"); return BAK + ("karte_klein.res" if (L.klasse >= 2 or L.klasse == 1 and L.karte_gb <= 4) and ResourceLoader.exists(BAK + "karte_klein.res") else "karte.res")
func bilder_neu() -> void:
	var p := _karte(); if _flur_mats.is_empty() or (_flur_mats[0].get_shader_parameter("karte") as Texture2D).resource_path == p: return
	ResourceLoader.load_threaded_request(p); while ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await get_tree().process_frame
	var t := ResourceLoader.load_threaded_get(p) as Texture2D; if t: for m: ShaderMaterial in _flur_mats: m.set_shader_parameter("karte", t)
func _ersatzton() -> Texture2D:
	var i := Image.create(4, 4, false, Image.FORMAT_RGB8); i.fill(Color(0.33, 0.38, 0.22)); return ImageTexture.create_from_image(i)

## Halmfeld: n Halme zufaellig, aber gleichmaessig verteilt (gestoertes Raster), Rang gemischt -> beliebig ausduennbar
func _halme(gr: float, n: int, seg: PackedFloat32Array, bis := 1.0) -> ArrayMesh:
	var r := RandomNumberGenerator.new(); r.seed = 77 + n; var V := PackedVector3Array(); var U := PackedVector2Array(); var U2 := PackedVector2Array(); var I := PackedInt32Array(); var k := int(ceil(sqrt(float(n)))); var ord := range(k * k); seed(5); ord.shuffle(); var a := gr / k
	for j in k * k:
		var x := (j % k + r.randf()) * a; var z := (j / k + r.randf()) * a; var o := V.size(); var u2 := Vector2(float(ord[j]) / (k * k), r.randf())
		if u2.x > bis: continue
		for t in seg.size():
			if t == seg.size() - 1: V.append(Vector3(x, 0, z)); U.append(Vector2(0.5, 1.0)); U2.append(u2); I.append_array([o + t * 2 - 2, o + t * 2 - 1, o + t * 2])
			else:
				V.append(Vector3(x, 0, z)); V.append(Vector3(x, 0, z)); U.append(Vector2(0, seg[t])); U.append(Vector2(1, seg[t])); U2.append(u2); U2.append(u2)
				if t > 0: var b := o + t * 2; I.append_array([b - 2, b - 1, b, b - 1, b + 1, b])
	var A := []; A.resize(Mesh.ARRAY_MAX); A[Mesh.ARRAY_VERTEX] = V; A[Mesh.ARRAY_TEX_UV] = U; A[Mesh.ARRAY_TEX_UV2] = U2; A[Mesh.ARRAY_INDEX] = I; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, A); return m

func _blumenfeld(gr: float, n: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new(); r.seed = 99; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Farbe, Blattzahl, Radius, Neigung der Bluetenblaetter, Mitte (linear)
	var S := [[Color(.86, .56, .01), 14, .019, .25, Color(.80, .42, .0)], [Color(.82, .82, .80), 12, .012, .1, Color(.80, .52, .02)], [Color(.52, .14, .28), 10, .013, 1.3, Color(.44, .10, .22)], [Color(.84, .64, .01), 5, .013, .5, Color(.55, .48, .02)],
		[Color(.84, .84, .80), 14, .023, .05, Color(.82, .50, .01)], [Color(.15, .07, .40), 7, .020, 2.2, Color(.12, .05, .33)], [Color(.62, .035, .015), 4, .027, .42, Color(.02, .015, .02)], [Color(.045, .09, .56), 9, .022, .5, Color(.10, .05, .36)]]
	for j in n:
		var s := int(r.randi() % 8); var b := Vector2(r.randf(), r.randf()); var u2 := Vector2(s, r.randf()); var c: Array = S[s]; var stiel := Color(.045, .085, .022, 0.0); var w := .0016
		for t in 2:
			var d := Vector3(w, 0, 0) if t == 0 else Vector3(0, 0, w)
			for v in [[-d, 0.0], [d, 0.0], [d * .6, 1.0], [-d, 0.0], [d * .6, 1.0], [-d * .6, 1.0]]: st.set_uv(b); st.set_uv2(u2); st.set_color(stiel); st.set_normal(Vector3.UP); st.add_vertex(v[0] + Vector3(0, v[1], 0))
		var m: int = c[1]; var ra: float = c[2]; var ne: float = c[3]; var hoch := ra * ne
		if s == 5:                          # Salbei: Quirle uebereinander
			for q in 4:
				for i in 5:
					var a0 := TAU * (i + q * .5) / 5; var y := 1.0 - q * .045 - .01; var e := Vector3(cos(a0), 0, sin(a0)); var f := Vector3(-e.z, 0, e.x) * .005; var rr := .010 + .003 * q
					for v in [e * .002 + Vector3(0, y, 0) - f, e * .002 + Vector3(0, y, 0) + f, e * rr + Vector3(0, y + .014, 0)]: st.set_uv(b); st.set_uv2(u2); st.set_color(Color(c[0], 1.0)); st.set_normal((e + Vector3.UP * .5).normalized()); st.add_vertex(v)
			continue
		for i in m:
			var a0 := TAU * i / m; var a1 := TAU * (i + .92) / m; var am := (a0 + a1) * .5; var br := .5 if m > 6 else .85; var p0 := Vector3(0, 1, 0); var e0 := Vector3(cos(a0), 0, sin(a0)); var e1 := Vector3(cos(a1), 0, sin(a1)); var em := Vector3(cos(am), 0, sin(am))
			var q0 := p0 + e0 * ra * br + Vector3(0, hoch * .45, 0); var q1 := p0 + e1 * ra * br + Vector3(0, hoch * .45, 0); var q2 := p0 + em * ra + Vector3(0, hoch, 0); var nn := (Vector3.UP + em * .35).normalized(); var k: Color = c[0]; var dk := k.darkened(.25)
			for v in [[p0, dk], [q0, k], [q2, k], [p0, dk], [q2, k], [q1, k]]: st.set_uv(b); st.set_uv2(u2); st.set_color(Color(v[1], 1.0)); st.set_normal(nn); st.add_vertex(v[0])
		for i in 5:                         # Mitte
			var a0 := TAU * i / 5; var a1 := TAU * (i + 1) / 5; var rm := ra * (.34 if s in [1, 4] else .2)
			for v in [Vector3(0, 1.0 + ra * .28 + hoch * .3, 0), Vector3(cos(a1) * rm, 1.0 + ra * .06 + hoch * .2, sin(a1) * rm), Vector3(cos(a0) * rm, 1.0 + ra * .06 + hoch * .2, sin(a0) * rm)]: st.set_uv(b); st.set_uv2(u2); st.set_color(Color(c[4], 1.0)); st.set_normal(Vector3.UP); st.add_vertex(v)
	st.index(); return st.commit()

func _gras_bauen() -> void:
	for r in _ringe: for n in r.frei + r.da.values(): n.queue_free()
	_ringe.clear(); var g: float = P.gras; var gn: float = P.gn; var gm: float = P.gm; var gf: float = P.gf; _feld_mat.set_shader_parameter("nah", Vector2(gm * 0.6, gf * 0.7) if gf > 0.0 else Vector2(8.0, 16.0)); _blumen_mat.set_shader_parameter("weit", Vector2(P.blumen * 0.75, P.blumen))
	if g <= 0.0: return          # Sparschritt auf "niedrig": nur noch der Boden selbst
	_ring(4.0, int(6800 * g), [0.0, 0.40, 0.75, 1.0], 0.0, gn, _gras_mats[0], Vector4(-2, -1, gn * 0.72, gn), 1.0)
	var gk := lerpf(gn, gm, 0.30)                                       # ab hier ist die Biegung eines Halms kleiner als ein Bildpunkt: ein Dreieck statt drei
	_ring(8.0, int(7600 * g), [0.0, 0.55, 1.0], gn * 0.62, gk, _gras_mats[1], Vector4(gn * 0.66, gn * 0.95, gk * 0.84, gk), 1.6)
	_ring(8.0, int(6400 * g), [0.0, 1.0], gk * 0.80, gm, _gras_mats[3], Vector4(gk * 0.82, gk * 0.98, gm * 0.72, gm), 2.9)      # breiter, damit ein Dreieck so viel Boden deckt wie vorher drei
	if gf > gm: _ring(16.0, int(4600 * g), [0.0, 1.0], gm * 0.62, gf, _gras_mats[2], Vector4(gm * 0.66, gm * 0.95, gf * 0.55, gf), 3.5)      # weit hinten reicht ein Dreieck je Halm
	if P.blumen <= 0.0: return
	var b := {gr = 8.0, von = -99.0, bis = P.blumen + 2.0, netz = _blumenfeld(8.0, int(240 * minf(g + 0.2, 1.4))), mat = _blumen_mat, da = {}, frei = [], z = Vector2i(99999, 0), maske = 3}
	_ringe.append(b)
func _ring(gr: float, n: int, seg: PackedFloat32Array, von: float, bis: float, mat: ShaderMaterial, r: Vector4, breit: float) -> void:
	mat.set_shader_parameter("ring", r); mat.set_shader_parameter("feld", gr); mat.set_shader_parameter("breit", breit); mat.set_shader_parameter("abstand", gr / sqrt(float(n)))
	_ringe.append({gr = gr, von = von, bis = bis, netz = _halme(gr, n, seg), licht = _halme(gr, n, seg, 0.42), mat = mat, da = {}, frei = [], z = Vector2i(99999, 0), maske = 7 if gr < 16.0 else 3})

func bewuchs(x: float, z: float) -> int:
	var c := int((x + 1536.0) * .25); var r := int((z + 2048.0) * .25); return _bel[r * 768 + c] if c >= 0 and r >= 0 and c < 768 and r < 1024 and _bel.size() else 0
## 0 = nichts, sonst Vereinigung der Bits (Bit 3 = dichter Bestand, sonst reicht das ausgeduennte Netz)
func _belegt(x: float, z: float, g: float, maske: int) -> int:
	var n := int(g * .25); var c := int((x + 1536.0) * .25); var r := int((z + 2048.0) * .25); var b := 0
	if c < 0 or r < 0 or c + n > 768 or r + n > 1024: return 0
	for j in n:
		for i in n: b |= _bel[(r + j) * 768 + c + i]
	return b if b & maske else 0

func _gras(cam: Vector3) -> void:
	var weit := cam.distance_squared_to(_gras_cam) > 400.0; _gras_cam = cam          # Sprung: alles auf einmal, sonst je Bild ein Ring
	for R: Dictionary in _ringe:
		var g: float = R.gr; var s := g * 0.5; var z := Vector2i(floori(cam.x / s), floori(cam.z / s))
		if z == R.z: continue
		R.z = z; var soll := {}; var n := int(ceil(R.bis / g)) + 1; var cx := floori(cam.x / g); var cz := floori(cam.z / g)
		for j in range(-n, n + 1):
			for i in range(-n, n + 1):
				var x := (cx + i) * g; var y := (cz + j) * g; var nx := clampf(cam.x, x, x + g) - cam.x; var ny := clampf(cam.z, y, y + g) - cam.z; var fx := maxf(absf(x - cam.x), absf(x + g - cam.x)); var fy := maxf(absf(y - cam.z), absf(y + g - cam.z))
				if nx * nx + ny * ny > (R.bis + s) * (R.bis + s) or fx * fx + fy * fy < maxf(R.von - s, 0.0) * maxf(R.von - s, 0.0): continue
				soll[Vector2i(cx + i, cz + j)] = true
		for k in R.da.keys(): if not soll.has(k): var q: MeshInstance3D = R.da[k]; q.visible = false; R.frei.append(q); R.da.erase(k)
		for k: Vector2i in soll:
			if R.da.has(k): continue
			var bl := _belegt(k.x * g, k.y * g, g, R.maske)
			if bl == 0: continue
			var q: MeshInstance3D
			if R.frei.size(): q = R.frei.pop_back()
			else: q = MeshInstance3D.new(); q.material_override = R.mat; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; q.layers = GRAS_EBENE; add_child(q)
			q.mesh = R.netz if bl & 8 or not R.has("licht") else R.licht
			var h := Geo.height(k.x * g + s, k.y * g + s); q.position = Vector3(k.x * g, h, k.y * g); q.custom_aabb = AABB(Vector3(-1, -g * .45 - 1.0, -1), Vector3(g + 2, g * .9 + 4.0, g + 2)); q.visible = true; R.da[k] = q
		if not weit: return
var _gras_cam := Vector3.INF

func _spuren(cam: Vector3) -> void:
	var a := _anker(); var t := Time.get_ticks_msec() * .001
	if a == null:
		for m in _flur_mats: m.set_shader_parameter("spieler", Vector4.ZERO)
		return
	var p := Vector2(a.global_position.x, a.global_position.z); var y := a.global_position.y - Geo.height(p.x, p.y); var am := 1.0 - smoothstep(0.6, 1.3, y)
	if p.distance_to(_spur_p) > 0.55:
		_spur_p = p; _spur.pop_back(); _spur_t.remove_at(11); _spur.push_front(Vector4(p.x, p.y, 0.62, am)); _spur_t.insert(0, t)
	var u: PackedVector4Array = []; for i in 12: var s := _spur[i]; s.w *= clampf(1.0 - (t - _spur_t[i]) / 7.0, 0.0, 1.0); u.append(s)
	u[0] = Vector4(p.x, p.y, 0.70, am)
	for m in _flur_mats: m.set_shader_parameter("spur", u); m.set_shader_parameter("spieler", Vector4(p.x, p.y, 11.0, 1.0))

# ---------------------------------------------------------------- Stämme (Kollision)
func _staemme(p: Vector3) -> void:
	_st_pos = Vector2(p.x, p.z); var R := 42.0; var soll := {}
	var x0 := clampi(int((p.x - R + 1536.0) / ZELLE), 0, NCX - 1); var x1 := clampi(int((p.x + R + 1536.0) / ZELLE), 0, NCX - 1); var z0 := clampi(int((p.z - R + 2048.0) / ZELLE), 0, NCZ - 1); var z1 := clampi(int((p.z + R + 2048.0) / ZELLE), 0, NCZ - 1)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			for i in range(_st_i[z * NCX + x], _st_i[z * NCX + x + 1]):
				var dx := _st[i * 4] - p.x; var dz := _st[i * 4 + 2] - p.z
				if dx * dx + dz * dz < R * R and soll.size() < 160: soll[i] = true
	for i in _koerper.keys(): if not soll.has(i): _frei.append(_koerper[i]); _koerper[i].position = Vector3(0, -500, 0); _koerper.erase(i)
	for i in soll:
		if _koerper.has(i): continue
		var b: StaticBody3D
		if _frei.size(): b = _frei.pop_back()
		else:
			b = StaticBody3D.new(); b.collision_layer = 2; b.collision_mask = 0; b.set_meta("surface", "forest"); b.set_meta("baum", true); var f := CollisionShape3D.new(); var c := CylinderShape3D.new(); c.height = 5.0; f.shape = c; b.add_child(f); add_child(b)
		(b.get_child(0).shape as CylinderShape3D).radius = _st[i * 4 + 3]; b.position = Vector3(_st[i * 4], _st[i * 4 + 1] + 2.0, _st[i * 4 + 2]); _koerper[i] = b
	for i in _kl.size() / 7:
		var o := i * 7; var nah := absf(_kl[o] - p.x) < R and absf(_kl[o + 2] - p.z) < R
		if not nah:
			if _kl_k.has(i): _kl_frei.append(_kl_k[i]); _kl_k[i].position = Vector3(0, -500, 0); _kl_k.erase(i)
		elif not _kl_k.has(i):
			var b := StaticBody3D.new() if _kl_frei.is_empty() else _kl_frei.pop_back() as StaticBody3D
			if b.get_child_count() == 0: b.collision_layer = 2; b.collision_mask = 0; b.set_meta("surface", "forest"); var f := CollisionShape3D.new(); f.shape = BoxShape3D.new(); b.add_child(f); add_child(b)
			(b.get_child(0).shape as BoxShape3D).size = Vector3(_kl[o + 4], _kl[o + 5], _kl[o + 6]); b.transform = Transform3D(Basis(Vector3.UP, _kl[o + 3]), Vector3(_kl[o], _kl[o + 1], _kl[o + 2])); _kl_k[i] = b
func stammdichte(x: float, z: float, r: float) -> int:
	if not ok: return 0
	var n := 0
	for cz in range(clampi(int((z - r + 2048.0) / ZELLE), 0, NCZ - 1), clampi(int((z + r + 2048.0) / ZELLE), 0, NCZ - 1) + 1):
		for cx in range(clampi(int((x - r + 1536.0) / ZELLE), 0, NCX - 1), clampi(int((x + r + 1536.0) / ZELLE), 0, NCX - 1) + 1):
			for i in range(_st_i[cz * NCX + cx], _st_i[cz * NCX + cx + 1]): if Vector2(_st[i * 4] - x, _st[i * 4 + 2] - z).length_squared() < r * r: n += 1
	return n
