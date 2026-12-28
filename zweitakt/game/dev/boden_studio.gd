extends "res://dev/karten_foto.gd"
## BODEN UND PFLANZEN: Vorher/Nachher an denselben Orten im selben Lauf (gleiches Licht, gleiche Wolken, gleicher Wind), dazu die Rechenzeit der Grafik.
## tools/run.sh 960x540 --script res://dev/boden_studio.gd -- --voll --sys=sky,ground,nature --liste=/ordner/orte.json --ziel=/ordner --alt=/ordner/alte_shader
##   --alt=Ordner      Shader der alten Fassung (ground_*, veg_*); ohne: nur die neue Fassung. Bilder heissen <ort>_neu.jpg und <ort>_alt.jpg
##   --nurneu          alte Fassung nicht noch einmal zeichnen
##   --zeit=5          je Fassung n Messungen der Grafikzeit, die kleinste zaehlt (Software-Grafik: nur zum Vergleichen untereinander)
##   --mess=6           Kosten in halber Aufloesung, beide Fassungen im Wechsel (nur mit --alt)
##   --warten=Datei    offen bleiben: Wird die Datei neu geschrieben ("ort,ort" oder "ende"), die Shader frisch lesen und diese Orte neu zeichnen. Hoechstens --minuten=25
## Orte wie in tools/foto_orte.json, eigene Liste mit --liste
var _sh := {}
func _mats() -> Array:
	var o := []; var b := _sys("ground"); var n := _sys("nature")
	if b: o.append_array(b._mats); o.append(b._far_mat)
	if n and n.ok: o.append_array(n._alle_mats)
	return o
## Shader aus einem Ordner lesen, eingebundene Dateien aus demselben Ordner einsetzen
func _lies(ordner: String, datei: String, da := {}) -> String:
	var t := ""; var p := ordner.path_join(datei)
	if not FileAccess.file_exists(p): p = "res://shaders/" + datei
	for z in FileAccess.get_file_as_string(p).split("\n"):
		if z.begins_with("#include"):
			var n := z.get_slice("\"", 1).get_file()
			if not da.has(n): da[n] = true; t += _lies(ordner, n, da) + "\n"
		else: t += z + "\n"
	return t
func _fassung(ordner: String, name: String) -> void:
	for m: ShaderMaterial in _mats():
		var f: String = m.get_meta("datei", m.shader.resource_path.get_file()); m.set_meta("datei", f); var k := name + f
		if not _sh.has(k): var s := Shader.new(); s.code = _lies(ordner, f); _sh[k] = s
		m.shader = _sh[k]
	for s in ["ground", "nature"]: if _sys(s) and _sys(s).has_method("studio_fassung"): _sys(s).studio_fassung(name)
func _messen(n: int) -> float:
	var v := root.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(v, true); var b := 1e9
	for i in n + 2:
		await process_frame
		if i > 1: b = minf(b, RenderingServer.viewport_get_measured_render_time_gpu(v))
	return b
func _bild(o: Dictionary, name: String) -> void:
	_groesse(true)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [a.get("ziel", "/tmp"), o.name, name], .92); var t := ""
	if a.has("zeit"): t = "  %7.1f ms" % (await _messen(int(a.zeit)))
	print("BILD %-22s %-4s %5.2f Mio Dreiecke %5d Aufrufe%s" % [o.name, name, root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 1e6, root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), t]); _groesse(false)
func _runde(li: Array[Dictionary]) -> void:
	for o in li:
		_hin(o); await _licht(o); await _laden(o); Engine.time_scale = 0.0
		if a.has("alt") and not a.has("nurneu"): _fassung(str(a.alt), "alt"); await _bild(o, "alt")
		_fassung("res://shaders", "neu"); await _bild(o, "neu")
		if a.has("mess") and a.has("alt"):      # Kosten: beide Fassungen im Wechsel, der kleinste Wert zaehlt (andere Laeufe stoeren sonst zu sehr)
			var b := {alt = 1e9, neu = 1e9}; root.scaling_3d_scale = .5
			for i in int(a.mess):
				for f in ["alt", "neu"]: _fassung(str(a.alt) if f == "alt" else "res://shaders", f); b[f] = minf(b[f], await _messen(1))
			print("KOSTEN %-20s alt %7.1f ms  neu %7.1f ms  %+.0f %%" % [o.name, b.alt, b.neu, (b.neu / b.alt - 1.0) * 100.0])
		Engine.time_scale = 1.0
func _lauf() -> void:
	_t0 = Time.get_ticks_msec()
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var li := _liste(); print("Orte: %d" % li.size()); await _aufbau(li[0]); _groesse(false); print("Welt steht nach %d s" % ((Time.get_ticks_msec() - _t0) / 1000)); await _runde(li)
	if a.has("warten"):
		var f: String = a.warten; var alt := FileAccess.get_modified_time(f); print("BEREIT"); OS.low_processor_usage_mode = true; RenderingServer.render_loop_enabled = false
		while (Time.get_ticks_msec() - _t0) / 60000.0 < float(a.get("minuten", "25")):
			await create_timer(.5).timeout; var t := FileAccess.get_modified_time(f)
			if t == alt or not FileAccess.file_exists(f): continue
			alt = t; var w := FileAccess.get_file_as_string(f).strip_edges()
			if w == "ende": break
			for k in _sh.keys(): if (k as String).begins_with("neu"): _sh.erase(k)
			a.nur = w.replace("!", ""); if w.ends_with("!"): a.erase("nurneu")
			else: a.nurneu = "1"
			if w == "alle" or w == "alle!": a.nur = ""
			OS.low_processor_usage_mode = false; RenderingServer.render_loop_enabled = true; await _runde(_liste()); print("RUNDE FERTIG"); OS.low_processor_usage_mode = true; RenderingServer.render_loop_enabled = false
	print("ENDE nach %d s" % ((Time.get_ticks_msec() - _t0) / 1000)); quit()
