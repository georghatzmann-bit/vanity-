shader_type spatial;
// bedruckter, lackierter Kunststoff (Lieferbox)
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float rauh = 0.36;
uniform float schmutz = 0.35;
void fragment() {
	vec2 u = UV * 8.0; vec4 k = texture(detail, vec3(u, 3.0)); vec4 w = texture(detail, vec3(u * 0.6, 2.0));
	float s = smoothstep(0.30, 0.95, (1.0 - COLOR.g) * (1.0 + (k.b - 0.5) * 1.6)) * schmutz;
	ALBEDO = mix(texture(bild, UV).rgb, vec3(0.20, 0.165, 0.125), s) * mix(0.6, 1.0, COLOR.r);
	ROUGHNESS = mix(rauh + (k.b - 0.5) * 0.16, 0.9, s); NORMAL_MAP = vec3(0.5 + (w.rg - 0.5) * 0.22, 1.0); SPECULAR = 0.5;
	CLEARCOAT = 0.45 * (1.0 - s); CLEARCOAT_ROUGHNESS = 0.08; AO = COLOR.r; AO_LIGHT_AFFECT = 0.4;
}
