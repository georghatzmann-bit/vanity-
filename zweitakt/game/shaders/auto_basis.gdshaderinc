// FAHRZEUGE: gemeinsame Stofftabelle. UV2.x = Materialnummer (siehe blender/autos_netz.py MAT), UV2.y = Lichtkanal, COLOR.r = Umgebungsschatten
// daten.x Farbe 0..23 · daten.y Kennzeichen 0..89 · daten.z Lichtbits · daten.w Zufall 0..1 (Schmutz, getoente Scheiben)
// Lichtbits: 1 Licht · 2 Bremse · 4 Blinker links · 8 Blinker rechts · 16 Rueckwaerts · 32 Blaulicht · 64 Anzeige/Rundumleuchte · 128 Blitz · 256 Motor an (Tagfahrlicht)
global uniform float wetness;
global uniform float night;
varying flat vec4 dat;
varying flat int bits;
varying vec3 ort;
varying vec3 wn;

const vec4 STOFF[36] = {
	vec4(0.5, 0.5, 0.5, 0.36), vec4(0.007, 0.007, 0.008, 0.16), vec4(0.022, 0.023, 0.025, 0.58), vec4(0.009, 0.009, 0.0095, 0.86), vec4(0.82, 0.83, 0.85, 0.09), vec4(0.56, 0.57, 0.59, 0.24),
	vec4(0.035, 0.035, 0.038, 0.28), vec4(0.36, 0.35, 0.34, 0.30), vec4(0.040, 0.042, 0.048, 0.92), vec4(0.030, 0.031, 0.034, 0.62), vec4(0.010, 0.010, 0.010, 0.95), vec4(0.16, 0.16, 0.17, 0.24),
	vec4(0.86, 0.88, 0.92, 0.28), vec4(0.80, 0.84, 0.88, 0.07), vec4(0.40, 0.010, 0.008, 0.18), vec4(0.52, 0.012, 0.010, 0.18), vec4(0.80, 0.26, 0.02, 0.18), vec4(0.84, 0.85, 0.87, 0.16),
	vec4(0.80, 0.80, 0.80, 0.42), vec4(0.70, 0.72, 0.74, 0.34), vec4(0.004, 0.004, 0.004, 0.95), vec4(0.50, 0.02, 0.02, 0.12), vec4(0.015, 0.05, 0.55, 0.10), vec4(0.70, 0.70, 0.70, 0.55),
	vec4(0.58, 0.36, 0.27, 0.55), vec4(0.10, 0.12, 0.18, 0.88), vec4(0.010, 0.012, 0.014, 0.05), vec4(0.52, 0.53, 0.54, 0.38), vec4(0.40, 0.018, 0.014, 0.38), vec4(0.66, 0.65, 0.61, 0.34),
	vec4(0.20, 0.085, 0.04, 0.92), vec4(0.80, 0.82, 0.85, 0.06), vec4(0.02, 0.02, 0.02, 0.35), vec4(0.76, 0.50, 0.03, 0.36), vec4(0.56, 0.43, 0.18, 0.96), vec4(0.05, 0.03, 0.02, 0.75)};
const vec2 METALL[36] = {      // Metall, Klarlack
	vec2(0.0, 1.0), vec2(0.0, 0.6), vec2(0.0), vec2(0.0), vec2(1.0, 0.0), vec2(0.9, 0.5), vec2(0.6, 0.5), vec2(1.0, 0.0), vec2(0.0), vec2(0.0), vec2(0.0), vec2(0.9, 0.0),
	vec2(0.0), vec2(0.3, 0.8), vec2(0.0, 0.8), vec2(0.0, 0.8), vec2(0.0, 0.8), vec2(0.2, 0.8), vec2(0.0), vec2(0.15, 0.8), vec2(0.0), vec2(0.4, 0.8), vec2(0.0, 1.0), vec2(0.0, 0.2),
	vec2(0.0), vec2(0.0), vec2(0.0, 1.0), vec2(0.9, 0.0), vec2(0.0, 0.5), vec2(0.0, 0.8), vec2(0.4, 0.0), vec2(0.0), vec2(0.0, 0.5), vec2(0.0, 0.5), vec2(0.0), vec2(0.0)};
