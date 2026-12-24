shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Gelaende nah: Detail-PBR nach Steuerkarte, Farbton aus dem Luftbild; Wege (Schotter/Erde) weich eingeblendet
#include "ground_common.gdshaderinc"
varying vec3 wp; varying vec3 wn; varying vec2 road_uv; varying vec4 road_p; varying vec2 road_q;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; road_uv = UV; road_p = COLOR; road_q = UV2; }
void mixin(inout vec3 A, inout vec2 N, inout float R, inout float O, inout float W, inout float HH, vec3 a, Lay l, float w) {
	float k = w * w * exp2(l.h * 5.0); A += a * k; N += l.n * k; R += l.r * k; O += l.o * k; HH += l.h * k; W += k;
}
void fragment() {
	vec2 p = wp.xz; float dist = -VERTEX.z; float far = smoothstep(detail_near, detail_far, length(VERTEX));
	vec2 mn = texture(nrm_tex, p / WORLD + .5).rg * 2.0 - 1.0; vec3 base_n = normalize(vec3(mn.x, sqrt(max(.05, 1.0 - dot(mn, mn))), mn.y));
	float hart = 0.0; vec3 alb = vec3(0.0); vec2 dn = vec2(0.0); float ro = .95, ao = 1.0, hh = .5;
	vec4 lowf = texture(crack_tex, p / 73.0); vec4 mid = texture(crack_tex, p / 12.0); float mac = lowf.b * .6 + mid.b * .4;
	if (far < .999) {
		vec4 c = texture(ctrl_tex, p / WORLD + .5); c /= dot(c, vec4(1.0)) + .001; vec3 tint = tint_at(p);
		vec3 A = vec3(0.0); vec2 N = vec2(0.0); float R = 0.0, O = 0.0, W = 0.0, HH = 0.0;
		// Wegemaske: seitlicher Abstand + Rauschen
		float at = abs(road_uv.y), hw = road_q.x; float sumr = road_p.r + road_p.g + road_p.b; float edge = (mid.b - .5) * .7 + (lowf.a - .5) * .5;
		float trk = sumr > .01 && at < 40.0 ? smoothstep(hw + .28, hw - .30, at + edge) * min(sumr, 1.0) : 0.0;
		c *= 1.0 - trk;
		if (c.r > .02) {   // Gras: saftig <-> mager/erdig
			float m = smoothstep(.40, .62, mac + (mid.b - .5) * .3); vec3 tg = mix(vec3(.050, .084, .022), tint, .60);
			if (m < .98) { Lay l = lay_d(p, 0, 1.25, dist); mixin(A, N, R, O, W, HH, recolor(l, 0, tg), l, c.r * (1.0 - m)); }
			if (m > .02) { Lay l = lay_d(p, 1, 1.3, dist); mixin(A, N, R, O, W, HH, recolor(l, 1, mix(tg, vec3(.098, .092, .042), .35)), l, c.r * m); }
		}
		if (c.g > .02) { Lay l = lay_d(p, 5, 1.6, dist); mixin(A, N, R, O, W, HH, recolor(l, 5, mix(vec3(.105, .070, .042), tint * .72, .7)), l, c.g); }
		if (c.b > .02) {   // Hof: Pflaster oder alter Asphalt, je Grundstueck wechselnd
			float s = smoothstep(.478, .492, textureLod(crack_tex, p / 190.0, 5.4).b);   // grob abgetastet: keine kleinen Asphaltinseln im Pflaster
			vec3 tp = mix(vec3(.17, .165, .155), tint, .55);
			if (s < .99) { Lay l = lay_1(p.yx, 12, 1.0); l.n = l.n.yx * vec2(-1.0, -1.0); mixin(A, N, R, O, W, HH, recolor(l, 12, tp) * (.85 + .3 * mid.b), l, c.b * (1.0 - s)); }
			if (s > .01) { Lay l = lay_st(p, 10, 1.4); mixin(A, N, R, O, W, HH, recolor(l, 10, tp * .8), l, c.b * s); }
		}
		if (c.a > .02) {   // Wald: Laub und Moos
			float m = smoothstep(.42, .62, mac); vec3 tw = vec3(.082, .056, .034);
			if (m < .98) { Lay l = lay_d(p, 3, 1.0, dist); mixin(A, N, R, O, W, HH, recolor(l, 3, tw * (.75 + .5 * mid.b)), l, c.a * (1.0 - m)); }
			if (m > .02) { Lay l = lay_st(p, 4, 1.6); mixin(A, N, R, O, W, HH, recolor(l, 4, vec3(.062, .058, .026)), l, c.a * m); }
		}
		if (trk > .02) {
			float rut = exp(-pow((at - .72) / .26, 2.0)); float mids = smoothstep(.42, .16, at + edge * .5) * (1.0 - step(40.0, hw));   // Fahrspuren, Grasnarbe in der Mitte
			float gr = clamp((road_p.r + road_p.b) / max(sumr, .01), 0.0, 1.0);
			if (gr > .02) { Lay l = lay_st(p, 7, .9); vec3 t = mix(vec3(.27, .235, .185), tint, .35) * (1.0 - .18 * rut); mixin(A, N, R, O, W, HH, recolor(l, 7, t), l, trk * gr); }
			if (gr < .98) { Lay l = lay_st(p, 6, 1.5); vec3 t = mix(vec3(.105, .078, .050), vec3(.16, .125, .085), mac) * (1.0 - .25 * rut); mixin(A, N, R, O, W, HH, recolor(l, 6, t), l, trk * (1.0 - gr)); }
			float gm = mids * trk * (1.0 - road_p.b) * mix(.5, .95, 1.0 - gr) * smoothstep(.35, .55, mac + .15);
			if (gm > .02) { Lay l = lay_st(p, 0, 1.2); mixin(A, N, R, O, W, HH, recolor(l, 0, vec3(.060, .088, .026)), l, gm * 1.3); }
		}
		hart = clamp(c.b + trk + c.g * .35, 0.0, 1.0) * (1.0 - far); W = max(W, 1e-4); alb = A / W; dn = N / W; ro = R / W; ao = O / W; hh = HH / W;
		// Makro-Variation, Bodenkontakt-Schmutz am Fahrbahnrand (grob, kiesig)
		alb *= .82 + .36 * mac; float verge = (1.0 - smoothstep(.05, .75, road_q.y + (mid.b - .5) * .8)) * (1.0 - c.b) * step(road_q.y, 6.0) * (1.0 - trk);
		if (verge > .02) { Lay l = lay_st(p, 8, 1.1); vec3 g = recolor(l, 8, vec3(.17, .145, .11)); float w = smoothstep(.35, .75, verge + l.h * .5 - .2); alb = mix(alb, g, w * .8); dn = mix(dn, l.n, w); }
	}
	vec3 o = far > .001 ? grade(ortho_raw(p)) : alb;
	alb = mix(alb, o, far); vec3 n = world_n(base_n, dn * (1.0 - far) * 1.15); ro = mix(ro, .96, far); ao = mix(ao, 1.0, far); float sp = .28;
	wet(alb, ro, n, base_n, sp, .75, hart > .3 ? mid.a * .6 + (1.0 - hh) * .35 - (1.0 - hart) * .3 : -1.0, wetness * .85);
	ALBEDO = alb; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = clamp(ro, .04, 1.0); AO = ao; AO_LIGHT_AFFECT = .35; SPECULAR = sp;
}
