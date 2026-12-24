shader_type canvas_item;
render_mode unshaded, blend_disabled;
// WOLKENBILD: rechnet die Haufenwolken der oberen Halbkugel in ein eigenes HDR-Bild (scripts/world/sky_wolken.gd verteilt es kachelweise ueber viele Bilder).
// rgb = Licht der Wolken (mit Dunst davor), a = Durchlass. Ohne Rauschmuster: die Schritte passen sich der Dichte an, dadurch laufen die Raender glatt durch.
#include "sky_grund.gdshaderinc"
uniform sampler3D wolken : filter_linear_mipmap, repeat_enable;     // r Koerper, g Blumenkohl
uniform sampler3D wolken_fein : filter_linear_mipmap, repeat_enable;
uniform vec2 versatz = vec2(0.0);          // Wind + Ort der Kamera, km (fest fuer ein ganzes Bild)
uniform float punkt = .0011;               // Winkel eines Bildpunkts (Bogenmass)
uniform float steps = 40.0;                // Schritte in der Wolke
uniform int licht_fein = 1;                // so viele Lichtschritte sehen die feinen Knospen
uniform float scharf_w = 72.0;             // Lichtschwaechung im Kern je km
uniform float nacht = 0.0;
uniform float decke = 0.0;                 // geschlossene Regendecke (sky_lib) verdeckt die Haufen fast ganz: dann reichen grobe Schritte
uniform float saum = .23;                  // so weit innen (Formmass) ist die Wolke erst ganz dicht: groesser = duftigere Raender

const float FEIN = .30;                    // Tiefe der feinen Auszackung (Formmass)
// Alles in "Bedeckung": Wolke ist, wo die Karte samt Rauschen mehr hergibt, als in dieser Hoehe noetig ist (unten wenig, oben viel -> Kuppeln auf flachem Boden).
// GLEICHE FORMEL in sky.gd wolkenschatten() und fx/post.gd schatten(): karte(), noetig(), Rauschen (r * .4 + g * .6 - .56) * 1.5
float karte(vec4 w) { return (w.r - 1.0 + bedeckung) / max(bedeckung, .3); }
float noetig(float h, vec4 w) { return pow(max(h, 0.0) / max(w.g, .05), 1.7); }
// Abstandsmass zur Oberflaeche: > 0 innen. Ohne feine Knospen. oben = Hoehe dieser Wolke (Anteil der Schicht)
float form(vec3 p, float h, float lod, out vec2 n, out vec3 u, out float oben) {
	vec2 q = p.xz + versatz; vec4 w = textureLod(wetter, q / 36.0, lod * .5 + .5); oben = w.g; float c = karte(w) - noetig(h, w); u = vec3(q.x + (h - .08) * .35, p.y - R_ERDE, q.y);
	if (c < -.60) { n = vec2(.5); return c + .46; }
	n = textureLod(wolken, u / vec3(5.2, 3.4, 5.2), lod).rg; return c + (n.r * .40 + n.g * .60 - .56) * 1.50;
}
// Feine Auszackung, 0..1: oben runde Knospen (Blumenkohl), unten und an duennen Stellen verwirbelte Fetzen
float zacken(vec3 u, vec2 n, float h, float oben, float lod) {
	vec3 v = u + (vec3(n.r, .5 * n.g, n.g) - .5) * vec3(.45, .20, .45); float a = textureLod(wolken_fein, v / .72, lod).r, b = textureLod(wolken_fein, v.zxy / .19 + .3, lod + 1.2).r, k = a * .60 + b * .40;
	if (lod < 1.0) k += (textureLod(wolken_fein, v.yzx / .067 + .6, lod + 1.9).r - .5) * .22 * (1.0 - lod);      // ganz nah: noch eine Stufe feiner
	 return mix(1.0 - k, k, sat(h / (oben * .30) - .25));
}
float boden_rampe(float h, float oben, float weich) { float b = mix(.05, .11, oben) + weich; return smoothstep(-b * .35, b, h); }
float weich(vec2 n, float h, float oben) { return saum * mix(.35, 1.75, smoothstep(.32, .68, n.r)) * mix(1.25, .75, sat(h / oben)); }      // manche Flanken fest wie Blumenkohl, andere loesen sich in Schleier auf
float voll(float f, float kn, float w, float h, float oben) { float d = smoothstep(0.0, w, f); return d * mix(smoothstep(.22, .72, kn), 1.0, d) * mix(.42, 1.0, sat(h / (oben * .7))) * boden_rampe(h, oben, 0.0); }
float voll_licht(float f, float h, float oben, float s) { float b = .10 + s * .75; return smoothstep(-b * .5, saum + b * .5, f) * mix(.42, 1.0, sat(h / (oben * .7))) * boden_rampe(h, oben, s * .3); }      // weicher, je groesser der Lichtschritt: keine Hoehenlinien im Schatten
float unten_wellig(float h, float kn, vec2 n, float oben) { return h - ((kn - .5) * .26 + (n.g - .5) * .30) * oben; }      // Unterseite flach, aber mit sanften Beulen und Fransen

