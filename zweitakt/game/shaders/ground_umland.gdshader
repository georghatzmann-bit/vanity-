shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Landschaft hinter dem Kartenrand (Luftbild 4 m)
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform float wetness;
void fragment() {
	vec3 c = texture(bild, UV).rgb; float l = dot(c, vec3(.2, .7, .1)); float mx = max(c.r, max(c.g, c.b)); float s = (mx - min(c.r, min(c.g, c.b))) / (mx + .01);
	float grey = 1.0 - smoothstep(.12, .34, s); c = max(mix(vec3(l), c, 1.45), vec3(.004)); c *= mix(.80, .47, grey); float e = dot(c, vec3(.21, .72, .07)); c *= (min(e, .15) + max(e - .15, 0.0) * .48) / max(e, 1e-3); ALBEDO = c * mix(1.0, .7, wetness); ROUGHNESS = .96; SPECULAR = .25;
}
