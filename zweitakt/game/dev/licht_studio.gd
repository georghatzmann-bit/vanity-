extends "res://dev/karten_foto.gd"
## LICHTBUEHNE: baut die Welt EINMAL auf und arbeitet dann Auftraege aus einer Datei ab, damit man Licht und Bildeindruck schnell vergleichen kann (gleicher Ort, gleiche Sonne, gleiche Wolken).
## tools/run.sh 960x540 --script res://dev/licht_studio.gd -- --auftrag=/pfad/plan.json --ziel=/ordner [--sys=sky,ground,buildings,nature,landmarks,props] [--voll] [--klein] [--ruhe=240]
##   --licht_voll statt --voll: Himmel und Licht wie auf der echten Karte, aber Boden in halber Groesse. Viel schneller und 2 GB weniger, zum Einstellen reicht das. --klein: auch die anderen grossen Bilder halb
##   plan.json  [{ort:"hauptstrasse" (tools/foto_orte.json) oder {x,z,blick,..}, uhr, wetter, preset, name:"bild", glatt:"smaa|fsr2",
##               env:{glow_enabled:false}, himmel:{FELD:wert} (Felder von sky.gd), linse:{schaerfe:0}, luft:false (Dunst der Ferne, Wolkenschatten und Talnebel aus), lampen:[[12,1,.8,180]] (nur Scheinwerfer), lut:"/pfad/himmel_lut.bin" (andere Farbtabelle), stufe:{ssr:0} (Werte aus sky.gd STUFEN, nur was je Bild gelesen wird), moped:"s51", abstand:[x,z] neben der Blickrichtung, lade:["shaders/x.gdshader"], skript:true, mess:5}]
##   Nach dem Plan wartet sie --ruhe Sekunden auf eine neuere plan.json und macht weiter. Leere Liste = Schluss.
##   lade    Shader von der Platte neu lesen, ohne neu zu bauen (auch wenn sich nur ein include geaendert hat)
##   skript  sky.gd und fx/post.gd neu lesen (Zustand bleibt), danach umstellen()
##   mess    Rechenzeit der Grafik: kleinste von so vielen Messungen (Software-Grafik: nur zum Vergleichen untereinander)
var _sperr := {}; var _b: Node3D

func _lauf() -> void:
	_t0 = Time.get_ticks_msec()
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if not a.has("sys"): a.sys = "sky,ground,buildings,nature,landmarks,props"
	var orte := {}; a.teile = "1"; for o in _liste(): orte[o.name] = o
	var f: String = a.auftrag; var alt := 0; var erst := true; var ruhe := float(a.get("ruhe", "0")); var letzte := Time.get_ticks_msec()
	while true:
		var m := FileAccess.get_modified_time(f)
		if m != alt and m > 0:
			await create_timer(.1).timeout; alt = m; var plan: Variant = JSON.parse_string(FileAccess.get_file_as_string(f))
			if not plan is Array or (plan as Array).is_empty(): print("SCHLUSS"); break
			for q: Dictionary in plan:
				var o: Dictionary = ((orte[q.ort] if q.get("ort") is String else q.ort) as Dictionary).duplicate(); for k in ["uhr", "wetter", "preset", "hoehe", "fov", "neig", "blick", "x", "z", "name"]: if q.has(k): o[k] = q[k]
				for k in {name = "bild", uhr = 14.0, wetter = "klar", preset = "hoch", hoehe = 1.3, fov = 54, neig = -1.5}: if not o.has(k): o[k] = {name = "bild", uhr = 14.0, wetter = "klar", preset = "hoch", hoehe = 1.3, fov = 54, neig = -1.5}[k]
				if erst:
					erst = false; await _aufbau(o); _groesse(false)
					if a.has("klein"): print("Bilder halb so gross: %d" % await load("res://scripts/core/bilder_klein.gd").halbieren(self))
					print("Welt steht nach %d s, %d MB" % [(Time.get_ticks_msec() - _t0) / 1000, OS.get_static_memory_usage() / 1048576])
				await _auftrag_eins(o, q)
			print("PLAN FERTIG"); letzte = Time.get_ticks_msec(); root.disable_3d = true
		if Time.get_ticks_msec() - letzte > ruhe * 1000.0: break
		OS.delay_msec(250); await process_frame
	quit()

