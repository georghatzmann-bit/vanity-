extends RefCounted
## Zubehoer nach echten Vorbildern (gebaut von blender/teile_zubehoer.py): schraubt einzelne Teile aus assets/models/mopeds/zub/<netz>.glb ans Moped.
## Wird nur von bike_visual.gd gerufen. Tabelle: data/zubehoer_modelle.json (schreibt teile_zubehoer.py)
##   teil_id -> {wie = Variante, felge = [farbe, metall, rauheit]} = Serienteil in anderer Farbe, ohne eigenes Netz; mit = Serienknoten, die dazu sichtbar bleiben
##   teil_id -> {slot, bikes = [..] oder {moped: netz}, netz, farbe = "#rrggbb" oder [farbe, metall, rauheit], aus = [Namensanfaenge von Serienknoten, die verschwinden]}
## In der GLB stehen leere Knoten mit den Namen der Moped-Knoten (frame, steer, wheel_f ...) und darin die Stuecke <slot>__<netz>[__..] samt Marken.
## Nach dem ersten Einbau sind die Stuecke gewoehnliche Varianten des Modells (visual.kn), alles Weitere macht bike_visual.gd wie immer.
const Faeden := preload("res://scripts/core/faeden.gd")
const ORT := "res://assets/models/mopeds/zub/"
const TAFEL := "res://data/zubehoer_modelle.json"
const FARBSTOFF := 11                                                       ## Palettenplatz "rot (eloxiert)": bekommt je Teil seine eigene Farbe
static var _tab := {}; static var _da := false
static var _je := {}
static var _netze := {}                                                     ## netz -> PackedScene

static func tabelle() -> Dictionary:
	if not _da:
		_da = true; var f := FileAccess.open(TAFEL, FileAccess.READ) if FileAccess.file_exists(TAFEL) else null
		if f: var d: Variant = JSON.parse_string(f.get_as_text()); if d is Dictionary: _tab = d
	return _tab

## Eintrag, wenn es fuer dieses Teil an diesem Moped ein eigenes Modell gibt, sonst {}
static func eintrag(bike: String, slot: String, id: String) -> Dictionary:
	var e: Dictionary = tabelle().get(id, {}); if e.is_empty() or str(e.slot) != slot or not (e.bikes as Variant).has(bike): return {}
	if not e.has("je") or not (e.je as Dictionary).has(bike): return e
	var k := id + "@" + bike                                                 # Eintrag "je" = {moped: {aus, mit, farbe, folgt}}: dieselbe id ist an diesem Moped ein anderes Bauteil
	if not _je.has(k):
		var x := e.duplicate()
		for a: String in ["aus", "mit", "folgt"]: x.erase(a)
		x.merge(e.je[bike] as Dictionary, true); _je[k] = x
	return _je[k]

static func netz(bike: String, e: Dictionary) -> String: return str((e.bikes as Dictionary)[bike]) if e.bikes is Dictionary else str(e.netz)

static func _szene(n: String) -> PackedScene:
	if _holt.has(n): _fertig(n)
	if not _netze.has(n): var p := ORT + n + ".glb"; _netze[n] = load(p) as PackedScene if ResourceLoader.exists(p) else null
	return _netze[n]

# ---- Vorladen (ruft ui/raum3d.gd): Netze des Platzes, der in der Werkstatt gerade offen ist, holt ein Nebenfaden. Hoechstens ZUGLEICH auf einmal, hoechstens BEHALTEN liegen auf Vorrat, beim Schliessen gehen sie wieder
const ZUGLEICH := 2
const BEHALTEN := 24                                                         ## ein Platz hat hoechstens 11 Netze je Moped (zusammen hoechstens 6 MB)
static var _warten: Array[String] = []; static var _holt := {}; static var _lose: Array[String] = []

## Netze, die dieses Teil an diesem (schon stehenden) Moped braucht: sein eigenes, bei Radsaetzen dazu der Reifen in der passenden Groesse
static func braucht(v: Node3D, bike: String, slot: String, id: String) -> Array[String]:
	var o: Array[String] = []; var e := eintrag(bike, slot, id); if e.has("netz"): o.append(netz(bike, e))
	if v == null or not slot in ["felgen", "reifen"] or str(v.bike) != bike: return o
	var fe := e if slot == "felgen" else eintrag(bike, "felgen", str(v.varianten.get("felgen", "stock"))); var satz := str(fe.get("reifensatz", "")); if satz == "": return o
	var r: String = v._variante("reifen", id) if slot == "reifen" else str(v.varianten.get("reifen", "gelaende"))
	o.append(satz + "_" + (r if r in ["strasse", "slick"] else "gelaende")); return o

