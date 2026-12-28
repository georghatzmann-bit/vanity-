extends Node3D
## SPÄTSCHICHT: versteckte Werkstatt unter dem weißen Schuppen hinter dem McDonald's (Gebäude 3614).
## Ablauf: vor dem Schuppen zweimal hupen -> Rolltor -> reinfahren -> Tor zu -> Aufzug (Rütteln, Licht läuft am Sehschlitz vorbei) -> Raum bei y = -50.
## Unten wieder zweimal hupen -> Hebebühne runter, Drehteller, Aufzug, raus. Modelle: blender/wz_spaetschicht.py. (y = -50 statt tiefer: bike.gd holt Mopeds unter -60 zurück.)
##
##   build(world)                       einmal nach der Welt (main.gd)
##   open() / close()                   Werkstatt-Menü auf/zu: lädt den Raum, Bühne hoch/runter. Geht auch aus dem Hauptmenü, ohne dass ein Moped unten steht
##   platz() -> Transform3D             Stellplatz auf der Hebebühne (Bodenpunkt des Mopeds, -Z = vorn), folgt der Bühne
##   camera_for(slot) -> Transform3D    Kamera für einen Teile-Platz (gedacht für FOV = SICHT); "" = Überblick
##   arbeite(slot, wer, sekunden)       toni|jessi|olaf geht hin und schraubt ("" = wer zuständig ist); await möglich
##   mitarbeiter() -> Array             [{id, name, rolle, knoten, stufe, rabatt, arbeitet}]
##   versteckt() -> bool                Tor zu und Moped drin: niemand sucht hier
##   drin() -> bool                     Moped steht unten im Raum
##   hupen()                            zählt wie einmal Hupe (Tests, Menü-Knopf "Hochfahren": zweimal rufen oder hoch())
##   hoch()                             sofort zurück nach oben
##   stimmung(n)                        "arbeit" | "nacht" | "" = richtet sich nach der Uhr
##   lohn(slot, basis) -> int           Arbeitslohn mit Rabatt der zuständigen Person · rabatt() -> 0..0.35
##   nachtangebote() -> Array           22 bis 5 Uhr: [{id, wer, art, slot, titel, text, alt, preis}] · annehmen(id) -> bool
##   spruch(wer, lage)                  eine Zeile aus crew_texte.gd sagen
## Signale: angekommen() · abgefahren() · fertig_gearbeitet(slot, wer)
signal angekommen
signal abgefahren
signal fertig_gearbeitet(slot: String, wer: String)
const DIR := "res://assets/models/wahrzeichen/"
const LM := preload("res://scripts/world/landmarks.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const MITTE := Vector3(517.84, 55.12, -1228.15)      ## Kabinenmitte oben, Höhe des Schuppenbodens
const TIEFE := 105.12                                 ## Weg nach unten
const TB := 1.35
const TH := 2.15
const LAMELLE := .0884                                ## Teilung; die Lamelle ist 1 mm höher, damit keine Fugen aufblitzen
const BUEHNE := Vector3(0, 0, -6.3)                   ## Mitte der Hebebühne, von der Kabine aus
const HUB := .46
const SICHT := 46.0
const LADEN := 170.0
const WEG := 280.0
var _fern_seit := 0
enum Z { ZU, AUF, EIN, SCHLUSS, RUNTER, RAUS_U, DRIN, REIN_U, SCHLUSS_U, HOCH, AUF_O, RAUS }
const CREW := "res://scripts/shop/crew.gd"
const FIGUR := "res://assets/models/figuren/"
const TEXTE := "res://scripts/shop/crew_texte.gd"
const HANDEL := "res://scripts/shop/spaet_handel.gd"

class Tor extends Node3D:
	var offen := 0.0; var _mm: MultiMesh; var _s: MeshInstance3D; var _k: CollisionShape3D; var _b: StaticBody3D; var n := int(ceil(TH / LAMELLE))
	func baue(lam: Mesh, schw: Mesh, mat: Material) -> void:
		_mm = MultiMesh.new(); _mm.transform_format = MultiMesh.TRANSFORM_3D; _mm.mesh = lam; _mm.instance_count = n
		var mi := MultiMeshInstance3D.new(); mi.multimesh = _mm; mi.material_override = mat; mi.custom_aabb = AABB(Vector3(-1.5, -.1, -.1), Vector3(3, 2.5, .2)); add_child(mi)
		_s = MeshInstance3D.new(); _s.mesh = schw; _s.material_override = mat; add_child(_s)
		_b = StaticBody3D.new(); _b.collision_layer = 2; _b.collision_mask = 0; _k = CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = Vector3(TB * 2.0, TH, .08); _k.shape = x; _b.add_child(_k); add_child(_b); setze(0.0)
	func setze(o: float, zittern := 0.0) -> void:
		offen = clampf(o, 0.0, 1.0); var y0 := .022 + offen * (TH - .03)
		for i in n:
			var y := y0 + .04 + i * LAMELLE; var q := Vector3(sin(i * 2.4 + y * 40.0) * .002, 0, sin(i * 1.7 + y * 55.0) * .004) * zittern
			_mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, y, 0) + q) if y < TH + .06 else Transform3D(Basis().scaled(Vector3.ONE * .0001), Vector3(0, TH + .1, 0)))
		_s.position = Vector3(0, y0, sin(y0 * 60.0) * .003 * zittern); _b.position.y = y0 + TH * .5; _k.disabled = offen > .8

var welt: Node3D
var rahmen := Transform3D(Basis(Vector3(.6194, 0, .785).normalized(), Vector3.UP, Vector3(-.785, 0, .6194).normalized()), MITTE)
var zustand: int = Z.ZU
var crew := {}                                        ## id -> crew.gd
var netz: RefCounted = preload("res://scripts/shop/spaet_netz.gd").new(self)          ## die anderen Spieler in der Werkstatt
var handel: RefCounted                                ## Preise, Nachtangebote
var texte: GDScript
var ui_auf := false; var _plausch := 40.0
var _zt := 0.0; var _hup := PackedFloat32Array(); var _horn := false; var _uhr := 0.0; var _pruef := 0.0
var _mats := {}; var _teile := {}; var _tore := {}; var _kab := {}; var _schacht: ShaderMaterial; var _streif: Array[OmniLight3D] = []; var _kablicht := {}
var _raum: Node3D; var _laedt := false; var _daten := {}; var _lichter := {}; var _leucht := {}; var _sonde: ReflectionProbe; var _bk: Node3D
var _teller: Node3D; var _tisch: Node3D; var _klemme: Node3D; var _arme: Array[Node3D] = []; var _hub := 0.0; var _hub_ziel := 0.0; var _dreh := 0.0; var _klapp := 0.0; var _lampen: Array[ShaderMaterial] = []; var _tafel: Label3D
var _b: Node3D; var _haelt := false; var _soll := Transform3D(); var _von := Transform3D(); var _nach := Transform3D(); var _gt := 0.0; var _gd := 1.0; var _rueck := false; var _rad := 0.0
var _kam: Camera3D; var _kam_an := false; var _alt_kam: Camera3D; var _kv := Transform3D(); var _kurve: Curve3D; var _kt := 0.0; var _kd := 1.0; var _kfov0 := 60.0; var _kblick := Vector3.ZERO; var _kziel := Vector3.ZERO; var _kfrei := false; var _kwink := 2.5; var _khoch := .42; var _kzug := 0.0; var _ruettel := 0.0; var _rausch := FastNoiseLite.new()
var _fahrt := 0.0; var _hin := false; var _schnell := false; var _versteckt_welt: Array = []; var _gesehen := false; var _drin_t := 0.0; var _zone := ""; var _abgesessen := false
var _k_tor: AudioStreamPlayer3D; var _k_auf: AudioStreamPlayer; var _k_raum: AudioStreamPlayer; var _k_hub: AudioStreamPlayer3D
var _stimmung := ""; var _hell := 0.0; var _flackern := 1.0; var _stunde := 15.0

func _init() -> void: add_to_group("spaetschicht"); name = "spaetschicht"; process_mode = Node.PROCESS_MODE_PAUSABLE

