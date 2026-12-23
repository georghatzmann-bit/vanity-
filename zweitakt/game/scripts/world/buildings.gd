extends Node3D
## Alle Heimsheimer Gebaeude (LoD2 + Fassaden). Daten: baked/buildings_*.res (tools/bake_buildings.py -> dev/bake_buildings.gd).
## Nahstufe (64-m-Zellen: Waende mit echten Fensteroeffnungen, Dach) + Einbauteile als MultiMesh (32 m) <-> Fernstufe (128 m, 1 Zeichenaufruf).
const B := "res://baked/buildings_"
## Wahrzeichen-Modell -> Gebaeude, die es ersetzt (nur wenn die .glb da ist)
const SONDER := {3613: [3613], 3616: [3616, 3592, 3617], 3679: [3679], 994: [994], 281: [281], 225: [225], 289: [287, 288, 289], 204: [204], 824: [824], 146: [146], 1281: [1281]}
const WEITE := {niedrig = 150.0, mittel = 185.0, hoch = 225.0, ultra = 330.0}       ## Wechsel Nah/Fern (Abstand Kachelmitte)
const KLEIN := {niedrig = .55, mittel = .75, hoch = 1.0, ultra = 1.6}
const SICHT := {traufe_pfanne = 85.0, traufe_biber = 85.0, traufe_falz = 85.0, first = 120.0, ortgang = 110.0, schild = 90.0, schuessel = 130.0}
var m_wand: ShaderMaterial
var m_dach: ShaderMaterial
var m_fern: ShaderMaterial
var m_teil: ShaderMaterial
var tueren := {}                    ## Gebaeudeindex (String) -> [x, y, z, nx, nz] Platz vor der Haustuer
var _fern := {}                     ## Vector2i -> MeshInstance3D
var _klein: Array = []              ## [MultiMeshInstance3D, Reichweite]
var _nah: Array = []
var _skip := {}
var _t := 0

