extends SceneTree
## MERT ansehen, ohne Stadt: echter Kern (life/freunde.gd), echter Ablauf (life/freund_mert.gd), eigenes Moped mit echter Physik, Gelaende und Strasse nur als graue Flaeche aus den Kartenhoehen.
## Umfahren ansehen: hinten noch "umfahren" anhaengen. Sparsam (1,4 GB statt bis 5 GB): --rendering-method gl_compatibility --rendering-driver opengl3
## ZT_TIMEOUT=300 tools/run.sh 640x480 --fixed-fps 60 --script res://dev/mert_studio.gd -- <ordner/> [moped]          (ohne Bild zum Pruefen: godot --headless ... -- <ordner/> s51 trocken)
const Strecke := preload("res://scripts/jobs/strecke.gd")
var R: GDScript; var g: Node; var cam: Camera3D; var out := ""; var B := 400; var H := 400; var bogen: Array[Image] = []; var kern: Node3D; var M: Node3D; var b: RigidBody3D; var trocken := false
class Welt extends Node3D:
	var sys := {}
class Boden extends Node3D:
	func ground_y(x: float, z: float, _h := INF) -> float: return get_node("/root/Geo").height(x, z)
	func ensure_collision(_p: Vector3, _r := 0.0) -> void: pass
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := OS.get_cmdline_user_args(); out = a[0]; DirAccess.make_dir_recursive_absolute(out); trocken = a.has("trocken"); R = load("res://scripts/life/mert_rennen.gd")
	g = root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.pannen = false; g.settings.verschleiss = "aus"; g.state = g.new_state(); g.state.hour = 22.0; g.state.weather = "klar"; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false
	var w := Welt.new(); root.add_child(w); w.sys = {ground = Boden.new()}; w.add_child(w.sys.ground); g.world = w; root.msaa_3d = Viewport.MSAA_2X; root.use_taa = false
	if not trocken: RenderingServer.directional_shadow_atlas_set_size(2048, true)
	var so := DirectionalLight3D.new(); root.add_child(so); so.look_at_from_position(Vector3.ZERO, Vector3(.55, -.7, .5)); so.light_energy = 1.2; so.shadow_enabled = true; so.directional_shadow_max_distance = 25.0
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.55, .60, .70); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.8, .85, .95); e.ambient_light_energy = .8; e.tonemap_mode = Environment.TONE_MAPPER_ACES; we.environment = e; root.add_child(we)
	for s: float in [10.0, 60.0, 110.0, 160.0]: boden(R.punkt(s, 0.0), 26.0, s < 0.0)
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); var m := a[1] if a.size() > 1 else "s51"; g.state.bikes[m] = g.stock_config(m); g.state.current = m; b.setup(g.stock_config(m)); b.motor.auto = true; g.player = b
	cam = Camera3D.new(); cam.near = .05; cam.fov = 34; root.add_child(cam); cam.make_current(); g.camera = cam; if not trocken: root.disable_3d = true
	var ev := root.get_node("Events"); ev.say.connect(func(w_: String, t: String, _s: float) -> void: print("  %s: %s" % [w_, t]))
	await stelle(4.5, -1.6); kern = load("res://scripts/life/freunde.gd").new(); root.add_child(kern)
	for x: String in kern.leute.keys(): if x != "mert": kern.leute[x].queue_free(); kern.leute.erase(x)
	M = kern.leute.mert; await takt(60); if a.has("umfahren"): await _umfahren(); quit(); return
	await _ablauf(); quit()
func takt(n: int) -> void:
	for i in n: await physics_frame
	await process_frame
