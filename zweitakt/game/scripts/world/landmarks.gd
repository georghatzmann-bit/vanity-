extends Node3D
## Wahrzeichen von Heimsheim (Modelle aus blender/wahrzeichen.py). Oeffentlich:
##   spot(id) -> Transform3D       Stellplatz fuers Moped (Blick -Z = Fahrtrichtung)
##   ort(id) -> Dictionary         {id, name, pos, radius, xform, zone} oder leer
##   ort_setzen(id, name, pos, radius, xform)   Treffpunkt zur Laufzeit anmelden (z. B. Innenraeume anderer Module)
##   ersetzte_gebaeude() -> Dictionary          static: Modell -> LoD2-Nummern, die das Gebaeude-Modul weglassen soll
##
## NEUER ORT = EINE ZEILE IN TABELLE. Modell mit wz_lib.schreibe(b, "name") bauen (legt name.glb/.daten.txt/.kol.txt ab), tools/import.sh, Zeile eintragen,
## danach "python3 blender/wahrzeichen.py ersetzt" (schreibt ersetzt.json und freiflaechen.json aus dieser Tabelle und den Modellen neu).
## Beispiel: {"modell": "edeka", "nah": 150, "innen": 90, "ersetzt": [1805, 2215], "zonen": {"edeka": ["Edeka", 24]}}
##   modell   Dateiname ohne Endung in assets/models/wahrzeichen/. Fehlt die Datei, wird die Zeile still uebersprungen (Zonen mit eigenem Spot bleiben).
##   nah      Sichtweite in m fuer Kleinteile (Netz-Teil "nah"); "haupt" ist immer sichtbar.
##   innen    Sichtweite in m fuer Innenraum und klares Glas, dahinter zeigt "fern" die Scheiben (0 = kein Innenraum).
##   ersetzt  Nummern aus buildings_meta.json, an deren Stelle das Modell steht (bekommen beim Backen der Gebaeude eigene Zellen).
##   zonen    id -> [Name, Radius m]: Events.zone_entered/zone_left. Mitte = Spot mit derselben id aus dem Modell (b.spot) oder aus "spots".
##   spots    optional id -> [x, z, Blick x, Blick z] in Weltkoordinaten, ergaenzt oder ueberschreibt die Spots des Modells.
##   statt    optional: Modell, das wegfaellt, sobald dieses hier vorhanden ist (z. B. neue Halle statt altem Laden).
## Jede Zeile ist zugleich gueltiges JSON (blender/wz_ersetzt.py liest sie mit): Anfuehrungszeichen lassen, kein Kommentar am Zeilenende.
const TABELLE: Array[Dictionary] = [
	{"modell": "3613", "nah": 150, "innen": 110, "ersetzt": [3613], "zonen": {"mcdonalds": ["McDonald's Heimsheim", 26]}},
	{"modell": "3614", "nah": 130, "innen": 0, "ersetzt": [3614], "zonen": {}},
	{"modell": "3616", "nah": 150, "innen": 80, "ersetzt": [3592, 3616, 3617], "zonen": {"tankstelle": ["Esso Tankstelle", 20]}},
	{"modell": "3679", "nah": 120, "innen": 0, "ersetzt": [3679], "zonen": {}},
	{"modell": "994", "nah": 150, "innen": 0, "ersetzt": [994], "zonen": {}},
	{"modell": "281", "nah": 150, "innen": 0, "ersetzt": [281], "zonen": {}},
	{"modell": "225", "nah": 160, "innen": 0, "ersetzt": [225], "zonen": {"kirche": ["Stadtkirche", 16]}},
	{"modell": "289", "nah": 150, "innen": 0, "ersetzt": [287, 288, 289], "zonen": {}},
	{"modell": "204", "nah": 110, "innen": 0, "ersetzt": [204], "zonen": {}},
	{"modell": "824", "nah": 110, "innen": 0, "ersetzt": [824], "zonen": {}},
	{"modell": "146", "nah": 110, "innen": 0, "ersetzt": [146], "zonen": {}},
	{"modell": "1281", "nah": 150, "innen": 60, "ersetzt": [1281], "zonen": {"feuerwehr": ["Freiwillige Feuerwehr", 20]}},
	{"modell": "platz", "nah": 110, "innen": 0, "ersetzt": [], "zonen": {"marktplatz": ["Marktplatz", 24]}},
	{"modell": "schilder", "nah": 220, "innen": 0, "ersetzt": [], "zonen": {}},
	{"modell": "jva", "nah": 220, "innen": 0, "ersetzt": [], "zonen": {"jva": ["JVA Heimsheim", 22]}},
	{"modell": "haendler", "nah": 130, "innen": 70, "ersetzt": [], "zonen": {"haendler": ["Zweirad-Händler, Finkenweg", 14]}},
	{"modell": "edeka", "nah": 150, "innen": 90, "ersetzt": [1805, 2215], "zonen": {"edeka": ["Edeka", 24]}},
	{"modell": "shop", "nah": 130, "innen": 85, "ersetzt": [], "zonen": {"haendler": ["Zweirad-Händler, Finkenweg", 16]}, "statt": "haendler"},
	{"modell": "rathaus", "nah": 110, "innen": 0, "ersetzt": [], "zonen": {"rathaus": ["Rathaus", 14]}},
	{"modell": "polizei", "nah": 110, "innen": 0, "ersetzt": [], "zonen": {"polizei": ["Polizei", 14]}},
	{"modell": "lidl", "nah": 130, "innen": 0, "ersetzt": [1803], "zonen": {}},
	{"modell": "hornung", "nah": 130, "innen": 0, "ersetzt": [2187], "zonen": {}},
	{"modell": "dm", "nah": 130, "innen": 0, "ersetzt": [2229], "zonen": {}},
]
const DIR := "res://assets/models/wahrzeichen/"
const SH := "res://shaders/wz_%s.gdshader"
const Himmel := preload("res://scripts/world/sky.gd")
const KARG := [.45, .38, .32, .26]          ## "niedrig" je Sparschritt der Automatik (sky.gd karg())
const STUFE := {niedrig = .45, mittel = .85, hoch = 1.0, ultra = 1.5}
var quelle := DIR                    ## Ordner der Modelle; dev/orte_studio.gd nimmt damit frisch gebaute .glb ohne Import
var orte := {}                      ## id -> {id, name, pos, radius, xform, zone}
var mats := {}
var _lichter: Array = []            ## [Light3D, Energie, Taganteil]
var _teile: Array = []              ## [MeshInstance3D, Art, nah, innen]
var _zeiger: Array = []             ## [Node3D, Umdrehung je Stunde]
var _drin := {}
var _t := 0.0
var _nacht := -1.0
var _innen := {}

