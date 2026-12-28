shader_type spatial;
render_mode cull_disabled;
#include "leute.gdshaderinc"
#include "leute_licht.gdshaderinc"
// Haarnetz: Helligkeit der Straehnen im Bild, Glanz quer zur Straehne, Rand franst aus statt weiss zu blitzen
void fragment() {
	vec2 uv = vec2(max(UV.x, 0.753), UV.y); vec4 c = texture(farbe, uv); vec4 r = texture(relief, uv);
	float lod = textureQueryLod(farbe, uv).x; vec3 n0 = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 n = falten(n0, VERTEX, uv, (r.rg * 2.0 - 1.0) * 1.1); NORMAL = n;
	float hell = dot(c.rgb, vec3(0.3, 0.6, 0.1)); float rand = 1.0 - clamp(dot(n0, VIEW), 0.0, 1.0);
	ALBEDO = c.rgb * haarf * (FRONT_FACING ? 1.0 : 0.45) * (1.0 - 0.35 * rand * rand);
	ROUGHNESS = clamp(r.b + 0.10 - 0.2 * wetness, 0.15, 1.0); SPECULAR = 0.26 * clamp(0.4 + 6.0 * hell, 0.4, 1.0) * (FRONT_FACING ? 1.0 : 0.2);
	ALPHA = c.a * (1.0 + 0.22 * max(lod, 0.0)); ALPHA_SCISSOR_THRESHOLD = 0.40;
}
