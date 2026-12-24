extends SceneTree
## Studioaufnahmen des Teile-Bausatzes.
##   tools/run.sh 1600x900 --script res://dev/teile_studio.gd -- --out=/tmp/teile_ --bilder=hinten34,heck [--bike=s51] [--t=kennzeichen:kurz,deko:fahne] [--design=flammen] [--f1=#ffc21a] [--f2=#d42a0a]
##        [--farbe=#c2301c] [--lack2=#b9bcc0] [--finish=metallic] [--schild="071 ZWT:blau"] [--nummer=71] [--fahrt=60] [--blink=2] [--nur=teil1,teil2 --sicht=kamera (mit --tafel)] [--nacht] [--licht] [--modell=/pfad/anderes.glb] [--fein]
##   --tafel=alle|kennzeichen,deko,...   je Slot ein Bogen, jede Variante einzeln am Moped
##   --designs                            Bogen mit allen Lackdesigns · --aufbauten  Rennstrecke, Ratte, Chopper, Lieferdienst, Weltraum
##   --tag[=17.5]                         Tageslicht mit dem echten Spielhimmel (Stunde) auf Asphalt statt Studio · --federn=.06,.05 Einfederung vorn,hinten (m) · --lenk=.5
##   --pruefen                            alle Slots und Varianten auf- und abbauen, auch ohne Marker (Absturztest), ohne Bild
const VIS := "res://scripts/bike/bike_visual.gd"
const A := {rechts = [Vector3(4.1, .80, 0), Vector3(0, .62, .04), 29.0], links = [Vector3(-4.1, .80, 0), Vector3(0, .62, .04), 29.0], vorn34 = [Vector3(2.15, 1.05, -2.45), Vector3(0, .56, 0), 37.0], vorn34l = [Vector3(-2.15, 1.0, -2.45), Vector3(0, .56, 0), 37.0],
	hinten34 = [Vector3(2.1, 1.2, 2.55), Vector3(0, .56, .06), 37.0], hinten34l = [Vector3(-2.1, 1.1, 2.55), Vector3(0, .56, .06), 37.0], heck = [Vector3(.62, .80, 1.95), Vector3(0, .50, .92), 30.0], heckl = [Vector3(-.75, .72, 1.75), Vector3(0, .46, .86), 32.0], heckv = [Vector3(.0, .62, 2.2), Vector3(0, .48, .92), 24.0],
	seite = [Vector3(-1.05, .55, 1.25), Vector3(-.06, .34, .62), 30.0], cockpit = [Vector3(-.05, 1.42, .34), Vector3(.0, .94, -.34), 50.0], tank = [Vector3(1.15, 1.20, -.62), Vector3(0, .70, .02), 36.0], tankl = [Vector3(-1.15, 1.20, -.62), Vector3(0, .70, .02), 36.0], traeger = [Vector3(1.15, 1.25, 1.85), Vector3(0, .84, .84), 34.0],
	heckn = [Vector3(.42, .72, 1.62), Vector3(0, .47, .95), 27.0], hecknl = [Vector3(-.50, .66, 1.60), Vector3(0, .47, .92), 27.0], blink = [Vector3(.50, .72, 1.45), Vector3(0, .55, .95), 28.0], blinkv = [Vector3(.55, .95, -1.35), Vector3(0, .80, -.42), 30.0], seiten = [Vector3(-.70, .45, 1.05), Vector3(-.08, .33, .62), 26.0], schwingen = [Vector3(.80, .60, 1.00), Vector3(.12, .43, .56), 26.0], ladung = [Vector3(.85, 1.15, 1.75), Vector3(0, .90, .84), 34.0], turbon = [Vector3(-.70, .62, -.50), Vector3(-.10, .42, -.05), 34.0], duesen = [Vector3(.75, 1.05, 1.70), Vector3(0, .86, .90), 30.0], duesev = [Vector3(-.70, 1.15, .10), Vector3(0, .86, .84), 34.0], anzeige = [Vector3(-.02, 1.22, .02), Vector3(0, .97, -.33), 34.0],
	lackl = [Vector3(-1.25, .92, -.42), Vector3(0, .62, -.02), 31.0], vollv = [Vector3(1.15, .50, -1.75), Vector3(0, .56, -.35), 34.0], obenl = [Vector3(-.55, 1.75, .55), Vector3(0, .74, -.02), 34.0],
	deko = [Vector3(1.9, 1.20, 1.9), Vector3(0, 1.10, .95), 46.0], motorl = [Vector3(-1.05, .66, -.72), Vector3(-.06, .40, -.02), 36.0], bug = [Vector3(1.05, .42, -1.15), Vector3(0, .26, -.04), 32.0], griff = [Vector3(.72, 1.22, .22), Vector3(.27, .97, -.17), 26.0], raste = [Vector3(-.60, .44, -.28), Vector3(-.12, .245, .12), 26.0], schild = [Vector3(.10, .44, 1.42), Vector3(0, .30, 1.0), 17.0], schwinge = [Vector3(1.0, .62, 1.15), Vector3(.10, .44, .56), 30.0], oben = [Vector3(.2, 2.6, -.5), Vector3(0, .6, -.05), 34.0], wuerfel = [Vector3(-.75, 1.05, .50), Vector3(-.17, .90, -.24), 26.0]}