# ================================================================ Aufbau
func build(w: Node3D) -> void:
	welt = w
	for n: String in ["spaetschicht_kabine", "spaetschicht_teile", "spaetschicht_raum"]: if not ResourceLoader.exists(DIR + n + ".glb"): push_warning("Spätschicht nicht gebacken (blender/wz_spaetschicht.py)"); return
	if ResourceLoader.exists(CREW): _crew = load(CREW)
	var lm: Node = w.sys.get("landmarks") if w and "sys" in w else null
	if lm == null or lm.mats.is_empty(): lm = LM.new(); lm._materialien(); _mats = lm.mats; lm.free(); lm = null
	else: _mats = lm.mats
	var s: Node3D = (load(DIR + "spaetschicht_teile.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false): _teile[str(mi.name)] = mi.mesh
	s.free(); _schacht = ShaderMaterial.new(); _schacht.shader = load("res://shaders/spaet_schacht.gdshader"); _schacht.set_shader_parameter("rausch", load(DIR + "tex/rauschen.png"))
	for k: String in ["oben", "unten"]: _kabine(k)
	_kam = Camera3D.new(); _kam.near = .05; _kam.far = 4000.0; add_child(_kam); _rausch.frequency = 1.0
	_k_tor = _klang("tor", 6.0, false); _k_hub = _klang("kette", 4.0, true); _k_auf = AudioStreamPlayer.new(); _k_auf.stream = _wav("aufzug", true); _k_auf.bus = "FX"; add_child(_k_auf); _k_raum = AudioStreamPlayer.new(); _k_raum.stream = _wav("raum", true); _k_raum.bus = "FX"; _k_raum.volume_db = -16.0; add_child(_k_raum)
	if lm: # Abschleppziel und Karte: Platz vor dem Tor; keine Zone, sonst ginge das Menü schon draußen auf
		var x := _welt(Vector3(0, 0, 4.44), rahmen.basis); x.origin.y = _boden(x.origin) + .05; lm.ort_setzen("werkstatt", "Spätschicht", x.origin, 5.0, x); lm.orte.werkstatt.zone = false
	if ResourceLoader.exists(TEXTE): texte = load(TEXTE)
	if ResourceLoader.exists(HANDEL): handel = load(HANDEL).new(); handel.set("s", self)
	Events.time_changed.connect(func(h: float) -> void: _stunde = h); _stunde = float(Game.state.get("hour", 15.0)) if Game.state is Dictionary else 15.0
	Events.bike_config_changed.connect(_rabatt_setzen); var sp := _spaet(); if sp and sp.has_signal("stufe_neu"): sp.stufe_neu.connect(func(_a: String, _n: int) -> void: _rabatt_setzen())
	await get_tree().process_frame

func _wav(n: String, schleife: bool) -> AudioStream:
	var p := DIR + "spaetschicht_%s.wav" % n; if not ResourceLoader.exists(p): return null
	var a: AudioStream = load(p); if a is AudioStreamWAV and schleife: a = a.duplicate(); a.loop_mode = AudioStreamWAV.LOOP_FORWARD; a.loop_end = int(a.get_length() * a.mix_rate)
	return a
func _klang(n: String, weit: float, schleife: bool) -> AudioStreamPlayer3D: var p := AudioStreamPlayer3D.new(); p.stream = _wav(n, schleife); p.unit_size = weit; p.bus = "FX"; add_child(p); return p
func _klack(p: Vector3, vol := 0.0, ton := 1.0) -> void:
	var a := AudioStreamPlayer3D.new(); a.stream = _wav("klack", false); a.unit_size = 5.0; a.volume_db = vol; a.pitch_scale = ton; a.bus = "FX"; add_child(a); a.global_position = p; a.finished.connect(a.queue_free); a.play(); get_tree().create_timer(3.0).timeout.connect(a.queue_free)
## Punkt im Rahmen der Kabine (x rechts, y hoch, -z in den Raum) -> Welt
func _welt(p: Vector3, b := Basis(), unten := false) -> Transform3D: return Transform3D(b, rahmen * p - Vector3(0, TIEFE if unten else 0.0, 0))
func _lok(p: Vector3) -> Vector3: return rahmen.affine_inverse() * (p + Vector3(0, TIEFE if p.y < 0.0 else 0.0, 0))
func _boden(p: Vector3) -> float:
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, MITTE.y + 1.6, p.z), Vector3(p.x, MITTE.y - 2.5, p.z), 1)) if is_inside_tree() else {}
	return float(r.position.y) if not r.is_empty() else (Geo.height(p.x, p.z) if get_node_or_null("/root/Geo") else MITTE.y)
func _mat(n: String, innen := true) -> Material: return _mats.get("flaeche_innen" if innen and n == "flaeche" else n, _mats.get("flaeche"))
func _spaet() -> Node: return get_tree().get_first_node_in_group("spaet") if is_inside_tree() else null
func _polizei() -> Node: var l: Variant = welt.sys.get("life") if welt and welt.get("sys") is Dictionary else null; return (l as Node).find_child("Polizei", true, false) if is_instance_valid(l) else null

func _kabine(k: String) -> void:
	var u := k == "unten"; var g := Node3D.new(); g.name = "kabine_" + k; g.transform = Transform3D(rahmen.basis, MITTE - Vector3(0, TIEFE if u else 0.0, 0)); add_child(g); _kab[k] = g
	var s: Node3D = (load(DIR + "spaetschicht_kabine.glb") as PackedScene).instantiate(); g.add_child(s)
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var n := mi.mesh.surface_get_material(i).resource_name; mi.set_surface_override_material(i, _leuchtmat("kabine_" + k, .0) if n == "spaet_leucht" else _mat(n))
	for a: String in ["a", "b"]:                          # a = Tor zum Vorfeld, b = Tor zum Raum
		var t := Tor.new(); t.name = "tor_" + a; t.transform = Transform3D(Basis(), Vector3(0, 0, 1.285)) if a == "a" else Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -1.285)); g.add_child(t); t.baue(_teile.lamelle, _teile.schwelle, _mat("flaeche", u)); _tore[k + a] = t
	for sg: float in [-1.0, 1.0]:
		var q := MeshInstance3D.new(); var m := PlaneMesh.new(); m.size = Vector2(.5, 2.1); m.orientation = PlaneMesh.FACE_X; q.mesh = m; q.material_override = _schacht; q.position = Vector3(sg * 2.04, 1.15, 0); q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.add_child(q)
	var l := OmniLight3D.new(); l.position = Vector3(0, 2.0, 0); l.omni_range = 3.4; l.light_color = Color(1.0, .80, .56); l.light_energy = 0.0; l.shadow_enabled = not u; l.omni_attenuation = 1.1; l.visible = false; g.add_child(l); _kablicht[k] = l
	if _streif.is_empty():
		for sg: float in [-1.0, 1.0]: var o := OmniLight3D.new(); o.omni_range = 2.7; o.light_color = Color(1.0, .84, .60); o.light_energy = 0.0; o.visible = false; o.light_specular = 1.0; o.set_meta("sg", sg); add_child(o); _streif.append(o)
	for i in 2:
		var mi := MeshInstance3D.new(); mi.mesh = _teile.lampe; var mt := ShaderMaterial.new(); mt.shader = load("res://shaders/spaet_licht.gdshader"); mt.set_shader_parameter("staerke", .15); mi.material_override = mt; mi.transform = Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(1.67, [1.15, 1.32][i], -1.178)); g.add_child(mi); _lampen.append(mt)
	if u: g.visible = false

func _leuchtmat(gruppe: String, kern := 0.0) -> ShaderMaterial:
	if not _leucht.has(gruppe): var m := ShaderMaterial.new(); m.shader = load("res://shaders/spaet_licht.gdshader"); m.set_shader_parameter("kern", kern); m.set_shader_parameter("staerke", 0.0); _leucht[gruppe] = m
	return _leucht[gruppe]

# ---------------------------------------------------------------- Raum laden und aufräumen
var _crew: GDScript; var _schritte: Array[Callable] = []; var _dateien: Array[String] = []; var _vorrat := {}       ## der Raum entsteht in Häppchen, eins je Schritt: am Stück stünde das Bild kurz still
func geladen() -> bool: return _raum != null and _schritte.is_empty()
## Sofort alles (warten) oder je Aufruf ein Häppchen
func _raum_laden(warten := false) -> void:
	if _raum:
		while not _schritte.is_empty():
			var f: Callable = _schritte.pop_front(); f.call()
			if not warten: return
		return
	if not _laedt:
		_laedt = true; _dateien = [DIR + "spaetschicht_raum.glb", "res://assets/models/mopeds/s51.glb", DIR + "tex/rauschen.png", DIR + "tex/lagen_farbe.jpg", DIR + "spaetschicht_ao.png"]
		for id: String in ["toni", "jessi", "olaf"]: _dateien.append(FIGUR + "crew_%s.glb" % id)
		for n: String in ResourceLoader.list_directory(FIGUR + "tex/"): if n.begins_with("crew_") or n.begins_with("detail_") or n in ["haar.png", "auge_a.jpg"]: _dateien.append(FIGUR + "tex/" + n)      # sonst lädt jede Figur ihre Bilder mitten im Fahren
		_dateien = _dateien.filter(func(p: String) -> bool: return ResourceLoader.exists(p)); for p in _dateien: ResourceLoader.load_threaded_request(p)
	if not warten: for p in _dateien: if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
	for p in _dateien: _vorrat[p] = ResourceLoader.load_threaded_get(p)
	_laedt = false; var sz := _vorrat.get(DIR + "spaetschicht_raum.glb") as PackedScene; if sz == null: return
	_raum_bauen(sz); if warten: _raum_laden(true)
func _raum_bauen(sz: PackedScene) -> void:
	_daten = JSON.parse_string(FileAccess.get_file_as_string(DIR + "spaetschicht_raum.daten.txt")); _raum = Node3D.new(); _raum.name = "raum"; _raum.transform = Transform3D(rahmen.basis, MITTE - Vector3(0, TIEFE, 0)); _raum.visible = false; add_child(_raum); _lichter.clear()
	var s: Node3D = sz.instantiate(); _raum.add_child(s); _schritte = [_raum_farben.bind(s)]
	var F := FileAccess.get_file_as_bytes(DIR + "spaetschicht_raum.kol.txt").to_float32_array(); var j := 0
	for k in _daten.kol: _schritte.append(_raum_wand.bind(F, j, int(k[1]), str(k[0]))); j += int(k[1]) * 3
	_schritte.append_array([_raum_licht, _buehne_bauen, _bauteile, _einrichten] as Array[Callable])
	for id: String in ["toni", "jessi", "olaf"]: _schritte.append(_raum_crew.bind(id))
	for x in range(-24, 29, 4): _schritte.append(_raum_wege.bind(x))
	_schritte.append(_raum_fertig)
