shader_type spatial;
// Klare Scheibe: fast unsichtbar von vorn, spiegelt flach betrachtet
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;
global uniform float night;
uniform vec3 ton : source_color = vec3(.06, .075, .08);
void fragment() {
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	ALBEDO = ton; ROUGHNESS = .03; METALLIC = .0; SPECULAR = .9; ALPHA = mix(.16, .10, night) + f * mix(.65, .4, night);
}
