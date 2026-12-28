extends SceneTree
## Buehne fuer Fenster, Waende und Daecher: echter Himmel (sky.gd), alle Gebaeude, auf Wunsch Wahrzeichen und Boden. Kein Verkehr, keine Baeume, rund 2 GB.
## tools/run.sh 960x540 --script res://dev/haus_studio.gd -- --ziel=/ordner --orte=name,name [--liste=tools/foto_orte.json] [--uhr=14] [--wetter=klar] [--preset=hoch] [--wz] [--ohneboden] [--glatt=smaa|fsr2] [--kosten]
##   --orte   Namen aus tools/foto_orte.json oder frei: "name:x:z:blick:hoehe:fov:neig" (blick = Kompassgrad, 0 = Norden)
##   --uhr    mehrere mit Komma: je Uhrzeit ein Bild <name>_<uhr>.jpg
##   --kosten misst je Bild Zeichenaufrufe, Dreiecke und Rechenzeit (Median aus 7 Bildern, Software-Grafik: nur zum Vergleichen vorher/nachher)
##   --wechsel=9 (mit --alt) misst alt und neu abwechselnd, das ist die ehrliche Zahl, wenn auf dem Rechner noch anderes laeuft
##   --alt=/ordner  dort liegen alte bld_*.gdshader und wz_*.gdshader (git show HEAD:...): je Bild erst <name>_alt.jpg mit den alten, dann mit den jetzigen Shadern
var a := {}
var _neu := {}; var _alt := {}; var _wz: Node3D
func _text(n: String) -> String:                       ## Shadertext aus dem alten Ordner, Einbindungen gleich mit eingesetzt
	var p := str(a.alt) + "/" + n; var t := FileAccess.get_file_as_string(p if FileAccess.file_exists(p) else "res://shaders/" + n); var o := ""
	for z in t.split("\n"): o += (_text(z.get_slice("\"", 1).get_file()) if z.begins_with("#include") else z) + "\n"
	return o
