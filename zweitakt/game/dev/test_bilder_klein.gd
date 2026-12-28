extends SceneTree
## Bilder auf der Karte halbieren und wieder in voller Groesse holen: Speicher messen, Aussehen vergleichen.   tools/run.sh 640x360 --script res://dev/test_bilder_klein.gd [-- --bilder=/ordner]
var Klein: GDScript                           ## erst im Lauf geladen: core/startklar.gd braucht die Autoloads
const PROBE := ["res://assets/models/kleinkram/schilder.png", "res://assets/models/mopeds/tex/dekor_s51.png", "res://assets/models/wahrzeichen/shop_bilder.png", "res://baked/ortho_array.dds", "res://baked/ground/layers_a.dds", "res://assets/models/wahrzeichen/tex/lagen_farbe.jpg"]
var fehler := 0
func _initialize() -> void: _run.call_deferred()
func ok(n: String, b: bool, t := "") -> void: print("  %s %-34s %s" % ["OK    " if b else "FEHLER", n, t]); if not b: fehler += 1
func _mb() -> float: return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
func _bild() -> Image:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw; return root.get_texture().get_image()
func _run() -> void:
	await process_frame; Klein = load("res://scripts/core/bilder_klein.gd")
	var h: Array = []; var leer := _mb(); var sh := Shader.new(); sh.code = "shader_type canvas_item; uniform sampler2DArray a; uniform float e; void fragment(){ COLOR = vec4(texture(a, vec3(UV, e)).rgb, 1.0); }"; var i := 0
	for p: String in PROBE:
		if not ResourceLoader.exists(p): continue
		var t: Resource = load(p); h.append(t); var r := TextureRect.new(); r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.size = Vector2(200, 170); r.position = Vector2(8 + (i % 3) * 210, 5 + (i / 3) * 178); i += 1; root.add_child(r)
		if t is Texture2D: r.texture = t
		else: r.texture = PlaceholderTexture2D.new(); var m := ShaderMaterial.new(); m.shader = sh; m.set_shader_parameter("a", t); m.set_shader_parameter("e", 3.0); r.material = m
	var a := await _bild(); var voll := _mb() - leer; var n: int = await Klein.halbieren(self); var b := await _bild(); var halb := _mb() - leer; await Klein.voll(self); var c := await _bild(); var wieder := _mb() - leer
	ok("alle Bilder verkleinert", n == h.size(), "%d von %d" % [n, h.size()]); ok("ein Viertel des Speichers", halb < voll * .30, "%.0f -> %.0f MB" % [voll, halb]); ok("danach wieder voll", absf(wieder - voll) < voll * .05, "%.0f MB" % wieder)
	var u1 := _abstand(a, b); var u2 := _abstand(a, c); ok("sieht klein fast gleich aus", u1 < .03, "Unterschied %.4f" % u1); ok("nach der Rückkehr genau gleich", u2 < .001, "Unterschied %.4f" % u2)
	# gleich klein geladen (core/bilder_lader.gd): gleiche Groesse nach aussen, ein Viertel auf der Karte, gleiches Aussehen wie nachtraeglich verkleinert
	var L: GDScript = Klein.Lader; var gross := {}; for t: Resource in h: gross[t.resource_path] = Vector2i(t.get_width(), t.get_height())
	for r: Node in root.get_children(): if r is TextureRect: r.texture = null; r.material = null
	h.clear(); for k in 4: await process_frame
	L.fest = 2; L.klasse = 2; L._an(); var vor := _mb(); i = 0; var zeit := Time.get_ticks_usec()
	for p: String in PROBE:
		var t: Resource = load(p); h.append(t); var r: TextureRect = root.get_children().filter(func(x: Node) -> bool: return x is TextureRect)[i]; i += 1
		if t is Texture2D: r.texture = t; ok("Maß bleibt " + p.get_file(), Vector2i(t.get_width(), t.get_height()) == gross[p], str(t.get_size()))
		else: r.texture = PlaceholderTexture2D.new(); var m := ShaderMaterial.new(); m.shader = sh; m.set_shader_parameter("a", t); m.set_shader_parameter("e", 3.0); r.material = m
	zeit = Time.get_ticks_usec() - zeit; var d := await _bild(); var gleich := _mb() - vor; ok("gleich klein geladen", gleich < voll * .30, "%.0f MB in %d ms" % [gleich, zeit / 1000]); var u3 := _abstand(b, d); ok("sieht genauso aus wie verkleinert", u3 < .001, "Unterschied %.4f" % u3)
	await Klein.voll(self); var e := await _bild(); var u4 := _abstand(a, e); ok("von klein auf voll", u4 < .001 and absf(_mb() - vor - voll) < voll * .05, "%.0f MB, Unterschied %.4f" % [_mb() - vor, u4]); L.abmelden()
	for w: String in OS.get_cmdline_user_args(): if w.begins_with("--bilder="): a.save_png(w.get_slice("=", 1) + "/klein_a.png"); b.save_png(w.get_slice("=", 1) + "/klein_b.png")
	print("%d Fehler" % fehler); quit(fehler)
func _abstand(a: Image, b: Image) -> float:
	var s := 0.0; for y in range(0, a.get_height(), 4): for x in range(0, a.get_width(), 4): var p := a.get_pixel(x, y); var q := b.get_pixel(x, y); s += absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)
	return s / (a.get_width() * a.get_height() / 16.0 * 3.0)