const TAFEL := {kennzeichen = ["heckn", ["stock", "kurz", "seitlich", "heck", "ohne"]], ruecklicht = ["blink", ["stock", "eckig", "led"]], blinker = ["blink", ["stock", "mini", "lauflicht", "ohne"]], gepaeck = ["ladung", ["stock", "ohne", "sissybar", "koffer", "lieferbox"]], verkleidung = ["vorn34", ["ohne", "windschild", "cockpit", "voll", "bugspoiler"]],
	spoiler = ["hinten34", ["ohne", "klein", "riesig"]], griffe = ["griff", ["stock", "sport", "chrom"]], fussrasten = ["raste", ["stock", "alu", "renn"]], buegel = ["motorl", ["ohne", "chrom", "schwarz"]], tacho = ["anzeige", ["stock", "digital", "drehzahl"]], deko = ["deko", ["ohne", "fuchsschwanz", "fahne", "antenne", "wuerfel"]], extra = ["ladung", ["ohne", "turbo", "nitro", "duese", "sprung", "rakete"]]}
const DSG := ["ohne", "streifen", "doppelstreifen", "flammen", "blitz", "karo", "camo", "rallye", "rost", "neon", "carbon", "heimsheim"]
const DLACK := {ohne = "#c2301c", streifen = "#2f5d3a", doppelstreifen = "#1c3f8c", flammen = "#0c0c0e", blitz = "#c2301c", karo = "#c2301c", camo = "#8d8762", rallye = "#c8281e", rost = "#4f7f86", neon = "#141620", carbon = "#141416", heimsheim = "#7a1f1c"}
const BAU := {
	rennstrecke = [{verkleidung = "voll", gepaeck = "ohne", spoiler = "klein", lenker = "stummel", sitzbank = "hoecker", griffe = "sport", fussrasten = "renn", tacho = "digital", kennzeichen = "heck", ruecklicht = "led", blinker = "lauflicht", auspuff = "resonanz", spiegel = "sport", daempfer = "sport"}, "rallye", {lack = "#c81f1a", lack2 = "#f0efe9", felge = "#e0b03a"}, {farbe = "#f4f1e8", farbe2 = "#15438f"}, "071 ZWT", "71"],
	ratte = [{deko = "fuchsschwanz", kennzeichen = "stock", verkleidung = "ohne", gepaeck = "stock", buegel = "schwarz", auspuff = "sport", griffe = "stock"}, "rost", {lack = "#5a8288", lack2 = "#74766f", felge = "#77706a"}, {}, "666 RAT", ""],
	chopper = [{gepaeck = "sissybar", lenker = "enduro", griffe = "chrom", buegel = "chrom", verkleidung = "windschild", tacho = "drehzahl", kennzeichen = "seitlich", deko = "antenne", auspuff = "doppel", fussrasten = "alu", blinker = "mini"}, "flammen", {lack = "#101014", lack2 = "#101014", felge = "#dedede"}, {}, "115 LOW", ""],
	lieferdienst = [{gepaeck = "lieferbox", deko = "fahne", verkleidung = "windschild", buegel = "chrom", kennzeichen = "stock", tacho = "stock", ruecklicht = "eckig"}, "heimsheim", {lack = "#d9480f", lack2 = "#f1ead9", felge = "#d0d0d0"}, {farbe = "#f7f0e0", farbe2 = "#ffd21f"}, "712 HAM", "7"],
	weltraum = [{extra = "duese", spoiler = "riesig", verkleidung = "cockpit", tacho = "digital", ruecklicht = "led", blinker = "lauflicht", griffe = "sport", unterlicht = "lila", kennzeichen = "kurz", gepaeck = "stock", lenker = "stummel", deko = "wuerfel", fussrasten = "renn"}, "neon", {lack = "#20222c", lack2 = "#15161c", felge = "#202024"}, {}, "777 UFO", ""]}
