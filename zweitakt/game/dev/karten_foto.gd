extends SceneTree
## Fotostrecke der Karte (tools/ci_film.sh, Zeile "foto|..."): baut die Welt EINMAL auf, stellt die Kamera nacheinander an alle Orte aus tools/foto_orte.json
## und speichert je Ort ein Bild <name>.jpg und <name>.json (Dreiecke, Zeichenaufrufe, Speicher). Ohne Moped, ohne fahrende Autos: nur die Karte und die parkenden Autos.
##   --liste=Datei  --ziel=Ordner  --teil=0 --teile=3 (jeder Rechner nimmt jeden dritten Ort)  --nur=name,name  --minuten=40 (danach faengt es keinen Ort mehr an)
##   --preset=hoch (sonst wie in der Liste)  --skala=1.0  --glatt=smaa|fsr2 (fsr2 = wie im Spiel, braucht 16 statt 3 volle Bilder)  --sys=sky,ground,...  --voll (Boden und Himmel in voller Guete)
##   --pruef        ohne Bild (--headless): steht die Kamera frei, ist alles geladen, gibt es doppelte Namen? Endet mit 1, wenn etwas nicht stimmt
## Schon vorhandene Bilder werden uebersprungen: Nach einem Abbruch macht der naechste Lauf dort weiter.
## Je Ort: Kamera hin, Kacheln, Baeume und Schilder sofort holen, dann 14 kleine Bilder (Licht, Wolken, Laternen kommen zur Ruhe), dann erst volle Groesse. Das spart auf Rechnern ohne Grafikkarte viel Zeit.
const SYS := "sky,ground,buildings,nature,landmarks,showroom,props,life"
var a := {}; var g: Node; var geo: Node; var welt: Node3D; var cam: Camera3D; var fehler := 0; var _t0 := 0
func _initialize() -> void: _lauf.call_deferred()
func _sys(n: String) -> Node: return welt.sys.get(n)
func _melde(t: String) -> void: fehler += 1; print("FEHLER ", t)

func _liste() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(a.get("liste", "res://../tools/foto_orte.json"))))
	if not d is Dictionary: _melde("Liste nicht lesbar"); return o
	var namen := {}; var nur := str(a.get("nur", "")).split(",", false); var i := 0
	for q: Dictionary in d.orte:
		var s: Dictionary = (d.standard as Dictionary).duplicate(); s.merge(q, true); i += 1
		if not s.has_all(["name", "x", "z", "blick", "hoehe", "fov", "neig", "uhr", "wetter", "preset"]): _melde("Angaben fehlen: %s" % q); continue
		if namen.has(s.name): _melde("Name doppelt: %s" % s.name)
		namen[s.name] = true
		if not str(s.name).is_valid_filename(): _melde("Name taugt nicht als Datei: %s" % s.name)
		if nur.size() and not s.name in nur: continue
		if nur.is_empty() and (i - 1) % int(a.get("teile", "1")) != int(a.get("teil", "0")): continue
		if a.has("preset"): s.preset = a.preset
		o.append(s)
	return o

func _aufbau(erst: Dictionary) -> void:
	seed(7); g = root.get_node("Game"); geo = root.get_node("Geo"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.traffic = 0.0; g.settings.preset = erst.preset; g.settings.render_scale = float(a.get("skala", "1.0"))
	g.state = g.new_state(); g.state.hour = float(erst.uhr); g.state.weather = erst.wetter; g.in_menu = false
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); cam = Camera3D.new(); cam.far = 6000.0; cam.near = .05; root.add_child(cam); cam.make_current(); g.camera = cam; _hin(erst)
	var teile := str(a.get("sys", SYS)).split(","); root.disable_3d = true
	await welt.build(Array(teile).filter(func(n: String) -> bool: return n != "life"))
	if "life" in teile:                       # nur die parkenden Autos: Fahrende und Fussgaenger staenden bei jedem Lauf woanders
		var l: Node = load("res://scripts/life/life.gd").new(); l.name = "life"; l.nur = ["parkend"]; welt.add_child(l); welt.sys.life = l; await l.build(welt); welt._strom.append(l)
	if _sys("sky"): _sys("sky").uhr_an(false)
	if _sys("nature"): _sys("nature").anker = cam
	root.disable_3d = false

