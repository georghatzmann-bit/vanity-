shader_type spatial;
// Farbdisplay der Yamaha: schwarzer Grund mit fester Beschriftung aus tex/tacho_r125.png (blender/moped_r125_tex.py tacho()), darueber die lebenden Werte. UV = ganzes Glas, gerechnet wird in Bildpunkten (1024 x 532, y nach oben).
// Bogen bis 13 000 fuellt sich mit der Drehzahl (blinkt am Begrenzer), gross das Tempo, daneben der Gang, rechts der Tank, oben die Uhr, unten der Kilometerstand. Werte setzt tacho_moped.gd nur bei Aenderung.
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/tacho_zeichen.gdshaderinc"
global uniform float night;
uniform sampler2D grund : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int zahl = 0;                              // Tempo
uniform bool meilen = false;
uniform float drehzahl = 0.0;                      // in 1000 U/min, 0..13
uniform float blitz = 0.0;
uniform int gang = 0;                              // 0 = Leerlauf
uniform int odo = 860;
uniform int minute = 994;
uniform float tank = 0.8;
uniform bool regelt = false;                       // Hinterrad rutscht: TCS blinkt
uniform float an = 1.0;                            // Zuendung an
uniform float hell_tag = 1.45;
uniform float hell_nacht = 0.62;

// Striche des Bogens: Ort (Bild, y nach unten) und Richtung der Skala, aus BOGEN in moped_r125_tex.py
const vec4 B[14] = vec4[](vec4(66.0, 338.0, 0.514, -0.857), vec4(80.0, 316.0, 0.551, -0.834), vec4(98.0, 290.0, 0.613, -0.790), vec4(119.0, 266.0, 0.687, -0.727), vec4(147.0, 239.0, 0.745, -0.667), vec4(181.0, 211.0, 0.815, -0.579), vec4(226.0, 184.0, 0.886, -0.463),
	vec4(284.0, 158.0, 0.946, -0.325), vec4(376.0, 135.0, 0.985, -0.172), vec4(474.0, 122.0, 0.996, -0.089), vec4(580.0, 115.0, 0.999, -0.040), vec4(682.0, 112.0, 1.0, 0.0), vec4(738.0, 112.0, 1.0, 0.0), vec4(790.0, 112.0, 1.0, 0.0));
