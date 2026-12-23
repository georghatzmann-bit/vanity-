shader_type spatial;
// Streuscheibe (COLOR.b = 1: senkrechte Rillen) und Tachoglas
render_mode cull_back, blend_mix, depth_draw_never, specular_schlick_ggx;
uniform float an = 0.0;
uniform vec3 schein : source_color = vec3(1.0, 0.93, 0.80);

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float f = pow(1.0 - ndv, 4.0);
	float ril = step(0.5, COLOR.b);
	vec2 u = UV;                                 // 1 = 100 mm, Mitte 0
	float zone = step(abs(u.x), 0.36);
	float br = mix(26.0, 13.0, step(-0.05, u.y) * zone);
	float fw = fwidth(u.x * br);
	float r = sin(u.x * br * 6.28318) * (1.0 - smoothstep(0.3, 1.2, fw));
	float q = smoothstep(0.012, 0.0, abs(abs(u.y + 0.05) - 0.20)) * 0.5;
	NORMAL_MAP = vec3(0.5 + r * 0.30 * ril, 0.5 + q * 0.3 * ril, 1.0);
	ALBEDO = vec3(0.62, 0.66, 0.68) * ril;
	ALPHA = clamp(mix(0.03, 0.16 + 0.10 * abs(r) + q * 0.2, ril) + f * 0.55, 0.0, 0.92);
	ROUGHNESS = 0.03; SPECULAR = 0.65; METALLIC = 0.0;
	EMISSION = schein * an * ril * (1.2 + 1.3 * abs(r));
}