static func vorladen(v: Node3D, bike: String, slot: String) -> void:
	_warten.clear(); var t := tabelle(); if slot == "schwinge" and v != null and str(v.bike) == bike: _dehn_vor(v)
	for id: String in t:
		if str(t[id].slot) != slot: continue
		var e := eintrag(bike, slot, id); if e.has("netz"): _anstellen(netz(bike, e), false)
static func _anstellen(n: String, zuerst: bool) -> void:
	if _netze.has(n) or _holt.has(n): return
	_warten.erase(n)
	if zuerst: _warten.push_front(n)
	else: _warten.append(n)
## Ist das Netz da? Sonst kommt es als naechstes dran
static func da(n: String) -> bool:
	if _netze.has(n): return true
	_anstellen(n, true); return false
## Jedes Bild einmal, solange die Werkstatt offen ist
static func takt() -> void:
	_dehn_takt()
	for n: String in _holt.keys(): if ResourceLoader.load_threaded_get_status(ORT + n + ".glb") != ResourceLoader.THREAD_LOAD_IN_PROGRESS: _fertig(n)
	while _holt.size() < ZUGLEICH and not _warten.is_empty():
		var n: String = _warten.pop_front(); var p := ORT + n + ".glb"
		if not ResourceLoader.exists(p) or ResourceLoader.load_threaded_request(p) != OK: _netze[n] = null
		else: _holt[n] = true
static func _fertig(n: String) -> void:
	_holt.erase(n); _netze[n] = ResourceLoader.load_threaded_get(ORT + n + ".glb") as PackedScene; _lose.append(n)
	while _lose.size() > BEHALTEN: _netze.erase(_lose.pop_front())            # eingebaute Stuecke behalten ihr Netz, nur der Vorrat geht
## Werkstatt zu: Vorrat weg. behalten = Netze, die gleich noch gebraucht werden (Teile an den eigenen Mopeds)
static func freigeben(behalten: Array[String]) -> void:
	_warten.clear(); _dehn_auf.clear(); for s: String in _dehnt.keys(): _gedehnt(s)
	for n: String in _holt.keys(): _fertig(n)
	for n: String in _lose: if not n in behalten: _netze.erase(n)
	_lose.clear()

## Baut das Teil ein (einmal je Modell). Die Knoten heissen danach <slot>__<teil_id>[__..], auch wenn sich mehrere Farben ein Netz teilen. false = Datei fehlt
static func einbauen(v: Node3D, slot: String, id: String, e: Dictionary) -> bool:
	if not e.has("netz"): return e.has("wie")                               # nur eine andere Farbe eines Serienteils
	var kn: Dictionary = v.kn; var n := netz(str(v.bike), e)
	for k: String in v.knoten(slot): if k == slot + "__" + id or k.begins_with(slot + "__" + id + "__"): return true
	var ps := _szene(n); if ps == null: return false
	var q := ps.instantiate(); var stuecke: Array[Node] = []; _sammeln(q, kn, stuecke, "__" + str(e.netz))
	for s: Node in stuecke:
		var ziel: Node = kn[String(s.get_parent().name)]; var alle: Array[Node] = [s]; alle.append_array(s.find_children("*", "Node3D", true, false))
		for x: Node in alle:
			x.owner = null; if str(e.netz) != id: x.name = String(x.name).replace("__" + str(e.netz), "__" + id)      # vor dem Einhaengen: haengt dasselbe Netz schon in anderer Farbe da, vergibt Godot sonst einen eigenen Namen
		s.get_parent().remove_child(s); ziel.add_child(s)
		for x: Node in alle:
			var na := String(x.name); kn[na] = x; v._ruhe[na] = (x as Node3D).transform
			if x is MeshInstance3D: _stoff(v, x as MeshInstance3D)
	q.free(); if stuecke.is_empty(): return false
	faerben(v, slot, id, e); return true

## basis = "__<netz>": Stuecke dieses Teils sind nie Eltern, auch wenn dasselbe Netz in anderer Farbe schon am Moped haengt
static func _sammeln(q: Node, kn: Dictionary, aus: Array[Node], basis: String) -> void:
	for c: Node in q.get_children():
		if kn.has(String(c.name)) and not String(c.name).contains(basis): _sammeln(c, kn, aus, basis)
		elif kn.has(String(q.name)): aus.append(c)
		else: _sammeln(c, kn, aus, basis)

