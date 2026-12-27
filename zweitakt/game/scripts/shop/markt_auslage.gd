extends Node3D
## AUSLAGE bei Najib: zwei Getraenkekisten mit einer Lage Pappe darauf, im Licht der Tischlampe. Hier liegt, was er gerade zeigt. Ohne offenen Bildschirm liegen die Boeller da.
##   bauen(ort, gier)     aufstellen (gier: das Brett liegt quer davor) · zeige(ware) legt die Ware hin ({} = Boeller) · kamera() -> Transform3D · FOV
##   takt(dt)             jedes Bild, holt Modelle im Hintergrund · bereit() alles geladen und hingelegt · ruhe() Bildschirm zu: Hilfsmoped wieder abgeben
## Die Teile sind die echten Teile vom Moped (bike/teil_bild.gd), nichts Eigenes. Was kein Modell hat, kommt im Karton.
const T := preload("res://scripts/bike/teil_bild.gd")
const Karton := preload("res://scripts/bike/paket_bild.gd")
const BV := preload("res://scripts/bike/bike_visual.gd")
const Boeller := preload("res://scripts/shop/boeller.gd")
const Waren := preload("res://scripts/shop/markt_waren.gd")
const Raum := preload("res://scripts/ui/raum3d.gd")
const BRETT := Vector3(.62, .014, .42); const FOV := 34.0
var hoch := .57                                          ## Oberkante des Bretts ueber dem Boden
var _an := ""; var _soll := {}; var _k: Node3D; var _u := 1.0; var _da := {}; var _moped: Node3D; var _wart: Array = []; var _ganz := .1

func bauen(ort: Vector3, gier: float) -> void:
	top_level = true; global_transform = Transform3D(Basis(Vector3.UP, gier), ort); var F: GDScript = load("res://scripts/jobs/fracht.gd"); var h: float = F.HOCH.getraenke
	for i in 2: var k: Node3D = F.knoten("getraenke", 60.0); add_child(k); k.position = Vector3(.012 * i, h * i, -.008 * i); k.rotation.y = .06 * i - .02
	hoch = h * 2.0 + BRETT.y; var b := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = BRETT; b.mesh = q; b.material_override = Karton._m("pappe"); b.position = Vector3(0, h * 2.0 + BRETT.y * .5, 0); b.rotation.y = -.03; b.visibility_range_end = 60.0; add_child(b)
	zeige({})
func bereit() -> bool: return _soll.is_empty() and _u >= 1.0
func kamera() -> Transform3D:
	var w := clampf(_ganz * 2.35, .86, 1.75); var ziel := global_transform * Vector3(.0, hoch + .10, 0); var o := global_transform * Vector3(-.10 * w, hoch + .10 + .50 * w, .92 * w); return Transform3D(Basis.IDENTITY, o).looking_at(ziel, Vector3.UP)
func zeige(w: Dictionary) -> void:
	var s := "alle" if w.is_empty() else "b%d" % int(w.stufe) if str(w.art) == "boeller" else "%s/%s" % [w.bike, w.teil]; if s == _an: return
	_an = s; _soll = {s = s, w = w}
func takt(dt: float) -> void:
	if not _soll.is_empty() and _holt(_soll):
		var n: Node3D = _da[_soll.s]; if is_instance_valid(_k) and _k != n: _k.visible = false
		_k = n; _k.visible = true; _u = 0.0; _ganz = float(_k.get_meta("gross", .1)); _soll = {}
	if _u < 1.0: _u = minf(_u + dt / .22, 1.0); var h := 1.0 - _u; _k.position.y = hoch + .07 * h * h