// Lackfarben (linear), w = Metallic-Anteil
const vec4 LACK[24] = {
	vec4(0.61, 0.615, 0.61, 0.0), vec4(0.008, 0.008, 0.009, 0.25), vec4(0.060, 0.064, 0.070, 0.8), vec4(0.42, 0.43, 0.44, 0.9), vec4(0.17, 0.18, 0.19, 0.9), vec4(0.018, 0.050, 0.160, 0.7),
	vec4(0.35, 0.010, 0.009, 0.1), vec4(0.008, 0.018, 0.055, 0.6), vec4(0.60, 0.605, 0.59, 0.35), vec4(0.030, 0.055, 0.040, 0.5), vec4(0.34, 0.29, 0.21, 0.6), vec4(0.55, 0.115, 0.010, 0.3),
	vec4(0.10, 0.22, 0.36, 0.4), vec4(0.012, 0.085, 0.095, 0.5), vec4(0.110, 0.008, 0.014, 0.5), vec4(0.60, 0.42, 0.03, 0.0), vec4(0.36, 0.52, 0.50, 0.0), vec4(0.68, 0.64, 0.50, 0.0),
	vec4(0.36, 0.375, 0.395, 0.75), vec4(0.50, 0.030, 0.022, 0.0), vec4(0.040, 0.130, 0.040, 0.0), vec4(0.045, 0.130, 0.300, 0.0), vec4(0.22, 0.36, 0.24, 0.0), vec4(0.78, 0.76, 0.70, 0.0)};

vec3 a_h3(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yzz) * q.zyx); }
float a_h1(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float a_rausch(vec3 p) { vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(mix(a_h1(i), a_h1(i + vec3(1, 0, 0)), f.x), mix(a_h1(i + vec3(0, 1, 0)), a_h1(i + vec3(1, 1, 0)), f.x), f.y), mix(mix(a_h1(i + vec3(0, 0, 1)), a_h1(i + vec3(1, 0, 1)), f.x), mix(a_h1(i + vec3(0, 1, 1)), a_h1(i + vec3(1, 1, 1)), f.x), f.y), f.z); }
bool an(int b) { return (bits & b) != 0; }
float blinkt(float t) { return smoothstep(0.02, 0.10, fract(t * 1.45)) * (1.0 - smoothstep(0.50, 0.60, fract(t * 1.45))); }
// Doppelblitz wie bei echten Balken, links und rechts im Wechsel
float blau_blitz(float t, float seite) { float f = fract(t * 2.05 + seite * 0.5); return step(f, 0.07) + step(0.13, f) * step(f, 0.20) + step(0.26, f) * step(f, 0.31); }
// Leuchtstaerke je Stoff und Kanal
vec3 leuchten(int m, int k, vec3 a, float t) {
	float e = 0.0; vec3 c = a; bool licht = an(1);
	if (m == 12) { e = licht ? 2.2 : (an(256) ? 5.0 : 0.0); c = vec3(0.86, 0.93, 1.0); }
	else if (m == 13) { if (k == 11) { e = an(128) ? 60.0 : 0.0; c = vec3(1.0, 0.12, 0.05); } else { e = licht ? 16.0 : 0.0; c = vec3(1.0, 0.93, 0.80); } }
	else if (m == 14) { e = licht ? 0.9 : 0.0; c = vec3(1.0, 0.03, 0.015); }
	else if (m == 15) { e = an(2) ? 7.0 : (licht ? 1.1 : 0.0); c = vec3(1.0, 0.03, 0.015); }
	else if (m == 16) { c = vec3(1.0, 0.36, 0.02); if (k == 10) e = an(64) ? 9.0 * pow(max(0.0, sin(t * 7.0)), 6.0) : 0.0; else if (k == 1 || (k == 0 && ort.x < 0.0)) e = an(4) ? 8.0 * blinkt(t) : 0.0; else e = an(8) ? 8.0 * blinkt(t) : 0.0; }
	else if (m == 17) { e = an(16) ? 4.0 : 0.0; c = vec3(1.0); }
	else if (m == 22) { e = an(32) ? 34.0 * blau_blitz(t, k == 4 ? 0.0 : 1.0) : 0.0; c = vec3(0.03, 0.12, 1.0); }
	return c * e;
}
