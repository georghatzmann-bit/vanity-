shader_type spatial;
render_mode diffuse_lambert;
// Waende fuer "niedrig" (0.2.4.1): wie bld_wand, aber nur die Farbprobe, ohne Putzrelief, und einfaches statt vierfaches Rauschen. Gleiche Parameter und Eckdaten, buildings.gd tauscht nur den Shader
#include "res://shaders/bld_lib.gdshaderinc"
varying flat int lay;
varying flat vec4 cu;
varying flat vec3 tint;
void vertex() { lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; tint = s2l(COLOR.rgb); }
void fragment() {
	vec3 alb = tint; float ao = cu.r, ro = .85, me = 0.; float big = vn(vec2(UV.x * .5 + cu.g * 91., UV.y * .5)) * .6 + .2;
	if (lay < 16) { vec2 k = KACHEL[lay]; alb *= texture(t_alb, vec3(UV.x / k.x + cu.g * 7.3, -UV.y / k.y, float(lay))).rgb * 2.; if (lay == 6 || lay == 9) ro = .6; }
	else { ro = .42 + .2 * big; me = cu.a * .55; }
	float h = UV2.x, e = UV2.y; alb *= .95 + .10 * big;
	if (lay <= 1 || lay == 7 || lay == 10) {
		float sp = smoothstep(.75, .0, h - .35 * vn(vec2(UV.x * 3.1, UV.y * 2.) + cu.g * 40.)), st = vn(vec2(UV.x * .9 + cu.g * 60., UV.y * .16)) * .8 + .1;
		alb *= mix(vec3(1.), vec3(.60, .53, .43), sp * .55) * mix(vec3(1.), vec3(.66, .64, .60), smoothstep(.60, .92, st) * exp(-max(e, 0.) * .7) * step(e, 19.) * .18);
		alb = mix(alb, alb * vec3(.80, .84, .70), smoothstep(.55, .9, big) * smoothstep(3.5, .2, h) * .22);
	}
	ao *= mix(.55, 1., smoothstep(.0, .75, e)) * mix(.62, 1., smoothstep(-.02, .45, h));
	float na = wetness * mix(.3, 1., smoothstep(1.1, .1, h)) * smoothstep(.2, 1.6, e); alb *= 1. - .32 * na; ro = mix(ro, .45, na * .7);
	ALBEDO = alb; ROUGHNESS = ro; METALLIC = me; AO = ao; AO_LIGHT_AFFECT = .25; SPECULAR = .4;
}