func ruhe() -> void: zeige({}); if is_instance_valid(_moped): _moped.queue_free(); _moped = null
func _holt(q: Dictionary) -> bool:
	if _da.has(q.s): return true
	var w: Dictionary = q.w; var k: Node3D
	if q.s == "alle": k = Node3D.new(); for i in 3: var b := _boeller(i + 1); k.add_child(b); b.position = [Vector3(-.21, 0, .05), Vector3(-.03, 0, -.03), Vector3(.19, 0, .0)][i]; b.rotation.y = [.5, -.35, .9][i]
	elif str(w.art) == "boeller":
		k = Node3D.new(); var n := 3 if int(w.stufe) == 1 else 1; for i in n: var b := _boeller(int(w.stufe)); k.add_child(b); b.position = Vector3((float(i) - (n - 1) * .5) * .062, 0, [.0, .014, -.006][i]); b.rotation.y = [.75, .98, .62][i]
	else:
		k = _teil(w); if k == null: return false
	_fuss(k); add_child(k); k.position.y = hoch; k.visible = false; if not k.has_meta("gross"): k.set_meta("gross", .1 if q.s != "alle" else .3)
	for g: Node in k.find_children("*", "GeometryInstance3D", true, false): (g as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED; (g as GeometryInstance3D).visibility_range_end = 40.0
	_da[q.s] = k; return true
## Weicher dunkler Fleck dort, wo die Ware aufliegt: sonst sieht sie im Lampenlicht aus, als ob sie schwebt
static func _fuss(k: Node3D) -> void:
	var l: Array[Node] = k.find_children("*", "MeshInstance3D", true, false)
	var fl := {}                                                              # je Boeller ein eigener Fleck, bei Teilen einer fuers Ganze
	for m: MeshInstance3D in l:
		if m.mesh == null: continue
		var t := m.transform; var p := m.get_parent()
		while p is Node3D and p != k: t = (p as Node3D).transform * t; p = p.get_parent()
		var b := t * m.mesh.get_aabb(); if b.position.y > .02: continue
		var s := str(m.get_index()) if m.get_parent() == k else "ganz"; fl[s] = (fl[s] as AABB).merge(b) if fl.has(s) else b
	for s: String in fl:
		var b: AABB = fl[s]; var q := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(b.size.x, b.size.z) * 1.12 + Vector2(.018, .018); q.mesh = pl; q.position = Vector3(b.get_center().x, .0012, b.get_center().z); q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.material_override = _fleck(); k.add_child(q)
static var _fl: StandardMaterial3D
static func _fleck() -> StandardMaterial3D:
	if _fl: return _fl
	var g := Gradient.new(); g.offsets = PackedFloat32Array([0.0, .45, 1.0]); g.colors = PackedColorArray([Color(0, 0, 0, .62), Color(0, 0, 0, .34), Color(0, 0, 0, 0)]); var t := GradientTexture2D.new(); t.gradient = g; t.fill = GradientTexture2D.FILL_RADIAL; t.fill_from = Vector2(.5, .5); t.fill_to = Vector2(1.0, .5); t.width = 64; t.height = 64
	_fl = StandardMaterial3D.new(); _fl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _fl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; _fl.albedo_texture = t; return _fl
static func _boeller(s: int) -> Node3D: var m := MeshInstance3D.new(); m.mesh = Boeller.netz(s); return m
## Das Teil vom Moped abnehmen. Fehlt das Moped noch im Speicher, wird es im Hintergrund gelesen (null = kommt gleich)
func _teil(w: Dictionary) -> Node3D:
	var bike := str(w.bike); var p := Game.part(str(w.teil)); var slot := str(p.get("slot", "")); var l: Array = [BV.ORT + bike + ".glb"] + Raum._dateien(bike, slot, str(w.teil))
	for f: String in l:
		if not ResourceLoader.exists(f) or ResourceLoader.has_cached(f): continue
		if not f in _wart: _wart.append(f); ResourceLoader.load_threaded_request(f); return null
		if ResourceLoader.load_threaded_get_status(f) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return null
		_wart.erase(f); set_meta("halt_" + str(f.hash()), ResourceLoader.load_threaded_get(f))
	var o: Node3D = null
	if ResourceLoader.exists(l[0]):
		if not is_instance_valid(_moped): _moped = BV.new(); _moped.visible = false; add_child(_moped)
		var c: Dictionary = (Game.state.bikes.get(bike, Game.stock_config(bike)) as Dictionary).duplicate(true); if not c.get("parts") is Dictionary: c.parts = {}
		c.parts[slot] = w.teil; if slot == "endtopf" or slot == "auspuff": c.erase("pflege")
		_moped.setup(bike, c); var f := T.finde(_moped, slot, -1.0); if not f.is_empty(): o = T.baue(_moped, f)
	if o == null and slot in ["kerze", "kolben", "kupplung", "zuendung", "membran", "kopf", "kurbelwelle", "getriebe", "primaer", "ritzel", "kette", "akku", "controller", "regler", "vergaser", "luftfilter", "zylinder"]: o = T.ersatz(slot, str(w.teil))
	var pk := T.punkte(o) if o else PackedVector3Array()
	if pk.size() < 4:
		if o: o.free()
		var ka: Node3D = Karton.new(); ka.baue((load("res://scripts/ui/schraub_szene.gd") as GDScript).groesse(slot)); var kh := Node3D.new(); kh.add_child(ka); kh.set_meta("gross", (ka.masse as Vector3).x); return kh
	return _legen(o, pk)
## Flachste Seite nach unten, lange Seite am Brett entlang, Mitte aufs Brett
static func _legen(o: Node3D, pk: PackedVector3Array) -> Node3D:
	var gut := Transform3D.IDENTITY; var best := INF; var lang := .1
	for b: Basis in [Basis.IDENTITY, Basis(Vector3.RIGHT, -PI / 2), Basis(Vector3.BACK, PI / 2)]:
		var lo := Vector3.INF; var hi := -Vector3.INF; for p: Vector3 in pk: var q := b * p; lo = lo.min(q); hi = hi.max(q)
		var g := hi - lo; var x := g.y * (1.0 if b != Basis.IDENTITY else .62)          # aufrecht, wie es am Moped sitzt, ist im Zweifel besser
		if x < best: best = x; gut = Transform3D(b, -Vector3((lo.x + hi.x) * .5, lo.y, (lo.z + hi.z) * .5)); lang = maxf(g.x, g.z); if g.z > g.x: gut = Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO) * gut
	var k := Node3D.new(); k.add_child(o); o.transform = Transform3D(Basis(Vector3.UP, .16), Vector3.ZERO) * gut; k.set_meta("gross", lang); return k
