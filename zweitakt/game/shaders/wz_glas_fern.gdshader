shader_type spatial;
// Fernstufe der Schaufenster: undurchsichtig, spiegelnd, innen warm beleuchtet
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
global uniform float night;
uniform sampler2D rausch : filter_linear_mipmap, repeat_enable;
void fragment() {
	float r = texture(rausch, UV * vec2(.11, .07)).b; float h = fract(UV.y * .3);
	ALBEDO = vec3(.03, .033, .036); ROUGHNESS = .07; SPECULAR = .8;
	EMISSION = COLOR.rgb * vec3(1.0, .72, .42) * (.35 + .9 * r) * mix(.10, 1.5, night);
}
