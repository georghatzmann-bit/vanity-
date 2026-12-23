shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
global uniform vec3 wind;
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
void vertex() {
	float a = COLOR.a; float s = clamp(length(wind), .2, 2.5); float ph = TIME * (2.2 + s) - UV.x * 160.0 - UV.y * 40.0; vec3 k = VERTEX;
	VERTEX.z += a * (.16 * sin(ph) + .07 * sin(ph * 1.9 + 1.0)) * s; VERTEX.y -= a * .05 * (1.0 + sin(ph * .7)) / s; VERTEX.x -= a * a * .10 / s;
	NORMAL = normalize(vec3(-.55 * a * cos(ph), 0.0, 1.0));
}
void fragment() { NORMAL = FRONT_FACING ? NORMAL : -NORMAL; vec3 t = texture(bild, UV).rgb * COLOR.rgb; ALBEDO = t * .9; ROUGHNESS = .9; BACKLIGHT = t * .5; }
