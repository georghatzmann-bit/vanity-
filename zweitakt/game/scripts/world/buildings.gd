extends Node3D
## Alle Heimsheimer Gebaeude (LoD2 + Fassaden). Daten: baked/buildings_*.res (tools/bake_buildings.py -> dev/bake_buildings.gd).
## Nahstufe (64-m-Zellen: Waende mit echten Fensteroeffnungen, Dach) + Einbauteile als MultiMesh (32 m) <-> Fernstufe (128 m, 1 Zeichenaufruf).
const B := "res://baked/buildings_"
const WZ := "res://assets/models/wahrzeichen/"
## Wahrzeichen-Modell -> Gebaeude, die es ersetzt. Es gilt ersetzt.json (blender/wz_ersetzt.py); diese Liste nur, falls die Datei fehlt.
const SONDER := {3613: [3613], 3616: [3616, 3592, 3617], 3679: [3679], 994: [994], 281: [281], 225: [225], 289: [287, 288, 289], 204: [204], 824: [824], 146: [146], 1281: [1281]}
const WEITE := {niedrig = 100.0, mittel = 165.0, hoch = 200.0, ultra = 250.0}       ## Wechsel Nah/Fern (Abstand Kachelmitte)
const Spiegel := preload("res://scripts/fx/spiegel.gd")
const BLENDE := 14.0                 ## halbe Breite der Ueberblendung in m
const Himmel := preload("res://scripts/world/sky.gd")
## Sparschritte der Automatik auf "niedrig" (sky.gd karg()): Wechsel Nah/Fern, Reichweite kleiner Teile
const KARG := [[100.0, .42], [88.0, .34], [74.0, .28], [60.0, .22]]
const KLEIN := {niedrig = .42, mittel = .75, hoch = 1.0, ultra = 1.6}
## Nur auf "niedrig" schon frueher weg: sitzen auf der Wand oder dem Dach und lassen kein Loch
const SICHT_TIEF := {kamin = 75.0, dachfenster = 65.0, klima = 40.0, lichtkuppel = 55.0}
var _tief: Array = []; var _stumm: Array[GeometryInstance3D] = []; var _preset := "hoch"
var _werfer: Array[GeometryInstance3D] = []; var _wirft := true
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
var _einzeln := {}                  ## "S<index>" -> Knoten dieses Gebaeudes
var _t := 0
var _spiegel: Node; var _stunde := -9.0