func _raum_farben(s: Node3D) -> void:
	var bo := ShaderMaterial.new(); bo.shader = load("res://shaders/spaet_boden.gdshader"); bo.set_shader_parameter("rausch", load(DIR + "tex/rauschen.png")); bo.set_shader_parameter("farbe", load(DIR + "tex/lagen_farbe.jpg"))
	if ResourceLoader.exists(DIR + "spaetschicht_ao.png"): bo.set_shader_parameter("ao", load(DIR + "spaetschicht_ao.png"))
	bo.set_shader_parameter("pfuetze", PFUETZEN)
	var fo := StandardMaterial3D.new(); fo.albedo_color = Color(.80, .86, .90, .20); fo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; fo.roughness = .12; fo.metallic_specular = .9; fo.cull_mode = BaseMaterial3D.CULL_DISABLED
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var g := str(mi.name).trim_prefix("licht_")
		for i in mi.mesh.get_surface_count():
			var n := mi.mesh.surface_get_material(i).resource_name; mi.set_surface_override_material(i, bo if n == "spaet_boden" else fo if n == "folie" else _leuchtmat(g, .85 if g == "neon" else 0.0) if n == "spaet_leucht" else _mat(n))
		if str(mi.name).begins_with("licht_"): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
func _raum_wand(F: PackedFloat32Array, j: int, n: int, art: String) -> void:
	var P := PackedVector3Array(); P.resize(n)
	for v in n: P[v] = Vector3(F[j], F[j + 1], F[j + 2]); j += 3
	var sh := ConcavePolygonShape3D.new(); sh.set_faces(P); var b := StaticBody3D.new(); var c := CollisionShape3D.new(); c.shape = sh; b.add_child(c); b.collision_layer = 2 if art == "kol" else 1; b.collision_mask = 0; b.set_meta("surface", "concrete"); _raum.add_child(b)
func _raum_licht() -> void:
	for q in _daten.lichter:
		var l: Light3D
		if q.a == "spot": var sp := SpotLight3D.new(); sp.spot_range = q.r; sp.spot_angle = q.w; sp.spot_attenuation = .9; sp.spot_angle_attenuation = .8; l = sp
		else: var om := OmniLight3D.new(); om.omni_range = q.r; om.omni_attenuation = 1.15; l = om
		l.position = Vector3(q.p[0], q.p[1], q.p[2]); if q.has("z"): l.basis = Basis(Vector3.RIGHT, -PI * .5)
		l.light_color = Color(q.c[0], q.c[1], q.c[2]).linear_to_srgb(); l.shadow_enabled = q.s; l.shadow_blur = 1.4; l.light_specular = .6; l.light_energy = 0.0; _raum.add_child(l); if not _lichter.has(q.n): _lichter[q.n] = []
		_lichter[q.n].append([l, float(q.e)])
	var d: Array = _daten.sonde; _sonde = ReflectionProbe.new(); _sonde.position = Vector3(d[0], d[1], d[2]); _sonde.size = Vector3(d[3] + .1, d[4] + .1, d[5] + .1); _sonde.interior = true; _sonde.box_projection = true; _sonde.max_distance = 30.0; _sonde.update_mode = ReflectionProbe.UPDATE_ONCE; _sonde.origin_offset = Vector3(0, .2, 0); _sonde.ambient_mode = ReflectionProbe.AMBIENT_COLOR; _sonde.mesh_lod_threshold = 3.0; _raum.add_child(_sonde)
func _raum_crew(id: String) -> void:
	if _crew == null or not ResourceLoader.exists(FIGUR + "crew_%s.glb" % id): return
	var c: Node3D = _crew.new(); c.name = id; _raum.add_child(c); c.beginne(id, self); crew[id] = c
func _raum_wege(bis: int) -> void: if not crew.is_empty(): crew.values()[0]._netz_bauen(bis)          # wo man im Raum laufen kann
func _raum_fertig() -> void: _k_hub.global_position = _raum.to_global(BUEHNE); _vorrat.clear(); _stimmung_setzen(true)
func _raum_weg() -> void:
	_schritte.clear(); _vorrat.clear(); crew.clear(); _lichter.clear(); _arme.clear(); _sonde = null; _teller = null; _tisch = null; _klemme = null; _tafel = null; _bk = null
	if _raum: _raum.queue_free(); _raum = null

func _buehne_bauen() -> void:
	_teller = Node3D.new(); _teller.position = BUEHNE; _raum.add_child(_teller); var mk := func(n: String, p: Node3D) -> MeshInstance3D: var mi := MeshInstance3D.new(); mi.mesh = _teile[n]; mi.material_override = _mat("flaeche"); p.add_child(mi); return mi
	mk.call("teller", _teller); _tisch = Node3D.new(); _teller.add_child(_tisch); mk.call("tisch", _tisch); _klemme = Node3D.new(); _klemme.position = Vector3(0, 0, -.96); _tisch.add_child(_klemme); mk.call("klemme", _klemme)
	for i in 4: _arme.append(mk.call("arm", _teller))
	_buehne_stellen()
func _buehne_stellen() -> void:
	if _teller == null: return
	_teller.rotation.y = _dreh; _tisch.position.y = .004 + _hub; _klemme.position.y = -.32 * (1.0 - _klapp)
	var h := .30 + _hub; var a := asin(clampf((h - .085) / 1.24, 0.0, .95))      # Schere: Länge 1,24 m
	for i in _arme.size(): _arme[i].transform = Transform3D(Basis(Vector3.RIGHT, a * (1.0 if i % 2 else -1.0)), Vector3([-.25, -.215, .215, .25][i], -.335 + h * .5, 0))
## Echte Tuning-Teile aus den Moped-Modellen auf Regal und Auspuffwand, Bestzeiten auf die Tafel
## Echte Bauteile aus dem Moped-Bausatz: Tuning-Auspuffe an der Wand, Zylinder auf dem Tisch, Projekt-Moped unter dem Neon-Schriftzug
const PFUETZEN: Array[Vector4] = [Vector4(-1.62, -5.05, .13, .2), Vector4(1.66, -7.55, .10, 1.4), Vector4(-3.25, -4.45, .16, 2.3), Vector4(-5.55, -6.6, .09, 3.1), Vector4(.42, -3.35, .07, 4.7), Vector4(-1.05, -9.75, .15, 5.2), Vector4(1.72, -9.12, .11, 6.6), Vector4(4.25, -6.15, .12, 7.9), Vector4(-.35, -10.62, .12, 8.8), Vector4(-5.35, -10.9, .08, 9.7), Vector4(2.55, -7.45, .08, 10.3), Vector4(-2.45, -2.75, .06, 11.8), Vector4(3.30, -4.90, .07, 12.4), Vector4(-4.1, -8.3, .10, 13.9)]
const AUSLAGE := [["auspuff__sport", -4.50, 2.40], ["auspuff__titan", -3.20, 2.40], ["auspuff__resonanz", -4.50, 2.05], ["auspuff__flammen", -3.20, 2.05], ["auspuff__hoch", -4.50, 1.70], ["auspuff__stock", -3.20, 1.70]]
const TISCH := [["zylinder__60", -4.62], ["zylinder__70", -4.36], ["zylinder__90", -4.08], ["zylinder__125", -3.78], ["vergaser__28", -3.55]]
const PROJEKT := ["frame", "steer", "gabel__sport__o", "gabel__sport__u", "swingarm", "schwinge__stock", "kettenkasten_serie", "gabelbruecke__stock", "nabe__stock__h", "lenker__enduro", "daempfer__sport__u", "daempfer__sport__f", "felgen__stock__h", "reifen__gelaende__h", "wheel_r"]
func _teilmat() -> Material:
	var v: Variant = Game.player.get("visual") if is_instance_valid(Game.player) else null
	if v is Node3D and v.get("mats") is Dictionary and v.mats.get("teil") is Material: return (v.mats.teil as Material).duplicate()
	var m := StandardMaterial3D.new(); m.albedo_color = Color(.42, .43, .44); m.metallic = .8; m.roughness = .42; return m
