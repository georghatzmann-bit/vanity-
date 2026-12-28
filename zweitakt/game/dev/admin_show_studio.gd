extends SceneTree
## ADMIN-SHOW auf kleiner Buehne ansehen (Himmel, Gelaende, Effekte, ein Moped), ohne das ganze Spiel.
##   ZT_TIMEOUT=240 tools/run.sh 960x540 --fixed-fps 30 --script res://dev/admin_show_studio.gd -- --ziel=/ordner --szenen="regen_tag:geldregen:gross:14:2+5+9;..."
##     Szene = Name:Befehl:Wert:Uhrzeit:Sekunden mit + getrennt[:Fahrt m/s[:Kamera hoch|weit|nah]]      [--teile=sky,ground,fx fuer das echte Gelaende, sonst ein ebener Platz] [--preset=mittel] [--spalten=3] [--breit=640] [--ort=x,z]
## Jede Szene wird ein Bogen (jpg). --zeit misst dazu die Rechenzeit der Show je Bild.
func _initialize() -> void: _run.call_deferred()
var a := {}; var g: Node; var geo: Node; var ev: Node; var w: Node3D; var cam: Camera3D; var sh: Node; var m: Node3D; var v := 0.0; var ri := Vector3.FORWARD; var art := ""
## Ebener Platz statt des echten Gelaendes: dessen Shader brauchen im Software-Treiber Minuten
class Platz extends Node3D:
	var y := 0.0; var ort := Vector3.ZERO
	func ground_y(_x: float, _z: float, _h := INF) -> float: return y
	func normal(_x: float, _z: float) -> Vector3: return Vector3.UP
	func surface(_x: float, _z: float, _h := INF) -> String: return "asphalt"
	func _ready() -> void:
		var f := MeshInstance3D.new(); var p := PlaneMesh.new(); p.size = Vector2(900, 900); f.mesh = p; var m := StandardMaterial3D.new(); m.roughness = .92; var n := FastNoiseLite.new(); n.frequency = .06; var t := NoiseTexture2D.new(); t.width = 256; t.height = 256; t.seamless = true; t.noise = n; var g := Gradient.new(); g.colors = PackedColorArray([Color(.20, .20, .205), Color(.30, .30, .295)]); t.color_ramp = g
		m.albedo_texture = t; m.uv1_scale = Vector3(200, 200, 1); f.material_override = m; f.position.y = y; add_child(f)
		for i in 40: var b := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = Vector3(9 + i % 4 * 2, 6 + i % 3 * 2, 9); b.mesh = q; var bm := StandardMaterial3D.new(); bm.albedo_color = Color(.72, .68, .60).lerp(Color(.62, .60, .58), (i % 5) / 4.0); b.material_override = bm; var w := i * 2.39996; b.position = Vector3(cos(w), 0, sin(w)) * (38.0 + i * 3.0) + Vector3(ort.x, y + q.size.y * .5, ort.z); b.rotation.y = w; add_child(b)
class Mann extends Node3D:
	var st: RefCounted = (load("res://scripts/bike/bike_state.gd") as GDScript).new()
	func set_input_enabled(_b: bool) -> void: pass
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); geo = root.get_node("Geo"); ev = root.get_node("Events"); g.fluechtig = true; g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = a.get("preset", "hoch"); g.state = g.new_state(); g.in_menu = false
	root.disable_3d = true; w = load("res://scripts/world/world.gd").new(); root.add_child(w); g.world = w; root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS; root.content_scale_size = Vector2i(1920, 1080)
	cam = Camera3D.new(); cam.near = .05; cam.far = 2500.0; cam.fov = 68.0; root.add_child(cam); cam.make_current(); g.camera = cam; var ox := str(a.get("ort", "900,120")).split(","); var r: Dictionary = geo.road_near(Vector2(float(ox[0]), float(ox[1])), 200.0); print("STRASSE ", r)
	var p2: Vector2 = r.get("pos", r.get("p", Vector2(900, 120))); var d2: Vector2 = r.get("dir", r.get("d", Vector2(1, 0))); ri = Vector3(d2.x, 0, d2.y).normalized(); var o := Vector3(p2.x, geo.height(p2.x, p2.y), p2.y); cam.global_position = o + Vector3(0, 3, 0)
	await w.build(Array(str(a.get("teile", "sky,fx")).split(",")))
	if not w.sys.has("ground"): var pl := Platz.new(); pl.y = o.y; pl.ort = o; w.add_child(pl); pl.get_child(0).position = o; w.sys["ground"] = pl
	m = Mann.new(); root.add_child(m); g.player = m; var bv: Node3D = load("res://scripts/bike/bike_visual.gd").new(); m.add_child(bv); bv.setup("s51", g.stock_config("s51")); m.look_at_from_position(o, o + ri)
	var eco: Node = load("res://scripts/career/economy.gd").new(); root.add_child(eco); sh = load("res://scripts/fx/admin_show.gd").new(); root.add_child(sh); if a.has("vor"): sh.vorholen()
	for i in 40: await _schritt(false)
	for sz: String in str(a.szenen).split(";"): await _szene(sz, o)
	quit()
