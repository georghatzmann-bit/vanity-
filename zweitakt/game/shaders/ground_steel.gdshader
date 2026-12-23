shader_type spatial;
// feuerverzinktes Gelaender/Leitplanke
#include "ground_common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { vec4 c = texture(crack_tex, vec2(wp.x + wp.z, wp.y * 2.0 + wp.x) / 5.0); ALBEDO = vec3(.42, .43, .44) * (.75 + .5 * c.b); METALLIC = .75; ROUGHNESS = .42 + .3 * c.b; }
