shader_type spatial;
// Leuchten: Kunststoffscheibe mit Prismen (Ruecklicht/Blinker) oder Spiegel mit Birne (Scheinwerfer)
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 farbe : source_color = vec3(0.75, 0.02, 0.015);
uniform vec3 schein : source_color = vec3(1.0, 0.06, 0.03);
uniform float an = 0.0;                          // 0..1 (Bremslicht bis 2)
uniform float kraft = 6.0;
uniform float spiegel = 0.0;                     // 1 = Scheinwerfer-Reflektor (COLOR.b = Birne)

void fragment() {
	float ao = COLOR.r;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	if (spiegel > 0.5) {
		float b = smoothstep(0.4, 0.8, COLOR.b);
		ALBEDO = mix(vec3(0.86), vec3(0.93, 0.95, 1.0), b) * mix(0.35, 1.0, ao);
		METALLIC = 1.0 - b; ROUGHNESS = mix(0.10, 0.12, b); SPECULAR = 0.6;
		vec2 f = sin(UV * vec2(38.0, 0.0));
		NORMAL_MAP = vec3(0.5 + f * 0.05 * (1.0 - b), 1.0);
		EMISSION = schein * an * kraft * mix(0.55 + 0.9 * pow(ndv, 3.0), 5.0, b);
	} else {
		vec2 p = UV * 36.0; vec2 c = fract(p) - 0.5;
		float fern = 1.0 - smoothstep(0.25, 0.9, length(fwidth(p)));
		vec2 pr = sign(c) * (0.5 - abs(c)) * 2.0;
		float tief = 0.62 + 0.38 * (1.0 - max(abs(c.x), abs(c.y)) * 2.0) * fern;
		ALBEDO = farbe * mix(0.8, tief, 0.8) * mix(0.5, 1.0, ao);
		NORMAL_MAP = vec3(0.5 - pr * 0.16 * fern, 1.0);
		ROUGHNESS = 0.16; SPECULAR = 0.55; CLEARCOAT = 1.0; CLEARCOAT_ROUGHNESS = 0.03;
		BACKLIGHT = farbe * 0.35;
		EMISSION = farbe * 0.05 + schein * an * kraft * mix(0.35, 1.0, tief) * (0.35 + 0.65 * ndv);
	}
	AO = ao;
}