func stelle(s: float, q: float) -> void: var u: Vector2 = R.vorn(); b.drive = {gas = 0.0}; b.teleport(R.raum(s, q) + Vector3.UP * .05, atan2(-u.x, -u.y)); await takt(50)
func boden(m: Vector2, r: float, _x := false) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var n := int(r * 2.0 / 1.0); var u: Vector2 = R.vorn(); var q0 := Vector2(-u.y, u.x)
	for i in n:
		for j in n:
			var q := []; for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]: var v := (Vector2(i, j) + k) - Vector2(r, r); var p := m + u * v.x + q0 * v.y; q.append(Vector3(p.x, Strecke.hoehe(p), p.y))
			var qq := j + .5 - r; st.set_color(Color(.23, .23, .24) if qq > -3.0 and qq < 2.0 else Color(.52, .52, .50) if qq > 2.0 and qq < 4.0 else Color(.36, .42, .30))
			for k: int in [0, 1, 2, 0, 2, 3]: st.set_normal(Vector3.UP); st.add_vertex(q[k])
	var mm := MeshInstance3D.new(); mm.mesh = st.commit(); var ma := StandardMaterial3D.new(); ma.vertex_color_use_as_albedo = true; ma.vertex_color_is_srgb = true; ma.roughness = .95; ma.cull_mode = BaseMaterial3D.CULL_DISABLED; mm.material_override = ma; root.add_child(mm); mm.create_trimesh_collision(); (mm.get_child(0) as StaticBody3D).collision_layer = 1; ((mm.get_child(0) as StaticBody3D).get_child(0) as CollisionShape3D).shape.backface_collision = true
func schuss(von: Vector3, nach: Vector3, fov := 34.0) -> void:
	if trocken: return
	cam.fov = fov; cam.look_at_from_position(von, nach); root.disable_3d = false; await process_frame; await RenderingServer.frame_post_draw; var o := root.get_texture().get_image(); root.disable_3d = true
	o.convert(Image.FORMAT_RGB8); var k := float(H) / o.get_height(); o.resize(int(o.get_width() * k), H, Image.INTERPOLATE_BILINEAR); var x := (o.get_width() - B) / 2; bogen.append(o.get_region(Rect2i(x, 0, B, H)))
func speicher(n: String, sp := 4) -> void:
	if trocken: return
	var z := int(ceil(bogen.size() / float(sp))); var o := Image.create(B * mini(sp, bogen.size()), H * z, false, Image.FORMAT_RGB8); for i in bogen.size(): o.blit_rect(bogen[i], Rect2i(0, 0, B, H), Vector2i(i % sp * B, i / sp * H))
	o.save_jpg(out + n + ".jpg", .86); print("BILD ", out + n + ".jpg ", o.get_size()); bogen.clear()
func r(s: float, q: float, h: float) -> Vector3: return R.raum(s, q) + Vector3.UP * h
## Blick von vorn auf die beiden an der Linie
func vorne(s: float, weit := 5.2) -> void: await schuss(r(s + weit, -.6, 1.5), r(s - .6, -.35, .85), 36.0)
## Schalter umfahren: Mein Moped steht ihm auf dem Heimweg im Weg, erst weiter vorn, dann direkt vor seinem Vorderrad (er setzt zurueck)
func _umfahren() -> void:
	for f: Array in [["5_vorbei", 62.0, .2, 0.0], ["6_zurueck", R.START - R.BUG + 2.0, R.mert_q(), 1.0]]:
		M._setze("linie"); M.figur.an_linie(); await stelle(f[1], f[2]); M._setze("heim"); var o := R.raum(f[1], f[2]) as Vector3; var k := 0; var t := 0; var alt := -9.0; var zuletzt := 0
		while k < 8 and t < 1500:
			await takt(1); t += 1; var s: float = M.figur._s; if f[3] == 0.0 and s < f[1] - 13.0: continue
			if f[3] == 0.0 and s - alt < 3.2 or f[3] > 0.0 and t - zuletzt < (40 if k > 1 else 60): continue
			alt = s; zuletzt = t; k += 1; print("  %s Bild %d: s %.1f q %.2f v %.1f neben dem Weg %.2f, schraeg %.0f Grad, Abstand zum Moped %.2f m" % [f[0], k, s, M.figur._q, M.figur.v, M.figur._aus, rad_to_deg(R.vorn().angle_to(M.figur._h)), Vector2(M.figur.wo().x - o.x, M.figur.wo().z - o.z).length()])
			await schuss(r(f[1] - 9.0, -5.4, 3.4), r(f[1] - .5, -.4, .4), 46.0)
		speicher(f[0])
