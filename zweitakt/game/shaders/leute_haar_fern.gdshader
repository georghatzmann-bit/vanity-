shader_type spatial;
render_mode cull_disabled;
#include "leute.gdshaderinc"
instance uniform vec3 haarf = vec3(1.0);
void fragment() {
	vec4 c = texture(farbe, UV); ALBEDO = c.rgb * haarf * (FRONT_FACING ? 1.0 : 0.5); ROUGHNESS = 0.58 - 0.2 * wetness; SPECULAR = 0.22; ALPHA = c.a * 1.15; ALPHA_SCISSOR_THRESHOLD = 0.40;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
