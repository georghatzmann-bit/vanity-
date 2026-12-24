shader_type spatial;
// Verkleidungsscheibe: getoentes Acrylglas, von beiden Seiten sichtbar
render_mode cull_disabled, blend_mix, depth_draw_never, specular_schlick_ggx;
uniform vec3 toenung : source_color = vec3(0.10, 0.11, 0.13);
uniform float dichte : hint_range(0, 1) = 0.42;
uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	float ndv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0); float f = pow(1.0 - ndv, 3.5);
	vec4 k = texture(detail, vec3(UV * 0.9, 3.0));
	ALBEDO = toenung * mix(0.55, 1.0, COLOR.r); METALLIC = 0.0; SPECULAR = 0.62; ROUGHNESS = 0.035 + max(0.0, k.b - 0.55) * 0.12;
	ALPHA = clamp(mix(dichte, 0.94, f), 0.0, 0.96);
	CLEARCOAT = 0.6; CLEARCOAT_ROUGHNESS = 0.02;
}
