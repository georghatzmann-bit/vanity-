extends SceneTree
## FABIAN MIT LEINE ansehen, ohne Stadt: echter Kern (life/freunde.gd), echter Ablauf (life/freund_fabian.gd), Gelaende nur als graue Flaeche aus den Kartenhoehen.
## ZT_TIMEOUT=200 tools/run.sh 960x540 --fixed-fps 60 --script res://dev/fabian_studio.gd -- <ordner/> <was>
##   was (mehrere mit Komma): leine (gehen, schnuppern, Hand nah) | kraul (Spieler streichelt) | angst (ducken, verstecken, losreissen) | heim (in der Ecke, beruhigen, zurueckbringen, Wiedersehen)
const Strecke := preload("res://scripts/jobs/strecke.gd")
var g: Node; var cam: Camera3D; var out := ""; var B := 400; var H := 400; var bogen: Array[Image] = []; var kern: Node3D; var M: Node3D; var bike: Node3D; var f: Node3D
class Welt extends Node3D:
	var sys := {}
class Boden extends Node3D:
	func _init() -> void: add_to_group("leben")
	var netz: Object = self
	var boden: Object = self
	func ground_y(x: float, z: float, _h := INF) -> float: return get_tree().root.get_node("Geo").height(x, z)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := OS.get_cmdline_user_args(); out = a[0]; DirAccess.make_dir_recursive_absolute(out); var was: String = a[1]
	g = root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.state = g.new_state(); load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; var w := Welt.new(); root.add_child(w); w.sys = {ground = Boden.new()}; w.add_child(w.sys.ground); g.world = w
	RenderingServer.directional_shadow_atlas_set_size(1024, true); root.msaa_3d = Viewport.MSAA_2X; root.use_taa = false
	var so := DirectionalLight3D.new(); root.add_child(so); so.look_at_from_position(Vector3.ZERO, Vector3(-.75, -.75, .35)); so.light_energy = 1.4; so.shadow_enabled = true; so.directional_shadow_max_distance = 25.0
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.70, .76, .82); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.8, .85, .95); e.ambient_light_energy = .75; e.tonemap_mode = Environment.TONE_MAPPER_ACES; we.environment = e; root.add_child(we)
	cam = Camera3D.new(); cam.near = .05; cam.fov = 34; root.add_child(cam); cam.make_current(); g.camera = cam
	await _auf(); for q: String in was.split(","): print("== ", q); await _vorher(); await call("_" + q, a)
	quit()
func boden(m: Vector2, r := 45.0) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var n := int(r * 2.0 / 1.5); var y0 := Strecke.hoehe(m)
	for i in n:
		for j in n:
			var q := []; for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]: var p := m + (Vector2(i, j) + k) * 1.5 - Vector2(r, r); q.append(Vector3(p.x, Strecke.hoehe(p), p.y))
			var mi := m + (Vector2(i, j) + Vector2(.5, .5)) * 1.5 - Vector2(r, r); var s: Dictionary = Strecke.naechste(mi, 12.0); var auf: bool = not s.is_empty() and s.dist < float(root.get_node("Geo").map.roads[s.road].w) * .5; st.set_color(Color(.23, .23, .24) if auf else Color(.36, .42, .30))
			for k: int in [0, 1, 2, 0, 2, 3]: st.set_normal(Vector3.UP); st.add_vertex(q[k])
	var mm := MeshInstance3D.new(); mm.mesh = st.commit(); var ma := StandardMaterial3D.new(); ma.vertex_color_use_as_albedo = true; ma.vertex_color_is_srgb = true; ma.roughness = .95; mm.material_override = ma; root.add_child(mm); mm.create_trimesh_collision(); (mm.get_child(0) as StaticBody3D).collision_layer = 1
