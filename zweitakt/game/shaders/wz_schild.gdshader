shader_type spatial;
// Aufdrucke aus tex/schilder.png. COLOR.a: 1 = matt, .5 = Leuchtkasten (nachts), .25 = Bildschirm (immer an)
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
global uniform float night;
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
varying flat int art;
void vertex() { art = COLOR.a > .75 ? 0 : (COLOR.a > .35 ? 1 : 2); }
void fragment() {
	vec3 t = texture(bild, UV).rgb * COLOR.rgb; ALBEDO = art == 2 ? t * .25 : t * .92; ROUGHNESS = art == 0 ? .5 : .22; SPECULAR = .5;
	EMISSION = art == 0 ? vec3(0.0) : (art == 1 ? t * mix(.12, 1.7, night) : t * mix(1.15, 1.5, night));
}
