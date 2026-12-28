extends SceneTree
## Studioaufnahmen der Mopeds.  tools/run.sh 1600x900 --script res://dev/moped_studio.gd -- --bike=s51 --bilder=rechts,vorn34 --out=/tmp/s51_ [--t=auspuff:resonanz,zylinder:90] [--farbe=#c8281e] [--lack2=#b9bcc0] [--finish=metallic] [--licht] [--nacht] [--pose=steer:.4,susp_f:.05] [--stand=0]
## Bilder: rechts links vorn34 vorn34l hinten34 hinten34l motor motorl cockpit tank heck rad vorn oben, varianten (Ausbau aller Slots), abgas abgasl kruemmer heckl heckn
## --serie=kruemmer:stock+sport+titan  jede Variante einmal am ganzen Moped, alle Bilder in EINEN Bogen (--spalten=2, --breite=800); gemischt: --serie=auspuff:hoch,kruemmer:titan+auspuff:kurz
## --kam=nah:x:y:z:zx:zy:zz:winkel+...  eigene Bildnamen; --altnetze=<ordner>  Teile von dort statt aus zub/ (Vergleich vorher/nachher ohne Import)
## --glut=1  Kruemmer glueht · --pruefen  Vertragspruefung ohne Bild (alle Katalog-Varianten, Marker, Ursprung)
const A := {
	endtopf = [Vector3(.72, .46, 1.45), Vector3(.13, .25, .74), 27.0], abgas = [Vector3(1.75, .55, -.35), Vector3(.10, .33, .27), 34.0], abgasl = [Vector3(-1.75, .50, -.30), Vector3(-.10, .33, .27), 34.0], kruemmer = [Vector3(1.05, .46, -.72), Vector3(.05, .24, -.08), 27.0], heckl = [Vector3(-.95, .80, 1.95), Vector3(0, .50, .76), 33.0], heckn = [Vector3(.10, .62, 2.35), Vector3(0, .52, .80), 27.0],
	rechts = [Vector3(3.9, .72, 0), Vector3(0, .58, .02), 28.0], links = [Vector3(-3.9, .72, 0), Vector3(0, .58, .02), 28.0],
	vorn34 = [Vector3(2.15, 1.02, -2.45), Vector3(0, .52, .0), 36.0], vorn34l = [Vector3(-2.15, .85, -2.45), Vector3(0, .52, .0), 36.0], hinten34 = [Vector3(2.1, 1.15, 2.55), Vector3(0, .50, .04), 36.0], hinten34l = [Vector3(-2.1, .95, 2.55), Vector3(0, .50, .04), 36.0],
	motor = [Vector3(1.15, .60, -.50), Vector3(.02, .37, .02), 34.0], motorl = [Vector3(-1.15, .62, -.52), Vector3(-.02, .36, .04), 34.0], cockpit = [Vector3(-.02, 1.46, .52), Vector3(.0, .93, -.32), 52.0], tank = [Vector3(1.0, 1.22, -.72), Vector3(0, .74, .0), 34.0],
	heck = [Vector3(.85, .95, 1.75), Vector3(0, .56, .72), 36.0], rad = [Vector3(1.0, .52, -1.25), Vector3(0, .32, -.58), 36.0], vorn = [Vector3(.35, .95, -2.7), Vector3(0, .58, -.2), 34.0], kupplung = [Vector3(-.62, .40, -.16), Vector3(-.05, .33, -.02), 30.0], tacho = [Vector3(.06, 1.30, .02), Vector3(.074, .98, -.33), 26.0], deckel = [Vector3(.85, .62, .28), Vector3(.06, .52, .18), 34.0], kegel = [Vector3(.7, 1.75, 3.0), Vector3(0, .35, -3.5), 58.0], oben = [Vector3(.9, 2.3, -.5), Vector3(0, .6, 0), 40.0]}
var _kam := {}
func _initialize() -> void: _los.call_deferred()
func _blick(b: String) -> Array: return _kam.get(b, A.get(b, A.vorn34))
func _alte_netze(o: String) -> void:
	for f in DirAccess.get_files_at(o):
		if not f.ends_with(".glb"): continue
		var d := GLTFDocument.new(); var z := GLTFState.new(); if d.append_from_file(o.path_join(f), z) != OK: print("nicht lesbar: ", f); continue
		var k := d.generate_scene(z); var ps := PackedScene.new(); ps.pack(k); load("res://scripts/bike/bike_visual.gd").Zub._netze[f.get_basename()] = ps; k.free()
