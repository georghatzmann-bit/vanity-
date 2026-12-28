shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Gelaende nah: Detail-PBR nach Steuerkarte, Farbton aus dem Luftbild; Wege (Schotter/Erde) weich eingeblendet
#include "ground_common.gdshaderinc"
#include "veg_rasenton.gdshaderinc"
varying vec3 wp; varying vec3 wn; varying vec2 road_uv; varying vec4 road_p; varying vec2 road_q;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; road_uv = UV; road_p = COLOR; road_q = UV2; }
void mixin(inout vec3 A, inout vec2 N, inout float R, inout float O, inout float W, inout float HH, vec3 a, Lay l, float w) {
	float k = w * w * exp2(l.h * 5.0); A += a * k; N += l.n * k; R += l.r * k; O += l.o * k; HH += l.h * k; W += k;
}
void fragment() {
	vec2 p = wp.xz, px = dFdx(p), py = dFdy(p); float dist = -VERTEX.z; float far = smoothstep(detail_near, detail_far, length(VERTEX));
	vec2 mn = texture(nrm_tex, p / WORLD + .5).rg * 2.0 - 1.0; vec3 base_n = normalize(vec3(mn.x, sqrt(max(.05, 1.0 - dot(mn, mn))), mn.y));
	float hart = 0.0; vec3 alb = vec3(0.0); vec2 dn = vec2(0.0); float ro = .95, ao = 1.0, hh = .5;
	vec4 lowf = texture(crack_tex, p / 73.0); vec4 mid = texture(crack_tex, p / 12.0); float mac = lowf.b * .6 + mid.b * .4;
	if (far < .999) {
		vec4 c = texture(ctrl_tex, p / WORLD + .5); c /= dot(c, vec4(1.0)) + .001; vec3 tint = tint_at(p);
		float flw = min(90.0, detail_far * .4); vec3 fl = dist < flw && c.r > .02 ? rasenfleck(p) * (1.0 - smoothstep(flw * .6, flw, dist)) : vec3(0.0);
		// Die Steuerkarte hat 1,5 m je Punkt und lief weich aus: graugruener Schleier zwischen Rasen und Belag. Jetzt franst der Uebergang aus, und der Rasen gewinnt
		c *= vec4(1.30, 1.0, .70, 1.0) * (.55 + .9 * vec4(fl.z, mid.b, 1.0 - fl.z, 1.0 - mid.b)); c *= c; c /= dot(c, vec4(1.0)) + 1e-5;
		vec3 A = vec3(0.0); vec2 N = vec2(0.0); float R = 0.0, O = 0.0, W = 0.0, HH = 0.0;
		// Wegemaske: seitlicher Abstand + Rauschen
		float at = abs(road_uv.y), hw = road_q.x; float sumr = road_p.r + road_p.g + road_p.b; float edge = (mid.b - .5) * .7 + (lowf.a - .5) * .5;
		float trk = sumr > .01 && at < 40.0 ? smoothstep(hw + .28, hw - .30, at + edge) * min(sumr, 1.0) : 0.0;
		c *= 1.0 - trk;
		if (c.r > .02) {   // Gras: saftig <-> mager/erdig
			// Magere, erdige Stellen nur draussen in der Flur und nur als kleine Flecken; am Fahrbahnrand waechst Gras bis an die Kante
			float m = smoothstep(.52, .72, mac + (mid.b - .5) * .3) * .55; vec3 tg = mix(vec3(.046, .082, .020), tint, .52); float bunt = (tg.g - min(tg.r, tg.b)) / max(tg.g, .001); tg = mix(tg, vec3(.050, .082, .023) * clamp(dot(tg, vec3(.3, .6, .1)) / .067, .8, 1.35), (1.0 - smoothstep(.40, .66, bunt)) * .75);      // im Luftbild graue Raender sind trockener Rasen, kein Kies
			tg *= rasenton(fl); m = max(m, fl.x * fl.x * .35);
			tg *= mix(vec3(1.0), vec3(.66, .58, .56), (1.0 - smoothstep(6.0, 30.0, dist)) * c.r);      // zwischen den Halmen liegt Schatten
			if (m < .98) { Lay l = lay_d(p, 0, 1.25, dist, px, py); mixin(A, N, R, O, W, HH, recolor(l, 0, tg), l, c.r * (1.0 - m)); }
			if (m > .02) { Lay l = lay_d(p, 1, 1.3, dist, px, py); mixin(A, N, R, O, W, HH, recolor(l, 1, mix(tg, vec3(.070, .068, .030), .45)), l, c.r * m); }
		}
		if (c.g > .02) { Lay l = lay_d(p, 5, 1.6, dist, px, py); mixin(A, N, R, O, W, HH, recolor(l, 5, mix(vec3(.105, .070, .042), tint * .72, .7)), l, c.g); }
		if (c.b > .02) {   // Betriebshoefe und Reste: alter Asphalt (Hoefe an Wohnhaeusern sind eigene Flaechen, tools/ground_hof.py)
			Lay l = lay_g(p, 10, 1.4, px, py); mixin(A, N, R, O, W, HH, recolor(l, 10, mix(vec3(.125, .120, .110), tint * .8, .5) * (.85 + .3 * mid.b)), l, c.b);
		}
		if (c.a > .02) {   // Wald: Laub und Moos
			float m = smoothstep(.42, .62, mac); vec3 tw = vec3(.082, .056, .034);
			if (m < .98) { Lay l = lay_d(p, 3, 1.0, dist, px, py); mixin(A, N, R, O, W, HH, recolor(l, 3, tw * (.75 + .5 * mid.b)), l, c.a * (1.0 - m)); }
			if (m > .02) { Lay l = lay_g(p, 4, 1.6, px, py); mixin(A, N, R, O, W, HH, recolor(l, 4, vec3(.062, .058, .026)), l, c.a * m); }
		}
		if (trk > .02) {
			float rq = (at - .72) / .26, rut = exp(-rq * rq); float mids = smoothstep(.42, .16, at + edge * .5) * (1.0 - step(40.0, hw));   // Fahrspuren, Grasnarbe in der Mitte
			float gr = clamp((road_p.r + road_p.b) / max(sumr, .01), 0.0, 1.0);
			if (gr > .02) { Lay l = lay_g(p, 7, .9, px, py); vec3 t = mix(vec3(.27, .235, .185), tint, .35) * (1.0 - .18 * rut); mixin(A, N, R, O, W, HH, recolor(l, 7, t), l, trk * gr); }
			if (gr < .98) { Lay l = lay_g(p, 6, 1.5, px, py); vec3 t = mix(vec3(.105, .078, .050), vec3(.16, .125, .085), mac) * (1.0 - .25 * rut); mixin(A, N, R, O, W, HH, recolor(l, 6, t), l, trk * (1.0 - gr)); }
			float gm = mids * trk * (1.0 - road_p.b) * mix(.5, .95, 1.0 - gr) * smoothstep(.35, .55, mac + .15);
			if (gm > .02) { Lay l = lay_g(p, 0, 1.2, px, py); mixin(A, N, R, O, W, HH, recolor(l, 0, vec3(.060, .088, .026)), l, gm * 1.3); }
		}
		hart = clamp(c.b + trk + c.g * .35, 0.0, 1.0) * (1.0 - far); W = max(W, 1e-4); alb = A / W; dn = N / W; ro = R / W; ao = O / W; hh = HH / W;
		// Makro-Variation, Bodenkontakt-Schmutz am Fahrbahnrand (grob, kiesig)
		alb *= .82 + .36 * mac; float kante = (1.0 - smoothstep(.03, .30, road_q.y + (mid.b - .5) * .40)) * (1.0 - c.b) * step(road_q.y, 6.0) * (1.0 - trk);
		if (kante > .02) { Lay l = lay_g(p, 6, 1.1, px, py); alb = mix(alb, recolor(l, 6, vec3(.056, .045, .030)), kante * .88); dn = mix(dn, l.n, kante * .8); }      // schmaler Erdstreifen direkt an der Kante, darueber haengen die Halme
	}
	vec3 o = far > .001 ? grade(ortho_raw(p)) : alb;
	alb = mix(alb, o, far); stirn(wp, step(road_q.y, 2.0), alb, dn, ro); vec3 n = world_n(base_n, dn * (1.0 - far) * 1.15); ro = mix(ro, .96, far); ao = mix(ao, 1.0, far); float sp = .28;
	wet(alb, ro, n, base_n, sp, .75, hart > .3 ? mid.a * .6 + (1.0 - hh) * .35 - (1.0 - hart) * .3 : -1.0, wetness * .85);
	ALBEDO = alb; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = clamp(ro, .04, 1.0); AO = ao; AO_LIGHT_AFFECT = .35; SPECULAR = sp;
}
