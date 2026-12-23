extends Node3D
## Wahrzeichen von Heimsheim (Modelle aus blender/wahrzeichen.py). Oeffentlich: spot(id) -> Transform3D, ort(id) -> Dictionary, ERSETZT.
const DIR := "res://assets/models/wahrzeichen/"
const SH := "res://shaders/wz_%s.gdshader"
## Modelle: Datei, Reichweite nah, Reichweite innen
const MODELLE := [["3613", 150.0, 110.0], ["3616", 150.0, 80.0], ["3679", 120.0, 0.0], ["994", 150.0, 0.0], ["281", 150.0, 0.0], ["225", 160.0, 0.0], ["289", 150.0, 0.0], ["204", 110.0, 0.0], ["824", 110.0, 0.0], ["146", 110.0, 0.0],
	["1281", 150.0, 60.0], ["platz", 110.0, 0.0], ["schilder", 220.0, 0.0], ["jva", 220.0, 0.0], ["haendler", 130.0, 70.0], ["schmiede", 130.0, 70.0]]
## LoD2-Gebaeude, die das Gebaeude-Modul weglassen soll
const ERSETZT := [146, 204, 225, 281, 287, 288, 289, 824, 994, 1281, 3592, 3613, 3616, 3617, 3679]
## Treffpunkte: Name, Radius (Position kommt aus dem Stellplatz des Modells)
const ORTE := {mcdonalds = ["McDonald's Heimsheim", 26.0], tankstelle = ["Esso Tankstelle", 20.0], haendler = ["Zweirad-Händler, Finkenweg", 14.0], werkstatt = ["2-TAKT SCHMIEDE", 14.0],
	marktplatz = ["Marktplatz", 24.0], feuerwehr = ["Freiwillige Feuerwehr", 20.0], jva = ["JVA Heimsheim", 22.0], kirche = ["Stadtkirche", 16.0]}
const STUFE := {niedrig = .6, mittel = .85, hoch = 1.0, ultra = 1.5}
var orte := {}                      ## id -> {name, pos, radius, xform}
var mats := {}
var _lichter: Array = []            ## [Light3D, Energie, Taganteil]
var _teile: Array = []              ## [MeshInstance3D, Art, nah, innen]
var _zeiger: Array = []             ## [Node3D, Umdrehung je Stunde]
var _drin := {}
var _t := 0.0
var _nacht := -1.0
var _innen := {}

func build(world: Node3D) -> void:
	_materialien()
	for m in MODELLE:
		if ResourceLoader.exists(DIR + m[0] + ".glb"): ResourceLoader.load_threaded_request(DIR + m[0] + ".glb")
	for m in MODELLE:
		if not ResourceLoader.exists(DIR + m[0] + ".glb"): continue
		_setzen(m); await get_tree().process_frame
	for id in ORTE:
		if not orte.has(id): continue
		orte[id].name = ORTE[id][0]; orte[id].radius = ORTE[id][1]
	Events.time_changed.connect(_zeit); Events.graphics_changed.connect(_stufe); _stufe(str(Game.settings.get("preset", "hoch"))); _zeit(15.0)

## Stellplatz fuers Moped (Blick -Z = Fahrtrichtung). Unbekannt: Marktplatz-Mitte.
func spot(id: String) -> Transform3D:
	if orte.has(id): return orte[id].xform
	return Transform3D(Basis(), Vector3(15, Geo.height(15, 975) + .2, 975))
func ort(id: String) -> Dictionary: return orte.get(id, {})

