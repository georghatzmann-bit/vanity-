extends SceneTree
## TANKEN ansehen, ohne Stadt: die echte Esso (3616), echtes Moped, echter Ablauf (scripts/bike/tanken.gd).
## ZT_TIMEOUT=580 tools/run.sh 960x540 --fixed-fps 60 --script res://dev/tanken_studio.gd -- <moped,moped> <ordner/> [bilder: alle|bogen|nah|weg] [seite: 1|-1] [--aus=/ordner/ frisch gebautes Modell]
## Druckt je Phase den groessten Abstand Hand-Griff (mm) und die Dauer.
const TF := preload("res://scripts/bike/tank_bild.gd")
var g: Node; var bike: Node3D; var f: Node3D; var cam: Camera3D; var out := ""; var L: Node3D; var B := 420; var H := 540
class Boden extends Node3D:
	func ground_y(_x: float, _z: float, _h := INF) -> float: return 57.07
class Welt extends Node3D:
	var sys := {}
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := OS.get_cmdline_user_args(); out = a[1]; DirAccess.make_dir_recursive_absolute(out); var art := a[2] if a.size() > 2 else "alle"; var se := float(a[3]) if a.size() > 3 and a[3].is_valid_float() else 1.0
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.stufe_auto = false; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; var w := Welt.new(); root.add_child(w); w.sys = {ground = Boden.new()}; w.add_child(w.sys.ground); g.world = w
	if "leer" in a: await _kahl()
	else:
		L = load("res://scripts/world/landmarks.gd").new(); w.add_child(L); L._materialien(); for x in a: if x.begins_with("--aus="): L.quelle = x.trim_prefix("--aus=")
		for m: Dictionary in L.TABELLE: if str(m.modell) == "3616": ResourceLoader.load_threaded_request(L.DIR + "3616.glb"); L._setzen(m)
		L._stufe("hoch"); L._zeit(14.0); RenderingServer.global_shader_parameter_set("night", 0.0)
	RenderingServer.directional_shadow_atlas_set_size(2048, true); root.msaa_3d = Viewport.MSAA_DISABLED; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED; root.use_taa = false
	var so := DirectionalLight3D.new(); root.add_child(so); so.look_at_from_position(Vector3.ZERO, Vector3(-.75, -.55, .35)); so.light_energy = 1.5; so.shadow_enabled = true; so.directional_shadow_max_distance = 25.0
	var we := WorldEnvironment.new(); var e := Environment.new(); var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(.35, .52, .78); pm.sky_horizon_color = Color(.80, .85, .9); pm.ground_horizon_color = Color(.62, .66, .66); pm.ground_bottom_color = Color(.42, .42, .40); sk.sky_material = pm; sk.radiance_size = Sky.RADIANCE_SIZE_64; e.background_mode = Environment.BG_SKY; e.sky = sk; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.45; e.ambient_light_energy = 1.3; we.environment = e; root.add_child(we)
	cam = Camera3D.new(); cam.near = .05; root.add_child(cam); cam.make_current(); g.camera = cam
	for id in a[0].split(","): await fahre(id, art, se)
	quit()
## Nur Boden, Inselkante und graue Saeulen statt des Hauses: zum Pruefen der Bewegung, viel schneller
func _kahl() -> void:
	var zs: Node3D = load("res://scripts/world/zapfsaeule.gd").new(); root.add_child(zs); await process_frame
	var kiste := func(x: Transform3D, m: Vector3, c: Color) -> void: var q := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = m; q.mesh = b; var ma := StandardMaterial3D.new(); ma.albedo_color = c; ma.roughness = .9; q.material_override = ma; root.add_child(q); q.global_transform = x; var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = m; cs.shape = bx; sb.add_child(cs); root.add_child(sb); sb.global_transform = x
	var s: RefCounted = get_first_node_in_group("zapfsaeulen").stelle(8); var o: Transform3D = s.x; kiste.call(Transform3D(o.basis, Vector3(o.origin.x, 57.0 + .067 - .5, o.origin.z)), Vector3(40, 1, 40), Color(.34, .34, .33)); kiste.call(o.translated_local(Vector3(0, -.09, 0)), Vector3(5.2, .18, 1.8), Color(.62, .61, .58)); kiste.call(o.translated_local(Vector3(0, 1.0, 0)), Vector3(1.2, 2.0, .56), Color(.86, .87, .88)); kiste.call(o.translated_local(Vector3(.46, 1.07, .32)), Vector3(.12, .22, .08), Color(.12, .12, .13))
