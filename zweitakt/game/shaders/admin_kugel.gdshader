shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Discokugel: jeder Spiegel zeigt eine von vier Lampen, sobald er sie einfaengt; beim Drehen wandern die Lichter ruhig ueber die Kugel
uniform vec3 a : source_color = vec3(1.0); uniform vec3 b : source_color = vec3(1.0); uniform float hell = 1.0; varying flat vec3 n; varying vec3 w;
void vertex() { n = normalize(MODEL_NORMAL_MATRIX * NORMAL); w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float l(vec3 r, vec3 d, float s) { return pow(max(dot(r, normalize(d)), 0.0), s); }
void fragment() {
	vec3 r = reflect(normalize(w - CAMERA_POSITION_WORLD), n); vec3 c = vec3(.05, .055, .07) + vec3(.16, .17, .20) * (r.y * .5 + .5); c += a * (l(r, vec3(1.0, .3, .4), 7.0) + .7 * l(r, vec3(-.6, -.5, .5), 9.0)); c += b * (l(r, vec3(-1.0, .5, -.3), 7.0) + .7 * l(r, vec3(.4, -.6, -.8), 9.0)); c += vec3(1.0) * l(r, vec3(.2, 1.0, .3), 26.0); ALBEDO = c * hell;
}