func _sh(n: String, p := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load(SH % n)
	for k in p: m.set_shader_parameter(k, p[k])
	return m
func _tex(n: String) -> Texture: return load(DIR + "tex/" + n)
func _materialien() -> void:
	var L: Array = JSON.parse_string(FileAccess.get_file_as_string(DIR + "tex/lagen.txt")); var a := PackedVector4Array(); var b := PackedVector4Array(); var c := PackedVector4Array()
	for q in L: a.append(Vector4(q[1], q[2], q[3], q[4])); b.append(Vector4(q[5], q[6], q[7], 0)); c.append(Vector4(q[8], q[9], 0, 0))
	while a.size() < 56: a.append(Vector4()); b.append(Vector4()); c.append(Vector4())
	var r := _tex("rauschen.png"); var f := {farbe = _tex("lagen_farbe.jpg"), nra = _tex("lagen_nra.webp"), rausch = r, pa = a, pb = b, pc = c}
	mats.flaeche = _sh("flaeche", f); f = f.duplicate(); f.innen = 1.0; mats.flaeche_innen = _sh("flaeche", f)
	mats.schilder = _sh("schild", {bild = _tex("schilder.png")}); mats.fahne = _sh("fahne", {bild = _tex("schilder.png")}); mats.glas_klar = _sh("glas"); mats.glas_fern = _sh("glas_fern", {rausch = r})
	mats.fenster = _sh("fenster", {rausch = r}); mats.blatt = _sh("blatt", {bild = _tex("blatt.png")}); mats.stoff_d = _sh("stoff", {rausch = r}); mats.wasser = _sh("wasser", {nor = _tex("wasser_nor.jpg"), rausch = r})

func _setzen(m: Array) -> void:
	var D: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + m[0] + ".daten.txt")); var o := Vector3(D.o[0], D.o[1], D.o[2])
	var s: Node3D = (ResourceLoader.load_threaded_get(DIR + m[0] + ".glb") as PackedScene).instantiate(); s.name = "wz_" + m[0]; s.position = o; add_child(s)
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var art := str(mi.name).get_slice("_", 0); var me := mi.mesh; mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC if art == "haupt" else GeometryInstance3D.GI_MODE_DISABLED
		for i in me.get_surface_count():
			var n := me.surface_get_material(i).resource_name; if art == "innen" and n == "flaeche": n = "flaeche_innen"
			mi.set_surface_override_material(i, mats.get(n, mats.flaeche))
		if art == "innen" or art == "markierung" or art == "fern": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_teile.append([mi, art, m[1], m[2]])
		if art == "zeiger": _uhr(mi, D)
	_kollision(s, D, m[0]); _licht(s, D)
	for id in D.get("spots", {}):
		var q: Dictionary = D.spots[id]; var p := Vector3(q.x, q.y if q.has("y") else Geo.height(q.x, q.z), q.z); var v := Vector3(q.dx, 0, q.dz).normalized()
		orte[id] = {id = id, name = id, pos = p, radius = 12.0, xform = Transform3D(Basis.looking_at(v), p + Vector3(0, .12, 0))}
	if D.has("sonde"):
		var k: Array = D.sonde; var rp := ReflectionProbe.new(); rp.position = Vector3(k[0], k[1], k[2]); rp.size = Vector3(k[3], k[4], k[5]); rp.interior = true; rp.box_projection = true; rp.enable_shadows = false; rp.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		rp.ambient_color = Color(1.0, .90, .78); rp.ambient_color_energy = .55; rp.rotation.y = k[6]; rp.max_distance = 60.0; rp.mesh_lod_threshold = 4.0; rp.cull_mask = 1; s.add_child(rp); _innen[m[0]] = rp

func _kollision(s: Node3D, D: Dictionary, n: String) -> void:
	if D.kol.is_empty(): return
	var F := FileAccess.get_file_as_bytes(DIR + n + ".kol.txt").to_float32_array(); var i := 0
	for k in D.kol:
		var P := PackedVector3Array(); P.resize(int(k[1]))
		for v in int(k[1]): P[v] = Vector3(F[i], F[i + 1], F[i + 2]); i += 3
		var sh := ConcavePolygonShape3D.new(); sh.set_faces(P); var b := StaticBody3D.new(); var c := CollisionShape3D.new(); c.shape = sh; b.add_child(c); var t := str(k[0]).trim_prefix("kol").trim_prefix("_")
		b.collision_layer = 2 if t == "" else 1; b.collision_mask = 0; b.set_meta("surface", "concrete" if t == "" else t); s.add_child(b)