func _bauteile() -> void:
	const S51 := "res://assets/models/mopeds/s51.glb"
	if not ResourceLoader.exists(S51): return
	var q: Node3D = (load(S51) as PackedScene).instantiate(); var teil := _teilmat(); var grund := StandardMaterial3D.new(); grund.albedo_color = Color(.21, .225, .235); grund.roughness = .82; var K := {}
	for mi: MeshInstance3D in q.find_children("*", "MeshInstance3D", true, false): K[str(mi.name)] = mi
	var haeng := func(n: String, t: Transform3D, weit := 14.0) -> void:
		var a: MeshInstance3D = K.get(n); if a == null: return
		var m := MeshInstance3D.new(); m.mesh = a.mesh; m.transform = t; m.lod_bias = .8; m.visibility_range_end = weit; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in a.mesh.get_surface_count(): var s := a.mesh.surface_get_material(i); m.set_surface_override_material(i, grund if s and s.resource_name == "lack" else teil)
		_raum.add_child(m)
	for w: Array in AUSLAGE: # längs an die Wand, Endstück leicht hoch
		if not K.has(w[0]): continue
		var bb: AABB = K[w[0]].get_aabb(); var b := Basis(Vector3.UP, -PI * .5) * Basis(Vector3.RIGHT, .16); haeng.call(w[0], Transform3D(b, Vector3(w[1], w[2], -12.0 + .10) - b * bb.get_center()))
	for w: Array in TISCH:
		if K.has(w[0]): var bb: AABB = K[w[0]].get_aabb(); var b := Basis(Vector3.UP, float(w[1]) * 5.0); for n: String in [w[0], w[0] + "__k"]: haeng.call(n, Transform3D(b, Vector3(w[1], .78 + bb.size.y * .5, -11.68) - b * bb.get_center()))
	var pro := Transform3D(Basis(Vector3.UP, PI * .5) * Basis(Vector3.BACK, -.02), Vector3(.02, .0, -11.52))
	for n: String in PROJEKT:
		if not K.has(n): continue
		var t := Transform3D(); var k: Node3D = K[n]
		while k != q: t = k.transform * t; k = k.get_parent() as Node3D
		haeng.call(n, pro * t)
	if K.has("felgen__stock__v") and K.has("reifen__gelaende__v"): # Vorderrad lehnt an der Wand
		for n: String in ["felgen__stock__v", "reifen__gelaende__v", "nabe__stock__v"]: haeng.call(n, Transform3D(Basis(Vector3.UP, PI * .5) * Basis(Vector3.BACK, .26), Vector3(1.42, .272, -11.80)))
	q.free()

func _einrichten() -> void:
	var fe := load("res://assets/fonts/Caveat-Bold.ttf") if ResourceLoader.exists("res://assets/fonts/Caveat-Bold.ttf") else null
	_tafel = Label3D.new(); _tafel.position = Vector3(2.68, 2.53, -12.008); _tafel.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; _tafel.vertical_alignment = VERTICAL_ALIGNMENT_TOP; _tafel.pixel_size = .0011; _tafel.font_size = 96; _tafel.outline_size = 0; _tafel.modulate = Color(.86, .87, .84); _tafel.shaded = true; _tafel.double_sided = false; _tafel.line_spacing = -8.0; if fe: _tafel.font = fe
	_raum.add_child(_tafel); _tafel_schreiben()
func _tafel_schreiben() -> void:
	if _tafel == null: return
	var L := ["BESTZEITEN"]; var r: Variant = Game.state.get("missions", {}).get("liste", {}) if Game.state is Dictionary and Game.state.get("missions") is Dictionary else {}
	if r is Dictionary:
		for k: String in r:
			if L.size() < 5 and k.begins_with("r_") and r[k] is Dictionary and float(r[k].get("best", 9999.0)) < 9000.0: var s := float(r[k].best); L.append("%s  %d:%04.1f" % [k.trim_prefix("r_").capitalize(), int(s / 60.0), fmod(s, 60.0)])
	var st: Dictionary = Game.state.get("stats", {}) if Game.state is Dictionary else {}
	for z: Array in [["Schnellster", "%d km/h" % int(float(st.get("top", 0.0)) * (3.6 if float(st.get("top", 0.0)) < 80.0 else 1.0))], ["Wheelie", "%d m" % int(st.get("wheelie_m", 0.0))]]: L.append("%s: %s" % z)
	L.append("Toni: 0:00.0 (gelogen)"); _tafel.text = "\n".join(L)

# ================================================================ Licht und Stimmung
func stimmung(n: String) -> void: _stimmung = n; _stimmung_setzen()
func nacht() -> bool: return _stunde >= 22.0 or _stunde < 5.0
func stunde() -> float: return _stunde
func gesucht() -> bool: var p := _polizei(); return p != null and int(p.get("stufe") if p.get("stufe") != null else 0) > 0 or _gesehen
func _stimmung_setzen(sofort := false) -> void:
	if not geladen(): return
	var n := _stimmung if _stimmung != "" else ("nacht" if nacht() else "arbeit")
	var W: Dictionary = {arbeit = {arbeit = 1.0, neon = .75, warm = .8, folie = 1.0}, nacht = {arbeit = .36, neon = 1.5, warm = 1.25, folie = .55}}.get(n, {}); set_meta("lichtwerte", W)
	for g: String in _lichter: for q in _lichter[g]: q[0].light_energy = q[1] * float(W.get(g, 1.0))
	for g: String in ["arbeit", "neon", "warm"]: _leuchtmat(g, .85 if g == "neon" else 0.0).set_shader_parameter("staerke", float(W[g]) * {arbeit = 3.4, neon = 2.6, warm = 3.0}[g])
	if _sonde:
		_sonde.ambient_color = Color(.95, .93, .90) if n == "arbeit" else Color(.80, .72, .86); _sonde.ambient_color_energy = .30 if n == "arbeit" else .13; _sonde.visible = str(Game.settings.get("preset", "hoch")) != "niedrig"
		if sofort or get_meta("stimmung_war", "") != n: _sonde.update_mode = ReflectionProbe.UPDATE_ONCE; _sonde.position.y += .0004 if _sonde.position.y < 1.8002 else -.0004
	set_meta("stimmung_war", n)
func _kabine_licht(k: String, e: float) -> void:
	var l: OmniLight3D = _kablicht[k]; l.light_energy = e * 1.5 * _flackern; l.visible = e > .01; _leuchtmat("kabine_" + k).set_shader_parameter("staerke", e * 2.6 * _flackern)

# ================================================================ Hupe, Zustände
func hupen() -> void: _hup.append(_uhr)
func _input(e: InputEvent) -> void:
	if not InputMap.has_action("hupe"): return
	if _haelt and not ui_auf and e.is_action_pressed("hupe", false) and not e.is_echo(): hupen(); _ton("hupe_s51")
	elif zustand == Z.ZU and _zone == "spaet_tor" and e.is_action_pressed("interagieren", false) and not e.is_echo() and not Game.f_belegt():
		if Game.fuss == null or Game.fuss.mit_moped(): _klopfzeichen()
	elif zustand in [Z.RUNTER, Z.HOCH] and e.is_action_pressed("interagieren", false): _schnell = true
	elif _kfrei and _kam_an and e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: _kwink -= e.relative.x * .004; _khoch = clampf(_khoch + e.relative.y * .003, .05, 1.0)
## Unten: Nachtangebote einmal je Nacht von selbst, danach mit einmal Hupen; ab und zu redet jemand
func _nachts_unten(dt: float) -> void:
	if get_tree().paused: return
	if _hup.size() == 1 and _uhr - _hup[0] > 1.5: _hup.clear(); handel.zeige()
	elif nacht() and _zt > 5.0 and _zt - dt <= 5.0 and not handel.gezeigt(): handel.zeige()
	_plausch -= dt; if _plausch <= 0.0: _plausch = randf_range(38.0, 75.0); if _zt > 20.0: _sag("")
func _klopfzeichen() -> void: hupen(); _ton("hupe_s51"); await get_tree().create_timer(.35).timeout; hupen(); _ton("hupe_s51")
func _ton(n: String) -> void: var s := get_tree().get_first_node_in_group("sfx"); if s and s.has_method("play"): s.play(n)
func _zweimal() -> bool:
	while _hup.size() > 0 and _uhr - _hup[0] > 2.4: _hup.remove_at(0)
	if _hup.size() >= 2: _hup.clear(); return true
	return false
func versteckt() -> bool: return zustand in [Z.RUNTER, Z.RAUS_U, Z.DRIN, Z.REIN_U, Z.HOCH] or zustand == Z.SCHLUSS_U or zustand == Z.SCHLUSS and (_tore.obena as Tor).offen < .02
func drin() -> bool: return zustand == Z.DRIN
func hoch() -> void: if zustand == Z.DRIN: _neu(Z.REIN_U)
func _neu(z: int) -> void:
	zustand = z; _zt = 0.0
	match z:
		Z.AUF: _tor_an("obena", true); _klack(_tore.obena.global_position, 0.0, .9); _raum_laden(); _sag("tor_auf")
		Z.EIN: _uebernehmen(); _fahre(_welt(Vector3.ZERO, rahmen.basis), 2.1); _kamera_kabine(1.0, false, 2.3)
		Z.SCHLUSS: _tor_an("obena", false)
		Z.RUNTER, Z.HOCH:
			for c: Node3D in crew.values(): c.platz_machen(true)
			_fahrt = 0.0; _hin = false; _schnell = false; _klack(_b.global_position, 2.0, .7); _k_auf.volume_db = -30.0; _k_auf.play()
		Z.RAUS_U: _tor_an("untenb", true); _k_raum.play()
		Z.DRIN: _angekommen()
		Z.REIN_U:
			if handel: handel.abbrechen()
			_abfahren()
		Z.SCHLUSS_U: _tor_an("untenb", false)
		Z.AUF_O: _tor_an("obena", true)
		Z.RAUS: _raus_oben()
func _tor_an(k: String, auf: bool) -> void:
	var t: Tor = _tore[k]; t.set_meta("ziel", 1.0 if auf else 0.0); t.set_meta("klemm", 0.0); _tor_ton(t, auf)
