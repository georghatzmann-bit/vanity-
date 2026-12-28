extends SceneTree
## KLEINE BUEHNE FUER DEN OPEL ROCKS (scripts/bike/vierrad_optik.gd): echter Himmel und Licht des Spiels, Strasse, ein paar Kaesten als Haeuser. Braucht rund 1,2 GB.
##   tools/run.sh 960x600 --script res://dev/rocks_studio.gd -- --ziel=/ordner --nur=vorn,hinten,seite,innen,tuer [--uhr=14] [--wetter=klar] [--nass=0] [--licht] [--lack=#a6a8b0] [--kameras=/pfad/kameras.json]
## Ansicht: Name aus SICHT (mit Zustand: Tueren, Fenster, Lenkung) | foto:<name> (Kamera eines Vergleichsfotos aus --kameras) | name:px/py/pz/zx/zy/zz/bildwinkel (Fahrzeugkoordinaten, x rechts, y hoch, z hinten)
const Optik := preload("res://scripts/bike/vierrad_optik.gd")
class Stand:
	var hub := [0.0, 0.0, 0.0, 0.0]
	var dreh := [.4, 1.1, .7, .2]
	var lenk_l := 0.0
	var lenk_r := 0.0
	var lenkrad := 0.0
	var handbremse := 0.0
	var throttle := 0.0
	var brake_f := 0.0
	var brake_light := false
	var headlight := false
	var speed := 0.0
	var akku := .82
	var gear := 1
	var rueckwaerts := false
## Ort, Ziel, Bildwinkel, Zustand
const SICHT := {vorn = [Vector3(2.35, 1.35, -3.3), Vector3(.05, .70, -.1), 34.0, {}], hinten = [Vector3(2.5, 1.45, 3.1), Vector3(.05, .72, .1), 34.0, {}], links = [Vector3(-4.6, 1.15, 0), Vector3(0, .74, 0), 32.0, {}], front = [Vector3(0, 1.15, -4.4), Vector3(0, .74, 0), 30.0, {}], heck = [Vector3(0, 1.25, 4.4), Vector3(0, .74, 0), 30.0, {}],
	oben = [Vector3(-1.6, 3.4, -2.6), Vector3(0, .9, 0), 38.0, {}], tuer = [Vector3(-3.0, 1.5, -2.9), Vector3(-.25, .75, 0), 40.0, {tl = 1.0, lenk = .45}], tuer_r = [Vector3(3.2, 1.5, 2.6), Vector3(.3, .75, 0), 40.0, {tr = 1.0}], beide = [Vector3(-2.5, 1.9, -3.8), Vector3(0, .7, 0), 42.0, {tl = 1.0, tr = 1.0, fr = 1.0}],
	augen = [Vector3(-.24, 1.215, .50), Vector3(-.16, 1.00, -.8), 68.0, {v = 9.7, gas = .6}], tacho = [Vector3(-.222, 1.12, .16), Vector3(-.222, .97, -.30), 42.0, {v = 11.4, gas = .8, blink = 1}], fuss = [Vector3(-.06, .74, -.02), Vector3(-.24, .40, -.62), 58.0, {gas = 1.0}], bei = [Vector3(.30, 1.20, .42), Vector3(-.35, .85, -.45), 72.0, {lenk = .3}],
	sitze = [Vector3(-1.35, 1.25, -.75), Vector3(.05, .75, .35), 55.0, {tl = 1.0}], rad = [Vector3(1.5, .45, -1.7), Vector3(.62, .30, -.86), 32.0, {lenk = .35}], lampe = [Vector3(.95, .85, -2.1), Vector3(.40, .70, -1.05), 34.0, {licht = true, blink = 1}], rueck = [Vector3(1.0, .9, 2.2), Vector3(.35, .70, 1.05), 36.0, {licht = true, brems = true, blink = 1}], unten = [Vector3(1.6, .16, -2.2), Vector3(0, .35, 0), 48.0, {}],
	fern = [Vector3(9, 2.0, -12), Vector3(0, .7, 0), 9.0, {fern = true}], nah = [Vector3(9, 2.0, -12), Vector3(0, .7, 0), 9.0, {}]}
