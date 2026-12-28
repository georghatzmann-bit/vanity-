shader_type spatial;
render_mode cull_back, sss_mode_skin;
#include "leute.gdshaderinc"
#include "leute_licht.gdshaderinc"
void fragment() {
	vec3 c = texture(farbe, UV).rgb; vec4 r = texture(relief, UV);
	float kleid = step(UV.x, 0.5), haut = step(0.5, UV.x) * (1.0 - step(0.75, UV.x));
	vec3 n = falten(NORMAL, VERTEX, UV, (r.rg * 2.0 - 1.0) * mix(0.7, 1.0, kleid)); NORMAL = n;
	float rand = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0); rand *= rand;
	c = mix(c, faerben(c, r.a, stoff, hose), kleid);
	c *= 1.0 - 0.34 * wetness * kleid;
	c *= mix(vec3(1.0), vec3(1.07, 0.96, 0.92), rand * haut);           // Haut: am Rand scheint Licht durch
	ALBEDO = c * (1.0 + 0.55 * rand * kleid * smoothstep(0.7, 0.95, r.b)); // Stoff: feine Fasern am Rand
	ROUGHNESS = clamp(r.b - (0.30 * kleid + 0.16 * haut) * wetness, 0.12, 1.0); SPECULAR = mix(mix(0.5, 0.42, haut), 0.28, kleid);
	SSS_STRENGTH = 0.30 * haut;
}
