extends Node3D
## Verkaufshalle ZWEIRAD-HÄNDLER: stellt alle Katalog-Mopeds (nach Preis) auf Podeste, Preisschilder, Teilewand, Hofreihe, Gebraucht-Ecke.
## Gebäude selbst: blender/wz_shop.py -> wahrzeichen/shop.glb (setzt landmarks.gd). Lädt nur, wenn Kamera oder Fahrer nah sind; räumt danach wieder auf.
##
##   build(world)                 einmal beim Weltaufbau (landmarks vorher)      signal ready_to_show   alles steht
##   open() / close()             Händler-Menü auf/zu: lädt sofort, Teller drehen sich / räumt Vorschau weg
##   slots() -> Array             [{id, name, preis, da, platz, pos, gross}] in Reihenfolge der Kamerafahrt
##   camera_for(id) -> Transform3D  Blick auf ein Podest (gedacht für FOV = SICHT); setzt den Teller in Bewegung
##   camera_total() -> Transform3D  Überblick über die Halle
##   show_bike(id, cfg)           zeigt das Moped mit fremder Ausstattung/Farbe (Game.config()-Form); cfg leer = wieder Serie
##   angebot(id, preis)           Angebot des Tages aufs Preisschild (preis < 0 = weg)     schilder_neu()   Schilder neu schreiben
##   dreh(id, an) · fertig() -> bool · geladen() -> bool · frei_platz() -> Transform3D  Platz im Hof für das neue Moped
signal ready_to_show
const BV := preload("res://scripts/bike/bike_visual.gd")
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const Wirt := preload("res://scripts/jobs/wirtschaft.gd")
const DIR := "res://assets/models/wahrzeichen/"
const MOPED := "res://assets/models/mopeds/%s.glb"
const VK := preload("res://scripts/shop/verkaeufer.gd")
const Faeden := preload("res://scripts/core/faeden.gd")
const SICHT := 46.0
const NAH := 85.0                                    ## ab hier wird geladen (Abstand zur Hallenmitte)
const WEG := 125.0                                   ## ab hier wird aufgeräumt
const HOF_FARBEN := ["#c8391f", "#e2b02c", "#2f6f8f", "#efe9da", "#3f6b45", "#1d2226"]
## Teile an der Wand: je Reihe (von oben) Knoten aus den Moped-Modellen; fehlende werden übersprungen
const WAND := [["auspuff__resonanz", "auspuff__doppel", "auspuff__sport", "auspuff__stock", "auspuff__resonanz"], ["felgen__alu__h", "reifen__gelaende__h", "lenker__enduro", "felgen__stock__h", "lenker__stummel", "reifen__slick__h", "felgen__alu__v", "lenker__stock"],
	["sitzbank__hoecker", "zylinder__90", "vergaser__28", "scheinwerfer__led", "daempfer__sport", "zylinder__70", "sitzbank__lang", "luftfilter__sport", "vergaser__21", "zylinder__60", "scheinwerfer__maske", "daempfer__offroad"]]
var welt: Node3D
var daten := {}
var plaetze: Array[Dictionary] = []                  ## {id, pos, w, gross, teller, inhalt, mi, schild, da}
var _mats := {}
var _netze := {}                                     ## id -> {mesh, mats, lack: Array[int]}
var _extra: Array[Node3D] = []                       ## Hof, Gebraucht, Bühne, Teilewand
var _vorschau: Node3D
var _vor_id := ""
var _vor_soll := {}                                  ## Ausstattung für _vor_id, solange dessen Modell noch im Hintergrund geladen wird
var _vor_alt := {}                                   ## id -> zuletzt gezeigte Vorschau, versteckt: beim nächsten Mal sofort da (höchstens VOR_MAX)
var _vor_holt := {}                                  ## Modelldateien, die ein Nebenfaden gerade für die Vorschau liest
const VOR_MAX := 2
## Freie Stellen rechts in der Halle (blender/wz_shop.py kennt sie nicht): seit R125 und Rocks reichen die elf Podeste nicht
const MEHR := [{p = [14.004, 0.0, -14.14], w = 178.03, g = 0}, {p = [16.002, 0.0, -11.237], w = 178.03, g = 0}, {p = [15.05, 0.0, -8.97], w = 178.03, g = 0}, {p = [7.6, 0.0, -12.7], w = -114.0, g = 0}]
var _fokus := ""
var probe: Node                                      ## scripts/shop/probefahrt.gd: showroom.probe.start(id)
var _dreht := {}
var _offen := false
var _laeuft := false
var verkaeufer: Node3D                               ## steht hinter der Theke (nur solange der Laden geladen ist)
var _da := false
var _lauf := 0                                       ## Nummer des Ladevorgangs (Abbruch, wenn sie sich ändert)
var _backt := {}                                     ## laufende Arbeiten im Hintergrund: Auftrag -> true
var _halt := [false]                                 ## [true] = laufendes Backen beim nächsten Schritt abbrechen
var _sonde: ReflectionProbe
var _lichter: Array[Light3D] = []
var _angebot := {}
var _bild: ImageTexture
var _t := 0.0
var _nacht := 0.0
var probe_ersatz := ""                               ## nur für Testbilder: dieses Modell statt fehlender Mopeds zeigen