func _los() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for q in str(a.get("kam", "")).split("+", false): var z := q.split(":"); _kam[z[0]] = [Vector3(float(z[1]), float(z[2]), float(z[3])), Vector3(float(z[4]), float(z[5]), float(z[6])), float(z[7])]
	if a.has("altnetze"): _alte_netze(str(a.altnetze))
	if a.has("pruefen"): quit(await _pruefen(str(a.get("bike", "s51")))); return
	var nacht := a.has("nacht"); var w := Node3D.new(); root.add_child(w); root.msaa_3d = Viewport.MSAA_2X if not a.has("fein") else Viewport.MSAA_4X; RenderingServer.global_shader_parameter_set("night", 1.0 if nacht else 0.0)
	var env := Environment.new(); var sky := Sky.new(); var sm := ShaderMaterial.new(); sm.shader = Shader.new(); sm.shader.code = HIMMEL; sm.set_shader_parameter("k", .05 if nacht else 1.0); sky.sky_material = sm; sky.radiance_size = Sky.RADIANCE_SIZE_256; sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.sky = sky; env.background_mode = Environment.BG_COLOR; env.background_color = Color(.115, .12, .13) if not nacht else Color(.01, .011, .014); env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_exposure = 1.0; env.ssao_enabled = true; env.ssao_radius = .35; env.ssao_intensity = 1.6; env.glow_enabled = true; env.glow_intensity = .35; env.glow_hdr_threshold = 1.3
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we)
	if not nacht:
		var so := DirectionalLight3D.new(); so.rotation = Vector3(-.95, .75, 0); so.light_energy = .9; so.shadow_enabled = true; so.directional_shadow_max_distance = 9.0; so.light_angular_distance = .5; so.shadow_blur = 1.0; so.shadow_bias = .035; so.shadow_normal_bias = 1.1;      # wie im Spiel (sky.gd), sonst Punktmuster auf duennen Schalen
		w.add_child(so)
	var bo := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); bo.mesh = pm; var bm := ShaderMaterial.new(); bm.shader = Shader.new(); bm.shader.code = BODEN; bm.set_shader_parameter("rand", env.background_color); bm.set_shader_parameter("grund", .16 if nacht else .055); if nacht: bm.shader.code = BODEN.replace("smoothstep(2.0, 7.5,", "smoothstep(14.0, 20.0,").replace("0.30, 1.0, r", "0.75, 1.0, r"); bo.material_override = bm; w.add_child(bo)
	var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); w.add_child(v); var id: String = a.get("bike", "s51"); var teile := {}
	for q in str(a.get("t", "")).split(",", false): teile[q.get_slice(":", 0)] = q.get_slice(":", 1)
	var farb := {lack = a.get("farbe", "#c2301c"), lack2 = a.get("lack2", "#b9bcc0"), felge = a.get("felge", "#d0d0d0"), sitz = a.get("sitz", "#171717"), finish = a.get("finish", "")}
	if a.has("motor"): farb.motor = a.motor
	v.setup(id, {parts = teile, colors = farb}); if a.has("licht") or nacht: v.licht(true)
	if a.has("pose"):
		var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); st.headlight = nacht or a.has("licht"); st.engine_on = false
		for q in str(a.pose).split(",", false): st.set(q.get_slice(":", 0), float(q.get_slice(":", 1)))
		for i in 60: v.update_state(st, .05)
		v.model.position.y = -float(st.susp_f + st.susp_r) * .5; v.model.rotation.x = atan2(float(st.susp_r) - float(st.susp_f), 1.21)
	var cam := Camera3D.new(); cam.near = .03; w.add_child(cam); cam.make_current(); var out: String = a.get("out", "/tmp/moped_"); var tri := 0; var fl := 0
	for n in v.model.find_children("*", "MeshInstance3D", true, false):
		if not n.is_visible_in_tree(): continue
		if not n.mesh is ArrayMesh: continue
		fl += n.mesh.get_surface_count(); for i in n.mesh.get_surface_count(): tri += n.mesh.surface_get_array_index_len(i) / 3
	print("sichtbar: %d Dreiecke, %d Flaechen" % [tri, fl])
	if a.has("glut") and "_glut" in v: v._glut = float(a.glut); v._glut_zeigen()
	if a.has("serie"):                                                        # mehrere Boegen in einem Lauf: --serie=A|B --bilder=x|y
		var sn := str(a.serie).split("|"); var bn := str(a.get("bilder", "heck")).split("|")
		for i in sn.size(): var a2 := a.duplicate(); a2.serie = sn[i]; a2.bilder = bn[mini(i, bn.size() - 1)]; await _serie(v, cam, out + ("" if sn.size() == 1 else "%d_" % (i + 1)), a2, teile, farb)
		quit(); return
	for b in str(a.get("bilder", "rechts,vorn34")).split(","):
		if b == "varianten": await _varianten(v, cam, out, w); continue
		var c: Array = _blick(b); cam.fov = c[2]; cam.look_at_from_position(c[0], c[1]); await _foto(out + b + ".png")
	quit()
