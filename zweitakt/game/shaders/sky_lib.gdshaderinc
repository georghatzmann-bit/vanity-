// HIMMEL: Luft, Sonne, Mond, Sterne, Schleierwolken, Regendecke, Dunst. Die Haufenwolken kommen fertig aus zwei Bildern (sky_wolken.gdshader),
// zwischen denen weich ueberblendet wird; Wind und Fahrt seit der Aufnahme gleicht wolken_lesen() aus.
#include "sky_grund.gdshaderinc"
uniform sampler2D wolken_a : filter_linear, repeat_disable;
uniform sampler2D wolken_b : filter_linear, repeat_disable;
uniform float bild_n = 1024.0;             // Kantenlaenge der Wolkenbilder
uniform float kante = 256.0;               // Kantenlaenge der Spiegelungs-Wuerfelseite
uniform sampler2D mond_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 dunst_farbe = vec3(0.4);
uniform float dunst = 0.0;                 // 0 klar .. 1 Nebel: Himmel verschwindet
uniform float nacht = 0.0;
uniform float schleier = 0.4;
uniform float decke = 0.0;                 // geschlossene Schichtwolke (Regen): 1 = kein Blau, keine Sonnenscheibe
uniform sampler2D umriss : filter_linear, repeat_enable, hint_default_transparent;     // Rundbild: Haeuser, Daecher und Baeume ringsum (scripts/world/sky_umriss.gd). Zeile 1 Wand/Laub + Oberkante, Zeile 2 Dach + Traufe
uniform float sterne_an = 0.0;
global uniform vec4 himmel_zeit;           // xy Wolkenversatz km, z Sekunden, w Anteil des Bildes B
global uniform vec4 himmel_bild;           // xy Versatz bei Aufnahme von Bild A, zw von Bild B
global uniform vec4 himmel_blitz;          // xyz Richtung, w Staerke
float h13(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
vec3 h33(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx) * p.zyx); }