func _tor_ton(t: Tor, auf: bool) -> void:
	_k_tor.global_position = t.global_position; _k_tor.pitch_scale = randf_range(.95, 1.05) * (1.0 if auf else .93); _k_tor.play()
func _frei_im_tor(k: String) -> bool:                    # steht etwas unter dem Tor? (Autos, lose Teile, fremde Mopeds, das eigene nur, wenn es nicht geführt wird)
	var q := PhysicsShapeQueryParameters3D.new(); var x := BoxShape3D.new(); x.size = Vector3(2.5, 1.6, .5); q.shape = x; q.collision_mask = 4 | 8 | 16 | 32; q.transform = _tore[k].global_transform * Transform3D(Basis(), Vector3(0, 1.0, 0)); q.exclude = [_b.get_rid()] if _haelt and _b is CollisionObject3D else []
	for h: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, 12): if h.collider.get("remote") != true: return false          # Mopeds der anderen klemmen nicht: bei ihnen ist ihr eigenes Tor offen
	return true
## Wohin das Tor soll: meins nach meinem Zustand; solange ich nicht selbst fahre, richtet es sich nach den anderen (spaet_netz.gd). Klemmt es, geht es kurz auf und versucht es dann wieder
func _tor_ziel(k: String, t: Tor, dt: float) -> float:
	var z := float(t.get_meta("ziel", 0.0)); var kl := float(t.get_meta("klemm", 0.0)); if kl > 0.0: t.set_meta("klemm", kl - dt); return 1.0
	var f := -1
	if k == "obena" and not _haelt: f = netz.oben()
	elif k == "untenb" and (zustand == Z.DRIN or zustand == Z.REIN_U and int(get_meta("phase", 0)) == 0): f = netz.unten()
	if f >= 0: z = float(f)
	if float(t.get_meta("war", z)) != z and not is_equal_approx(t.offen, z) and f >= 0: _tor_ton(t, z > .5)
	t.set_meta("war", z); return z

var _fern := false; var _fern_t := 0.0          ## weit weg und alles zu: nur 5-mal je Sekunde nachsehen
func _physics_process(dt: float) -> void:
	if _kab.is_empty(): return
	_fern_t += dt
	if _fern and zustand == Z.ZU and not _haelt and _fern_t < .2: return
	dt = _fern_t; _fern_t = 0.0; _fern = not is_instance_valid(Game.player) or Game.ich().global_position.distance_squared_to(MITTE) > 22500.0
	_uhr += dt; _zt += dt; netz.takt(dt); var b: Node3D = Game.player if is_instance_valid(Game.player) and Game.player.get("st") != null else null
	for k: String in _tore:
		var t: Tor = _tore[k]; var z := _tor_ziel(k, t, dt); if is_equal_approx(t.offen, z): continue
		if z < .5 and t.offen < .95 and t.offen > .05 and not _frei_im_tor(k): t.set_meta("klemm", 2.6); _tor_ton(t, true); _klemmt(k); continue
		t.setze(move_toward(t.offen, z, dt / 1.9), 1.0); if is_equal_approx(t.offen, z): t.setze(z); _k_tor.stop(); _klack(t.global_position, -4.0 if z > .5 else 0.0)
	if _haelt:
		if b == null or Game.in_menu: _notaus(); return
		if b != _b: _wechsel(b)
		if _b.global_position.distance_to(_soll.origin) > 2.0: _notaus(false); return             # jemand anderes hat das Moped versetzt (Abschleppen, Auftrag): sofort loslassen
	elif zustand != Z.ZU and zustand != Z.AUF and zustand != Z.RAUS: _notaus(); return
	_pruef -= dt; if _pruef <= 0.0: _pruef = .25; _umgebung(b if _haelt else Game.ich())
	var horn := bool(b.st.horn) if b else false; if horn and not _horn and not _haelt: hupen()
	_horn = horn
	match zustand:
		Z.ZU:
			if b and _nah(b) and _zweimal(): _neu(Z.AUF)
			elif b and netz.oben() == 1 and _faehrt_ein(b): _neu(Z.EIN)          # einer hat aufgemacht: gleich hinterher
		Z.AUF: _warte_auf_einfahrt(b)
		Z.EIN:
			if _gleite(dt) and _kt >= _kd: _neu(Z.SCHLUSS)
			elif _zurueck() and _zt > .5: _rueckwaerts()
		Z.SCHLUSS:
			var t: Tor = _tore.obena; if t.offen <= .001 and _zt > .3: _verschwunden(); _neu(Z.RUNTER)
			elif t.offen > .45 and _zurueck(): _rueckwaerts()
		Z.RUNTER, Z.HOCH: _aufzug(dt)
		Z.RAUS_U:
			if _tore.untenb.offen > .85 or _gt > 0.0:
				if _gd < 0.0: _fahre(_stellplatz(), 3.6); _kamera_raum(2.9)
				if _gleite(dt): _neu(Z.DRIN)
		Z.DRIN:
			_drin_t += dt; _halte_auf_buehne(dt)
			if not ui_auf and _zt > 1.2 and _zweimal(): _neu(Z.REIN_U)
			elif not ui_auf and handel: _nachts_unten(dt)
		Z.REIN_U: _rein_unten(dt)
		Z.SCHLUSS_U: if _tore.untenb.offen <= .001 and _zt > .3: _neu(Z.HOCH)
		Z.AUF_O: if _tore.obena.offen > .9: _neu(Z.RAUS)
		Z.RAUS:
			if _haelt:
				if _gleite(dt) and _kt >= _kd: _freigeben()
			elif b and _faehrt_ein(b): _neu(Z.EIN)                                                      # gleich umgedreht und wieder hinein, solange das Tor noch offen ist
			elif _zt > 1.0 and (b == null or _lok(b.global_position).z > 5.6 or absf(_lok(b.global_position).x) > 3.0 or _zt > 9.0 and _lok(b.global_position).z > 2.4): _tor_an("obena", false); _neu(Z.ZU)
	if _haelt: _fuehre(dt)
	_buehne(dt)

func _nah(b: Node3D) -> bool: var p := _lok(b.global_position); return b.global_position.y > 0.0 and absf(p.x) < 5.0 and p.z > .9 and p.z < 9.5 and absf(b.st.speed) < 5.0 and not b.st.crashed
func _umgebung(b: Node3D) -> void:
	var c := get_viewport().get_camera_3d(); var o := b.global_position if b else (c.global_position if c else Vector3.INF); var d := Vector2(o.x - MITTE.x, o.z - MITTE.z).length() if o.is_finite() else INF
	if d < LADEN or ui_auf: _raum_laden(); _fern_seit = 0
	elif d > WEG and _raum and not ui_auf:               # erst nach zwei Minuten abbauen: sonst wird er bei jedem Blick in die Werkstatt neu gebaut (Handy, Hauptmenü)
		if _fern_seit == 0: _fern_seit = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - _fern_seit > 120000: _raum_weg(); _fern_seit = 0
	(_kab.oben as Node3D).visible = d < 160.0 or c and Vector2(c.global_position.x - MITTE.x, c.global_position.z - MITTE.z).length() < 160.0
	if zustand == Z.ZU:
		var sp := _spaet(); var w: bool = b != null and _nah(b) and not Game.in_menu and sp != null and sp.entdeckt(); _zone_setzen("spaet_tor" if w else "")
		if b and not Game.in_menu and Game.state.get("spaet_unten", false): Game.state.erase("spaet_unten"); if Vector2(b.global_position.x - MITTE.x, b.global_position.z - MITTE.z).length() < 12.0: _raus_retten(b)
		if b and not b.st.crashed and b.global_position.y > MITTE.y - 1.5 and b.global_position.y < MITTE.y + 1.6 and not Game.in_menu:
			var p := _lok(b.global_position); if absf(p.x) < 5.3 and absf(p.z) < 1.28 and (_tore.obena as Tor).offen < .1: _raus_retten(b)                    # Spielstand im Schuppen gespeichert: davor stellen
	if int(_uhr * 4.0) % 40 == 0: _stimmung_setzen()
func _raus_retten(b: Node3D) -> void: var x := _welt(Vector3(0, 0, 4.44)); b.teleport(Vector3(x.origin.x, _boden(x.origin), x.origin.z), _gier(rahmen.basis) + PI)
func _zone_setzen(z: String) -> void:
	if z == _zone: return
	if _zone != "": Events.zone_left.emit(_zone)
	_zone = z
	if z == "spaet_tor": Events.zone_entered.emit(z, {name = "Weißer Schuppen", titel = "Weißer Schuppen", text = "Zweimal hupen, dann geht das Tor auf.", aktion = "Zweimal hupen", quelle = "spaetschicht"})
	elif z == "werkstatt": Events.zone_entered.emit(z, {name = "Spätschicht", titel = "Spätschicht", text = "Die Werkstatt unter dem Schuppen. Zweimal hupen = wieder hoch."})
static func _gier(b: Basis) -> float: return atan2(b.z.x, b.z.z)
func _zurueck() -> bool: return Input.is_action_pressed("bremse") if InputMap.has_action("bremse") and _b.drive.is_empty() else float(_b.drive.get("bremse", 0.0)) > .5