func _foto(p: String) -> void:
	var t := Time.get_ticks_msec()
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	print(Time.get_ticks_msec() - t, " ms"); root.get_texture().get_image().save_png(p); print("%s  Zeichenaufrufe %d  Dreiecke %d" % [p, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
## Vertragspruefung: Pflichtknoten, Marker, Ruhelagen, jede Katalog-Variante einmal eingebaut und bewegt.  godot --headless --path game --script res://dev/moped_studio.gd -- --pruefen --bike=s51
const PFLICHT := ["frame", "steer", "fork_lower", "wheel_f", "swingarm", "wheel_r", "kickstand", "kickstarter", "gear_lever", "brake_pedal", "auslass", "flansch", "ik_seat", "ik_hand_l", "ik_hand_r", "ik_foot_l", "ik_foot_r", "ik_pass_seat", "ik_pass_foot_l", "ik_pass_foot_r", "ik_pass_hand_l", "ik_pass_hand_r", "fx_exhaust", "light_head", "light_tail", "cam_fp", "speedo",
	"anb_kennzeichen", "anb_kennzeichen_seite", "anb_ruecklicht", "anb_blinker_vl", "anb_blinker_vr", "anb_blinker_hl", "anb_blinker_hr", "anb_gepaeck", "anb_verkleidung", "anb_verkleidung_rahmen", "anb_bug", "anb_spoiler", "anb_griff_l", "anb_griff_r", "anb_raste_l", "anb_raste_r", "anb_buegel", "anb_tacho", "anb_deko", "anb_extra"]
## Was ein Fahrzeug von Bauart her nicht hat. Jetforce: zwei Handbremsen und Automatik, also keine Fusshebel; Licht fest in der Front, nicht am Lenker; Motor hinter der Verkleidung
const BAUART := {jet = {knoten = ["gear_lever", "brake_pedal", "light_head"], verdeckt = ["zylinder", "vergaser", "scheinwerfer"]}}
func _pruefen(id: String) -> int:
	await process_frame
	var f: Array[String] = []; var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); root.add_child(v); v.setup(id, {}); var kn: Dictionary = v.kn; var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); st.rpm = 5000.0; st.speed = 9.0
	if not ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % id): print("FEHLER: %s.glb fehlt" % id); return 1
	var bau: Dictionary = BAUART.get(id, {})
	for k: String in PFLICHT: if not kn.has(k) and not k in bau.get("knoten", []): f.append("Knoten fehlt: " + k)
	for k: String in ["griffe", "fussrasten", "tacho", "ruecklicht", "blinker", "gepaeck", "kruemmer", "auspuff"]: if not kn.keys().any(func(x: String) -> bool: return x.begins_with(k + "__stock")): f.append("Serienteil fehlt: %s__stock" % k)
	for q: Array in [["steer", ["ik_hand_l", "ik_hand_r", "light_head", "fork_lower"]], ["wheel_f", []], ["wheel_r", []]]: for k: String in q[1]: if kn.has(k) and not k in bau.get("knoten", []) and not (k == "light_head" and kn.has("swing_f")) and not (kn[q[0]] as Node).is_ancestor_of(kn[k]): f.append("%s muss unter %s haengen" % [k, q[0]])
	for k: String in ["wheel_f", "wheel_r"]:
		if kn.has(k): var o: Vector3 = v._im_modell(kn[k]).origin; if absf(o.x) > .002 or o.y < .15 or o.y > .35: f.append("%s sitzt falsch: %s" % [k, o])
	var g: Node = root.get_node_or_null("Game"); var n := 0
	if g:
		for t: Dictionary in g.catalog.get("parts", []):
			if not id in t.get("fits", []) or str(t.get("visual", "")) == "" or not t.slot in v.SLOTS: continue
			var vi := str(t.visual); v.setup(id, {parts = {t.slot: t.id}}); n += 1
			for i in 3: st.wheel_f += .3; st.susp_f = .05 * i; st.susp_r = .04 * i; v.update_state(st, .016)
			var zeigt := str(v.varianten.get(t.slot, "")); if zeigt != vi and (zeigt == "" or not str(t.id).begins_with(zeigt)): f.append("%s: Variante %s:%s fehlt (zeigt %s)" % [t.id, t.slot, vi, v.varianten.get(t.slot, "")])
			var netze := 0; for k: String in kn: if k.begins_with(str(t.slot) + "__") and (kn[k] as Node3D).is_visible_in_tree(): netze += 1
			if v.anbau and v.anbau.has_method("teile"): netze += v.anbau.teile(t.slot).size()
			if vi != "ohne" and netze == 0 and not t.slot in bau.get("verdeckt", []) and not (vi == "stock" and int(t.price) == 0): f.append("%s: nichts zu sehen (%s:%s)" % [t.id, t.slot, vi])
			if t.slot == "auspuff" and v.marker("fx_exhaust") == kn.get("fx_exhaust") and vi != "stock": f.append("fx_exhaust__%s fehlt" % vi)
	if kn.has("flansch"):
		for k: String in kn:
			if not (k.begins_with("kruemmer__") or k.begins_with("auspuff__")) or not kn[k] is MeshInstance3D: continue
			var bb: AABB = v._im_modell(kn[k]) * (kn[k] as MeshInstance3D).get_aabb(); if not bb.grow(.004).has_point(v._im_modell(kn.flansch).origin): f.append("%s erreicht den Flansch nicht" % k)
	print("%s: %d Katalogteile eingebaut, %d Fehler" % [id, n, f.size()]); for x in f: print("  FEHLER ", x)
	return 1 if f.size() else 0
