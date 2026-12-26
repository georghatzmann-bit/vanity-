extends SceneTree
## ZU FUSS ansehen, ohne Stadt: tools/run.sh 960x540 --fixed-fps 60 --script res://dev/zufuss_studio.gd -- <teile,mit,komma> <zielordner/>
## gehen laufen kreis wenden stehen treppe hang ab auf aufheben sturz kreis sprung springen folge hud polizei   (jede Reihe ein Bild mit mehreren Augenblicken nebeneinander)
## Boden, Stufen und Hang sind Kisten in der Ebene 1/2, das Moped ist echt (bike.gd), damit alles laeuft wie im Spiel
var g: Node; var bike: Node3D; var f: Node3D; var cam: Camera3D; var out := ""; var B := 480; var Hh := 540
class Boden extends Node3D:
	func ground_y(_x: float, _z: float, _h := INF) -> float: return 0.0
class Welt extends Node3D:
	var sys := {}
func _initialize() -> void: _run.call_deferred()
func kiste(p: Vector3, s: Vector3, dreh := Basis(), eb := 1, farbe := Color(.30, .30, .295)) -> Node3D:
	var b := StaticBody3D.new(); b.collision_layer = eb; var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = s; c.shape = x; b.add_child(c); var m := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = s; m.mesh = q; var ma := StandardMaterial3D.new(); ma.albedo_color = farbe; ma.roughness = .9; m.material_override = ma; b.add_child(m); root.add_child(b); b.global_transform = Transform3D(dreh, p); return b
func _run() -> void:
	var a := OS.get_cmdline_user_args(); var teile := a[0].split(","); out = a[1] if a.size() > 1 else "/tmp/claude-0/s/774785565310/scratchpad/shots/zufuss/"; DirAccess.make_dir_recursive_absolute(out)
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; var w := Welt.new(); root.add_child(w); w.sys = {ground = Boden.new()}; w.add_child(w.sys.ground); g.world = w; if OS.has_environment("MOPED"): var id := OS.get_environment("MOPED"); g.state.bikes[id] = g.stock_config(id); g.state.current = id
	var e := WorldEnvironment.new(); var en := Environment.new(); var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(.30, .46, .72); pm.sky_horizon_color = Color(.75, .80, .85); pm.ground_horizon_color = Color(.6, .6, .58); pm.ground_bottom_color = Color(.4, .4, .38); sk.sky_material = pm; en.background_mode = Environment.BG_SKY; en.sky = sk; en.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; en.tonemap_mode = Environment.TONE_MAPPER_AGX; e.environment = en; root.add_child(e)
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-42, 40, 0); s.light_energy = 2.2; s.shadow_enabled = true; s.directional_shadow_max_distance = 16; root.add_child(s); kiste(Vector3(0, -.5, 0), Vector3(200, 1, 200)); for i in range(-20, 21): kiste(Vector3(i, .001, 0), Vector3(.02, .004, 40), Basis(), 0, Color(.42, .42, .40)); kiste(Vector3(0, .001, i), Vector3(40, .004, .02), Basis(), 0, Color(.42, .42, .40))
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(Vector3(0, .05, 0), 0.0); f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); cam = Camera3D.new(); root.add_child(cam); cam.make_current(); cam.fov = 30.0; root.disable_3d = true; for i in 50: await physics_frame
	for t in teile: seed(5); print(t); await call("t_" + t)
	quit()
## n Augenblicke im Abstand von takte Schritten, Kamera laeuft mit (von = Versatz im Figurraum, y = Blickhoehe)
func reihe(name_: String, n: int, takte: int, von: Vector3, hoehe := .95, fest := Vector3.INF, fov := 24.0) -> void:
	var bild := Image.create(B * n, Hh, false, Image.FORMAT_RGB8); cam.fov = fov
	for i in n:
		for k in takte: await physics_frame
		await process_frame; var p: Vector3 = (f.gang.ort if f.gang.r and f.zustand in [2, 3, 4] else f.global_position) if fest == Vector3.INF else fest; if f.zustand == 6: p.y = 0.0
		cam.look_at_from_position(p + Basis(Vector3.UP, f.gier if fest == Vector3.INF else 0.0) * von, p + Vector3.UP * hoehe); root.disable_3d = false; await process_frame; await process_frame; await RenderingServer.frame_post_draw; root.disable_3d = true
		var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); var br := int(im.get_height() * float(B) / Hh); im = im.get_region(Rect2i((im.get_width() - br) / 2, 0, br, im.get_height())); im.resize(B, Hh, Image.INTERPOLATE_LANCZOS); bild.blit_rect(im, Rect2i(0, 0, B, Hh), Vector2i(B * i, 0))
	bild.save_png(out + name_ + ".png")
