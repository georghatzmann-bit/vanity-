shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// FLUG DURCH DEN RISS: ein Rohr um die Kamera, Lichtstreifen rasen vorbei, am Ende ist es hell
uniform vec3 a : source_color = vec3(1.0, .1, .12); uniform vec3 b : source_color = vec3(.14, .36, 1.0); uniform float jetzt = 0.0; uniform float deck = 1.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
void fragment() {
	float y = clamp(UV.y * 2.0, 0.0, 1.0); vec3 c = mix(b, a, .5 + .5 * sin(UV.x * 6.2832 + y * 5.0 + jetzt)) * .05;
	for (int k = 0; k < 3; k++) { float zahl = 36.0 + float(k) * 24.0; float x = fract(UV.x + y * .10 + float(k) * .13) * zahl; float z = floor(x), f = fract(x); float r1 = h(vec2(z, 1.0 + float(k)));
		float s = fract(y * (1.2 + r1 * 1.6) - jetzt * (1.1 + r1 * 1.5) + r1 * 7.0); c += mix(a, b, step(.5, h(vec2(z, 9.0 + float(k))))) * smoothstep(.45, 1.0, s) * smoothstep(0.0, .3, f) * smoothstep(1.0, .7, f) * step(.35, h(vec2(z, 5.0 + float(k)))) * (1.0 - .2 * float(k)) * 1.7; }
	c += vec3(1.0, .96, .92) * exp(-y * 16.0) * 2.0; ALBEDO = c; ALPHA = deck;
}
