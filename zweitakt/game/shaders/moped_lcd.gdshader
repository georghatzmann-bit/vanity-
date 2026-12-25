shader_type spatial;
// LCD der Beta: schwarze Segmente auf graugruenem Grund, nachts blau hinterleuchtet, rechts das Feld mit den Kontrollleuchten. Fenster 84 x 40 mm, alles in mm.
// Tagsueber lebt es vom Umgebungslicht (keine leuchtende Schrift), die Segmente werfen einen kleinen Schatten auf den Spiegel dahinter. Werte setzt tacho_moped.gd nur bei Aenderung.
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/tacho_zeichen.gdshaderinc"
global uniform float night;
uniform int zahl = 0;                              // Tempo
uniform bool meilen = false;
uniform float drehzahl = 0.0;                      // 0..1 = 0..12000
uniform int gang = 0;                              // 0 = N
uniform int odo = 2310;
uniform int trip = 124;                            // Kilometer mal 10
uniform int minute = 994;
uniform float an = 1.0;                            // Zuendung an
uniform float licht = 0.0;                         // Licht an: Hinterleuchtung
uniform float blink_l = 0.0;
uniform float blink_r = 0.0;
uniform float fern = 0.0;
uniform float leer = 0.0;                          // N
uniform float oel = 0.0;
uniform float rot_ab = 0.86;                       // ab hier blinkt das Band beim Ueberdrehen
uniform float blitz = 0.0;

