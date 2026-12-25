shader_type spatial;
// Draht, Gitter, Netze: Deckung in R, Normale in G/B. Ueberblendet statt ausgestanzt -> flimmert nicht in der Ferne.
// UV2.x = Lage, UV2.y = 1: Holzzaun aus der Ferne (nimmt den Farbton des Zauns an, wie prop_pbr)
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray tex_netz : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float naesse = 0.0;
instance uniform vec4 einzel = vec4(0.0);
varying flat vec4 v_inst;
varying float v_h;
void vertex() { v_inst = INSTANCE_CUSTOM + einzel; v_h = VERTEX.y; }
void fragment() {
	vec3 t = texture(tex_netz, vec3(UV, floor(UV2.x + 0.5))).rgb;
	NORMAL = normalize(NORMAL);
	float holz = clamp(UV2.y, 0.0, 1.0);
	vec3 a = mix(COLOR.rgb, v_inst.rgb, holz * step(0.0005, v_inst.r + v_inst.g + v_inst.b));
	a = mix(a, vec3(0.115, 0.095, 0.070), clamp((0.42 - v_h) * 1.2, 0.0, 0.56) * holz) * (1.0 - naesse * 0.26 * holz) * (1.0 - 0.12 * holz);   // Eigenschatten der Latten
	ALBEDO = a; METALLIC = 0.35 * (1.0 - holz); ROUGHNESS = mix(0.5, mix(0.89, 0.35, naesse), holz);
	NORMAL_MAP = vec3(t.g, t.b, 1.0);
	ALPHA = clamp(t.r * mix(1.25, 1.0, holz), 0.0, 1.0);
}
