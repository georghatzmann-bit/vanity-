shader_type spatial;
render_mode cull_disabled;
// Fernstufe: ganzes Haus in einem Material, Fenster als Flaechen
#include "res://shaders/bld_lib.gdshaderinc"
varying flat int lay;
varying flat vec4 cu;
varying flat vec3 tint;
varying flat vec2 sz;
void vertex() { lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; tint = s2l(COLOR.rgb); sz = UV2; }
void fragment() {
	vec3 alb = tint; float ro = .88, ao = cu.r, sp = .35;
	if (lay == 17) {
		int c = int(cu.b * 255. + .5); int ty = c >> 4, bits = c & 15; vec2 p = (UV - vec2(.5, 0)) * sz; float s = cu.r;
		ao = .85; vec2 d = vec2(sz.x * .5 - abs(p.x), min(p.y, sz.y - p.y)); float fw = .10; bool rah = min(d.x, d.y) < fw || ((bits & 1) == 1 && ty == 0 && abs(p.x) < .07);
		bool gl = ty <= 1 && !rah;
		if (ty == 0 && (bits & 4) != 0) { float y = sz.y - .165 - cu.a * (sz.y - .165); if (p.y > y) { gl = false; alb = vec3(.55); } }
		if (ty == 1) gl = min(d.x, d.y) > .06 && p.y > .3 && abs(fract(UV.x * 3. + .5) - .5) * sz.x / 3. > .03;
		if (ty == 3) alb *= .8 + .2 * smoothstep(.0, .06, abs(fract(UV.y * (sz.y > 2.6 ? 6. : 4.)) - .02));
		if (gl) {
			float c1 = step(.42, h11(s * 71.3)); alb = mix(vec3(.018, .021, .025), vec3(.34, .33, .31) * (.7 + .3 * sin(p.x * 34.)), c1 * .55 * smoothstep(0., .35, abs(p.x) / sz.x + .15)); ro = .08; sp = .9; ao = 1.;
			float on = step(h11(s * 13.7 + cu.g), ty == 1 ? .75 : .46) * night; EMISSION = warm(h11(s * 5.1)) * on * (1.0 + 1.6 * h11(s * 9.9)) * (.35 + .65 * c1);
		}
	} else {
		if (lay == 6 || lay >= 10 && lay <= 15) { if (cu.b * 255. > .5) alb = texture(dachatlas, UV2).rgb; ro = lay == 6 ? .5 : .8; }
		else { alb *= .93 + .14 * fbm(UV * .35 + cu.g * 91.); if (lay < 10) { ao *= mix(.6, 1., smoothstep(0., .8, UV2.y)); alb *= mix(vec3(1.), vec3(.72, .67, .6), smoothstep(.8, 0., UV2.x)); } }
	}
	{ float na = wetness * (cu.b * 255. > .5 ? 1. : .3); alb *= 1. - .3 * na; ro = mix(ro, .35, na * .7); }
	ALBEDO = alb; ROUGHNESS = ro; AO = ao; AO_LIGHT_AFFECT = .25; SPECULAR = sp;
}