// breit = Bildpunkte des Wolkenbildes je Zielpunkt. Vergroesserung: kubisch und scharf (Catmull-Rom); Verkleinerung: Mittel ueber die Flaeche
vec4 tupf(sampler2D s, vec2 uv, float breit, bool scharf) {
	float px = 1.0 / bild_n; uv = clamp(uv, vec2(px * .5), vec2(1.0 - px * .5));
	if (breit > 3.0) { vec4 r = vec4(0.0); for (int i = 0; i < 16; i++) r += textureLod(s, clamp(uv + (vec2(float(i & 3), float(i >> 2)) - 1.5) * breit * .25 * px, vec2(px), vec2(1.0 - px)), 0.0); return r / 16.0; }
	if (breit > 1.35) { float k = breit * .25 * px; return (textureLod(s, uv + vec2(k, k), 0.0) + textureLod(s, uv + vec2(-k, k), 0.0) + textureLod(s, uv + vec2(k, -k), 0.0) + textureLod(s, uv - vec2(k, k), 0.0)) * .25; }
	if (!scharf) return textureLod(s, uv, 0.0);
	vec2 q = uv * bild_n, m = floor(q - .5) + .5, f = q - m; vec2 w0 = f * (-.5 + f * (1.0 - .5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f), w2 = f * (.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-.5 + .5 * f), w12 = w1 + w2, a = (m - 1.0) * px, b = (m + w2 / w12) * px, c = (m + 2.0) * px;
	vec4 r = textureLod(s, vec2(b.x, a.y), 0.0) * w12.x * w0.y + textureLod(s, vec2(a.x, b.y), 0.0) * w0.x * w12.y + textureLod(s, b, 0.0) * w12.x * w12.y + textureLod(s, vec2(c.x, b.y), 0.0) * w3.x * w12.y + textureLod(s, vec2(b.x, c.y), 0.0) * w12.x * w3.y;
	r /= w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y; return vec4(max(r.rgb, 0.0), sat(r.a));
}
vec4 wolken_lesen(vec3 d, float px, float cam_h, bool scharf) {
	if (d.y < .004) return vec4(0.0, 0.0, 0.0, 1.0);
	// Bezugshoehe: oben sieht man die Unterseite, zum Horizont hin die Flanken
	vec3 p = d * schale(R_ERDE + cam_h, d.y, R_ERDE + basis + dicke * mix(.30, .04, smoothstep(.1, .8, d.y))); float b = px * bild_n * .42;
	vec4 r = vec4(0.0); float w = himmel_zeit.w;
	if (w < 1.0) r += tupf(wolken_a, karte_uv(p + vec3(himmel_zeit.x - himmel_bild.x, 0.0, himmel_zeit.y - himmel_bild.y)), b, scharf) * (1.0 - w);
	if (w > 0.0) r += tupf(wolken_b, karte_uv(p + vec3(himmel_zeit.x - himmel_bild.z, 0.0, himmel_zeit.y - himmel_bild.w)), b, scharf) * w;
	r.rgb += vec3(.75, .82, 1.0) * himmel_blitz.w * exp(-16.0 * (1.0 - dot(d, himmel_blitz.xyz))) * 2.2 * (1.0 - r.a) * (.45 + .55 * sat(dot(r.rgb, vec3(.33)) / max(dot(himmel_mittel, vec3(.45)), 1e-4)));      // Blitz leuchtet die Wolke von innen aus
	return r;
}
vec3 sterne(vec3 d, float px) {
	float a = himmel_zeit.z * .000035 + 1.0; vec3 n = normalize(vec3(.2, .74, -.62)); d = d * cos(a) + cross(n, d) * sin(a) + n * dot(n, d) * (1.0 - cos(a)); vec3 o = vec3(0.0); float s0 = max(px * .62, .0008);
	for (int k = 0; k < 2; k++) { float g = k == 0 ? 46.0 : 105.0; vec3 p = d * g; vec3 id = floor(p); vec3 h = h33(id + float(k) * 71.0); vec3 c = normalize(id + .2 + .6 * h); float m = h13(id * 1.7 + 9.0); float b = k == 0 ? pow(m, 60.0) * 3.2 + pow(m, 14.0) * .16 : pow(m, 16.0) * .07; float r = length(c - d);
		float tw = 1.0 + .35 * sin(himmel_zeit.z * (3.0 + h.x * 5.0) + h.y * 40.0) * (1.0 - sat(d.y)); vec3 f = mix(vec3(1.0, .82, .62), vec3(.72, .84, 1.0), h.z); o += f * b * tw * exp(-r * r / (s0 * s0)) * step(m, 1.0) * min(1.0, (.0008 * .0008) / (s0 * s0) * 2.2); }
	vec3 mw = normalize(vec3(.62, .35, .70)); float b = dot(d, mw); vec3 t1 = normalize(cross(mw, vec3(0.0, 1.0, 0.0))), t2 = cross(mw, t1); float lo = atan(dot(d, t1), dot(d, t2)); vec2 uv = vec2(lo / 6.2832 * 3.0, b * .9); float nn = textureLod(wetter, uv, 2.0).a * .6 + textureLod(wetter, uv * 3.1 + .3, 2.0).a * .4;
	float staub = textureLod(wetter, uv * 1.7 + .6, 2.0).a; o += vec3(.72, .78, 1.0) * exp(-b * b * 26.0) * (.35 + nn) * (1.0 - .75 * smoothstep(.45, .85, staub) * exp(-b * b * 160.0)) * .010; return o;
}
vec4 mond_bild(vec3 d) {
	float c = dot(d, mond); if (c < .9995) return vec4(0.0); vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), mond)), y = cross(mond, x); vec2 q = vec2(dot(d, x), dot(d, y)) / .0112; float r = length(q); if (r > 1.0) return vec4(0.0);
	float an = -.5; vec2 u = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * q; vec4 t = textureLod(mond_tex, u * .5 + .5, 0.0); vec3 n = normalize(vec3(q + (t.gb - .5) * .9, sqrt(max(0.0, 1.0 - r * r)) + .05)); float l = sat(dot(n, normalize(vec3(.42, .12, .90)))); return vec4(vec3(1.0, .97, .90) * t.r * (pow(l, .8) + .012), smoothstep(1.0, .97, r));
}
// Regenhimmel: geschlossene Decke von unten gesehen. Dunkle Baeuche haengen durch, dazwischen duennere helle Stellen, am Horizont reisst sie stellenweise auf
vec3 regendecke(vec3 d, float px) {
	float y = max(d.y, 0.0), r = 1.0 / (y + .075), fp = px * r * r * 1024.0; vec2 q = d.xz * r + himmel_zeit.xy, zug = vec2(.35, .12);
	float s1 = textureLod(wetter, q / 26.0, log2(max(fp / 26.0, 1.0))).a, s2 = textureLod(wetter, q.yx / 9.0 + .2 + s1 * .10, log2(max(fp / 9.0, 1.0))).a, s3 = textureLod(wetter, (q + zug * s2) / 2.9 + s1 * .2, log2(max(fp / 2.9, 1.0))).a;
	vec2 g = (q + zug * s3) / 10.0 + .4; float l3 = log2(max(fp / 10.0, 1.0)) + 1.5, kl = textureLod(wetter, g, l3).r, v2 = textureLod(wetter, g + vec2(.010, .007), l3 + .4).r, H = s1 * .42 + s2 * .33 + s3 * .12 + (kl - .32) * .36; float bauch = smoothstep(.28, .74, H), k = mix(.55, 1.0, sat(wolken_dunkel * 1.6));
	float az = atan(d.z, d.x) / 6.2831853, lu = textureLod(wetter, vec2(az, d.y * .9 + himmel_zeit.x * .01), 3.0).a, l2 = textureLod(wetter, vec2(az * 4.0, d.y * 5.0 + s2 * .12), 2.0).a; float spalt = exp(-pow((d.y - .035) / .085, 2.0)) * smoothstep(.36, .80, lu * .6 + l2 * .4);
	float cs = max(dot(d, sonne), 0.0) * step(0.0, sonne.y), hell = (.86 + .42 * smoothstep(.0, .9, d.y) + .28 * pow(cs, 3.0)) * mix(1.0 + .27 * k, 1.0 - .60 * k, bauch) * (1.0 + (v2 - kl) * .55 * k); hell = mix(hell, 1.0, .5 * exp(-y * 14.0));
	return dunst_farbe * hell * (1.0 - .24 * wolken_dunkel) * mix(vec3(1.0), vec3(.93, .985, 1.07), bauch * k) + dunst_farbe * vec3(1.10, 1.02, .90) * spalt * mix(.38, 1.05, k);
}
uniform float fuell_satt = 1.0;            // Farbe des Himmels als Umgebungslicht: 1 = wie er aussieht, 0 = grau (sky.gd FUELL)
vec3 himmel(vec3 d, float px, float cam_h, bool cube, bool scharf) {
	vec4 wk = wolken_lesen(d, px, cam_h, scharf);
	vec3 e = d; float unten = sat(-d.y); e.y = max(d.y, 0.0); e = normalize(e + vec3(0.0, .0005, 0.0));
	vec3 c = luft(e, sonne) * kraft; if (sonne.y < .05) { c += luft(e, mond) * mondlicht * 1.6 * sat(1.0 - (sonne.y + .12) * 8.0); }
	float hor = exp(-abs(d.y) * 7.0); c += nacht * (vec3(.0016, .0024, .0044) + vec3(.0085, .0052, .0026) * hor * .8);   // Eigenleuchten + Lichtglocke der Orte
	vec3 stern = vec3(0.0);
	if (!cube && d.y > -.02) {
		if (sterne_an > .01) stern = sterne(d, px) * sterne_an * wk.a * smoothstep(-.02, .22, d.y);
		vec4 m = mond_bild(d); stern *= 1.0 - m.a; c += stern + m.rgb * m.a * mix(.35, 1.9, sat(nacht * 1.6)) * smoothstep(-.02, .06, d.y);
		float cs = dot(d, sonne); vec3 sf = sonne_wolke * smoothstep(-.02, .02, sonne.y + .012); float rs = acos(clamp(cs, -1.0, 1.0)) / .0056; c += sf * 11.0 * smoothstep(1.06, .92, rs) * (.45 + .55 * sqrt(max(0.0, 1.0 - min(rs * rs, 1.0)))) * step(-.004, d.y);
	}
	// Schleierwolken in 8 km Hoehe
	if (d.y > .015 && schleier > .01) {
		float t = schale(R_ERDE + cam_h, d.y, R_ERDE + 8.5); vec2 q = d.xz * t + himmel_zeit.xy * 1.6; float w1 = textureLod(wetter, q / 95.0, cube ? 3.0 : 0.0).b, w2 = textureLod(wetter, mat2(vec2(.95, .31), vec2(-.31, .95)) * q / 23.0 + .37, cube ? 3.0 : 0.0).b, w3 = textureLod(wetter, q / 210.0 + .2, 2.0).a;
		float a = smoothstep(1.12 - schleier * .75, 1.45, w1 * .72 + w2 * .33 + w3 * .30) * smoothstep(.015, .16, d.y); vec3 ld = sonne.y > -.1 ? sonne : mond; float cc = dot(d, ld); vec3 lc = sonne.y > -.1 ? sonne_wolke : mondlicht;
		c = mix(c, lc * (hg(cc, .72) * 1.5 + .055) + himmel_mittel * .9, a * .62);
	}
	if (decke > .01) c = mix(c, regendecke(d, px), decke);
	float fern = smoothstep(.02, .20, d.y); c = c * mix(wk.a, mix(1.0, .93 - .22 * wolken_dunkel, (1.0 - wk.a) * fern), decke) + wk.rgb * (1.0 - decke);
	c += vec3(.55, .66, 1.0) * himmel_blitz.w * (.05 + .5 * exp(-7.0 * (1.0 - dot(d, himmel_blitz.xyz))));
	// Dunst am Horizont / Nebel
	float du = sat(dunst * (exp(-max(d.y, 0.0) * mix(9.0, .25, dunst * dunst)) + .15 * dunst)); c = mix(c, dunst_farbe * (1.0 + .35 * dunst * max(d.y, 0.0) + .42 * dunst * dunst * pow(max(dot(d, sonne), 0.0), 5.0) * sat(sonne.y * 8.0)), du);      // im Nebel ahnt man, wo die Sonne steht
	if (cube) {
		float u = atan(d.z, d.x) / 6.2831853 + .5, w = max(px * 1.2, .008); vec4 o = textureLod(umriss, vec2(u, .25), 0.0), t = textureLod(umriss, vec2(u, .75), 0.0);
		c = mix(c, mix(o.rgb, t.rgb, smoothstep(t.a - w, t.a + w, d.y)), smoothstep(o.a + w, o.a - w, d.y));
	}
	if (cube) c = mix(vec3(dot(c, vec3(.3333))), c, fuell_satt);
	if (d.y < 0.0) { vec3 b = mix(boden, dunst_farbe, dunst * .5); c = mix(c, b, cube ? smoothstep(.04, .50, unten) : smoothstep(.0, .25, unten) * .7); }
	return max(c, vec3(0.0));
}