func schuss(von: Vector3, nach: Vector3, fov := 34.0, name_ := "") -> void:
	if DisplayServer.get_name() == "headless": bogen.append(Image.create(B, H, false, Image.FORMAT_RGB8)); await process_frame; return
	cam.fov = fov; cam.look_at_from_position(von, nach); root.disable_3d = false; await process_frame; await RenderingServer.frame_post_draw; var b := root.get_texture().get_image(); root.disable_3d = true
	b.convert(Image.FORMAT_RGB8); var k := float(H) / b.get_height(); b.resize(int(b.get_width() * k), H, Image.INTERPOLATE_BILINEAR); var x := (b.get_width() - B) / 2; bogen.append(b.get_region(Rect2i(x, 0, B, H)))
	if name_ != "": pass
func speicher(n: String, sp := 5) -> void:
	var z := int(ceil(bogen.size() / float(sp))); var o := Image.create(B * mini(sp, bogen.size()), H * z, false, Image.FORMAT_RGB8); for i in bogen.size(): o.blit_rect(bogen[i], Rect2i(0, 0, B, H), Vector2i(i % sp * B, i / sp * H))
	o.save_jpg(out + n + ".jpg", .86); print("BILD ", out + n + ".jpg ", o.get_size()); bogen.clear()
var fab: Node3D
func takte(n: int) -> void: for i in n: await process_frame
func bis(sek: float, c: Callable) -> bool:
	for i in int(sek * 60):
		await process_frame; if c.call(): return true
	return false
func hoch(p: Vector2, h := .0) -> Vector3: return Vector3(p.x, Strecke.hoehe(p) + h, p.y)
func hp() -> Vector2: return Vector2(fab.hund.global_position.x, fab.hund.global_position.z)
func stell(p: Vector2, gier := NAN) -> void: f.global_position = hoch(p, .03); f.velocity = Vector3.ZERO; f.fern = {}; if not is_nan(gier): f.gier = gier
func _auf() -> void:
	root.disable_3d = true; kern = load("res://scripts/life/freunde.gd").new(); kern.auch_im_menue = true; g.state.hour = 13.0; g.state.money = 100
	var m := Vector2(-86, 824); boden(m, 40.0); bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(hoch(Vector2(-60, 836), .05), 0.0)
	f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); await takte(50); f.absteigen(); await bis(3, func() -> bool: return g.zu_fuss()); root.add_child(kern);
	fab = kern.leute.fabian; await bis(3, func() -> bool: return fab._wege_da()); fab.s = fab.wege.naechste(m) - 6.0; stell(fab.wege.punkt(fab.s + 30.0)); await bis(2, func() -> bool: return fab.lage == "runde"); await takte(120); fab._eigen_tag = kern.tag(); fab._bis_halt = 900.0; print("bereit ", fab.lage, " ", fab.figur != null, " ", g.zu_fuss())
func _vorher() -> void: fab._setz("runde"); fab._schreck = 0.0; fab._ruhe = 0.0; fab.s = fab.wege.naechste(Vector2(-86, 824)) - 6.0; fab._bis_halt = 900.0; stell(fab.wege.punkt(fab.s + 30.0)); await takte(140)
func seite(weit: float, h: float, vorn := 0.0) -> Vector3: var a: Vector3 = fab.figur.global_position; var b := Basis(Vector3.UP, fab.figur.gier); return a + b * Vector3(weit, h, -vorn)
func _leine(_a: Array) -> void:
	for i in 8: await takte(7); await schuss(seite(3.4, 1.15, .5), seite(0, .75, .5), 36.0)
	await schuss(seite(1.2, 1.25, -.9), seite(.3, .85, .4), 40.0); await schuss(seite(0.4, 1.5, 3.8), seite(.2, .8, .3), 30.0)
	fab._bis_halt = 0.0; await takte(100); await schuss(seite(3.2, 1.2, 1.2), seite(0, .7, .6), 36.0); await takte(50); await schuss(seite(-2.4, 1.3, 2.2), seite(.2, .7, .6), 36.0); speicher("leine", 4)