func runter() -> void:
	if f.zustand == f.Z.FAHREN: f.absteigen(); for i in 200: await physics_frame; if f.zustand == f.Z.LAUFEN: break
	for i in 30: await physics_frame
func an(p: Vector3, gi := 0.0) -> void: await runter(); f.gier = gi; f._auf_die_fuesse(p); f.gang.setze(p, gi); for i in 5: await physics_frame
func los(d: Vector2, renn := false, takte := 60) -> void: f.fern = {weg = d, rennen = renn}; for i in takte: await physics_frame
## Ein Doppelschritt in 10 Bildern (reihe braucht 4 Takte je Foto selbst), schmale Bilder
func t_gehen() -> void: B = 260; await an(Vector3(6, 0, 16)); await los(Vector2(0, -1), false, 90); await reihe("gehen_seite", 10, 2, Vector3(5.2, .9, 0)); await reihe("gehen_vorn", 10, 2, Vector3(.6, 1.2, -5)); await reihe("gehen_hinten", 10, 2, Vector3(-1.3, 1.6, 5)); f.fern = {}; B = 480
func t_laufen() -> void: B = 330; await an(Vector3(6, 0, 24)); await los(Vector2(0, -1), true, 110); await reihe("laufen_seite", 10, 0, Vector3(5.2, .9, 0)); await reihe("laufen_vorn", 10, 0, Vector3(.6, 1.2, -5)); await reihe("laufen_hinten", 10, 0, Vector3(-1.3, 1.6, 5)); f.fern = {}; B = 480
func t_stehen() -> void: B = 260; await an(Vector3(6, 0, 3)); await reihe("stehen", 10, 55, Vector3(1.2, 1.2, -4.8)); B = 480
func t_anlaufen() -> void: B = 330; await an(Vector3(6, 0, 12)); for i in 30: await physics_frame; f.fern = {weg = Vector2(0, -1), rennen = true}; await reihe("anlaufen", 12, 2, Vector3(5.2, .9, 0)); await los(Vector2(0, -1), true, 50); f.fern = {}; await reihe("anhalten", 12, 2, Vector3(5.2, .9, 0)); await an(Vector3(6, 0, 12)); f.fern = {weg = Vector2(0, -1)}; await reihe("losgehen", 12, 3, Vector3(5.2, .9, 0)); await los(Vector2(0, -1), false, 50); f.fern = {}; await reihe("stehenbleiben", 12, 3, Vector3(5.2, .9, 0)); B = 480
func t_wenden() -> void: await an(Vector3(6, 0, 3)); f.fern = {weg = Vector2(.35, 1)}; await reihe("wenden", 6, 7, Vector3(3.6, 1.2, 3.6), .95, Vector3(6, 0, 3)); f.fern = {}
func t_kreis() -> void:
	await an(Vector3(6, 0, 3)); var w := 0.0
	for i in 90: w += .045; f.fern = {weg = Vector2(sin(w), cos(w)), rennen = true}; await physics_frame
	var bild := out; for k in 1: await reihe("kurve", 5, 1, Vector3(0, 1.0, -5.2)); f.fern = {}
var _stufen: Array[Node] = []
func t_treppe() -> void:
	if _stufen.is_empty(): for i in 8: _stufen.append(kiste(Vector3(12, .085 * (i + 1) - .5 + .085 * i, 2.0 - i * .30), Vector3(3, 1, .30), Basis(), 2, Color(.45, .44, .42)))
	kiste(Vector3(12, .86, -2.0), Vector3(3, 1, 2.0), Basis(), 2); await an(Vector3(12, 0, 3.2)); await los(Vector2(0, -1), false, 50); await reihe("treppe_hoch", 6, 9, Vector3(5.2, .9, 0)); await los(Vector2(0, 1), false, 90); await reihe("treppe_runter", 6, 9, Vector3(-5.2, .9, 0)); f.fern = {}
