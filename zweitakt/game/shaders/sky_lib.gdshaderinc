// HIMMEL: gemeinsamer Kern. Streuung aus Tabellen (tools/bake_sky.py), Wolken als echter Strahlengang durch eine Schicht, Sterne, Mond.
// Laenge in km. Die Wolken rechnet sky_haupt in halber, sky_sparsam in viertel Aufloesung.
uniform sampler3D streuung : filter_linear, repeat_disable;
uniform sampler3D mie : filter_linear, repeat_disable;
uniform sampler3D wolken : filter_linear_mipmap, repeat_enable;     // r Koerper, g Blumenkohl
uniform sampler3D wolken_fein : filter_linear_mipmap, repeat_enable;
uniform sampler2D wetter : filter_linear_mipmap, repeat_enable;     // r Bedeckung, g Hoehe, b Schleierwolken, a Zufall
uniform sampler2D mond_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 sonne = vec3(0.4, 0.7, 0.3);
uniform vec3 mond = vec3(-0.4, 0.5, 0.3);
uniform vec3 kraft = vec3(8.0);            // Himmel je Sonnenbestrahlung (inkl. Belichtung und Weissabgleich)
uniform vec3 sonne_wolke = vec3(6.0);      // Sonnenlicht in Wolkenhoehe
uniform vec3 mondlicht = vec3(0.0);        // Mond als Lichtquelle (gleiche Einheit wie sonne_wolke)
uniform vec3 himmel_mittel = vec3(0.1);
uniform vec3 boden = vec3(0.1);            // Rueckstrahlung der Landschaft
uniform vec3 dunst_farbe = vec3(0.4);
uniform float dunst = 0.0;                 // 0 klar .. 1 Nebel: Himmel verschwindet
uniform float nacht = 0.0;
uniform float bedeckung = 0.4;
uniform float dichte = 1.0;
uniform float basis = 1.4;                 // Wolkenuntergrenze ueber Grund
uniform float dicke = 1.3;
uniform float schleier = 0.4;
uniform float wolken_dunkel = 0.0;
uniform float decke = 0.0;                 // geschlossene Schichtwolke (Regen): 1 = kein Blau, keine Sonnenscheibe
uniform float scharf_w = 62.0;             // Lichtschwaechung je km: groesser = festere Raender
uniform float zausen = .80;                // wie stark feines Rauschen die Raender ausfranst
uniform float streu = 1.0;                 // Versatz je Bildpunkt; ohne zeitliches Glaetten (niedrig, mittel) kleiner, sonst sprenkelt es
uniform int licht_fein = 0;                // so viele Lichtschritte sehen die feinen Knospen (plastischer, teurer)
uniform float zeile = .5;                  // Spiegelbild: Haeuser und Baeume verdecken den Himmel dicht ueber dem Horizont
uniform float steps = 34.0;
uniform float korn = 1.0;                  // Rauschen je Bild wechseln (nur mit TAA/FSR2)
uniform float sterne_an = 0.0;
uniform float kam_hoehe = .45;             // km ueber Meer (nicht POSITION: das wuerde die Umgebungsspiegelung jedes Bild neu rechnen)
global uniform vec4 himmel_zeit;           // xy Wolkenversatz km, z Sekunden, w Bildnummer
global uniform vec4 himmel_blitz;          // xyz Richtung, w Staerke

const float R_ERDE = 6371.0;
const float KS = 0.394405;                 // sqrt(14/90)
float h13(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
vec3 h33(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx) * p.zyx); }
float sat(float x) { return clamp(x, 0.0, 1.0); }
float remap(float x, float a, float b, float c, float d) { return c + (x - a) / (b - a) * (d - c); }
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }

// Blaues Streulicht + Dunsthof um die Quelle (Sonne oder Mond)
vec3 luft(vec3 d, vec3 s) {
	float e = asin(clamp(d.y, 0.0, 1.0)), se = asin(clamp(s.y, -1.0, 1.0)) / 1.570796; vec2 a = d.xz / max(length(d.xz), 1e-4), b = s.xz / max(length(s.xz), 1e-4);
	float ph = acos(clamp(dot(a, b), -1.0, 1.0)) / PI; vec3 q = vec3(pow(ph, 1.0 / 1.6), sqrt(e / 1.570796), (sign(se) * sqrt(abs(se)) + KS) / (1.0 + KS));
	q = (clamp(q, 0.0, 1.0) * (vec3(32.0, 80.0, 56.0) - 1.0) + .5) / vec3(32.0, 80.0, 56.0); float c = dot(d, s);
	return textureLod(streuung, q, 0.0).rgb + textureLod(mie, q, 0.0).rgb * (hg(c, .76) * .92 + hg(c, .93) * .08);
}
float hoehe_ueber(vec3 p) { return length(p) - R_ERDE; }
// Wolkendichte 0..1 an der Stelle p (Erdmittelpunkt = 0). fein = Raender ausfransen
float wolke(vec3 p, float h, float lod, bool fein) {
	vec2 q = p.xz + himmel_zeit.xy; vec4 w = textureLod(wetter, q / 36.0, 0.0); float cov = sat((w.r - 1.0 + bedeckung) / max(.55 * bedeckung, .12)); if (cov <= .01) return 0.0;
	float top = mix(.42, 1.0, w.g * sat(1.2 - bedeckung * .6)) * mix(.55, 1.0, cov); float pr = sat(h / .09) * sat((top - h) / (top * .62));
	vec3 u = vec3(q.x, p.y - R_ERDE, q.y); u.x += h * .35; vec2 n = textureLod(wolken, u / vec3(5.2, 3.4, 5.2), lod).rg;
	float b = n.r * .72 + n.g * .28; float d = sat(remap(b * mix(.72, 1.0, pr) * step(.001, pr), 1.0 - cov * .82 * mix(.75, 1.0, pr), 1.0, 0.0, 1.0)); if (d <= .0 || !fein) return d * pr;
	float f = textureLod(wolken_fein, u / .92 + n.g * .15, lod).r * .66 + textureLod(wolken_fein, u.zxy / .31 + .3, lod + .6).r * .34; f = mix(1.0 - f, f, sat(h * 3.5)); return sat(remap(d, f * zausen * (1.0 - d * .58), 1.0, 0.0, 1.0)) * sat(pr * 2.4) * smoothstep(.0, .09, d);      // duennste Fetzen weg: die Suchschritte wuerden sie nur gesprenkelt treffen
}
// Schnitt mit Kugelschale; Kamera innerhalb
float schale(float r0, float mu, float r) { return -r0 * mu + sqrt(max(r0 * r0 * (mu * mu - 1.0) + r * r, 0.0)); }
// rgb = Licht der Wolken, a = Durchlass
vec4 wolken_gang(vec3 d, vec2 px, float cam_h, bool grob) {
	if (d.y < .012 || bedeckung < .02) return vec4(0.0, 0.0, 0.0, 1.0);
	float r0 = R_ERDE + cam_h; float t0 = schale(r0, d.y, R_ERDE + basis), t1 = min(schale(r0, d.y, R_ERDE + basis + dicke), t0 + 14.0); if (t0 > 75.0) return vec4(0.0, 0.0, 0.0, 1.0);
	// Grobe Schritte durch leere Luft, feine in der Wolke: erst dadurch werden Raender plastisch statt gestuft
	float n = grob ? 12.0 : max(steps * mix(1.25, .8, sat(d.y * 1.6)), 16.0); float ns = grob ? n : max(n, 27.0); float dg = (t1 - t0) / ns, df = grob ? dg : clamp((t1 - t0) / n * .30, .022, .055 + t0 * .004); float j = fract(52.9829189 * fract(dot(px + 5.588238 * mod(himmel_zeit.w, 64.0) * korn, vec2(.06711056, .00583715)))); j = .5 + (j - .5) * streu;
	vec3 ld = mix(mond, sonne, step(-.09, sonne.y)); vec3 lc = sonne.y > -.09 ? sonne_wolke : mondlicht; float c = dot(d, ld); float T = 1.0; vec3 L = vec3(0.0); float lod = grob ? 1.5 : clamp(log2(t0 / 9.0), 0.0, 2.5); float dist = 0.0, wsum = 0.0;
	vec3 ph = vec3(hg(c, .82) * .55 + hg(c, .30) * .35 + hg(c, -.25) * .22, hg(c, .45) * .6 + .035, .0796) * 12.566 * .32; float sig = scharf_w * dichte;
	vec3 o = vec3(0.0, r0, 0.0); float ls = grob ? .22 : .13;
	float t = t0 + j * dg, dt = dg, frei = 0.0; bool drin = grob;
	for (float i = 0.0; i < max(n * 2.2, ns * 1.7); i++) {
		if (t > t1) break; vec3 p = o + d * t; float h = (length(p) - R_ERDE - basis) / dicke;
		if (!drin) { if (wolke(p, h, lod + .5, false) > .003) { drin = true; frei = 0.0; dt = df; t -= dg * (1.0 - .3 * j); } else t += dg; continue; }
		float m = wolke(p, h, lod, !grob); t += dt; if (m < .004) { frei += dt; if (!grob && frei > dg * 1.3) { drin = false; dt = dg; } continue; } frei = 0.0;
		float od = 0.0, s = ls; vec3 q = p; for (int k = 0; k < (grob ? 3 : 5); k++) { q += ld * s; float hq = (length(q) - R_ERDE - basis) / dicke; if (hq > 1.0) break; od += wolke(q, hq, lod + (k < licht_fein ? .4 : 1.0), !grob && k < licht_fein) * s; s *= 1.75; }
		od *= sig; vec3 at = exp(-od * vec3(1.0, .32, .09)); float pw = mix(1.0, 1.0 - exp(-m * sig * .16), .55 * sat(.6 - c * .5));
		vec3 li = lc * (dot(at * ph, vec3(1.0, .62, .42))) * pw; vec3 am = himmel_mittel * mix(.55, 1.55, sat(h * 1.1)) + boden * .38 * sqrt(1.0 - sat(h));
		am += vec3(.75, .82, 1.0) * himmel_blitz.w * exp(-16.0 * (1.0 - dot(d, himmel_blitz.xyz))) * 2.6;
		li += am * mix(1.0, exp(-od * .06), .5); li *= 1.0 - wolken_dunkel * (1.0 - .45 * h);
		float e = m * sig, st = exp(-e * dt); L += T * li * (1.0 - st); dist += T * (1.0 - st) * t; wsum += T * (1.0 - st); T *= st; if (T < .012) { T = 0.0; break; }
	}
	if (wsum > .001) { float D = dist / wsum; float f = 1.0 - exp(-max(D - 3.0, 0.0) / 34.0); vec3 ho = luft(normalize(vec3(d.x, max(d.y, .02), d.z)), sonne) * kraft; L = mix(L, ho * (1.0 - T), f * .92); }
	float rand = smoothstep(.012, .05, d.y); return vec4(L * rand, mix(1.0, T, rand));
}
vec3 sterne(vec3 d, float px) {
	float a = himmel_zeit.z * .000035 + 1.0; vec3 n = normalize(vec3(.2, .74, -.62)); d = d * cos(a) + cross(n, d) * sin(a) + n * dot(n, d) * (1.0 - cos(a)); vec3 o = vec3(0.0); float s0 = max(px * .62, .0008);
	for (int k = 0; k < 2; k++) { float g = k == 0 ? 46.0 : 105.0; vec3 p = d * g; vec3 id = floor(p); vec3 h = h33(id + float(k) * 71.0); vec3 c = normalize(id + .2 + .6 * h); float m = h13(id * 1.7 + 9.0); float b = k == 0 ? pow(m, 22.0) * 1.9 + pow(m, 7.0) * .16 : pow(m, 9.0) * .12; float r = length(c - d);
		float tw = 1.0 + .35 * sin(himmel_zeit.z * (3.0 + h.x * 5.0) + h.y * 40.0) * (1.0 - sat(d.y)); vec3 f = mix(vec3(1.0, .82, .62), vec3(.72, .84, 1.0), h.z); o += f * b * tw * exp(-r * r / (s0 * s0)) * step(m, 1.0) * min(1.0, (.0008 * .0008) / (s0 * s0) * 2.2); }
	vec3 mw = normalize(vec3(.62, .35, .70)); float b = dot(d, mw); vec3 t1 = normalize(cross(mw, vec3(0.0, 1.0, 0.0))), t2 = cross(mw, t1); float lo = atan(dot(d, t1), dot(d, t2)); vec2 uv = vec2(lo / 6.2832 * 3.0, b * .9); float nn = textureLod(wetter, uv, 1.0).r * .6 + textureLod(wetter, uv * 3.1 + .3, 1.0).g * .4;
	float staub = textureLod(wetter, uv * 1.7 + .6, 1.0).r; o += vec3(.72, .78, 1.0) * exp(-b * b * 26.0) * (.35 + nn) * (1.0 - .75 * smoothstep(.45, .85, staub) * exp(-b * b * 160.0)) * .010; return o;
}
vec4 mond_bild(vec3 d) {
	float c = dot(d, mond); if (c < .9995) return vec4(0.0); vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), mond)), y = cross(mond, x); vec2 q = vec2(dot(d, x), dot(d, y)) / .0112; float r = length(q); if (r > 1.0) return vec4(0.0);
	float an = -.5; vec2 u = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * q; vec4 t = textureLod(mond_tex, u * .5 + .5, 0.0); vec3 n = normalize(vec3(q + (t.gb - .5) * .9, sqrt(max(0.0, 1.0 - r * r)) + .05)); float l = sat(dot(n, normalize(vec3(.42, .12, .90)))); return vec4(vec3(1.0, .97, .90) * t.r * (pow(l, .8) + .012), smoothstep(1.0, .97, r));
}
vec3 himmel(vec3 d, vec4 wk, float px, float cam_h, bool cube) {
	vec3 e = d; float unten = sat(-d.y); e.y = max(d.y, 0.0); e = normalize(e + vec3(0.0, .0005, 0.0));
	vec3 c = luft(e, sonne) * kraft; if (sonne.y < .05) { c += luft(e, mond) * mondlicht * 1.6 * sat(1.0 - (sonne.y + .12) * 8.0); }
	float hor = exp(-abs(d.y) * 7.0); c += nacht * (vec3(.0016, .0024, .0044) + vec3(.0085, .0052, .0026) * hor * .8);   // Eigenleuchten + Lichtglocke der Orte
	vec3 stern = vec3(0.0);
	if (!cube && d.y > -.02) {
		if (sterne_an > .01) stern = sterne(d, px) * sterne_an * smoothstep(-.02, .22, d.y);
		vec4 m = mond_bild(d); stern *= 1.0 - m.a; c += stern + m.rgb * m.a * mix(.35, 1.9, sat(nacht * 1.6)) * smoothstep(-.02, .06, d.y);
		float cs = dot(d, sonne); vec3 sf = sonne_wolke * smoothstep(-.02, .02, sonne.y + .012); float rs = acos(clamp(cs, -1.0, 1.0)) / .0056; c += sf * 11.0 * smoothstep(1.06, .92, rs) * (.45 + .55 * sqrt(max(0.0, 1.0 - min(rs * rs, 1.0)))) * step(-.004, d.y);
	}
	// Schleierwolken in 8 km Hoehe
	if (d.y > .015 && schleier > .01) {
		float t = schale(R_ERDE + cam_h, d.y, R_ERDE + 8.5); vec2 q = d.xz * t + himmel_zeit.xy * 1.6; float w1 = textureLod(wetter, q / 95.0, cube ? 2.0 : 0.0).b, w2 = textureLod(wetter, q.yx / 23.0 + .37, cube ? 2.0 : 0.0).b, w3 = textureLod(wetter, q / 210.0 + .2, 1.0).r;
		float a = smoothstep(1.12 - schleier * .75, 1.45, w1 * .72 + w2 * .33 + w3 * .30) * smoothstep(.015, .16, d.y); vec3 ld = sonne.y > -.1 ? sonne : mond; float cc = dot(d, ld); vec3 lc = sonne.y > -.1 ? sonne_wolke : mondlicht;
		c = mix(c, lc * (hg(cc, .72) * 1.5 + .055) + himmel_mittel * .9, a * .62);
	}
	if (decke > .01) {                       // Regenhimmel: oben heller als am Horizont, darunter ziehende dunklere Fetzen
		vec2 q = d.xz / max(d.y + .16, .05) * 1.1 + himmel_zeit.xy; float s1 = textureLod(wetter, q / 21.0, cube ? 2.0 : 0.0).r, s2 = textureLod(wetter, q.yx / 7.3 + .2, cube ? 2.0 : 0.0).r, s3 = textureLod(wetter, q / 2.6 + s1 * .1, cube ? 3.0 : 0.0).g;
		float st = (s1 * .5 + s2 * .32 + s3 * .18 - .5) * smoothstep(.0, .22, d.y); float cs = max(dot(d, sonne), 0.0) * step(0.0, sonne.y); c = mix(c, dunst_farbe * (.80 + .55 * smoothstep(.0, .9, d.y) + .30 * pow(cs, 3.0)) * (1.0 - st * mix(.55, 1.15, wolken_dunkel)), decke);
	}
	float fern = smoothstep(.02, .20, d.y); c = c * mix(wk.a, mix(1.0, .93 - .22 * wolken_dunkel, (1.0 - wk.a) * fern), decke) + wk.rgb * (1.0 - decke);
	c += vec3(.55, .66, 1.0) * himmel_blitz.w * (.05 + .5 * exp(-7.0 * (1.0 - dot(d, himmel_blitz.xyz))));
	// Dunst am Horizont / Nebel
	float du = sat(dunst * (exp(-max(d.y, 0.0) * mix(9.0, .25, dunst * dunst)) + .15 * dunst)); c = mix(c, dunst_farbe * (1.0 + .35 * dunst * max(d.y, 0.0)), du);
	if (cube) { float z = smoothstep(.34, .03, d.y) * zeile; c = mix(c, boden * 1.15 + c * .16, z); }
	if (d.y < 0.0) { vec3 b = mix(boden, dunst_farbe, dunst * .5); c = mix(c, b, cube ? smoothstep(.04, .50, unten) : smoothstep(.0, .25, unten) * .7); }
	return max(c, vec3(0.0));
}