func _shader(h: Node, alt: bool) -> void:
	for n: String in ["wand", "dach", "fern", "teil"]:
		var m: ShaderMaterial = h.get("m_" + n)
		if not _neu.has(n): _neu[n] = m.shader; var s := Shader.new(); s.code = _text("bld_%s.gdshader" % n); _alt[n] = s
		m.shader = _alt[n] if alt else _neu[n]
	if _wz == null: return
	for k: String in {flaeche = 1, flaeche_innen = 1, fenster = 1, glas_klar = 1, glas_fern = 1}:
		var q: ShaderMaterial = _wz.mats[k]; var d: String = str(_neu.get("w" + k, q.shader).resource_path).get_file()
		if not _neu.has("w" + k): _neu["w" + k] = q.shader; var t := Shader.new(); t.code = _text(d); _alt["w" + k] = t
		q.shader = _alt["w" + k] if alt else _neu["w" + k]
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g: Node = root.get_node("Game"); var geo: Node = root.get_node("Geo"); var ev: Node = root.get_node("Events")
	g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = str(a.get("preset", "hoch")); g.state = g.new_state(); g.in_menu = false
	var uhren: PackedStringArray = str(a.get("uhr", "14")).split(","); g.state.hour = float(uhren[0]); var wetter := str(a.get("wetter", "klar"))
	var w := Node3D.new(); w.name = "Welt"; root.add_child(w); var cam := Camera3D.new(); cam.near = .08; cam.far = 4000.0; root.add_child(cam); cam.make_current(); g.camera = cam
	var himmel: Node = load("res://scripts/world/sky.gd").new(); w.add_child(himmel); await himmel.build(w); himmel.uhr_an(false)
	var h: Node3D = load("res://scripts/world/buildings.gd").new(); h.name = "buildings"; w.add_child(h); await h.build(w); print("Haeuser da ", Time.get_ticks_msec(), " ms")
	if a.has("wz"): _wz = load("res://scripts/world/landmarks.gd").new(); w.add_child(_wz); await _wz.build(w)
	var b: Node3D = null
	if not a.has("ohneboden"): b = load("res://scripts/world/ground.gd").new(); b.name = "ground"; w.add_child(b); await b.build(w)
	(load("res://scripts/world/sky.gd") as GDScript).viewport_anwenden(root); root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = 1.0
	var fsr := str(a.get("glatt", "smaa")) == "fsr2"
	if fsr: root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	else: root.use_taa = false; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	var K := {}; var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(a.get("liste", "res://../tools/foto_orte.json"))))
	for q: Dictionary in d.orte: var s: Dictionary = (d.standard as Dictionary).duplicate(); s.merge(q, true); K[s.name] = s
	for t in str(a.get("orte", "")).split(",", false):
		var o: Dictionary
		if t.contains(":"): var f := t.split(":"); o = {name = f[0], x = float(f[1]), z = float(f[2]), blick = float(f[3]), hoehe = float(f[4]) if f.size() > 4 else 1.6, fov = float(f[5]) if f.size() > 5 else 54.0, neig = float(f[6]) if f.size() > 6 else 0.0}
		else: o = K.get(t, {})
		if o.is_empty(): print("FEHLER Ort unbekannt: ", t); continue
		var y: float = b.ground_y(o.x, o.z) if b else geo.height(o.x, o.z)
		cam.fov = o.fov; cam.position = Vector3(o.x, y + float(o.hoehe), o.z); cam.rotation = Vector3(deg_to_rad(o.neig), -deg_to_rad(o.blick), 0)
		if b: b._update(Vector2(o.x, o.z)); b.flush()
		for u in uhren:
			g.state.hour = float(u); ev.time_changed.emit(float(u)); ev.weather_changed.emit(wetter); himmel.wetter_fest(wetter); himmel.sofort()
			var n: String = o.name if uhren.size() == 1 else "%s_%s" % [o.name, u]
			var sp := h.get_node_or_null("Spiegelbild")
			if a.has("alt"): _shader(h, true); await _bild("%s_alt" % n, fsr); _shader(h, false)
			if sp: sp.auffrischen()
			await _bild(n, fsr)
			if a.has("wechsel"): await _wechsel(h, n)
	RenderingServer.global_shader_parameter_set("night", 0.0); quit()
## Alt und neu Bild fuer Bild im Wechsel messen: andere Last auf dem Rechner trifft dann beide gleich
func _zeit() -> float: await process_frame; await RenderingServer.frame_post_draw; return RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
func _wechsel(h: Node, n: String) -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true); var V: Array[float] = []; var A: Array[float] = []; var B: Array[float] = []
	for i in int(a.wechsel):
		var z: Array[float] = []
		for alt: bool in [true, false]: _shader(h, alt); await _zeit(); await _zeit(); z.append(await _zeit())
		A.append(z[0]); B.append(z[1]); V.append(z[1] / maxf(z[0], .001))
	A.sort(); B.sort(); V.sort(); print("BILD ", n, " Wechsel: alt %.0f ms, neu %.0f ms, Verhaeltnis Mitte %.3f, schnellstes Bild alt %.0f neu %.0f ms" % [A[A.size() / 2], B[B.size() / 2], V[V.size() / 2], A[0], B[0]])
func _bild(n: String, fsr: bool) -> void:
	for i in (26 if fsr else 9): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [a.get("ziel", "/tmp"), n], .93)
	var info := "%d Dreiecke, %d Aufrufe" % [root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)]
	if a.has("kosten"):
		var Z: Array[float] = []; RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		for i in 7: await process_frame; await RenderingServer.frame_post_draw; Z.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		Z.sort(); info += ", %.0f ms" % Z[3]
	print("BILD ", n, ": ", info, ", Speicher ", int(OS.get_static_memory_usage() / 1048576.0), " MB, Bildspeicher ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), " MB")
