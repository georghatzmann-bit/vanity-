shader_type spatial;
render_mode cull_disabled;
#include "gast.gdshaderinc"
void fragment() {
	vec4 c = texture(farbe, UV); ALBEDO = c.rgb * (FRONT_FACING ? 1.0 : 0.55); ROUGHNESS = 0.6 - 0.2 * wetness; SPECULAR = 0.14; ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = 0.42;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
