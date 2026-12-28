extends Node
## NACHBEARBEITUNG. Zwei Rechenschritte im HDR-Bild (CompositorEffect) + Linse als letzte Ebene unter der Oberflaeche.
##   1) Luft: ziehende Wolkenschatten bis 4 km, Dunst der Ferne in den Farben des Himmels dahinter (sky.gd FERNE), Talnebel als Integral entlang des Sehstrahls (Sonnenseite leuchtet)
##   2) Bewegungsunschaerfe aus Tiefe + Bewegungsvektoren, das eigene Moped bleibt scharf (Game.settings.motion_blur)
##   3) Linse (shaders/post_linse.gdshader): Schaerfen, Randabdunklung, Korn, Regentropfen, bei Nitro radiale Unschaerfe + Farbsaum
##
##   setze(name, wert)      nitro 0..1 · schock 0..1 (Aufprall) · tempo 0..1 · tropfen 0..1 · scharf (Fotomodus: keine Unschaerfe)
##   moped                  Node3D, das scharf bleibt (setzt camera_rig)
const LUFT := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform image2D bild;
layout(set = 0, binding = 1) uniform sampler2D tiefe;
layout(set = 0, binding = 2) uniform sampler2D wetter;
layout(set = 0, binding = 3) uniform sampler3D wolken;
layout(set = 0, binding = 4, std140) uniform U { mat4 inv; mat4 kam; vec4 sonne; vec4 wolke; vec4 zug; vec4 tal; vec4 farbe; vec4 licht; vec4 himmel; vec4 fern; vec4 hz0; vec4 hz1; vec4 hz2; } u;
float sat(float x) { return clamp(x, 0.0, 1.0); }
float schatten(vec3 w) {
	if (u.sonne.y < .02) return 1.0; vec2 q = w.xz * .001 + u.zug.xy; float b = u.wolke.x; vec2 m = textureLod(wetter, q / 36.0, 0.0).rg; float t = (m.r - 1.0 + b) / max(b, .3) - pow(.08 / max(m.g, .05), 1.7); if (t < -.60) return 1.0;      // gleiche Formel wie shaders/sky_wolken form()
	vec2 n = textureLod(wolken, vec3(q.x / 5.2, u.zug.z, q.y / 5.2), 0.0).rg; return 1.0 - smoothstep(.02, .34, (t + (n.r * .40 + n.g * .60 - .56) * 1.50) * u.wolke.y) * .94;
}
void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy), s = imageSize(bild); if (any(greaterThanEqual(g, s))) return;
	vec2 uv = (vec2(g) + .5) / vec2(s); float z = texelFetch(tiefe, g, 0).r; vec4 p = u.inv * vec4(uv * 2.0 - 1.0, max(z, 1e-7), 1.0); vec3 v = p.xyz / p.w; vec3 d = normalize(mat3(u.kam) * normalize(v)); float L = z <= 0.0 ? 9000.0 : length(v); vec3 cam = u.kam[3].xyz; vec4 c = imageLoad(bild, g);
	if (any(isnan(c.rgb)) || any(isinf(c.rgb))) { vec4 k = vec4(0.0); for (int i = 0; i < 4; i++) { vec4 q = imageLoad(bild, clamp(g + ivec2(i < 2 ? i * 4 - 2 : 0, i < 2 ? 0 : i * 4 - 10), ivec2(0), s - 1)); if (!any(isnan(q)) && !any(isinf(q))) k += vec4(q.rgb, 1.0); } c = vec4(k.a > 0.0 ? k.rgb / k.a : vec3(0.0), 1.0); }      // ein fehlerhafter Bildpunkt wuerde sonst im Glanz zum weissen Fleck
	if (z > 0.0 && u.wolke.z > .001) {      // Verhaeltnis zum Licht am Ort der Kamera (dort dimmt schon die Sonne selbst)
		float h = schatten(cam + d * L), k = u.wolke.w; float f = (k + h) / (k + u.zug.w); f = mix(1.0, f, u.wolke.z * smoothstep(12.0, 60.0, L) * exp(-L / 9000.0)); c.rgb *= f;
	}
	if (z > 0.0 && u.fern.w > 0.0) {      // Ferne: blaues und graues Licht der Luft dazwischen, je Farbe verschieden stark, Farbe wie der Himmel dahinter. Nach oben duenner
		float a = clamp(d.y * L / 420.0, -2.0, 4.0), q = abs(a) < 1e-3 ? 1.0 : (1.0 - exp(-a)) / a; vec3 t = exp(-u.fern.rgb * max(L - u.fern.w, 0.0) * q);
		float cs = dot(normalize(d.xz + 1e-5), normalize(u.sonne.xz + 1e-5)); vec3 h = mix(u.hz1.rgb, cs > 0.0 ? u.hz0.rgb : u.hz2.rgb, cs * cs); c.rgb = c.rgb * t + h * (1.0 - t);
	}
	if (u.tal.x > 1e-6) {
		float y0 = cam.y - u.tal.y, H = u.tal.z; float a = clamp(d.y * L / H, -40.0, 40.0); float q = abs(a) < 1e-3 ? 1.0 : (1.0 - exp(-a)) / a; float od = u.tal.x * exp(-max(y0, -H * 2.0) / H) * L * q; od = min(od, u.tal.w);
		float t = exp(-od); float cs = dot(d, u.sonne.xyz); float ph = .10 + .55 * pow(.5 + .5 * cs, 6.0) + 1.5 * pow(sat(cs), 40.0); c.rgb = c.rgb * t + (u.farbe.rgb + u.licht.rgb * ph) * (1.0 - t);
	}
	imageStore(bild, g, c);
}"""
const UNSCHAERFE := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform writeonly image2D ziel;
layout(set = 0, binding = 1) uniform sampler2D quelle;
layout(set = 0, binding = 2) uniform sampler2D tiefe;
layout(set = 0, binding = 3) uniform sampler2D vektor;
layout(set = 0, binding = 4, std140) uniform U { mat4 inv; mat4 kam; mat4 vorher; mat4 moped; vec4 w; vec4 k; } u;
vec3 welt(vec2 uv, float z, out float L) { vec4 p = u.inv * vec4(uv * 2.0 - 1.0, max(z, 1e-7), 1.0); vec3 v = p.xyz / p.w; L = length(v); return (u.kam * vec4(v, 1.0)).xyz; }
float eigen(vec3 w) { if (u.k.w < .5) return 0.0; vec3 q = abs((u.moped * vec4(w, 1.0)).xyz - vec3(0.0, .95, .02)); vec3 d = q - vec3(.52, 1.02, 1.16); return 1.0 - smoothstep(-.02, .16, max(d.x, max(d.y, d.z))); }
vec2 tempo(vec2 uv, float z, vec3 w) {
	vec2 m = textureLod(vektor, uv, 0.0).rg; if (u.w.z > .5 && m.x > -.9) return -m;
	vec4 p = u.vorher * vec4(w, 1.0); return uv - (p.xy / max(p.w, 1e-4) * .5 + .5);
}
void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy), s = textureSize(quelle, 0); if (any(greaterThanEqual(g, s))) return; vec2 uv = (vec2(g) + .5) / vec2(s); vec4 c = texelFetch(quelle, g, 0);
	float z = texelFetch(tiefe, g, 0).r, L; vec3 w = welt(uv, z, L); float e = eigen(w); vec2 v = tempo(uv, z, w) * u.w.x * (1.0 - e); float l = length(v * vec2(s)); float mx = u.w.y * float(s.y); if (l > mx) { v *= mx / l; l = mx; }
	if (l < 1.0) { imageStore(ziel, g, c); return; }
	float n = clamp(ceil(l * .7), 3.0, u.k.x); float j = fract(52.9829189 * fract(dot(vec2(g) + 5.588238 * u.k.y, vec2(.06711056, .00583715)))) - .5; vec4 sum = vec4(c.rgb, 1.0);
	for (float i = 0.0; i < n; i++) {
		vec2 q = uv + v * ((i + .5 + j) / n - .5); if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) continue; float zz = textureLod(tiefe, q, 0.0).r, LL; vec3 ww = welt(q, zz, LL); if (eigen(ww) > .3) continue;
		float a = 1.0; if (LL < L * .92) { vec2 vv = tempo(q, zz, ww) * u.w.x * vec2(s); a = clamp(length(vv) / l, 0.0, 1.0); } sum += vec4(min(textureLod(quelle, q, 0.0).rgb, vec3(24.0)) * a, a);
	}
	imageStore(ziel, g, vec4(sum.rgb / sum.a, c.a));
}"""