func build(w: Node3D) -> void:
	welt = w; name = "showroom"
	if not FileAccess.file_exists(DIR + "shop.daten.txt") or not ResourceLoader.exists(DIR + "shop.glb"): push_warning("Shop nicht gebacken (blender/wz_shop.py)"); return
	daten = JSON.parse_string(FileAccess.get_file_as_string(DIR + "shop.daten.txt")); position = _v(daten.o)
	var lm: Node = w.sys.get("landmarks") if w and "sys" in w else null
	if lm and "mats" in lm: _mats = lm.mats
	var ids := katalog(); var P: Array = daten.platz.duplicate(); P.append_array(daten.mehr); P.append_array(MEHR)
	for id: String in ids.duplicate():                  # das Auto braucht den großen Teller
		if Fahrzeug.auto(id) and P.size() > 6 and int(P[6].g) == 1: plaetze.append({id = id, pos = _v(P[6].p), w = float(P[6].w), gross = true, da = false, mi = null}); ids.erase(id); P.remove_at(6)
	# Der größte Teller ist fürs teuerste Moped: er steht hinten in der Liste
	for i in mini(ids.size(), P.size()): plaetze.append({id = ids[i], pos = _v(P[i].p), w = float(P[i].w), gross = int(P[i].g) == 1, da = false, mi = null})
	if ids.size() < int(daten.platz.size()) and not ids.is_empty():
		var g: Dictionary = P[daten.platz.size() - 1]; plaetze[-1].merge({pos = _v(g.p), w = float(g.w), gross = true}, true)
	for p in plaetze: _podest(p)
	_beleuchtung(); probe = load("res://scripts/shop/probefahrt.gd").new(); probe.showroom = self; add_child(probe)
	Events.time_changed.connect(_zeit); Events.graphics_changed.connect(_stufe); Events.bike_config_changed.connect(func() -> void: if _da: schilder_neu())
	_stufe(str(Game.settings.get("preset", "hoch"))); _zeit(15.0); await get_tree().process_frame

static func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
## Alle Mopeds aus dem Katalog, billigstes zuerst
static func katalog() -> Array:
	var ids: Array = (Game.catalog.get("bikes", {}) as Dictionary).keys().filter(func(b: String) -> bool: return not Game.geheim(b)); ids.sort_custom(func(a: String, b: String) -> bool:
		var x := int(Wirt.moped_neu(a)); var y := int(Wirt.moped_neu(b)); return x < y or x == y and a < b)
	return ids
func geladen() -> bool: return _da
func fertig() -> bool: return _da and not _laeuft
func slots() -> Array:
	var L := []
	for i in plaetze.size(): var p := plaetze[i]; L.append({id = p.id, name = str(Game.catalog.bikes[p.id].name), preis = int(Wirt.moped_neu(p.id)), da = _gibt(p.id), platz = i, pos = to_global(p.pos), gross = p.gross})
	return L
func _platz(id: String) -> Dictionary:
	for p in plaetze: if p.id == id: return p
	return {}
func _gibt(id: String) -> bool: return Fahrzeug.datei(id) != "" or probe_ersatz != ""

# ---------------------------------------------------------------- Podeste, Licht
func _podest(p: Dictionary) -> void:
	var n := Node3D.new(); n.name = "platz_" + str(p.id); n.position = p.pos; add_child(n); var f := DIR + ("shop_teller" if p.gross else "shop_podest")
	p.h = .26 if p.gross else .15; p.r = 1.48 if p.gross else 1.2
	if ResourceLoader.exists(f + ".glb"):
		var s: Node3D = (load(f + ".glb") as PackedScene).instantiate(); n.add_child(s)
		for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = 90.0
			if _mats.has("flaeche_innen"): mi.material_override = _mats.flaeche_innen
	var b := StaticBody3D.new(); var c := CollisionShape3D.new(); var z := CylinderShape3D.new(); z.radius = p.r; z.height = p.h; c.shape = z; c.position.y = float(p.h) * .5; b.add_child(c); b.collision_layer = 1; b.collision_mask = 0; b.set_meta("surface", "concrete"); n.add_child(b)
	var t := Node3D.new(); t.name = "teller"; t.position.y = p.h; t.rotation.y = deg_to_rad(p.w); n.add_child(t); p.teller = t; p.knoten = n

