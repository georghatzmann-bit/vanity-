extends SceneTree
## NAJIB, SCHWARZMARKT und BOELLER in der echten Umgebung ansehen, ohne das ganze Spiel zu laden.
##   ZT_TIMEOUT=280 tools/run.sh 960x540 --fixed-fps 60 --script res://dev/markt_studio.gd -- --shots=/pfad/shots.json --ziel=/ordner
##     [--teile=sky,ground,buildings,nature,props,fx] [--lm=3613,3614] [--markt] [--preset=mittel]
## shots.json = [{"out":"name", "cam":[x,"g+1.6",z], "look":[x,"g+1",z], "hour":23, "fov":65, "warte":16, "tu":"lehnen"}]     g = Gelaendehoehe
##   Knall als Bogen: {"out":"knall", "knall":[Stufe,x,z], "nach":[1,3,6,...] Bilder nach dem Knall, "spalten":4, "breit":480, ...}
func _initialize() -> void: _run.call_deferred()
var a := {}; var game: Node; var geo: Node; var ev: Node; var w: Node3D; var cam: Camera3D; var kern: Node3D
var _sh := []
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); geo = root.get_node("Geo"); ev = root.get_node("Events"); game.fluechtig = true; game.settings = game.default_settings(); game.settings.stufe_auto = false; game.settings.preset = a.get("preset", "mittel"); game.state = game.new_state(); game.in_menu = false
	load("res://scripts/core/input_setup.gd").setup(); root.disable_3d = true; w = load("res://scripts/world/world.gd").new(); root.add_child(w); game.world = w
	cam = Camera3D.new(); cam.near = .05; cam.far = 1500.0; root.add_child(cam); cam.make_current(); game.camera = cam; var shots: Array = JSON.parse_string(FileAccess.get_file_as_string(a.shots)); if shots[0].has("args"): a.merge(shots.pop_front().args, true)
	# Haut mit Streulicht zuerst ganz allein zeichnen: Dafuer schaltet Godot 4.7.2 eine Shader-Gruppe nach. Kommt das mitten im Uebersetzen vieler Shader, blockiert es sich (vier Kerne)
	var pr := MeshInstance3D.new(); var sm := StandardMaterial3D.new(); sm.subsurf_scatter_enabled = true; sm.subsurf_scatter_strength = .2; pr.mesh = BoxMesh.new(); pr.material_override = sm; root.add_child(pr); pr.position = Vector3(0, 0, -3); root.disable_3d = false; for i in 6: await process_frame
	await _gemalt(); root.disable_3d = true; pr.queue_free()
	for f: String in ResourceLoader.list_directory("res://assets/models/figuren/"): if f.ends_with(".gdshader"): _sh.append(load("res://assets/models/figuren/" + f)); await process_frame
	_blick(shots[0])
	await w.build(Array(str(a.get("teile", "sky,ground,buildings,nature,fx")).split(","))); _mem("Welt")
	var lm: Node3D = load("res://scripts/world/landmarks.gd").new(); w.add_child(lm); lm._materialien(); w.sys["landmarks"] = lm; for m: Dictionary in lm.TABELLE: if str(m.modell) in str(a.get("lm", "")).split(","): ResourceLoader.load_threaded_request(lm.DIR + str(m.modell) + ".glb"); lm._setzen(m)
	lm._stufe("hoch"); ev.time_changed.connect(lm._zeit); _mem("Wahrzeichen")
	if a.has("markt"):
		kern = load("res://scripts/life/freunde.gd").new(); kern.auch_im_menue = true; w.add_child(kern); await process_frame
		for n: String in kern.leute.keys():                                    # nur Najib: jeder weitere Freund kostet im Software-Treiber ueber 1 GB Shader
			if n != "najib": kern.leute[n].free(); kern.leute.erase(n)
		await _spieler()
	for s: Dictionary in shots:
		var h := float(s.get("hour", 15)); game.state.hour = h; ev.time_changed.emit(h); _blick(s)
		if s.has("tu") and kern: kern.leute.najib.zeig(str(s.tu))
		if s.has("knall"): await _knall(s); continue
		if s.has("kauf"): await _kauf(s); continue
		if _ui and _ui.oberster(): _ui.schliesse_alle(); for i in 20: await process_frame
		if s.has("hud"):                                                      # die kleine Zeile mit den Boellern im echten HUD-Massstab
			var bo: Node3D = load("res://scripts/shop/boeller.gd").hole(); bo.geben(3, 1); bo.geben(1, 6); root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS; root.content_scale_size = Vector2i(1920, 1080)
			var cl := CanvasLayer.new(); root.add_child(cl); var an: Control = load("res://scripts/shop/boeller_anzeige.gd").new(); an.b = bo; cl.add_child(an)
		for i in int(s.get("warte", 16)): await process_frame
		root.disable_3d = false; for i in 6: await process_frame
		await _gemalt(); _bild("%s/%s.jpg" % [a.ziel, s.out], .9); root.disable_3d = true; print("BILD ", s.out); _mem(s.out)
	quit()