func t_hang() -> void: kiste(Vector3(18, .25, 0), Vector3(3, 1, 14), Basis(Vector3.RIGHT, deg_to_rad(14))); await an(Vector3(18, 0.05, 4.4)); await los(Vector2(0, -1), false, 50); await reihe("hang_hoch", 6, 6, Vector3(5.2, .9, 0)); f.fern = {}; await reihe("hang_steht", 2, 40, Vector3(5.2, .9, 0)); await los(Vector2(1, 0), false, 25); f.fern = {}; await reihe("hang_quer", 2, 30, Vector3(1.5, 1.0, -5.2))
func t_ab() -> void:
	f.aufs_moped(); bike.teleport(Vector3(0, .05, 0), 0.0); for i in 50: await physics_frame
	f.absteigen(); await reihe("absteigen", 8, 11, Vector3(-3.4, 1.4, 4.2), .8, Vector3.ZERO, 30.0)
func t_auf() -> void:
	await runter(); await los(Vector2(-1, .6), false, 50); f.fern = {}; f.aufsteigen(); await reihe("aufsteigen", 8, 13, Vector3(-3.4, 1.4, 4.2), .8, Vector3.ZERO, 30.0); for i in 90: await physics_frame
	print("   faehrt wieder: ", f.zustand == 0)
func t_aufheben() -> void:
	await runter(); f.umwerfen(Vector3(2, 0, 0)); for i in 300: await physics_frame; if f.abgestellt: break
	f.aufsteigen(); await reihe("aufheben", 8, 14, Vector3(-3.6, 1.5, 4.2), .7, bike.global_position, 30.0); for i in 120: await physics_frame
	print("   faehrt wieder: ", f.zustand == 0)
func t_sturz() -> void: await an(Vector3(6, 0, 3)); await los(Vector2(0, -1), false, 50); f.stolpern(Vector3(-3, 0, -2)); f.fern = {}; await reihe("stolpern", 8, 22, Vector3(3.6, 1.8, 3.6), .5, INF * Vector3.ONE, 30.0)
func t_sprung() -> void: await an(Vector3(6, 0, 3)); await los(Vector2(0, -1), true, 60); f.global_position.y += .8; f._alt = f.global_position; await reihe("fallen", 6, 6, Vector3(5.2, .9, 0)); f.fern = {}
func t_springen() -> void:
	B = 330; await an(Vector3(6, 0, 3)); f.springen(); await reihe("sprung_stand", 9, 5, Vector3(5.6, .9, 0), 1.2); await an(Vector3(6, 0, 12)); await los(Vector2(0, -1), true, 70); f.springen(); await reihe("sprung_lauf", 9, 4, Vector3(5.6, .9, 0), 1.2); f.fern = {}
	var m := kiste(Vector3(30, .4, 0), Vector3(3, .8, .24), Basis(), 2, Color(.45, .44, .42)); await an(Vector3(30, 0, 7)); f.fern = {weg = Vector2(0, -1), rennen = true}; for i in 200: await physics_frame; if f.global_position.z < 1.5: break
	f.springen(); await reihe("sprung_mauer", 10, 3, Vector3(-5.6, .9, 0), 1.2); f.fern = {}; m.queue_free(); B = 480
func t_folge() -> void:
	var rig: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(bike); f.aufs_moped(); bike.teleport(Vector3(0, .05, 0), 0.0); for i in 60: await physics_frame
	f.absteigen(); for k: Array in [["kamera_ab", 40], ["kamera_steht", 90]]: await foto(k[0], k[1])
	f.fern = {weg = Vector2(-.6, -1)}; await foto("kamera_geht", 90); f.fern = {weg = Vector2(.3, -1), rennen = true}; await foto("kamera_rennt", 90); f.fern = {}; rig._zf._wechsel(rig); f.zum_moped(); rig._zf._yaw = -1.3; rig._zf._nick = .5; rig._zf._neu = false; await foto("kamera_augen", 40); rig._zf._wechsel(rig); f.aufsteigen(); await foto("kamera_auf", 75); await foto("kamera_faehrt", 60)