func build(welt: Node3D) -> void:
	if not ResourceLoader.exists(B + "lage.res"): push_warning("Gebaeude nicht gebacken (tools/bake_all.sh)"); return
	if not ProjectSettings.has_setting("shader_globals/night"): RenderingServer.global_shader_parameter_add("night", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	_skip = ersetzt()
	for n in ["nah0", "nah1", "nah2", "nah3", "fern", "lage", "teile", "tex_alb", "tex_nor", "tex_orm", "dachatlas", "umfeld"]: if ResourceLoader.exists(B + n + ".res"): ResourceLoader.load_threaded_request(B + n + ".res", "", false)
	_t = Time.get_ticks_msec(); await get_tree().process_frame; const ZL := preload("res://scripts/core/zeitlinie.gd")
	for n: String in ["lage", "fern", "nah0", "nah1", "nah2", "nah3", "teile", "tex_alb", "tex_nor", "tex_orm", "dachatlas"]:          # warten, ohne das Ladebild anzuhalten: hol() blockiert sonst, bis die Datei da ist
		while ResourceLoader.load_threaded_get_status(B + n + ".res") == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await get_tree().process_frame
	var L: Resource = hol("lage"); zeit("lage"); material_bauen(L); tueren = L.get_meta("tueren"); zeit("material"); await ZL.atmen(self)
	_spiegel = Spiegel.starten(self, _himmel(welt), await umfeld())
	# Fernstufe zuerst: sie ist Sichtbarkeits-Elternteil der Nahzellen
	for z in hol("fern").get_meta("zellen"):
		if _skip.has(str(z.i)): continue
		var mi := MeshInstance3D.new(); mi.mesh = z.netz; z.netz.surface_set_material(0, m_fern); mi.position = z.o; mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC; var ab: AABB = z.netz.get_aabb(); var e := ab.position.abs().max(ab.end.abs()); mi.custom_aabb = AABB(-e, e * 2.0); add_child(mi); _fern[schluessel(z.i, z.j)] = mi; merken(z.i, mi)
	zeit("fern")
	for q in 4:
		await ZL.atmen(self)
		for z in hol("nah%d" % q).get_meta("zellen"):
			if _skip.has(str(z.i)): continue
			var mi := MeshInstance3D.new(); var me: ArrayMesh = z.netz; mi.mesh = me; mi.position = z.o
			for s in z.flaechen.size(): me.surface_set_material(s, m_dach if z.flaechen[s] == "dach" else m_wand)
			eltern(mi, z.i, z.j, 2); _nah.append(mi)
	zeit("nah"); await ZL.atmen(self); ZL.notiz("Hausteile"); teile_setzen(L); zeit("teile"); await ZL.atmen(self); ZL.notiz("Hauswaende"); kollision(L); zeit("kollision"); await ZL.atmen(self)
	Events.time_changed.connect(_uhr); _uhr(float(Game.state.get("hour", 15.0)) if Game.state else 15.0)
	add_to_group("spart"); Events.graphics_changed.connect(qualitaet); qualitaet(str(Game.settings.get("preset", "hoch")))

## Himmel suchen: im Spiel world.sys.sky, auf Buehnen ein Geschwisterknoten
static func _himmel(w: Node) -> Node:
	if w and w.get("sys") is Dictionary and w.sys.get("sky") is Node: return w.sys.sky
	if w: for k in w.get_children(): if k.has_method("sonne_richtung"): return k
	return null
func umfeld() -> Resource:
	if not ResourceLoader.exists(B + "umfeld.res"): return null          # alte Backdaten: Fenster spiegeln dann nur den Himmel
	while ResourceLoader.load_threaded_get_status(B + "umfeld.res") == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await get_tree().process_frame
	return hol("umfeld")
## Uhrzeit fuer die Lichter in den Haeusern (bld_lib licht_an)
func _uhr(h: float) -> void:
	if absf(h - _stunde) < .02: return
	_stunde = h; Spiegel.setzen("stunde", h)
## Gebaeude, die ein Wahrzeichen-Modell ersetzt: {"S<index>": true}. Ein Haus faellt nur weg, wenn das Modell wirklich da ist.
static func ersetzt() -> Dictionary:
	var L = SONDER; var D := {}
	if FileAccess.file_exists(WZ + "ersetzt.json"): L = JSON.parse_string(FileAccess.get_file_as_string(WZ + "ersetzt.json"))
	if L is Array:
		var A := {}; for i in L: A[str(int(i))] = [i]
		for i in SONDER: A[str(i)] = SONDER[i]; for q in SONDER[i]: if q != i: A.erase(str(q))
		L = A
	for m in L: if ResourceLoader.exists(WZ + str(m) + ".glb"): for q in L[m]: D["S%d" % int(q)] = true
	return D
## Einzelnes Gebaeude aus-/einblenden samt Kollision (nur Gebaeude mit eigener Zelle: ersetzt.json, 1805, 2215, 3614)
func zeigen(index: int, an: bool) -> void:
	for n in _einzeln.get("S%d" % index, []):
		if n is StaticBody3D: n.process_mode = Node.PROCESS_MODE_INHERIT if an else Node.PROCESS_MODE_DISABLED; n.collision_layer = 2 if an else 0
		n.visible = an

func zeit(was: String) -> void:
	if OS.has_environment("ZT_ZEIT"): print("  [Gebaeude] %s %d ms" % [was, Time.get_ticks_msec() - _t])
	_t = Time.get_ticks_msec()
func hol(n: String) -> Resource: return ResourceLoader.load_threaded_get(B + n + ".res")
func feld(n: String) -> Texture2DArray:
	return preload("res://scripts/core/bilder_lader.gd").feld(B + n + ".res")
func schluessel(i, j) -> Variant: return i if i is String else Vector2i(int(i), int(j))
func merken(i, n: Node) -> void: if i is String: _einzeln.get_or_add(i, []).append(n)
func eltern(n: GeometryInstance3D, i, j, teiler: int) -> void:
	var k = i if i is String else Vector2i(int(i) / teiler, int(j) / teiler); merken(i, n)
	add_child(n)
	if _fern.has(k): n.visibility_parent = n.get_path_to(_fern[k])
static func farbe(h: String) -> Vector3: var c := Color(h).srgb_to_linear(); return Vector3(c.r, c.g, c.b)

func material_bauen(L: Resource) -> void:
	var alb := feld("tex_alb"); var nor := feld("tex_nor"); var orm := feld("tex_orm"); var atl := hol("dachatlas"); var M := []
	for n in ["wand", "dach", "fern", "teil"]:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/bld_%s.gdshader" % n); m.set_shader_parameter("t_alb", alb); m.set_shader_parameter("t_nor", nor); m.set_shader_parameter("t_orm", orm); m.set_shader_parameter("dachatlas", atl); M.append(m)
	m_wand = M[0]; m_dach = M[1]; m_fern = M[2]; m_teil = M[3]
	Spiegel.anmelden(m_teil); Spiegel.anmelden(m_fern)
	for n in [["raeume", "raeume"], ["schrift", "schilder"]]: if ResourceLoader.exists(B + n[1] + ".res"): m_teil.set_shader_parameter(n[0], load(B + n[1] + ".res"))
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
		if n in ["haustuer", "schaufenster", "klima", "schuessel"]: _werfer.append(mi)
		if SICHT.has(n): _klein.append([mi, SICHT[n]])
		if SICHT_TIEF.has(n): _tief.append([mi, SICHT_TIEF[n]])
		if n in ["balkon", "kamin"]: _stumm.append(mi)

func kollision(L: Resource) -> void:
	for z in L.get_meta("koll"):
		if _skip.has(str(z.i)): continue
		var s := ConcavePolygonShape3D.new(); s.set_faces(z.flaechen); var c := CollisionShape3D.new(); c.shape = s; var b := StaticBody3D.new(); b.collision_layer = 2; b.collision_mask = 0; b.set_meta("surface", "concrete"); b.position = z.o; b.add_child(c); add_child(b); merken(z.i, b)
		if z.ov.size():
			var o := ArrayOccluder3D.new(); o.set_arrays(z.ov, z.oi); var oi := OccluderInstance3D.new(); oi.occluder = o; oi.position = z.o; add_child(oi); merken(z.i, oi)

## Wechsel Nah-/Fernstufe (Abstand zur Kachelmitte in m)
func grenze(w: float) -> void:
	# Weich ueberblenden: Fernstufe blendet sich ein, solange die Nahstufe noch voll dasteht (Kinder ueber visibility_parent)
	for f in _fern.values(): f.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF; f.visibility_range_begin = w; f.visibility_range_begin_margin = BLENDE
func sparen() -> void: if _preset == "niedrig": qualitaet(_preset)
func qualitaet(p: String) -> void:
	var tief := p == "niedrig"; var k2: Array = KARG[clampi(Himmel.karg(), 0, KARG.size() - 1)] if tief else [WEITE.get(p, 225.0), KLEIN.get(p, 1.0)]; grenze(k2[0])
	if tief or _preset == "niedrig":
		for q in [[m_wand, "wand"], [m_dach, "dach"]]: if q[0]: q[0].shader = load("res://shaders/bld_%s%s.gdshader" % [q[1], "_spar" if tief else ""])          # ohne Putzrelief und mit einfachem Rauschen
		for m in _stumm: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tief else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for q in _tief: q[0].visibility_range_end = q[1] * k2[1] / .42 + 16.0 if tief else 0.0; q[0].visibility_range_end_margin = 6.0 if tief else 0.0; q[0].visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if tief else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	_preset = p
	var wirft := p == "ultra"                                              # Tueren, Schaufenster, Klimakaesten: der Schatten ist kaum zu sehen, kostet aber je Schattenstufe einen Zeichenaufruf
	if wirft != _wirft: _wirft = wirft; for m in _werfer: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if wirft else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in _klein: k[0].visibility_range_end = k[1] * float(k2[1]) + 16.0; k[0].visibility_range_end_margin = 6.0; k[0].visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF          # weich, sonst springen Schilder, Schuesseln und Firste kachelweise ins Bild
