extends SceneTree
## GRAFIK MESSEN UND VERGLEICHEN: Bilder, Zeichenaufrufe, Dreiecke (Bild/Schatten), Grafikspeicher, Rechenzeit je Stufe.
## tools/run.sh 960x540 --script res://dev/grafik_messung.gd -- --stufen=hoch,mittel [--sys=sky,ground,…] [--voll] [--bilder=/ordner] [--name=neu] [--frames=8] [--nur=ort,kreisel] [--zeit]
##   --voll      auch auf der Software-Grafik alle Effekte rechnen (sonst spart sky.gd sie dort)
##   --klein     Bilder der Stadt vorher halbieren (core/bilder_klein.gd, wie auf Karten mit wenig Speicher)
##   --klasse=2  Bildgroessen wie core/bilder_lader.gd sie fuer schwache Karten waehlt (0 voll, 1 mittel, 2 niedrig, 3 bis 2 GB)
##   --zeit      je Blick 5 Messungen, kleinste zaehlt (Software-Grafik: nur zum Vergleichen untereinander)
const BLICKE := [
	["ort", [2, "g+1.9", 986], [-30, "g+3", 925], 15.0, "klar"],
	["kreisel", [548, "g+2.2", -1166], [489, "g+2", -1212], 16.5, "klar"],
	["abend", [2, "g+1.9", 986], [-30, "g+3", 925], 21.4, "klar"],
	["golden", [-240, "g+2.2", 1262], [-275, "g+2", 1236], 19.3, "wolkig"],
	["feld", [180, "g+3", -700], [120, "g+1", -560], 11.0, "klar"],
	["regen", [548, "g+2.2", -1166], [489, "g+2", -1212], 17.0, "regen"],
]
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var G := root.get_node("Game"); var ev := root.get_node("Events"); var geo := root.get_node("Geo"); var R := RenderingServer; var stufen: PackedStringArray = str(a.get("stufen", "hoch")).split(",")
	G.fluechtig = true; G.leer(); G.settings = G.default_settings(); G.settings.fullscreen = false; G.settings.preset = stufen[0]; G.settings.motion_blur = false
	if a.has("klasse"): var La: GDScript = load("res://scripts/core/bilder_lader.gd"); La.fest = int(a.klasse); La.anmelden()
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); var cam := Camera3D.new(); cam.far = 6000; cam.near = .05; cam.fov = 68; root.add_child(cam); cam.make_current(); G.camera = cam
	var R2 := RenderingServer; w.progress.connect(func(n: String, _f: float) -> void: print("[Speicher] vor %s: %d MB (Bilder %d, Netze %d)" % [n, R2.get_rendering_info(R2.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, R2.get_rendering_info(R2.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, R2.get_rendering_info(R2.RENDERING_INFO_BUFFER_MEM_USED) / 1048576]))
	root.disable_3d = true; await w.build(Array(str(a.get("sys", "sky,ground,buildings,nature,landmarks,props")).split(","))); root.disable_3d = false; w.sys.sky.uhr_an(false); R.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var bl := BLICKE.filter(func(b: Array) -> bool: return not a.has("nur") or b[0] in str(a.nur).split(","))
	if a.has("klein"): print("[Speicher] %d Bilder halbiert" % await load("res://scripts/core/bilder_klein.gd").halbieren(self))
	for st in stufen:
		G.settings.preset = st; G.settings.render_scale = float(a.get("skala", w.sys.sky.stufe(st).skala)); ev.graphics_changed.emit(st)
		for b: Array in bl:
			var f := func(v: Array) -> Vector3: return Vector3(v[0], geo.height(v[0], v[2]) + float(str(v[1]).trim_prefix("g")), v[2])
			cam.look_at_from_position(f.call(b[1]), f.call(b[2])); ev.time_changed.emit(b[3]); ev.weather_changed.emit(b[4]); w.sys.sky.sofort()
			for i in int(a.get("frames", 8)): await process_frame
			var g := INF; if a.has("zeit"): for i in 5: await process_frame; g = minf(g, R.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			await R.frame_post_draw; var i := func(t: int, k: int) -> int: return R.viewport_get_render_info(root.get_viewport_rid(), t, k)
			print("[Mess] %-7s %-8s Aufrufe %4d + %4d Schatten, Dreiecke %.2f + %.2f Mio, Speicher %d MB (Bilder %d, Netze %d), Zeit %s, Shader %s" % [st, b[0], i.call(0, 2), i.call(1, 2), i.call(0, 1) / 1e6, i.call(1, 1) / 1e6,
				R.get_rendering_info(R.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, R.get_rendering_info(R.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, R.get_rendering_info(R.RENDERING_INFO_BUFFER_MEM_USED) / 1048576, "%.0f ms" % g if a.has("zeit") else "-",
				[R.get_rendering_info(R.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH), R.get_rendering_info(R.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE), R.get_rendering_info(R.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW), R.get_rendering_info(R.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)]])
			if a.has("bilder"): root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [a.bilder, a.get("name", "bild"), st, b[0]])
	quit()
