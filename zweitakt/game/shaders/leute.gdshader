shader_type spatial;
render_mode cull_back;
#include "leute.gdshaderinc"
void fragment() {
	vec3 c = texture(farbe, UV).rgb; float kleid = step(UV.x, 0.5); float haut = step(0.5, UV.x) * (1.0 - step(0.75, UV.x));
	c *= mix(vec3(1.0), stoff, kleid); c *= 1.0 - 0.28 * wetness * kleid;
	ALBEDO = c; ROUGHNESS = mix(mix(0.55, 0.48, haut), 0.86, kleid) - 0.25 * wetness; SPECULAR = 0.35;
	SSS_STRENGTH = 0.0;
}