var w: Node3D; var cam: Camera3D; var schrift: Label; var a := {}; var env: Environment

func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if a.has("modell"): _modell_datei(str(a.modell))
	var nacht := a.has("nacht"); w = Node3D.new(); root.add_child(w); root.msaa_3d = Viewport.MSAA_4X if a.has("fein") else Viewport.MSAA_2X; RenderingServer.global_shader_parameter_set("night", 1.0 if nacht else 0.0)
	if a.has("pruefen"): await _pruefen(); quit(); return
	if a.has("tag"): _tageslicht(float(a.tag) if a.tag != "1" else 16.0)
	env = Environment.new(); var sky := Sky.new(); var sm := ShaderMaterial.new(); sm.shader = Shader.new(); sm.shader.code = HIMMEL; sm.set_shader_parameter("k", .05 if nacht else 1.0); sky.sky_material = sm; sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky; env.background_mode = Environment.BG_COLOR; env.background_color = Color(.115, .12, .13) if not nacht else Color(.01, .011, .014); env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_exposure = 1.15; env.ssao_enabled = true; env.ssao_radius = .12; env.glow_enabled = true; env.glow_intensity = .5; env.glow_hdr_threshold = 1.2
	var we := WorldEnvironment.new(); we.environment = env; if not a.has("tag"): w.add_child(we)
	if not nacht and not a.has("tag"):
		var so := DirectionalLight3D.new(); so.rotation = Vector3(-.95, .75, 0); so.light_energy = .9; so.shadow_enabled = true; so.directional_shadow_max_distance = 9.0; so.light_angular_distance = 2.5; so.shadow_blur = 1.5; w.add_child(so)
	var bo := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); bo.mesh = pm; var bm := ShaderMaterial.new(); bm.shader = Shader.new(); bm.shader.code = BODEN; bm.set_shader_parameter("rand", env.background_color); bo.material_override = bm; w.add_child(bo)
	if a.has("tag"): var am := StandardMaterial3D.new(); am.albedo_color = Color(.27, .265, .255); am.roughness = .93; var nt := NoiseTexture2D.new(); nt.width = 512; nt.height = 512; nt.seamless = true; nt.as_normal_map = true; nt.bump_strength = 5.0; var fn := FastNoiseLite.new(); fn.frequency = .11; nt.noise = fn; am.normal_enabled = true; am.normal_texture = nt; am.normal_scale = .7; am.uv1_scale = Vector3(90, 90, 90); bo.material_override = am
	cam = Camera3D.new(); cam.near = .03; w.add_child(cam); cam.make_current(); var cl := CanvasLayer.new(); root.add_child(cl); schrift = Label.new(); schrift.position = Vector2(24, 16); schrift.add_theme_font_size_override("font_size", 40); cl.add_child(schrift); schrift.visible = false
	var out: String = a.get("out", "/tmp/teile_"); var sch := str(a.get("schild", "071 ZWT:blau"))
	if a.has("tafel"):
		var l: Array = TAFEL.keys() if a.tafel in ["1", "alle"] else Array(str(a.tafel).split(","))
		for s: String in l:
			var b: Array[Image] = []
			for va: String in TAFEL[s][1]:
				if a.has("nur") and not va in str(a.nur).split(","): continue
				var sicht: String = str(a.sicht) if a.has("sicht") else {turbo = "turbon", sprung = "schwingen", duese = "duesen", wuerfel = "wuerfel", seitlich = "seiten"}.get(va, TAFEL[s][0]); b.append(await _bild(_moped({s: va}, "ohne", {}, {}, sch, ""), sicht, "%s: %s" % [s, va]))
			_bogen(b, out + "tafel_" + s + ".png", 3)
	elif a.has("designs"):
		for si: String in str(a.get("bilder", "vorn34l")).split(","):
			var b: Array[Image] = []
			for d: String in (DSG if a.designs == "1" else Array(str(a.designs).split(","))): b.append(await _bild(_moped({}, d, {lack = DLACK[d]}, {}, sch, a.get("nummer", "")), si, d))
			_bogen(b, out + "designs_" + si + ".png", 3)
	elif a.has("aufbauten"):
		for n: String in (BAU.keys() if a.aufbauten == "1" else Array(str(a.aufbauten).split(","))):
			var q: Array = BAU[n]; var m := _moped(q[0], q[1], q[2], q[3], q[4] + ":blau", q[5])
			for si: String in str(a.get("bilder", "vorn34,hinten34l")).split(","): (await _bild(m, si, "", si == str(a.get("bilder", "vorn34,hinten34l")).split(",")[-1])).save_png(out + n + "_" + si + ".png"); print(out + n + "_" + si + ".png")
	else:
		var t := {}; for q in str(a.get("t", "")).split(",", false): t[q.get_slice(":", 0)] = q.get_slice(":", 1)
		var f := {}; for q: Array in [["farbe", "lack"], ["lack2", "lack2"], ["finish", "finish"], ["felge", "felge"]]: if a.has(q[0]): f[q[1]] = a[q[0]]
		var g := {}; if a.has("f1"): g.farbe = a.f1
		if a.has("f2"): g.farbe2 = a.f2
		var m := _moped(t, a.get("design", "ohne"), f, g, sch, a.get("nummer", "")); var bs := str(a.get("bilder", "vorn34,hinten34")).split(",")
		for b in bs: (await _bild(m, b, "", b == bs[-1])).save_png(out + b + ".png"); print(out + b + ".png")
	quit()