vec4 gang(vec3 d) {
	if (d.y < .006 || bedeckung < .02) return vec4(0.0, 0.0, 0.0, 1.0);
	float r0 = R_ERDE + kam_hoehe; float t0 = schale(r0, d.y, R_ERDE + basis), t1 = min(schale(r0, d.y, R_ERDE + basis + dicke), t0 + 22.0); if (t0 > 95.0) return vec4(0.0, 0.0, 0.0, 1.0);
	vec3 ld = sonne.y > -.09 ? sonne : mond, lc = sonne.y > -.09 ? sonne_wolke : mondlicht; float c = dot(d, ld), sig = scharf_w * dichte;
	// Vielfachstreuung in drei Oktaven (Wrenninge/Hillaire): scharf nach vorn und duennhaeutig, breiter, zuletzt gleichmaessig und tief eindringend
	vec3 ph = vec3(hg(c, .80) * .50 + hg(c, .30) * .38 + hg(c, -.25) * .24, hg(c, .42) * .62 + .034, .0796) * 12.566 * .32;
	vec3 o = vec3(0.0, r0, 0.0), L = vec3(0.0); float T = 1.0, dist = 0.0, wsum = 0.0, t = t0 - .02; float letzt = 0.0, oben; int nmax = int(steps * 4.0), lf = decke > .5 ? 0 : licht_fein; float fein = 64.0 / steps * (1.0 + 1.1 * smoothstep(.3, .8, decke));
	for (int i = 0; i < nmax; i++) {
		if (t > t1) break; vec3 p = o + d * t, u; vec2 n; float h = (length(p) - R_ERDE - basis) / dicke, fp = t * punkt, eng = fein * (.007 + fp * .8) * (1.0 + .06 * max(float(i) - steps * 1.5, 0.0));      // streifende Strahlen: gegen Ende groessere Schritte, damit keiner auf halbem Weg stehen bleibt
		float g = form(p, h, max(log2(fp / .034), 0.0), n, u, oben);
		if (g < -FEIN) { letzt = clamp(-(g + FEIN) * .36, eng * 1.8, .10 + t * .006); t += letzt; continue; }
		float kn = zacken(u, n, h, oben, max(log2(fp / .0058), 0.0)), f = g + (kn - .5) * 2.0 * FEIN, hb = unten_wellig(h, kn, n, oben), m = voll(f, kn, weich(n, h, oben), hb, oben) * smoothstep(-.27, -.07, g);      // letzter Faktor: keine losen Kruemel neben der Wolke
	
		if (m < .004) { letzt = max(eng, -f * .30); t += letzt; continue; }
		if (letzt > eng * 2.0) { t -= letzt * .5; letzt = 0.0; continue; }      // zu weit gesprungen: einmal zurueck, der Rand faengt duenn an
		float dt = clamp(mix(.42, .80, decke) / (m * sig), eng, .04 + fp * 2.0);
		float od = 0.0, s = .030, weg = 0.0; for (int k = 0; k < 6; k++) {
			vec3 q = p + ld * (weg + s * .6); weg += s; float hq = (length(q) - R_ERDE - basis) / dicke, oq; if (hq > 1.25) break; vec2 nq; vec3 uq; float fq = form(q, hq, max(log2(fp / .034), float(k) * .5), nq, uq, oq); if (k < lf && fq > -FEIN) fq += (zacken(uq, nq, hq, oq, max(log2(fp / .0058), 1.0)) - .5) * 2.0 * FEIN;
			od += voll_licht(fq, hq, oq, s) * s; s *= 1.85; }
		od *= sig; vec3 at = vec3(exp(-od), exp(-od * .22), 1.0 / (1.0 + .18 * od)); float hr = sat(h / oben);      // dritte Oktave: Durchlass einer dicken streuenden Schicht (Zweistrom-Naeherung), daher bleiben die Baeuche hell
		float pw = mix(1.0, 1.0 - exp(-m * sig * .12), .55 * sat(-c * 1.3)), ritze = mix(.48, 1.20, smoothstep(.15, .85, mix(1.0 - kn, kn, step(.5, hr))));      // dunkle Raender nur, wenn man mit der Sonne im Ruecken schaut; gegen die Sonne leuchten sie
		vec3 li = lc * dot(at * ph, vec3(1.10, .66, .38)) * pw * mix(.80, 1.10, sat(kn * 1.6 - .3));
		vec3 am = mix(vec3(dot(himmel_mittel, vec3(.33))), himmel_mittel, (.55 + .4 * hr) * (1.0 - .8 * wolken_dunkel)) * mix(.75, 1.60, hr) + mix(vec3(dot(boden, vec3(.33))), boden, .35) * mix(1.05, .10, hr) * (1.0 - .62 * nacht);      // nachts nur ein Hauch Ortslicht von unten
		li += am * mix(1.0, exp(-od * .05), .45) * ritze; li *= 1.0 - wolken_dunkel * (1.0 - .45 * hr);
		float st = exp(-m * sig * dt), a = T * (1.0 - st); L += a * li; dist += a * t; wsum += a; T *= st; t += dt; letzt = 0.0; if (T < .010) { T = 0.0; break; }
	}
	if (wsum > .0005) { float D = dist / wsum, f = 1.0 - exp(-max(D - 3.0, 0.0) / 30.0); vec3 ho = luft(normalize(vec3(d.x, max(d.y, .02), d.z)), sonne) * kraft; L = mix(L, ho * (1.0 - T), f * .94); }
	float rand = smoothstep(.006, .040, d.y); return vec4(clamp(L * rand, 0.0, 30000.0), mix(1.0, T, rand));
}
void fragment() { COLOR = gang(karte_richtung(SCREEN_UV)); }
