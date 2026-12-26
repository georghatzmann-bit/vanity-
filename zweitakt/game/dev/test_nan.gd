extends SceneTree
## Sucht ungueltige Bildpunkte (NaN/unendlich) im HDR-Bild, BEVOR die Nachbearbeitung sie zudeckt.
## Warum: Im Film vom 26.12. wurden Helm, Jacke und Lack ab Bild 108 schlagartig schwarz und gestreift. Ein Grashalm ohne Hoehe gab einen einzigen ungueltigen Punkt aus. Den nahm
## die Spiegel-Sonde des Mopeds auf (bike/moped_sonde.gd), und damit war alles ungueltig, was spiegelt. Im Bild selbst sah man den Punkt nie: post.gd deckt einzelne zu.
##   tools/run.sh 256x256 --fixed-fps 30 --script res://dev/test_nan.gd -- [--nur=sonde,himmel,welt]
##   --nur=sonde    Buehne mit echter Sonde und sechs Stoffen. Ein vergifteter Kasten auf der Gras-Ebene darf nichts anrichten; auf der normalen Ebene MUSS er auffallen (Gegenprobe).
##   --nur=himmel   Himmel, Wolkenbilder und Klarlack-Kugeln [--sek=10] [--uhr=15.5] [--wetter=klar] [--raffer=0]
##   --nur=welt     Echte Welt an der Filmstelle, sechs Richtungen je Ort [--teile=nature] [--von=62] [--bis=74] [--schritt=6]; nennt bei einem Fund den schuldigen Knoten und Shader
const LAUF := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in; layout(set = 0, binding = 0) uniform sampler2D bild; layout(set = 0, binding = 1, std430) buffer B { uint m[]; } b;
void main() { ivec2 g = ivec2(gl_GlobalInvocationID.xy), s = textureSize(bild, 0); if (any(greaterThanEqual(g, s))) return; uvec3 e = floatBitsToUint(texelFetch(bild, g, 0).rgb) & 0x7F800000u; b.m[g.y * s.x + g.x] = any(equal(e, uvec3(0x7F800000u))) ? 1u : 0u; }"""
const GIFT := "shader_type spatial; uniform float n = 0.0; void fragment() { ALBEDO = vec3(0.0); EMISSION = vec3(n / n); }"
const RICHTUNG := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0)]
class Leser extends CompositorEffect:
	var d: PackedByteArray; var g := Vector2i.ZERO; var lies := false; var rd: RenderingDevice; var sh: RID; var pipe: RID; var buf: RID; var smp: RID; var gr := Vector2i.ZERO
	func _init() -> void: effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT; access_resolved_color = true
	func _render_callback(_t: int, rda: RenderData) -> void:
		var b := rda.get_render_scene_buffers() as RenderSceneBuffersRD; if b == null or not lies: return
		g = b.get_internal_size()
		if not pipe.is_valid():
			rd = RenderingServer.get_rendering_device(); var q := RDShaderSource.new(); q.language = RenderingDevice.SHADER_LANGUAGE_GLSL; q.source_compute = LAUF; var sp := rd.shader_compile_spirv_from_source(q)
			if sp.compile_error_compute != "": push_error(sp.compile_error_compute); return
			sh = rd.shader_create_from_spirv(sp); pipe = rd.compute_pipeline_create(sh); smp = rd.sampler_create(RDSamplerState.new())
		if gr != g:
			if buf.is_valid(): rd.free_rid(buf)
			gr = g; buf = rd.storage_buffer_create(g.x * g.y * 4); d = PackedByteArray()
		else: d = rd.buffer_get_data(buf)                                      # Stand des vorigen Bildes
		var u0 := RDUniform.new(); u0.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE; u0.binding = 0; u0.add_id(smp); u0.add_id(b.get_color_layer(0)); var u1 := RDUniform.new(); u1.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER; u1.binding = 1; u1.add_id(buf)
		var l := rd.compute_list_begin(); rd.compute_list_bind_compute_pipeline(l, pipe); rd.compute_list_bind_uniform_set(l, UniformSetCacheRD.get_cache(sh, 0, [u0, u1]), 0); rd.compute_list_dispatch(l, (g.x + 7) / 8, (g.y + 7) / 8, 1); rd.compute_list_end()
	func frei() -> void:
		for r: RID in [buf, pipe, sh, smp]: if r.is_valid(): rd.free_rid(r)
		buf = RID(); pipe = RID(); sh = RID(); smp = RID()

var a := {}; var l: Leser; var ck: Camera3D; var fehler := 0; var spiel: Node
func _initialize() -> void: _lauf.call_deferred()
## [Zahl der ungueltigen Punkte, erster Ort] des Bildes, das jetzt zu sehen ist
func _zaehle() -> Array:
	l.lies = true
	for i in 2: await process_frame; await RenderingServer.frame_post_draw
	l.lies = false; var n := 0; var o := Vector2i(-1, -1)
	for i in l.d.size() / 4:
		if l.d[i * 4]:
			if n == 0: o = Vector2i(i % l.g.x, i / l.g.x)
			n += 1
	if l.d.is_empty(): fehler += 1; print("FEHLER: kein Bild gelesen")
	return [n, o]
func _pruefe(ok: bool, was: String) -> void: print("%s  %s" % ["OK    " if ok else "FEHLER", was]); fehler += 0 if ok else 1
func _licht(p: Node) -> void:
	var we := WorldEnvironment.new(); var en := Environment.new(); en.background_mode = Environment.BG_COLOR; en.background_color = Color(.5, .6, .8); en.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; en.ambient_light_color = Color.WHITE; en.ambient_light_energy = .4; we.environment = en; p.add_child(we)
	var so := DirectionalLight3D.new(); so.rotation = Vector3(-.8, .6, 0); p.add_child(so)
## Chrom, Metall, matt, Helm, Jacke, Lack
func _kugeln(p: Node3D, ab: Vector3) -> void:
	var ro := [.15, .3, .9, .3, .8, .5]; var cr := [-1.0, -1.0, -1.0, .035, .42, .24]
	for i in 6:
		var k := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = .5; sm.height = 1.0; k.mesh = sm; var m := StandardMaterial3D.new(); m.albedo_color = Color(.5, .3, .2); m.metallic = 1.0 if i < 2 else 0.0; m.roughness = ro[i]
		if cr[i] >= 0.0: m.clearcoat_enabled = true; m.clearcoat = .08 if i == 4 else 1.0; m.clearcoat_roughness = cr[i]
		k.material_override = m; p.add_child(k); k.position = ab + Vector3(-1.3 + (i % 3) * 1.3, .6 - (i / 3) * 1.2, 0)

func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	spiel = root.get_node("Game"); spiel.settings = spiel.default_settings(); spiel.settings.stufe_auto = false; spiel.settings.preset = str(a.get("preset", "mittel")); spiel.state = spiel.new_state(); spiel.state.hour = float(a.get("uhr", "15.5")); spiel.state.weather = str(a.get("wetter", "klar"))
	l = Leser.new(); var c := Compositor.new(); c.compositor_effects = [l] as Array[CompositorEffect]; ck = Camera3D.new(); ck.compositor = c; ck.near = .05; ck.far = 4000.0; root.add_child(ck); ck.current = true
	for n: String in str(a.get("nur", "sonde,himmel,welt")).split(","): await call("_" + n)
	RenderingServer.call_on_render_thread(l.frei); await process_frame; await process_frame
	print("ERGEBNIS: %s" % ("OK" if fehler == 0 else "%d FEHLER" % fehler)); quit(1 if fehler else 0)

func _sonde() -> void:
	var b := Node3D.new(); root.add_child(b); _licht(b); var bo := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(300, 300); bo.mesh = pl; b.add_child(bo)
	var z := Node3D.new(); b.add_child(z); _kugeln(z, Vector3(0, 1.2, 0)); ck.fov = 50.0
	var gi := MeshInstance3D.new(); gi.mesh = BoxMesh.new(); var gs := Shader.new(); gs.code = GIFT; var gm := ShaderMaterial.new(); gm.shader = gs; gi.material_override = gm; b.add_child(gi)
	var so: Node3D = load("res://scripts/bike/moped_sonde.gd").new(); so.ziel = z; b.add_child(so); var gras: int = load("res://scripts/world/nature.gd").GRAS_EBENE
	_pruefe(so._p.all(func(p: ReflectionProbe) -> bool: return p.cull_mask & gras == 0), "Sonde nimmt die Gras-Ebene nicht auf")
	for stufe in 2:
		gi.layers = gras if stufe == 0 else 1; var n0: int = so.aufnahmen; var n := 0
		for f in 200:
			z.position.z += 10.0 / 30.0; ck.position = z.position + Vector3(0, 1.2, 5); gi.position = z.position + Vector3(3, 1.0, 9)      # hinter der Kamera: im Bild nie zu sehen
			await process_frame
			if so.aufnahmen >= n0 + (2 if stufe == 0 else 1) and f % 100 > 60 and f % 12 == 0: n = maxi(n, (await _zaehle())[0])
			if n: break
		if stufe == 0: _pruefe(n == 0 and so.aufnahmen >= n0 + 1, "vergifteter Halm: %d ungueltige Punkte auf Lack, Helm und Jacke (%d Aufnahmen)" % [n, so.aufnahmen])
		else: _pruefe(n > 100, "Gegenprobe, Gift auf der normalen Ebene faellt auf: %d ungueltige Punkte" % n)
	b.queue_free(); await process_frame

func _himmel() -> void:
	ck.position = Vector3(330, 480, 540); ck.fov = 70.0; var welt: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["sky"]); var wo: Node = welt.sys.sky._wolken; _kugeln(ck, Vector3(0, 0, -4))
	var vorn := -1; var bilder := 0; var schlecht := 0; var wolken := 0; var kaputt := 0; var raffer := float(a.get("raffer", "0"))
	for f in int(float(a.get("sek", "10")) * 30.0):
		await process_frame; ck.position.z += .4; ck.rotation.y += .01; if raffer > 0.0: spiel.state.hour = fmod(spiel.state.hour + raffer / 30.0, 24.0)
		if f % 15 == 14: var e: Array = await _zaehle(); bilder += 1; schlecht += 1 if e[0] else 0
		if wo._vorn != vorn:
			vorn = wo._vorn; await RenderingServer.frame_post_draw; var im: Image = wo._vp[vorn].get_texture().get_image(); im.convert(Image.FORMAT_RGBAH); var d := im.get_data(); wolken += 1; var n := 0
			for i in d.size() / 2: if d[i * 2 + 1] & 0x7C == 0x7C: n += 1
			kaputt += 1 if n else 0
	_pruefe(schlecht == 0 and bilder > 5, "Himmel mit Klarlack-Kugeln: %d von %d Bildern mit ungueltigen Punkten" % [schlecht, bilder]); _pruefe(kaputt == 0 and wolken > 0, "Wolkenbilder: %d von %d kaputt" % [kaputt, wolken])
	for k in ck.get_children(): k.queue_free()
	welt.queue_free(); ck.rotation = Vector3.ZERO; await process_frame

func _welt() -> void:
	var netz: RefCounted = load("res://scripts/life/netz.gd").new(); netz.laden(); var li: PackedVector3Array = netz.linie(netz.route(Vector2(413, 604), Vector2(14, 975)), 2.0, 1.0); li = li.slice(135)      # Strecke und Anfang wie im Film
	var geo: Node = root.get_node("Geo"); var von := int(a.get("von", "62")); var teile := str(a.get("teile", "nature")); ck.fov = 90.0; ck.position = li[von] + Vector3(0, .8, 0); var welt: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(Array(teile.split(",")))
	if not "sky" in teile: _licht(welt)
	var bilder := 0; var funde := 0
	for q in range(von, int(a.get("bis", "74")), int(a.get("schritt", "6"))):
		ck.global_position = Vector3(li[q].x, geo.height(li[q].x, li[q].z) + .85, li[q].z)
		for k in (25 if q == von else 5): await process_frame
		for r: Vector3 in RICHTUNG:
			ck.basis = Basis.looking_at(r, Vector3.UP if absf(r.y) < .5 else Vector3.RIGHT); var e: Array = await _zaehle(); bilder += 1
			if e[0] == 0: continue
			funde += 1; print("  Meter %d bei %s, Blick %s: %d ungueltig, zuerst bei %s" % [q, ck.global_position, r, e[0], e[1]]); if funde <= 3: await _wer(welt)
	_pruefe(funde == 0 and bilder > 5, "echte Welt (%s): %d von %d Bildern mit ungueltigen Punkten" % [teile, funde, bilder]); welt.queue_free(); await process_frame
## Halbiert die sichtbaren Teile, bis der Schuldige uebrig ist
func _wer(welt: Node3D) -> void:
	welt.process_mode = Node.PROCESS_MODE_DISABLED; var li: Array = welt.find_children("*", "GeometryInstance3D", true, false).filter(func(n: GeometryInstance3D) -> bool: return n.is_visible_in_tree())
	while li.size() > 1:
		var h := li.slice(0, li.size() / 2); var rest := li.slice(li.size() / 2)
		for n in h: n.set_meta("ebene", n.layers); n.layers = 0
		var e: Array = await _zaehle()
		for n in h: n.layers = n.get_meta("ebene")
		li = rest if e[0] > 0 else h
	var n: GeometryInstance3D = li[0]; var me: Mesh = n.mesh if n is MeshInstance3D else (n.multimesh.mesh if n is MultiMeshInstance3D and n.multimesh else null); var m: Material = n.material_override
	if m == null and me: m = me.surface_get_material(0)
	print("    schuld ist %s, Stoff %s" % [welt.get_path_to(n), m.shader.resource_path if m is ShaderMaterial and m.shader else str(m)]); welt.process_mode = Node.PROCESS_MODE_INHERIT