var himmel: Node
func _tageslicht(h: float) -> void:
	himmel = load("res://scripts/world/sky.gd").new(); w.add_child(himmel); himmel.build(w); himmel.uhr_an(false); var ev := root.get_node("Events"); ev.time_changed.emit(h); ev.weather_changed.emit("klar"); himmel.wetter_fest("klar"); himmel.sofort()

func _modell_datei(p: String) -> void:
	var d := GLTFDocument.new(); var s := GLTFState.new(); if d.append_from_file(p, s) != OK: print("Modell nicht lesbar: ", p); return
	var n := d.generate_scene(s); for k: Node in n.find_children("*", "ImporterMeshInstance3D", true, false): print("Importnetz ", k.name)
	var ps := PackedScene.new(); _eigner(n, n); ps.pack(n); ps.take_over_path("res://assets/models/mopeds/%s.glb" % a.get("bike", "s51")); set_meta("ps", ps); n.free()
func _eigner(n: Node, w_: Node) -> void: for k in n.get_children(): k.owner = w_; _eigner(k, w_)

func _moped(t: Dictionary, d: String, f: Dictionary, g: Dictionary, s: String, nr: String) -> Node3D:
	var v: Node3D = load(VIS).new(); w.add_child(v); var farb := {lack = "#c2301c", lack2 = "#b9bcc0", felge = "#d0d0d0", sitz = "#171717"}; farb.merge(f, true); var teile := t.duplicate(); teile.design = d
	v.setup(str(a.get("bike", "s51")), {parts = teile, colors = farb, design = g, kennzeichen = {text = s.get_slice(":", 0), farbe = s.get_slice(":", 1)}, startnummer = nr})
	if v.anbau: v.varianten.design = d; v.anbau.design(d, g)
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); var kmh := float(a.get("fahrt", "0")); st.speed = kmh / 3.6; st.velocity = Vector3(0, 0, -st.speed); st.engine_on = kmh > 0.0 or a.has("nacht"); st.rpm = 1400.0 + kmh * 85.0; st.gear = 0 if kmh == 0.0 else clampi(int(kmh / 20.0) + 1, 1, 4)
	st.headlight = a.has("nacht") or a.has("licht"); st.load = .8 if kmh > 0.0 else 0.0; st.nitro = 1.0 if a.has("schub") else 0.0; st.steer = float(a.get("lenk", "0")); st.brake_light = a.has("bremse"); var fe := str(a.get("federn", ".03,.03")).split_floats(","); st.susp_f = fe[0]; st.susp_r = fe[1]
	if a.has("blink") and v.anbau: v.anbau.vorschau_blinker = int(a.blink)                 # -1 links, 1 rechts, 2 Warnblinker
	for i in int(a.get("schritte", "110")): st.wheel_f += st.speed / .27 * .02; st.wheel_r = st.wheel_f; v.update_state(st, .02)
	if kmh == 0.0:
		v.parken(true)
		for i in 40: v._klappen(.05)
	v.model.position = Vector3(0, -.03, 0); v.model.rotation = Vector3.ZERO; return v

