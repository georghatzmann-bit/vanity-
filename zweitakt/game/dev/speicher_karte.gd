extends SceneTree
## WAS LIEGT WIRKLICH AUF DER KARTE? Kleines Bild, echte Grafik: laedt ein Bild nach dem anderen und zeigt, wie viel davon neben den Bildern und Netzen dazukommt (Zwischenpuffer, Verschnitt).
## tools/run.sh 64x64 --extra-gpu-memory-tracking --script res://dev/speicher_karte.gd -- [--bilder=res://a,res://b] [--bericht]
##   --klasse=0  Bildgroessen dieser Klasse erzwingen (0 = alles voll wie bis 0.2.4)
##   --zugleich [--klasse=1]   die Bilder alle auf einmal im Hintergrund laden wie beim Spielstart, in der Groesse dieser Klasse
##   --sys=sky,ground,... [--stufe=niedrig] [--zeichnen]   statt einzelner Bilder die Teilsysteme der Stadt, hinter schwarzem Bild (zeichnet nichts, darum schnell)
func _initialize() -> void: _run.call_deferred()
var D := RenderingServer.get_rendering_device()
func mb(n: String) -> void:
	print("[Karte] %-34s gesamt %4d  Bilder %4d  Puffer %4d  Rest %4d MB   Treiber %d MB / %d, Karte %d MB / %d" % [n, D.get_memory_usage(RenderingDevice.MEMORY_TOTAL) / 1048576, D.get_memory_usage(RenderingDevice.MEMORY_TEXTURES) / 1048576, D.get_memory_usage(RenderingDevice.MEMORY_BUFFERS) / 1048576,
		(D.get_memory_usage(RenderingDevice.MEMORY_TOTAL) - D.get_memory_usage(RenderingDevice.MEMORY_TEXTURES) - D.get_memory_usage(RenderingDevice.MEMORY_BUFFERS)) / 1048576, D.get_driver_total_memory() / 1048576, D.get_driver_allocation_count(), D.get_device_total_memory() / 1048576, D.get_device_allocation_count()])
func _run() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for i in 3: await process_frame
	mb("leer"); var h := []
	if a.has("klasse"): var L: GDScript = load("res://scripts/core/bilder_lader.gd"); L.fest = int(a.klasse); L.anmelden()
	if a.has("sys"):
		var G := root.get_node("Game"); G.fluechtig = true; G.leer(); G.settings = G.default_settings(); G.settings.preset = a.get("stufe", "niedrig"); G.settings.stufe_auto = false; G.settings.render_scale = .75; G.settings.fullscreen = false
		load("res://scripts/core/bilder_lader.gd").anmelden(); var w: Node3D = load("res://scripts/world/world.gd").new(); root.disable_3d = true; root.add_child(w); var c := Camera3D.new(); c.far = 6000; root.add_child(c); c.make_current(); G.camera = c
		var geo := root.get_node("Geo"); c.look_at_from_position(Vector3(2, geo.height(2, 986) + 1.9, 986), Vector3(-30, geo.height(-30, 925) + 3.0, 925))
		var l: Array = Array(str(a.sys).split(",")) if str(a.sys) != "1" else w.SYSTEMS.keys()
		for k: String in l:
			await w.build([k]); for i in 20: await process_frame
			mb(k)
		if a.has("zeichnen"):
			root.disable_3d = false; root.get_node("Events").graphics_changed.emit(str(G.settings.preset))
			for i in 3: await process_frame; mb("gezeichnet %d" % i)
		if a.has("bericht"): print(D.get_driver_and_device_memory_report())
		quit(); return
	if a.has("zugleich"):
		var l := Array(str(a.bilder).split(",")); var t := Time.get_ticks_msec()
		for p: String in l: ResourceLoader.load_threaded_request(p)
		while l.any(func(p: String) -> bool: return ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS): await process_frame
		for p: String in l: h.append(ResourceLoader.load_threaded_get(p))
		t = Time.get_ticks_msec() - t; for i in 5: await process_frame
		mb("%d zugleich, %d ms" % [l.size(), t]); quit(); return
	for p: String in str(a.get("bilder", "res://baked/ortho_array.dds,res://baked/ground/layers_a.dds,res://baked/ground/layers_n.dds,res://assets/models/kleinkram/schilder.png,res://assets/models/wahrzeichen/tex/lagen_nra.webp")).split(","):
		h.append(load(p)); for i in 4: await process_frame
		mb(p.get_file())
	h.clear(); for i in 5: await process_frame
	mb("alles weg")
	if a.has("bericht"): print(D.get_driver_and_device_memory_report())
	quit()