func build(_world: Node3D) -> void:
	_materialien()
	var L := _aktiv()
	for m in L: ResourceLoader.load_threaded_request(DIR + str(m.modell) + ".glb")
	var t0 := Time.get_ticks_msec()
	for m in L:
		_setzen(m)
		if Time.get_ticks_msec() - t0 > 40: await get_tree().process_frame; t0 = Time.get_ticks_msec()   # Ladebalken lebt weiter, aber nicht ein Bild je Modell
	for m in TABELLE:
		for id: String in m.get("spots", {}): var q: Array = m.spots[id]; _spot(id, Vector3(q[0], Geo.height(q[0], q[1]), q[1]), Vector3(q[2], 0, q[3]))
		for id: String in m.zonen:
			if orte.has(id): orte[id].merge({name = str(m.zonen[id][0]), radius = float(m.zonen[id][1]), zone = true}, true)
	Events.time_changed.connect(_zeit); Events.graphics_changed.connect(_stufe); add_to_group("spart"); _stufe(str(Game.settings.get("preset", "hoch"))); _zeit(15.0)

## Zeilen, deren Modell da ist und nicht durch ein neueres ("statt") abgeloest wurde
static func _aktiv() -> Array[Dictionary]:
	var da: Array[Dictionary] = []; var weg := {}
	for m in TABELLE:
		if ResourceLoader.exists(DIR + str(m.modell) + ".glb"): da.append(m); weg[m.get("statt", "")] = true
	return da.filter(func(m: Dictionary) -> bool: return not weg.has(m.modell))
static func ersetzte_gebaeude() -> Dictionary:
	var d := {}
	for m in _aktiv(): if not (m.ersetzt as Array).is_empty(): d[m.modell] = m.ersetzt
	return d

## Stellplatz fuers Moped (Blick -Z = Fahrtrichtung). Unbekannt: Marktplatz-Mitte.
func spot(id: String) -> Transform3D:
	if orte.has(id): return orte[id].xform
	return Transform3D(Basis(), Vector3(15, Geo.height(15, 975) + .2, 975))
