shader_type spatial;
// Streuscheibe (COLOR.b = 1: oben fast klar, unten senkrechte Rillen, dazwischen eine waagerechte Kante) und Tachoglas (Staub, Kratzer, Rand dunkler)
render_mode cull_back, blend_mix, depth_draw_never, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/moped_zustand.gdshaderinc"
uniform float an = 0.0;
uniform vec3 schein : source_color = vec3(1.0, 0.93, 0.80);

void vertex() { ZUSTAND_VERTEX }

void fragment() {
	vec3 mn = normalize(zn); vec3 dx = dFdx(zp); vec3 dy = dFdy(zp); float px = max(length(dx), length(dy));
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float f = 0.04 + 0.96 * pow(1.0 - ndv, 5.0);
	float ril = step(0.5, COLOR.b); vec2 u = UV * 100.0;                         // mm, Mitte 0
	// Rillen: unten 3,5 mm, in der Mitte enger; oben nur ein breites Mittelfeld
	float unten = smoothstep(-0.4, 0.4, u.y - 4.0); float mitte = 1.0 - smoothstep(20.0, 21.0, abs(u.x));
	float teil = mix(7.0, mix(3.5, 2.6, mitte), unten); float ph = u.x / teil * TAU; float nah = 1.0 - smoothstep(0.30, 0.75, px / teil);
	float st = mix(0.10 + 0.25 * mitte, 1.0, unten); float welle = sin(ph); float kn = exp(-pow((u.y - 4.0) / 0.7, 2.0)) + exp(-pow((abs(u.x) - 20.5) / 0.6, 2.0)) * unten * 0.7;
	vec4 k = zwei(L_KRATZER, zp, dx, dy, mn, 1.0 / 90.0).t; vec4 w = zwei(L_SCHMUTZ, zp, dx, dy, mn, 1.0 / 130.0).t; vec4 q = zwei(L_ABNUTZUNG, zp, dx, dy, mn, 1.0 / 110.0).t;
	float rand = smoothstep(56.0, 71.0, length(u)) * ril;
	float staub = schmutz * ((0.10 + 0.30 * rand + 0.25 * max(mn.y, 0.0)) * mix(0.5, 1.5, w.r) + smoothstep(0.97, 1.0, w.g + schmutz * 0.02) * 0.45 + q.b * 0.22) * (1.0 - 0.7 * wetness);
	float kratz = (1.0 - k.a) * alter;
	NORMAL_MAP = vec3(clamp(0.5 + welle * 0.24 * st * nah * ril + (k.r - 0.5) * 0.10 * alter, 0.0, 1.0), clamp(0.5 + kn * 0.10 * ril * nah, 0.0, 1.0), 1.0);
	// Rillen buendeln das Bild dahinter: helle und dunkle Streifen (nicht leuchtend, nur Glas)
	float linse = mix(0.0, 0.5 + 0.5 * cos(ph), nah) * st; vec3 glas = mix(vec3(0.50, 0.545, 0.55), vec3(0.74, 0.78, 0.78), linse);
	ALBEDO = mix(mix(vec3(0.60, 0.60, 0.56), glas, ril), staubfarbe, clamp(staub * 2.0, 0.0, 1.0));
	ALPHA = clamp(mix(0.015, 0.05 + st * (0.10 + 0.20 * linse) + kn * 0.18 + rand * 0.12, ril) + staub * mix(0.25, 0.75, ril) + kratz * 0.12 + f * 0.75, 0.0, 0.94);
	ROUGHNESS = clamp(0.035 + staub * 0.7 + kratz * 0.15, 0.03, 0.9); SPECULAR = 0.5; METALLIC = 0.0;
	EMISSION = schein * an * ril * (1.1 + 1.4 * linse) * (1.0 - rand * 0.5);
}
