extends SceneTree
## MAXI ansehen, ohne Stadt: echter Kern (life/freunde.gd), echter Ablauf (life/freund_maxi.gd), Gelaende und Strasse nur als graue Flaeche aus den Kartenhoehen.
## ZT_TIMEOUT=300 tools/run.sh 960x540 --fixed-fps 60 --script res://dev/maxi_studio.gd -- <ordner/> <was> [platz: Nummer in ORTE]
##   was: lage (Schwalbe von beiden Seiten mit Marken) | antreten | winken | kerze | sprit | kette | kabel | los | aus
const Strecke := preload("res://scripts/jobs/strecke.gd")
var g: Node; var cam: Camera3D; var out := ""; var B := 400; var H := 400; var bogen: Array[Image] = []; var kern: Node3D; var M: Node3D; var bike: Node3D; var f: Node3D
class Welt extends Node3D:
	var sys := {}
class Boden extends Node3D:
	func ground_y(x: float, z: float, _h := INF) -> float: return (Engine.get_main_loop() as SceneTree).root.get_node("Geo").height(x, z)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := OS.get_cmdline_user_args(); out = a[0]; DirAccess.make_dir_recursive_absolute(out); var was: String = a[1]
	g = root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.state = g.new_state(); load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; var w := Welt.new(); root.add_child(w); w.sys = {ground = Boden.new()}; w.add_child(w.sys.ground); g.world = w
	RenderingServer.directional_shadow_atlas_set_size(2048, true); root.msaa_3d = Viewport.MSAA_2X; root.use_taa = false
	var so := DirectionalLight3D.new(); root.add_child(so); so.look_at_from_position(Vector3.ZERO, Vector3(-.75, -.75, .35)); so.light_energy = 1.4; so.shadow_enabled = true; so.directional_shadow_max_distance = 25.0
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.70, .76, .82); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.8, .85, .95); e.ambient_light_energy = .75; e.tonemap_mode = Environment.TONE_MAPPER_ACES; we.environment = e; root.add_child(we)
	cam = Camera3D.new(); cam.near = .05; cam.fov = 34; root.add_child(cam); cam.make_current(); g.camera = cam
	if was == "lage": await _lage(); quit(); return
	await _aufbau(int(a[2]) if a.size() > 2 else 0)
	for t in was.split(","): await call("_" + t)
	quit()
func boden(m: Vector2, r := 45.0) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var n := int(r * 2.0 / 1.5); var y0 := Strecke.hoehe(m)
	for i in n:
		for j in n:
			var q := []; for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]: var p := m + (Vector2(i, j) + k) * 1.5 - Vector2(r, r); q.append(Vector3(p.x, Strecke.hoehe(p), p.y))
			var mi := m + (Vector2(i, j) + Vector2(.5, .5)) * 1.5 - Vector2(r, r); var s: Dictionary = Strecke.naechste(mi, 12.0); var auf: bool = not s.is_empty() and s.dist < float(root.get_node("Geo").map.roads[s.road].w) * .5; st.set_color(Color(.23, .23, .24) if auf else Color(.36, .42, .30))
			for k: int in [0, 1, 2, 0, 2, 3]: st.set_normal(Vector3.UP); st.add_vertex(q[k])
	var mm := MeshInstance3D.new(); mm.mesh = st.commit(); var ma := StandardMaterial3D.new(); ma.vertex_color_use_as_albedo = true; ma.vertex_color_is_srgb = true; ma.roughness = .95; mm.material_override = ma; mm.mesh.set_meta("bunt", true); mm.set_meta("boden", true); root.add_child(mm); mm.create_trimesh_collision(); (mm.get_child(0) as StaticBody3D).collision_layer = 1
var sk: RefCounted          ## ohne Bildschirm: dev/skizze.gd statt Grafikkarte
func schuss(von: Vector3, nach: Vector3, fov := 34.0, name_ := "") -> void:
	if DisplayServer.get_name() == "headless":
		if sk == null: sk = load("res://dev/skizze.gd").new(out + "sk"); sk.farben = {"Freunde": {jacke = "#3f5d4a", kapuze = "#3f5d4a", hose = "#39424f", helm = "#d8cfae", frame = "#7fa7a0", handschuhe = "#2b2723"}}
		sk.bild(self, von, nach, fov); return
	cam.fov = fov; cam.look_at_from_position(von, nach); root.disable_3d = false; await process_frame; await RenderingServer.frame_post_draw; var b := root.get_texture().get_image(); root.disable_3d = true
	b.convert(Image.FORMAT_RGB8); var k := float(H) / b.get_height(); b.resize(int(b.get_width() * k), H, Image.INTERPOLATE_BILINEAR); var x := (b.get_width() - B) / 2; bogen.append(b.get_region(Rect2i(x, 0, B, H)))
	if name_ != "": pass
