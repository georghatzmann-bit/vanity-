shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rausch : filter_linear_mipmap, repeat_enable;
// COLOR.r: 0 = Becken, 1 = Strahl/fallendes Wasser
varying float st;
void vertex() { st = COLOR.r; if (st > .5) { VERTEX.xz += NORMAL.xz * .006 * sin(TIME * 21.0 + UV.y * 40.0); } }
void fragment() {
	vec2 u = UV * 1.6; float m = length(UV); vec3 a = texture(nor, u + TIME * vec2(.05, .03)).xyz; vec3 b = texture(nor, u * 1.7 - TIME * vec2(.03, .06)).xyz;
	if (st > .5) {
		float s = texture(rausch, vec2(UV.x * 3.0, UV.y * .7 - TIME * 1.9)).r; ALBEDO = mix(vec3(.55, .66, .70), vec3(.95), s); ALPHA = .30 + .55 * s * s; ROUGHNESS = .12; SPECULAR = .8;
	} else { ALBEDO = COLOR.g * vec3(.03, .10, .11) + vec3(.012, .03, .032); ALPHA = .86; ROUGHNESS = .05; SPECULAR = .7; NORMAL_MAP = normalize(a + b); NORMAL_MAP_DEPTH = .8; }
}
