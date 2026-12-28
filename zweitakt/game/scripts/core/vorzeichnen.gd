extends Node3D
## VORZEICHNEN: Alles, was erst waehrend der Fahrt auftaucht, wird hinter dem Ladeschirm einmal winzig klein mitgezeichnet. Die Grafikkarte uebersetzt ihre Shader so vorher,
## nicht erst, wenn die erste Funkenfahne, das erste Blaulicht oder der erste Regen kommt (das waren die Haenger in 0.1). startklar.gd startet das von selbst, sobald die Stadt steht.
##   1. jede Stufe, auf die die Automatik wechseln darf, einmal einschalten: Godot uebersetzt alles neu, sobald eine Stufe erstmals etwas Neues braucht (Eckenschatten, FSR 2, Spiegel)
##   2. alle Shader-Dateien, Teilchen, Regen, Blitz, Reifenspuren  3. Mopeds, Fahrer, Autos, Leute, Marker, Tore
## Was danach wieder verschwindet, laesst seine Shader in _halte zurueck: Ohne Besitzer wuerde Godot die Uebersetzung wegwerfen.
const ORDNER := ["res://shaders/", "res://scripts/jobs/", "res://scripts/missions/"]
const Startklar := preload("res://scripts/core/startklar.gd")
static var _halte := {}
var fertig := false; var nur := PackedStringArray()      ## nur: Namen der Schritte (Prüfstand), leer = alles
var schritt: int: get = _schritt                         ## waechst mit jedem erledigten Teil: Startklar.vorgezeichnet() merkt daran, ob noch etwas vorangeht
var _n := 0; var _kiste: Node3D; var _weg: Array = []; var _himmel: Node3D; var _t := 0; var _welt: Node3D

func laufen() -> void:
	_t = Time.get_ticks_msec(); name = "Vorzeichnen"; process_priority = 1000; process_mode = Node.PROCESS_MODE_ALWAYS; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; var ab := Startklar.shader(); var lang := 0
	if Startklar.knapp(): var kl: int = await load("res://scripts/core/bilder_klein.gd").halbieren(get_tree()); print("[Grafik] Wenig Grafikspeicher: %d Bilder halb so groß, %d ms" % [kl, Time.get_ticks_msec() - _t])
	_kiste = Node3D.new(); add_child(_kiste); _welt = Game.world; _himmel = get_tree().get_first_node_in_group("himmel"); await get_tree().process_frame
	for f: String in _dateien(): _halte[f] = load(f)                     # vor dem Stufenwechsel: sonst wirft Godot den Himmel der einen Stufe weg, sobald die naechste dran ist
	_n += 1; await _stufen(); _n += 1; await _lichter(); var zahl := 0
	for a: Callable in _liste().filter(func(x: Callable) -> bool: return nur.is_empty() or str(x.get_method()) in nur):
		var u := Time.get_ticks_msec(); var n: Variant = a.call(); zahl += 1; _n += 1
		if n is Node: _merke(n); _weg.append([n, 3])
		await get_tree().process_frame; lang = maxi(lang, Time.get_ticks_msec() - u); _raus(false); if Startklar.arg("--laut"): print("   [Vor] %s %d ms, %d Shader" % [a, Time.get_ticks_msec() - u, Startklar.shader()])
	for i in 3: await get_tree().process_frame; _raus(false)
	_raus(true); fertig = true; print("[Grafik] Vorgezeichnet: %d Dinge in %d ms (längstes %d ms), %d Shader neu, %d gehalten" % [zahl, Time.get_ticks_msec() - _t, lang, Startklar.shader() - ab, _halte.size()]); queue_free()

func _schritt() -> int: return _n + load("res://scripts/core/bilder_klein.gd").klein.size()
## Nur wenn etwas haengt: aufraeumen und den Himmel auf seine richtige Stufe zuruecksetzen
func abbrechen() -> void:
	_raus(true); if is_instance_valid(_himmel): _himmel.preset = str(Game.settings.preset); _himmel.umstellen()
	queue_free()

func _process(_d: float) -> void:
	var c := get_viewport().get_camera_3d(); if c and _kiste: _kiste.global_transform = c.global_transform * Transform3D(Basis().scaled(Vector3.ONE * .0006), Vector3(0, 0, -.4))
func _raus(alles: bool) -> void:
	for x: Array in _weg: x[1] -= 1; if (alles or x[1] <= 0) and is_instance_valid(x[0]): _merke(x[0]); x[0].queue_free(); x[0] = null          # nochmal merken: manches Teil bekommt sein Material erst nach ein, zwei Bildern
	_weg = _weg.filter(func(x: Array) -> bool: return x[0] != null)