// Sieben Segmente: merkt sich Zelle (Ort in Zellbreiten, Groesse) und Bitmuster, gerechnet wird am Ende ein Mal
const int SEG[11] = int[](0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F, 0x00);
void segzahl(vec2 p, int n, int wieviel, int mind, float s, float ab, inout vec3 z, inout int m) { float x = p.x - p.y * 0.12; int i = int(floor(-x / ab)); if (x > 0.0 || i >= wieviel || abs(p.y) > s * 1.02) { return; } int t = n; for (int j = 0; j < i; j++) { t /= 10; } z = vec3((x + (float(i) + 0.5) * ab) / s, p.y / s, s); m = t == 0 && i >= mind ? 0 : SEG[t % 10]; }
float strich(vec2 p, vec2 a, vec2 b) { vec2 q = p - a, d = b - a; float t = clamp(dot(q, d) / dot(d, d), 0.0, 1.0); vec2 e = abs(q - d * t); return max(e.x, e.y) * 0.5 + (e.x + e.y) * 0.5 - 0.092; }
// x = leuchtende Segmente, y = alle (Geisterbild)
vec2 seg_(vec2 p, int m) { const vec2 A[7] = vec2[](vec2(-0.288, 0.8), vec2(0.40, 0.688), vec2(0.40, -0.112), vec2(-0.288, -0.8), vec2(-0.40, -0.112), vec2(-0.40, 0.688), vec2(-0.288, 0.0)); const vec2 B[7] = vec2[](vec2(0.288, 0.8), vec2(0.40, 0.112), vec2(0.40, -0.688), vec2(0.288, -0.8), vec2(-0.40, -0.688), vec2(-0.40, 0.112), vec2(0.288, 0.0)); vec2 d = vec2(9.0); for (int i = 0; i < 7; i++) { float s = strich(p, A[i], B[i]); d.y = min(d.y, s); if (((m >> i) & 1) != 0) { d.x = min(d.x, s); } } return d; }
// Alles, was im LCD schwarz werden kann: x = an, y = Geisterbild
vec2 schrift(vec2 p, vec4 g) {
	vec3 z = vec3(0.0), f, s = vec3(9.0, 9.0, 0.0); int m = 0; float d = 9.0; float geist = 9.0; const vec3 EINS = vec3(1.0); vec4 le = meilen ? W_MI_G : W_KM_G;
	if (p.y < -11.0) {                                                      // unten: Gesamt- und Tageskilometer
		d = max(abs(p.y + 11.6) - 0.13, abs(p.x + 8.5) - 30.6);
		if (p.x < -9.0) { wort(p - vec2(-39.0, -15.6), W_ODO_G, 1.9, 0.0, EINS, z, f); segzahl(p - vec2(-16.4, -15.6), odo, 5, 1, 2.6, 3.05, s, m); wort(p - vec2(-15.4, -16.6), le, 1.6, 0.0, EINS, z, f); }
		else { wort(p - vec2(-7.2, -15.6), W_TRIP_G, 1.9, 0.0, EINS, z, f); segzahl(p - vec2(14.0, -15.6), trip / 10, 3, 1, 2.6, 3.05, s, m); segzahl(p - vec2(17.9, -15.6), trip % 10, 1, 1, 2.6, 3.05, s, m); d = min(d, length(p - vec2(14.35, -17.8)) - 0.32); wort(p - vec2(18.7, -16.6), le, 1.6, 0.0, EINS, z, f); }
	} else if (p.x > 7.4) {                                                 // rechts: Uhr, Gang
		if (p.y > 11.6) { segzahl(p - vec2(14.4, 15.3), minute / 60, 2, 1, 2.25, 2.7, s, m); segzahl(p - vec2(21.4, 15.3), minute % 60, 2, 2, 2.25, 2.7, s, m); d = min(length(p - vec2(15.35, 16.3)), length(p - vec2(15.1, 14.3))) - 0.32; }
		else { d = abs(kasten(p - vec2(15.0, 1.6), vec2(6.8, 8.6), 1.4)) - 0.22; if (gang == 0) { wort(p - vec2(15.0, 1.6), W_N, 10.6, 0.5, EINS, z, f); } else { vec2 q = (p - vec2(15.0, 1.6)) / 6.6; q.x -= q.y * 0.12; s = vec3(q, 6.6); m = SEG[clamp(gang, 0, 9)]; } }
	} else if (p.y > 9.6) {                                                 // Drehzahlband: 30 Felder, rechts hoeher
		float x = (p.x + 39.0) / 46.0; if (x > 0.0 && x < 1.0) {
			float n = floor(x * 30.0); float hoch = mix(2.0, 4.3, smoothstep(0.0, 0.7, x)); float b = max(abs((fract(x * 30.0) - 0.5) * 46.0 / 30.0) - 0.56, abs(p.y - 13.2 - hoch * 0.5) - hoch * 0.5); geist = b; if ((n + 0.5) / 30.0 < drehzahl && (blitz < 0.5 || n / 30.0 < rot_ab - 0.12)) { d = b; }
			float zz = clamp(round(x * 6.0), 1.0, 5.0); zahl_(p - vec2(-39.0 + zz * 46.0 / 6.0 + (zz > 4.5 ? 1.5 : 0.75), 11.7), int(zz) * 2, 1, false, 1.5, Z_BLATT, Z_BLATT_H, 1.75, 0.0, EINS, z, f);
		}
	} else { segzahl(p - vec2(-3.6, -0.8), min(zahl, 999), 3, 1, 10.2, 11.8, s, m); wort(p - vec2(-2.1, -8.4), meilen ? W_MPH_G : W_KMH_G, 2.6, 0.0, EINS, z, f); }
	if (s.z > 0.0) { vec2 e = seg_(s.xy, m) * s.z; d = min(d, e.x); geist = min(geist, e.y); }
	return vec2(max(deck(d, g), zeichen_lesen(z, g)), deck(geist, g));
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(84.0, -40.0); vec4 g = vec4(dFdx(p), dFdy(p)); float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); vec3 a; vec3 e = vec3(0.0); float rauh = 0.15;
	if (p.x < 23.8) {
		vec2 sch = schrift(p, g); float d = sch.x * an; float geist = sch.y; float schatten = schrift(p - vec2(0.30, -0.42), g * 1.6).x * an;
		float rand = smoothstep(1.6, 0.0, min(min(p.x + 42.0, 23.8 - p.x), min(p.y + 20.0, 20.0 - p.y)));
		vec3 grund = vec3(0.300, 0.345, 0.255) * mix(1.0, 0.55, rand) * (1.0 - 0.045 * geist) * (1.0 - 0.22 * schatten);
		a = mix(grund, vec3(0.012, 0.014, 0.016), d * 0.96) * mix(0.75, 1.0, ndv);
		// Hinterleuchtung: Licht kommt von der Seite, die Segmente sperren es
		float blau = licht * an * mix(0.10, 1.0, night); vec3 bl = mix(vec3(0.030, 0.270, 0.95), vec3(0.110, 0.56, 1.0), 0.5 + 0.5 * cos((p.x + 9.0) * 0.055)) * (0.80 + 0.20 * cos(p.y * 0.09)) * (1.0 - 0.5 * rand);
		e = bl * blau * 0.85 * (1.0 - d * 0.965) * (1.0 - 0.06 * geist); a *= 1.0 - 0.55 * blau;
	} else {
		// Kontrollfelder: dunkle Kappen mit Zeichen, leuchten farbig
		a = vec3(0.0055); rauh = 0.22; const vec3 GRUEN = vec3(0.04, 1.0, 0.10); bool links = p.x < 33.0; vec2 m = vec2(links ? 28.7 : 37.3, 14.2); vec2 b = vec2(3.7, 3.5); vec3 fa = GRUEN; float ein = links ? blink_l : blink_r; vec3 z = vec3(0.0), f;
		if (p.y > 9.9) { symbol(links ? p - m : m - p, B_PFEIL, 4.6, fa, z, f); } else if (p.y > 0.6) { m.y = 5.6; if (links) { fa = vec3(0.03, 0.20, 1.0); ein = fern; symbol(p - m, B_LICHT, 4.8, fa, z, f); } else { ein = leer; wort(p - m, W_N, 3.9, 0.5, fa, z, f); } }
		else { m = vec2(33.0, -8.2); b = vec2(8.0, 7.6); fa = vec3(1.0, 0.045, 0.025); ein = oel; symbol(p - m, B_OEL, 9.6, fa, z, f); }
		ein *= an; float l = zeichen_lesen(z, g); float ka = deck(kasten(p - m, b, 0.8), g); float tief = 1.0 - smoothstep(0.0, 1.0, length((p - m) / b) * 0.75); a = mix(a, mix(vec3(0.012, 0.012, 0.013), vec3(0.055) + fa * 0.030, l), ka); e = fa * ein * ka * (l * 2.6 + tief * 0.16);
		e *= mix(1.5, 0.75, night);
	}
	a = mix(a, vec3(0.004), deck(abs(p.x - 23.8) - 0.45, g));
	ALBEDO = a * mix(0.55, 1.0, COLOR.r); ROUGHNESS = rauh; SPECULAR = 0.22; EMISSION = e * COLOR.r; AO = COLOR.r;
}