func foto(n: String, takte: int) -> void:
	for i in takte: await physics_frame
	root.disable_3d = false; await process_frame; await process_frame; await RenderingServer.frame_post_draw; root.disable_3d = true; root.get_texture().get_image().save_png(out + n + ".png")
func t_hud() -> void:
	var eco: Node = load("res://scripts/career/economy.gd").new(); root.add_child(eco); var ui: Node = load("res://scripts/ui/ui.gd").new(); root.add_child(ui); ui.start_game(); var rig: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(bike); f.aufs_moped(); bike.teleport(Vector3(0, .05, 0), 0.0); await foto("hud_absteigen", 130)
	f.absteigen(); f.fern = {}; for i in 90: await physics_frame
	rig._zf._yaw = -.9; rig._zf._hand = 99.0; await foto("hud_schild", 60); f.fern = {weg = Vector2(-1, -.4)}; await foto("hud_weg", 200); f.fern = {}; ui.open_phone(); await foto("hud_handy", 60)
## Kontrolle: auf dem Moped, abgestiegen, weggelaufen (Strassen aus der Karte, Boden flach)
func t_polizei() -> void:
	var rig: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(bike); var ui: Node = load("res://scripts/ui/ui.gd").new(); root.add_child(ui); ui.start_game(); g.settings.polizei = "locker"
	kiste(Vector3(0, -.5, 804), Vector3(500, 1, 500)); var pol: Node = load("res://scripts/life/police.gd").new(); g.world.add_child(pol); pol.setup(g.world); f.aufs_moped(); bike.teleport(Vector3(0, .05, 804), 2.95); for i in 60: await physics_frame
	var n: RefCounted = pol.netz; var v := -bike.global_basis.z; var q := Vector2(0, 804); var lw: Dictionary = n.lage(q, Vector2(v.x, v.z).normalized(), true, 20.0); var ids := PackedInt64Array([lw.a, lw.b]); ids.append_array(n.geradeaus(lw.a, lw.b, 160.0, true)); var l: RefCounted = n.linie(ids, true); var b := 0
	for i in l.n(): if l.p[i].distance_to(q) < l.p[b].distance_to(q): b = i
	var c: Node3D = pol.wagen[0]; c.parken = false; c.halt_bei = Vector2.INF; c.fern = false; c.collision_layer = 8; c.setze(l, maxf(3.0, b - 18.0)); c.v = 6.0; c.set_meta("auftrag", "streife"); pol.akte.assign([{id = "wheelie", text = "Wheelie", schwere = 2, wert = 30.0, sicht = 60.0}]); pol._anhalten(c)
	for i in 1500: await physics_frame; if pol.phase == 4: break
	print("   Phase ", pol.phase, " Wagen ", c.mitte().distance_to(q)); for i in 60: await physics_frame
	await foto("pol_kontrolle", 1); f.absteigen() if not pol.zuf.steig_ab(bike) else null; for i in 150: await physics_frame; if f.zustand == f.Z.LAUFEN: break
	var h := f.global_position; await foto("pol_steht_hud", 30); rig.set_process(false); rig.process_mode = Node.PROCESS_MODE_DISABLED
	cam.fov = 38.0; cam.look_at_from_position(h + Vector3(-5.0, 2.2, -5.0), h + Vector3(0, .8, 0)); cam.make_current(); await foto("pol_steht", 60)
	f.fern = {weg = Vector2(h.x - bike.global_position.x, h.z - bike.global_position.z).normalized(), rennen = true}; for i in 200: await physics_frame; if pol.phase == 2: break
	for i in 50: await physics_frame
	h = f.global_position; cam.look_at_from_position(h + (h - bike.global_position).normalized() * 6.0 + Vector3.UP * 2.0, h + Vector3(0, .9, 0)); await foto("pol_rennt", 1); f.fern = {}; print("   Phase ", pol.phase); pol.queue_free(); rig.queue_free(); ui.queue_free()