func _licht(s: Node3D, D: Dictionary) -> void:
	for q in D.lichter:
		var l: Light3D
		if q.a == "spot": var sp := SpotLight3D.new(); sp.spot_range = q.r; sp.spot_angle = q.w; sp.spot_attenuation = 1.1; sp.spot_angle_attenuation = .7; l = sp
		else: var om := OmniLight3D.new(); om.omni_range = q.r; om.omni_attenuation = 1.25; l = om
		l.position = Vector3(q.p[0], q.p[1], q.p[2]); s.add_child(l); l.light_color = Color(q.c[0], q.c[1], q.c[2]).linear_to_srgb(); l.shadow_enabled = q.s; l.distance_fade_enabled = true; l.distance_fade_begin = 95.0; l.distance_fade_length = 30.0; l.distance_fade_shadow = 35.0; l.light_specular = .5
		if q.has("z"): var z := Vector3(q.z[0], q.z[1], q.z[2]); l.look_at_from_position(l.global_position, s.to_global(z), Vector3.RIGHT if absf((z - l.position).normalized().y) > .95 else Vector3.UP)
		_lichter.append([l, float(q.e), float(q.t)])

func _uhr(mi: MeshInstance3D, D: Dictionary) -> void:
	# Zeiger: Modell "zeiger_<nr>_<h|m>"; Drehpunkt und Achse in D.uhren
	var t := str(mi.name).split("_"); var u: Array = D.uhren[int(t[1])]; var g := Node3D.new(); var p := mi.get_parent(); p.add_child(g); g.position = Vector3(u[0], u[1], u[2]); mi.reparent(g, false); mi.position = -g.position
	_zeiger.append([g, Vector3(u[3], u[4], u[5]), 1.0 / 12.0 if t[2] == "h" else 1.0])

func _zeit(h: float) -> void:
	for z in _zeiger: (z[0] as Node3D).basis = Basis(z[1], -TAU * fposmod(h * float(z[2]), 1.0))
	var n := 1.0 - smoothstep(5.8, 7.4, h) * (1.0 - smoothstep(19.6, 21.0, h))
	if absf(n - _nacht) < .004: return
	_nacht = n
	for l in _lichter:
		var e := float(l[1]) * lerpf(float(l[2]), 1.0, n); (l[0] as Light3D).light_energy = e; (l[0] as Light3D).visible = e > .02
	for r in _innen.values(): (r as ReflectionProbe).ambient_color_energy = lerpf(.7, .5, n)

func _stufe(p: String) -> void:
	var f: float = STUFE.get(p, 1.0)
	for t in _teile:
		var mi: MeshInstance3D = t[0]
		match t[1]:
			"nah": mi.visibility_range_end = t[2] * f; mi.visibility_range_end_margin = 6.0
			"zeiger": mi.visibility_range_end = 350.0 * f
			"innen", "glas": mi.visibility_range_end = maxf(t[3] * f, 40.0); mi.visibility_range_end_margin = 0.0
			"fern": mi.visibility_range_begin = maxf(t[3] * f, 40.0)
			"haupt": mi.visibility_range_end = 0.0
	for r in _innen.values(): (r as ReflectionProbe).visible = p != "niedrig"
	for l in _lichter: (l[0] as Light3D).distance_fade_begin = 95.0 * f

func _process(d: float) -> void:
	_t += d
	if _t < .2: return
	_t = 0.0; var pl: Node3D = Game.player
	if pl == null or not is_instance_valid(pl) or not pl.is_inside_tree(): return
	var p := pl.global_position
	for id in orte:
		if not ORTE.has(id): continue
		var o: Dictionary = orte[id]; var a := Vector2(p.x - o.pos.x, p.z - o.pos.z).length(); var r: float = o.radius
		if not _drin.has(id) and a < r: _drin[id] = true; Events.zone_entered.emit(id, {name = o.name, pos = o.pos})
		elif _drin.has(id) and a > r + 3.0: _drin.erase(id); Events.zone_left.emit(id)
