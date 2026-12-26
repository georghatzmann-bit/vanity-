extends SceneTree
## Zaehlt ungueltige Bildpunkte (NaN/unendlich) im HDR-Bild, BEVOR die Nachbearbeitung sie zudeckt, dazu in den Wolkenbildern.
## Warum: Ein einziger ungueltiger Punkt im Wolkenbild macht das ganze Spiegelbild des Himmels ungueltig. Dann sind Lack, Helm, Leder und Metall schwarz und
## punktig, mitten in der Fahrt und fuer viele Sekunden (Film vom 26.12., Bild 108). Buehne: nur Himmel und Kugeln, darum schnell.
##   tools/run.sh 256x144 --fixed-fps 30 --script res://dev/test_nan.gd -- [--sek=20] [--uhr=15.5] [--wetter=klar] [--preset=mittel] [--raffer=0] [--gift=1 (Gegenprobe: legt einen kaputten Punkt ins Wolkenbild)]
const ZAEHL := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D bild;
layout(set = 0, binding = 1, std430) buffer B { uint nan; uint inf; uint neg; uint n; } b;
void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy); if (any(greaterThanEqual(g, textureSize(bild, 0)))) return;
	uvec3 q = floatBitsToUint(texelFetch(bild, g, 0).rgb); uvec3 e = q & 0x7F800000u, m = q & 0x007FFFFFu; bool x = false, y = false;
	for (int i = 0; i < 3; i++) if (e[i] == 0x7F800000u) { if (m[i] != 0u) x = true; else y = true; }
	atomicAdd(b.n, 1u); if (x) atomicAdd(b.nan, 1u); else if (y) atomicAdd(b.inf, 1u);
}"""
class Zaehler extends CompositorEffect:
	var rd: RenderingDevice; var sh: RID; var pipe: RID; var buf: RID; var smp: RID; var wert := [0, 0, 0]
	func _init() -> void: effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT; access_resolved_color = true
	func _render_callback(_t: int, rda: RenderData) -> void:
		var b := rda.get_render_scene_buffers() as RenderSceneBuffersRD; if b == null: return
		if not pipe.is_valid():
			rd = RenderingServer.get_rendering_device(); var q := RDShaderSource.new(); q.language = RenderingDevice.SHADER_LANGUAGE_GLSL; q.source_compute = ZAEHL; var sp := rd.shader_compile_spirv_from_source(q)
			if sp.compile_error_compute != "": push_error(sp.compile_error_compute); return
			sh = rd.shader_create_from_spirv(sp); pipe = rd.compute_pipeline_create(sh); smp = rd.sampler_create(RDSamplerState.new()); buf = rd.storage_buffer_create(16)
		else: var d := rd.buffer_get_data(buf).to_int32_array(); wert = [d[0], d[1], d[3]]      # Stand des vorigen Bildes
		rd.buffer_clear(buf, 0, 16); var u0 := RDUniform.new(); u0.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE; u0.binding = 0; u0.add_id(smp); u0.add_id(b.get_color_layer(0)); var u1 := RDUniform.new(); u1.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER; u1.binding = 1; u1.add_id(buf)
		var g := b.get_internal_size(); var l := rd.compute_list_begin(); rd.compute_list_bind_compute_pipeline(l, pipe); rd.compute_list_bind_uniform_set(l, UniformSetCacheRD.get_cache(sh, 0, [u0, u1]), 0); rd.compute_list_dispatch(l, (g.x + 7) / 8, (g.y + 7) / 8, 1); rd.compute_list_end()

var a := {}
func _initialize() -> void: _lauf.call_deferred()
## Zahl der ungueltigen Punkte in einem Wolkenbild und der erste Ort
func _bild_nan(v: SubViewport) -> Array:
	var im := v.get_texture().get_image(); if im == null or im.is_empty(): return [0, Vector2i.ZERO, 0.0]
	im.convert(Image.FORMAT_RGBAH); var d := im.get_data(); var n := 0; var ort := Vector2i.ZERO; var w := im.get_width(); var mx := 0.0
	for i in d.size() / 2:
		if d[i * 2 + 1] & 0x7C == 0x7C:
			if n == 0: ort = Vector2i((i / 4) % w, (i / 4) / w)
			n += 1
	return [n, ort, mx]
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g: Node = root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = str(a.get("preset", "mittel")); g.state = g.new_state(); g.state.hour = float(a.get("uhr", "15.5")); g.state.weather = str(a.get("wetter", "klar"))
	var ck := Camera3D.new(); ck.fov = 70; root.add_child(ck); ck.current = true; ck.position = Vector3(330, 480, 540)
	var welt: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["sky"]); var sky: Node = welt.sys.sky
	for i in 6:
		var k := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = .5; sm.height = 1.0; k.mesh = sm; var m := StandardMaterial3D.new(); m.albedo_color = Color(.5, .3, .2); m.metallic = 1.0 if i < 3 else 0.0; m.roughness = [.05, .3, .7, .15, .5, .95][i]; k.material_override = m; ck.add_child(k); k.position = Vector3(-2.0 + (i % 3) * 2.0, .7 - (i / 3) * 1.4, -4)
	var z := Zaehler.new(); var we: WorldEnvironment = welt.find_children("*", "WorldEnvironment", true, false)[0]; var ce: Array[CompositorEffect] = [z]; ce.append_array(we.compositor.compositor_effects); we.compositor.compositor_effects = ce
	var wo: Node = sky._wolken; var t := 0.0; var schlecht := 0; var bilder := 0; var vorn := -1; var kaputt := 0; var geprueft := 0; var sek := float(a.get("sek", "20")); var raffer := float(a.get("raffer", "0")); var i0 := 0
	while t < sek:
		await process_frame; t += 1.0 / 30.0; ck.position += Vector3(0, 0, 12.0 / 30.0); ck.rotation.y += .01; i0 += 1; if raffer > 0.0: g.state.hour = fmod(g.state.hour + raffer / 30.0, 24.0)
		var w: Array = z.wert; if w[2] > 0: bilder += 1
		if w[0] + w[1] > 0: schlecht += 1; if schlecht < 6 or schlecht % 30 == 0: print("Bild %d (%.1f s, Uhr %.2f): %d ungueltig (%d NaN, %d unendlich) von %d" % [i0, t, g.state.hour, w[0] + w[1], w[0], w[1], w[2]])
		if wo._vorn != vorn:
			vorn = wo._vorn; await RenderingServer.frame_post_draw; var r := _bild_nan(wo._vp[vorn]); geprueft += 1
			if r[0]: kaputt += 1; print("Wolkenbild %d bei Bild %d: %d ungueltige Werte, zuerst bei %s von %d" % [vorn, i0, r[0], r[1], wo._kante])
	print("Bilder %d, davon mit ungueltigen Punkten %d; Wolkenbilder %d, davon kaputt %d" % [bilder, schlecht, geprueft, kaputt])
	print("ERGEBNIS: %s" % ("OK" if schlecht == 0 and kaputt == 0 and bilder > 5 else "FEHLER")); quit(0 if schlecht == 0 and kaputt == 0 and bilder > 5 else 1)