func _bild(v: Node3D, sicht: String, text := "", weg := true) -> Image:
	var c: Array = A.get(sicht, A.vorn34); cam.fov = c[2]; cam.look_at_from_position(c[0], c[1]); schrift.text = text; schrift.visible = text != ""; v.model.position = Vector3(0, -.03, 0)
	for i in (6 if himmel else 3): await process_frame
	await RenderingServer.frame_post_draw; var b := root.get_texture().get_image(); if weg: v.queue_free(); await process_frame
	return b

func _bogen(b: Array[Image], p: String, sp: int) -> void:
	if b.is_empty(): return
	var g := b[0].get_size(); var z := ceili(float(b.size()) / sp); var o := Image.create(g.x * sp, g.y * z, false, b[0].get_format()); for i in b.size(): o.blit_rect(b[i], Rect2i(Vector2i.ZERO, g), Vector2i(i % sp * g.x, i / sp * g.y))
	if o.get_width() > 1600: o.resize(1600, o.get_height() * 1600 / o.get_width(), Image.INTERPOLATE_LANCZOS)
	o.save_png(p); print(p)

func _pruefen() -> void:
	var n := 0; var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); st.speed = 9.0; st.velocity = Vector3(0, 0, -9); st.rpm = 5000.0
	for bild_ in [false, true]:
		var v: Node3D = load(VIS).new(); w.add_child(v); v.setup("s51", {})
		if bild_: for k: String in v.kn.keys(): if k.begins_with("anb_") or k in ["light_tail", "speedo", "swingarm", "light_head"]: v.kn.erase(k)
		for s: String in TAFEL:
			for x: String in TAFEL[s][1]:
				v.setup("s51", {parts = {s: x, "design": DSG[n % DSG.size()]}, kennzeichen = {text = ["071 ZWT", "PF ZT 71", "", "9"][n % 4], farbe = "gruen"}, startnummer = ["", "7", "071"][n % 3]}); for i in 4: v.update_state(st, .016)
				if v.anbau: v.anbau.verlust(s, true); v.anbau.verlust(s, false); v.anbau.schild("PF X 1", "blau", "gross"); v.anbau.schild("071 ZWT", "blau", "")
				n += 1
		v.queue_free(); await process_frame
	print("geprueft: ", n, " Aufbauten")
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
uniform vec3 rand : source_color; varying vec3 p;
void vertex() { p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { float r = smoothstep(2.0, 7.5, length(p.xz)); ALBEDO = mix(vec3(0.055), vec3(0.0), r); EMISSION = rand * r; ROUGHNESS = mix(0.30, 1.0, r); SPECULAR = 0.4 * (1.0 - r); }"""
