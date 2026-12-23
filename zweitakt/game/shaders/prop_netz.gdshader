shader_type spatial;
// Draht, Gitter, Netze: Deckung in R, Normale in G/B. Ueberblendet statt ausgestanzt -> flimmert nicht in der Ferne.
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray tex_netz : filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform vec4 einzel = vec4(0.0);
varying flat vec4 v_inst;
void vertex() { v_inst = INSTANCE_CUSTOM + einzel; }
void fragment() {
	vec3 t = texture(tex_netz, vec3(UV, floor(UV2.x + 0.5))).rgb;
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ALBEDO = COLOR.rgb; METALLIC = 0.35; ROUGHNESS = 0.5;
	NORMAL_MAP = vec3(t.g, t.b, 1.0);
	ALPHA = clamp(t.r * 1.25, 0.0, 1.0);
}
