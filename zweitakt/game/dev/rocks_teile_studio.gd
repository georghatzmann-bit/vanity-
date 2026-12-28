extends SceneTree
## KONTAKTBOGEN DER ROCKS-TEILE: jedes sichtbare Teil aus parts.json mit der Werkstattkamera, 6 Bilder je Zeile. Prueft nebenbei, dass jede Katalog-id etwas zeigt.
##   tools/run.sh 480x320 --script res://dev/rocks_teile_studio.gd -- --ziel=/ordner [--nur=spoiler,felgen] [--plus=platz__aussehen,...] [--name=bogen] [--uhr=14] [--licht] [--breit=320] [--blick=hinten] [--je=6]
const Optik := preload("res://scripts/bike/vierrad_optik.gd")
var a := {}
func _initialize() -> void: _lauf.call_deferred()
func _kasten(p: Vector3, g: Vector3, f: Color, r: float) -> void: var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = g; var s := StandardMaterial3D.new(); s.albedo_color = f; s.roughness = r; b.material = s; m.mesh = b; m.position = p; root.add_child(m)
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); var ev := root.get_node("Events"); var uhr := float(a.get("uhr", "14")); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = "hoch"; g.settings.render_scale = 1.0; g.state = g.new_state(); g.state.hour = uhr; g.state.weather = "klar"; g.in_menu = false
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"]); var s: Node3D = w.sys.sky; s.uhr_an(false); const Y := 100.0
	_kasten(Vector3(0, Y - .1, 0), Vector3(400, .2, 400), Color(.40, .39, .375), .9)
	for i in 9: _kasten(Vector3(-60 + i * 15, Y + 4 + i % 3, -62), Vector3(13, 8 + (i % 3) * 2, 6), Color(.13, .20, .08), 1.0)
	var o := Optik.new(); root.add_child(o); o.setup("rocks", {}); o.position = Vector3(0, Y, 0); o.rotation.y = deg_to_rad(-60.0)
	var cam := Camera3D.new(); cam.far = 6000.0; cam.near = .05; root.add_child(cam); cam.make_current(); g.camera = cam; ev.time_changed.emit(uhr); ev.weather_changed.emit("klar"); s.hour = uhr; s.weather = "klar"; s._sek = 100.0; s._zug = Vector2.ZERO
	var nur := str(a.get("nur", "")).split(",", false); var bilder: Array[Image] = []; var namen: Array[String] = []; var gesehen := {}
	for p: Dictionary in g.catalog.parts:
		if not "rocks" in p.fits or not o.bau.PLAETZE.has(p.slot) or not nur.is_empty() and not p.slot in nur and not p.id in nur: continue
		var v: String = o._variante(p.slot, p.id); if gesehen.has(p.slot + "/" + v): continue
		gesehen[p.slot + "/" + v] = true; var teile := {}; teile[p.slot] = p.id; o.setup("rocks", {parts = teile, kennzeichen = {text = "482 KLM", farbe = "gruen"}})
		for z: String in str(a.get("plus", "")).split(",", false): o.zeige(z.get_slice("__", 0), z.get_slice("__", 1))
		if v != "" and v != str(o.varianten[p.slot]): print("FEHLT ", p.id, " ", v, " -> ", o.varianten[p.slot])
		o.licht(a.has("licht") or p.slot in ["scheinwerfer", "ruecklicht"]); var b: Array = o.blick(str(a.get("blick", p.slot))); var ziel: Vector3 = b[4]; var weg := Vector3(sin(b[0]) * cos(b[1]), sin(b[1]), -cos(b[0]) * cos(b[1])) * float(b[2])
		cam.fov = b[3]; cam.look_at_from_position(o.global_transform * (ziel + weg), o.global_transform * ziel); s._zug = Vector2.ZERO
		for i in (24 if bilder.is_empty() else 5): await process_frame
		await RenderingServer.frame_post_draw; var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); var br := int(a.get("breit", "320")); im.resize(br, br * im.get_height() / im.get_width(), Image.INTERPOLATE_LANCZOS); bilder.append(im); namen.append(p.slot + "=" + v)
		if bilder.size() % 6 == 0: _sichern(bilder)
	_sichern(bilder); print("[Teile] ", bilder.size(), " ", namen); quit()
func _sichern(bilder: Array[Image]) -> void:
	var je := int(a.get("je", "6")); var gr := bilder[0].get_size(); var B := Image.create(gr.x * mini(je, bilder.size()), gr.y * ceili(bilder.size() / float(je)), false, Image.FORMAT_RGB8)
	for i in bilder.size(): B.blit_rect(bilder[i], Rect2i(Vector2i.ZERO, gr), Vector2i(i % je * gr.x, i / je * gr.y))
	B.save_jpg(str(a.get("ziel", "/tmp")) + "/" + str(a.get("name", "bogen")) + ".jpg", .86)
