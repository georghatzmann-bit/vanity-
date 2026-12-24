extends SceneTree
## FOTO-STUDIO: rendert ein Moped mit der Kamera eines echten Fotos und legt beides nebeneinander.
##   tools/run.sh 640x360 --script res://dev/foto_studio.gd -- --kamera=s51_rechts,s51_links --out=/pfad/x_
## Je Kamera entstehen:  <out><kamera>_spiel.png (nur das Spielbild) · _paar.jpg (links Foto, rechts Spiel) · _misch.jpg (halb/halb) · _kanten.jpg (Foto mit den Umrissen aller Modellteile)
## Schalter
##   --kamera=a,b        Namen der Einstellungen <REF>/kameras/<name>.json (Aufbau unten)
##   --bilder=paar,misch,kanten,spiel   nur diese Ausgaben (Standard: alle). "kanten" allein ist schnell: ohne Licht, ohne Boden
##   --zoom=x0,y0,x1,y1  Ausschnitt in Fotopixeln (Bezug: "wh" der JSON), dazu --als=<name> fuer den Dateinamen. Mehrere: --zoom=motor:900,1100,1900,1800+rad:… · --zoom=json = Ganzbild und alle Ausschnitte unter "zoom" {name: [x0,y0,x1,y1]} der JSON
##   --breite=1200       Breite eines Bildes in Pixeln (Bogen ist doppelt so breit)
##   --hdri=<name>       anderes Umgebungslicht aus <REF>/hdri/<name>.hdr · --hdri=spiel nimmt den echten Himmel des Spiels (sky.gd, --stunde=14.5)
##   --fein=1            Kantenglättung 4x statt 2x (langsamer, für Belegbilder)
##   --hell=1.0          Belichtung, malnehmen · --dreh=0  Umgebung drehen (Grad) · --sonne=1.0  Sonnenstaerke malnehmen
##   --bike --t=auspuff:sport --farbe=#… --lack2=#… --felge=#… --sitz=#… --finish=metallic --schmutz=0.35   ueberschreiben die JSON
##   --ref=<ordner>      Anschauungsordner (Standard REF). Fotos und HDRIs liegen NIE im Projekt.
##   --ohnefoto=1        kein Foto noetig: nur Spielbild (freie Kamera mit Fotolicht)
## Aufbau <name>.json (alle Laengen mm, Moped-Koordinaten wie in blender/MOPED_BAUEN.md: x rechts, y vorn, z oben):
##   foto  Pfad (oder relativ zu <REF>) · wh [Breite, Hoehe] in Pixeln, auf die sich f bezieht · f Brennweite in Pixeln · rv Drehvektor (Rodrigues, OpenCV: x rechts, y unten, z nach vorn) · C Kameraort
##   frei: ausschnitt [x0,y0,x1,y1] · bike · farben {…} · teile {slot: id} · lenk Grad (+ = rechts) · susp [vorn, hinten] mm · licht true · hdri · dreh · hell · sonne · schmutz · glas_an true
##         boden {tex, masstab (m je Kachel), z (mm), n [nx,ny,nz], farbe} · grund "himmel"|"#rrggbb"
## Einmessen (Passpunkte und Radkreise -> JSON):  python3 <REF>/kameras/einmessen.py   (Anleitung im Kopf dort)
const REF := "/tmp/claude-0/s/774785565310/scratchpad/ref/"
var a := {}; var ref := REF; var vp: SubViewport; var w: Node3D; var env: Environment; var cam: Camera3D; var v: Node3D; var bo: MeshInstance3D; var so: DirectionalLight3D; var _hdri := "?"; var himmel: Node3D
func _initialize() -> void: _los.call_deferred()
func _vec(q: Array) -> Vector3: return Vector3(q[0], q[2], -q[1])                      ## Moped mm-Achsen -> Godot-Achsen
func _los() -> void:
	for s in OS.get_cmdline_user_args(): var q := s.trim_prefix("--").split("=", true, 1); a[q[0]] = q[1] if q.size() > 1 else "1"
	ref = str(a.get("ref", REF)).trim_suffix("/") + "/"
	vp = SubViewport.new(); vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; vp.own_world_3d = true; root.add_child(vp); w = Node3D.new(); vp.add_child(w); vp.msaa_3d = (Viewport.MSAA_4X if a.has("fein") else Viewport.MSAA_2X); vp.use_debanding = true; vp.anisotropic_filtering_level = Viewport.ANISOTROPY_16X; vp.positional_shadow_atlas_size = 2048; vp.mesh_lod_threshold = .3
	_umgebung(); cam = Camera3D.new(); w.add_child(cam); cam.make_current(); v = load("res://scripts/bike/bike_visual.gd").new(); w.add_child(v)
	for n in str(a.get("kamera", "s51_rechts")).split(",", false):
		var p := ref + "kameras/" + n + ".json"; if n.contains("/"): p = n
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if not j is Dictionary: printerr("Kamera nicht lesbar: ", p); continue
		await _aufnahme(n.get_file().trim_suffix(".json"), j)
	quit()
