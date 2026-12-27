shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Pflaster. COLOR.r Art: 0 Gehweg an der Pforzheimer Strasse, 1 Porphyr-Kleinpflaster (Parallaxe), 2 Platten und Stellplaetze, 3 Inseln aus Beton (g = 1: ockerfarbener Streifen, .5: graues Kleinpflaster), 4 Hoefe
// COLOR.g bei Hoefen: Belag / 8 (0 grau, 1 dunkel, 2 roetlich, 3 hell), COLOR.b Verlegerichtung / 180 Grad
#include "ground_common.gdshaderinc"
uniform bool parallax = true;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec2 p = wp.xz; float len = length(VERTEX); float far = smoothstep(detail_near * 2.0, detail_far * 1.45, len); vec3 bn = normalize(wn); vec3 tint = tint_at(p);
	int ty = int(COLOR.r * 4.0 + .5), fa = int(COLOR.g * 8.0 + .5); float an = floor(COLOR.b * 16.0 + .5) / 16.0 * PI; float ca = cos(an), sa = sin(an); mat2 rot = mat2(vec2(ca, -sa), vec2(sa, ca));   // Welt -> Verlegung
	bool ock = ty == 3 && fa >= 4; int L = ty == 1 || ock ? 14 : ty == 3 ? 15 : ty == 4 && fa == 2 ? 13 : 12; float sc = ty == 1 ? .62 : ock ? .70 : ty == 3 ? 1.0 : ty == 2 ? 1.25 : ty == 4 ? (fa == 3 ? 1.0 : fa == 2 ? .7 : .62) : .55;
	float size = layer_mean[L].a * sc; vec2 uv = (rot * p) / size; vec2 dx = dFdx(uv), dy = dFdy(uv);
	if (parallax && ty == 1 && len < 18.0) {
		vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); vec2 vt = rot * vw.xz; vec2 st = -vt / max(vw.y, .22) * .022 * (1.0 - smoothstep(9.0, 18.0, len)) / size; float h = 1.0, stp = .1; vec2 u = uv; float tx = textureGrad(tex_a, vec3(u, float(L)), dx, dy).a, ptx = tx, ph = h;
		for (int i = 0; i < 10; i++) { if (tx >= h) break; ph = h; ptx = tx; h -= stp; u = uv + st * (1.0 - h); tx = textureGrad(tex_a, vec3(u, float(L)), dx, dy).a; }
		float a0 = tx - h, b0 = ph - ptx; uv = mix(u, uv + st * (1.0 - ph), clamp(a0 / max(a0 + b0, 1e-4), 0.0, 1.0));
	}
	vec4 A = textureGrad(tex_a, vec3(uv, float(L)), dx, dy), N = textureGrad(tex_n, vec3(uv, float(L)), dx, dy); vec4 c1 = texture(crack_tex, p / 12.0), lo = texture(crack_tex, p / 57.0);
	vec3 ratio = A.rgb / max(layer_mean[L].rgb, vec3(.01)); float joint = L == 15 ? 0.0 : 1.0 - smoothstep(.18, .42, A.a);
	vec3 tg = ty == 0 ? vec3(.172, .150, .138) : ty == 1 ? vec3(.112, .091, .083) : ty == 2 ? vec3(.165, .160, .152) : ock && fa == 4 ? vec3(.205, .198, .182) : ock ? vec3(.200, .166, .118) : ty == 3 ? vec3(.24, .235, .22) : fa == 1 ? vec3(.098, .098, .100) : fa == 2 ? vec3(.170, .108, .084) : fa == 3 ? vec3(.225, .208, .180) : vec3(.158, .154, .146);
	float lum = dot(tint, vec3(.3, .6, .1)); tg *= mix(1.0, clamp(lum / .17, .7, 1.35), .25);
	vec3 alb = ratio * tg; if (ty == 1) alb = mix(alb, ratio.ggg * tg, .3);
	alb *= .86 + .28 * (lo.b * .5 + c1.b * .5); float ro = N.b, ao = N.a, sp = .38; vec2 dn = N.rg * 2.0 - 1.0; dn = transpose(rot) * vec2(dn.x, -dn.y); dn.y = -dn.y;
	// Fugen: Moos/Unkraut, Schmutz am Rand, Reifenspuren und Flecken
	// Schlossplatz (Foto 08/2020): Porphyr dunkel rotbraun, 0,55 mal so hell wie die Platten daneben (Lichtwerte 0,147 zu 0,268), Reihen 12 cm, Fugen dunkel mit wenig Moos
	float moss = joint * smoothstep(.45, .7, lo.b * .7 + c1.b * .4) * .75; if (ty == 1) moss = joint * (.18 + .5 * smoothstep(.40, .62, lo.b * .4 + c1.b * .6)); alb = mix(alb, vec3(.045, .058, .020), moss * (ty == 1 ? .8 : .75)); alb *= 1.0 - joint * (ty == 1 ? .5 : .35);
	float dirt = (1.0 - smoothstep(.02, .5, UV.y + (c1.b - .5) * .6)) * .45 + smoothstep(.6, .85, c1.b) * .22; alb = mix(alb, alb * vec3(.62, .57, .50), dirt); float st = smoothstep(.8, .92, c1.b); alb *= 1.0 - .30 * st;
	if (far > .001) alb = mix(alb, mix(grade(ortho_raw(p)), alb, .5), far);
	vec3 n = world_n(bn, dn * mix(1.15, .3, smoothstep(15.0, 90.0, len)));
	float pool = c1.a * .6 + (1.0 - A.a) * .22 + lo.a * .18; wet(alb, ro, n, bn, sp, .9, pool, wetness);
	ALBEDO = alb; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = clamp(ro, .035, 1.0); AO = ao; AO_LIGHT_AFFECT = .45; SPECULAR = sp;
}
