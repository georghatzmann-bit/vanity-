shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Bunter Himmel fuer die Disco: breite Baender, die langsam ziehen. Liegt nur dort, wo wirklich Himmel ist
uniform vec3 a : source_color = vec3(1.0, .1, .6); uniform vec3 b : source_color = vec3(.1, .3, 1.0); uniform float hell = 1.0; uniform float stark = 0.0; uniform float jetzt = 0.0;
varying vec3 d;
void vertex() { d = VERTEX; VERTEX = mat3(VIEW_MATRIX) * VERTEX; POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0); POSITION.z = POSITION.w * 1e-7; NORMAL = vec3(0.0, 0.0, 1.0); }
void fragment() {
	vec3 n = normalize(d); float w = atan(n.z, n.x); float h = clamp(n.y, 0.0, 1.0); float u = sin(w * 2.0 + h * 3.0 + jetzt * .22) * .5 + sin(w * 3.0 - h * 5.0 - jetzt * .17) * .35 + sin(h * 9.0 + jetzt * .3 + sin(w * 2.0) * 1.3) * .3;
	float k = smoothstep(-.8, .8, u); float band = .62 + .38 * sin(w * 9.0 + sin(h * 7.0 + jetzt * .2) * 2.0) * (1.0 - h); ALBEDO = mix(a, b, k) * hell * band; ALPHA = stark * smoothstep(-.05, .12, n.y) * mix(1.0, .55, h);
}