func _umgebung() -> void:                                                      ## Tonemapping und Bildeffekte wie scripts/world/sky.gd, Stufe hoch
	env = Environment.new(); env.background_mode = Environment.BG_SKY; env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_agx_contrast = 1.22; env.tonemap_agx_white = 12.0; env.ssao_enabled = true; env.ssao_radius = .5; env.ssao_intensity = 2.2; env.ssao_power = 1.35; env.ssao_light_affect = .06; env.ssao_ao_channel_affect = .4
	env.ssr_enabled = true; env.ssr_max_steps = 56; env.ssr_fade_in = .1; env.ssr_fade_out = 2.0; env.ssr_depth_tolerance = .35; env.glow_enabled = true; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN; env.glow_intensity = .30; env.glow_hdr_threshold = 2.1; env.glow_hdr_scale = 1.6
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, .5, 2, 60.0, 260.0); var we := WorldEnvironment.new(); we.environment = env; w.add_child(we)
	so = DirectionalLight3D.new(); so.shadow_enabled = true; so.directional_shadow_max_distance = 9.0; so.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL; so.shadow_bias = .02; so.shadow_normal_bias = .6; so.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY; w.add_child(so)
	RenderingServer.directional_shadow_atlas_set_size(4096, true); RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	bo = MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); pm.subdivide_width = 1; bo.mesh = pm; w.add_child(bo)
## Umgebungsbild laden: hellste Stelle suchen, bei Sonne die Scheibe aus dem Bild nehmen (die macht das Richtungslicht mit Schatten), sonst doppelt
func _licht(j: Dictionary) -> void:
	var n := str(a.get("hdri", j.get("hdri", "urban_courtyard_02"))); var dreh := deg_to_rad(float(a.get("dreh", j.get("dreh", 0.0)))); var fak := float(a.get("sonne", 1.0)) * float(j.get("sonne", 1.0))
	if n == "spiel": await _spielhimmel(); return
	env.sky_rotation = Vector3(0, dreh, 0)
	if n != _hdri:
		_hdri = n; var im := Image.load_from_file(ref + "hdri/" + n + ".hdr"); if im == null: printerr("HDRI fehlt: ", n); return
		im.convert(Image.FORMAT_RGBF); var k := im.duplicate() as Image; k.resize(256, 128, Image.INTERPOLATE_TRILINEAR); var best := 0.0; var ort := Vector2i(); var mittel := 0.0; var ges := 0.0
		for y in 64:
			var ge := sin((y + .5) / 128.0 * PI)
			for x in 256: var l := k.get_pixel(x, y).get_luminance(); mittel += l * ge; ges += ge; if l > best: best = l; ort = Vector2i(x, y)
		mittel /= ges; var sonnig := best > mittel * 25.0; var summe := Color(0, 0, 0)
		if sonnig:                                                              # Sonne ausschneiden, Energie merken
			var s := im.get_width() / 256; var grenze := mittel * 9.0; var c := Vector2i(ort.x * s, ort.y * s); var raum := TAU / im.get_width() * PI / im.get_height()
			for y in range(maxi(0, c.y - 9 * s), mini(im.get_height(), c.y + 9 * s)):
				for x in range(c.x - 9 * s, c.x + 9 * s):
					var xx := posmod(x, im.get_width()); var p := im.get_pixel(xx, y); var l := p.get_luminance()
					if l > grenze: summe += (p - p * (grenze / l)) * raum * sin((y + .5) / im.get_height() * PI); im.set_pixel(xx, y, p * (grenze / l))
		var sm := PanoramaSkyMaterial.new(); im.generate_mipmaps(); sm.panorama = ImageTexture.create_from_image(im); var sky := Sky.new(); sky.sky_material = sm; sky.radiance_size = Sky.RADIANCE_SIZE_256; sky.process_mode = Sky.PROCESS_MODE_QUALITY; env.sky = sky
		var ph := (ort.x + .5) / 256.0 * TAU; var th := (ort.y + .5) / 128.0 * PI; var ri := Vector3(-sin(ph) * sin(th), cos(th), cos(ph) * sin(th)) * Vector3(1, 1, 1); so.set_meta("richtung", ri)
		so.set_meta("sonnig", sonnig); so.set_meta("mittel", mittel); so.set_meta("energie", summe)
		print("Licht %s: Mittel %.2f, Spitze %.0f, %s, Sonne %s, Energie %.2f" % [n, mittel, best, "sonnig" if sonnig else "bedeckt", ri, summe.get_luminance()])
	var sonnig2: bool = so.get_meta("sonnig"); var r: Vector3 = Basis(Vector3.UP, dreh) * (so.get_meta("richtung") as Vector3)
	if not sonnig2: r = (r * Vector3(1, .35, 1) + Vector3(0, 1.3, 0)).normalized()                             # bedeckt: weiches Licht von oben, nur fuer den Schatten unter dem Moped
	so.look_at_from_position(r * 5.0, Vector3.ZERO, Vector3.UP if absf(r.y) < .98 else Vector3.RIGHT); var e: Color = so.get_meta("energie")
	so.light_energy = (e.get_luminance() / PI if sonnig2 else float(so.get_meta("mittel")) * .55) * fak; so.light_color = (e / maxf(e.r, maxf(e.g, e.b))).linear_to_srgb() if sonnig2 else Color(.96, .98, 1.0); so.light_angular_distance = .55 if sonnig2 else 14.0; so.light_specular = 1.0 if sonnig2 else 0.0
	env.tonemap_exposure = float(a.get("hell", 1.0)) * float(j.get("hell", 1.0)) * .42 / maxf(.02, float(so.get_meta("mittel")) + so.light_energy * .30)
