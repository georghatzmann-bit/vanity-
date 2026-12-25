shader_type spatial;
// Farbdisplay des E Ride: Aufteilung wie das echte Geraet (Tageskilometer, Gesamtstand, Tempo gross, Bogen, Uhr, Fahrstufe, Akku). Der Bogen fuellt sich mit der Leistung.
// Glas 84.4 x 48.4 mm, alles in mm gerechnet, gestochen scharf in jeder Entfernung. Werte setzt tacho_moped.gd nur bei Aenderung.
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/tacho_zeichen.gdshaderinc"
global uniform float night;
uniform int zahl = 0;                              // Tempo
uniform bool meilen = false;
uniform int stufe = 1;                             // 0 ECO, 1 SPORT, 2 RACE
uniform float akku = 0.78;                         // 0..1
uniform int prozent = 78;
uniform float kraft = 0.0;                         // Leistungsbogen 0..1
uniform float rueck = 0.0;                         // Zurueckladen: Zeichen leuchtet hell
uniform bool laedt = false;
uniform int trip_a = 124;                          // Kilometer mal 10
uniform int trip_b = 860;
uniform int odo = 1742;                            // ganze Kilometer
uniform int minute = 994;                          // Uhr in Minuten seit Mitternacht
uniform float an = 1.0;
uniform float hell_tag = 1.45;
uniform float hell_nacht = 0.62;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(84.4, -48.4); vec4 g = vec4(dFdx(p), dFdy(p)); const vec3 WEISS = vec3(0.86, 0.90, 0.95); const vec3 GRAU = vec3(0.30, 0.33, 0.37); const vec3 GRUEN = vec3(0.075, 0.78, 0.12);
	vec3 farbe = stufe == 0 ? GRUEN : (stufe == 1 ? vec3(1.0, 0.30, 0.012) : vec3(1.0, 0.035, 0.030)); vec3 c = vec3(0.0022, 0.0027, 0.0040);
	vec3 z = vec3(0.0), f = vec3(0.0); float form = 9.0; vec3 ff = WEISS;             // z, f: Zeichen an dieser Stelle · form, ff: naechster Punkt oder Strich
	// oben: Tageskilometer A und B, Gesamtstand, darunter duenne Linien
	if (p.y > 12.0) {
		vec4 le = meilen ? W_MI : W_KM; bool erste = p.y > 18.65; float y = erste ? 20.6 : 16.7; int tr = erste ? trip_a : trip_b;
		if (p.x < 0.0) {
			wort(p - vec2(-38.4, y), erste ? W_TRIP_A : W_TRIP_B, 2.55, 0.0, erste ? GRUEN : WEISS, z, f); zahl_(p - vec2(-13.0, y), tr, 2, true, 2.16, Z_KURSIV, Z_KURSIV_H, 2.55, KURSIV, WEISS, z, f); wort(p - vec2(-12.2, y), le, 2.2, 0.0, WEISS * 0.8, z, f); form = komma_punkt(p - vec2(-13.0, y), 2.16, 2.55);
		} else { wort(p - vec2(12.6, 20.6), W_ODO, 2.55, 0.0, WEISS, z, f); zahl_(p - vec2(32.6, 20.6), odo, 1, false, 2.16, Z_KURSIV, Z_KURSIV_H, 2.55, KURSIV, WEISS, z, f); wort(p - vec2(33.4, 20.6), le, 2.2, 0.0, WEISS * 0.8, z, f); }
		float li = min(kasten(p - vec2(-22.6, 13.9), vec2(15.8, 0.14), 0.1), kasten(p - vec2(25.5, 13.9), vec2(12.9, 0.14), 0.1)); c += WEISS * 0.45 * deck(li, g);
	}
	// Bogen: Grundlicht wie in echt, darueber die Leistung von links nach rechts
	float bx = p.x / 41.0; if (abs(bx) < 1.0 && p.y < 6.0 && p.y > -16.0) {
		float by = -12.4 + 13.2 * bx * bx; float steig = sqrt(1.0 + pow(26.4 * bx / 41.0, 2.0)); float d = (p.y - by) / steig; float halb = mix(1.75, 0.10, pow(abs(bx), 1.7));
		float bogen = deck(abs(d) - halb, g); float glanz = smoothstep(halb * 1.05, -halb, d); float weich = exp(-max(d - halb, 0.0) * 0.55) * step(0.0, d) * (1.0 - bx * bx);
		c += vec3(0.55, 0.60, 0.62) * (bogen * mix(0.10, 0.42, glanz) + weich * 0.030);
		float voll = -1.0 + 2.0 * kraft; float da = clamp((voll - bx) * 41.0 / punkt_(g) + 0.5, 0.0, 1.0) * step(0.004, kraft); c = mix(c, farbe * mix(0.75, 1.25, glanz), bogen * da); c += farbe * weich * da * 0.16;
		c += WEISS * bogen * step(0.004, kraft) * deck(abs((bx - voll) * 41.0) - 0.35, g);
	}
	// Tempo, Einheit, Zeichen fuer Zurueckladen
	if (p.y > -9.0 && p.y < 13.6) {
		zahl_(p - vec2(float(stellen(zahl)) * 7.2 + 0.2, 2.9), min(zahl, 999), 1, false, 14.4, Z_KURSIV, Z_KURSIV_H, 17.4, KURSIV, vec3(0.97, 0.99, 1.0), z, f); wort(p - vec2(24.4, 0.9), meilen ? W_MPH : W_KM_H, 3.9, 0.0, WEISS * 0.85, z, f);
		symbol(p - vec2(-29.8, 3.2), B_KREIS, 9.0, mix(GRUEN * 0.42, GRUEN * 1.35 + 0.05, rueck), z, f);
	}
	// unten: Uhr, Fahrstufe, Akku
	if (p.y < -11.0) {
		vec2 q = p - vec2(29.8, -19.4); vec3 af = prozent < 10 ? vec3(1.0, 0.03, 0.02) : (prozent < 20 ? vec3(1.0, 0.48, 0.01) : vec3(0.16, 0.92, 0.045));
		if (p.x < -14.0) { zahl_(p - vec2(-29.3, -19.0), minute / 60, 2, false, 4.15, Z_KURSIV, Z_KURSIV_H, 4.9, KURSIV, WEISS, z, f); zahl_(p - vec2(-18.6, -19.0), minute % 60, 2, false, 4.15, Z_KURSIV, Z_KURSIV_H, 4.9, KURSIV, WEISS, z, f); form = min(length(p - vec2(-28.0, -17.9)), length(p - vec2(-28.38, -20.2))) - 0.45; }
		else if (p.x < 16.0) { wort(p - vec2(0.0, -19.0), laedt ? W_LAEDT : (stufe == 0 ? W_ECO : (stufe == 1 ? W_SPORT : W_RACE)), 5.0, 0.5, (laedt ? GRUEN : farbe) * 1.05, z, f); }
		else {
			float zw = float(stellen(prozent)) * 1.31; vec3 pf = prozent < 20 ? af : WEISS; zahl_(p - vec2(28.6 + zw, -13.9), prozent, 1, false, 2.62, Z_KURSIV, Z_KURSIV_H, 3.1, KURSIV, pf, z, f); wort(p - vec2(28.9 + zw, -13.9), W_PROZENT, 2.8, 0.0, pf, z, f);
			form = min(abs(kasten(q, vec2(8.6, 2.75), 0.7)) - 0.24, kasten(q - vec2(-9.6, 0.0), vec2(0.62, 1.25), 0.25)); ff = WEISS * 0.9;      // Pol links wie am echten Geraet
			float fu = clamp((8.0 - q.x) / 16.0, 0.0, 1.0); float drin = deck(kasten(q, vec2(8.0, 2.15), 0.35), g); float gl = mix(0.62, 1.25, smoothstep(-2.2, 1.4, q.y)); c += af * gl * drin * clamp((akku - fu) * 16.0 / punkt_(g) + 0.5, 0.0, 1.0) + vec3(0.10) * drin * step(akku, fu) * gl;
			if (laedt) { symbol(q, B_BLITZ, 4.6, vec3(1.0), z, f); }
		}
	}
	c = mix(c, ff, deck(form, g)); c = mix(c, f, zeichen_lesen(z, g));
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float hoch = max(c.r, max(c.g, c.b)); float bunt = 1.0 - min(c.r, min(c.g, c.b)) / max(hoch, 0.001);
	vec3 l = c * an * mix(hell_tag * mix(1.0, 0.58, bunt), hell_nacht, night) * mix(0.55, 1.0, ndv);          // Farbe tags dunkler als Weiss, sonst bleicht sie im hellen Bild aus
	ALBEDO = vec3(0.004, 0.0045, 0.006); ROUGHNESS = 0.20; SPECULAR = 0.35; EMISSION = l * COLOR.r; AO = COLOR.r;
}
