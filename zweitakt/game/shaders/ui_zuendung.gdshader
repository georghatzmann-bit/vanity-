shader_type canvas_item;
// Der dunkle Ladeschirm brennt vom Funken aus weg und gibt die Stadt frei. a = 0 zu, 1 = offen.
uniform float a = 0.;
uniform vec2 mitte = vec2(.5, .5);
uniform float seiten = 1.777;
uniform vec4 grund : source_color = vec4(.031, .036, .047, 1.);
float h(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 v) { vec2 i = floor(v), f = fract(v); f = f * f * (3. - 2. * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 q = (UV - mitte) * vec2(seiten, 1.); float r = length(q);
	float w = n(q * 5.) * .5 + n(q * 13. + 4.) * .28 + n(q * 34.) * .14 + n(q * 80.) * .08; float d = r * .62 + w * .55 - a * 2.05 + .16;
	float glut = exp(-max(d, 0.) * 24.) * step(0., d) * smoothstep(0., .04, a);
	vec3 c = grund.rgb + vec3(1., .42, .06) * glut * 1.5 + vec3(1., .85, .55) * pow(glut, 4.) * 1.6;
	float blitz = exp(-r * 3.2) * smoothstep(0., .02, a) * exp(-a * 12.) * 1.8; c += vec3(1., .78, .45) * blitz;
	COLOR = vec4(c, smoothstep(-.012, .004, d) * step(a, .999));
}
