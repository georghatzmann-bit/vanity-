shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Bach und Becken: zwei Wellenlagen, Tiefe aus dem Tiefenpuffer, Uferschaum. UV = (Fliessrichtung m, quer m), UV2.x = Fliesstempo
#include "ground_common.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
global uniform vec3 wind;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hgt(vec2 p) { return texture(crack_tex, p).b; }
void fragment() {
	float sp = UV2.x; vec2 q = mix(wp.xz, UV, step(.01, sp)); vec2 a = q / 2.3 - vec2(TIME * (.05 + sp * .5), TIME * .02 * (1.0 - sp)), b = q.yx / 1.1 - vec2(TIME * .03, TIME * (.04 + sp * .62)); float e = .012; float ch = .12 + .28 * sp + .04 * length(wind);
	vec2 g = vec2(hgt(a + vec2(e, 0.0)) - hgt(a - vec2(e, 0.0)), hgt(a + vec2(0.0, e)) - hgt(a - vec2(0.0, e))) + vec2(hgt(b + vec2(0.0, e)) - hgt(b - vec2(0.0, e)), hgt(b + vec2(e, 0.0)) - hgt(b - vec2(e, 0.0))) * .6;
	vec3 n = normalize(vec3(-g.x * ch * 6.0, 1.0, -g.y * ch * 6.0)); vec3 vn = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); vec2 suv = SCREEN_UV + (vn - normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)).xy * .035 / max(1.0, -VERTEX.z * .25);
	float d = texture(depth_tex, suv).r; vec4 v = INV_PROJECTION_MATRIX * vec4(suv * 2.0 - 1.0, d, 1.0); float th = max(0.0, (-v.z / v.w) - (-VERTEX.z)); if (th <= 0.0) { suv = SCREEN_UV; d = texture(depth_tex, suv).r; v = INV_PROJECTION_MATRIX * vec4(suv * 2.0 - 1.0, d, 1.0); th = max(0.0, (-v.z / v.w) - (-VERTEX.z)); }
	vec3 bed = texture(screen_tex, suv).rgb; vec3 ab = exp(-th * vec3(1.9, 1.7, 2.6)); vec3 deep = mix(vec3(.030, .028, .016), vec3(.014, .026, .020), step(sp, .01)); float fr = pow(1.0 - clamp(dot(VIEW, vn), 0.0, 1.0), 5.0);
	float foam = (1.0 - smoothstep(.0, .05, th)) * smoothstep(.52, .75, hgt(q / 1.3 - vec2(TIME * sp * .4, 0.0))) * sp * .7;
	ALBEDO = mix(deep, vec3(.5), foam); EMISSION = bed * ab * (1.0 - fr) * (1.0 - foam) * .85; ALPHA = 1.0; NORMAL = vn; ROUGHNESS = .06 + foam * .5; SPECULAR = .5; METALLIC = 0.0;
}
