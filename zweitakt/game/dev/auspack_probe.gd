extends SceneTree
## PAKET, AUSPACKEN, ANBAUEN, PFLEGE ansehen, ohne Stadt: der ruhige Raum aus raum3d.gd, echtes Moped, echter Fahrer.
## ZT_TIMEOUT=580 tools/run.sh 960x540 --fixed-fps 30 --script res://dev/auspack_studio.gd -- <pose|film> <moped> <art:slot,art:slot> <ordner/> [bilder je Reihe] [--ab=s --bis=s] [--kam=film|s|v|o|h|n]
## film: laeuft den Auftrag ab und legt n Augenblicke nebeneinander. art = auspacken | anbauen | beides | pflege (dann slot = Punkt)
const SP := 4
var g: Node; var out := ""; var raum: Node3D; var B := 480; var H := 400; var cam: Camera3D
func _initialize() -> void: _run.call_deferred()
func _opt(n: String, sonst: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return a.split("=")[1]
	return sonst
func _run() -> void:
	var a := OS.get_cmdline_user_args(); out = a[3]; DirAccess.make_dir_recursive_absolute(out)
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.preset = _opt("guete", "mittel"); g.settings.stufe_auto = false; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = true
	root.msaa_3d = Viewport.MSAA_2X; root.use_taa = false; RenderingServer.directional_shadow_atlas_set_size(1024, true); root.disable_3d = true
	raum = load("res://scripts/ui/raum3d.gd").new(); var e := Control.new(); e.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(e); raum.auf(e, "studio"); g.state.bikes = {a[1]: g.stock_config(a[1])}; g.state.current = a[1]; raum.hinten = false; raum.moped(a[1], g.config())
	for i in 4000:
		await process_frame; OS.delay_msec(4); if raum.visual and raum._soll.is_empty(): break
	for i in 12: await process_frame
	cam = Camera3D.new(); root.add_child(cam); cam.near = .03; cam.environment = raum.schau.cam.environment
	if a[0] == "pose": await _pose()
	else: for t in a[2].split(","): await _film(a[1], t.split(":")[0], t.split(":")[1], int(a[4]) if a.size() > 4 and a[4].is_valid_int() else 8)
	quit()
func bild(l: Array) -> void:          ## l = [Image, Spalte]: ein Foto mit der jetzigen Kamera
	root.disable_3d = false; print("a ", Time.get_ticks_msec()); await process_frame; print("b ", Time.get_ticks_msec()); await process_frame; print("c ", Time.get_ticks_msec()); await RenderingServer.frame_post_draw; print("d ", Time.get_ticks_msec()); root.disable_3d = true
	var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); var br := int(im.get_height() * float(B) / H); im = im.get_region(Rect2i((im.get_width() - br) / 2, 0, br, im.get_height())); im.resize(B, H, Image.INTERPOLATE_LANCZOS); l[0].blit_rect(im, Rect2i(0, 0, B, H), Vector2i(B * (int(l[1]) % SP), H * (int(l[1]) / SP)))
func _pose() -> void:
	var r: Node3D = load("res://scripts/bike/rider.gd").new(); raum.add_child(r); r.setup("fahrer", null); r.helm("ohne"); r.set_process(false); var G: GDScript = load("res://scripts/bike/werk_gang.gd"); var ga: RefCounted = G.new(); var o: Vector3 = raum._halter.global_position; ga.boden_y = o.y; ga.an(r, o + Vector3(-.72, 0, .1), -PI / 2); ga.setze(o + Vector3(-.72, 0, .1), -PI / 2)
	var im := Image.create(B * SP, H * 2, false, Image.FORMAT_RGB8); cam.make_current(); raum.schau.cam.current = false; raum.set_process(false); cam.fov = 34.0
	for i in 8:
		ga.knie = 1.0; ga.tief = 0.0 if i < 5 else 1.0
		for k in 8:
			if i >= 4: var t := o + Vector3(-.12, .34, .1); var f := Vector3(1, -.4, 0); for s: String in ["l", "r"]: ga.greif[s] = {x = G.griff(s, t + Vector3(0, 0, -.09 if s == "l" else .09), f, Vector3(0, 0, 1 if s == "l" else -1)), k = 1.0, f = "umarmung", pol = Vector3(-.3 if s == "l" else .3, -.7, .4)}
			ga.bild(1.0 / 30.0); r._schreiben()
		print(i, " kk ", ga.kk, " fehler ", ga.fehler, " lehn ", ga.lehn, " becken ", r.P[0])
		var p := o + Vector3(-.6, .55, .1); cam.look_at_from_position(p + (Vector3(.2, .25, 2.6) if i % 2 == 0 or i < 4 else Vector3(-1.6, .5, -2.0)), p); await bild([im, i])
	im.save_png(out + "pose.png")
func _film(id: String, art: String, slot: String, n: int) -> void:
	var S: GDScript = load("res://scripts/ui/schraub_szene.gd"); var s: Node3D = S.new(); var auf := {art = art, slot = slot, punkt = slot}; if _opt("hinten", "") != "": auf.hinten = true
	var ende := [false]; s.fertig.connect(func(ok: bool) -> void: ende[0] = true; print("fertig ", ok)); s.start(raum, id, auf); s.set_process(false); var d: float = s.dauer(); var ab := float(_opt("ab", "0")); var bis := float(_opt("bis", str(d))); var im := Image.create(B * clampi(n, 1, SP), H * maxi(1, ceili(float(n) / SP)), false, Image.FORMAT_RGB8); var i := 0; var t := 0.0; var dt := 1.0 / 30.0; var schlimm := 0.0; var wo := ""
	print("%s %s %s: %.1f s" % [id, art, slot, d]); var kam := _opt("kam", "film")
	while not ende[0] and t < 60.0:
		s.takt(dt); t += dt; if ende[0]: break
		var f: float = s.fehler(); if f > schlimm: schlimm = f; wo = "%.2f s %s" % [t, s.schritt()]
		if i < n and t >= ab + (bis - ab) * (i + .5) / n:
			var c: Camera3D = s.kam
			if kam != "film": var z: Vector3 = s.blickziel(); var w: Vector3 = {s = Vector3(0, .35, 2.4), v = Vector3(-1.9, .7, -1.7), o = Vector3(-.5, 2.2, .6), h = Vector3(-2.4, .6, 0), n = Vector3(-.75, .5, -.55)}[kam]; w.x *= -s.seite(); cam.look_at_from_position(z + w, z); cam.fov = 38.0; c = cam
			c.make_current(); _weg(s); await bild([im, i]); i += 1; print("  Bild %d  t=%.2f  %s" % [i, t, s.schritt()])
	print("groesster Abstand Hand zum Ziel %.1f mm bei %s, Dauer %.2f s" % [schlimm * 1000.0, wo, t]); if n > 0: im.save_png(out + "%s_%s_%s%s.png" % [id, art, slot, "" if kam == "film" else "_" + kam])

func _weg(s: Node3D) -> void:
	match _opt("weg", ""):
		"alles": s.visible = false; for d in s.dinge: d.k.visible = false
		"figur": s.r.visible = false
		"dinge": for d in s.dinge: d.k.visible = false
		"wagen": if s.wagen: s.wagen.visible = false
	print("kinder ", s.get_child_count(), " kam ", s.kam.global_transform, " fov ", s.kam.fov, " knoten ", s.r.global_transform.origin)