func _spielhimmel() -> void:                                                   ## der echte Himmel des Spiels, ohne Stadt
	if himmel == null:
		for x in w.get_children(): if x is WorldEnvironment: x.queue_free()
		so.visible = false; himmel = load("res://scripts/world/sky.gd").new(); w.add_child(himmel); root.get_node("Game").camera = cam
		if himmel.has_method("build"): await himmel.build(w)
	root.get_node("Events").time_changed.emit(float(a.get("stunde", 14.5)))
	for i in 12: vp.render_target_update_mode = SubViewport.UPDATE_ONCE; await process_frame
func _boden(b: Dictionary) -> void:
	var n := str(b.get("tex", "concrete_pavers_02")); var m := StandardMaterial3D.new(); var d := "res://assets/textures/ph/" + n + "/"; var s := 1.0 / float(b.get("masstab", 2.0)); m.albedo_texture = load(d + "diff.jpg"); m.normal_enabled = true; m.normal_texture = load(d + "nor_gl.jpg"); m.normal_scale = 1.2
	m.roughness_texture = load(d + "arm.jpg"); m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN; m.ao_enabled = true; m.ao_texture = load(d + "arm.jpg"); m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED; m.albedo_color = Color.from_string(str(b.get("farbe", "#ffffff")), Color.WHITE)
	m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * s; m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC; bo.material_override = m
	var nn := _vec(b.get("n", [0, 0, 1])).normalized(); bo.basis = Basis(Quaternion(Vector3.UP, nn)); bo.position = Vector3(0, float(b.get("z", 0.0)) * .001, 0)
## OpenCV-Kamera -> Godot, auch fuer Ausschnitte (schiefer Sichtkegel)
func _kamera(j: Dictionary, z: PackedFloat32Array) -> void:
	var rv := Vector3(j.rv[0], j.rv[1], j.rv[2]); var R := Basis(rv.normalized(), rv.length()) if rv.length() > 1e-9 else Basis.IDENTITY; var t := R.transposed()      # Zeilen von R = Kameraachsen in Mopedkoordinaten
	var A := func(q: Vector3) -> Vector3: return Vector3(q.x, q.z, -q.y)
	cam.transform = Transform3D(Basis(A.call(t.x), -A.call(t.y), -A.call(t.z)), _vec(j.C) * .001); cam.keep_aspect = Camera3D.KEEP_HEIGHT
	var f := float(j.f); var cx := float(j.wh[0]) * .5; var cy := float(j.wh[1]) * .5; var n := .05; cam.set_frustum((z[3] - z[1]) / f * n, Vector2(((z[0] + z[2]) * .5 - cx) / f * n, -((z[1] + z[3]) * .5 - cy) / f * n), n, 400.0)
