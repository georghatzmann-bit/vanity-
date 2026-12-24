shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/teile_carbon.gdshaderinc"
void fragment() {
	vec3 c = carbon_gewebe(UV);
	ALBEDO = vec3(0.030, 0.031, 0.034) * c.z * mix(0.5, 1.0, COLOR.r); METALLIC = 0.45; ROUGHNESS = 0.34; SPECULAR = 0.5;
	NORMAL_MAP = vec3(clamp(0.5 + c.xy * 0.21, vec2(0.0), vec2(1.0)), 1.0);
	CLEARCOAT = 1.0; CLEARCOAT_ROUGHNESS = 0.03; AO = COLOR.r; AO_LIGHT_AFFECT = 0.4;
}