func _faehrt_ein(b: Node3D) -> bool:
	var p := _lok(b.global_position); var vorn := (-b.global_transform.basis.z).dot(-rahmen.basis.z)
	return _tore.obena.offen > .88 and absf(p.x) < 1.15 and p.z < 3.05 and p.z > -1.2 and not b.st.crashed and absf(b.st.speed) < 7.0 and (vorn > .45 or p.z < 1.0) and b.global_position.y > 0.0
func _warte_auf_einfahrt(b: Node3D) -> void:
	if b == null: _tor_an("obena", false); _neu(Z.ZU); return
	var p := _lok(b.global_position); if _faehrt_ein(b): _neu(Z.EIN); return
	if _zt > 4.0 and (p.length() > 15.0 or _zt > 40.0 and p.z > 2.2): _tor_an("obena", false); _neu(Z.ZU)

# ---------------------------------------------------------------- Moped führen
func _uebernehmen() -> void:
	_b = Game.player; _haelt = true; _soll = _b.global_transform; _zone_setzen(""); _b.set_input_enabled(false); _b.st.trick = ""; _halt_physik()
	var pol := _polizei(); _gesehen = pol != null and bool(pol.get("sieht"))
func _halt_physik() -> void:
	if _b is RigidBody3D: _b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; _b.freeze = true; _b.linear_velocity = Vector3.ZERO; _b.angular_velocity = Vector3.ZERO
func _wechsel(b: Node3D) -> void:
	_b = b; _abgesessen = false; if b.has_method("teleport"): b.teleport(_soll.origin, _gier(_soll.basis))
	_halt_physik(); _b.set_input_enabled(false); _b.global_transform = _soll; if zustand == Z.DRIN: _aufsitzen(false)
func _fahre(ziel: Transform3D, sek: float, rueck := false) -> void: _von = _soll; _nach = ziel; _gt = 0.0; _gd = sek; _rueck = rueck
## Weiche Fahrt von _von nach _nach (Kurve folgt der Blickrichtung). true = angekommen
func _gleite(dt: float) -> bool:
	_gt = minf(_gt + dt, _gd); var s := _gt / _gd; s = s * s * (3.0 - 2.0 * s); var d := _von.origin.distance_to(_nach.origin); var vz := -1.0 if _rueck else 1.0
	var a := -_von.basis.z * vz * d; var e := -_nach.basis.z * vz * d; var s2 := s * s; var s3 := s2 * s; var p := _von.origin * (2 * s3 - 3 * s2 + 1) + a * (s3 - 2 * s2 + s) + _nach.origin * (-2 * s3 + 3 * s2) + e * (s3 - s2)
	p.y = lerpf(_von.origin.y, _nach.origin.y, smoothstep(.15, .85, s)); var v := (p - _soll.origin).length() / maxf(dt, .001); _rad = v * vz
	_soll = Transform3D(Basis(_von.basis.get_rotation_quaternion().slerp(_nach.basis.get_rotation_quaternion(), smoothstep(0.0, .8, s))), p); return _gt >= _gd
func _fuehre(dt: float) -> void:
	if _b.has_method("rolle"): _b.rolle(_rad * dt)
	_b.freeze = true; _b.global_transform = _soll; var st: Variant = _b.st; st.transform = _soll; st.velocity = -_soll.basis.z * _rad; st.angular = Vector3.ZERO; st.speed = _rad; st.horn = Input.is_action_pressed("hupe") if InputMap.has_action("hupe") else false
	st.wheel_f = fposmod(st.wheel_f + _rad * dt / .28, TAU); st.wheel_r = fposmod(st.wheel_r + _rad * dt / .28, TAU); st.steer = move_toward(st.steer, 0.0, dt * 2.0); st.body_x = move_toward(st.body_x, 0.0, dt * 3.0); st.body_z = move_toward(st.body_z, 0.0, dt * 3.0); st.load = .12 if absf(_rad) > .2 else 0.0
	st.airborne = false; st.wheelie = false; st.stoppie = false; st.contact_f = true; st.contact_r = true; st.spin_r = 0.0; st.slip_side = 0.0; st.rpm = move_toward(st.rpm, 0.0 if not st.engine_on else 1350.0 + absf(_rad) * 420.0, dt * 6000.0); _rad = move_toward(_rad, 0.0, dt * 8.0)
	_b.safe_pos = _soll.origin; _b.safe_yaw = _gier(_soll.basis)
## Alles zurückgeben; das Moped steht frei an _soll
func _freigeben() -> void:
	if not _haelt: return
	_haelt = false
	if is_instance_valid(_b):
		_b.st.engine_on = true; _aufsitzen(true); if _b is RigidBody3D: _b.freeze = false
		_b.teleport(_soll.origin, _gier(_soll.basis)); _b.set_input_enabled(true)
	Game.state.erase("spaet_unten"); _kamera_zurueck(); abgefahren.emit(); Game.save()
## Abbruch: Spiel verlassen, Moped weg oder von woanders versetzt
func _notaus(teleport := true) -> void:
	var war := _haelt; _haelt = false; _welt_zeigen(true); _zone_setzen(""); _k_auf.stop(); _k_raum.stop(); _k_hub.stop(); ui_auf = false; _hub = 0.0; _hub_ziel = 0.0; _dreh = 0.0; _klapp = 0.0; _buehne_stellen(); _ruettel = 0.0; _flackern = 1.0
	for o in _streif: o.visible = false
	for k: String in _tore: _tore[k].setze(0.0); _tore[k].set_meta("ziel", 0.0)
	for k: String in _kablicht: _kabine_licht(k, 0.0)
	if war and is_instance_valid(_b):
		_aufsitzen(true); if _b is RigidBody3D and not _b.get("remote"): _b.freeze = false
		_b.set_input_enabled(true); if teleport: _raus_retten(_b)
	if _raum: _raum.visible = false
	(_kab.unten as Node3D).visible = false; _kamera_zurueck(true); _neu(Z.ZU)
func _rueckwaerts() -> void:                             # doch nicht rein: Tor wieder auf, rückwärts raus
	_tor_an("obena", true); zustand = Z.RAUS; _zt = 0.0; var x := _welt(Vector3(0, 0, 4.6), rahmen.basis); x.origin.y = _boden(x.origin) + .01; _fahre(x, 2.6, true); _kamera_heim(2.4)
func _klemmt(_k: String) -> void: if _uhr - float(get_meta("klemmt_t", -99.0)) > 8.0: set_meta("klemmt_t", _uhr); _sag("tor_klemmt")

# ---------------------------------------------------------------- Aufzug
func _verschwunden() -> void:
	var p := _polizei(); if p and p.has_method("give_up"): p.give_up(_gesehen)
func _aufzug(dt: float) -> void:
	var runter := zustand == Z.RUNTER; var D := 4.5 if has_meta("war_unten") else 6.2; var f := 3.0 if _schnell else 1.0; _fahrt += dt * f; var t := _fahrt; var k := "unten" if (_hin == runter) else "oben"
	var v := smoothstep(.5, 1.7, t) * (1.0 - smoothstep(D - 1.5, D - .45, t)) * 2.7; set_meta("weg", float(get_meta("weg", 0.0)) + (-v if runter else v) * dt * f)
	var stoss := exp(-absf(t - .55) * 9.0) + exp(-absf(t - D + .42) * 10.0) * 1.3; _ruettel = clampf(v * .10 + stoss * .55, 0.0, 1.0); _flackern = 1.0 - .75 * (exp(-pow((t - .62) / .07, 2.0)) + exp(-pow((t - 3.3) / .05, 2.0)) + .6 * exp(-pow((t - D + .4) / .06, 2.0)))
	Sfx.pegel(_k_auf, lerpf(-34.0, -5.0, clampf(v / 1.6, 0.0, 1.0))); _k_auf.pitch_scale = .72 + .28 * clampf(v / 2.7, 0.0, 1.0)
	if t > D - .45 and not get_meta("halt", false): set_meta("halt", true); _klack(_b.global_position, 2.0, .62)
	_streifen(v, k); _soll.origin.y = MITTE.y - (TIEFE if (_hin == runter) else 0.0) - .004 * stoss
	if not _hin and t > 1.9: # der eigentliche Sprung: Kabine ist zu, Kamera steht drin, beide Kabinen sehen gleich aus
		if runter: _raum_laden(true)
		_hin = true; var d := Vector3(0, -TIEFE if runter else TIEFE, 0); _soll.origin += d; _soll.origin.y = MITTE.y - (TIEFE if runter else 0.0); _b.global_transform = _soll; _b.safe_pos = _soll.origin; if _b is RigidBody3D: _b.reset_physics_interpolation()
		_kam_schieben(d); _welt_zeigen(not runter); (_kab.unten as Node3D).visible = runter; if _raum: _raum.visible = runter
		_kabine_licht("oben" if runter else "unten", 0.0); var sk: Node = welt.sys.get("sky") if welt and welt.get("sys") is Dictionary else null; if sk and sk.has_method("sofort"): sk.sofort()
	_kabine_licht("unten" if (_hin == runter) else "oben", 1.0)
	if t >= D:
		if not runter: set_meta("war_unten", true)        # ab dem zweiten Mal fährt er zügiger
		_k_auf.stop(); _ruettel = 0.0; _flackern = 1.0; set_meta("halt", false); for o in _streif: o.visible = false
		_gd = -1.0; _gt = 0.0; _neu(Z.RAUS_U if runter else Z.AUF_O)