func _beleuchtung() -> void:
	var h: Dictionary = daten.halle; var o := _v(daten.achse.o); var x := (_v(daten.achse.x) - o).normalized(); var y := (_v(daten.achse.y) - o).normalized(); var B := Basis(x, Vector3.UP, -y)
	_sonde = ReflectionProbe.new(); _sonde.size = Vector3(h.s[0], h.s[1], h.s[2]); _sonde.interior = true; _sonde.box_projection = true; _sonde.update_mode = ReflectionProbe.UPDATE_ONCE; _sonde.max_distance = 40.0; _sonde.mesh_lod_threshold = 3.0
	_sonde.ambient_mode = ReflectionProbe.AMBIENT_COLOR; _sonde.ambient_color = Color(1.0, .955, .90); _sonde.ambient_color_energy = .5; _sonde.transform = Transform3D(B, _v(h.m)); _sonde.origin_offset = Vector3(0, -.7, 0); _sonde.visible = false; add_child(_sonde)
	for p in plaetze:                                    # ein Deckenstrahler je Podest, schräg von vorn
		var s := SpotLight3D.new(); s.spot_range = 7.5; s.spot_angle = 27.0 if p.gross else 24.0; s.spot_angle_attenuation = .55; s.spot_attenuation = .8; s.light_color = Color(1, .945, .87); s.light_specular = .8; s.shadow_enabled = p.gross; s.shadow_blur = 1.6; s.distance_fade_enabled = true; s.distance_fade_begin = 40.0; s.distance_fade_length = 12.0; add_child(s)
		s.look_at_from_position(to_global(p.pos + x * -1.1 - y * 1.7 + Vector3(0, 4.0, 0)), to_global(p.pos + Vector3(0, .5, 0))); s.visible = false; _lichter.append(s)
func _zeit(h: float) -> void:
	_nacht = 1.0 - smoothstep(5.8, 7.4, h) * (1.0 - smoothstep(19.6, 21.0, h)); if _sonde: _sonde.ambient_color_energy = lerpf(.62, .40, _nacht)
	for s in _lichter: s.light_energy = lerpf(7.0, 5.0, _nacht)
	if _da and absf(_nacht - float(get_meta("sonde_n", -1.0))) > .2: _spiegeln()
func _spiegeln() -> void:                              # Spiegelung im Boden neu aufnehmen
	set_meta("sonde_n", _nacht); _sonde.update_mode = ReflectionProbe.UPDATE_ONCE; _sonde.position += Vector3(0, .0005 if _sonde.position.y < _v(daten.halle.m).y + .0002 else -.0005, 0)
func _stufe(p: String) -> void: set_meta("stufe", p); if _sonde: _sonde.visible = _da and p != "niedrig"

# ---------------------------------------------------------------- Laden und Aufräumen
func _process(dt: float) -> void:
	if plaetze.is_empty(): return
	if not _vor_holt.is_empty(): _vor_geholt()
	for p in plaetze:
		if _dreht.get(p.id, false) and p.teller: (p.teller as Node3D).rotation.y += dt * .22
	_t += dt
	if _t < .3: return
	_t = 0.0; var a := _abstand()
	if is_instance_valid(verkaeufer): verkaeufer.blickziel = _wer()
	if (_offen or a < NAH) and not _da and not _laeuft: _laden()
	elif not _offen and a > WEG and (_da or _laeuft): _raeumen()
	for s in _lichter: s.visible = _da and (_offen or a < 48.0)
func _abstand() -> float:
	var m := to_global(_v(daten.halle.m)); var a := INF
	for n: Node3D in [Game.ich(), get_viewport().get_camera_3d()]: if is_instance_valid(n) and n.is_inside_tree(): a = minf(a, n.global_position.distance_to(m))
	return a

func _laden() -> void:
	_laeuft = true; _lauf += 1; var nr := _lauf
	var folge := range(plaetze.size()); folge.reverse(); var wand := false; var erste := ""
	for i: int in folge:                                 # das Prachtstück zuerst
		var p := plaetze[i]; var n: Dictionary = await _netz(p.id, not wand)
		if nr != _lauf: return
		if n.is_empty(): _verhuellt(p); continue
		if is_instance_valid(p.get("tuch")): (p.tuch as Node).queue_free()
		wand = true; erste = p.id if erste == "" else erste; p.da = true; p.mi = _stelle(n, p.teller, Transform3D()); (p.mi as Node3D).visible = not bool(p.get("weg", false))
		if p.id == _vor_id and is_instance_valid(_vorschau): (p.mi as Node3D).visible = false
		await get_tree().process_frame
	if nr != _lauf: return
	_umgebung(); await schilder_neu()
	if nr != _lauf: return
	_da = true; _laeuft = false; _sonde.visible = str(get_meta("stufe", "hoch")) != "niedrig"; _spiegeln(); ready_to_show.emit()

## Das Spiel wird geschlossen (oder die Stadt abgebaut), während im Hintergrund gebacken wird: abbrechen und einsammeln. Einfach warten geht nicht, siehe core/faeden.gd
func _exit_tree() -> void:
	_lauf += 1; _halt[0] = true; for k: int in _backt: Faeden.warte(k)
	_backt.clear()
