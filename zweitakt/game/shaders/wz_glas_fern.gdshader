shader_type spatial;
// Fernstufe der Schaufenster: undurchsichtig, spiegelnd, innen warm beleuchtet
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
global uniform float night;
uniform sampler2D rausch : filter_linear_mipmap, repeat_enable;
#include "res://shaders/spiegel.gdshaderinc"
void fragment() {
	float r = texture(rausch, UV * vec2(.11, .07)).b; float h = fract(UV.y * .3);
	ALBEDO = vec3(.03, .033, .036); ROUGHNESS = .05; SPECULAR = .95;
	vec3 wo = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz, wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz); RADIANCE = vec4(spiegelung(wo + wn * 2.2, reflect(normalize(wo - CAMERA_POSITION_WORLD), wn)), 1.);
	EMISSION = COLOR.rgb * vec3(1.0, .72, .42) * (.35 + .9 * r) * mix(.10, 1.5, night);
}
