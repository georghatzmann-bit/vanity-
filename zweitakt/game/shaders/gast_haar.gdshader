shader_type spatial;
render_mode cull_disabled;
#include "gast.gdshaderinc"
void fragment() {
	vec4 c = texture(farbe, vec2(clamp(UV.x, 0.758, 0.992), UV.y));          // 16 Punkte Abstand vom Rand des Haarfelds (0.75 bis 1): daneben liegen Haut und Kleidung und blitzten von weitem hell durch
	ALBEDO = c.rgb * (FRONT_FACING ? 1.0 : 0.55); ROUGHNESS = 0.6 - 0.2 * wetness; SPECULAR = 0.14; ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = 0.42;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