func _schritt(malen: bool) -> void:
	root.disable_3d = not malen; var dt := 1.0 / 30.0; m.position += ri * v * dt; m.position.y = w.sys.ground.ground_y(m.position.x, m.position.z, m.position.y + 1.0) if w.sys.has("ground") else m.position.y; var o := m.position
	match art:
		"hoch": cam.look_at_from_position(o - ri * 6.0 + Vector3(0, 1.7, 0), o + ri * 60.0 + Vector3(0, 46, 0))
		"weit": cam.look_at_from_position(o - ri * 13.0 + Vector3(0, 3.6, 0), o + ri * 4.0 + Vector3(0, 3.0, 0))
		"nah": cam.look_at_from_position(o - ri * 1.6 + Vector3(.9, 1.4, 0), o + ri * 4.0 + Vector3(0, .5, 0))
		_: cam.look_at_from_position(o - ri * 4.2 + Vector3(0, 1.9, 0), o + ri * 4.0 + Vector3(0, 1.5, 0))
	await process_frame
func _szene(sz: String, o: Vector3) -> void:
	var t := sz.split(":"); v = float(t[5]) if t.size() > 5 else 0.0; art = t[6] if t.size() > 6 else ""; m.position = o; var h := float(t[3]); g.state.hour = h; w.sys.sky.zeitraffer = 0.0; ev.time_changed.emit(h); for i in 25: await _schritt(false)
	var wert: Variant = int(t[2]) if t[2].is_valid_int() else t[2]; sh.an(t[1], {id = t[1], ziel = 0, wert = wert, sek = 0.0, same = int(a.get("same", "4711")), ort = o, von = 1}); var bilder := []; var s := 0.0; var zu := 0
	for z: String in t[4].split("+"):
		while s < float(z): await _schritt(t[1] in ["boellerregen", "paket"] and float(z) - s < 1.4); s += 1.0 / 30.0          # Staub und Rauch aus fx.gd leben nur in gemalten Bildern
		for i in 2: await _schritt(true); s += 1.0 / 30.0
		await RenderingServer.frame_post_draw; var im := root.get_texture().get_image(); var br := int(a.get("breit", "640")); im.resize(br, br * im.get_height() / im.get_width(), Image.INTERPOLATE_LANCZOS); bilder.append(im); zu += 1; root.disable_3d = true
	sh.alles_aus(); var sp := mini(int(a.get("spalten", "3")), bilder.size()); var ze := ceili(float(bilder.size()) / sp); var b: Vector2i = bilder[0].get_size(); var bo := Image.create(b.x * sp, b.y * ze, false, Image.FORMAT_RGB8)
	for i in bilder.size(): (bilder[i] as Image).convert(Image.FORMAT_RGB8); bo.blit_rect(bilder[i], Rect2i(Vector2i.ZERO, b), Vector2i((i % sp) * b.x, (i / sp) * b.y))
	bo.save_jpg("%s/%s.jpg" % [a.ziel, t[0]], .88); print("BILD ", t[0])