func _moped(j: Dictionary) -> void:
	var t: Dictionary = (j.get("teile", {}) as Dictionary).duplicate(); for q in str(a.get("t", "")).split(",", false): t[q.get_slice(":", 0)] = q.get_slice(":", 1)
	var f: Dictionary = {lack = "#c2301c", lack2 = "#b9bcc0", felge = "#d0d0d0", sitz = "#171717", finish = ""}; f.merge(j.get("farben", {}), true); for k in ["lack2", "felge", "sitz", "finish"]: if a.has(k): f[k] = a[k]
	if a.has("farbe"): f.lack = a.farbe
	v.setup(str(a.get("bike", j.get("bike", "s51"))), {parts = t, colors = f}); v.licht(bool(j.get("licht", false)) or a.has("licht"))
	if a.has("schmutz") or j.has("schmutz"):
		for m: Material in v.mats.values(): if m is ShaderMaterial: (m as ShaderMaterial).set_shader_parameter("schmutz", float(a.get("schmutz", j.get("schmutz", .35))))
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); st.engine_on = false; st.headlight = bool(j.get("licht", false)) or a.has("licht"); st.steer = deg_to_rad(float(a.get("lenk", j.get("lenk", 0.0)))); st.contact_f = true; st.contact_r = true; var su: Array = j.get("susp", [0, 0]); st.susp_f = su[0] * .001; st.susp_r = su[1] * .001; v.parken(bool(j.get("staender", true)))
	for i in 80: v.update_state(st, .05)
func _bild() -> Image:
	for i in 4: vp.render_target_update_mode = SubViewport.UPDATE_ONCE; await process_frame
	await RenderingServer.frame_post_draw; var im := vp.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); return im
func _aufnahme(name: String, j: Dictionary) -> void:
	var wh := Vector2(j.wh[0], j.wh[1]); var was := str(a.get("bilder", "spiel,paar,misch,kanten")).split(","); var out: String = a.get("out", "/tmp/claude-0/s/774785565310/scratchpad/shots/foto_"); var foto: Image = null
	_moped(j); var fein := was.has("spiel") or was.has("paar") or was.has("misch")
	if fein: _boden(j.get("boden", {})); await _licht(j)
	if not a.has("ohnefoto"):
		var fp := str(j.foto); foto = Image.load_from_file(fp if fp.begins_with("/") else ref + fp); if foto: foto.convert(Image.FORMAT_RGB8)
	var zo := str(a.get("zoom", "")); var li: Array = []
	if zo == "": var g: Array = j.get("ausschnitt", [0, 0, wh.x, wh.y]); li.append([name, PackedFloat32Array(g)])
	elif zo == "json":                                                          # Ganzbild und alle Ausschnitte aus der JSON
		li.append([name, PackedFloat32Array(j.get("ausschnitt", [0, 0, wh.x, wh.y]))])
		for k: String in j.get("zoom", {}): li.append([name + "_" + k, PackedFloat32Array(j.zoom[k])])
	else:
		for q in zo.split("+", false): var nm := q.get_slice(":", 0) if q.contains(":") else str(a.get("als", "zoom")); li.append([name + "_" + nm, PackedFloat32Array(Array((q.get_slice(":", 1) if q.contains(":") else q).split_floats(",")))])
	for e: Array in li:
		var z: PackedFloat32Array = e[1]; var br := int(a.get("breite", "1200")); var gr := Vector2i(br, roundi(br * (z[3] - z[1]) / (z[2] - z[0]))); vp.size = gr; _kamera(j, z); var o: String = out + e[0]; var fo: Image = null; var im: Image = null
		if foto: var s := foto.get_width() / wh.x; fo = foto.get_region(Rect2i(roundi(z[0] * s), roundi(z[1] * s), roundi((z[2] - z[0]) * s), roundi((z[3] - z[1]) * s))); fo.resize(gr.x, gr.y, Image.INTERPOLATE_LANCZOS)
		if fein:
			bo.visible = true; im = await _bild(); if was.has("spiel") or fo == null: im.save_png(o + "_spiel.png"); print(o + "_spiel.png")
			if fo and was.has("paar"): var b := Image.create(gr.x * 2 + 8, gr.y, false, Image.FORMAT_RGB8); b.blit_rect(fo, Rect2i(Vector2i(), gr), Vector2i()); b.blit_rect(im, Rect2i(Vector2i(), gr), Vector2i(gr.x + 8, 0)); b.save_jpg(o + "_paar.jpg", .92); print(o + "_paar.jpg")
			if fo and was.has("misch"): (await _malen(fo, im, MISCH)).save_jpg(o + "_misch.jpg", .92); print(o + "_misch.jpg")
		if fo and was.has("kanten"): (await _malen(fo, await _maske(), KANTE)).save_jpg(o + "_kanten.jpg", .92); print(o + "_kanten.jpg")