func _raeumen() -> void:
	_lauf += 1; _laeuft = false; _da = false; _halt[0] = true; _halt = [false]; _vor_weg(); _vor_leeren()
	for p in plaetze:
		p.da = false
		if is_instance_valid(p.mi): (p.mi as Node).queue_free()
		p.mi = null
		if is_instance_valid(p.get("tuch")): (p.tuch as Node).queue_free()
		p.erase("tuch")
	for n in _extra: if is_instance_valid(n): n.queue_free()
	if is_instance_valid(verkaeufer): verkaeufer.queue_free()
	verkaeufer = null; _extra.clear(); _netze.clear(); _sonde.visible = false

## Noch kein Modell da: Moped unter einem Tuch (blender/wz_shop_huelle.py). Kommt das Modell dazu, verschwindet es von selbst.
func _verhuellt(p: Dictionary) -> void:
	if is_instance_valid(p.get("tuch")) or not ResourceLoader.exists(DIR + "shop_huelle.glb"): return
	var s: Node3D = (load(DIR + "shop_huelle.glb") as PackedScene).instantiate(); s.name = "tuch"; (p.teller as Node3D).add_child(s); p.tuch = s
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 60.0
		if _mats.has("flaeche_innen"): mi.material_override = _mats.flaeche_innen

## Ein Moped zu wenigen Flächen verschmelzen (im Hintergrund, mit Fernstufen)
func _netz(id: String, mit_wand := false) -> Dictionary:
	if _netze.has(id): return _netze[id]
	var q := id if Fahrzeug.datei(id) != "" else probe_ersatz
	if q == "": return {}
	var pf := Fahrzeug.datei(q); ResourceLoader.load_threaded_request(pf)
	while ResourceLoader.load_threaded_get_status(pf) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await get_tree().process_frame
	var halt := ResourceLoader.load_threaded_get(pf); if halt == null: return {}
	var v: Node3D = Fahrzeug.sicht(q); v.visible = false; add_child(v); var cfg: Dictionary = Game.stock_config(id); v.setup(q, cfg); await get_tree().process_frame
	if v.has_method("parken"): v.parken(true)
	var teile := _sammeln(v, v.global_transform.affine_inverse()); var st := teile.size()
	var auf := {}
	if mit_wand and v.get("kn") is Dictionary: auf = _wandteile(v)
	var erg := {}; var k := WorkerThreadPool.add_task(_backe.bind(teile, auf, erg, _halt), false, "Moped fuer den Laden"); _backt[k] = true
	while not WorkerThreadPool.is_task_completed(k): await get_tree().process_frame
	_backt.erase(k); Faeden.warte(k); v.queue_free()
	if st == 0 or erg.get("netz") == null: return {}
	var n := {mesh = erg.netz, mats = teile.keys(), lack = [], teil = [], id = q}
	for i in n.mats.size():
		for m: String in ["lack", "teil"]: if v.mats.get(m) == n.mats[i]: n[m].append(i)
	_netze[id] = n
	if erg.get("wand"):
		var mi := MeshInstance3D.new(); mi.mesh = erg.wand
		for i in auf.size(): mi.set_surface_override_material(i, auf.keys()[i])
		mi.visibility_range_end = 45.0; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi); _extra.append(mi)
	return n

## Material -> Array[[Mesh, Fläche, Lage]] aller sichtbaren Netze unter v
static func _sammeln(v: Node3D, inv: Transform3D) -> Dictionary:
	var d := {}
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		var p: Node = mi; var an := true
		while p != v: an = an and (p as Node3D).visible if p is Node3D else an; p = p.get_parent()
		if not an or mi.mesh == null: continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i); if m: (d.get_or_add(m, []) as Array).append([mi.mesh, i, inv * mi.global_transform])
	return d
static func _backe(teile: Dictionary, auf: Dictionary, erg: Dictionary, halt: Array) -> void:
	erg.netz = _backen(teile, true, halt); if not auf.is_empty(): erg.wand = _backen(auf, true, halt)
static func _backen(d: Dictionary, lod: bool, halt := [false]) -> ArrayMesh:
	var im := ImporterMesh.new()
	for m in d:
		var st := SurfaceTool.new()
		for q in d[m]:
			if halt[0]: return null
			st.append_from(q[0], q[1], q[2])
		var a := st.commit_to_arrays(); if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null: continue
		var art := 0; var z: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()          # Zusatzwerte (CUSTOM) brauchen ihr Format, sonst nimmt die Grafikkarte die ganze Flaeche nicht an
		for k in 4:
			var c: Variant = a[Mesh.ARRAY_CUSTOM0 + k]; if c is PackedFloat32Array: art |= (Mesh.ARRAY_CUSTOM_R_FLOAT + clampi(c.size() / maxi(z, 1), 1, 4) - 1) << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + k * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
			elif c is PackedByteArray: art |= (Mesh.ARRAY_CUSTOM_RGBA8_UNORM if c.size() == z * 4 else Mesh.ARRAY_CUSTOM_RGBA_HALF) << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + k * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, m, "", art)
	if im.get_surface_count() == 0 or halt[0]: return null
	if lod: im.generate_lods(60.0, 25.0, [])
	return im.get_mesh()
