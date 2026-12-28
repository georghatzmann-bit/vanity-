shader_type spatial;
render_mode diffuse_lambert;
// Dachhaut fuer "niedrig" (0.2.4.1): wie bld_dach, aber einfaches Rauschen und ohne Ziegelrelief (die Rille kommt aus der Farbe und dem Kontaktschatten der Ziegelprobe). Gleiche Parameter, buildings.gd tauscht nur den Shader
#include "res://shaders/bld_lib.gdshaderinc"
varying flat int lay;
varying flat vec4 cu;
varying flat vec3 tint;
void vertex() { lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; tint = s2l(COLOR.rgb); }
void fragment() {
	vec2 k = KACHEL[lay]; vec3 q = vec3(UV.x / k.x, -UV.y / k.y, float(lay)), o = texture(t_orm, q).rgb, base = cu.b * 255. > .5 ? texture(dachatlas, UV2).rgb : tint; bool ziegel = lay >= 11 && lay <= 13;
	if (ziegel) base = ziegelton(base);
	float g = vn(UV * .6 + cu.g * 50.); vec3 alb = base * texture(t_alb, q).rgb * 2. * (.93 + .14 * g) * mix(.75, 1., o.r);
	if (lay >= 14) { float p2 = vn(UV * 2.3 + cu.g * 13.); alb *= (.86 + .28 * p2) * mix(.86, 1.08, smoothstep(.30, .70, g)); }
	if (ziegel) alb = mix(alb, alb * vec3(.62, .68, .50) + vec3(.006, .010, .003), smoothstep(.60, .95, vn(UV * 1.7 + cu.g * 77.)) * smoothstep(9., 0., UV.y) * .45);
	float na = wetness * (.65 + .35 * g); alb *= 1. - .34 * na;
	ALBEDO = alb; ROUGHNESS = mix(clamp(o.g, .1, 1.), .26, na * .85); AO = o.r; AO_LIGHT_AFFECT = .35; SPECULAR = .42;
}
