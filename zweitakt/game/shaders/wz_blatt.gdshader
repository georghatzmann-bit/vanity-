shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;
global uniform vec3 wind;
global uniform float wetness;
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
void vertex() { vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; float h = clamp(VERTEX.y, 0.0, 1.5); VERTEX += wind * h * .012 * (sin(TIME * 2.3 + w.x * 1.7 + w.z * 2.1) + .5 * sin(TIME * 5.1 + w.z * 6.0)); }
void fragment() {
	vec4 t = texture(bild, UV); ALPHA = t.a; ALPHA_SCISSOR_THRESHOLD = .42; vec3 n = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, .12)); NORMAL = n;
	ALBEDO = t.rgb * COLOR.rgb * 1.02; ROUGHNESS = mix(.72, .3, wetness); SPECULAR = .3; BACKLIGHT = ALBEDO * .45;
}