func fahre(id: String, art: String, se: float) -> void:
	if f: f.queue_free(); bike.queue_free(); await process_frame; await process_frame
	g.state.bikes = {id: g.stock_config(id)}; g.state.current = id; g.state.money = 100; g.state.bikes[id].tank = .08
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; var s: RefCounted = get_first_node_in_group("zapfsaeulen").stelle(8 if se > 0.0 else 9); var p: Vector3 = s.x * Vector3(.15, 0, 1.95); p.y = 57.12
	var vor: Vector3 = s.x.basis.x * se; bike.teleport(p, atan2(-vor.x, -vor.z)); f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); root.disable_3d = true
	for i in 60: await physics_frame
	print("== ", id, "  Angebot im Sattel: ", f.tanken.angebot(), "  Hinweis: ", f.hinweis()); print("absteigen ", f.absteigen()); for i in 240: await physics_frame; if f.zustand == f.Z.LAUFEN: break
	for i in 40: await physics_frame
	print("zu Fuss ", f.zustand == f.Z.LAUFEN, " nahe ", f.nahe, " Hinweis ", f.hinweis()); print("Taste ", f.tanken.druck()); var P := TF.P
	var plan := {bogen = [[P.AUF, "deckel", "v"], [P.NIMMT, .62, "s"], [P.MOPED, .45, "s"], [P.STECKT, .85, "v"], [P.TANKT, 3.0, "v"], [P.HAENGT, .70, "s"]], nah = [[P.AUF, .45, "n"], [P.AUF, "deckel", "n"], [P.STECKT, .62, "n"], [P.TANKT, 2.0, "n"], [P.TANKT, 3.4, "h"], [P.TANKT, 5.0, "o"], [P.ZU, .9, "n"]], weg = [[P.HIN, .3, "v"], [P.SAEULE, .5, "v"], [P.NIMMT, .40, "p"], [P.NIMMT, .85, "p"], [P.NIMMT, 1.2, "p"], [P.MOPED, .9, "v"], [P.ZURUECK, .6, "v"], [P.WIEDER, .5, "v"]]}
	var l: Array = plan.get(art, plan.nah + plan.weg + plan.bogen); var bild := Image.create(B * l.size(), H, false, Image.FORMAT_RGB8); var i := 0; var alt := -1; var weg := {}; var zeit := {}; var t := 0; f.tanken.fern_f = true; l = l.duplicate(true); var platz := {}; for k in l.size(): platz[k] = false
	while f.tanken.an() and t < 60 * 70:
		await physics_frame; t += 1; await process_frame; if not f.tanken.an(): break
		var b: RefCounted = f.tanken.bild; var ph := int(b.phase); weg[ph] = maxf(float(weg.get(ph, 0.0)), b.fehler * 1000.0); zeit[ph] = float(zeit.get(ph, 0.0)) + 1.0 / 60.0; f.tanken.fern_f = f.tanken.liter < 6.0
		for k in l.size():
			if platz[k] or ph != int(l[k][0]): continue
			var ab: float = b.dauer(ph) - .72 if l[k][1] is String else l[k][1]; if (float(zeit[ph]) if b.dauer(ph) <= 0.0 else b.t) < ab: continue
			platz[k] = true; var tz := Time.get_ticks_msec(); await foto(bild, k, str(l[k][2]), b); print("  Bild %d %.0f s" % [k, (Time.get_ticks_msec() - tz) / 1000.0]); bild.save_png(out + id + "_" + art + ".png"); break
	print("Dauer ganz %.1f s, Phasen %s" % [t / 60.0, zeit]); print("Hand-Griff mm ", weg); print("Tank ", bike.tank.inhalt, " Geld ", g.state.money, " Cent ", g.state.get("tank_cent", 0), " fehlende Bilder ", platz.values().count(false)); bild.save_png(out + id + "_" + art + ".png")
func foto(bild: Image, k: int, von: String, b: RefCounted) -> void:
	var o: Vector3 = b.stutzen(); var q: Vector3 = b._quer(); var h: Vector3 = b._heck(); var c := o; var zi := o; var fo := 30.0; var m := o + q * .3 - Vector3.UP * .05
	match von:
		"v": c = o - q * 2.6 - h * 1.5 + Vector3.UP * .75; zi = m + q * .25 + Vector3.UP * .05; fo = 40.0
		"n": c = o - q * .95 - h * .55 + Vector3.UP * .55; zi = o + q * .12 + Vector3.UP * .10; fo = 36.0
		"h": c = o - q * .5 + h * 1.15 + Vector3.UP * .55; zi = o + q * .12 + Vector3.UP * .08; fo = 36.0
		"o": c = o - q * 1.9 + h * 2.2 + Vector3.UP * 1.5; zi = m + q * .5 - Vector3.UP * .1; fo = 42.0
		"s": c = o + h * 2.8 + q * .1 + Vector3.UP * .7; zi = m + q * .55 + Vector3.UP * .05; fo = 40.0
		"p": var s: RefCounted = f.tanken.stelle; c = s.x * Vector3(-1.1, 1.75, 1.5); zi = s.x * Vector3(.35, 1.1, .6); fo = 44.0
	cam.fov = fo; cam.look_at_from_position(c, zi); root.disable_3d = false; await process_frame; await process_frame; await RenderingServer.frame_post_draw; root.disable_3d = true
	var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); var br := int(im.get_height() * float(B) / H); im = im.get_region(Rect2i((im.get_width() - br) / 2, 0, br, im.get_height())); im.resize(B, H, Image.INTERPOLATE_LANCZOS); bild.blit_rect(im, Rect2i(0, 0, B, H), Vector2i(k * B, 0))