var a := {}; var o: Node3D; var st := Stand.new()
func _initialize() -> void: _lauf.call_deferred()
func _kasten(p: Vector3, g: Vector3, f: Color, r: float) -> void: var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = g; var s := StandardMaterial3D.new(); s.albedo_color = f; s.roughness = r; b.material = s; m.mesh = b; m.position = p; root.add_child(m)
static func _ansicht(t: String) -> Array: var x := t.split_floats("/"); return [Vector3(x[0], x[1], x[2]), Vector3(x[3], x[4], x[5]), x[6], {}]
static func _v(q: Array) -> Vector3: return Vector3(q[0], q[1], q[2])
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); var ev := root.get_node("Events"); var uhr := float(a.get("uhr", "14")); var wetter := str(a.get("wetter", "klar")); var ziel := str(a.get("ziel", "/tmp"))
	g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = str(a.get("preset", "hoch")); g.settings.render_scale = 1.0; g.state = g.new_state(); g.state.hour = uhr; g.state.weather = wetter; g.in_menu = false
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"]); var s: Node3D = w.sys.sky; s.uhr_an(false); const Y := 100.0
	_kasten(Vector3(0, Y - .1, 0), Vector3(400, .2, 400), Color(.40, .39, .375), .9); _kasten(Vector3(-10, Y + 3.5, -34), Vector3(18, 7, 8), Color(.80, .77, .70), .9); _kasten(Vector3(12, Y + 4, -38), Vector3(14, 8, 9), Color(.62, .42, .33), .9); _kasten(Vector3(-32, Y + 4, 6), Vector3(9, 8, 22), Color(.82, .82, .80), .9); _kasten(Vector3(34, Y + 3, -4), Vector3(9, 6, 30), Color(.72, .66, .55), .9); _kasten(Vector3(4, Y + 4, 36), Vector3(40, 8, 9), Color(.75, .74, .70), .9)
	for i in 9: _kasten(Vector3(-60 + i * 15, Y + 4 + i % 3, -62), Vector3(13, 8 + (i % 3) * 2, 6), Color(.13, .20, .08), 1.0)
	o = Optik.new(); root.add_child(o); o.setup("rocks", {colors = {lack = str(a.get("lack", "#a6a8b0")), finish = str(a.get("finish", "matt"))}}); o.position = Vector3(0, Y, 0); o.rotation.y = deg_to_rad(float(a.get("dreh", "-60")))
	for z: String in str(a.get("teile", "")).split(",", false): o.zeige(z.get_slice("__", 0), z.get_slice("__", 1))
	var cam := Camera3D.new(); cam.far = 6000.0; cam.near = .05; root.add_child(cam); cam.make_current(); g.camera = cam
	ev.time_changed.emit(uhr); ev.weather_changed.emit(wetter); s.hour = uhr; s.weather = wetter; s._sek = 100.0; s._zug = Vector2.ZERO; var kam := {}; if a.has("kameras"): kam = JSON.parse_string(FileAccess.get_file_as_string(str(a.kameras)))
	for n1: String in str(a.get("nur", "vorn,hinten,links,innen")).split(",", false):          # tuer*0.3 = Tueren und Fenster nur zu 30 % offen
		var n0 := n1.get_slice("*", 0); var weit := float(n1.get_slice("*", 1)) if "*" in n1 else 1.0
		var n := n0.get_slice(":", 0); var z := {}; cam.projection = Camera3D.PROJECTION_PERSPECTIVE; cam.near = .05
		if n == "foto":
			n = n0.get_slice(":", 1); var k: Dictionary = kam[n]; if n == "ec_4": z = {tr = 1.0}   # das Innenfoto entstand durch die offene Beifahrertuer
			cam.global_transform = o.global_transform * Transform3D(Basis(_v(k.x), _v(k.y), _v(k.z)), _v(k.pos))
			var sz := Vector2(root.size); var e := .05 / float(k.f); var kh := maxf(float(k.h), float(k.w) * sz.y / sz.x)
			cam.set_frustum(kh * e, Vector2(float(k.w) * .5 - float(k.cx), float(k.cy) - float(k.h) * .5) * e, .05, 6000.0)
		else:
			var q: Array = SICHT.get(n, []); if ":" in n0: q = _ansicht(n0.get_slice(":", 1))
			if q.is_empty(): print("[Rocks] unbekannt ", n0); continue
			z = q[3]; cam.fov = q[2]; cam.look_at_from_position(o.global_transform * (q[0] as Vector3), o.global_transform * (q[1] as Vector3))
		st = Stand.new(); var le := float(z.get("lenk", 0.0)); st.lenk_l = le; st.lenk_r = le * .85; st.lenkrad = le * 5.0; st.throttle = float(z.get("gas", 0.0)); st.speed = float(z.get("v", 0.0)); st.headlight = a.has("licht") or z.has("licht"); st.brake_light = z.has("brems"); st.brake_f = 1.0 if z.has("brems") else 0.0
		for q: String in ["l", "r"]: o.tuer(q, float(z.get("t" + q, 0.0)) * weit, true); o.fenster(q, float(z.get("f" + q, 0.0)) * weit, true)
		o.blinken(int(z.get("blink", 0))); for i in 12: o.update_state(st, .1 if i < 11 else .02)
		o._blink_t = .1; o._blinker(0.0)
		for m: Node in o.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D; mi.visibility_range_begin = 0.0; mi.visibility_range_end = 0.0; mi.layers = 1 if (String(m.name) == "fern") == z.has("fern") else 0
		if wetter == "klar" and s.hoehe > 3.0:
			for i in 60:
				s._zug = Vector2(.37, .21) * i
				if s.wolkenschatten(cam.global_position) > .97 and s.wolkenschatten(o.global_position) > .97: break
		s.sofort(); root.scaling_3d_scale = .3
		for i in int(a.get("bilder", "12")): await process_frame
		if a.has("nass"): RenderingServer.global_shader_parameter_set("wetness", float(a.nass))
		(load("res://scripts/world/sky.gd") as GDScript).viewport_anwenden(root); root.use_taa = false; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA; root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = 1.0
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s%s%s.jpg" % [ziel, n, "" if weit == 1.0 else "_%d" % roundi(weit * 100.0), str(a.get("als", ""))], .93); print("[Rocks] %s Umgebung %.2f Sonne %.2f %d ms, %d Dreiecke" % [n, s.env.ambient_light_energy, s.sonne.light_energy, Time.get_ticks_msec(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
