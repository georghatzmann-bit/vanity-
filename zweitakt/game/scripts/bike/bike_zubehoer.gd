extends RefCounted
## Zubehoer nach echten Vorbildern (gebaut von blender/teile_zubehoer.py): schraubt einzelne Teile aus assets/models/mopeds/zub/<netz>.glb ans Moped.
## Wird nur von bike_visual.gd gerufen. Tabelle: data/zubehoer_modelle.json (schreibt teile_zubehoer.py)
##   teil_id -> {wie = Variante, felge = [farbe, metall, rauheit]} = Serienteil in anderer Farbe, ohne eigenes Netz; mit = Serienknoten, die dazu sichtbar bleiben
##   teil_id -> {slot, bikes = [..] oder {moped: netz}, netz, farbe = "#rrggbb" oder [farbe, metall, rauheit], aus = [Namensanfaenge von Serienknoten, die verschwinden]}
## In der GLB stehen leere Knoten mit den Namen der Moped-Knoten (frame, steer, wheel_f ...) und darin die Stuecke <slot>__<netz>[__..] samt Marken.
## Nach dem ersten Einbau sind die Stuecke gewoehnliche Varianten des Modells (visual.kn), alles Weitere macht bike_visual.gd wie immer.
const ORT := "res://assets/models/mopeds/zub/"
const TAFEL := "res://data/zubehoer_modelle.json"
const FARBSTOFF := 11                                                       ## Palettenplatz "rot (eloxiert)": bekommt je Teil seine eigene Farbe
static var _tab := {}; static var _da := false
static var _netze := {}                                                     ## netz -> PackedScene

static func tabelle() -> Dictionary:
	if not _da:
		_da = true; var f := FileAccess.open(TAFEL, FileAccess.READ) if FileAccess.file_exists(TAFEL) else null
		if f: var d: Variant = JSON.parse_string(f.get_as_text()); if d is Dictionary: _tab = d
	return _tab

## Eintrag, wenn es fuer dieses Teil an diesem Moped ein eigenes Modell gibt, sonst {}
static func eintrag(bike: String, slot: String, id: String) -> Dictionary:
	var e: Dictionary = tabelle().get(id, {}); if e.is_empty() or str(e.slot) != slot or not (e.bikes as Variant).has(bike): return {}
	return e

static func netz(bike: String, e: Dictionary) -> String: return str((e.bikes as Dictionary)[bike]) if e.bikes is Dictionary else str(e.netz)

static func _szene(n: String) -> PackedScene:
	if not _netze.has(n): var p := ORT + n + ".glb"; _netze[n] = load(p) as PackedScene if ResourceLoader.exists(p) else null
	return _netze[n]

## Vor dem Oeffnen der Werkstatt: Netze eines Platzes im Hintergrund laden, damit das Durchklicken nicht hakt
static func vorladen(bike: String, slot: String) -> void:
	var t := tabelle()
	for id: String in t:
		var e := eintrag(bike, slot, id); if not e.has("netz"): continue
		var p := ORT + netz(bike, e) + ".glb"; if not _netze.has(netz(bike, e)) and ResourceLoader.exists(p): ResourceLoader.load_threaded_request(p)

## Baut das Teil ein (einmal je Modell). Die Knoten heissen danach <slot>__<teil_id>[__..], auch wenn sich mehrere Farben ein Netz teilen. false = Datei fehlt
static func einbauen(v: Node3D, slot: String, id: String, e: Dictionary) -> bool:
	if not e.has("netz"): return e.has("wie")                               # nur eine andere Farbe eines Serienteils
	var kn: Dictionary = v.kn; var n := netz(str(v.bike), e)
	for k: String in kn: if k == slot + "__" + id or k.begins_with(slot + "__" + id + "__"): return true
	var ps := _szene(n); if ps == null: return false
	var q := ps.instantiate(); var stuecke: Array[Node] = []; _sammeln(q, kn, stuecke)
	for s: Node in stuecke:
		var ziel: Node = kn[String(s.get_parent().name)]; var alle: Array[Node] = [s]; alle.append_array(s.find_children("*", "Node3D", true, false))
		for x: Node in alle: x.owner = null
		s.get_parent().remove_child(s); ziel.add_child(s)
		for x: Node in alle:
			var na := String(x.name); if n != id: na = na.replace("__" + n, "__" + id); x.name = na
			kn[na] = x; v._ruhe[na] = (x as Node3D).transform
			if x is MeshInstance3D: _stoff(v, x as MeshInstance3D)
	q.free(); if stuecke.is_empty(): return false
	faerben(v, slot, id, e); return true

static func _sammeln(q: Node, kn: Dictionary, aus: Array[Node]) -> void:
	for c: Node in q.get_children():
		if kn.has(String(c.name)): _sammeln(c, kn, aus)
		elif kn.has(String(q.name)): aus.append(c)
		else: _sammeln(c, kn, aus)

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
	var m := grund.duplicate() as ShaderMaterial; m.set_meta("farbe", e.farbe); v.mats["teil@" + slot + "@" + id] = m; palette(m, grund)
	for x: String in v.kn:
		if x != slot + "__" + id and not x.begins_with(slot + "__" + id + "__"): continue
		var mi := v.kn[x] as MeshInstance3D; if mi == null: continue
		for i in mi.mesh.get_surface_count():
			var q := mi.mesh.surface_get_material(i); if q == null or q.resource_name == "teil": mi.set_surface_override_material(i, m)

## Nach jedem Umfaerben des Mopeds: die Kopien bekommen die neue Palette, behalten aber ihre eigene Farbe
static func palette(m: ShaderMaterial, grund: ShaderMaterial) -> void:
	for p: String in ["pal_a", "pal_b", "pal_c", "pal_d"]:
		var w: Variant = grund.get_shader_parameter(p); if not w is PackedVector4Array: continue
		var a := (w as PackedVector4Array).duplicate(); var f: Variant = m.get_meta("farbe"); var c := Color.from_string(str(f[0] if f is Array else f), Color(.6, .04, .03)).srgb_to_linear()
		if p == "pal_a": a[FARBSTOFF] = Vector4(c.r, c.g, c.b, float(f[1]) if f is Array else .78)
		elif p == "pal_b" and f is Array: a[FARBSTOFF].x = float(f[2])
		m.set_shader_parameter(p, a)
static func paletten(v: Node3D) -> void:
	for k: String in v.mats: if k.begins_with("teil@"): palette(v.mats[k] as ShaderMaterial, v.mats.teil as ShaderMaterial)

## Serienstuecke, die dem Teil im Weg stehen (Eintrag "aus"), verschwinden und kommen wieder, wenn das Teil abgebaut wird
static func verdecken(v: Node3D) -> void:
	var alt: Array = v.get_meta("zub_aus", []); for n: Variant in alt: if is_instance_valid(n): (n as Node3D).visible = true if not String(n.name).contains("__") else str(v.varianten.get(String(n.name).get_slice("__", 0), "stock")) == String(n.name).get_slice("__", 1)
	var neu := []
	for s: String in v.varianten:
		for a: Variant in eintrag(str(v.bike), s, str(v.varianten[s])).get("aus", []):
			for k: String in v.kn: if k.begins_with(str(a)) and v.kn[k] is Node3D and (v.kn[k] as Node3D).visible: (v.kn[k] as Node3D).visible = false; neu.append(v.kn[k])
	v.set_meta("zub_aus", neu)
