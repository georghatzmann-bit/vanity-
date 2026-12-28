shader_type spatial;
// Altbaufenster: dunkler Raum mit Tiefe, Vorhaenge, nachts teils erleuchtet. UV in Metern, COLOR.r = Zufall je Fenster, COLOR.gb = Fenstergroesse/4 m
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
global uniform float night;
uniform sampler2D rausch : filter_linear_mipmap, repeat_enable;
uniform float stunde = 21.0;
#include "res://shaders/spiegel.gdshaderinc"
varying vec3 vt;
void vertex() {
	vec3 v = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX; vec3 n = normalize(NORMAL); vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vt = vec3(dot(v, t), v.y, dot(v, n));
}
void fragment() {
	float z = COLOR.r; vec2 g = max(COLOR.gb * 4.0, vec2(.2)); vec2 p = vec2(UV.x, -UV.y); vec2 f = p / g;
	vec3 d = normalize(vt); vec2 par = d.xy / max(d.z, .15);
	// Zimmerrueckwand in 2.6 m Tiefe, Gardine 12 cm hinter der Scheibe
	vec2 pw = p - par * 2.6; vec2 pg = (p - par * .12) / g;
	float r = texture(rausch, pw * .05 + z * 7.0).b; vec3 raum = mix(vec3(.030, .028, .026), vec3(.075, .066, .055), r) * (.55 + .45 * smoothstep(-.6, 1.4, pw.y));
	float auf = .5 - abs(pg.x - .5); float breite = mix(.10, .34, fract(z * 5.7)); float falte = .72 + .28 * sin(pg.x * g.x * 46.0 + sin(pg.y * 5.0 + z * 20.0) * .8);
	float gard = step(.22, fract(z * 3.3)) * (1.0 - smoothstep(breite - .02, breite, auf)); float schal = step(.6, fract(z * 9.1)) * smoothstep(.79, .80, pg.y);
	vec3 stoff = mix(vec3(.55, .53, .49), vec3(.42, .36, .29), fract(z * 13.0)) * falte;
	vec3 c = mix(raum, stoff * .55, max(gard, schal));
	float h = stunde < 12. ? stunde + 24. : stunde, z2 = fract(z * 41.7 + .3); float an = step(.42, fract(z * 17.3 + .11)) * max(step(h, 21.4 + 3.2 * z2 * z2), step(29.4 + 2. * fract(z * 29.1), h));      // geht nach und nach ins Bett, wie in bld_lib licht_an
	vec3 warm = mix(vec3(1.0, .62, .30), vec3(1.0, .80, .55), fract(z * 23.0));
	float zu = max(gard, schal); vec3 wo = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz, wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz + vec3(z - .5, fract(z * 7.) - .5, .5 - z) * .02);
	ALBEDO = stoff * .55 * zu; ROUGHNESS = .04; SPECULAR = .95; RADIANCE = vec4(spiegelung(wo + wn * 2.2, reflect(normalize(wo - CAMERA_POSITION_WORLD), wn)), 1.);
	EMISSION = raum * 2.2 * sp_grund * (1. - zu) + warm * night * an * mix(.55 + .55 * r, .85 * falte, max(gard, schal)) * 1.15 * smoothstep(.0, .05, f.y);
}
