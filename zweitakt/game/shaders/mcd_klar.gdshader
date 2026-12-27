// Klarer Kunststoff (Becher, Deckel, Flasche): von vorn fast unsichtbar, am Rand hell wie in echt
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform float mitte = 0.09;
uniform float rand = 0.62;
void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float f = pow(1.0 - clamp(dot(normalize(n), normalize(VIEW)), 0.0, 1.0), 2.6);
	ALBEDO = vec3(0.90, 0.95, 0.98) * COLOR.rgb; ROUGHNESS = 0.06; SPECULAR = 0.6; METALLIC = 0.0;
	ALPHA = mix(mitte, rand, f) * (FRONT_FACING ? 1.0 : 0.55);
}