## Bogen: mehrere Ausstattungen am ganzen Moped
func _serie(v: Node3D, cam: Camera3D, out: String, a: Dictionary, grund: Dictionary, farb: Dictionary) -> void:
	var bilder: Array[Image] = []; var slot := ""; var br := int(a.get("breite", "800"))
	for q in str(a.serie).split("+", false):
		var t := grund.duplicate()
		for r in q.split(",", false):
			if r.contains(":"): slot = r.get_slice(":", 0)
			t[slot] = r.get_slice(":", 1) if r.contains(":") else r
		v.setup(v.bike, {parts = t, colors = farb}); if a.has("glut"): v._glut = float(a.glut); v._glut_zeigen()
		for b in str(a.get("bilder", "heck")).split(","):
			var c: Array = _blick(b); cam.fov = c[2]; cam.look_at_from_position(c[0], c[1])
			for i in 3: await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.resize(br, br * im.get_height() / im.get_width(), Image.INTERPOLATE_LANCZOS); bilder.append(im)
	var sp := int(a.get("spalten", "2")); var h := bilder[0].get_height(); var z := ceili(bilder.size() / float(sp)); var bo := Image.create(br * sp, h * z, false, Image.FORMAT_RGB8)
	for i in bilder.size(): bo.blit_rect(bilder[i], Rect2i(0, 0, br, h), Vector2i(i % sp * br, i / sp * h))
	bo.save_png(out + "serie.png"); print(out + "serie.png ", bilder.size(), " Bilder")