func _ablauf() -> void:
	var P: Vector2 = R.PLATZ; print("steht: art ", M.figur.art, " ", M.figur.wo(), " Bauzeit ", Time.get_ticks_msec())
	await schuss(r(P.x + 6.5, -3.5, 1.7), r(P.x, P.y - 1.2, .8), 40.0); await schuss(r(P.x, P.y - 3.6, 1.4), r(P.x, P.y, .85), 36.0); await schuss(r(P.x + 2.6, P.y - 1.2, 1.5), r(P.x - .2, P.y, .9), 38.0); await schuss(r(P.x - 2.8, P.y - 1.4, 1.5), r(P.x, P.y, .85), 38.0); speicher("1_steht")
	M._annehmen()
	for i in 8: await takt(24); await schuss(M.figur.wo() + Vector3(R.vorn().x, 0, R.vorn().y) * 3.2 + r(0, -2.4, 1.5) - r(0, 0, 0), M.figur.wo() + Vector3.UP * .8, 40.0)
	speicher("2_auf"); await stelle(R.START - R.BUG - .3, R.spieler_q()); var t := 0
	while M._ich != "start" and t < 900: await takt(1); t += 1
	print("Rennen: ", M._ich, " nach ", t); await vorne(R.START); await schuss(r(R.START - 4.6, -.4, 1.9), r(R.START + 3.0, -.4, .6), 45.0)
	for z: float in [-2.4, -1.5, -.5, .14]:          # von hinten, wie der Spieler es sieht, und nah an der Hand
		while M.figur.los_t < z: await takt(1); _gas()
		await schuss(r(R.START - 5.4, R.spieler_q(), 2.0), r(R.START + 2.0, -.2, 1.0), 50.0); var k: Vector3 = M.figur.st.transform.origin + Vector3.UP * 1.62; await schuss(r(R.START - 3.6, R.spieler_q() + .2, 2.0), k, 16.0)
	speicher("3_start")
	for z: float in [1.0, 2.0, 4.0, 6.0, 9.0, 12.0]:
		while M.figur.los_t < z and M._ich == "renn": await takt(1); _gas()
		var s: float = R.lage(M._hier()).x; await schuss(r(s + 7.0, -4.2, 1.6), r(s, -.4, .7), 44.0)
	await schuss(r(R.START + R.LANG - 9.0, -.4, 2.0), r(R.START + R.LANG + 1.0, -.4, .2), 50.0)
	while M._ich == "renn": await takt(1); _gas()
	b.drive = {gas = 0.0, bremse = 1.0}; print("Ende bei ", R.lage(M._hier())); await takt(300); var e: Vector3 = M.figur.wo(); await schuss(e + r(0, -2.6, 1.5) - r(0, 0, 0) + Vector3(R.vorn().x, 0, R.vorn().y) * 2.6, e + Vector3.UP * .85, 40.0); speicher("4_rennen")
func _gas() -> void:
	var l: Vector2 = R.lage(M._hier()); var z: float = M.figur.los_t; var v := Vector2(b.linear_velocity.x, b.linear_velocity.z); var qv: float = R.lage(R.ANFANG + v).y; var hz := -b.global_basis.z; var schief: float = R.vorn().angle_to(Vector2(hz.x, hz.z)); var len: float = clampf(-(l.y - R.spieler_q()) * .35 - qv * .35 - schief * 2.2, -1.0, 1.0)
	b.drive = {gas = 1.0 if z >= .25 else 0.0, lenk = len if absf(len) > .12 and b.st.speed > 2.0 else 0.0}
