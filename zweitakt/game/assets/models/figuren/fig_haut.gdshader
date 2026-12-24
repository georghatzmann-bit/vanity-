shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx, sss_mode_skin;
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_m : filter_linear_mipmap_anisotropic, repeat_disable; // R AO, G Rauheit, B Streuung, A Poren
uniform sampler2D tex_f : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float streuung = 0.34;
uniform float poren = 0.075;
uniform float relief = 0.45;
uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	vec4 m = texture(tex_m, UV);
	vec4 f = texture(tex_f, UV * 11.0);
	vec3 a = texture(tex_a, UV).rgb * tint;
	vec2 n = (texture(tex_n, UV).rg * 2.0 - 1.0) * relief + (f.rg * 2.0 - 1.0) * poren * m.a;
	NORMAL_MAP = vec3(n * 0.5 + 0.5, 1.0);
	float rand = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = a * mix(vec3(1.0), vec3(1.06, 0.97, 0.94), rand * rand * m.b);
	ROUGHNESS = clamp(m.g * (f.a * 0.5 + 0.75), 0.2, 1.0);
	SPECULAR = 0.42;
	AO = m.r; AO_LIGHT_AFFECT = 0.25;
	SSS_STRENGTH = streuung * m.b;
}