func speicher(n: String, sp := 5) -> void:
	if sk: var aus := []; OS.execute("bash", [ProjectSettings.globalize_path("res://") + "../tools/skizze.sh", out + "sk", out + n + ".jpg", str(sp), str(B), str(H)], aus, true); print("".join(aus).strip_edges()); sk = null; return
	var z := int(ceil(bogen.size() / float(sp))); var o := Image.create(B * mini(sp, bogen.size()), H * z, false, Image.FORMAT_RGB8); for i in bogen.size(): o.blit_rect(bogen[i], Rect2i(0, 0, B, H), Vector2i(i % sp * B, i / sp * H))
	o.save_jpg(out + n + ".jpg", .86); print("BILD ", out + n + ".jpg ", o.get_size()); bogen.clear()
func _lage() -> void:
	B = 760; H = 540; var c: Dictionary = g.stock_config("schwalbe"); var b: Node3D = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.set_remote(true); b.setup(c); b.global_position = Vector3.ZERO; if b.rider: b.rider.visible = false
	b.st.engine_on = false; b.st.speed = 0.0; b._net_t = Transform3D.IDENTITY
	for i in 20: await process_frame
	var marke := func(p: Vector3, f_: Color) -> void: var m := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = .009; s.height = .018; m.mesh = s; var ma := StandardMaterial3D.new(); ma.albedo_color = f_; ma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; ma.no_depth_test = true; m.material_override = ma; root.add_child(m); m.global_position = p
	for z in range(-8, 9): for y in range(2, 10): if z % 2 == 0 and y % 2 == 0: marke.call(Vector3(0, y * .1, z * .1), Color.RED if y == 4 else (Color.YELLOW if z == 0 else Color.CYAN))
	await schuss(Vector3(2.2, .75, -.1), Vector3(0, .5, 0), 32.0); await schuss(Vector3(-2.2, .75, .1), Vector3(0, .5, .1), 32.0); await schuss(Vector3(1.0, .75, -.45), Vector3(0, .45, -.12), 34.0); await schuss(Vector3(-1.0, .75, .75), Vector3(0, .35, .45), 34.0); speicher("lage", 2)

# ================================================================ Der echte Ablauf
func warte(sek: float) -> void: for i in int(round(sek * 60.0)): await physics_frame; await process_frame
func _aufbau(nr: int) -> void:
	B = 384; H = 400; g.state.bikes = {"s51": g.stock_config("s51")}; g.state.current = "s51"; g.state.owned = {"s51": {}}; var ec: Node = load("res://scripts/career/economy.gd").new(); root.add_child(ec); ec.add_to_group("economy")
	kern = load("res://scripts/life/freunde.gd").new(); kern.auch_im_menue = true; kern.set_process(false); root.add_child(kern); M = kern.leute.maxi; var o := Vector2(M.ORTE[nr][0], M.ORTE[nr][1]); boden(o); root.disable_3d = true
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); await warte(.1)
	var d: Vector2 = M._richtung(nr); var re := Vector2(-d.y, d.x); var p := o - d * 6.0 - re * 1.6; bike.teleport(Vector3(p.x, Strecke.hoehe(p) + .05, p.y), deg_to_rad(M.ORTE[nr][2])); await warte(.6)
	kern.set_process(true); M._setze("steht", {o = nr}); for i in 900: await warte(.017); if is_instance_valid(M.n) and M.figur.g.r: break
	f.absteigen(); await warte(2.6); print("steht, Fuss ", f.zustand, " geladen ", is_instance_valid(M.n)); cam.make_current(); g.camera = cam; f.set_process_unhandled_input(false)
## Blick auf das Moped, von und nach im Moped-Raum
func blick(von: Vector3, nach: Vector3, fov := 34.0) -> void: var x: Transform3D = M.X(); await schuss(x * von, x * nach, fov)
func stell(l: Vector3) -> void: var q: Vector3 = M.X() * l; f.global_position = q; await warte(.25)
func _antreten() -> void:
	await stell(Vector3(2.6, 0, 3.0)); M._k_t = -.05; M._stufe = 0; M._wink = 20.0; M._k_nr = 0
	for t: float in [.35, .30, .28, .14, .30, .75]: await warte(t); await blick(Vector3(-2.9, 1.15, .9), Vector3(-.2, .85, .1), 34.0)
	speicher("antreten", 6); M._k_t = .55; M._k_ton = -1
	for t: float in [.10, .30, .16, .12, .20, .20]: await warte(t); await blick(Vector3(-1.6, .75, 1.5), Vector3(-.28, .42, .2), 32.0)
	speicher("tritt", 6)