static func _stoff(v: Node3D, mi: MeshInstance3D) -> void:
	mi.lod_bias = 2.4
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i); var n := String(m.resource_name) if m else "teil"; var g: Material = v.mats.get(n)
		if g == null and n in ["plexi", "netz"]: g = _klar(v, n)
		if g: mi.set_surface_override_material(i, g)

static func _klar(v: Node3D, n: String) -> Material:
	var k := "zub_" + n
	if not v.mats.has(k):
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/teile_%s.gdshader" % n); if n == "plexi": m.set_shader_parameter("detail", load("res://assets/models/mopeds/tex/detail.png"))
		v.mats[k] = m
	return v.mats[k]

## Farbe des Teils (eloxiertes Alu, farbiger Kunststoff): eigene Kopie des Palettenstoffs, Platz 11 bekommt die Farbe
static func faerben(v: Node3D, slot: String, id: String, e: Dictionary) -> void:
	var grund := v.mats.get("teil") as ShaderMaterial; if grund == null or e.get("farbe") == null: return
	var m := grund.duplicate() as ShaderMaterial; m.set_meta("farbe", e.farbe); m.set_meta("balg", e.has("balg")); v.mats["teil@" + slot + "@" + id] = m; palette(m, grund)
	for x: String in v.knoten(slot):
		if x != slot + "__" + id and not x.begins_with(slot + "__" + id + "__"): continue
		var mi := v.kn[x] as MeshInstance3D; if mi == null: continue
		for i in mi.mesh.get_surface_count():
			var q := mi.mesh.surface_get_material(i); if q == null or q.resource_name == "teil": mi.set_surface_override_material(i, m)
			elif q.resource_name == "plexi" and e.farbe is Array and (e.farbe as Array).size() > 3:            # farbiges Acryl: vierte Zahl = Dichte
				var g := _klar(v, "plexi").duplicate() as ShaderMaterial; g.set_shader_parameter("toenung", Color.from_string(str(e.farbe[0]), Color.GRAY)); g.set_shader_parameter("dichte", float(e.farbe[3])); mi.set_surface_override_material(i, g)

## Nach jedem Umfaerben des Mopeds: die Kopien bekommen die neue Palette, behalten aber ihre eigene Farbe
static func palette(m: ShaderMaterial, grund: ShaderMaterial) -> void:
	for p: String in ["pal_a", "pal_b", "pal_c", "pal_d"]:
		var w: Variant = grund.get_shader_parameter(p); if not w is PackedVector4Array: continue
		var a := (w as PackedVector4Array).duplicate()
		if m.has_meta("plaetze"):                                                # mehrere Palettenplaetze (Kette)
			for i: int in m.get_meta("plaetze"):
				var g: Array = m.get_meta("plaetze")[i]; var h := Color.from_string(str(g[0]), Color.GRAY).srgb_to_linear()
				if p == "pal_a": a[i] = Vector4(h.r, h.g, h.b, float(g[1]))
				elif p == "pal_b": a[i].x = float(g[2])
			m.set_shader_parameter(p, a); continue
		var f: Variant = m.get_meta("farbe"); var c := Color.from_string(str(f[0] if f is Array else f), Color(.6, .04, .03)).srgb_to_linear()
		if p == "pal_a": a[FARBSTOFF] = Vector4(c.r, c.g, c.b, float(f[1]) if f is Array else .78)
		elif p == "pal_b" and f is Array: a[FARBSTOFF].x = float(f[2])
		if m.get_meta("balg", false) and (p == "pal_a" or p == "pal_b"): a[23] = a[FARBSTOFF] if p == "pal_a" else Vector4(a[FARBSTOFF].x, a[23].y, a[23].z, a[23].w)      # farbiger Faltenbalg, der mit einfedert
		m.set_shader_parameter(p, a)
static func paletten(v: Node3D) -> void:
	for k: String in v.mats: if k.begins_with("teil@"): palette(v.mats[k] as ShaderMaterial, v.mats.teil as ShaderMaterial)

## Serienstuecke, die dem Teil im Weg stehen (Eintrag "aus"), verschwinden und kommen wieder, wenn das Teil abgebaut wird
static func aufdecken(v: Node3D) -> void:
	var alt: Array = v.get_meta("zub_aus", []); v.set_meta("zub_aus", []); for n: Variant in alt: if is_instance_valid(n): (n as Node3D).visible = true if not String(n.name).contains("__") else str(v.varianten.get(String(n.name).get_slice("__", 0), "stock")) == String(n.name).get_slice("__", 1)