## Ein unsichtbares Moped als Spieler neben dem Platz: ohne Spieler laedt der Kern keinen Freund
func _spieler() -> void:
	var P: GDScript = load("res://scripts/shop/schwarzmarkt.gd"); var q: Vector2 = P.welt(Vector2(-7.05, -3.4)); w.sys.ground.ensure_collision(Vector3(q.x, 55, q.y), 40.0); game.state.hour = 23.0; ev.time_changed.emit(23.0)
	var b := Node3D.new(); root.add_child(b); b.global_position = Vector3(q.x, 55.2, q.y); game.player = b; game.camera = cam; cam.make_current()
	for i in 600:
		await process_frame; if kern.leute.najib.figur != null and kern.leute.najib.figur.r != null: break
	b.global_position = Vector3(q.x, 55.2, q.y); for i in 30: await process_frame
	if a.has("stufen"): await _stufen()
	if a.has("zaehl"): _zaehl(root, "alles"); for c: Node in w.get_children() + kern.leute.najib.get_children(): _zaehl(c, "  " + c.name)
	print("Najib da: ", kern.leute.najib.figur != null, " ", kern.leute.najib.ort())
## Wie viele verschiedene Shader haengen an diesem Zweig? Der Software-Treiber uebersetzt jeden in vielen Fassungen
func _zaehl(k: Node, was: String) -> void:
	var sh := {}; var fl := 0; var l: Array[Node] = k.find_children("*", "GeometryInstance3D", true, false); if k is GeometryInstance3D: l.append(k)
	for g: GeometryInstance3D in l:
		var ms: Array = [g.material_override, g.material_overlay]; var me: Mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null)
		if me: for i in me.get_surface_count(): fl += 1; ms.append(me.surface_get_material(i)); if g is MeshInstance3D: ms.append(g.get_surface_override_material(i))
		for m: Variant in ms:
			while m is Material:
				if m is ShaderMaterial and m.shader: sh[m.shader.get_rid()] = m.shader.resource_path.get_file()
				elif m is BaseMaterial3D: sh[str([m.transparency, m.cull_mode, m.normal_enabled, m.rim_enabled, m.clearcoat_enabled, m.emission_enabled, m.uv1_triplanar, m.vertex_color_use_as_albedo, m.vertex_color_is_srgb, m.shading_mode, m.metallic_texture_channel, m.roughness_texture_channel, m.ao_enabled, m.detail_enabled, m.texture_filter, m.refraction_enabled, m.subsurf_scatter_enabled, m.backlight_enabled])] = "std"
				m = m.next_pass
	print("%s: %d Netze, %d Flaechen, %d Shader %s" % [was, l.size(), fl, sh.size(), ", ".join(sh.values()).left(400)])
## Najibs Platz Stueck fuer Stueck einblenden und messen, was jedes Teil an Speicher braucht
func _stufen() -> void:
	_blick({cam = [511.2, "g+1.55", -1231.4], look = [513.8, "g+1.0", -1232.9], fov = 52}); var l: Array[Node3D] = []
	for g: Node in kern.leute.najib.find_children("*", "Node3D", true, false):
		if (g is GeometryInstance3D or g is Light3D) and g.visible: l.append(g); g.visible = false
	root.disable_3d = false; for i in 4: await process_frame
	await _gemalt(); _mem("ohne Najib, %d Teile" % l.size()); var lichter := l.filter(func(x: Node3D) -> bool: return x is Light3D); var rest := l.filter(func(x: Node3D) -> bool: return not x is Light3D)
	for x: Node3D in rest + lichter:
		x.visible = true; for i in 2: await process_frame
		await _gemalt(); _mem("+ %s %s" % [x.name, x.get_class()])
	root.disable_3d = true
