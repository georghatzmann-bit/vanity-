shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Asphalt: Alter/Mischung, Fahrspuren, Flicken, Risse, Bitumen, Rinne, Randschmutz, Pfuetzen
#include "ground_common.gdshaderinc"
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
float box2(vec2 q, vec2 h) { vec2 d = abs(q) - h; return max(d.x, d.y); }
void fragment() {
	vec2 p = wp.xz; float len = length(VERTEX); float far = smoothstep(detail_near * 2.2, detail_far * 1.45, len); float nearf = 1.0 - smoothstep(35.0, 95.0, len);
	float s = UV.x, t = UV.y, de = UV2.x, hw = UV2.y, age = COLOR.r, jf = COLOR.g, typ = COLOR.b, town = COLOR.a; float hwy = step(.2, typ) * step(typ, .5); float lane = (1.0 - jf) * step(typ, .75);
	vec3 bn = normalize(wn); vec3 tint = tint_at(p); vec4 c1 = texture(crack_tex, p / 12.0), c2 = texture(crack_tex, vec2(p.y, -p.x) / 19.7 + .37), lo = texture(crack_tex, p / 67.0);
	float sp = .42, ro, ao = 1.0;
	// ---- Grundmischung
	float old = clamp(.16 + age * .62 + (lo.b - .5) * .7 - smoothstep(2.6, 3.8, hw) * .14, 0.0, 1.0); old = mix(old, .35, hwy);
	Lay a = lay_st(p, 9, 1.0), b = lay_st(p, 10, 1.15); float mb = smoothstep(.3, .7, old + (b.h - a.h) * .35);
	float lum = clamp(dot(tint, vec3(.3, .6, .1)) * .60, .055, .15); vec3 tgt = mix(vec3(.066, .068, .072), vec3(.112, .110, .107), old) * mix(1.0, lum / .095, .45); 
	vec3 alb = mix(recolor(a, 9, tgt), recolor(b, 10, tgt), mb); vec2 dn = mix(a.n, b.n, mb); ro = mix(a.r, b.r, mb); ao = mix(a.o, b.o, mb); float hh = mix(a.h, b.h, mb);
	alb *= .86 + .28 * (lo.b * .5 + c1.b * .5);
	// Netzrisse in alten Belaegen
	float al = smoothstep(.70, .86, old * .5 + texture(crack_tex, p / 90.0 + .21).b * .62) * (1.0 - hwy) * .7;
	if (al > .02 && nearf > .0) { Lay k = lay_st(p, 11, 1.0); alb = mix(alb, recolor(k, 11, tgt * .95), al); dn = mix(dn, k.n * 1.3, al); ao = mix(ao, k.o, al); ro = mix(ro, k.r, al); }
	if (hwy > .5) { float sl = abs(fract((hw - 1.0 - t) / 3.6 + .0) - .0); sl = min(sl, 1.0 - sl) * 3.6; alb *= 1.0 - .16 * (1.0 - smoothstep(.02, .05, sl)) * nearf; }   // Fertigerbahn-Naht
	// ---- Fahrspuren: vom Reifen poliert, Mitte mit Oelfahne
	float lc = hwy > .5 ? abs(fract((hw - 1.0 - t) / 3.6) - .5) * 3.6 : abs(abs(t) - hw * .5); if (hw < 2.45) lc = abs(t);
	float wh = exp(-pow((lc - .74) / .30, 2.0)) * lane, oil = exp(-pow(lc / .34, 2.0)) * lane;
	alb *= 1.0 - .13 * wh * (.6 + .8 * c1.b) - .10 * oil; ro = mix(ro, ro * .80, wh * .8); dn *= 1.0 - .38 * wh;
	// ---- Flicken und Leitungsgraeben (nur auf durchgehenden Strecken)
	float pm = 0.0, seam = 0.0, pnew = 0.0; float on = 1.0 - smoothstep(.02, .12, jf); on *= step(typ, .7) * (1.0 - hwy * .6);
	if (on > .01) {
		float wob = (c1.b - .5) * .10; vec2 q = vec2(s + wob, t + wob); vec2 cid = vec2(floor(s / 9.0), floor(age * 977.0)); vec2 h = hash22(cid), g = hash22(cid + 71.3);
		if (h.x < mix(.02, .11, old)) { vec2 hs = vec2(.35 + 2.3 * g.x * g.x, min(.30 + .75 * g.y, hw * .45)); vec2 ce = vec2((cid.x + .5) * 9.0 + (h.y - .5) * 2.2, (g.x * 2.0 - 1.0) * max(hw - hs.y - .15, 0.0)); float d = box2(q - ce, hs); pm = 1.0 - smoothstep(-.01, .012, d); seam = 1.0 - smoothstep(.022, .038, abs(d)); pnew = g.y; }
		vec2 tid = vec2(floor(s / 54.0), cid.y + 13.0); vec2 u = hash22(tid);                             // Laengsgraben
		if (u.x < .14 && hw > 2.2) { float d = box2(q - vec2((tid.x + .5) * 54.0, (u.y * 1.3 - .65) * hw), vec2(20.0 + 6.0 * u.x, .42)); float m = 1.0 - smoothstep(-.01, .012, d); seam = max(seam * (1.0 - m), 1.0 - smoothstep(.022, .038, abs(d))); pm = max(pm, m); pnew = mix(pnew, .35 + u.y * .4, m); }
		vec2 v = hash22(tid + 5.7); if (v.x < .24) { float d = abs(q.x - (tid.x + .1 + .8 * v.y) * 54.0) - .38; float m = 1.0 - smoothstep(-.01, .012, d); seam = max(seam * (1.0 - m), 1.0 - smoothstep(.022, .038, abs(d))); pm = max(pm, m); pnew = mix(pnew, v.y, m); }
		pm *= on; seam *= on;
	}
	if (pm > .01) { Lay k = lay_st(p + 7.7, 9, .72); vec3 pc = mix(tgt * .70, tgt * 1.06, pnew) * (.88 + .28 * c2.b); alb = mix(alb, recolor(k, 9, pc), pm); dn = mix(dn, k.n * .8, pm); ro = mix(ro, k.r * .97, pm); ao = mix(ao, 1.0, pm); }
	// ---- Risse und Bitumenverguss
	float cz = smoothstep(.55, .72, texture(crack_tex, p / 83.0 + .13).b + (old - .6) * .30);   // Risse nur zonenweise -> keine sichtbare Wiederholung
	float cr = cz * max(c1.r * smoothstep(.25, .8, old + .15), c2.r * smoothstep(.55, .95, old)) * (1.0 - pm * .9) * (1.0 - hwy * .9);
	float bt = max(cz * max(smoothstep(.35, .95, c1.g) * step(.45, old), smoothstep(.35, .95, c2.g) * step(.7, old)) * (1.0 - pm) * (1.0 - hwy * .85), seam * .9);
	alb = mix(alb, alb * .46, cr); ao *= 1.0 - .40 * cr; ro = mix(ro, 1.0, cr * .6); hh -= cr * .5;
	alb = mix(alb, vec3(.030, .030, .032), bt * .55); ro = mix(ro, .46, bt); dn *= 1.0 - .7 * bt;
	float st = smoothstep(.78, .92, max(c1.b, c2.b)) * step(typ, .9); alb = mix(alb, alb * .55, st * .8); ro = mix(ro, ro * .72, st);
	// ---- Rinne (Betonsteine) am Bordstein und Schmutz
	float gut = town * step(.42, fract(age * 7.13)) * (1.0 - smoothstep(.02, .3, jf)) * (1.0 - smoothstep(.315, .325, de));
	if (gut > .01) { Lay k = lay_1(vec2(s, de * 1.6), 15, 1.0); float j = max(1.0 - smoothstep(.006, .014, abs(fract(s / .5) - .5) * .5 - .0), 1.0 - smoothstep(.004, .012, abs(de - .16))); j = max(j, 1.0 - smoothstep(.004, .014, abs(de - .318))); vec3 gc = recolor(k, 15, vec3(.20, .195, .18)) * (1.0 - .62 * j); alb = mix(alb, gc, gut); dn = mix(dn, k.n, gut); ro = mix(ro, k.r, gut); ao = mix(ao, 1.0 - .4 * j, gut); }
	float dirt = (1.0 - smoothstep(.0, .55, de + (c1.b - .5) * .7)) * (1.0 - hwy * .5); alb = mix(alb, vec3(.105, .088, .066) * (.7 + .6 * hh), dirt * .62); ro = mix(ro, .97, dirt * .7);
	float dust = (1.0 - wh) * smoothstep(.45, .8, c2.b * .6 + lo.b * .5) * .20 * (1.0 - hwy) * (1.0 - wetness); alb = mix(alb, vec3(.155, .145, .130), dust);
	// ---- ohne Bordstein: Kante bricht aus, Bankett greift ein
	float ob = (1.0 - town) * step(typ, .8) * (1.0 - smoothstep(.02, .30, de + (c1.b - .42) * .55 + (c2.b - .5) * .2));
	if (ob > .02) { Lay k = lay_st(p, 8, 1.1); float w = smoothstep(.3, .7, ob + (k.h - .5) * .7); alb = mix(alb, recolor(k, 8, mix(vec3(.165, .14, .105), tint * .6, .3)), w); dn = mix(dn, k.n, w); ro = mix(ro, .97, w); }
	vec3 o = far > .001 ? grade(ortho_raw(p)) : alb; alb = mix(alb, mix(o, alb, .35), far);
	vec3 n = world_n(bn, dn * mix(1.0, .25, smoothstep(20.0, 120.0, len)) * .95);
	float pool = c1.a * .50 + texture(crack_tex, p / 31.0).a * .50 + (1.0 - smoothstep(.1, 1.3, de)) * .20 * step(typ, .5) + wh * .07 + cr * .1 - hh * .10;
	wet(alb, ro, n, bn, sp, 1.0, pool, wetness);
	ALBEDO = alb; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = clamp(ro, .035, 1.0); AO = ao; AO_LIGHT_AFFECT = .3; SPECULAR = sp;
}