## Alle Stufen, zwischen denen die Automatik wechseln darf. Von Hand gewaehlt: nur die eine
func _stufen() -> void:
	if _himmel == null or not Startklar.auto(): return
	var bis := Startklar.Regler.STUFEN.find(str((Game.settings.get("auto_stand", {}) as Dictionary).get("hoechste", "hoch"))); var alt: String = _himmel.preset
	for i in bis + 1:
		if Startklar.Regler.STUFEN[i] != alt: _himmel.preset = Startklar.Regler.STUFEN[i]; _himmel.umstellen(); _n += 1; for k in 3: await get_tree().process_frame
	_himmel.preset = alt; _himmel.umstellen()
## Lampen mit und ohne Schatten und ein Spiegelbild: Auch davon haengt ab, welche Fassungen Godot braucht
func _lichter() -> void:
	if _himmel and _himmel.post: _himmel.post.vorbereiten()
	var l: Array[Node3D] = []; for i in 4: var x: Light3D = OmniLight3D.new() if i < 2 else SpotLight3D.new(); x.shadow_enabled = i % 2 == 0; x.light_energy = .01; x.set("omni_range" if i < 2 else "spot_range", 3.0); l.append(x)
	if str(Game.settings.preset) != "niedrig" or Startklar.auto(): var r := ReflectionProbe.new(); r.size = Vector3.ONE * 2.0; r.update_mode = ReflectionProbe.UPDATE_ONCE; r.cull_mask = 0; l.append(r)
	var c := get_viewport().get_camera_3d(); for x in l: add_child(x); if c: x.global_position = c.global_position - c.global_basis.z * 1.5
	for k in 8:
		if _himmel and int(_himmel._p.ssr) > 0: _himmel.env.ssr_enabled = true          # Spiegelung der nassen Strasse: sonst haengt es beim ersten Regen (sky.gd schaltet sie im Trockenen gleich wieder aus)
		await get_tree().process_frame
	for x in l: x.queue_free()

func _dateien() -> Array:
	var d := []; for o: String in ORDNER: for f: String in ResourceLoader.list_directory(o): if f.ends_with(".gdshader"): d.append(o + f)
	return d
func _liste() -> Array[Callable]:
	var l: Array[Callable] = []; var dateien := _dateien()
	for i in range(0, dateien.size(), 6): l.append(_tafeln.bind(dateien.slice(i, i + 6)))
	l.append(_teilchen); l.append(_teilchen); l.append(_teilchen); l.append(_wetter)
	for id: String in Game.catalog.get("bikes", {}): if ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % id): l.append(_moped.bind(id))
	for k: String in ["fahrer", "beamter", "crew_toni"]: if ResourceLoader.exists("res://assets/models/figuren/%s.glb" % k): l.append(_fahrer.bind(k))
	var Kat: Script = load("res://scripts/life/auto_katalog.gd"); Kat.info("klein"); for a: String in Kat._info: l.append(_auto.bind(a))
	var Leute: Script = load("res://scripts/life/leute.gd"); if Leute.da(): for n: String in Leute.namen(): l.append(func() -> Node: return Leute.bringe(n, _kiste))
	l.append(_streife)
	l.append(_tor); return l

## Je Shader-Datei ein kleines Viereck, damit auch das uebersetzt ist, was nur in Laeden, der Werkstatt oder auf dem Handy vorkommt
func _tafeln(d: Array) -> Node:
	var n := Node3D.new(); _kiste.add_child(n)
	for p: String in d:
		var s: Shader = _halte.get(p); if s == null: continue
		if s.get_mode() != Shader.MODE_SPATIAL: continue
		var m := ShaderMaterial.new(); m.shader = s; var q := MeshInstance3D.new(); var g := BoxMesh.new(); q.mesh = g; q.material_override = m; n.add_child(q)
	return n