func _stelle(n: Dictionary, an: Node3D, t: Transform3D, ersatz := {}) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = n.mesh; mi.transform = t; mi.lod_bias = 1.6
	for i in n.mats.size(): mi.set_surface_override_material(i, n.mats[i])
	for k in ersatz: for i: int in n[k]: mi.set_surface_override_material(i, ersatz[k])
	an.add_child(mi); return mi

## Teile an die Wand hängen: längste Achse waagerecht, dünnste nach vorn, reihenweise verteilt
func _wandteile(v: Node3D) -> Dictionary:
	var W: Dictionary = daten.wand; var o := _v(W.p); var X := _v(W.x) - o; var L := X.length(); X /= L; var Y := Vector3.UP; var Z := X.cross(Y); var d := {}; var kn: Dictionary = v.kn; var hoehen := [2.10, 1.36, .62]
	for r in WAND.size():
		var S: Array[Dictionary] = []; var breit := 0.0
		for nm: String in WAND[r]:
			var ks: Array = kn.keys().filter(func(k: String) -> bool: return k == nm or k.begins_with(nm + "__") and (nm.begins_with("daempfer") or nm.begins_with("zylinder"))); var T := []; var bb := AABB()
			for k: String in ks:
				var mi := kn[k] as MeshInstance3D; if mi == null: continue
				var g: Transform3D = v.global_transform.affine_inverse() * mi.global_transform; bb = g * mi.get_aabb() if T.is_empty() else bb.merge(g * mi.get_aabb())
				for i in mi.mesh.get_surface_count(): T.append([mi.mesh, i, g, mi.get_active_material(i)])
			if T.is_empty(): continue
			var s := bb.size; var ax := [0, 1, 2]; ax.sort_custom(func(a: int, b: int) -> bool: return s[a] > s[b]); var bas := Basis(); bas[ax[0]] = X; bas[ax[1]] = Y; bas[ax[2]] = Z
			if nm.begins_with("sitzbank") or nm.begins_with("luftfilter"): bas[ax[0]] = X; bas[1 if ax[0] != 1 else ax[1]] = Y; bas[3 - ax[0] - 1] = Z
			if bas.determinant() < 0.0: bas[ax[2]] = -bas[ax[2]]
			var w := s[ax[0]]; if breit + w + .10 > L - .2: continue
			breit += w + .10; S.append({t = T, b = bas, m = bb.get_center(), w = w, d = absf(s[ax[2]])})
		var lu := (L - breit) / maxf(1.0, S.size()); var x := lu * .5
		for q in S:
			var ziel: Vector3 = o + X * (x + float(q.w) * .5 + .05) + Y * float(hoehen[r]) + Z * (float(q.d) * .5 + .03); var tr := Transform3D(q.b, ziel) * Transform3D(Basis(), -q.m); x += float(q.w) + .10 + lu
			for u in q.t: (d.get_or_add(u[3], []) as Array).append([u[0], u[1], tr * u[2]])
	return d

## Hofreihe, Gebraucht-Ecke, Bühne: dieselben Netze in anderen Farben
func _verkaeufer() -> void:
	if is_instance_valid(verkaeufer) or not VK.gibt(): return
	verkaeufer = VK.new(); add_child(verkaeufer); var o := _v(daten.achse.o); var x := (_v(daten.achse.x) - o).normalized(); var y := (_v(daten.achse.y) - o).normalized()
	verkaeufer.transform = Transform3D(Basis(x * -1.0, Vector3.UP, y), o + x * 8.72 + y * 9.42); verkaeufer.beginne(_wer())    # Blick (-Z) über die Theke nach vorn
func _wer() -> Node3D:
	return Game.ich() if is_instance_valid(Game.player) and Game.player.is_inside_tree() else null
func _umgebung() -> void:
	_verkaeufer()
	var ids: Array = _netze.keys(); if ids.is_empty(): return
	for i in daten.draussen.size():
		var q: Dictionary = daten.draussen[i]; var n: Dictionary = _netze[ids[(i * 2 + 1) % ids.size()]]; _extra.append(_stelle(n, self, Transform3D(Basis(Vector3.UP, deg_to_rad(q.w)), _v(q.p)), _lackiert(n, HOF_FARBEN[i % 6], .35, 0.0)))
	for i in daten.gebraucht.size():
		var q: Dictionary = daten.gebraucht[i]; var n: Dictionary = _netze[ids[i % ids.size()]]; _extra.append(_stelle(n, self, Transform3D(Basis(Vector3.UP, deg_to_rad(q.w)), _v(q.p)), _lackiert(n, ["#8a4a34", "#6f7f6a"][i % 2], 1.0, .8)))
	var b: Dictionary = daten.buehne; var nb: Dictionary = _netze[ids[ids.size() / 2]]; _extra.append(_stelle(nb, self, Transform3D(Basis(Vector3.UP, deg_to_rad(b.w)), _v(b.p)), _lackiert(nb, "#2f6f8f", .5, 0.0)))
	for m in _extra: if m is MeshInstance3D: (m as MeshInstance3D).visibility_range_end = 95.0
