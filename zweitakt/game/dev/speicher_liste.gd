extends SceneTree
## GRAFIKSPEICHER NACHRECHNEN, ohne Bild: baut die Teilsysteme nacheinander und zaehlt, was jedes an Bildern, Netzen und Vielfachen (MultiMesh) auf die Karte legt.
## godot --headless --path . --script res://dev/speicher_liste.gd -- [--sys=sky,ground,...] [--stufe=niedrig] [--grafikspeicher=2048] [--ganz] [--top=25]
##   --ganz   das ganze Spiel (main.gd) statt einzelner Teilsysteme, danach einmal losfahren
const EBEN := {0: 1, 2: 1, 3: 2, 4: 4, 5: 4, 6: 2, 7: 2, 8: 4, 9: 8, 10: 12, 11: 16, 12: 2, 13: 4, 14: 6, 15: 8, 16: 4}          ## Bytes je Bildpunkt (RGB8 legt die Karte als RGBA8 ab)
var _bild := {}; var _netz := {}; var _viele := {}; var _alt := [0.0, 0.0, 0.0]; var a := {}
func _initialize() -> void: _run.call_deferred()
static func groesse(t: Texture) -> float:
	if t == null: return 0.0
	var f := -1; var w := 0; var h := 0; var l := 1; var mips := false
	if t is Texture2D: var b: Image = null if t is ViewportTexture else t.get_image(); w = t.get_width(); h = t.get_height(); if b: f = b.get_format(); mips = b.has_mipmaps(); w = b.get_width(); h = b.get_height()
	if t is TextureLayered: w = t.get_width(); h = t.get_height(); l = t.get_layers(); f = t.get_format(); mips = t.has_mipmaps()
	if t is Texture3D: w = t.get_width(); h = t.get_height(); l = t.get_depth(); f = t.get_format(); mips = t.has_mipmaps()
	if f < 0: f = Image.FORMAT_RGBA8
	var bpp: float = EBEN.get(f, 1.0); if f in [Image.FORMAT_DXT1, Image.FORMAT_RGTC_R, Image.FORMAT_ETC2_RGB8]: bpp = .5
	elif f in [Image.FORMAT_DXT3, Image.FORMAT_DXT5, Image.FORMAT_RGTC_RG, Image.FORMAT_BPTC_RGBA, Image.FORMAT_BPTC_RGBF, Image.FORMAT_BPTC_RGBFU]: bpp = 1.0
	return w * h * l * bpp * (4.0 / 3.0 if mips else 1.0) / 1048576.0
func _merk(t: Variant, wo: String) -> void:
	if not t is Texture: return
	if t is AtlasTexture: t = t.atlas; if t == null: return
	var id: int = t.get_instance_id(); if _bild.has(id): return
	var p: String = t.resource_path; _bild[id] = [groesse(t), p if p != "" else "(%s ohne Datei) %s" % [t.get_class(), wo], "%dx%d%s f%d" % [t.get_width(), t.get_height(), "x%d" % t.get_layers() if t is TextureLayered else "", t.get_format() if t is TextureLayered or t is Texture3D else (t.get_image().get_format() if not t is ViewportTexture and t.get_image() else -1)]]
func _mat(m: Variant, wo: String) -> void:
	while m is Material:
		for e: Dictionary in m.get_property_list():
			if e.type == TYPE_OBJECT and e.name != "next_pass" and e.name != "script": var v: Variant = m.get(e.name); _merk(v, wo)
			elif e.type == TYPE_ARRAY: var l: Variant = m.get(e.name); if l is Array: for x: Variant in l: _merk(x, wo)
		m = m.next_pass
func _mesh(m: Mesh, wo: String) -> void:
	if m == null or _netz.has(m.get_instance_id()): return
	var s := 0; var n := m.get_surface_count()
	if m is ArrayMesh:
		for i in n:
			var d: Dictionary = RenderingServer.mesh_get_surface(m.get_rid(), i)
			for k: String in ["vertex_data", "attribute_data", "skin_data", "index_data", "blend_shape_data"]: if d.has(k): s += (d[k] as PackedByteArray).size()
			for lo: Dictionary in d.get("lods", []): s += (lo.index_data as PackedByteArray).size()
	_netz[m.get_instance_id()] = [s / 1048576.0, m.resource_path if m.resource_path != "" else "(ohne Datei) " + wo, "%d Teile" % n]
	for i in n: _mat(m.surface_get_material(i), wo)