static func verdecken(v: Node3D) -> void:
	aufdecken(v); var neu := []
	for s: String in v.varianten:
		for a: Variant in eintrag(str(v.bike), s, str(v.varianten[s])).get("aus", []):
			for k: String in (v.knoten(str(a).get_slice("__", 0)) if str(a).contains("__") else v.kn.keys()): if k.begins_with(str(a)) and v.kn[k] is Node3D and (v.kn[k] as Node3D).visible: (v.kn[k] as Node3D).visible = false; neu.append(v.kn[k])
	v.set_meta("zub_aus", neu)
	if v.kn.has("kettenrad__stock"): _raeder(v)
	if v.kn.has("kettenrad__stock") or v.kn.has("kettenkasten_serie"): _schwinge(v); _kette(v)      # Simson: Kette steckt ab Werk im Kasten

## Radsaetze in anderer Groesse: Eintrag "reifensatz" = Vorsilbe der passenden Reifen (Netz <satz>_<reifen>, Knoten felgen__<satz>_<reifen>__v), eingebaut und zu sehen ist nur der gewaehlte; "tief" = so viele Meter steht das Moped tiefer
static func _raeder(v: Node3D) -> void:
	var id := str(v.varianten.get("felgen", "stock")); var e := eintrag(str(v.bike), "felgen", id); var r := str(v.varianten.get("reifen", "gelaende"))
	if not r in ["strasse", "slick"]: r = "gelaende"
	var satz := str(e.get("reifensatz", "")); if satz != "": satz += "_" + r; einbauen(v, "felgen", satz, eintrag(str(v.bike), "felgen", satz))
	for k: String in v.knoten("felgen"):
		if k.begins_with("felgen__") and k.get_slice("__", 1).get_slice("_", 2) in ["gelaende", "strasse", "slick"]: (v.kn[k] as Node3D).visible = satz != "" and k.begins_with("felgen__" + satz + "__")
	v.tiefer(float(e.get("tief", 0.0)))

## Laengere Schwinge (Eintrag "lang" in Metern): Hinterrad, hintere Zange und seitlicher Schildhalter ruecken nach hinten, die Kette wird zwischen Ritzel und Kettenrad laenger
static var _lange := {}                                                              ## Netz + Laenge -> gestrecktes Kettennetz
static func _schwinge(v: Node3D) -> void:
	var d := float(eintrag(str(v.bike), "schwinge", str(v.varianten.get("schwinge", "stock"))).get("lang", 0.0)); var ist: Dictionary = v.get_meta("schwinge_lang", {})
	var l := []; for p: String in ["wheel_r", "bremsen", "anb_kennzeichen_seite", "kette", "kettenkasten_serie", "bremsstange", "kettenrad"]: l.append_array(v.knoten(p))
	for k: String in l:
		var n := v.kn[k] as Node3D; if n == null: continue
		if k == "wheel_r" or k.begins_with("bremsen__") and k.ends_with("__h") or k.begins_with("anb_kennzeichen_seite"):
			var w := d - float(ist.get(k, 0.0)); if is_zero_approx(w): continue
			var r := v._ruhe[k] as Transform3D; r.origin.z += w; v._ruhe[k] = r; n.position.z += w; ist[k] = d
		elif _streckt_sich(k):
			var mi := n as MeshInstance3D; if mi == null or is_equal_approx(float(ist.get(k, 0.0)), d): continue
			if not mi.has_meta("kurz"): mi.set_meta("kurz", mi.mesh)
			mi.mesh = _strecken(mi.get_meta("kurz"), d, _z0(v, k)); ist[k] = d
	v.set_meta("schwinge_lang", ist)
static func _streckt_sich(k: String) -> bool: return k in ["kette__stock", "kettenkasten_serie", "bremsstange__stock"] or (k.begins_with("kettenrad__") or k.begins_with("kette__ket_")) and k.ends_with("__kette")
static func _z0(v: Node3D, k: String) -> float: return (v._ruhe[k] as Transform3D).origin.z + (v._ruhe["swingarm"] as Transform3D).origin.z
static func _strecken(m: Mesh, d: float, z0: float) -> Mesh:
	if is_zero_approx(d): return m
	var s := "%d@%.3f" % [m.get_rid().get_id(), d]; if _lange.has(s): return _lange[s]
	if not _dehnt.has(s): _dehnt[s] = {m = m, a = _flaechen(m), nr = -1}; _dehnen(_dehnt[s].a, d, z0)
	return _gedehnt(s)