static func _lackiert(n: Dictionary, farbe: String, schmutz: float, matt: float) -> Dictionary:
	var d := {}
	for k: String in ["lack", "teil"]:
		if n[k].is_empty(): continue
		var m := (n.mats[n[k][0]] as Material).duplicate() as ShaderMaterial; if m == null: continue
		m.set_shader_parameter("schmutz", schmutz); if k == "lack": m.set_shader_parameter("farbe", Color(farbe)); m.set_shader_parameter("matt", matt); m.set_shader_parameter("glimmer", 0.0)
		d[k] = m
	return d

# ---------------------------------------------------------------- Preisschilder (Text kommt immer aus dem Katalog)
func angebot(id: String, preis: int) -> void:
	if preis < 0: _angebot.erase(id)
	else: _angebot[id] = preis
	if _da: schilder_neu()
static func euro(n: int) -> String:
	var s := str(absi(n)); var o := ""; for i in s.length(): o += s[i]; if (s.length() - i - 1) % 3 == 0 and i < s.length() - 1: o += "."
	return ("-" if n < 0 else "") + o + " €"
func schilder_neu() -> void:
	if plaetze.is_empty(): return
	if DisplayServer.get_name() == "headless": return
	var sp := 4; var ze := ceili(plaetze.size() / float(sp)); var vp := SubViewport.new(); vp.size = Vector2i(sp * 512, ze * 360); vp.render_target_update_mode = SubViewport.UPDATE_ONCE; vp.disable_3d = true; add_child(vp)
	for i in plaetze.size(): var k := _karte(plaetze[i].id); k.position = Vector2(i % sp * 512, i / sp * 360); vp.add_child(k)
	await get_tree().process_frame; await RenderingServer.frame_post_draw
	if not is_instance_valid(vp): return
	var im := vp.get_texture().get_image(); vp.queue_free(); if im == null: return
	im.generate_mipmaps(); _bild = ImageTexture.create_from_image(im)
	var m := StandardMaterial3D.new(); m.albedo_texture = _bild; m.roughness = .28; m.emission_enabled = true; m.emission_texture = _bild; m.emission_energy_multiplier = .22; m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var metall := StandardMaterial3D.new(); metall.albedo_color = Color(.10, .105, .115); metall.metallic = .6; metall.roughness = .32
	for i in plaetze.size():
		var p := plaetze[i]; if is_instance_valid(p.get("schild")): (p.schild as Node).queue_free()
		p.schild = _schild(p, Rect2(float(i % sp) / sp, float(i / sp) / ze, 1.0 / sp, 1.0 / ze), m, metall)
func _schild(p: Dictionary, uv: Rect2, m: Material, metall: Material) -> Node3D:
	var n := Node3D.new(); var o := _v(daten.achse.o); var x := (_v(daten.achse.x) - o).normalized(); var y := (_v(daten.achse.y) - o).normalized(); (p.knoten as Node3D).add_child(n)
	n.position = (x * .80 - y * .80).normalized() * (float(p.r) + .16); n.basis = Basis.looking_at((x * .42 + y * .9).normalized())          # lesbar von Straße und Kamerafahrt
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var b := .52; var h := b * 360.0 / 512.0; var K := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-24)), Vector3(0, .86, 0))
	var E := [Vector3(-b / 2, h, .012), Vector3(b / 2, h, .012), Vector3(b / 2, 0, .012), Vector3(-b / 2, 0, .012)]; var U := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]: st.set_uv(uv.position + U[i] * uv.size); st.set_normal(K.basis * Vector3(0, 0, 1)); st.add_vertex(K * E[i])
	var me := st.commit(); var a := MeshInstance3D.new(); a.mesh = me; a.set_surface_override_material(0, m); n.add_child(a); a.visibility_range_end = 40.0; a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for q: Array in [[Vector3(b + .03, h + .03, .018), K * Transform3D(Basis(), Vector3(0, h / 2, 0))], [Vector3(.028, .90, .028), Transform3D(Basis(), Vector3(0, .45, -.02))], [Vector3(.30, .016, .24), Transform3D(Basis(), Vector3(0, .008, -.02))]]:
		var c := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = q[0]; bm.material = metall; c.mesh = bm; c.transform = q[1]; c.visibility_range_end = 40.0; n.add_child(c)
	return n