// Stelle auf der Skala (x) und Tiefe unter der weissen Linie (y)
vec2 skala(vec2 q) {
	float a = dot(q - B[0].xy, B[0].zw); if (a < 0.0) { return vec2(-1.0, 0.0); }
	for (int i = 0; i < 13; i++) { float b = dot(q - B[i + 1].xy, B[i + 1].zw); if (b < 0.0) { vec2 t = normalize(B[i + 1].xy - B[i].xy); return vec2(float(i) + a / (a - b), dot(q - B[i].xy, vec2(-t.y, t.x))); } a = b; }
	return vec2(13.5, 0.0);
}
void fragment() {
	vec2 q = UV * vec2(1024.0, 532.0); vec2 p = vec2(q.x, 532.0 - q.y); vec4 g = vec4(dFdx(p), dFdy(p)); const vec3 WEISS = vec3(0.86, 0.90, 0.95); const vec3 ROT = vec3(1.0, 0.030, 0.022);
	vec3 gr = texture(grund, UV).rgb; float hell = dot(gr, vec3(0.3333)); float feld = smoothstep(0.005, 0.014, hell); vec3 c = gr; vec3 z = vec3(0.0), f = vec3(0.0); float form = 9.0;
	if (q.x > 60.0 && q.x < 800.0 && q.y > 110.0 && q.y < 366.0) {              // Drehzahl
		vec2 s = skala(q); if (s.y > 5.0 && s.y < 50.0 && s.x >= 0.0) { float da = feld * clamp((drehzahl - s.x) * 60.0 / punkt_(g) + 0.5, 0.0, 1.0) * step(blitz, 0.5); vec3 bf = s.x > 11.0 ? ROT : mix(vec3(0.03, 0.42, 0.95), vec3(0.62, 0.86, 1.0), smoothstep(3.0, 10.5, s.x)); c = mix(c, bf * mix(1.15, 0.62, clamp((s.y - 7.0) / 38.0, 0.0, 1.0)), da); }
	}
	if (q.x > 874.0 && q.x < 914.0 && q.y > 198.0 && q.y < 450.0) {              // Tank: acht Felder, das letzte wird gelb
		float n = float(7 - clamp(int((q.y - 200.0) / 31.5), 0, 7)); if (n < tank * 8.0 - 0.04) { c = mix(c, tank < 0.16 ? vec3(1.0, 0.46, 0.01) : WEISS * 0.9, feld); }
	}
	if (q.y > 344.0 && q.y < 372.0 && q.x > 728.0 && q.x < 792.0 && regelt) { c = mix(c, vec3(1.0, 0.46, 0.01) * hell * 1.4, feld); }
	if (q.y > 206.0 && q.y < 380.0 && q.x > 220.0 && q.x < 800.0) {
		if (q.x < 545.0) { zahl_(p - vec2(541.0, 232.0), min(zahl, 999), 1, false, 104.0, Z_BLATT, Z_BLATT_H, 122.0, 0.0, vec3(0.97, 0.99, 1.0), z, f); }
		else if (q.x < 660.0) { if (meilen && q.y > 300.0) { c *= 0.0; wort(p - vec2(560.0, 202.0), W_MPH, 30.0, 0.0, WEISS, z, f); } }
		else if (q.y < 338.0) {
			if (gang == 0) { wort(p - vec2(738.0, 268.0), W_N, 62.0, 0.5, vec3(0.05, 0.86, 0.14), z, f); } else { ziffer(p - vec2(738.0, 268.0), min(gang, 9), Z_BLATT, Z_BLATT_H, 66.0, WEISS, z, f); }
			form = abs(kasten(p - vec2(738.0, 268.0), vec2(38.0, 48.0), 10.0)) - 1.6;
		}
	}
	if (q.y > 20.0 && q.y < 62.0 && q.x > 696.0) {                                // Uhr
		zahl_(p - vec2(742.0, 492.0), minute / 60, 1, false, 19.0, Z_BLATT, Z_BLATT_H, 24.0, 0.0, WEISS, z, f); zahl_(p - vec2(792.0, 492.0), minute % 60, 2, false, 19.0, Z_BLATT, Z_BLATT_H, 24.0, 0.0, WEISS, z, f); form = min(length(p - vec2(748.0, 497.0)), length(p - vec2(748.0, 486.0))) - 2.2;
	}
	if (q.y > 416.0 && q.y < 464.0) {                                              // Kilometerstand
		zahl_(p - vec2(404.0, 92.0), odo, 1, false, 22.0, Z_BLATT, Z_BLATT_H, 28.0, 0.0, WEISS, z, f); if (meilen && q.x > 410.0 && q.x < 480.0) { c *= 0.0; wort(p - vec2(420.0, 92.0), W_MI, 24.0, 0.0, WEISS, z, f); }
	}
	c = mix(c, WEISS * 0.55, deck(form, g)); c = mix(c, f, zeichen_lesen(z, g));
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float hoch = max(c.r, max(c.g, c.b)); float bunt = 1.0 - min(c.r, min(c.g, c.b)) / max(hoch, 0.001);
	vec3 l = c * an * mix(hell_tag * mix(1.0, 0.62, bunt), hell_nacht, night) * mix(0.55, 1.0, ndv);
	ALBEDO = vec3(0.004, 0.0045, 0.006); ROUGHNESS = 0.20; SPECULAR = 0.35; EMISSION = l * COLOR.r; AO = COLOR.r;
}