func _streifen(v: float, k: String) -> void:
	var w := float(get_meta("weg", 0.0)); _schacht.set_shader_parameter("weg", w); var z := fposmod(.3 - w, 2.4); var e := smoothstep(.20, .55, z) * (1.0 - smoothstep(1.75, 2.10, z)) * clampf(v * 1.5, .0, 1.0)
	for o in _streif: o.visible = e > .01; o.light_energy = e * 2.4; o.global_position = (_kab[k] as Node3D).to_global(Vector3(float(o.get_meta("sg")) * 1.78, z, 0))
## Oberwelt unten ausblenden (spart alles, was man eh nicht sieht); Kollision und Nachladen bleiben
func _welt_zeigen(an: bool) -> void:
	if an: for n in _versteckt_welt: if is_instance_valid(n): n.visible = true
	if an: _versteckt_welt.clear(); return
	if not _versteckt_welt.is_empty() or welt == null or not welt.get("sys") is Dictionary: return
	for k: String in ["ground", "buildings", "nature", "landmarks", "props", "life"]:
		var n: Variant = welt.sys.get(k); if is_instance_valid(n) and n is Node3D and n.visible: n.visible = false; _versteckt_welt.append(n)

# ---------------------------------------------------------------- Unten
func platz() -> Transform3D: return Transform3D((rahmen.basis * Basis(Vector3.UP, _dreh)).orthonormalized(), rahmen * BUEHNE + Vector3(0, .008 + (maxf(0.0, _hub - AUTO_FREI) if _ist_auto() else _hub) - TIEFE, 0))
const EIN_AUTO := 2.7           ## s: Tuer auf, einsteigen, Tuer zu
const AUTO_FREI := .148          ## Der Opel Rocks steht mit den Raedern neben dem Tisch: erst wenn der den Wagenboden erreicht, geht es hoch
static func _ist_auto() -> bool: return is_instance_valid(Game.player) and Game.player.get("raeder") is Array
func _stellplatz() -> Transform3D: _dreh = 0.0; _buehne_stellen(); return platz()
func _halte_auf_buehne(_dt: float) -> void: if _haelt: _soll = platz()
func _buehne(dt: float) -> void:
	var h := move_toward(_hub, _hub_ziel, dt * .22); var faehrt := not is_equal_approx(h, _hub); if faehrt and not _k_hub.playing and _k_hub.stream: _k_hub.play()
	elif not faehrt and _k_hub.playing: _k_hub.stop()
	if is_equal_approx(h, _hub): return
	_hub = h; _buehne_stellen()
func _angekommen() -> void:
	for c: Node3D in crew.values(): c.platz_machen(false)
	_drin_t = 0.0; _soll = platz(); _b.st.engine_on = false; _ton("staender"); _klappe(1.0); _zone_setzen("werkstatt"); _aufsitzen(false); _hup.clear(); _rabatt_setzen(); _tafel_schreiben()
	var sp := _spaet(); var neu: bool = sp != null and not sp.entdeckt(); if sp: sp.entdecken()
	if Game.state is Dictionary: Game.state.werkstatt_entdeckt = true; Game.state.spaet_unten = true      # wer unten speichert, steht beim Laden vor dem Tor
	_sag("erstes_mal" if neu else ""); for c: Node3D in crew.values(): c.gruss()
	if not neu and _uhr - float(get_meta("tipp_t", -999.0)) > 600.0: set_meta("tipp_t", _uhr); Events.toast.emit("Spätschicht", ("Zweimal hupen [%s] bringt dich wieder nach oben." + (" Einmal hupen: Nachtangebote." if nacht() else "")) % Eingabe.label("hupe"), "info")
	angekommen.emit(); get_tree().create_timer(1.5).timeout.connect(func() -> void: if zustand == Z.DRIN: _hub_ziel = HUB)
func _klappe(z: float) -> void:
	if _ist_auto(): z = 0.0          # die Klemme haelt nur ein Vorderrad vom Moped
	var t := create_tween(); t.tween_method(func(v: float) -> void: _klapp = v; _buehne_stellen(), _klapp, z, .5).set_trans(Tween.TRANS_BACK if z > .5 else Tween.TRANS_SINE)
func _abfahren() -> void:
	if ui_auf: close()
	_zone_setzen(""); _hub_ziel = 0.0; _klappe(0.0); _sag("tschuess"); _kfrei = false; for c: Node3D in crew.values(): c.platz_machen(true)
	set_meta("phase", 0); _kamera_nach(_welt(Vector3(-2.7, 1.65, -3.2), Basis(), true).origin, 1.6, Vector3(0, .7, 0))
func _rein_unten(dt: float) -> void:
	match int(get_meta("phase", 0)):
		0:
			_soll = platz(); if _hub <= .001 and _zt > .7 and (_zt > 6.0 or crew.values().all(func(c: Node3D) -> bool: return c.weg_frei())): set_meta("phase", 1); _aufsitzen(true); _tor_an("untenb", true); _zt = 0.0; _k_hub.play()
		1:                                                 # Drehteller
			var zt := _zt - (EIN_AUTO if _ist_auto() else 0.0); _dreh = PI * smoothstep(.1, 2.3, zt); _buehne_stellen(); _soll = platz(); if zt > 2.35: _k_hub.stop(); set_meta("phase", 2); _b.st.engine_on = true; _ton("kick"); _fahre(_welt(Vector3.ZERO, rahmen.basis * Basis(Vector3.UP, PI), true), 3.4); _kamera_kabine(-1.0, true, 3.4)
		2: if _gleite(dt) and _kt >= _kd: _neu(Z.SCHLUSS_U); for c: Node3D in crew.values(): c.platz_machen(false)
func _raus_oben() -> void: _k_raum.stop(); var x := _welt(netz.ausfahrt(), rahmen.basis * Basis(Vector3.UP, PI)); x.origin.y = _boden(x.origin) + .01; _fahre(x, 2.7); _kamera_heim(2.6)
## Fahrer absteigen lassen oder wieder draufsetzen
func _aufsitzen(auf: bool) -> void:
	if _b == null or auf == not _abgesessen: return
	_abgesessen = not auf; var r: Node3D = _b.get("rider"); if not is_instance_valid(r) or not r.has_method("absteigen"): return
	var auto := _ist_auto()          # ins Auto dauert es laenger: Tuer auf, hinein, Tuer zu
	if auf: r.top_level = false; r.aufsteigen(EIN_AUTO if auto else 1.0); return
	r.absteigen(2.6 if auto else 1.3); var pl := _welt(Vector3(-2.15, 0, -4.35), rahmen.basis * Basis(Vector3.UP, -1.05), true)
	get_tree().create_timer(2.75 if auto else 1.45).timeout.connect(func() -> void: if zustand == Z.DRIN and is_instance_valid(r): r.top_level = true; r.global_transform = pl; r.warte(crew.get("toni", _b)))

# ================================================================ Kamera
func _kamera_an() -> void:
	if _kam_an: return
	_alt_kam = get_viewport().get_camera_3d(); _kam_an = true; if _alt_kam == null: _alt_kam = _kam
	_kam.global_transform = _alt_kam.global_transform; _kam.fov = _alt_kam.fov; _kam.attributes = _alt_kam.attributes; _kam.make_current(); Game.camera = _kam; _kblick = _kam.global_position - _kam.global_basis.z * 3.0; var rig := _alt_kam.get_parent(); if rig and rig.has_method("_kopf_weg"): rig._kopf_weg(false)
## Bahn der Kamera über Zwischenpunkte, Blick folgt dem Moped (versetzt um "ziel")
func _bahn(P: Array[Vector3], sek: float, ziel: Vector3) -> void:
	_kamera_an(); _kfrei = false; _kv = _kam.global_transform; _kfov0 = _kam.fov; _kurve = Curve3D.new(); P.push_front(_kam.global_position)
	for i in P.size(): var t := (P[mini(i + 1, P.size() - 1)] - P[maxi(i - 1, 0)]) * .20 if i > 0 and i < P.size() - 1 else Vector3.ZERO; _kurve.add_point(P[i], -t, t)
	_kt = 0.0; _kd = maxf(sek, .01); _kziel = ziel
func _kamera_nach(p: Vector3, sek: float, ziel := Vector3(0, .6, 0)) -> void: var P: Array[Vector3] = [p]; _bahn(P, sek, ziel)
func _kamera_kabine(sg: float, unten: bool, sek: float) -> void:
	var P: Array[Vector3] = [_welt(Vector3(-.45 * sg, 1.62, 1.95 * sg), Basis(), unten).origin, _welt(Vector3(-1.62 * sg, 1.92, .98 * sg), Basis(), unten).origin]; _bahn(P, sek, Vector3(0, .62, 0))