## Jedes Bauteil in eigener Farbe, ohne Licht: daraus werden die Umrisse
func _maske() -> Image:
	var alt := {}; var sh := Shader.new(); sh.code = TEILE; bo.visible = false; so.visible = false; var e2 := Environment.new(); e2.background_mode = Environment.BG_COLOR; e2.background_color = Color.BLACK; cam.environment = e2; vp.msaa_3d = Viewport.MSAA_DISABLED; vp.use_debanding = false; var nr := 0
	for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree(): continue
		nr += 1
		for i in m.mesh.get_surface_count():
			alt[[m, i]] = m.get_surface_override_material(i); var orig := m.get_active_material(i); var tm := ShaderMaterial.new(); tm.shader = sh; tm.set_shader_parameter("nr", float(nr) + i * .37); tm.set_shader_parameter("palette", 1.0 if orig == v.mats.get("teil") else 0.0); m.set_surface_override_material(i, tm)
	var im := await _bild()
	for q: Array in alt: (q[0] as MeshInstance3D).set_surface_override_material(q[1], alt[q])
	cam.environment = null; so.visible = himmel == null; bo.visible = true; vp.msaa_3d = (Viewport.MSAA_4X if a.has("fein") else Viewport.MSAA_2X); vp.use_debanding = true; return im
func _malen(x: Image, y: Image, code: String) -> Image:                       ## zwei Bilder mit einem 2D-Shader verrechnen
	var q := SubViewport.new(); q.size = x.get_size(); q.disable_3d = true; q.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(q); var t := TextureRect.new(); t.texture = ImageTexture.create_from_image(x); var m := ShaderMaterial.new(); m.shader = Shader.new(); m.shader.code = code; m.set_shader_parameter("b", ImageTexture.create_from_image(y)); t.material = m; q.add_child(t)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw; var im := q.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); q.queue_free(); return im
const MISCH := """shader_type canvas_item; uniform sampler2D b; void fragment(){ COLOR = vec4(mix(texture(TEXTURE, UV).rgb, texture(b, UV).rgb, 0.5), 1.0); }"""
const KANTE := """shader_type canvas_item; uniform sampler2D b : filter_nearest;
void fragment(){ vec2 p = 1.0 / vec2(textureSize(b, 0)); vec3 m = texture(b, UV).rgb; float d = 0.0; vec3 h = m; for (int i = 0; i < 4; i++) { vec2 o = i == 0 ? vec2(1.0, 0.0) : (i == 1 ? vec2(0.0, 1.0) : (i == 2 ? vec2(-1.0, 0.0) : vec2(0.0, -1.0))); vec3 n = texture(b, UV + o * p).rgb; d = max(d, length(n - m)); h = max(h, n); }
	COLOR = vec4(mix(texture(TEXTURE, UV).rgb, mix(vec3(0.0, 1.0, 1.0), h / max(max(h.r, h.g), max(h.b, 0.01)), 0.75), step(0.03, d)), 1.0); }"""
const TEILE := """shader_type spatial; render_mode unshaded, cull_back, fog_disabled; uniform float nr; uniform float palette; varying flat float f;
void vertex(){ f = nr * 7.13 + palette * floor(COLOR.a * 255.0 + 0.5) * 3.71; }
void fragment(){ ALBEDO = 0.25 + 0.75 * fract(vec3(f * 0.6180, f * 0.3247 + 0.33, f * 0.7549 + 0.66)); }"""