static func schriftart(fett := 700) -> Font:
	for f: String in ["res://assets/fonts/Inter-%s.ttf" % ("Bold" if fett > 600 else "Medium"), "res://assets/fonts/Inter.ttf"]: if ResourceLoader.exists(f): return load(f)
	var s := SystemFont.new(); s.font_names = PackedStringArray(["Inter", "Segoe UI", "Helvetica Neue", "Arial", "sans-serif"]); s.font_weight = fett; return s
func _karte(id: String) -> Control:
	var B: Dictionary = Game.catalog.bikes[id]; var c := ColorRect.new(); c.size = Vector2(512, 360); c.color = Color("#f4f1ea"); var da := _gibt(id); var D: Dictionary = B.get("daten", {}); var preis := int(Wirt.moped_neu(id)); var mein: bool = (Game.state.get("bikes", {}) as Dictionary).has(id); var an: bool = _angebot.has(id) and not mein
	var streif := ColorRect.new(); streif.color = Color("#17191c"); streif.size = Vector2(512, 104); c.add_child(streif); var rand := ColorRect.new(); rand.color = Color("#ff6a1a") if not an else Color("#d3261c"); rand.position = Vector2(0, 104); rand.size = Vector2(512, 9); c.add_child(rand)
	var f := func(t: String, x: float, y: float, w: float, g: int, fa: String, fett := 700, rechts := false) -> Label:
		var l := Label.new(); var fo := schriftart(fett); while g > 12 and fo.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, g).x > w: g -= 1
		l.text = t; l.position = Vector2(x, y); l.size = Vector2(w, g * 1.3); l.clip_text = false; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if rechts else HORIZONTAL_ALIGNMENT_LEFT; l.add_theme_font_override("font", fo); l.add_theme_font_size_override("font_size", g); l.add_theme_color_override("font_color", Color(fa)); c.add_child(l); return l
	f.call(str(B.name), 26, 22, 360, 44, "#ffffff", 800); f.call(str(int(B.get("year", 0))), 386, 34, 100, 30, "#ffb27a", 700, true)
	f.call("%s PS   ·   %s   ·   %s kg" % [str(D.get("ps", "")).replace(".", ","), "%d Gänge" % int(D.get("gaenge", 0)) if int(D.get("gaenge", 0)) > 0 else ("Automatik" if Game.stufenlos(id) else "Elektro"), str(D.get("gewicht", "")).replace(".", ",")], 26, 132, 460, 25, "#3a3f45", 600)
	var plus: Array = B.get("plus", []); if not plus.is_empty(): f.call(str(plus[0]), 26, 170, 460, 23, "#6a6f75", 500)
	if not da: f.call("Demnächst", 26, 228, 460, 72, "#ff6a1a", 800); return c
	if mein: f.call("Gehört dir", 26, 232, 460, 66, "#2f7d4a", 800); return c
	if not Game.kaufbar(id): f.call("Nur alleine zu kaufen", 26, 236, 460, 46, "#6a6f75", 800); return c
	if an: f.call("ANGEBOT DES TAGES", 26, 212, 300, 22, "#d3261c", 800); var alt: Label = f.call("statt " + euro(preis), 300, 210, 186, 26, "#6a6f75", 600, true); alt.name = "alt"; preis = int(_angebot[id])
	f.call(euro(preis) if preis > 0 else "Dein erstes Moped", 26, 240, 460, 82, "#d3261c" if an else "#17191c", 800)
	return c

# ---------------------------------------------------------------- Händler-Menü
func open() -> void:
	_offen = true; _t = 1.0; var sfx := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if sfx: sfx.play("tuerglocke")
	if _da: ready_to_show.emit.call_deferred()
func close() -> void:
	_offen = false; _vor_weg(); _fokus = ""; _dreht.clear()
	for p in plaetze: if p.teller: (p.teller as Node3D).rotation.y = deg_to_rad(p.w)
func dreh(id: String, an: bool) -> void: _dreht[id] = an
func _halb(p: Dictionary) -> Array:
	var o := _v(daten.achse.o); return [(_v(daten.achse.x) - o).normalized(), (_v(daten.achse.y) - o).normalized()]
func camera_for(id: String) -> Transform3D:
	var p := _platz(id); if p.is_empty(): return camera_total()
	if _fokus != id: _dreht.erase(_fokus); _fokus = id; _dreht[id] = true
	var a := _halb(p); var x: Vector3 = a[0]; var y: Vector3 = a[1]; var d := 4.0 if Fahrzeug.auto(id) else 3.05 if p.gross else 2.7; var lx := (p.pos - _v(daten.achse.o) as Vector3).dot(x); var ly := (p.pos - _v(daten.achse.o) as Vector3).dot(y); var s := -1.0 if lx > 4.0 else 1.0
	var weg := (x * s * .80 - y * .60).normalized() * d; var tief: float = (weg.dot(y) + ly); if tief < .62: weg += y * (.62 - tief)
	var von: Vector3 = p.pos + weg + Vector3(0, float(p.h) + 1.02, 0); var auf: Vector3 = p.pos + Vector3(0, float(p.h) + .52, 0)
	return global_transform * Transform3D(Basis(), von).looking_at(auf)