func _baum(n: Node) -> void:
	var wo := str(n.get_path()).right(60)
	if n is GeometryInstance3D:
		_mat(n.material_override, wo); _mat(n.material_overlay, wo)
		if n is MeshInstance3D: _mesh(n.mesh, wo); if n.mesh: for i in n.get_surface_override_material_count(): _mat(n.get_surface_override_material(i), wo)
		if n is MultiMeshInstance3D and n.multimesh and not _viele.has(n.multimesh.get_instance_id()):
			var mm: MultiMesh = n.multimesh; _viele[mm.get_instance_id()] = [mm.instance_count * (48 + (16 if mm.use_colors else 0) + (16 if mm.use_custom_data else 0)) / 1048576.0, wo, "%d" % mm.instance_count]; _mesh(mm.mesh, wo)
	for e: Dictionary in n.get_property_list():          # was Skripte sonst noch festhalten
		if e.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and e.type in [TYPE_OBJECT, TYPE_NIL, TYPE_ARRAY, TYPE_DICTIONARY]: _wert(n.get(e.name), wo + ":" + str(e.name), 0)
	for c in n.get_children(true): _baum(c)
func _wert(v: Variant, wo: String, tiefe: int) -> void:
	if typeof(v) == TYPE_OBJECT and not is_instance_valid(v): return
	if v is Texture: _merk(v, wo)
	elif v is Material: _mat(v, wo)
	elif v is Mesh: _mesh(v, wo)
	elif tiefe < 3 and v is Dictionary: for x: Variant in v.values(): _wert(x, wo, tiefe + 1)
	elif tiefe < 3 and v is Array: for x: Variant in v.slice(0, 400): _wert(x, wo, tiefe + 1)
func _summe(d: Dictionary) -> float:
	var s := 0.0
	for x: Array in d.values(): s += x[0]
	return s
func _rss() -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	while f and not f.eof_reached(): var l := f.get_line(); if l.begins_with("VmRSS"): return int(l.get_slice(":", 1).to_int() / 1024.0)
	return 0
func zeig(was: String) -> void:
	_baum(root); var n := [_summe(_bild), _summe(_netz), _summe(_viele)]
	print("[Liste] %-14s Bilder %6.1f (+%.1f)  Netze %6.1f (+%.1f)  Vielfache %5.1f (+%.1f) MB   Arbeitsspeicher %d MB, %d Bilder, %d Netze" % [was, n[0], n[0] - _alt[0], n[1], n[1] - _alt[1], n[2], n[2] - _alt[2], _rss(), _bild.size(), _netz.size()]); _alt = n
func liste(d: Dictionary, was: String, top: int) -> void:
	var l := d.values(); l.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0]); print("---- ", was)
	for x: Array in l.slice(0, top): print("  %6.1f MB  %-14s %s" % [x[0], x[2], str(x[1]).right(110)])
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var G := root.get_node("Game"); G.fluechtig = true; G.leer(); G.settings = G.default_settings(); G.settings.fullscreen = false; G.settings.preset = a.get("stufe", "niedrig"); G.settings.stufe_auto = false
	if a.has("ganz"):
		var m: Node = load("res://scripts/core/main.gd").new(); root.add_child(m); while m.get("_show") == null or not m.mod.has("net"): await process_frame
		for i in 30: await process_frame
		zeig("Menue"); m._on_new({}); while m.bike == null or m._busy: await process_frame
		for i in 120: await process_frame
		zeig("Fahrt")
	else:
		load("res://scripts/core/bilder_lader.gd").anmelden(); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); var cam := Camera3D.new(); cam.far = 6000; root.add_child(cam); cam.make_current(); G.camera = cam; cam.position = Vector3(2, root.get_node("Geo").height(2, 986) + 2.0, 986)
		zeig("leer"); G.world = w
		for k: String in str(a.get("sys", ",".join(w.SYSTEMS.keys()))).split(","):
			await w.build([k]); for i in 40: await process_frame
			zeig(k)
	liste(_bild, "Bilder", int(a.get("top", 40))); liste(_netz, "Netze", int(a.get("top", 40)) / 2); liste(_viele, "Vielfache", 8); quit()
