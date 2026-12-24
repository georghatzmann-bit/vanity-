shader_type canvas_item;
// Schriftzug, der von einem Funken entzuendet wird. front = x-Position des Funkens (Label-Punkte), hitze = Glut hinter dem Funken, an = 1 ganz erloschen/fertig.
uniform float front = -100.;
uniform float hitze = 1.;
uniform float hoehe = 200.;
uniform vec4 kalt : source_color = vec4(.115, .130, .160, 1.);
uniform vec4 fertig : source_color = vec4(.93, .94, .965, 1.);
varying vec2 p;
float h(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 v) { vec2 i = floor(v), f = fract(v); f = f * f * (3. - 2. * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { p = VERTEX; }
void fragment() {
	float f = front + (n(p * .045 + vec2(TIME * 1.3, 0.)) - .5) * 26.;
	float d = f - p.x; float da = smoothstep(-1.5, 1.5, d);
	float glut = exp(-max(d, 0.) / 150.) * hitze, kern = exp(-max(d, 0.) / 16.) * hitze;
	float flack = .8 + .4 * n(vec2(p.x * .05 - TIME * 5., p.y * .06 + TIME * 3.));
	vec3 warm = mix(fertig.rgb, vec3(1., .52, .06), clamp(glut * flack, 0., 1.)); warm += vec3(1., .82, .5) * kern * 1.4;
	vec3 metall = warm * mix(1.05, .86, clamp(p.y / hoehe, 0., 1.));
	vec3 kk = kalt.rgb + vec3(1., .5, .1) * exp(-max(-d, 0.) / 60.) * .5 * hitze;
	COLOR.rgb = mix(kk, metall, da);
}
