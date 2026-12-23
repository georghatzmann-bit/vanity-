shader_type spatial;
// Einbauteile (Fenster, Tueren, Tore, Balkone, Dachziegelkanten, Solar ...) aus blender/fenster.py als MultiMesh.
// Instanz: COLOR = (Farbton Wand/Teil, Rahmenfarbe), INSTANCE_CUSTOM = (Breite, Hoehe, Gruppen + Zustand, Akzentfarbe + Zufall)
#include "res://shaders/bld_lib.gdshaderinc"
uniform sampler2D raeume : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D schrift : filter_linear_mipmap, repeat_disable;
uniform sampler2D ziffern : filter_linear_mipmap, repeat_disable;
uniform vec3 pal_rahmen[6];
uniform vec3 pal_akzent[16];
varying flat vec4 ic;
varying flat vec4 co;
varying vec3 lp;
varying flat vec3 ln;
varying vec3 vd;
varying flat int mat_;
varying float vao;
const int PUTZ = 0, RAHMEN = 1, GLAS = 2, BANK = 3, ROLLO = 4, LADEN = 5, METALL = 6, TUER = 7, BRETT = 8, STEIN = 9, DUNKEL = 10, TOR = 11, ZIEGEL = 12, SOLAR = 13, LAMPE = 14, GLASFERN = 15, SCHILD = 16, BLECH = 17, BETON = 18, TORGLAS = 19, MARKISE = 20, HAUBE = 21;
void vertex() {
	int g = int(CUSTOM0.g * 255. + .5); mat_ = int(CUSTOM0.r * 255. + .5); vao = CUSTOM0.a;
	int bits = int(INSTANCE_CUSTOM.z + .0005); float st = fract(INSTANCE_CUSTOM.z);
	bool vis = g == 0 || (g < 17 ? ((bits >> (g - 1)) & 1) == 1 : ((bits >> (g - 17)) & 1) == 0);
	vec3 p = VERTEX; p.xy += UV * (INSTANCE_CUSTOM.xy - 1.);
	p.y += CUSTOM0.b * (1. - min(st * 1.02, 1.)) * (INSTANCE_CUSTOM.y - .20);
	ic = INSTANCE_CUSTOM; co = COLOR; lp = p; ln = NORMAL;
	if (co.a > 10.5) { lp.x *= length(MODEL_MATRIX[0].xyz); if (NORMAL.z > .4) NORMAL = vec3(0., 0., 1.); }   // Traufziegel: setzt die Dachtextur fort (ic.xy = Dach-UV)
	vec3 X = normalize(MODEL_MATRIX[0].xyz), Y = normalize(MODEL_MATRIX[1].xyz), Z = normalize(MODEL_MATRIX[2].xyz); vec3 d = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vd = p - vec3(dot(d, X), dot(d, Y), dot(d, Z));
	vec3 n = NORMAL; vec3 t = abs(n.y) > .9 ? vec3(1, 0, 0) : normalize(vec3(n.z, 0, -n.x)); TANGENT = t; BINORMAL = cross(n, t);
	VERTEX = vis ? p : vec3(0);
}
// Blick in einen Raum: Kastenraum + vorgerenderte Einrichtung, davor Vorhang
vec4 innen(vec3 d, float s, bool laden, vec2 sz, out float vorhang) {
	float s1 = h11(s * 57.3 + 1.), s2 = h11(s * 91.7 + 3.), s3 = h11(s * 33.1 + 5.); vec3 R = laden ? vec3(5.2, 3., 5.5) : vec3(3.6, 2.55, 4.); float D = R.x * .95; float zg = .15;
	vec3 p = vec3(lp.x + (laden ? 0. : (s1 - .5) * 1.1), lp.y + (sz.y > 1.9 ? .03 : .92), 0.); d.z = min(d.z, -.02);
	vec3 iv = 1. / d; float tx = ((d.x > 0. ? R.x * .5 : -R.x * .5) - p.x) * iv.x, ty = ((d.y > 0. ? R.y : 0.) - p.y) * iv.y, tz = -R.z * iv.z; float t = max(0., min(min(tx, ty), tz)); vec3 H = p + d * t; float k = D / (D - H.z);
	vec2 uv = clamp(vec2(.5 + H.x * k / R.x, .5 - (H.y - R.y * .5) * k / R.y), .004, .996); if (s2 > .5) uv.x = 1. - uv.x;
	float id = laden ? 6. + floor(s3 * 1.999) : floor(s3 * 5.999); vec3 c = textureLod(raeume, (uv + vec2(mod(id, 4.), floor(id / 4.))) / vec2(4., 2.), 0.).rgb;
	// Vorhang 11 cm hinter der Scheibe
	vec2 q = lp.xy + d.xy * (.11 / -d.z); float xr = q.x / sz.x * 2., yr = q.y / sz.y; float art = h11(s * 17.9 + 2.); vorhang = 0.; vec3 vc = mix(vec3(.80, .78, .72), s1 > .7 ? vec3(.62, .50, .36) : vec3(.86, .85, .82), .5); float fa = .80 + .20 * sin(q.x * 46. + 3. * sin(q.x * 11. + s * 9.)) * (.6 + .4 * sin(q.x * 21.));
	if (!laden) {
		if (art < .34) { float b = .46 + .30 * s2; vorhang = smoothstep(b - .02, b + .02, abs(xr) + .03 * sin(yr * 5. + s * 7.)); }
		else if (art < .66) { vorhang = .60; fa = mix(fa, 1., .3); }
		else if (art < .76) { vorhang = step(yr, .52) * .75; }
		else if (art < .84) { vorhang = step(.35 + .5 * s2, yr); fa = .82 + .18 * step(.12, fract(q.y * 28.)); vc = mix(vc, vec3(.55, .52, .48), s1); }
	}
	return vec4(mix(c, vc * fa, vorhang), 1.);
}
void glas(inout vec3 alb, inout vec3 em, inout float ro, inout float sp, inout vec3 nm, vec2 sz, float s, bool laden) {
	float vo; vec3 d = normalize(vd); vec3 c = innen(d, s, laden, sz, vo).rgb; float pane = h21(floor(vec2(lp.x / max(sz.x, .1) * 2. + 5., s * 97.)));
	alb = c * mix(laden ? .34 : .20, .62, vo); ro = .035; sp = .95; vec2 w = vec2(sin(lp.y * 3.1 + s * 40.) + .5 * sin(lp.x * 5.3 + lp.y * 2.), sin(lp.x * 3.7 + s * 23.) + .5 * sin(lp.y * 6.1)) * .0035 + (vec2(pane, fract(pane * 7.7)) - .5) * .018; nm = vec3(w * .5 + .5, 1.);
	float sp_ = h11(s * 13.7 + .37); float on = step(sp_, laden ? .8 : .46) * night; vec3 wa = warm(h11(s * 5.1)); em = c * wa * on * (laden ? 3.0 : mix(2.4, 1.35, vo)) * (.7 + .8 * h11(s * 9.9)) + (1. - on) * night * c * vec3(.006, .008, .012);
	em += (laden ? .05 : .022) * c * (1. - night);
}
vec3 putz(vec2 uv, vec3 ton, inout float ro, inout float ao, inout vec3 nm, int l) { vec3 q = vec3(uv.x / KACHEL[l].x, -uv.y / KACHEL[l].y, float(l)); vec3 o = texture(t_orm, q).rgb; ao *= o.r; ro = o.g; nm = vec3(texture(t_nor, q).rg, 1.); return ton * texture(t_alb, q).rgb * 2.; }
void fragment() {
	int bits = int(ic.z + .0005); float st = fract(ic.z), s = fract(ic.w); vec2 sz = ic.xy; vec3 ton = s2l(co.rgb), rah = pal_rahmen[clamp(int(co.a + .5), 0, 5)], akz = pal_akzent[clamp(int(ic.w), 0, 15)];
	vec3 alb = ton, em = vec3(0.), nm = vec3(.5, .5, 1.); float ro = .6, me = 0., ao = vao, sp = .45; vec2 uv = abs(ln.x) > .7 ? vec2(lp.z * -ln.x, lp.y) : (abs(ln.y) > .7 ? vec2(lp.x, lp.z) : lp.xy); float gr = vn(uv * 6. + s * 50.);
	if (mat_ == PUTZ) { alb = putz(uv + s, ton, ro, ao, nm, 0); alb *= mix(.80, 1., smoothstep(.0, .3, lp.y)); }
	else if (mat_ == RAHMEN) { alb = rah * (.96 + .06 * gr); ro = .30; sp = .5; if (co.a > .5 && co.a < 1.5 || co.a > 2.5 && co.a < 3.5) { alb *= .75 + .5 * vn(vec2(uv.x * 9., uv.y * 9.) * (abs(uv.x) > abs(uv.y) ? vec2(.3, 9.) : vec2(9., .3))); ro = .45; } alb *= mix(.82, 1., smoothstep(.0, .12, lp.y)); }
	else if (mat_ == GLAS) glas(alb, em, ro, sp, nm, sz, s, sz.x > 2.5 && sz.y > 1.9 || sz.y > 2.4 && sz.x > 2.2);
	else if (mat_ == GLASFERN) {
		vec2 d = vec2(sz.x * .5 - abs(lp.x), min(lp.y - .012, sz.y - lp.y)); float w = fwidth(lp.x) + .001, fw = .105; float f = 1. - smoothstep(fw - w, fw + w, min(d.x, d.y)); if ((bits & 1) == 1) f = max(f, 1. - smoothstep(.07 - w, .07 + w, abs(lp.x)));
		if ((bits & 2) != 0) f = max(f, (1. - smoothstep(.013, .013 + w * 1.5, min(abs(lp.y - sz.y / 3.), abs(lp.y - sz.y * 2. / 3.)))) * min(1., .026 / w));
		glas(alb, em, ro, sp, nm, sz, s, false); alb = mix(alb, rah, f); em *= 1. - f; ro = mix(ro, .35, f); sp = mix(sp, .5, f); nm = mix(nm, vec3(.5, .5, 1.), f); ao = mix(1., .9, f);
	}
	else if (mat_ == BANK) { alb = mix(vec3(.62, .63, .64), rah, step(.5, co.a) * .8) * (.82 + .2 * gr); me = .35; ro = .42; if (h11(s * 7.7) > .72) { alb = vec3(.36, .34, .31) * (.8 + .4 * vn(uv * 60.)); me = 0.; ro = .6; } }
	else if (mat_ == ROLLO) { float y = fract(lp.y / .055), k = clamp(1.5 - fwidth(lp.y) / .055 * 2.4, 0., 1.); alb = akz * (.94 + .08 * gr); ro = .5; if (abs(ln.z) > .5 && lp.z < -.05) { nm = vec3(.5, .5 + .42 * (y * 2. - 1.) * step(.12, y) * k, 1.); ao *= mix(1., mix(.35, 1., smoothstep(.0, .16, y)), k); alb *= mix(.94, mix(.45, 1., smoothstep(.02, .12, y)), k); } }
	else if (mat_ == LADEN) { alb = akz * (.86 + .22 * gr); ro = .52; if (lp.z > .040 && lp.z < .044 && ln.z > .5) { float y = fract(lp.y / .052), k = clamp(1.5 - fwidth(lp.y) / .052 * 2.4, 0., 1.); nm = vec3(.5, .5 - .30 * (1. - y) * k, 1.); ao *= mix(.8, mix(.28, 1., smoothstep(.02, .38, y)), k); alb *= mix(.86, mix(.40, 1.05, smoothstep(.0, .22, y)), k); } alb *= mix(.8, 1., smoothstep(0., .2, lp.y)); }
	else if (mat_ == METALL) { alb = co.a > 1.5 ? vec3(.13, .14, .15) : vec3(.60, .61, .62); me = co.a > 1.5 ? .2 : .85; ro = .32 + .1 * gr; }
	else if (mat_ == TUER) { alb = akz * (.90 + .16 * gr); ro = .40; if (int(ic.w) == 1 || int(ic.w) == 8 || int(ic.w) == 5) { vec3 q = vec3(uv.y / .8, uv.x / .8, 8.); alb = akz * mix(vec3(1.), texture(t_alb, q).rgb * 2., .55); ro = .5; } else if (ln.z > .5 && fract(s * 13.) > .5) { float y = fract(lp.y / .18); nm.y = .5 + .3 * (smoothstep(.0, .025, y) - smoothstep(.025, .05, y)) - .3 * (smoothstep(.05, .075, y) - smoothstep(.075, .1, y)); } alb *= mix(.78, 1., smoothstep(0., .35, lp.y)); }
	else if (mat_ == BRETT) { alb = putz(uv + s * 3., lp.z > .1 && sz.y > 1.6 && sz.x < 2.2 ? vec3(.20, .115, .06) : akz, ro, ao, nm, 4); }
	else if (mat_ == STEIN) { vec3 t_ = h11(s * 3.3) > .4 || sz.x > 1.6 ? vec3(.43, .35, .24) : vec3(.36, .34, .31); if ((bits & 16) != 0 && sz.y < 1.8) t_ = mix(vec3(.72, .70, .66), ton * .75, step(.5, h11(floor(co.r * 255.) + 2.))); alb = putz(uv + s, t_, ro, ao, nm, 1) * (.8 + .4 * fbm(uv * 3. + s * 20.)); }
	else if (mat_ == DUNKEL) { alb = vec3(.018); ro = .8; }
	else if (mat_ == TOR) {
		alb = akz * (.92 + .12 * gr); ro = .42; if (ln.z > .5) { float n = sz.y > 2.6 ? 6. : 4.;
			if ((bits & 1) == 1 || sz.y > 2.6) { float y = fract(lp.y / sz.y * n), yy = y * sz.y / n; ao *= mix(.3, 1., smoothstep(0., .02, min(yy, sz.y / n - yy))); if (fract(s * 7.) > .35) { float r = fract(yy / .125); nm.y = .5 + .22 * (smoothstep(.0, .06, r) - smoothstep(.06, .12, r)) - .22 * (smoothstep(.88, .94, r) - smoothstep(.94, 1., r)); } nm.xy += (vec2(vn(lp.xy * vec2(40., 160.)), vn(lp.xy * vec2(60., 220.) + 9.)) - .5) * .05; }
			else { float r = fract(lp.x / .11), k = clamp(1.5 - fwidth(lp.x) / .11 * 2.4, 0., 1.); nm.x = .5 + .45 * k * (smoothstep(.0, .12, r) - smoothstep(.12, .25, r)) - .45 * k * (smoothstep(.5, .62, r) - smoothstep(.62, .75, r)); ao *= mix(.88, mix(.75, 1., smoothstep(.2, .5, r)), k); } alb *= mix(.72, 1., smoothstep(0., .5, lp.y + .2 * gr)); }
	}
	else if (mat_ == ZIEGEL && co.a > 10.5) { int l = int(co.a + .5); alb = putz(ic.xy + lp.xy, ton, ro, ao, nm, l) * (.90 + .2 * fbm((ic.xy + lp.xy) * .45)); }
	else if (mat_ == ZIEGEL) { alb = (sz.y > 1.6 ? vec3(.24, .105, .06) : ton) * (.80 + .42 * h21(floor(vec2(lp.x / .30 + 20., lp.y / .34 + 20.)) + s * 99.)) * (.88 + .24 * vn(uv * 22.)); ro = .78; }
	else if (mat_ == SOLAR) {
		vec2 md = (bits & 1) == 1 ? vec2(1.70, 1.02) : vec2(1.02, 1.70); vec2 p = vec2(lp.x + sz.x * .5, lp.y), m = fract(p / md) * md; float e = min(min(m.x, md.x - m.x), min(m.y, md.y - m.y)); vec2 cz = (bits & 1) == 1 ? vec2(10., 6.) : vec2(6., 10.); vec2 cc = fract((m - .035) / (md - .07) * cz) - .5; float w = fwidth(p.x) + .0008; float li = smoothstep(.5 - .02 - w * 5., .5, max(abs(cc.x), abs(cc.y))); float di = smoothstep(.86, .90, abs(cc.x) + abs(cc.y));
		alb = ton * (.55 + .12 * h21(floor(p / md))) ; alb = mix(alb, vec3(.42), max(li * .45, di * .5) * clamp(.012 / w, 0., 1.)); ro = .09; sp = .6; float bs = abs(fract(cc.x * 3.) - .5); alb = mix(alb, vec3(.5), smoothstep(.03, .0, bs) * .16 * clamp(.004 / w, 0., 1.)); if (e < .032 || ln.z < .5) { alb = ton.b < .035 ? vec3(.03) : vec3(.62); me = .5; ro = .4; }
	}
	else if (mat_ == LAMPE) { alb = vec3(.85, .84, .80); ro = .25; em = vec3(1., .72, .40) * night * 3.2; }
	else if (mat_ == SCHILD) {
		alb = ton; ro = .35; if (sz.y > 2.3 && abs(lp.x) > sz.x * .5 + .1) { alb = mix(vec3(.70, .47, .03), vec3(.025), step(.5, fract((lp.y + lp.x + lp.z) / .26))) * (.8 + .3 * gr); ro = .5; }
		else if ((bits & 1) == 1) { int num = int(st * 1000. + .2); vec2 p = lp.xy / sz + vec2(.5, 0.); float e = min(min(p.x, 1. - p.x) * sz.x, min(p.y, 1. - p.y) * sz.y); int nd = num > 99 ? 3 : num > 9 ? 2 : 1; float cw = .27; float x = (p.x - .5) / cw + float(nd) * .5; int k = int(floor(x)); float f = 0.; if (k >= 0 && k < nd && p.y > .08 && p.y < .92) { int dg = nd - 1 - k; int v = dg == 0 ? num % 10 : dg == 1 ? (num / 10) % 10 : num / 100; f = textureLod(ziffern, vec2((float(v) + clamp(fract(x), .02, .98)) / 10., 1. - (p.y - .08) / .84), 0.).r; } alb = mix(alb, vec3(.86), max(f, step(e, .008) * step(.004, e))); ro = .18; }
		else if (ln.z > .5 && sz.x > 1.2 || sz.y < .7 && ln.z > .5) { int id = int(st * 64. + .1); vec2 p = vec2(lp.x, lp.y - sz.y * .5) / (vec2(8., 1.) * sz.y * .82) + .5; if (all(greaterThan(p, vec2(.004))) && all(lessThan(p, vec2(.996)))) { float f = texture(schrift, (vec2(float(id % 4), float(id / 4)) + vec2(p.x, 1. - p.y)) / vec2(4., 16.)).r; vec3 tx = dot(ton, vec3(.33)) > .35 ? vec3(.03, .035, .04) : vec3(.9); alb = mix(alb, tx, f); em = mix(ton * .35, tx, f) * night * .9; } }
	}
	else if (mat_ == BLECH) { alb = ton * (.93 + .1 * gr); ro = .42; me = .15; }
	else if (mat_ == BETON) { alb = putz(uv + s * 2., vec3(.42, .41, .38), ro, ao, nm, 1); }
	else if (mat_ == TORGLAS) { alb = vec3(.55, .60, .60) * .5; ro = .12; sp = .8; }
	else if (mat_ == MARKISE) { float r = step(.5, fract(lp.x / .36)); alb = mix(akz, vec3(.78, .75, .68), r) * (.94 + .1 * gr); ro = .9; em = vec3(0.); }
	else if (mat_ == HAUBE) { alb = ton * (.9 + .15 * gr); ro = .45; me = .35; }
	ALBEDO = alb; ROUGHNESS = ro; METALLIC = me; SPECULAR = sp; EMISSION = em; AO = ao; AO_LIGHT_AFFECT = .30; NORMAL_MAP = nm; NORMAL_MAP_DEPTH = 1.;
}