func _auftrag_eins(o: Dictionary, q: Dictionary) -> void:
	root.disable_3d = false; var s := _sys("sky"); var t := Time.get_ticks_msec()
	for p: String in q.get("lade", []): _neu_lesen(p)
	if q.has("skript"):
		for p in ["res://scripts/fx/post.gd", "res://scripts/world/sky.gd"]:
			var g2: GDScript = load(p); g2.source_code = FileAccess.get_file_as_string(p); var e := g2.reload(true); if e != OK: _melde("%s laesst sich nicht neu lesen (%d)" % [p, e])
		s._gesetzt = false; s.umstellen()
	_hin(o); await _licht(o); var w := 0
	if _sperr.get("ort", "") != str([o.x, o.z, o.blick]): w = await _laden(o); _sperr.ort = str([o.x, o.z, o.blick])
	else: for i in 6: await process_frame
	for l: Node in get_nodes_in_group("probelampe"): l.free()
	for v: Array in q.get("lampen", []): _lampe(o, v)
	if q.has("moped"): await _moped(o, q)
	elif _b: _b.visible = false
	if q.has("lut"): s._lb = FileAccess.get_file_as_bytes(q.lut); s._lut.clear(); s._lutkey.x = -9.0; q.himmel = q.get("himmel", {})
	for k: String in q.get("himmel", {}): s.set(k, q.himmel[k])
	if q.has("himmel"): s._last = -1.0; s._lutkey.x = -9.0; await process_frame; await process_frame
	var pw: Dictionary = s._p; if q.has("stufe"): s._p = pw.duplicate(); s._p.merge(q.stufe, true)
	for k: String in q.get("env", {}): s.env.set(k, str_to_var(q.env[k]) if q.env[k] is String else q.env[k])
	for k: String in q.get("linse", {}): s.post._m.set_shader_parameter(k, q.linse[k])
	s.post._luft.enabled = bool(q.get("luft", true)) and bool(s._p.luft)
	a.glatt = str(q.get("glatt", "smaa")); _groesse(true); var n := 14 if a.glatt == "fsr2" else 3
	for i in n: await process_frame
	var ms := ""
	if q.has("mess"):
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true); await process_frame; var g2 := INF
		for i in int(q.mess): await process_frame; g2 = minf(g2, RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		ms = ", Grafik %.0f ms" % g2
	await RenderingServer.frame_post_draw; var im := root.get_texture().get_image(); im.save_jpg("%s/%s.jpg" % [a.get("ziel", "/tmp"), o.name], .92)
	print("LICHT %-28s %s %.1f Uhr %s, Aufrufe %d + %d, %d s%s" % [o.name, o.preset, float(o.uhr), o.wetter, root.get_render_info(0, 2), root.get_render_info(1, 2), (Time.get_ticks_msec() - t) / 1000, ms]); _groesse(false); s._p = pw

func _neu_lesen(p: String) -> void:
	var r := "res://" + p; var sh: Shader = load(r) if p.ends_with(".gdshader") else null
	if sh == null: var inc: ShaderInclude = load(r); inc.code = FileAccess.get_file_as_string(r); return
	sh.code = FileAccess.get_file_as_string(r)

## Nur ein Scheinwerfer (braucht 1,5 GB weniger als ein ganzes Moped): [Meter nach vorn, nach rechts, Hoehe, Drehung in Grad (180 = schaut zu uns)]
func _lampe(o: Dictionary, v: Array) -> void:
	var w := deg_to_rad(float(o.blick)); var r := Vector3(sin(w), 0, -cos(w)); var p := Vector3(o.x, 0, o.z) + r * float(v[0]) + r.cross(Vector3.UP) * float(v[1]); p.y = geo.height(p.x, p.z) + float(v[2])
	var l := SpotLight3D.new(); l.light_projector = load("res://assets/models/mopeds/tex/kegel.png"); l.spot_range = 48.0; l.spot_angle = 36.0; l.spot_attenuation = .75; l.spot_angle_attenuation = .25; l.light_specular = .6; l.light_energy = 7.5; l.light_color = Color(1, .93, .80);          # Werte wie in bike_visual.gd
	l.add_to_group("zt_lampe"); l.add_to_group("probelampe"); root.add_child(l)
	l.global_transform = Transform3D(Basis(Vector3.UP, -w + deg_to_rad(float(v[3]))) * Basis(Vector3.RIGHT, deg_to_rad(-4.0)), p)

## Moped mit Fahrer im Stand, damit man Lack, Bodenkontakt und Scheinwerfer sieht. abstand = Meter nach vorn und nach rechts vom Blickpunkt
func _moped(o: Dictionary, q: Dictionary) -> void:
	if _b == null:
		load("res://scripts/core/input_setup.gd").setup(); _b = load("res://scripts/bike/bike.gd").new(); root.add_child(_b); _b.setup(g.stock_config(str(q.moped))); g.player = _b
	_b.visible = true; var ab: Array = q.get("abstand", [5.0, 0.0]); var w := deg_to_rad(float(o.blick)); var v := Vector3(sin(w), 0, -cos(w)); var p := Vector3(o.x, 0, o.z) + v * float(ab[0]) + v.cross(Vector3.UP) * float(ab[1])
	var gr := _sys("ground"); p.y = geo.height(p.x, p.z); gr.ensure_collision(p, 40.0); p.y = _boden(p.x, p.z) + .05; _b.teleport(p, -w + deg_to_rad(float(q.get("dreh", 0.0)))); _b.drive = {}
	for i in 30: await physics_frame
	cam.make_current(); g.camera = cam