static func _flaechen(m: Mesh) -> Array:
	var l := []
	for i in m.get_surface_count(): l.append(m.surface_get_arrays(i))
	return l
## Nur Zahlen, darf im Nebenfaden laufen (20000 Punkte: 15 bis 30 ms)
static func _dehnen(l: Array, d: float, z0: float) -> void:
	for a: Array in l:
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for j in p.size(): p[j].z += d * clampf((p[j].z + z0 - .19) / .33, 0.0, 1.0)
		a[Mesh.ARRAY_VERTEX] = p
static var _dehnt := {}                                                              ## gleicher Schluessel wie _lange -> {m, a = Flaechen, nr = Auftrag im Nebenfaden}
static func _gedehnt(s: String) -> Mesh:
	var q: Dictionary = _dehnt[s]; _dehnt.erase(s); if q.nr >= 0: Faeden.warte(q.nr)
	var m: Mesh = q.m; var neu := ArrayMesh.new()
	for i in m.get_surface_count(): neu.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q.a[i], [], {}, m.surface_get_format(i) & (0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE)); neu.surface_set_material(i, m.surface_get_material(i))
	_lange[s] = neu; return neu
## Zum Vorladen: Ketten fuer alle laengeren Schwingen dieses Mopeds nebenher ausrechnen. Je Bild ein Netz (takt), sonst ruckt das Auslesen
static var _dehn_auf: Array = []
static func _dehn_vor(v: Node3D) -> void:
	var t := tabelle(); _dehn_auf.clear()
	for id: String in t:
		if str(t[id].slot) != "schwinge": continue
		var d := float(eintrag(str(v.bike), "schwinge", id).get("lang", 0.0)); if is_zero_approx(d): continue
		for p: String in ["kette", "kettenkasten_serie", "bremsstange", "kettenrad"]:
			for k: String in v.knoten(p):
				var mi := v.kn[k] as MeshInstance3D; if mi == null or not _streckt_sich(k): continue
				_dehn_auf.append([mi.get_meta("kurz", mi.mesh), d, _z0(v, k)])
static func _dehn_takt() -> void:
	for s: String in _dehnt.keys(): if _dehnt[s].nr >= 0 and WorkerThreadPool.is_task_completed(_dehnt[s].nr): _gedehnt(s); return
	while not _dehn_auf.is_empty() and _dehnt.size() < 2:
		var q: Array = _dehn_auf.pop_front(); var s := "%d@%.3f" % [(q[0] as Mesh).get_rid().get_id(), q[1]]; if _lange.has(s) or _dehnt.has(s): continue
		var a := _flaechen(q[0]); _dehnt[s] = {m = q[0], a = a, nr = WorkerThreadPool.add_task(_dehnen.bind(a, q[1], q[2]), false, "Kette dehnen")}; return

## Kette in anderer Farbe (Eintrag "kette" = [Laschen, Rollen], je [farbe, metall, rauheit]), passend zu jedem Kettenrad; "breit" = Faktor quer zum Rad
static func _kette(v: Node3D) -> void:
	var id := str(v.varianten.get("kette", "stock")); var e := eintrag(str(v.bike), "kette", id); var m := v.mats.get("teil") as ShaderMaterial; if m == null: return
	if e.has("kette"):
		var n := "teil@kette@" + id
		if not v.mats.has(n): var q := m.duplicate() as ShaderMaterial; var pl := {13: e.kette[0], 35: e.kette[0], 3: e.kette[1]}; pl.merge({34: e.kette[0]} if str(v.bike) in ["ninja", "r125"] else {}); q.set_meta("plaetze", pl); v.mats[n] = q; palette(q, m)      # Laschen: messing (E-Ride), kette (Beta), bruenier (Ninja, R125)
		m = v.mats[n]
	var br := float(e.get("breit", 1.0))
	for k: String in v.knoten("kette") + v.knoten("kettenrad"):
		if k != "kette__stock" and not (k.begins_with("kettenrad__") and k.ends_with("__kette")): continue
		var mi := v.kn[k] as MeshInstance3D; if mi == null: continue
		for i in mi.mesh.get_surface_count(): mi.set_surface_override_material(i, m)
		var r := v._ruhe[k] as Transform3D; mi.transform = r * Transform3D(Basis.from_scale(Vector3(br, 1, 1)), Vector3(.063 * (1.0 - br), 0, 0))
