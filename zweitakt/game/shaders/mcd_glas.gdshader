shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// klares Glas innen: fast unsichtbar, an flachem Blick und im Glanz sichtbar
void fragment() {
	float f = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 4.0);
	ALBEDO = vec3(.55, .60, .60); METALLIC = 0.0; ROUGHNESS = .04; SPECULAR = .6; ALPHA = .05 + .42 * f; IRRADIANCE = vec4(0.05);
}