func _kamera_raum(sek: float) -> void: _khoch = .34; var P: Array[Vector3] = [_welt(Vector3(-.6, 1.65, -1.7), Basis(), true).origin, _orbit()]; _kwink = 2.35; P[1] = _orbit(); _bahn(P, sek, Vector3(0, .62, 0))
func _orbit() -> Vector3:
	var r := 3.15 - _khoch * .5; var c := rahmen.affine_inverse() * (_welt(BUEHNE).origin); var p := c + Vector3(sin(_kwink) * -r, .55 + _khoch * 2.1 + _hub * .6, cos(_kwink) * -r) * Vector3(1, 1, -1); p.x = clampf(p.x, -5.6, 5.8); p.z = clampf(p.z, -11.0, -2.0); return _welt(p, Basis(), true).origin
func _kam_schieben(d: Vector3) -> void:
	_kam.global_position += d; _kblick += d; _kv.origin += d; if _kurve: for i in _kurve.point_count: _kurve.set_point_position(i, _kurve.get_point_position(i) + d)
func _kamera_heim(sek: float) -> void:                   # dem Moped nach draußen folgen, danach übernimmt die Spielkamera
	var sg := 1.0 if _rueck else -1.0; var P: Array[Vector3] = [_welt(Vector3(.5 * sg, 1.7, 1.3)).origin, _welt(Vector3(-.75, 1.75, 2.0)).origin]; if _rueck: P = [_welt(Vector3(-.9, 1.8, 1.5)).origin, _welt(Vector3(-2.6, 2.1, 7.4)).origin]
	_bahn(P, sek, Vector3(0, .8, 0))
func _kamera_zurueck(hart := false) -> void:
	if not _kam_an: return
	_kam_an = false; _kfrei = false; _kurve = null; var c := _alt_kam; if not is_instance_valid(c) or c == _kam: return
	if get_viewport().get_camera_3d() != _kam: return           # jemand anderes filmt gerade
	c.make_current(); Game.camera = c; var rig := c.get_parent(); if rig and rig.has_method("schnitt"): rig.schnitt(); if not hart and rig and "mode" in rig and rig.has_method("_kopf_weg"): rig._kopf_weg(rig.mode in ["helm", "lenker"])
func _process(dt: float) -> void:
	if _kab.is_empty() or _fern and zustand == Z.ZU and not _haelt and not _kam_an: return
	if _tore.obena.offen > .01 or zustand in [Z.EIN, Z.SCHLUSS] or zustand in [Z.AUF_O, Z.RAUS]: _kabine_licht("oben", 1.0)
	elif zustand == Z.ZU and (_kablicht.oben as Light3D).visible: _kabine_licht("oben", 0.0)
	if zustand in [Z.RAUS_U, Z.DRIN, Z.REIN_U, Z.SCHLUSS_U]: _kabine_licht("unten", .8)
	var oben: bool = _tore.obena.offen > .01 or MITTE.y - TIEFE + 5.0 < (_b.global_position.y if _haelt and is_instance_valid(_b) else 0.0)
	for i in _lampen.size(): _lampen[i].set_shader_parameter("staerke", 3.0 if (i % 2 == 1) == oben else .12)
	if not _kam_an or not _haelt or not is_instance_valid(_b): return
	var m := _b.get_global_transform_interpolated().origin; _kt = minf(_kt + dt, _kd)
	if _kurve: var s := _kt / _kd; s = s * s * (3.0 - 2.0 * s); _kam.global_position = _kurve.sample_baked(s * _kurve.get_baked_length(), true); if _kt >= _kd and zustand == Z.DRIN: _kurve = null; _kfrei = true
	if _kfrei: # frei drehen: rechter Stick oder Maus; sonst ganz langsam von selbst
		var j := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X); var h := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y); _kwink -= (j if absf(j) > .16 else 0.0) * dt * 1.8; _khoch = clampf(_khoch + (h if absf(h) > .16 else 0.0) * dt, .05, 1.0); _kwink += sin(_uhr * .16) * dt * .05; _kam.global_position = _kam.global_position.lerp(_orbit(), 1.0 - exp(-dt * 6.0))
	_kblick = _kblick.lerp(m + _kziel, 1.0 - exp(-dt * 5.0)); var b := Basis.looking_at(_kblick - _kam.global_position) if _kblick.distance_to(_kam.global_position) > .05 else _kam.global_basis
	var u := smoothstep(0.0, .8, _kt); var q := _kam.global_basis.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), u); _kam.fov = lerpf(_kam.fov, 68.0 if zustand not in [Z.DRIN, Z.RAUS_U] else 58.0, 1.0 - exp(-dt * 2.2))
	if _ruettel > .001: var t := _uhr * 21.0; q = q * Quaternion.from_euler(Vector3(_rausch.get_noise_2d(t, 1.0), _rausch.get_noise_2d(t, 7.0), _rausch.get_noise_2d(t, 13.0) * 1.4) * .030 * _ruettel); _kam.global_position.y += _rausch.get_noise_2d(t * 1.4, 21.0) * .012 * _ruettel
	_kam.global_basis = Basis(q)

# ================================================================ Schnittstelle fürs Werkstatt-Menü
func open() -> void:
	ui_auf = true; _raum_laden(true); if _raum: _raum.visible = true; (_kab.unten as Node3D).visible = true
	_kabine_licht("unten", .8); _stimmung_setzen(); if zustand != Z.DRIN: _hub = HUB; _buehne_stellen()
	_hub_ziel = HUB; _rabatt_setzen(); _tafel_schreiben()
func close() -> void:
	ui_auf = false; _hup.clear(); if handel: handel.abbrechen()
	if zustand == Z.DRIN:
		if _kam_an: _kam.make_current(); Game.camera = _kam
	elif not versteckt(): _hub_ziel = 0.0; if _raum: _raum.visible = false; (_kab.unten as Node3D).visible = false; _kabine_licht("unten", 0.0)
func camera_for(slot: String) -> Transform3D:
	var p := platz(); var f := {pos = Vector3(0, .55, 0), dist = 2.9, seite = 1.0}; var v: Variant = _b.get("visual") if is_instance_valid(_b) else (Game.player.get("visual") if is_instance_valid(Game.player) else null)
	if slot != "" and v and v.has_method("fokus"): f = v.fokus(slot)
	var z := p * (f.pos as Vector3); var r := float(f.dist); var o := p.basis * Vector3(float(f.seite) * .86, .34 if slot != "" else .30, -.42 if (f.pos as Vector3).z < .1 else .34).normalized() * r; var k := _lok(z + o); k.x = clampf(k.x, -5.9, 6.2); k.z = clampf(k.z, -11.4, -1.9); k.y = clampf(k.y, .35, 3.0); var a := _welt(k, Basis(), true).origin; return Transform3D(Basis.looking_at(z - a), a)
func mitarbeiter() -> Array:
	var L := []; var sp := _spaet(); var N := {toni = ["Toni", "Motor"], jessi = ["Jessi", "Vergaser und Elektrik"], olaf = ["Olaf", "Fahrwerk und Blech"]}
	for id: String in N: L.append({id = id, name = N[id][0], rolle = N[id][1], knoten = crew.get(id), stufe = sp.stufe(id) if sp else 0, rabatt = sp.rabatt(id) if sp else 0.0, arbeitet = crew.has(id) and crew[id].arbeitet()})
	return L
func zustaendig(slot: String) -> String:
	var v: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null; var w := ""; if v and v.has_method("wer"): w = str(v.wer(slot))
	if w in ["toni", "jessi", "olaf"]: return w
	if slot in ["vergaser", "luftfilter", "zuendung", "kerze", "membran", "scheinwerfer", "ruecklicht", "blinker", "hupe", "tacho", "griffe", "unterlicht"]: return "jessi"
	return "toni" if slot in ["zylinder", "kolben", "kurbelwelle", "kopf", "gehaeuse", "kupplung", "primaer", "getriebe", "ritzel", "kette", "motor", "extra"] else "olaf"
func arbeite(slot: String, wer := "", sekunden := 4.0) -> void:
	if wer == "": wer = zustaendig(slot)
	if crew.has(wer) and _raum.visible: await crew[wer].arbeite(slot, sekunden)
	else: await get_tree().create_timer(sekunden).timeout
	fertig_gearbeitet.emit(slot, wer)

# ---------------------------------------------------------------- Vertrauen, Geld, Sprüche
func rabatt() -> float: var sp := _spaet(); return clampf((float(sp.rabatt("")) if sp else 0.0) + (.08 if nacht() else 0.0), 0.0, .35)
func _rabatt_setzen() -> void: if is_instance_valid(Game.player) and Game.player.get("verschleiss"): Game.player.verschleiss.rabatt = rabatt()
func lohn(slot: String, basis: float) -> int: var sp := _spaet(); return int(round(basis * (1.0 - clampf((float(sp.rabatt(zustaendig(slot))) if sp else 0.0) + (.08 if nacht() else 0.0), 0.0, .35))))
func nachtangebote() -> Array: return handel.angebote() if handel else []
func annehmen(id: String) -> bool: return handel.annehmen(id) if handel else false
func spruch(wer: String, lage: String) -> void:
	if texte == null: return
	var t: String = texte.zeile(wer, lage, self); if t != "": Events.say.emit(wer.capitalize(), t, clampf(1.6 + t.length() * .055, 2.2, 6.5)); if crew.has(wer): crew[wer].redet(clampf(1.2 + t.length() * .05, 1.5, 6.0))
func _sag(lage: String) -> void:
	if texte == null: return
	var w: Array = texte.waehle(lage, self); if w.size() == 2: spruch(w[0], w[1])