func _winken() -> void:
	await stell(Vector3(2.6, 0, 3.0)); M._k_t = -4.0; M._stufe = 0; M._wink = 20.0; await warte(.6); M._k_t = -4.0; M._stufe = 0; M._wink = 0.0
	for t: float in [.35, .4, .4, .4, .6, 1.2]: await warte(t); await blick(Vector3(2.0, 1.35, 2.6), Vector3(-.35, 1.15, .1), 42.0)
	speicher("winken", 6)
func _hilf(art: String, von: Vector3, nach: Vector3, zeiten: Array, fov := 34.0) -> void:
	M._setze("steht", {h = 0}); await stell(Vector3(1.5 if art in ["kerze", "kabel"] else -1.5, 0, 1.6)); M._setze("hilft", {h = kern.netz.ich(), a = art, n = 1}); var u := 0.0
	for i in 400: await warte(.017); if M.hilfe == null or M.hilfe.stufe == "tut": break
	for t: float in zeiten: await warte(t - u); u = t; await blick(von, nach, fov)
	speicher(art, 5); if M.hilfe: print(art, " Haende groesster Abstand ", M.hilfe.gemessen)
func _kerze() -> void: await _hilf("kerze", Vector3(-1.15, 1.45, .75) if zweite else Vector3(.35, 1.75, -1.55), Vector3(.18, .62, -.08), [.9, 1.35, 1.9, 2.5, 3.0, 3.9, 4.8, 5.8, 7.3, 8.9], 38.0)
func _kabel() -> void: await _hilf("kabel", Vector3(.35, 1.75, -1.55), Vector3(.15, .6, -.08), [.2, 1.0, 1.7, 2.5, 3.5, 4.0, 4.6, 5.3, 5.9, 6.3], 34.0)
func _kette() -> void: await _hilf("kette", Vector3(-1.35, .75, -.75), Vector3(-.25, .35, .50), [.4, 1.0, 1.7, 2.4, 3.2, 4.2, 5.0, 5.9, 6.7, 7.4], 36.0)
func _sprit() -> void: await _hilf("sprit", Vector3(1.9, 1.35, 1.9), Vector3(.1, .75, .25), [1.0, 2.2, 3.4, 4.6, 6.0, 7.5, 9.0, 10.5, 12.0, 13.0], 40.0)
func _sprit2() -> void: await _hilf("sprit", Vector3(2.1, 2.5, -2.2), Vector3(-.1, .75, .1), [1.0, 2.2, 3.4, 4.6, 6.0, 7.5, 9.0, 10.5, 12.0, 13.0], 44.0)
## Wie viel Luft hat der Helm (Kugel 14 cm) zu Sitzbank, Kanister und Lenker? Zahlen in mm, kleinster Wert je Teil
func _luft() -> void:
	for a: String in ["kerze", "kabel", "kette", "sprit"]:
		M._setze("steht", {h = 0}); await stell(Vector3(-1.5 if a == "kette" else 1.5, 0, 1.6)); M._setze("hilft", {h = kern.netz.ich(), a = a, n = 1}); await warte(.05); print(a, await _luft_mess())
var ab_ := Vector3.INF; var _drei := {}; var _strahl: Array[Vector3] = []
func _luft_mess() -> String:
	if _strahl.is_empty():
		for i in 90: var y := 1.0 - (i + .5) / 45.0; var ra := sqrt(1.0 - y * y); _strahl.append(Vector3(cos(i * 2.39996) * ra, y, sin(i * 2.39996) * ra))
	var mi := {}; var wo := {}; var hand := 0.0; var lauf := 0
	while lauf < 900:
		lauf += 1; await warte(.05); if M.hilfe == null or M.hilfe.stufe == "weg": break
		var ri: Node3D = M.hilfe.r; if ri == null: continue
		hand = maxf(hand, M.hilfe.gemessen); var sk: Skeleton3D = ri.skel; if ab_ == Vector3.INF: var hm: MeshInstance3D = ri.mesh.get("helm_" + ri.helm_art); ab_ = sk.get_bone_global_rest(sk.find_bone("head")).affine_inverse() * hm.get_aabb().get_center(); print("Helm ", hm.get_aabb().size, " ab Knochen ", ab_)
		var ko: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")) * ab_
		var teile: Array = []; for m: String in ["sitzbank__*", "lenker*", "griff*", "karosserie*", "spiegel*"]: teile.append_array(M.hilfe.moped.find_children(m, "MeshInstance3D", true, false))
		if is_instance_valid(M.hilfe._kan): teile.append(M.hilfe._kan)
		for t: MeshInstance3D in teile:
			if t.mesh == null or not t.is_visible_in_tree(): continue
			var inv := t.global_transform.affine_inverse(); var o := inv * ko; var na := str(t.name); if t.get_aabb().grow(.4).has_point(o) == false: continue
			if not _drei.has(t.mesh): _drei[t.mesh] = t.mesh.generate_triangle_mesh()
			var tm: TriangleMesh = _drei[t.mesh]; if tm == null: continue
			for q: Vector3 in _strahl:
				var h := tm.intersect_ray(o, (inv.basis * q).normalized()); if h.is_empty(): continue
				var d := (t.global_transform * (h.position as Vector3)).distance_to(ko) - .14; if d < float(mi.get(na, 9.0)): mi[na] = d; wo[na] = [M.hilfe._sp_, snappedf(M.hilfe.t, .1), (M.hilfe.moped.global_transform.affine_inverse() * ko).snappedf(.01)]
	var aus := " Hand %d mm" % int(hand * 1000.0)
	for k: String in mi: if float(mi[k]) < .25: aus += "  %s %d @%s" % [k, int(float(mi[k]) * 1000.0), wo[k]]
	return aus