const KOPIE := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform writeonly image2D ziel;
layout(set = 0, binding = 1) uniform sampler2D quelle;
void main() { ivec2 g = ivec2(gl_GlobalInvocationID.xy); if (any(greaterThanEqual(g, textureSize(quelle, 0)))) return; imageStore(ziel, g, texelFetch(quelle, g, 0)); }"""

class Rechner extends CompositorEffect:
	var rd: RenderingDevice; var sh: RID; var pipe: RID; var ubo: RID; var ubo_n := 0; var smp: RID; var rep: RID; var tot := false
	func _baue(quell: String) -> bool:
		if pipe.is_valid(): return true
		if tot: return false
		rd = RenderingServer.get_rendering_device(); if rd == null or RenderingServer.get_current_rendering_method() != "forward_plus": tot = true; return false          # "mobile": das Bild ist dort nicht beschreibbar
		var q := RDShaderSource.new(); q.language = RenderingDevice.SHADER_LANGUAGE_GLSL; q.source_compute = quell; var sp := rd.shader_compile_spirv_from_source(q)
		if sp.compile_error_compute != "": push_error(sp.compile_error_compute); tot = true; return false
		sh = rd.shader_create_from_spirv(sp); pipe = rd.compute_pipeline_create(sh); var s := RDSamplerState.new(); s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR; s.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR; s.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE; s.repeat_v = s.repeat_u; smp = rd.sampler_create(s)
		var r := RDSamplerState.new(); r.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR; r.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR; r.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT; r.repeat_v = r.repeat_u; r.repeat_w = r.repeat_u; rep = rd.sampler_create(r); return true
	func _uni(d: PackedFloat32Array) -> void:
		var b := d.to_byte_array(); if not ubo.is_valid(): ubo = rd.uniform_buffer_create(b.size(), b)
		else: rd.buffer_update(ubo, 0, b.size(), b)
	func _u(typ: int, b: int, ids: Array) -> RDUniform:
		var x := RDUniform.new(); x.uniform_type = typ as RenderingDevice.UniformType; x.binding = b; for i: RID in ids: x.add_id(i)
		return x
	func _lauf(pi: RID, set_: RID, g: Vector2i) -> void:
		var l := rd.compute_list_begin(); rd.compute_list_bind_compute_pipeline(l, pi); rd.compute_list_bind_uniform_set(l, set_, 0); rd.compute_list_dispatch(l, (g.x + 7) / 8, (g.y + 7) / 8, 1); rd.compute_list_end()
	static func pm(o: PackedFloat32Array, m: Projection) -> void:
		for i in 4: o.append(m[i].x); o.append(m[i].y); o.append(m[i].z); o.append(m[i].w)
	static func p4(o: PackedFloat32Array, a: float, b: float, c: float, d: float) -> void: o.append(a); o.append(b); o.append(c); o.append(d)
	func _notification(w: int) -> void:
		if w == NOTIFICATION_PREDELETE and rd: for r: RID in [sh, ubo, smp, rep]: if r.is_valid(): rd.free_rid(r)

class Luft extends Rechner:
	var w := {}; var t_wetter: RID; var t_wolken: RID; var zug := Vector4()
	func _init() -> void: effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT; access_resolved_color = true; access_resolved_depth = true
	func _render_callback(_t: int, rda: RenderData) -> void:
		if w.is_empty() or not _baue(LUFT): return
		var b := rda.get_render_scene_buffers() as RenderSceneBuffersRD; var s := rda.get_render_scene_data(); if b == null or b.get_view_count() > 1: return
		var o := PackedFloat32Array(); pm(o, s.get_cam_projection().inverse()); var k := s.get_cam_transform(); pm(o, Projection(k)); var so: Vector3 = w.sonne; var f: Vector3 = w.farbe; var l: Vector3 = w.licht; var h: Vector3 = w.himmel; var kk := minf(1.0 / maxf(so.y, .11), 9.0) * (float(w.basis) + .08 * float(w.dicke) - .4)
		p4(o, so.x, so.y, so.z, 0); p4(o, w.bed, w.dichte, w.stark, w.anteil); p4(o, zug.x + so.x * kk, zug.y + so.z * kk, (float(w.basis) + .08 * float(w.dicke)) / 3.4, zug.w); p4(o, w.tal, w.tal_y, w.tal_h, w.tal_max); p4(o, f.x, f.y, f.z, 0); p4(o, l.x, l.y, l.z, 0); p4(o, h.x, h.y, h.z, 0); var fe: Vector3 = w.fern; p4(o, fe.x, fe.y, fe.z, w.ab); for v: Vector3 in w.hz: p4(o, v.x, v.y, v.z, 0)
		_uni(o)
		if not t_wetter.is_valid() or not rd.texture_is_valid(t_wetter): return
		var R := RenderingDevice; var set_ := UniformSetCacheRD.get_cache(sh, 0, [_u(R.UNIFORM_TYPE_IMAGE, 0, [b.get_color_layer(0)]), _u(R.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [smp, b.get_depth_layer(0)]), _u(R.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [rep, t_wetter]), _u(R.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, [rep, t_wolken]), _u(R.UNIFORM_TYPE_UNIFORM_BUFFER, 4, [ubo])]); _lauf(pipe, set_, b.get_internal_size())

class Unschaerfe extends Rechner:
	var staerke := 0.0; var proben := 9; var moped := Transform3D(); var hat := false; var kam := RID(); var _v := {}; var _n := 0      # letzte Sicht je Bildpuffer: Rueckspiegel, Vorschau und Hauptbild duerfen sich nicht vermischen
	var sh2: RID; var pipe2: RID
	# vor den durchsichtigen Dingen: Regenfaeden, Qualm und Funken haben ihr eigenes Tempo und zerfielen sonst in Punktreihen
	func _init() -> void: effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT; access_resolved_color = true; access_resolved_depth = true
	func _baue2() -> bool:                          # Zurueckschreiben als eigener Rechenschritt: das Farbbild darf je nach Stufe nicht direkt kopiert werden
		if pipe2.is_valid(): return true
		var q := RDShaderSource.new(); q.language = RenderingDevice.SHADER_LANGUAGE_GLSL; q.source_compute = KOPIE; var sp := rd.shader_compile_spirv_from_source(q)
		if sp.compile_error_compute != "": push_error(sp.compile_error_compute); tot = true; return false
		sh2 = rd.shader_create_from_spirv(sp); pipe2 = rd.compute_pipeline_create(sh2); return true
	func _notification(w: int) -> void:
		if w == NOTIFICATION_PREDELETE and rd and sh2.is_valid(): rd.free_rid(sh2)
	func _render_callback(_t: int, rda: RenderData) -> void:
		if tot or not _baue(UNSCHAERFE) or not _baue2(): return
		var b := rda.get_render_scene_buffers() as RenderSceneBuffersRD; var s := rda.get_render_scene_data(); if b == null or b.get_view_count() > 1: return
		var pr := s.get_cam_projection(); var k := s.get_cam_transform(); var vp := pr * Projection(k.affine_inverse()); var wer := b.get_instance_id(); _n = (_n + 1) % 64; if _v.size() > 8: _v.clear()
		var neu := not _v.has(wer); var alt: Projection = vp if neu else _v[wer]; _v[wer] = vp; if neu or staerke < .02 or alt == vp and not b.has_texture("render_buffers", "velocity"): return      # Kamera steht: das Bild bleibt unberuehrt
		var g := b.get_internal_size(); var R := RenderingDevice; var usage := R.TEXTURE_USAGE_SAMPLING_BIT | R.TEXTURE_USAGE_CAN_COPY_TO_BIT | R.TEXTURE_USAGE_STORAGE_BIT
		if b.has_texture("zt", "kopie") and b.get_texture_format("zt", "kopie").width != g.x: b.clear_context("zt")
		if not b.has_texture("zt", "kopie"): b.create_texture("zt", "kopie", R.DATA_FORMAT_R16G16B16A16_SFLOAT, usage, R.TEXTURE_SAMPLES_1, g, 1, 1, true, false)
		var kop := b.get_texture("zt", "kopie"); var far := b.get_color_layer(0)
		var vek := b.get_velocity_layer(0) if b.has_texture("render_buffers", "velocity") else RID(); var mv := vek.is_valid(); if not mv: vek = far
		var o := PackedFloat32Array(); pm(o, pr.inverse()); pm(o, Projection(k)); pm(o, alt); pm(o, Projection(moped.affine_inverse())); p4(o, staerke, .045, 1.0 if mv else 0.0, 0); p4(o, proben, float(_n), 0, 1.0 if hat else 0.0); _uni(o)
		var set_ := UniformSetCacheRD.get_cache(sh, 0, [_u(R.UNIFORM_TYPE_IMAGE, 0, [kop]), _u(R.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [smp, far]), _u(R.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [smp, b.get_depth_layer(0)]), _u(R.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, [smp, vek]), _u(R.UNIFORM_TYPE_UNIFORM_BUFFER, 4, [ubo])]); _lauf(pipe, set_, g)
		_lauf(pipe2, UniformSetCacheRD.get_cache(sh2, 0, [_u(R.UNIFORM_TYPE_IMAGE, 0, [far]), _u(R.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [smp, kop])]), g)

var moped: Node3D = null
var werte := {nitro = 0.0, schock = 0.0, tempo = 0.0, tropfen = 0.0, scharf = 0.0}
var _himmel: Node3D; var _luft := Luft.new(); var _un := Unschaerfe.new(); var _ebene: CanvasLayer; var _flaeche: ColorRect; var _m: ShaderMaterial; var _proben := 9; var _nass := 0.0; var _dt := .016; var _cam_alt := Transform3D()

func setup(himmel: Node3D, we: WorldEnvironment) -> void:
	_himmel = himmel; process_mode = Node.PROCESS_MODE_ALWAYS; var c := Compositor.new(); c.compositor_effects = [_luft, _un]; we.compositor = c
	_ebene = CanvasLayer.new(); _ebene.layer = -20; _ebene.name = "Linse"; add_child(_ebene); _flaeche = ColorRect.new(); _flaeche.set_anchors_preset(Control.PRESET_FULL_RECT); _flaeche.mouse_filter = Control.MOUSE_FILTER_IGNORE; _m = ShaderMaterial.new(); _m.shader = load("res://shaders/post_linse.gdshader"); _flaeche.material = _m; _ebene.add_child(_flaeche)
## Beide Rechenschritte im Ladebildschirm uebersetzen, nicht erst beim ersten schnellen Schwenk (core/vorzeichnen.gd)
func vorbereiten() -> void: RenderingServer.call_on_render_thread(func() -> void: _luft._baue(LUFT); if _un._baue(UNSCHAERFE): _un._baue2())
func setze(n: String, v: float) -> void: werte[n] = v
func sichtbar(b: bool) -> void: _ebene.visible = b
func stufe(p: Dictionary) -> void:
	_ruht = not p.get("linse", true); _flaeche.visible = true; _proben = p.blur; _luft.enabled = p.luft; _m.set_shader_parameter("schaerfe", 0.0 if p.fsr else (.22 if p.aa >= 3 else .12)); _m.set_shader_parameter("fein", p.aa >= 3)
var _ruht := false                                 ## letzter Sparschritt auf "niedrig": die Linse (Randschatten, Korn) malt nur, wenn sie wirklich etwas zeigt
func luft_werte(w: Dictionary) -> void:
	var L: Vector3 = w.licht; var h: Vector3 = w.himmel; var e := (L.x + L.y + L.z) * maxf(w.sonne.y, .05); w.stark = (1.0 - float(w.nacht)) * (1.0 - float(w.innen)) * smoothstep(.02, .12, w.sonne.y) * (1.0 - .8 * float(w.grau)); w.anteil = clampf((h.x + h.y + h.z) * 1.35 / maxf(e, 1e-4), .16, 6.0)
	var m: float = w.morgen; var nb := clampf(float(w.nebel) / .0105, 0.0, 1.0); w.tal = (.00004 + .0021 * m * (1.0 - nb) + .006 * nb + .0006 * float(w.regen)) * (1.0 - float(w.innen)); w.tal_y = 34.0 + 16.0 * nb; w.tal_h = 15.0 + 30.0 * nb; w.tal_max = 1.35 + 3.0 * nb
	w.licht = L * .42; w.farbe = (w.farbe as Vector3) * .92; _luft.w = w
func bild(dt: float, cam: Camera3D) -> void:
	_dt = lerpf(_dt, clampf(dt, .004, .1), .3) if dt > 0.0 else _dt
	if not _luft.t_wetter.is_valid():
		var a: Texture = _himmel.textur("wetter"); var b: Texture = _himmel.textur("wolken"); if a and b: _luft.t_wetter = RenderingServer.texture_get_rd_texture(a.get_rid()); _luft.t_wolken = RenderingServer.texture_get_rd_texture(b.get_rid())
	_luft.zug = Vector4(_himmel._zug.x, _himmel._zug.y, 0, _himmel.schatten_hier)
	var an: bool = bool(Game.settings.get("motion_blur", true)) and _proben > 0 and dt > 0.0 and float(werte.scharf) < .5
	if moped != null and not is_instance_valid(moped): moped = null
	if cam:                                            # Kameraschnitt: ein Bild ohne Unschaerfe
		if cam.global_position.distance_to(_cam_alt.origin) > 9.0 or cam.global_basis.z.dot(_cam_alt.basis.z) < .7: an = false
		_cam_alt = cam.global_transform
	_un.proben = _proben; _un.staerke = clampf(.0085 / maxf(dt, .001), .1, 1.0) if an else 0.0; _un.enabled = _proben > 0; _un.hat = moped != null; if moped: _un.moped = moped.global_transform
	_nass = move_toward(_nass, float(_himmel.regen) * float(werte.tropfen), dt * .4 if _himmel._sofort <= 0 else 1.0); _m.set_shader_parameter("regen", _nass); _m.set_shader_parameter("nitro", werte.nitro); _m.set_shader_parameter("schock", werte.schock); _m.set_shader_parameter("tempo", werte.tempo); _m.set_shader_parameter("nacht", _himmel.nacht)
	if _ruht: _flaeche.visible = _nass > .01 or float(werte.nitro) > .01 or float(werte.schock) > .01 or float(werte.tempo) > .42
