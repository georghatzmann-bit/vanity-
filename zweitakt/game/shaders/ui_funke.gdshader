shader_type canvas_item;
render_mode blend_add;
// Zuendfunke: heller Kern, Strahlen, umherfliegende Glut. Quadrat, Mitte = Funke.
uniform float kraft = 1.;
float h(float v) { return fract(sin(v * 127.1) * 43758.5453); }
void fragment() {
	vec2 p = (UV - .5) * 2.; float r = length(p), w = atan(p.y, p.x), t = floor(TIME * 30.);
	float s = exp(-r * 26.) * 3.2 + exp(-r * 7.) * .42 + exp(-r * 2.8) * .10;
	for (int i = 0; i < 9; i++) { float k = float(i) + t * 11.; float a = h(k) * 6.2832, l = .16 + .62 * h(k + .5); float dw = abs(mod(w - a + 3.14159, 6.28318) - 3.14159);
		s += exp(-dw * r * 95.) * smoothstep(l, l * .2, r) * .55 * h(k + .7); }
	for (int i = 0; i < 22; i++) { float k = float(i) * 3.7; float z = fract(TIME * (.9 + h(k)) + h(k + 1.)); float a = mix(1.2, 5.1, h(k + floor(TIME * (.9 + h(k)) + h(k + 1.)) * .37)); vec2 q = vec2(cos(a) * .8 - .25, sin(a)) * z * (.35 + .6 * h(k + 2.)); q.y += z * z * .45;
		s += smoothstep(.016 * (1. - z), 0., length(p - q)) * (1. - z) * 1.6; }
	s *= kraft * smoothstep(1., .55, r); COLOR = vec4(mix(vec3(1., .46, .07), vec3(1., .95, .82), clamp(s * .55, 0., 1.)) * s, 1.);
}
