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
uniform float scharf_w = 58.0;             // Lichtschwaechung je km: groesser = festere Raender

const float FEIN = .105;
// Alles in "Bedeckung": Wolke ist, wo die Karte samt Rauschen mehr hergibt, als in dieser Hoehe noetig ist (unten wenig, oben viel -> Haufen mit flachem Boden).
// GLEICHE FORMEL in sky.gd wolkenschatten() und fx/post.gd schatten(): karte(), noetig(), Rauschen (r * .5 + g * .5 - .55) * .80
float karte(vec4 w) { return (w.r - 1.0 + bedeckung) / max(bedeckung, .3); }
float noetig(float h, vec4 w) { return pow(max(h, 0.0) / max(w.g, .05), 1.7); }
// Abstandsmass zur Oberflaeche: > 0 innen. Ohne feine Knospen
float form(vec3 p, float h, float lod, out vec2 n, out vec3 u) {
	vec2 q = p.xz + versatz; vec4 w = textureLod(wetter, q / 36.0, lod * .5); float c = karte(w) - noetig(h, w); u = vec3(q.x + (h - .15) * .35, p.y - R_ERDE, q.y);
	if (c < -.50) { n = vec2(.5); return c + .36; }
	n = textureLod(wolken, u / vec3(5.2, 3.4, 5.2), lod).rg; return c + (n.r * .50 + n.g * .50 - .55) * .80;
}
float knospe(vec3 u, vec2 n, float h, float lod) {
	float f = textureLod(wolken_fein, u / .92 + n.g * .12, lod).r * .72 + textureLod(wolken_fein, u.zxy / .33 + .3, lod + 1.9).r * .28; return mix(1.0 - f, f, sat(h * 6.0));      // unten zerfranst, oben Blumenkohl
}
float voll_licht(float f, float h, float s) { float b = .025 + s * .42; return sat((f + b * .6) / (b * 1.6 + .03)) * mix(.38, 1.0, sat(h * 2.4)) * smoothstep(-.02 - s * .3, .045, h); }      // weicher, je groesser der Lichtschritt: keine Hoehenlinien im Schatten
float voll(float f, float h) { return sat(f / .05) * mix(.38, 1.0, sat(h * 2.4)) * smoothstep(-.008, .045, h + f * .02); }

vec4 gang(vec3 d) {
	if (d.y < .006 || bedeckung < .02) return vec4(0.0, 0.0, 0.0, 1.0);
	float r0 = R_ERDE + kam_hoehe; float t0 = schale(r0, d.y, R_ERDE + basis), t1 = min(schale(r0, d.y, R_ERDE + basis + dicke), t0 + 22.0); if (t0 > 95.0) return vec4(0.0, 0.0, 0.0, 1.0);
	vec3 ld = sonne.y > -.09 ? sonne : mond, lc = sonne.y > -.09 ? sonne_wolke : mondlicht; float c = dot(d, ld), sig = scharf_w * dichte;
	vec3 ph = vec3(hg(c, .82) * .55 + hg(c, .30) * .35 + hg(c, -.25) * .22, hg(c, .45) * .6 + .035, .0796) * 12.566 * .32;
	vec3 o = vec3(0.0, r0, 0.0), L = vec3(0.0); float T = 1.0, dist = 0.0, wsum = 0.0, t = t0 + 1e-4; float letzt = 0.0; int nmax = int(steps * 4.0);
	for (int i = 0; i < nmax; i++) {
		if (t > t1) break; vec3 p = o + d * t, u; vec2 n; float h = (length(p) - R_ERDE - basis) / dicke, fp = t * punkt, eng = 64.0 / steps * (.006 + fp * .8) * (1.0 + .06 * max(float(i) - steps * 1.5, 0.0));      // streifende Strahlen: gegen Ende groessere Schritte, damit keiner auf halbem Weg stehen bleibt
		float g = form(p, h, max(log2(fp / .034), 0.0), n, u);
		if (g < -FEIN) { letzt = clamp(-(g + FEIN) * .55, eng * 1.5, .10 + t * .006); t += letzt; continue; }
		float kn = knospe(u, n, h, max(log2(fp / .008), 0.0)), f = g + (kn - .5) * 2.0 * FEIN, hb = h - (kn - .5) * .05 - (n.g - .5) * .11, m = voll(f, hb);      // hb: Unterseite flach, aber mit sanften Beulen
		if (m < .004) { letzt = max(eng, -f * .40); t += letzt; continue; }
		if (letzt > eng * .5) {          // Eintritt: Oberflaeche genau suchen, sonst entstehen Stufen auf den Flanken
			float lo = t - letzt, hi = t; for (int k = 0; k < 4; k++) { float mi = (lo + hi) * .5; vec3 pm = o + d * mi, um; vec2 nm; float hm = (length(pm) - R_ERDE - basis) / dicke, gm = form(pm, hm, max(log2(fp / .034), 0.0), nm, um); if (gm > -FEIN) gm += (knospe(um, nm, hm, max(log2(fp / .008), 0.0)) - .5) * 2.0 * FEIN; if (voll(gm, hm - (nm.y - .5) * .11) < .004) lo = mi; else hi = mi; }
			t = hi; letzt = 0.0; continue; }
		float dt = clamp(.42 / (m * sig), eng, .05 + fp * 2.0);
		float od = 0.0, s = .030; vec3 q = p; for (int k = 0; k < 6; k++) {
			q += ld * s; float hq = (length(q) - R_ERDE - basis) / dicke; if (hq > 1.25) break; vec2 nq; vec3 uq; float fq = form(q, hq, max(log2(fp / .034), float(k) * .5), nq, uq); if (k < licht_fein && fq > -FEIN) fq += (knospe(uq, nq, hq, max(log2(fp / .008), 1.0)) - .5) * 2.0 * FEIN;
			od += voll_licht(fq, hq, s) * s; s *= 1.85; }
		od *= sig; vec3 at = exp(-od * vec3(1.0, .27, .072)); float pw = mix(1.0, 1.0 - exp(-m * sig * .10), .5 * sat(.6 - c * .5)), ritze = mix(.62, 1.14, smoothstep(.12, .85, kn));
		vec3 li = lc * dot(at * ph, vec3(1.0, .54, .25)) * pw, am = mix(vec3(dot(himmel_mittel, vec3(.33))), himmel_mittel, .35 + .5 * sat(h)) * mix(.42, 1.55, sat(h * 1.25)) + boden * .60 * (1.0 - sat(h * 1.6));
		li += am * mix(1.0, exp(-od * .05), .55) * ritze; li *= 1.0 - wolken_dunkel * (1.0 - .45 * sat(h));
		float st = exp(-m * sig * dt), a = T * (1.0 - st); L += a * li; dist += a * t; wsum += a; T *= st; t += dt; letzt = 0.0; if (T < .010) { T = 0.0; break; }
	}
	if (wsum > .0005) { float D = dist / wsum, f = 1.0 - exp(-max(D - 3.0, 0.0) / 30.0); vec3 ho = luft(normalize(vec3(d.x, max(d.y, .02), d.z)), sonne) * kraft; L = mix(L, ho * (1.0 - T), f * .94); }
	float rand = smoothstep(.006, .040, d.y); return vec4(clamp(L * rand, 0.0, 30000.0), mix(1.0, T, rand));
}
void fragment() { COLOR = gang(karte_richtung(SCREEN_UV)); }
