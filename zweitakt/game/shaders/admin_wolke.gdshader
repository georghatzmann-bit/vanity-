shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// Rauch am Himmel nach einem Feuerwerk: weiche Ballen, die aufgehen, mit dem Wind ziehen und verschwinden.
// MODEL_MATRIX: Spalte 0 Anfangstempo, 1 (Startzeit, Leben, Zufall), 2 (Groesse am Anfang, am Ende, 0), 3 Ort.  COLOR = Farbe, a = Dichte
uniform float jetzt = 0.0; uniform vec3 licht = vec3(.5); uniform vec3 luft = vec3(0.0);
varying vec4 f; varying float s;
float h(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p), q = fract(p); q = q * q * (3.0 - 2.0 * q); return mix(mix(h(i), h(i + vec2(1.0, 0.0)), q.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), q.x), q.y); }
void vertex() {
	vec3 v0 = MODEL_MATRIX[0].xyz, z = MODEL_MATRIX[1].xyz, b = MODEL_MATRIX[2].xyz, p = MODEL_MATRIX[3].xyz; float t = jetzt - z.x, k = t / z.y; s = z.z; float g = 0.0; f = vec4(0.0);
	if (t > 0.0 && k < 1.0) { p += v0 * (1.0 - exp(-1.6 * t)) / 1.6 + luft * t; g = mix(b.x, b.y, 1.0 - exp(-1.4 * t)); f = vec4(COLOR.rgb * licht, COLOR.a * smoothstep(0.0, .06, k) * (1.0 - smoothstep(.25, 1.0, k))); }
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(UV.x - .5, UV.y - .5, 0.0) * g; NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() { vec2 q = UV - .5; float r = length(q) * 2.0; float w = n(q * 5.0 + s * 40.0) * .6 + n(q * 11.0 + s * 71.0) * .4; float a = (1.0 - smoothstep(.15, 1.0, r + (w - .5) * .7)); ALBEDO = f.rgb * (.85 + .3 * w); ALPHA = f.a * a; }