## Die Oberflaeche beim Kaufen, wie im Spiel: Liste links, rechts die Kamera ueber der Auslage. "kauf": id der Ware, "t0" = erstes Teil
var _ui: Node
func _kauf(s: Dictionary) -> void:
	var n: Node3D = kern.leute.najib; if _ui == null: root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS; root.content_scale_size = Vector2i(1920, 1080); _ui = load("res://scripts/ui/ui.gd").new(); root.add_child(_ui); _ui.im_spiel = true; for i in 4: await process_frame
	if _ui.oberster(): _ui.schliesse_alle(); for i in 20: await process_frame
	_blick({cam = [512.0, "g+1.6", -1231.2], look = [513.5, "g+1", -1233.0], fov = 65}); n._oeffne(); for i in 4: await process_frame
	var sch: Control = _ui.oberster(); var id := str(s.kauf); var l: Array = load("res://scripts/shop/markt_waren.gd").liste(); if id.begins_with("t"): id = str(l.filter(func(x: Dictionary) -> bool: return x.art == "teil")[int(id.trim_prefix("t"))].id)
	for c: Node in sch._l.get_children(): if c is BaseButton and str(c.schluessel) == id: c.grab_focus()
	for i in 50 + int(s.get("warte", 16)): await process_frame
	root.disable_3d = false; for i in 8: await process_frame
	await _gemalt(); _bild("%s/%s.jpg" % [a.ziel, s.out], .9); root.disable_3d = true; print("BILD ", s.out)
func _bild(d: String, g: float) -> void: var b := root.get_texture().get_image(); if b: b.save_jpg(d, g)
func _hoch(v: Array) -> Vector3: var y := str(v[1]); return Vector3(v[0], geo.height(v[0], v[2]) + float(y.trim_prefix("g")) if y.begins_with("g") else float(y), v[2])
func _blick(s: Dictionary) -> void: if s.has("cam"): cam.fov = float(s.get("fov", 60)); cam.look_at_from_position(_hoch(s.cam), _hoch(s.look))
func _knall(s: Dictionary) -> void:
	var bo: Node3D = load("res://scripts/shop/boeller.gd").hole(); var ist := [false]; bo.geknallt.connect(func(_o: Vector3, _s: int, _w: String) -> void: ist[0] = true, CONNECT_ONE_SHOT); bo.zuende(_hoch([s.knall[1], "g+0", s.knall[2]]), int(s.knall[0]), "Test")
	for i in 700:
		if bo._l.size() > 0 and bo._l[0].zeit < .25: root.disable_3d = false
		if ist[0]: break
		await process_frame
	var bilder: Array[Image] = []; var n := 0; var br := int(s.get("breit", 480)); var t0 := Time.get_ticks_msec()
	for z: float in s.nach:
		while n < int(z):
			n += 1; root.disable_3d = n < int(z) - 3 and n > 2; await process_frame
		await _gemalt(); var b := root.get_texture().get_image(); if b == null: b = Image.create(960, 540, false, Image.FORMAT_RGB8)
		b.convert(Image.FORMAT_RGB8); b.resize(br, br * b.get_height() / b.get_width(), Image.INTERPOLATE_BILINEAR); bilder.append(b)
	root.disable_3d = true; var sp := int(s.get("spalten", 4)); var bh := bilder[0].get_height(); var o := Image.create(br * mini(sp, bilder.size()), bh * int(ceil(bilder.size() / float(sp))), false, Image.FORMAT_RGB8)
	for i in bilder.size(): o.blit_rect(bilder[i], Rect2i(0, 0, br, bh), Vector2i(i % sp * br, i / sp * bh))
	o.save_jpg("%s/%s.jpg" % [a.ziel, s.out], .9); print("BOGEN ", s.out, " ", o.get_size(), " ", Time.get_ticks_msec() - t0, " ms")
func _mem(was: String) -> void:
	var o := []; OS.execute("grep", ["VmRSS", "/proc/%d/status" % OS.get_process_id()], o); print("%s: %s" % [was, str(o[0]).strip_edges() if o.size() > 0 else "?"])
func _gemalt() -> void:
	if DisplayServer.get_name() == "headless": await process_frame
	else: await RenderingServer.frame_post_draw
## Laufend mitschreiben, was der Speicher macht.
var _ms := 0; var _wo := ""
func _process(_dt: float) -> bool:
	if not a.has("mess") or Time.get_ticks_msec() - _ms < 1500: return false
	_ms = Time.get_ticks_msec(); var t := FileAccess.get_file_as_string("/proc/self/statm"); var mb := 0
	if t == "": var o := []; OS.execute("awk", ["/VmRSS/{print $2}", "/proc/%d/status" % OS.get_process_id()], o); mb = int(str(o[0])) / 1024
	else: mb = int(t.split(" ")[1]) * 4 / 1024
	var R := RenderingServer; print("  mess %ds bild %d: %d MB, tex %d, puffer %d, zeichnen %d, dreiecke %d, 3d %s" % [_ms / 1000, Engine.get_process_frames(), mb, R.get_rendering_info(R.RENDERING_INFO_TEXTURE_MEM_USED) >> 20, R.get_rendering_info(R.RENDERING_INFO_BUFFER_MEM_USED) >> 20, R.get_rendering_info(R.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), R.get_rendering_info(R.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), not root.disable_3d])
	return false
