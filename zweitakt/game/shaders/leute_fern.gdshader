shader_type spatial;
render_mode cull_back;
#include "leute.gdshaderinc"
// Leute in der Ferne und auf niedrig, alle Tiere: ein Bild, keine Falten, keine Streuung. hose und haarf gibt es nur nah (hier faerbt stoff nur das Oberteil ab Zone 1)
uniform sampler2D zone : hint_default_white, filter_linear_mipmap;
instance uniform vec3 hose = vec3(1.0);
void fragment() {
	vec3 c = texture(farbe, UV).rgb; float kleid = step(UV.x, 0.5); float haut = step(0.5, UV.x) * (1.0 - step(0.75, UV.x)); float z = texture(zone, UV).a;
	c *= mix(vec3(1.0), mix(mix(vec3(1.0), hose, smoothstep(0.15, 0.42, z)), stoff, smoothstep(0.58, 0.88, z)), kleid); c *= 1.0 - 0.28 * wetness * kleid;
	ALBEDO = c; ROUGHNESS = mix(mix(0.55, 0.50, haut), 0.86, kleid) - 0.25 * wetness; SPECULAR = 0.35;
}