func _los() -> void:
	M._setze("hilft", {h = kern.netz.ich(), a = "kabel", n = 1}); M._hilfe_weg(); await stell(Vector3(1.4, 0, 1.4)); M._setze("steht"); await warte(.3); M._hilfe_weg(); M._setze("an"); var u := 0.0
	for t: float in [1.4, 1.9, 3.0, 3.8, 5.0, 6.0, 6.5, 6.9, 7.4, 8.8]: await warte(t - u); u = t; await blick(Vector3(-3.1, 1.25, 1.5), Vector3(-.2, .85, .15), 36.0)
	speicher("los", 5)
func _fahrt() -> void:
	if M.z.p != "wartet": M._setze("wartet"); await warte(.3)
	M._losfahren(true); M._weg_s = 60.0; for i in 5: await warte(.9); await blick(Vector3(-3.4, 1.4, -2.6), Vector3(0, .75, .1), 36.0)
	speicher("fahrt", 5)
func _aus() -> void:
	if M.z.p != "faehrt": await _fahrt()
	for i in 900: await warte(.017); if M.z.p == "aus" and M.fahrer.steht(): break
	var u := 0.0; for t: float in [.3, 1.9, 2.3, 2.7, 3.2, 4.2, 5.2, 6.4, 7.0, 8.0]: await warte(t - u); u = t; await blick(Vector3(-3.1, 1.3, -1.6), Vector3(-.3, .85, .15), 36.0)
	speicher("aus", 5)
func _haende() -> void:          # wo liegen die Haende beim Antreten?
	await stell(Vector3(2.6, 0, 3.0)); M._k_t = .4; M._stufe = 0; M._wink = 20.0; await warte(.5)
	await blick(Vector3(.9, 1.25, -.35), Vector3(-.08, .9, .1), 34.0); await blick(Vector3(.75, .95, .95), Vector3(-.08, .88, .15), 30.0); await blick(Vector3(-.95, 1.35, -.75), Vector3(-.25, 1.02, -.15), 30.0); await blick(Vector3(-3.3, 1.2, -1.2), Vector3(-.3, .85, .1), 34.0); await blick(Vector3(2.4, 1.2, -2.0), Vector3(-.2, .85, .1), 34.0)
	speicher("haende", 5)
var zweite := false
func _nah(art: String, wer_weg: Array, von: Vector3, nach: Vector3, zeiten: Array, fov := 34.0) -> void:
	for x: Node3D in wer_weg: x.visible = false
	await _hilf(art, von, nach, zeiten, fov); for x: Node3D in wer_weg: x.visible = true
func _kerze2() -> void: await _nah("kerze", [M.figur.r], Vector3(-.75, 1.15, -.05), Vector3(.05, .60, -.08), [.9, 1.35, 1.9, 2.5, 3.0, 3.9, 4.8, 5.8, 7.3, 8.9], 36.0)
func _kabel2() -> void: await _nah("kabel", [M.figur.r], Vector3(-.75, 1.15, -.05), Vector3(.05, .56, -.08), [.2, 1.0, 1.7, 2.5, 3.5, 4.0, 4.6, 5.3, 5.9, 6.3], 36.0)
func _kette2() -> void: await _nah("kette", [M.figur.r], Vector3(-1.05, .75, 1.75), Vector3(-.12, .32, .55), [.4, 1.0, 1.7, 2.4, 2.8, 3.2, 3.6, 4.2, 4.6, 5.4], 34.0)
func _kette3() -> void: await _nah("kette", [M.figur.r, f.gang.r], Vector3(-1.1, .42, .62), Vector3(-.12, .27, .48), [.4, 1.0, 1.7, 2.4, 3.2, 4.2, 5.0, 5.9, 6.7, 7.4], 34.0)