func build(_world: Node3D) -> void:
	if not ResourceLoader.exists(B + "lage.res"): push_warning("Gebaeude nicht gebacken (tools/bake_all.sh)"); return
	if not ProjectSettings.has_setting("shader_globals/night"): RenderingServer.global_shader_parameter_add("night", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	for i in SONDER: if ResourceLoader.exists("res://assets/models/wahrzeichen/%d.glb" % i): for q in SONDER[i]: _skip["S%d" % q] = true
	for n in ["nah0", "nah1", "nah2", "nah3", "fern", "lage", "teile", "tex_alb", "tex_nor", "tex_orm", "dachatlas"]: ResourceLoader.load_threaded_request(B + n + ".res", "", false)
	_t = Time.get_ticks_msec(); await get_tree().process_frame
	var L: Resource = hol("lage"); zeit("lage"); material_bauen(L); tueren = L.get_meta("tueren"); zeit("material")
	# Fernstufe zuerst: sie ist Sichtbarkeits-Elternteil der Nahzellen
	for z in hol("fern").get_meta("zellen"):
		if _skip.has(str(z.i)): continue
		var mi := MeshInstance3D.new(); mi.mesh = z.netz; z.netz.surface_set_material(0, m_fern); mi.position = z.o; mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC; add_child(mi); _fern[schluessel(z.i, z.j)] = mi
	zeit("fern")
	for q in 4:
		for z in hol("nah%d" % q).get_meta("zellen"):
			if _skip.has(str(z.i)): continue
			var mi := MeshInstance3D.new(); var me: ArrayMesh = z.netz; mi.mesh = me; mi.position = z.o
			for s in z.flaechen.size(): me.surface_set_material(s, m_dach if z.flaechen[s] == "dach" else m_wand)
			eltern(mi, z.i, z.j, 2); _nah.append(mi)
	zeit("nah"); teile_setzen(L); zeit("teile"); kollision(L); zeit("kollision")
	Events.graphics_changed.connect(qualitaet); qualitaet(str(Game.settings.get("preset", "hoch")))

func zeit(was: String) -> void:
	if OS.has_environment("ZT_ZEIT"): print("  [Gebaeude] %s %d ms" % [was, Time.get_ticks_msec() - _t])
	_t = Time.get_ticks_msec()
func hol(n: String) -> Resource: return ResourceLoader.load_threaded_get(B + n + ".res")
func feld(n: String) -> Texture2DArray:
	var L: Array[Image] = []; L.assign(hol(n).get_meta("bilder")); var a := Texture2DArray.new(); a.create_from_images(L); return a
func schluessel(i, j) -> Variant: return i if i is String else Vector2i(int(i), int(j))
func eltern(n: GeometryInstance3D, i, j, teiler: int) -> void:
	var k = i if i is String else Vector2i(int(i) / teiler, int(j) / teiler)
	add_child(n)
	if _fern.has(k): n.visibility_parent = n.get_path_to(_fern[k])
static func farbe(h: String) -> Vector3: var c := Color(h).srgb_to_linear(); return Vector3(c.r, c.g, c.b)

func material_bauen(L: Resource) -> void:
	var alb := feld("tex_alb"); var nor := feld("tex_nor"); var orm := feld("tex_orm"); var atl := hol("dachatlas"); var M := []
	for n in ["wand", "dach", "fern", "teil"]:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/bld_%s.gdshader" % n); m.set_shader_parameter("t_alb", alb); m.set_shader_parameter("t_nor", nor); m.set_shader_parameter("t_orm", orm); m.set_shader_parameter("dachatlas", atl); M.append(m)
	m_wand = M[0]; m_dach = M[1]; m_fern = M[2]; m_teil = M[3]
	for n in [["raeume", "raeume"], ["schrift", "schilder"], ["ziffern", "ziffern"]]: if ResourceLoader.exists(B + n[1] + ".res"): m_teil.set_shader_parameter(n[0], load(B + n[1] + ".res"))
	m_teil.set_shader_parameter("pal_rahmen", PackedVector3Array(L.get_meta("rahmen").map(farbe))); m_teil.set_shader_parameter("pal_akzent", PackedVector3Array(L.get_meta("akzent").map(farbe)))

func teile_setzen(L: Resource) -> void:
	var F: PackedFloat32Array = L.get_meta("lage"); var N: Array = L.get_meta("namen"); var T: Dictionary = hol("teile").get_meta("teile")
	for k in T: T[k].surface_set_material(0, m_teil)
	for z in L.get_meta("teile"):
		if _skip.has(str(z.i)): continue
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; var e := Vector3(z.e[0], z.e[1], z.e[2]); mm.custom_aabb = AABB(-e, e * 2.0)
		var n: String = N[int(z.t)]; mm.mesh = T[n]; mm.instance_count = int(z.n); var o := int(z.off) / 4; mm.buffer = F.slice(o, o + int(z.n) * 20)
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.position = Vector3(z.o[0], z.o[1], z.o[2]); eltern(mi, z.i, z.j, 4)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n in ["balkon", "kamin", "haustuer", "schaufenster", "klima", "schuessel"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if SICHT.has(n): _klein.append([mi, SICHT[n]])

func kollision(L: Resource) -> void:
	for z in L.get_meta("koll"):
		if _skip.has(str(z.i)): continue
		var s := ConcavePolygonShape3D.new(); s.set_faces(z.flaechen); var c := CollisionShape3D.new(); c.shape = s; var b := StaticBody3D.new(); b.collision_layer = 2; b.collision_mask = 0; b.set_meta("surface", "concrete"); b.position = z.o; b.add_child(c); add_child(b)
		if z.ov.size():
			var o := ArrayOccluder3D.new(); o.set_arrays(z.ov, z.oi); var oi := OccluderInstance3D.new(); oi.occluder = o; oi.position = z.o; add_child(oi)

func qualitaet(p: String) -> void:
	var w: float = WEITE.get(p, 225.0)
	for f in _fern.values(): f.visibility_range_begin = w; f.visibility_range_begin_margin = 6.0
	for k in _klein: k[0].visibility_range_end = k[1] * KLEIN.get(p, 1.0) + 16.0; k[0].visibility_range_end_margin = 4.0
