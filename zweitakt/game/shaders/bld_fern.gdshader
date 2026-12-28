shader_type spatial;
render_mode cull_disabled, depth_draw_always;   // Tiefe auch beim Ueberblenden, sonst schimmert die Wand durch Balken und Fenster
// Fernstufe: ganzes Haus in einem Material, Fenster als Flaechen
#include "res://shaders/bld_lib.gdshaderinc"
#include "res://shaders/spiegel.gdshaderinc"
varying flat int lay;
varying flat float nord;
varying flat vec4 cu;
varying flat vec3 tint;
varying flat vec2 sz;
void vertex() {
	nord = smoothstep(.25, -.45, NORMAL.z); lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; tint = s2l(COLOR.rgb); sz = UV2;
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
			bool laden = ty == 1; vec4 st = laden ? vec4(0.) : stoff(p, sz, s, .05); vec3 c = vec3(.40, .37, .33), wo = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz, wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
			alb = st.rgb * st.a * .46; ro = .06; sp = .95; ao = 1.; float on = max(licht_an(s, laden), laden ? 0. : licht_weckt(s, wo.xz));
			EMISSION = c * (sp_grund * (laden ? .42 : .17) + (laden ? laden_tag() * vec3(.90, .83, .71) : vec3(0.))) * (1. - st.a) + warm(h11(s * 5.1)) * on * licht_kraft(s) * mix(c * (laden ? 3. : 1.9), st.rgb * 1.2, st.a);
			RADIANCE = vec4(spiegelung(wo + wn * 2.2, reflect(normalize(wo - CAMERA_POSITION_WORLD), wn)), 1.);
		}
	} else {
		if (lay == 6 || lay >= 10 && lay <= 15) { if (cu.b * 255. > .5) { alb = texture(dachatlas, UV2).rgb; if (lay >= 11 && lay <= 13) { alb = ziegelton(alb); alb *= mix(vec3(1.), vec3(.86, .89, .82), nord); } } ro = lay == 6 ? .5 : .8; }
		else { alb *= .93 + .14 * fbm(UV * .35 + cu.g * 91.); if (lay < 10) { ao *= mix(.6, 1., smoothstep(0., .8, UV2.y)); float A = float(int(cu.a * 255. + .5) & 127) / 127.; alb *= mix(vec3(1.), vec3(.72, .67, .6), smoothstep(.8, 0., UV2.x) * mix(.4, 1.2, A)) * mix(vec3(1.), vec3(.87, .86, .84), A) * mix(vec3(1.), vec3(.84, .83, .80), A * exp(-max(UV2.y, 0.) * .55)); } }
	}
	{ float na = wetness * (cu.b * 255. > .5 ? 1. : .3); alb *= 1. - .3 * na; ro = mix(ro, .35, na * .7); }
	ALBEDO = alb; ROUGHNESS = ro; AO = ao; AO_LIGHT_AFFECT = .25; SPECULAR = sp;
}