func ort(id: String) -> Dictionary: return orte.get(id, {})
func ort_setzen(id: String, name_: String, pos: Vector3, radius: float, xform: Transform3D) -> void: orte[id] = {id = id, name = name_, pos = pos, radius = radius, xform = xform, zone = true}
func _spot(id: String, p: Vector3, blick: Vector3) -> void: orte[id] = {id = id, name = id, pos = p, radius = 12.0, xform = Transform3D(Basis.looking_at(blick.normalized()), p + Vector3(0, .12, 0)), zone = false}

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
	if ResourceLoader.exists(DIR + "shop_bilder.png"):     # Shop und Edeka: eigener Bilder-Atlas, polierter Hallenboden
		var sb: Texture = load(DIR + "shop_bilder.png"); mats.shop_bild = _sh("schild", {bild = sb}); mats.shop_fahne = _sh("fahne", {bild = sb})
		var bo := ShaderMaterial.new(); bo.shader = load("res://shaders/shop_boden.gdshader"); bo.set_shader_parameter("farbe", f.farbe); bo.set_shader_parameter("rausch", r); mats.shop_boden = bo
	mats.fenster = _sh("fenster", {rausch = r}); mats.blatt = _sh("blatt", {bild = _tex("blatt.png")}); mats.stoff_d = _sh("stoff", {rausch = r}); mats.wasser = _sh("wasser", {nor = _tex("wasser_nor.jpg"), rausch = r})
	for n in ["fenster", "glas_klar", "glas_fern"]: preload("res://scripts/fx/spiegel.gd").anmelden(mats[n])      # Scheiben spiegeln Himmel und Nachbarhaeuser

func _szene(n: String) -> Node3D:
	if quelle == DIR: return (ResourceLoader.load_threaded_get(DIR + n + ".glb") as PackedScene).instantiate()
	var g := GLTFDocument.new(); var st := GLTFState.new(); g.append_from_file(quelle + n + ".glb", st); return g.generate_scene(st)
func _setzen(m: Dictionary) -> void:
	var n: String = m.modell
	var D: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(quelle + n + ".daten.txt")); var o := Vector3(D.o[0], D.o[1], D.o[2])
	var s := _szene(n); s.name = "wz_" + n; s.position = o; add_child(s)
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var art := str(mi.name).get_slice("_", 0); var me := mi.mesh; mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC if art == "haupt" else GeometryInstance3D.GI_MODE_DISABLED
		for i in me.get_surface_count():
			var w := me.surface_get_material(i).resource_name; if art == "innen" and w == "flaeche": w = "flaeche_innen"
			mi.set_surface_override_material(i, mats.get(w, mats.flaeche))
		if art == "innen" or art == "markierung" or art == "fern": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_teile.append([mi, art, float(m.nah), float(m.innen)])
		if art == "zeiger": _uhr(mi, D)
	_kollision(s, D, n); _licht(s, D)
	if n == "3616": add_child((load("res://scripts/world/zapfsaeule.gd") as GDScript).new())          # Pistolen, Schlaeuche und Anzeigen der Esso
	for id in D.get("spots", {}):
		var q: Dictionary = D.spots[id]; _spot(id, Vector3(q.x, q.y if q.has("y") else Geo.height(q.x, q.z), q.z), Vector3(q.dx, 0, q.dz))
	if D.has("sonde"):
		var k: Array = D.sonde; var rp := ReflectionProbe.new(); rp.position = Vector3(k[0], k[1], k[2]); rp.size = Vector3(k[3], k[4], k[5]); rp.interior = true; rp.box_projection = true; rp.enable_shadows = false; rp.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		rp.ambient_color = Color(1.0, .90, .78); rp.ambient_color_energy = .55; rp.rotation.y = k[6]; rp.max_distance = 60.0; rp.mesh_lod_threshold = 4.0; rp.cull_mask = 1; s.add_child(rp); _innen[n] = rp

func _kollision(s: Node3D, D: Dictionary, n: String) -> void:
	if D.kol.is_empty(): return
	var F := FileAccess.get_file_as_bytes(quelle + n + ".kol.txt").to_float32_array(); var i := 0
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

var _preset := "hoch"
func sparen() -> void: if _preset == "niedrig": _stufe(_preset)
func _stufe(p: String) -> void:
	_preset = p; var f: float = STUFE.get(p, 1.0) if p != "niedrig" else KARG[clampi(Himmel.karg(), 0, KARG.size() - 1)]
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
	_t = 0.0; var pl: Node3D = Game.ich()
	if pl == null or not is_instance_valid(pl) or not pl.is_inside_tree(): return
	var p := pl.global_position
	for id in orte:
		var o: Dictionary = orte[id]
		if not o.zone: continue
		var a := Vector2(p.x - o.pos.x, p.z - o.pos.z).length(); var r: float = o.radius
		if not _drin.has(id) and a < r: _drin[id] = true; Events.zone_entered.emit(id, {name = o.name, pos = o.pos})
		elif _drin.has(id) and a > r + 3.0: _drin.erase(id); Events.zone_left.emit(id)