## Teilchen und Reifenspuren entstehen in der Welt: weit unter dem Boden, aber im Blickfeld der Karte
func _teilchen() -> Node:
	var fx: Node = _welt.sys.get("fx") if _welt else null; var c := get_viewport().get_camera_3d(); if fx == null or c == null: return null
	var p := c.global_position - c.global_basis.z * 3.0; fx.rauch(p, Vector3.ZERO, .02, Color(.5, .5, .5, .02), .1); fx.feuer(p, Vector3.ZERO, .02, .1); fx.funken(p, Vector3.UP, 2, .1); fx.wasser(p, Vector3.ZERO, 2); fx.scherben(p, Vector3.ZERO, 1); fx.staub(p, Vector3.ZERO, "grass", .3); fx.blitzlicht(p, Color.WHITE, .01, 1.0, .1)
	for i in 6: fx.spur("vor", p + c.global_basis.x * .3 * i, Vector3.UP, c.global_basis.x, .01, .05)
	fx.spur_ende("vor"); return null
func _wetter() -> Node:
	if _himmel == null or _himmel.wfx == null: return null
	_himmel.wfx.vor = 4; _himmel.wfx.blitzstrahl(Vector3(0, .3, -1), 900.0); if _himmel.wfx._blitz: _merke(_himmel.wfx._blitz)
	return null
func _moped(id: String) -> Node:
	var n: Node3D = load("res://scripts/bike/bike_visual.gd").new(); _kiste.add_child(n); var c: Dictionary = Game.stock_config(id); n.setup(id, c); return n
func _fahrer(k: String) -> Node:
	var n: Node3D = load("res://scripts/bike/rider.gd").new(); _kiste.add_child(n); n.setup(k, null); return n
func _auto(a: String) -> Node:
	var n: Node3D = load("res://scripts/life/fahrzeug.gd").new(); _kiste.add_child(n); n.setup(a); return n
## Streifenwagen mit Blaulicht: Hauben und Leuchtschrift haben eigene Materialien, die es sonst nirgends gibt. Schrift einmal dunkel und einmal an (zwei Shader)
class Attrappe extends Node3D: var w := {nr = 0}
func _streife() -> Node:
	var n := Attrappe.new(); _kiste.add_child(n); var a: RefCounted = load("res://scripts/life/police_auto.gd").new(); a.baue(n); if not a.da: return n
	a.sonder(true); a.leuchten(true, true, true, true, true, false); a.blaulicht(1.0, 1.0); a.puppe(true)
	var tafel := n.get_node_or_null("Anzeige") as MeshInstance3D
	if tafel: var t2 := tafel.duplicate() as MeshInstance3D; t2.material_override = tafel.material_override.duplicate(); n.add_child(t2)
	a.anzeige("STOP"); var Beamter: GDScript = load("res://scripts/life/police_beamter.gd")                     # Kelle, Klemmbrett, Stift
	for k: String in ["kelle", "karte", "gummi", "brett", "metall", "stift", "rot"]: var q := MeshInstance3D.new(); q.mesh = BoxMesh.new(); q.material_override = Beamter._teil_mat(k); n.add_child(q)
	return n
func _tor() -> Node:
	var n: Node3D = load("res://scripts/missions/tor.gd").make({pos = Vector2(15, 975), dir = Vector2(0, 1), halb = 3.0, art = "ziel"}, Color(1, .7, .1)); _kiste.add_child(n); return n

## Shader eines Teils behalten (ohne seine Bilder: die sollen den Grafikspeicher nicht fuellen)
func _merke(n: Node) -> void:
	for g: Node in n.find_children("*", "GeometryInstance3D", true, false) + [n]:
		if not g is GeometryInstance3D: continue
		var l: Array = [g.material_override, g.material_overlay]
		if g is MeshInstance3D and g.mesh: for i in g.mesh.get_surface_count(): l.append(g.get_active_material(i))
		if g is MultiMeshInstance3D and g.multimesh and g.multimesh.mesh: for i in g.multimesh.mesh.get_surface_count(): l.append(g.multimesh.mesh.surface_get_material(i))
		for m: Variant in l:
			while m is Material:
				if m is ShaderMaterial and m.shader: _halte[m.shader.resource_path if m.shader.resource_path != "" else str(m.shader.get_rid())] = m.shader
				elif m is BaseMaterial3D: _standard(m)
				m = m.next_pass
func _standard(m: BaseMaterial3D) -> void:
	var k := ""; for e: Dictionary in m.get_property_list(): if e.usage & PROPERTY_USAGE_STORAGE and e.type in [TYPE_INT, TYPE_BOOL] and not str(e.name) in ["render_priority", "resource_local_to_scene"]: k += str(int(m.get(e.name))) + ","
	if _halte.has(k): return
	var d: BaseMaterial3D = m.duplicate(); d.next_pass = null; for i in BaseMaterial3D.TEXTURE_MAX: d.set_texture(i, null)
	d.get_rid(); _halte[k] = d
