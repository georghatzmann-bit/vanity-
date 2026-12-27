shader_type spatial;
render_mode cull_disabled, depth_draw_always;   // Tiefe auch beim Ueberblenden, sonst schimmert die Wand durch Balken und Fenster
// Fernstufe: ganzes Haus in einem Material, Fenster als Flaechen
#include "res://shaders/bld_lib.gdshaderinc"
varying flat int lay;
varying flat vec4 cu;
varying flat vec3 tint;
varying flat vec2 sz;
void vertex() {
	lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; tint = s2l(COLOR.rgb); sz = UV2;
	// Beim Ueberblenden liegen Nah- und Fernstufe aufeinander: Fernstufe hauchduenn davor, dann deckt sie sauber zu
	if (!IN_SHADOW_PASS) { vec3 d = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; VERTEX += normalize(d) * min(.35, length(d) * .002); }
}
void fragment() {
	vec3 alb = tint; float ro = .88, ao = cu.r, sp = .35;
	if (lay == 17) {
		int c = int(cu.b * 255. + .5); int ty = (c >> 4) & 7, bits = c & 15; vec2 p = (UV - vec2(.5, 0)) * sz; float s = q8(cu.r);
		ao = .85; vec2 d = vec2(sz.x * .5 - abs(p.x), min(p.y, sz.y - p.y)); float fw = .10; bool rah = min(d.x, d.y) < fw || ((bits & 1) == 1 && ty == 0 && abs(p.x) < .07);
		bool gl = ty <= 1 && !rah;
		if (ty == 0 && (bits & 4) != 0) { float y = sz.y - .165 - cu.a * (sz.y - .165); if (p.y > y) { gl = false; alb = (c & 128) == 0 ? vec3(.55) : dot(tint, vec3(.33)) < .3 ? tint : vec3(.05, .052, .055); } }
		if (ty == 1) gl = min(d.x, d.y) > .06 && p.y > .3 && abs(fract(UV.x * 3. + .5) - .5) * sz.x / 3. > .03;
		if (ty == 5) { ro = .12; sp = .6; ao = 1.; }   // Solarmodul
		if (ty == 3) alb *= .8 + .2 * smoothstep(.0, .06, abs(fract(UV.y * (sz.y > 2.6 ? 6. : 4.)) - .02));
		if (gl) {
			float art = vorhang_art(s), xr = abs(p.x) / sz.x * 2., yr = p.y / sz.y, vo = ty == 1 ? 0. : art < .34 ? smoothstep(.55, .70, xr) : art < .66 ? .6 : art < .76 ? step(yr, .52) * .75 : art < .84 ? step(.6, yr) : 0.;
			vec3 c = mix(vec3(.085, .078, .070), vec3(.66, .64, .59) * (.86 + .1 * sin(p.x * 34.)), vo); alb = c * mix(ty == 1 ? .34 : .20, .30, vo); ro = .06; sp = .95; ao = 1.;
			float on = max(licht_an(s, ty == 1), ty == 1 ? 0. : licht_weckt(s, (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xz)); EMISSION = c * warm(h11(s * 5.1)) * on * (ty == 1 ? 3.0 : mix(2.4, 1.35, vo)) * licht_kraft(s) + c * mix(.022, .006, night) * (1. - on);
		}
	} else {
		if (lay == 6 || lay >= 10 && lay <= 15) { if (cu.b * 255. > .5) { alb = texture(dachatlas, UV2).rgb; if (lay >= 11 && lay <= 13) alb = ziegelton(alb); } ro = lay == 6 ? .5 : .8; }
		else { alb *= .93 + .14 * fbm(UV * .35 + cu.g * 91.); if (lay < 10) { ao *= mix(.6, 1., smoothstep(0., .8, UV2.y)); alb *= mix(vec3(1.), vec3(.72, .67, .6), smoothstep(.8, 0., UV2.x)); } }
	}
	{ float na = wetness * (cu.b * 255. > .5 ? 1. : .3); alb *= 1. - .3 * na; ro = mix(ro, .35, na * .7); }
	ALBEDO = alb; ROUGHNESS = ro; AO = ao; AO_LIGHT_AFFECT = .25; SPECULAR = sp;
}