func _boden(x: float, z: float) -> float:
	var b := _sys("ground") if welt and is_instance_valid(welt) else null; var y: float = b.ground_y(x, z) if b else geo.height(x, z)
	return y if is_finite(y) else geo.height(x, z)
func _hin(o: Dictionary) -> void:
	var y := _boden(o.x, o.z) + float(o.hoehe); var w := deg_to_rad(float(o.blick)); var n := deg_to_rad(float(o.neig)); var h := Vector3(sin(w), 0, -cos(w)) * cos(n) + Vector3.UP * sin(n)
	cam.fov = float(o.fov); cam.look_at_from_position(Vector3(o.x, y, o.z), Vector3(o.x, y, o.z) + h)

## Himmel, Uhr und Wetter; die Wolken stehen bei jedem Lauf gleich, bei klarem Wetter liegt der Ort in der Sonne
func _licht(o: Dictionary) -> void:
	var ev := root.get_node("Events"); var s := _sys("sky"); g.state.hour = float(o.uhr); g.state.weather = o.wetter
	if g.settings.preset != o.preset: g.settings.preset = o.preset; ev.graphics_changed.emit(o.preset)
	ev.time_changed.emit(float(o.uhr)); ev.weather_changed.emit(str(o.wetter))
	if s == null: return
	s.hour = float(o.uhr); s.weather = str(o.wetter); s._sek = 100.0; s._zug = Vector2.ZERO; s.sofort(); await process_frame
	if o.wetter == "klar" and s.hoehe > 3.0:
		for i in 60:
			s._zug = Vector2(.37, .21) * i
			if s.wolkenschatten(cam.global_position) > .97 and s.wolkenschatten(cam.global_position - cam.global_basis.z * 40.0) > .97: break
	s.sofort()

func _fertig() -> String:
	var b := _sys("ground"); var n := _sys("nature"); var p := _sys("props"); var l := _sys("life")
	if b and b._ok and not b._want.is_empty(): return "Boden"
	if n and n.ok and (n._auftrag >= 0 or not n._erg.is_empty() or not n._tausch.is_empty()): return "Natur"
	if p and (not p._wartet.is_empty() or not p._dirty.is_empty()): return "Schilder"
	if l and l.parkend and l.bilder and (not l.parkend._warte.is_empty() or not l.parkend._holen.is_empty() or l.parkend._i >= 0): return "Parkende Autos"
	return ""
func _laden(o: Dictionary) -> int:
	_hin(o); await process_frame
	var b := _sys("ground"); if b: b._update(Vector2(o.x, o.z)); b.flush()
	if _sys("nature"): _sys("nature").sofort()
	if _sys("props"): _sys("props")._cam_alt = Vector3(1e9, 0, 0)
	if _sys("life"): _sys("life").parkend._alt = Vector3(1e9, 0, 0)
	_hin(o); var n := 0
	while n < 14 or _fertig() != "" and n < 240: await process_frame; n += 1
	if _fertig() != "": _melde("%s: %s nach %d Bildern noch nicht fertig" % [o.name, _fertig(), n])
	return n

func _groesse(voll: bool) -> void:
	var fsr := str(a.get("glatt", "smaa")) == "fsr2" and voll; (load("res://scripts/world/sky.gd") as GDScript).viewport_anwenden(root)
	root.use_taa = false; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if fsr else Viewport.SCREEN_SPACE_AA_SMAA; root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = float(a.get("skala", "1.0")) if voll else .25; root.texture_mipmap_bias = 0.0 if fsr else -.25
