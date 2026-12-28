extends "res://dev/test_sozius.gd"
## Zu zweit auf dem Moped, richtig gerechnet (kein Test, nur Bilder):  ZT_TIMEOUT=900 tools/run.sh 960x640 --fixed-fps 60 --script res://dev/sozius_studio.gd -- --moped=s51,ninja [--bilder=vorn34,seite,heck34,kurve,wheelie,auf1,auf2] --out=/pfad/x.jpg [--spalten=3]
const Fs := preload("res://dev/fahrer_studio.gd")
const BLICK := {vorn34 = [Vector3(-2.3, 1.35, -2.5), Vector3(0, .82, .12), 34.0], seite = [Vector3(3.6, 1.05, .15), Vector3(0, .80, .15), 34.0], links = [Vector3(-3.6, 1.05, .15), Vector3(0, .80, .15), 34.0], heck34 = [Vector3(1.9, 1.5, 2.6), Vector3(0, .85, .1), 34.0], nah = [Vector3(-1.35, 1.35, -.9), Vector3(0, 1.10, .15), 40.0]}
var bl: Array[Image] = []; var cam: Camera3D
func _run() -> void:
	await process_frame
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); g.fluechtig = true; g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; load("res://scripts/core/input_setup.gd").setup(); Pa = load("res://scripts/net/paket.gd"); root.msaa_3d = Viewport.MSAA_4X
	w = Welt.new(); root.add_child(w); var bu := Buehne.new(); w.add_child(bu); bu.baue(true); w.sys = bu.sys; g.world = w; var fs: Object = Fs.new(); fs._licht(w)
	cam = Camera3D.new(); cam.near = .03; w.add_child(cam)
	for m: String in str(a.get("moped", "s51")).split(","):
		RenderingServer.render_loop_enabled = false; await runde(m, "s51", 40.0); fs._schlicht(bike.visual); fs._schlicht(bike.fx); fr.n.visual.hide(); cam.make_current(); so.sitze[2] = {f = 1, p = 2, s = -1.0, t = 0.0}; await takt(50)
		for b: String in str(a.get("bilder", "vorn34,seite,heck34")).split(","):
			if b.begins_with("auf"): so._streiche(2); await takt(5); so.sitze[2] = {f = 1, p = 1, s = -1.0, t = 0.0}; await takt(int(b.trim_prefix("auf"))); await _bild("heck34"); so.sitze[2].p = 2; await takt(110)
			elif b == "kurve": bike.drive = {gas = 1.0}; await takt(240); bike.drive = {gas = .5, lenk = 1.0}; await takt(70); await _bild("vorn34"); bike.drive = {bremse = 1.0}; await takt(300); bike.drive = {}
			elif b == "wheelie": bike.drive = {gas = 1.0}; await takt(60); for i in 200: bike.drive = {gas = 1.0, hinten = 1.0 if bike.st.pitch < .5 else 0.0, kupplung = 1.0 if i < 24 else 0.0}; await takt(1); if bike.st.pitch > .42: break
			if b == "wheelie": await _bild("links"); bike.drive = {bremse = 1.0}; await takt(300); bike.drive = {}
			elif BLICK.has(b): await _bild(b)
	var sp := int(a.get("spalten", "3")); var B := bl[0].get_width(); var H := bl[0].get_height(); var bo := Image.create(B * mini(sp, bl.size()), H * ceili(bl.size() / float(sp)), false, Image.FORMAT_RGB8); for j in bl.size(): bo.blit_rect(bl[j], Rect2i(0, 0, B, H), Vector2i((j % sp) * B, (j / sp) * H))
	bo.save_jpg(str(a.get("out", "/tmp/sozius.jpg")), .9); print("BILD ", a.get("out", "")); fs.free(); quit()
func _bild(k: String) -> void:
	var x: Transform3D = so._h[2].auf_ab.lage_m if so._h.has(2) else bike.global_transform; var v := -x.basis.z; var b := Basis(Vector3.UP, atan2(-v.x, -v.z)); cam.fov = BLICK[k][2]; cam.global_position = x.origin + b * (BLICK[k][0] as Vector3); cam.look_at(x.origin + b * (BLICK[k][1] as Vector3)); cam.reset_physics_interpolation(); cam.make_current(); await process_frame
	x = so._h[2].auf_ab.lage_m if so._h.has(2) else x; cam.global_position = x.origin + b * (BLICK[k][0] as Vector3); cam.look_at(x.origin + b * (BLICK[k][1] as Vector3)); for i in 2: RenderingServer.force_draw()
	var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); bl.append(im)
