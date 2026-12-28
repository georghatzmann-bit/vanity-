// Rasen und Wiese: Flecken aus trockenem Gras, Klee und sattem Gras. Boden (ground_terrain) und Halme (veg_gras) rechnen dasselbe, sonst passt die Farbe unter den Halmen nicht.
// Ergebnis: x trocken 0..1, y Klee 0..1, z sattes dunkles Gras 0..1
float rt_h(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float rt_n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(rt_h(i), rt_h(i + vec2(1.0, 0.0)), f.x), mix(rt_h(i + vec2(0.0, 1.0)), rt_h(i + vec2(1.0, 1.0)), f.x), f.y); }
vec3 rasenfleck(vec2 p) {
	float a = rt_n(p * 0.17 + 3.0), b = rt_n(p * 0.71 + 11.0), c = rt_n(p * 2.6 + 29.0); float fein = b * 0.62 + c * 0.38;
	return vec3(smoothstep(0.50, 0.78, a * 0.55 + fein * 0.45), smoothstep(0.55, 0.70, fein * 0.75 + (1.0 - a) * 0.25), smoothstep(0.52, 0.80, (1.0 - a) * 0.6 + c * 0.4));
}
// Faktor auf den Grundton
vec3 rasenton(vec3 f) { return mix(vec3(1.0), vec3(1.62, 1.18, 1.10), f.x * 0.75) * mix(vec3(1.0), vec3(0.76, 0.94, 0.84), f.y * 0.70) * mix(vec3(1.0), vec3(0.80, 0.90, 0.80), f.z * 0.6); }