func _knips(o: Dictionary, warte: int) -> void:
	var ziel := str(a.get("ziel", "/tmp")); var t := Time.get_ticks_msec(); _groesse(true); var n := 16 if str(a.get("glatt", "smaa")) == "fsr2" else 3
	for i in n: await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image(); im.save_jpg("%s/%s.jpg" % [ziel, o.name], .93); var R := RenderingServer; var z := {}; var hell := 0.0; var kl := im.duplicate() as Image; kl.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	for y in 18:
		for x in 32: hell += kl.get_pixel(x, y).get_luminance() / 576.0
	z = {name = o.name, dreiecke = root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), aufrufe = root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		schatten_dreiecke = root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), schatten_aufrufe = root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		bilder_mb = roundi(R.get_rendering_info(R.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0), netze_mb = roundi(R.get_rendering_info(R.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0), hell = snappedf(hell, .001), warte = warte, preset = o.preset}
	var f := FileAccess.open("%s/%s.json" % [ziel, o.name], FileAccess.WRITE); f.store_string(JSON.stringify(z)); f.close(); if hell < .004 or hell > .97: _melde("%s: Bild ist schwarz oder weiss" % o.name)
	print("FOTO %-26s %5.2f Mio Dreiecke, %4d Aufrufe, Schatten %5.2f Mio / %4d, Bilder %d MB, Netze %d MB, %d s" % [o.name, z.dreiecke / 1e6, z.aufrufe, z.schatten_dreiecke / 1e6, z.schatten_aufrufe, z.bilder_mb, z.netze_mb, (Time.get_ticks_msec() - t) / 1000]); _groesse(false)

## Steht die Kamera frei? Boden darunter, nichts dicht davor, nicht in einem Haus oder Busch
func _pruefe(o: Dictionary, warte: int) -> void:
	var p := cam.global_position
	if _sys("ground"): _sys("ground").ensure_collision(p, 40.0)
	for i in 6: await physics_frame
	var raum := root.get_world_3d().direct_space_state; var v := -cam.global_basis.z; var unten := raum.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 6.0)); var luft := 99.0
	for w in [-20.0, -8.0, 0.0, 8.0, 20.0]:
		var r := raum.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + v.rotated(Vector3.UP, deg_to_rad(w)) * 60.0)); if r: luft = minf(luft, p.distance_to(r.position))
	var k := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .5; k.shape = ku; k.transform = Transform3D(Basis(), p); var drin := raum.intersect_shape(k, 4); var h: float = p.y - (float(unten.position.y) if unten else -99.0)
	var gut: bool = not unten.is_empty() and absf(h - float(o.hoehe)) < .35 and luft > 3.0 and drin.is_empty()
	print("%s %-26s Boden %5.2f m darunter, frei nach vorn %4.1f m, %s%d Bilder gewartet" % ["ok    " if gut else "PRUEF ", o.name, h, luft, "STECKT in %s, " % drin[0].collider.name if drin else "", warte])
	if not gut: _melde(o.name)

func _lauf() -> void:
	_t0 = Time.get_ticks_msec()
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var li := _liste(); var pruef := a.has("pruef")
	if not pruef: li = li.filter(func(o: Dictionary) -> bool: return not FileAccess.file_exists("%s/%s.json" % [a.get("ziel", "/tmp"), o.name]))
	print("Orte: %d" % li.size()); if li.is_empty(): quit(1 if fehler else 0); return
	await _aufbau(li[0]); if not pruef: _groesse(false)
	print("Welt steht nach %d s" % ((Time.get_ticks_msec() - _t0) / 1000)); var n := 0
	for o in li:
		if (Time.get_ticks_msec() - _t0) / 60000.0 > float(a.get("minuten", "600")): print("ZEIT um, es fehlen noch %d" % (li.size() - n)); break
		_hin(o); await _licht(o); var w: int = await _laden(o); n += 1
		if pruef: await _pruefe(o, w)
		else: await _knips(o, w)
	print("FERTIG %d von %d Orten in %d s, Fehler %d" % [n, li.size(), (Time.get_ticks_msec() - _t0) / 1000, fehler]); quit(1 if fehler else 0)
