shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Asphalt: Fahrbahn, Gehweg, Wege, Hoefe. Alter/Mischung, Fahrspuren, Flicken, Risse, Bitumen, Granitrinne, Randschmutz, Pfuetzen
// UV laengs/quer (m), UV2 Randabstand/halbe Breite, COLOR r Alter, g Kreuzung, a Bordstein (Gehweg: Abstand zum hinteren Rand / 2 m)
// COLOR.b Art: 0 Strasse, .08 mit Granitrinne, .16 rotgrau mit Granitstreifen (Kirchstrasse, Schlosshof), .33 Autobahn, .66 Nebenweg/Hof, .8 Parkplatz, .9 Gehweg, 1 Fussweg
#include "ground_common.gdshaderinc"
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
float box2(vec2 q, vec2 h) { vec2 d = abs(q) - h; return max(d.x, d.y); }
// Flicken mit Bitumennaht: d Abstand zur Kante, fw Bildpunktbreite
void flick(float d, float neu, float fw, inout float pm, inout float seam, inout float pnew) { float m = 1.0 - smoothstep(-.01, .012 + fw, d); seam = max(seam * (1.0 - m), 1.0 - smoothstep(.018, .034 + fw, abs(d))); pm = max(pm, m); pnew = mix(pnew, neu, m); }
void fragment() {
	vec2 p = wp.xz, px = dFdx(p), py = dFdy(p); float fw = max(length(px), length(py)) * .7; float len = length(VERTEX); float far = smoothstep(detail_near * 2.2, detail_far * 1.45, len); float nearf = 1.0 - smoothstep(35.0, 95.0, len);
	float s = UV.x, t = UV.y, de = UV2.x, hw = UV2.y, age = COLOR.r, jf = COLOR.g, typ = COLOR.b, town = COLOR.a; vec2 sx = dFdx(UV), sy = dFdy(UV);
	float hwy = step(.2, typ) * step(typ, .5), car = step(typ, .5), geh = step(.85, typ) * step(typ, .95), rot = smoothstep(.10, .14, typ) * step(typ, .2), gran = smoothstep(.03, .06, typ) * step(typ, .2); float lane = (1.0 - jf) * step(typ, .75);
	vec3 bn = normalize(wn); vec3 tint = tint_at(p); vec4 c1 = texture(crack_tex, p / 12.0), c2 = texture(crack_tex, vec2(p.y, -p.x) / 19.7 + .37), lo = texture(crack_tex, p / 67.0);
	float sp = .42, ro, ao = 1.0;
	// ---- Grundmischung: warmes Grau mit hellem Splitt (Strassenfotos 2020), Nebenstrassen aelter und heller
	float old = clamp(.24 + age * .60 + (lo.b - .5) * .7 - smoothstep(2.6, 3.8, hw) * .14 * car, 0.0, 1.0); old = mix(old, .35, hwy);
	float lum = clamp(dot(tint, vec3(.3, .6, .1)) * .60, .055, .15); vec3 tgt = mix(vec3(.072, .070, .069), vec3(.121, .117, .112), old); tgt = mix(tgt, mix(vec3(.176, .168, .156), vec3(.140, .133, .124), age), geh);   // Gehweg-Asphalt: aelter, heller, feiner als die Fahrbahn
	float korn = mix(1.0, .62, geh); tgt = mix(tgt, vec3(.096, .075, .069), rot); float ruhig = 1.0 - rot * .85;   // Kirchstrasse und Schlosshof: gleichmaessig dunkles Rotbraun (Fotos 2020)
	 tgt *= mix(1.0, lum / .095, .40);
	float mb = smoothstep(.3, .7, old + (c1.b - .5) * .6); vec3 alb; vec2 dn; float hh; Lay a;
	if (mb < .5) { a = lay_g(p, 9, .70 * korn, px, py); alb = recolor(a, 9, tgt); } else { a = lay_g(p, 10, .78 * korn, px, py); alb = recolor(a, 10, tgt); }
	dn = a.n; ro = a.r; ao = a.o; hh = a.h; float mbk = abs(mb - .5) * 2.0;
	if (mbk < .30 && len < 60.0) { Lay b; vec3 q; if (mb < .5) { b = lay_g(p, 10, .78 * korn, px, py); q = recolor(b, 10, tgt); } else { b = lay_g(p, 9, .70 * korn, px, py); q = recolor(b, 9, tgt); } float w = .5 * (1.0 - mbk / .30) * (1.0 - smoothstep(40.0, 60.0, len)); alb = mix(alb, q, w); dn = mix(dn, b.n, w); ro = mix(ro, b.r, w); hh = mix(hh, b.h, w); }
	alb = max(mix(tgt, alb, 1.0 + .20 * nearf), tgt * .25); alb *= mix(1.0, .84 + .32 * (lo.b * .5 + c1.b * .5), ruhig);
	// Netzrisse in alten Belaegen
	float al = smoothstep(.70, .86, old * .5 + lo.a * .3 + lo.b * .32) * (1.0 - hwy) * (1.0 - geh * .6) * .7 * nearf * ruhig;
	if (al > .06) { Lay k = lay_g(p, 11, 1.0, px, py); alb = mix(alb, recolor(k, 11, tgt * .95), al); dn = mix(dn, k.n * 1.3, al); ao = mix(ao, k.o, al); ro = mix(ro, k.r, al); }
	if (hwy > .5) { float sl = abs(fract((hw - 1.0 - t) / 3.6 + .0) - .0); sl = min(sl, 1.0 - sl) * 3.6; alb *= 1.0 - .16 * (1.0 - smoothstep(.02, .05, sl)) * nearf; }   // Fertigerbahn-Naht
	// ---- Fahrspuren: vom Reifen poliert, Mitte mit Oelfahne
	float lc = hwy > .5 ? abs(fract((hw - 1.0 - t) / 3.6) - .5) * 3.6 : abs(abs(t) - hw * .5); if (hw < 2.45) lc = abs(t);
	float wh = exp(-pow((lc - .74) / .30, 2.0)) * lane, oil = exp(-pow(lc / .34, 2.0)) * lane;
	alb *= 1.0 - .13 * wh * (.6 + .8 * c1.b) - .10 * oil; ro = mix(ro, ro * .80, wh * .8); dn *= 1.0 - .38 * wh;
	// ---- Flicken und Leitungsgraeben (nur auf durchgehenden Strecken)
	float pm = 0.0, seam = 0.0, pnew = 0.0; float wob = (c1.b - .5) * .10; float cb = floor(age * 255.0 + .5);
	// Wo ein Dreieck Ecken zweier Strassen hat, laufen Laenge s und Alter quer hindurch: die Flicken zerfielen dort in Hoehenlinien. s muss je Meter um rund 1 wachsen, sonst keine Flicken und Fugen
	float jd = px.x * py.y - px.y * py.x; vec2 gs = vec2(sx.x * py.y - sy.x * px.y, sy.x * px.x - sx.x * py.x) / (abs(jd) > 1e-12 ? jd : 1.0); float ganz = step(abs(length(gs) - 1.0), .45) * step(fwidth(age), fw * .004);
	if (geh > .5) {                                                                       // Gehweg: Hausanschluesse quer, Leitungsgraben laengs, ganze Abschnitte erneuert
		float ts = abs(t) - hw; vec2 q = vec2(s + wob, ts + wob * .5); float side = step(0.0, t) * 31.0 + cb; vec2 ab = hash22(vec2(floor(s / 37.0), side + 3.0));
		if (ab.x < .30) { pm = 1.0; pnew = .55 + ab.y * .5; float r = abs(fract(s / 37.0) - .5) * 37.0; seam = smoothstep(18.45 - fw, 18.47, r); }
		vec2 hc = vec2(floor(s / 13.0), side); vec2 h = hash22(hc); if (h.x < .42) flick(abs(q.x - (hc.x + .2 + .6 * h.y) * 13.0) - (.30 + .35 * hash12(hc + 7.0)), h.y * .8, fw, pm, seam, pnew);
		vec2 g = hash22(vec2(floor(s / 88.0), side + 9.0)); if (g.x < .34) flick(abs(q.y - .55 - g.y * .4) - .19, .25 + g.y * .4, fw, pm, seam, pnew);
		seam = max(seam, (1.0 - smoothstep(.008, .018 + fw, abs(fract((s + side * .37) / 7.5) - .5) * 7.5)) * .8);          // Querfugen alle 7,5 m
		pm *= ganz; seam *= ganz;
	} else {
		float on = (1.0 - smoothstep(.02, .12, jf)) * step(typ, .7) * (1.0 - hwy * .6) * ganz * (1.0 - rot);
		if (on > .01) {
			vec2 q = vec2(s + wob, t + wob); vec2 cid = vec2(floor(s / 9.0), cb); vec2 h = hash22(cid), g = hash22(cid + 71.3);
			if (h.x < .11 * smoothstep(.35, .95, old)) { vec2 hs = vec2(.35 + 2.3 * g.x * g.x, min(.30 + .75 * g.y, hw * .45)); vec2 ce = vec2((cid.x + .5) * 9.0 + (h.y - .5) * 2.2, (g.x * 2.0 - 1.0) * max(hw - hs.y - .15, 0.0)); flick(box2(q - ce, hs), g.y, fw, pm, seam, pnew); }
			vec2 tid = vec2(floor(s / 54.0), cid.y + 13.0); vec2 u = hash22(tid);                             // Laengsgraben
			if (u.x < .18 && hw > 2.2) flick(box2(q - vec2((tid.x + .5) * 54.0, (u.y * 1.3 - .65) * hw), vec2(20.0 + 6.0 * u.x, .42)), step(.5, u.y) * .75 + .1, fw, pm, seam, pnew);
			vec2 v = hash22(tid + 5.7); if (v.x < .28) flick(abs(q.x - (tid.x + .1 + .8 * v.y) * 54.0) - .38, v.y, fw, pm, seam, pnew);
			float bn_ = hash12(vec2(floor(s / 120.0), cb + 40.0)); if (bn_ < .30 && hwy < .5 && hw > 2.2) flick(-(t - (bn_ * 4.0 - .6) * hw * .6) , .15 + bn_, fw, pm, seam, pnew);   // eine Haelfte frueher erneuert: Laengsnaht
			pm *= on; seam *= on;
		}
	}
	if (pm > .01) { float w = pm; vec3 pc = mix(tgt * mix(.76, .68, geh), tgt * mix(.98, 1.16, geh), pnew) * (.90 + .24 * c2.b); if (nearf > .4) { Lay k = lay_g(p + 7.7, 9, .72, px, py); pc = mix(pc, recolor(k, 9, pc), 1.15); dn = mix(dn, k.n * .8, w); ro = mix(ro, k.r * .97, w); } alb = mix(alb, pc, w); }
	// ---- Risse und Bitumenverguss
	float cz = smoothstep(.55, .72, lo.a * .7 + lo.b * .3 + (old - .6) * .30) * ruhig;   // Risse nur zonenweise -> keine sichtbare Wiederholung
	float cr = cz * max(c1.r * smoothstep(.25, .8, old + .15), c2.r * smoothstep(.55, .95, old)) * (1.0 - pm * .9) * (1.0 - hwy * .9);
	float bt = max(cz * max(smoothstep(.35, .95, c1.g) * step(.45, old), smoothstep(.35, .95, c2.g) * step(.7, old)) * (1.0 - pm) * (1.0 - hwy * .85), seam * .6);
	alb = mix(alb, alb * .46, cr); ao *= 1.0 - .40 * cr; ro = mix(ro, 1.0, cr * .6); hh -= cr * .5;
	alb = mix(alb, vec3(.030, .030, .032), bt * .55); ro = mix(ro, .46, bt); dn *= 1.0 - .7 * bt;
	float st = smoothstep(.78, .92, max(c1.b, c2.b)) * step(typ, .85) * ruhig; alb = mix(alb, alb * .62, st * .8); ro = mix(ro, ro * .75, st);
	// ---- Rand: Granitrinne (3 Reihen, im Ortskern 60 cm), Tiefbord hinter dem Gehweg, Schmutz und Moos in der Ecke
	float gb = mix(.42, .62, rot); float gut = gran * (1.0 - smoothstep(.02, .3, jf)) * (1.0 - smoothstep(gb, gb + .012 + fw, de));
	if (gut > .01) { Lay k = lay_1(mix(p, vec2(s, de + .02), ganz), 14, .46, mix(px, vec2(sx.x, dFdx(de)), ganz), mix(py, vec2(sy.x, dFdy(de)), ganz)); float j = 1.0 - smoothstep(.16, .40, k.h); vec3 gc = mix(recolor(k, 14, vec3(.215, .212, .205)).ggg, recolor(k, 14, vec3(.215, .212, .205)), .4) * (1.0 - .45 * j); gc = mix(gc, vec3(.050, .062, .022), j * smoothstep(.45, .75, c1.b + (.2 - de) * .5) * .8); alb = mix(alb, gc, gut); dn = mix(dn, k.n * 1.2, gut); ro = mix(ro, k.r, gut); ao = mix(ao, k.o * (1.0 - .3 * j), gut); }
	float bk = geh * (1.0 - smoothstep(.075, .08 + fw, town * 2.0)); if (bk > .01) { float j = (1.0 - smoothstep(.004, .012 + fw, abs(fract(s) - .5))) * ganz; vec3 kc = vec3(.215, .208, .195) * (.75 + .5 * c2.b) * (1.0 - .5 * j); alb = mix(alb, kc, bk); dn *= 1.0 - .6 * bk; }
	float rand_ = geh > .5 ? min(town * 2.0, de + .12) : de; float dirt = (1.0 - smoothstep(.0, mix(.34, .13, geh), rand_ + (c1.b - .5) * mix(.5, .16, geh))) * (1.0 - hwy * .5) * step(typ, .95); alb = mix(alb, vec3(.078, .069, .055) * (.7 + .6 * hh), dirt * mix(.5, .20, geh)); ro = mix(ro, .97, dirt * .7);
	float moos = geh * (1.0 - smoothstep(.0, .055, abs(town * 2.0 - .085) + (c2.b - .42) * .12)); alb = mix(alb, vec3(.048, .060, .022), moos * .5);      // nur in der Fuge am Tiefbord (vorher ein breiter dunkler Saum am Gras)
	float dust = (1.0 - wh) * smoothstep(.45, .8, c2.b * .6 + lo.b * .5) * .16 * (1.0 - hwy) * (1.0 - wetness) * ruhig; alb = mix(alb, vec3(.165, .150, .130), dust);
	// ---- ohne Bordstein: Kante bricht leicht aus, Erde und Gras wachsen bis an den Asphalt (kein heller Kiesstreifen: B3)
	float ob = (1.0 - town) * step(typ, .82) * (1.0 - smoothstep(.01, .13, de + (c1.b - .42) * .26 + (c2.b - .5) * .12)); ob = max(ob, step(.96, typ) * (1.0 - smoothstep(.02, .16, de + (c1.b - .42) * .3)));
	if (ob > .02) { Lay k = lay_g(p, 8, 1.1, px, py); float w = smoothstep(.3, .7, ob + (k.h - .5) * .7); alb = mix(alb, recolor(k, 8, mix(vec3(.070, .062, .040), tint * .5, .35)), w); dn = mix(dn, k.n, w); ro = mix(ro, .97, w); }
	if (far > .001) { vec3 o = grade(ortho_raw(p)); alb = mix(alb, mix(o, alb, .45), far); }
	vec3 n = world_n(bn, dn * mix(1.0, .25, smoothstep(20.0, 120.0, len)) * .95);
	float pool = c1.a * .50 + lo.a * .50 + (1.0 - smoothstep(.1, 1.3, de)) * .20 * step(typ, .5) + wh * .07 + cr * .1 - hh * .10;
	wet(alb, ro, n, bn, sp, 1.0, pool, wetness);
	ALBEDO = alb; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = clamp(ro, .035, 1.0); AO = ao; AO_LIGHT_AFFECT = .3; SPECULAR = sp;
}