func camera_total() -> Transform3D:
	var o := _v(daten.achse.o); var x := (_v(daten.achse.x) - o).normalized(); var y := (_v(daten.achse.y) - o).normalized()
	return global_transform * Transform3D(Basis(), o + x * 14.9 + y * 1.0 + Vector3(0, 2.05, 0)).looking_at(o + x * 5.2 + y * 6.6 + Vector3(0, 1.0, 0))
func show_bike(id: String, cfg := {}) -> void:
	var p := _platz(id); if p.is_empty(): return
	if cfg.is_empty() or not _gibt(id): _vor_weg(); return
	var pf := _vor_datei(id); var q := pf.get_file().get_basename()
	if _vor_id != id or not is_instance_valid(_vorschau):
		if _vor_id != id: _vor_weg()
		_vor_id = id; var alt: Variant = _vor_alt.get(id); _vor_alt.erase(id)
		if is_instance_valid(alt): _vorschau = alt; _vorschau.visible = true; _vorschau.process_mode = Node.PROCESS_MODE_INHERIT
		elif not ResourceLoader.has_cached(pf):          # solange steht das Serienmoped auf dem Podest
			_vor_soll = cfg; if not _vor_holt.has(pf): _vor_holt[pf] = true; ResourceLoader.load_threaded_request(pf)
			return
		else: _vorschau = Fahrzeug.sicht(q); (p.teller as Node3D).add_child(_vorschau)
	_vorschau.setup(q, cfg); if is_instance_valid(p.mi): (p.mi as Node3D).visible = false
## Modell der Vorschau ist da (24 bis 36 MB, auf dem Hauptfaden stand dafür das Bild)
func _vor_geholt() -> void:
	for pf: String in _vor_holt.keys():
		if ResourceLoader.load_threaded_get_status(pf) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		var halt := ResourceLoader.load_threaded_get(pf); _vor_holt.erase(pf)
		if halt and not _vor_soll.is_empty() and _vor_datei(_vor_id) == pf: var c := _vor_soll; var id := _vor_id; _vor_soll = {}; _vor_id = ""; show_bike(id, c)
		return
func _vor_datei(id: String) -> String: return Fahrzeug.datei(id if Fahrzeug.datei(id) != "" else probe_ersatz)
func _vor_leeren() -> void:
	for v: Variant in _vor_alt.values(): if is_instance_valid(v): (v as Node).queue_free()
	_vor_alt.clear()
func _vor_weg() -> void:
	if is_instance_valid(_vorschau):                     # behalten statt wegwerfen: sonst wird bei jedem Öffnen alles neu gelesen
		_vorschau.visible = false; _vorschau.process_mode = Node.PROCESS_MODE_DISABLED; _vor_alt.erase(_vor_id); _vor_alt[_vor_id] = _vorschau
		while _vor_alt.size() > VOR_MAX:
			var k: String = _vor_alt.keys()[0]; if is_instance_valid(_vor_alt[k]): (_vor_alt[k] as Node).queue_free()
			_vor_alt.erase(k)
	_vorschau = null; _vor_soll = {}; var p := _platz(_vor_id); _vor_id = ""
	if not p.is_empty() and is_instance_valid(p.mi): (p.mi as Node3D).visible = not bool(p.get("weg", false))
## Probefahrt: das Podest ist solange leer
func verliehen(id: String, weg: bool) -> void:
	var p := _platz(id); if p.is_empty(): return
	p.weg = weg; _vor_weg()
	if is_instance_valid(p.mi): (p.mi as Node3D).visible = not weg
## Start der Probefahrt vor dem Tor / Platz fürs eigene Moped, solange es wartet
func start_platz() -> Transform3D: return _spot("haendler_probe")
func warte_platz() -> Transform3D: return _spot("haendler_2")
func _spot(id: String) -> Transform3D:
	var S: Dictionary = daten.get("spots", {}); if not S.has(id): return frei_platz()
	var q: Dictionary = S[id]; return Transform3D(Basis.looking_at(Vector3(q.dx, 0, q.dz).normalized()), Vector3(q.x, float(q.get("y", Geo.height(q.x, q.z))) + .06, q.z))
## Hier rollt ein gekauftes Moped aus dem Tor (Blick -Z zur Ausfahrt)
func frei_platz() -> Transform3D:
	var lm: Node = welt.sys.get("landmarks") if welt and "sys" in welt else null
	if lm and lm.has_method("spot") and lm.has_method("ort") and not (lm.ort("haendler") as Dictionary).is_empty(): return lm.spot("haendler")
	return Transform3D(Basis(), to_global(_v(daten.tor.p) + Vector3(0, .15, 0))) if not daten.is_empty() else Transform3D()