## Tafel: alle Varianten nebeneinander, jeweils nur der Slot sichtbar
func _varianten(v: Node3D, cam: Camera3D, out: String, w: Node3D) -> void:
	var tafel := {zylinder = ["stock", "60", "70", "90", "125"], vergaser = ["stock", "19", "21", "28"], auspuff = ["stock", "sport", "resonanz", "doppel"], lenker = ["stock", "enduro", "stummel"], sitzbank = ["stock", "hoecker", "lang"], scheinwerfer = ["stock", "led", "maske"], felgen = ["stock", "schwarz", "alu", "gold"], reifen = ["strasse", "gelaende", "slick"], daempfer = ["stock", "sport", "offroad"], bremsen = ["stock", "renn", "scheibe"], kotfluegel = ["stock", "kurz", "enduro"], extra = ["nitro", "rakete"]}
	v.visible = false; cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	for s: String in tafel:
		var ks: Array[Node3D] = []; var n: int = tafel[s].size(); var x := 0.0; var hoch := 0.0; var reihe := []
		for va: String in tafel[s]:
			var k: Node3D = load("res://scripts/bike/bike_visual.gd").new(); w.add_child(k); k.setup(v.bike, {parts = {s: va}, colors = {lack = "#c2301c", lack2 = "#b9bcc0", felge = "#d0d0d0", sitz = "#171717"}}); var bb := AABB(); var erst := true
			for m in k.model.find_children("*", "MeshInstance3D", true, false):
				var an: bool = String(m.name).begins_with(s + "__") and m.visible or (s == "felgen" and String(m.name).begins_with("reifen__strasse"))
				var hinten: bool = String(m.name).ends_with("__h") or String(m.name).ends_with("__rh")
				if s in ["felgen", "reifen", "bremsen", "kotfluegel"] and hinten: an = false
				m.layers = 1 if an and m.is_visible_in_tree() else 1 << 18
				if an and m.is_visible_in_tree(): var q: AABB = k._im_modell(m) * m.get_aabb(); bb = q if erst else bb.merge(q); erst = false
			ks.append(k); reihe.append(bb)
		var seite := s in ["auspuff", "sitzbank", "extra", "vergaser", "zylinder", "daempfer", "felgen", "reifen", "bremsen", "kotfluegel"]
		for i in n:
			var bb2: AABB = reihe[i]; var br := bb2.size.z if seite else bb2.size.x; ks[i].position = Vector3(0, 0, -(x + br * .5) - bb2.get_center().z) if seite else Vector3(x + br * .5 - bb2.get_center().x, 0, 0); x += br * 1.12; hoch = maxf(hoch, bb2.size.y)
		var mi: Vector3 = (reihe[0] as AABB).get_center(); cam.size = maxf(hoch * 1.35, x * 9.0 / 16.0 * 1.05); cam.keep_aspect = Camera3D.KEEP_HEIGHT; cam.cull_mask = 1
		if seite: var z := Vector3(0, mi.y, -x * .5); cam.look_at_from_position(z + Vector3(3, .55, -.5), z)
		else: var z2 := Vector3(x * .5, mi.y, mi.z); cam.look_at_from_position(z2 + (Vector3(.4, .8, -3) if s == "scheinwerfer" else Vector3(.3, 1.5, 2.6)), z2)
		await _foto(out + "var_" + s + ".png"); for k in ks: k.queue_free()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE; cam.cull_mask = 0xFFFFF; v.visible = true
const HIMMEL := """shader_type sky;
uniform float k = 1.0;
float feld(vec3 d, vec3 n, vec3 u, vec2 g, float w) { float t = dot(d, n); if (t < 0.05) return 0.0; vec3 p = d / t; vec3 r = cross(u, n); vec2 q = abs(vec2(dot(p, r), dot(p, u))) - g; return smoothstep(w, -w, max(q.x, q.y)); }
void sky() {
	vec3 d = EYEDIR; vec3 c = mix(vec3(0.055, 0.057, 0.063), vec3(0.02, 0.021, 0.024), smoothstep(-0.02, 0.8, d.y));
	c = mix(c, vec3(0.030, 0.029, 0.028), smoothstep(0.0, -0.10, d.y));
	c += vec3(4.6, 4.55, 4.4) * feld(d, vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), vec2(0.26, 1.7), 0.05);
	c += vec3(1.5, 1.5, 1.5) * feld(d, normalize(vec3(0.75, 1.0, 0.0)), vec3(0.0, 0.0, 1.0), vec2(0.10, 1.4), 0.03);
	c += vec3(1.5, 1.5, 1.5) * feld(d, normalize(vec3(-0.75, 1.0, 0.0)), vec3(0.0, 0.0, 1.0), vec2(0.10, 1.4), 0.03);
	c += vec3(1.7, 1.75, 1.9) * feld(d, normalize(vec3(1.0, 0.36, -0.25)), vec3(0.0, 1.0, 0.0), vec2(1.1, 0.17), 0.05);
	c += vec3(1.5, 1.45, 1.35) * feld(d, normalize(vec3(-1.0, 0.36, 0.1)), vec3(0.0, 1.0, 0.0), vec2(1.1, 0.17), 0.05);
	c += vec3(2.0) * feld(d, normalize(vec3(0.25, 0.30, -1.0)), vec3(0.0, 1.0, 0.0), vec2(0.14, 0.50), 0.04);
	c += vec3(1.2) * feld(d, normalize(vec3(-0.2, 0.35, 1.0)), vec3(0.0, 1.0, 0.0), vec2(0.5, 0.25), 0.05);
	COLOR = c * k;
}"""
const BODEN := """shader_type spatial;
uniform vec3 rand : source_color; uniform float grund = 0.055; varying vec3 p;
void vertex() { p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { float r = smoothstep(2.0, 7.5, length(p.xz)); ALBEDO = mix(vec3(grund), vec3(0.0), r); EMISSION = rand * r; ROUGHNESS = mix(0.30, 1.0, r); SPECULAR = 0.4 * (1.0 - r); }"""
