shader_type spatial;
// Abgasstrahl des Mini-Triebwerks: COLOR.b = 0 Mantel, 1 Kern. Laenge folgt dem Schub
render_mode cull_disabled, unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float schub = 0.0;
uniform float zeit = 0.0;
varying float l; varying float kern;
float r1(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float rau(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(r1(i), r1(i + vec2(1, 0)), f.x), mix(r1(i + vec2(0, 1)), r1(i + vec2(1, 1)), f.x), f.y); }
void vertex() { l = UV.y; kern = COLOR.b; float s = mix(0.12, 1.0, schub); VERTEX.z *= s * (0.95 + 0.05 * sin(zeit * 61.0)); VERTEX.xy *= 1.0 + l * 0.12 * sin(zeit * 47.0 + l * 9.0); }
void fragment() {
	float ndv = abs(dot(normalize(NORMAL), VIEW)); float n = rau(vec2(UV.x * 0.7 + l * 3.0, l * 7.0 - zeit * 13.0)) * 0.6 + rau(vec2(UV.x * 1.9, l * 17.0 - zeit * 24.0)) * 0.4;
	float a = pow(1.0 - l, 1.5) * smoothstep(0.0, 0.05, l + 0.05) * (0.45 + 0.9 * n) * smoothstep(0.02, 0.10, schub);
	vec3 mantel = mix(vec3(0.16, 0.30, 1.0), vec3(1.0, 0.32, 0.05), smoothstep(0.05, 0.55, l + n * 0.18)); float ringe = 0.55 + 0.75 * pow(0.5 + 0.5 * cos(l * 38.0), 4.0) * (1.0 - l);
	ALBEDO = mix(mantel * 1.5, vec3(1.0, 0.80, 0.55) * 4.0 * ringe, kern) * a * mix(pow(ndv, 1.3), 1.0, kern * 0.5) * schub;
}