func _ich_seite(w: float, h: float, vorn := 0.0) -> Vector3: return f.global_position + Basis(Vector3.UP, f.gier) * Vector3(w, h, -vorn)
func _kraul(_a: Array) -> void:
	stell(hp() + Vector2(1.3, .9), 0.0); await takte(20); kern.wunsch("fabian", "kraul"); print(fab.lage)
	for i in 6: await takte(26); await schuss(_ich_seite(-2.3, 1.0, .9), _ich_seite(0, .65, .4), 36.0)
	await schuss(_ich_seite(1.1, .95, 1.2), _ich_seite(.1, .62, .5), 34.0); await schuss(_ich_seite(-1.0, 1.1, 1.0), _ich_seite(.1, .60, .5), 34.0); await takte(20); await schuss(_ich_seite(.7, 1.3, .2), _ich_seite(.1, .55, .6), 34.0); await schuss(_ich_seite(-.2, 1.1, 3.0), _ich_seite(0, .6, .2), 34.0)
	await bis(8, func() -> bool: return fab.lage == "runde"); await takte(24); await schuss(_ich_seite(2.5, 1.0, .5), _ich_seite(0, .8, .4), 40.0); await takte(50); await schuss(_ich_seite(3.0, 1.2, .5), _ich_seite(0, .8, .4), 40.0); speicher("kraul", 4)
func _angst(_a: Array) -> void:
	kern.melde_knall(fab.hund.global_position + Vector3(60, 0, 0), .55, "mert"); await takte(40); await schuss(seite(3.2, 1.2, .6), seite(0, .7, .5), 36.0); print(fab.lage); await bis(15, func() -> bool: return fab.lage == "runde"); await takte(60)
	kern.melde_knall(fab.hund.global_position + Vector3(55, 0, 0), 1.0, "mert"); print(fab.lage); await takte(30); await schuss(seite(3.2, 1.2, .2), seite(0, .7, .0), 36.0); await takte(60); await schuss(seite(3.2, 1.2, .2), seite(0, .7, 0), 36.0); await bis(20, func() -> bool: return fab.lage == "runde"); await takte(60)
	kern.melde_knall(fab.hund.global_position + Vector3(9, 0, 0), 1.0, "mert"); print(fab.lage)
	for i in 5: await takte(12); var z: Vector3 = (fab.hund.global_position + fab.figur.global_position) * .5; await schuss(z + Vector3(4.0 + i, 1.8, 1.0), z + Vector3.UP * .6, 42.0)
	speicher("angst", 4)
func _heim(_a: Array) -> void:
	var e: Vector2 = fab.wege.bei(Vector2(-88, 832)); fab.hp = hp(); fab._setz("weg", "rennt", 0, e); await bis(20, func() -> bool: return fab.h == "sitzt"); await takte(30); stell(hp() + Vector2(1.2, .8)); await takte(20); await schuss(_ich_seite(2.6, 1.2, .6), Vector3(hp().x, f.global_position.y + .6, hp().y), 40.0); kern.wunsch("fabian", "hocke"); await takte(170); await schuss(_ich_seite(2.4, 1.0, .5), _ich_seite(0, .6, .4), 36.0)
	await bis(9, func() -> bool: return fab.h == "folgt"); await takte(70); await schuss(_ich_seite(-2.8, 1.2, .5), _ich_seite(-.1, .75, .2), 38.0); print(fab.h); var w: PackedVector2Array = fab.wege.pfad(Vector2(f.global_position.x, f.global_position.z), Vector2(fab.figur.global_position.x, fab.figur.global_position.z)); print("noch ", fab.Wege.laenge(w), " m"); var i := 1; var n := 0
	while i < w.size() and fab.lage == "weg" and n < 2400:
		n += 1; var p := Vector2(f.global_position.x, f.global_position.z); if p.distance_to(w[i]) < .4: i += 1; continue
		f.fern = {weg = (w[i] - p).normalized()}; await process_frame; if n in [60, 75, 90, 105]: await schuss(_ich_seite(-2.8, 1.2, .5), _ich_seite(-.1, .75, .2), 38.0)
	f.fern = {}; print(fab.lage)
	for k in 5: await takte(45); await schuss(seite(3.0, 1.2, .8), seite(0, .6, .4), 38.0)
	speicher("heim", 4)
