shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// FEUERWERK (fx/admin_feuerwerk.gd): jeder Stern ist ein Streifen, der seiner eigenen Flugbahn nachzieht. Alles aus einer Formel, die Karte rechnet, das Spiel nicht.
// MODEL_MATRIX: Spalte 0 Anfangstempo, 1 (Startzeit, Leben, Zufall), 2 (Bremse 1/s, Schwerkraft m/s2, Schweif s), 3 Ort.  COLOR = Farbe am Anfang, a = Dicke m.  INSTANCE_CUSTOM = Farbe am Ende, a = Art: 0 Stern, 1 steigende Rakete, 2 glitzert
uniform float jetzt = 0.0;
uniform float hell = 6.0;
uniform float deck = .0;            // tags: der Stern deckt den hellen Himmel ab, sonst waere er unsichtbar
uniform vec3 luft = vec3(0.0);
varying vec4 f; varying float gl; varying float kopf;
vec3 bahn(vec3 o, vec3 v, vec3 b, float t) { if (b.x < .01) return o + v * t - vec3(0.0, .5 * b.y * t * t, 0.0); float e = (1.0 - exp(-b.x * t)) / b.x; return o + v * e - vec3(0.0, b.y * (t - e) / b.x, 0.0) + luft * (t - e); }
void vertex() {
	vec3 v0 = MODEL_MATRIX[0].xyz, z = MODEL_MATRIX[1].xyz, b = MODEL_MATRIX[2].xyz, o = MODEL_MATRIX[3].xyz; float t = jetzt - z.x, k = t / z.y; vec3 p = o;
	if (t > 0.0 && k < 1.0) {
		float lang = b.z * (1.0 - .6 * smoothstep(.75, 1.0, k)); float tt = max(t - UV.y * min(lang, t), 0.0); p = bahn(o, v0, b, tt); vec3 d = bahn(o, v0, b, tt + .03) - bahn(o, v0, b, max(tt - .03, 0.0)); vec3 zu = CAMERA_POSITION_WORLD - p; float w = length(zu);
		vec3 x = cross(d, zu); float xl = length(x); x = xl > 1e-5 ? x / xl : vec3(1.0, 0.0, 0.0); float dick = max(COLOR.a, w * .0025) * mix(1.0, .25, UV.y); if (UV.y < .01) p += normalize(d + vec3(1e-5)) * dick * .8; p += x * dick * (UV.x - .5) * 2.0;
		float aus = 1.0 - smoothstep(.55, 1.0, k); if (INSTANCE_CUSTOM.a > 1.5) aus *= .55 + .45 * sin(jetzt * 11.0 + z.z * 90.0) * smoothstep(.3, .6, k);
		vec3 c = mix(COLOR.rgb, INSTANCE_CUSTOM.rgb, smoothstep(.25, .6, k)); c = pow(max(c, vec3(.001)), vec3(1.7));          // satt, sonst wird im hellen Kern alles weiss
		 kopf = 1.0 - UV.y; gl = aus * mix(1.0, .10, pow(UV.y, .6)); f = vec4(mix(c, vec3(1.0, .95, .85), .45 * (1.0 - smoothstep(0.0, .13, t))), 1.0);
	} else { gl = 0.0; f = vec4(0.0); kopf = 0.0; }
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz; NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() { float x = abs(UV.x - .5) * 2.0; float a = (1.0 - x * x) * gl; ALBEDO = f.rgb * (hell * a * (1.0 + .8 * kopf * kopf)); ALPHA = clamp(a * deck * 1.6, 0.0, .96); }
