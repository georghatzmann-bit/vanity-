shader_type spatial;
render_mode cull_back;
// Rohe Bretter der Ueberraschungskiste. UV in Metern (x laengs der Faser), COLOR = Ton des Bretts, a = 1 Holz, 0 Blech
float h(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p), q = fract(p); q = q * q * (3.0 - 2.0 * q); return mix(mix(h(i), h(i + vec2(1.0, 0.0)), q.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), q.x), q.y); }
void fragment() {
	float g = n(vec2(UV.x * 5.0, UV.y * 95.0)) * .55 + n(vec2(UV.x * 14.0, UV.y * 240.0)) * .45; float ast = n(UV * vec2(3.0, 9.0) + 7.0); float ring = smoothstep(.80, .95, ast);
	vec3 c = COLOR.rgb * mix(.66, 1.14, g) * mix(1.0, .55, ring) * (.86 + .28 * n(UV * 4.0)); ALBEDO = mix(COLOR.rgb, c, COLOR.a); ROUGHNESS = mix(.38, .84, COLOR.a); METALLIC = 1.0 - COLOR.a; SPECULAR = .35;
}
