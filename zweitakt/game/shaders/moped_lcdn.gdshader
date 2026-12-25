shader_type spatial;
// LCD der Ninja: heller Grund mit fester Beschriftung aus tex/tacho_ninja.png (blender/moped_ninja_tex.py), darueber die lebenden Werte als dunkle Segmente. UV = ganzes Glas, gerechnet wird in Bildpunkten (1024 x 472).
// Oben das Drehzahlband bis 12 000 (24 Balken, werden zum roten Bereich hin hoeher und blinken am Begrenzer), links der Tank, gross das Tempo, rechts Kilometer und Uhr. Werte setzt tacho_moped.gd nur bei Aenderung.
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
global uniform float night;
uniform sampler2D grund : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int zahl = 0;                              // Tempo
uniform bool meilen = false;
uniform float drehzahl = 0.0;                      // 0..1 = 0..12000
uniform float rot_ab = 0.917;                      // hier beginnt der Begrenzer
uniform float blitz = 0.0;
uniform int odo = 3180;
uniform int minute = 994;
uniform float tank = 0.8;
uniform float an = 1.0;                            // Zuendung an
uniform float licht = 0.0;                         // Licht an: Hinterleuchtung

const int SEG[10] = int[](0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F);
// Abstand (innen negativ) zu einem Balken mit spitzen Enden: Mitte m, halbe Laenge h, halbe Dicke k
float balken(vec2 q, vec2 m, float h, float k, bool hoch) { q = abs(q - m); if (hoch) { q = q.yx; } return max(q.y - k, q.x + q.y * 0.9 - h + k * 0.35); }
// Ziffer im Kasten ab o: b breit, l hoch, t dick, leicht schraeg wie im Grundbild
float ziffer(vec2 p, vec2 o, float b, float l, float t, int z) {
	vec2 q = p - o; q.x += q.y * 0.12 - l * 0.06; if (q.x < -t || q.x > b + t || q.y < -t || q.y > l + t) { return 9.0; }
	int m = SEG[clamp(z, 0, 9)]; float k = t * 0.5, d = 9.0, h = b * 0.5, v = l * 0.25;
	if ((m & 1) != 0) { d = min(d, balken(q, vec2(h, 0.0), h, k, false)); } if ((m & 64) != 0) { d = min(d, balken(q, vec2(h, l * 0.5), h, k, false)); } if ((m & 8) != 0) { d = min(d, balken(q, vec2(h, l), h, k, false)); }
	if ((m & 32) != 0) { d = min(d, balken(q, vec2(0.0, v), v, k, true)); } if ((m & 2) != 0) { d = min(d, balken(q, vec2(b, v), v, k, true)); } if ((m & 16) != 0) { d = min(d, balken(q, vec2(0.0, l - v), v, k, true)); } if ((m & 4) != 0) { d = min(d, balken(q, vec2(b, l - v), v, k, true)); }
	return d;
}
// x = leuchtet, y = Geisterbild der Balken
vec2 werte(vec2 p) {
	float d = 9.0, g = 9.0;
	if (p.y < 136.0) {                                                      // Drehzahl: je Balken 500 Umdrehungen
		float x = (p.x - 81.0) / 37.0; float i = floor(x); if (x > 0.0 && i < 24.0) {
			float h = mix(30.0, 74.0, smoothstep(4.0, 21.0, i)); float s = max(abs(p.x - 81.0 - (i + 0.5) * 37.0) - 15.0, abs(p.y - 132.0 + h * 0.5) - h * 0.5); g = s;
			if (i < drehzahl * 24.0 && (blitz < 0.5 || i < 16.0)) { d = s; }
		}
	} else if (p.x < 210.0) {                                               // Tank: sechs schraege Felder, oben voll
		for (int i = 0; i < 6; i++) { float f = float(i) / 6.0; vec2 q = p - vec2(74.0 + f * 108.0, 196.0 + f * 236.0); q.x -= q.y * 15.0 / 32.0; if (1.0 - f <= tank + 0.09) { d = min(d, max(abs(q.x - 12.0) - 12.0, abs(q.y - 16.0) - 16.0)); } }
	}
	if (p.x < 590.0 && p.x > 190.0 && p.y > 175.0) {
		int n = min(zahl, 999); d = min(d, ziffer(p, vec2(438.0, 196.0), 74.0, 190.0, 26.0, n % 10));
		if (n > 9) { d = min(d, ziffer(p, vec2(332.0, 196.0), 74.0, 190.0, 26.0, n / 10 % 10)); } if (n > 99) { d = min(d, ziffer(p, vec2(226.0, 196.0), 74.0, 190.0, 26.0, n / 100)); }
	} else if (p.x > 720.0 && p.x < 965.0) {
		if (p.y > 240.0 && p.y < 286.0) { int r = odo; for (int i = 5; i >= 0; i--) { d = min(d, ziffer(p, vec2(738.0 + float(i) * 36.0, 252.0), 20.0, 28.0, 6.0, r % 10)); r /= 10; if (r == 0) { break; } } }
		else if (p.y > 286.0 && p.y < 328.0) {
			ivec4 u = ivec4(minute / 600 % 10, minute / 60 % 10, minute % 60 / 10, minute % 10); for (int i = 0; i < 4; i++) { d = min(d, ziffer(p, vec2(738.0 + float(i) * 36.0 + (i > 1 ? 12.0 : 0.0), 292.0), 20.0, 28.0, 6.0, u[i])); }
			d = min(d, min(length(p - vec2(812.0, 300.0)), length(p - vec2(810.0, 313.0))) - 2.6);
		}
	}
	return vec2(d, g);
}
void fragment() {
	vec2 p = UV * vec2(1024.0, 472.0); float px = max(length(vec2(dFdx(p.x), dFdy(p.x))), length(vec2(dFdx(p.y), dFdy(p.y)))) * 0.6 + 0.001; float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 gr = texture(grund, UV).rgb; if (meilen && p.x > 462.0 && p.x < 560.0 && p.y > 400.0 && p.y < 446.0) { gr = texture(grund, vec2(0.60, UV.y)).rgb; }
	vec2 w = werte(p); float sch = smoothstep(px, -px, werte(p - vec2(5.0, 6.0)).x) * an; gr *= 1.0 - 0.09 * smoothstep(px, -px, w.y) - 0.14 * sch;
	float d = smoothstep(px, -px, w.x) * an; vec3 a = mix(gr, vec3(0.018, 0.021, 0.026), d * 0.96) * mix(0.72, 1.0, ndv);
	float hell = licht * an * mix(0.10, 0.75, night);                          // Hinterleuchtung kuehl weiss, die Segmente sperren das Licht
	ALBEDO = a * mix(0.55, 1.0, COLOR.r) * (1.0 - 0.45 * hell); EMISSION = gr * vec3(0.72, 0.86, 1.10) * (1.0 - d * 0.965) * hell * COLOR.r; ROUGHNESS = 0.13; SPECULAR = 0.25; AO = COLOR.r;
}
