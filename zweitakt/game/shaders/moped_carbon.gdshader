shader_type spatial;
// Sichtcarbon am Moped (Endtopf): dunkles Koepergewebe unter dickem Klarlack
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/teile_carbon.gdshaderinc"
void fragment() {
	vec3 c = carbon_gewebe(UV);
	ALBEDO = vec3(0.016, 0.017, 0.019) * c.z * mix(0.5, 1.0, COLOR.r); METALLIC = 0.0; ROUGHNESS = 0.42; SPECULAR = 0.45;
	NORMAL_MAP = vec3(clamp(0.5 + c.xy * 0.24, vec2(0.0), vec2(1.0)), 1.0);
	CLEARCOAT = 0.7; CLEARCOAT_ROUGHNESS = 0.06; AO = COLOR.r; AO_LIGHT_AFFECT = 0.4;
}
