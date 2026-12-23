shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Gelaende mittel/fern: Luftbild + Makronormalen
#include "ground_common.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz; vec2 mn = texture(nrm_tex, p / WORLD + .5).rg * 2.0 - 1.0; vec3 n = normalize(vec3(mn.x, sqrt(max(.05, 1.0 - dot(mn, mn))), mn.y));
	vec3 a = grade(ortho_raw(p)); float ro = .96, sp = .25; wet(a, ro, n, n, sp, .7, -1.0, wetness * .8);
	ALBEDO = a; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = ro; SPECULAR = sp;
}
