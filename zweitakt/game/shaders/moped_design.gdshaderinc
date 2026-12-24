// Lackdesigns fuer JEDES Moped: Projektion von der Seite im Modellraum, keine eigenen UVs noetig. Regie: scripts/bike/bike_anbau.gd
// Einbau im Lack-Shader: #include, dsg_vertex(VERTEX, NORMAL) im Vertex-Teil, DSG_FRAGMENT als letzte Zeile im Fragment-Teil.
// dsg_art: 0 ohne, 1 Maske, 2 Doppelstreifen, 3 Karo, 4 Tarnflecken, 5 Rost, 6 Neon, 7 Carbon, 8 Flammen
#include "res://shaders/teile_carbon.gdshaderinc"
uniform int dsg_art = 0;
uniform sampler2D dsg_maske : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;      // Abstandsfelder +-16 mm auf 1300 x 650 mm
uniform sampler2D dsg_rost : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform sampler2D dsg_glyphen : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_black;
uniform vec3 dsg_f1 : source_color = vec3(0.92);
uniform vec3 dsg_f2 : source_color = vec3(0.05);
uniform vec2 dsg_glanz = vec2(0.42, 0.42);              // Rauheit der beiden Farben
uniform vec4 dsg_kasten = vec4(0.0, 500.0, 1.0, 120.0);  // Mitte vorwaerts/hoch (mm), Massstab, halbe Breite
uniform float dsg_rolle = 0.35;                          // Weiterlaufen ueber die Oberseite
uniform vec4 dsg_spiegel = vec4(0.0);                    // Schriftfeld (Mitte vorwaerts, Mitte hoch, halbe Breite, halbe Hoehe): links gespiegelt
uniform vec4 dsg_nummer = vec4(0.0);                     // Startnummernfeld: Mitte vorwaerts/hoch (mm, Modell), Radius, an
uniform vec4 dsg_ziffern = vec4(-1.0);                   // Glyphen-Nummern
uniform vec4 dsg_ziffern_x = vec4(0.0);                  // Mitten in Versalhoehen
uniform vec3 dsg_nr_feld : source_color = vec3(0.93, 0.92, 0.88);
uniform vec3 dsg_nr_farbe : source_color = vec3(0.03);
instance uniform vec4 dsg_lage = vec4(0.0, 0.0, 1.0, 0.0);   // Ruhelage des Netzes im Modell: y, z (m), cos, sin um X
varying vec3 dsg_p;                                       // mm: rechts, hoch, vorwaerts
varying vec3 dsg_n;

// Muss ein Makro sein: Varyings duerfen nur direkt in vertex() gesetzt werden, nicht in eigenen Funktionen
#define dsg_vertex(v, n) dsg_p = vec3((v).x, dsg_lage.z * (v).y - dsg_lage.w * (v).z + dsg_lage.x, -(dsg_lage.w * (v).y + dsg_lage.z * (v).z + dsg_lage.y)) * 1000.0; dsg_n = vec3((n).x, dsg_lage.z * (n).y - dsg_lage.w * (n).z, -(dsg_lage.w * (n).y + dsg_lage.z * (n).z))

struct Dsg { vec3 farbe; float deck; float rauh; float metall; float klar; vec3 glut; vec2 rel; float nr; };

float dsg_kante(float v, float px) { return clamp((v - 0.5) * 32.0 / px + 0.5, 0.0, 1.0); }
vec4 dsg_lesen(vec2 hs) { return texture(dsg_maske, vec2(hs.x / 1300.0 + 0.5, 0.5 - hs.y / 650.0)); }
vec4 dsg_drei(sampler2D t, vec3 p, vec3 g, float m) { return texture(t, p.zy * m) * g.x + texture(t, p.zx * m + 0.37) * g.y + texture(t, p.xy * m + 0.71) * g.z; }

Dsg dsg_malen(vec2 uv, vec4 col, vec3 lack) {
	Dsg g; g.farbe = lack; g.deck = 0.0; g.rauh = 0.42; g.metall = 0.0; g.klar = 1.0; g.glut = vec3(0.0); g.rel = vec2(0.0); g.nr = 0.0;
	vec3 n = normalize(dsg_n); vec3 b = pow(abs(n), vec3(5.0)); b /= b.x + b.y + b.z;
	float ax = abs(dsg_p.x);
	float roll = max(0.0, dsg_kasten.w - ax) * dsg_kasten.z;
	vec2 hs = (dsg_p.zy - dsg_kasten.xy) * dsg_kasten.z;
	vec2 l = hs + vec2(0.0, roll * dsg_rolle);
	if (dsg_p.x < 0.0 && all(lessThan(abs(l - dsg_spiegel.xy), dsg_spiegel.zw))) { l.x = 2.0 * dsg_spiegel.x - l.x; }
	vec2 fw = fwidth(hs) + vec2(0.0, fwidth(roll) * dsg_rolle);
	float px = clamp(max(fw.x, fw.y), 0.08, 24.0);
	vec2 lk = clamp(l, vec2(-648.0, -323.0), vec2(648.0, 323.0));
	if (dsg_art == 1 || dsg_art == 8) {
		vec4 m = dsg_lesen(lk); float r = dsg_kante(m.r, px), q = dsg_kante(m.g, px), o = dsg_kante(m.b, px);
		if (dsg_art == 8) {
			vec3 innen = mix(dsg_f2, dsg_f1, smoothstep(0.05, 0.85, m.a));
			g.farbe = mix(vec3(0.012), mix(mix(dsg_f1, vec3(1.0), 0.25), innen, q), clamp(max(r, q), 0.0, 1.0)); g.deck = max(max(r, q), o);
		} else { g.farbe = mix(mix(vec3(0.02), dsg_f1, r), dsg_f2, q); g.deck = max(max(r, q), o); }
		g.rauh = mix(dsg_glanz.x, dsg_glanz.y, q);
	} else if (dsg_art == 2) {
		float x = ax * dsg_kasten.z; float p2 = clamp(fwidth(x), 0.08, 24.0); float vorn = smoothstep(0.12, 0.30, max(abs(n.y), abs(n.z)));
		float r = clamp((20.0 - abs(x - 32.0)) / p2 + 0.5, 0.0, 1.0) * vorn, q = clamp((2.0 - abs(x - 58.0)) / p2 + 0.5, 0.0, 1.0) * vorn;
		g.farbe = mix(dsg_f1, dsg_f2, q); g.deck = max(r, q); g.rauh = mix(dsg_glanz.x, dsg_glanz.y, q);
	} else if (dsg_art == 3) {
		vec2 o = b.y > max(b.x, b.z) ? vec2(hs.x, dsg_p.x * dsg_kasten.z + 14.75) : hs;
		vec4 m = texture(dsg_maske, clamp(vec2(o.x / 1300.0 + 0.5, 0.5 - o.y / 650.0), vec2(0.002), vec2(0.998))); float r = dsg_kante(m.r, px), q = dsg_kante(m.g, px);
		g.farbe = mix(dsg_f1, dsg_f2, q); g.deck = max(r, q); g.rauh = mix(dsg_glanz.x, dsg_glanz.y, q);
	} else if (dsg_art == 4) {
		vec3 p = dsg_p * dsg_kasten.z * 1.25; vec2 s = vec2(1.0 / 1300.0, 1.0 / 650.0);
		vec4 m = texture(dsg_maske, p.zy * s) * b.x + texture(dsg_maske, p.zx * s + vec2(0.13, 0.42)) * b.y + texture(dsg_maske, p.xy * s + vec2(0.57, 0.21)) * b.z;
		float pc = px * 1.25; float r = dsg_kante(m.r, pc), q = dsg_kante(m.g, pc), o = dsg_kante(m.b, pc);
		g.farbe = mix(mix(mix(lack, dsg_f1, r), dsg_f2, q), dsg_f2 * 0.16 + 0.008, o); g.deck = 1.0; g.rauh = 0.62; g.klar = 0.10;
	} else if (dsg_art == 5) {
		vec4 g1 = dsg_drei(dsg_rost, dsg_p, b, 0.0021), g2 = dsg_drei(dsg_rost, dsg_p, b, 0.0074); vec4 fein = texture(dsg_rost, uv * 1.15);
		float fuge = 1.0 - col.g;
		float f = g1.b * 0.52 + g2.b * 0.20 + g1.g * 0.20 + fein.g * 0.12 + fuge * 0.55 + (1.0 - col.r) * 0.42 + n.y * 0.05 + fein.a * 0.10;
		float alt = smoothstep(0.545, 0.565, f), grund = smoothstep(0.600, 0.618, f), ro = smoothstep(0.640, 0.70, f);
		float ton = clamp(g2.r * 0.55 + fein.r * 0.55 - 0.05, 0.0, 1.0);
		vec3 rf = mix(mix(vec3(0.045, 0.018, 0.010), vec3(0.23, 0.075, 0.022), smoothstep(0.15, 0.62, ton)), vec3(0.50, 0.21, 0.060), smoothstep(0.62, 1.0, ton) * 0.8);
		float hell = dot(lack, vec3(0.3, 0.59, 0.11)); vec3 blass = mix(lack, vec3(hell), 0.18) * mix(0.62, 1.02, g2.a) + 0.012 * g1.a;
		blass = mix(blass, rf * 1.1, smoothstep(0.50, 0.95, fein.g * 0.7 + g1.g * 0.5) * 0.75);                  // Flugrost
		g.farbe = mix(mix(mix(blass, dsg_f1 * mix(0.55, 0.80, fein.a), alt), vec3(0.115, 0.105, 0.098), grund), rf, ro);
		g.deck = 1.0; g.rauh = mix(mix(0.46, 0.60, max(alt, grund)) + (fein.a - 0.5) * 0.12, 0.88, ro); g.klar = 0.22 * (1.0 - max(alt, ro)); g.metall = 0.0;
		float e = 0.006; vec2 hoch = vec2(texture(dsg_rost, uv * 1.15 + vec2(e, 0.0)).a, texture(dsg_rost, uv * 1.15 + vec2(0.0, e)).a) - fein.a;
		g.rel = -hoch * mix(0.35, 2.6, ro);
	} else if (dsg_art == 6) {
		vec4 m = dsg_lesen(lk); float r = dsg_kante(m.r, px), q = dsg_kante(m.g, px); vec2 d = clamp((0.5 - m.rg) * 32.0, 0.0, 16.0);
		vec2 hof = exp(-d / 4.2) * smoothstep(16.0, 9.0, d);
		g.farbe = mix(lack * 0.10 + 0.004, vec3(0.75), max(r, q)); g.deck = 1.0; g.rauh = 0.30;
		g.glut = dsg_f1 * (r * 5.0 + hof.x * 0.85) + dsg_f2 * (q * 5.0 + hof.y * 0.85) + vec3(0.8) * (pow(clamp((m.r - 0.5) * 8.0, 0.0, 1.0), 2.0) + pow(clamp((m.g - 0.5) * 8.0, 0.0, 1.0), 2.0));
	} else if (dsg_art == 7) {
		vec3 c = carbon_gewebe(uv); vec4 m = dsg_lesen(lk); float d = abs((m.r - 0.5) * 32.0); float r = clamp((1.3 - d) / px + 0.5, 0.0, 1.0) * step(0.02, m.r);
		g.farbe = mix(vec3(0.030, 0.031, 0.034) * c.z, dsg_f1, r); g.deck = 1.0; g.metall = 0.45 * (1.0 - r); g.rauh = mix(0.34, 0.42, r); g.rel = c.xy * 0.42 * (1.0 - r);
	}
	if (dsg_nummer.w > 0.5) {
		vec2 q = dsg_p.zy - dsg_nummer.xy; q.x *= dsg_p.x < 0.0 ? -1.0 : 1.0; vec2 fq = fwidth(dsg_p.zy); float p = max(max(fq.x, fq.y), 0.1);
		float R = dsg_nummer.z; float d = R - length(q); float feld = clamp(d / p + 0.5, 0.0, 1.0) * step(0.30, abs(n.x));
		float ring = clamp((R * 0.035 - abs(d - R * 0.075)) / p + 0.5, 0.0, 1.0);
		float H = R * 1.12; float zi = 0.0; vec2 gx = dFdx(q) / (H * 1.3913), gy = dFdy(q) / (H * 1.3913);
		for (int i = 0; i < 4; i++) {
			float id = dsg_ziffern[i]; if (id < 0.0) { continue; }
			vec2 c = vec2(q.x - dsg_ziffern_x[i] * H, -q.y) / (H * 1.3913) + 0.5;                                    // Zelle = 128/92 Versalhoehen
			if (any(lessThan(c, vec2(0.02))) || any(greaterThan(c, vec2(0.98)))) { continue; }
			float v = textureGrad(dsg_glyphen, (c + vec2(mod(id, 8.0), floor(id / 8.0))) / vec2(8.0, 5.0), gx * vec2(1.0, -1.0) / vec2(8.0, 5.0), gy * vec2(1.0, -1.0) / vec2(8.0, 5.0)).r;
			zi = max(zi, clamp((v - 0.5) * 20.0 * (H / 92.0) / p + 0.5, 0.0, 1.0));
		}
		g.farbe = mix(g.farbe, mix(dsg_nr_feld, dsg_nr_farbe, max(zi, ring)), feld); g.nr = feld; g.deck = max(g.deck, feld); g.rauh = mix(g.rauh, 0.40, feld); g.metall *= 1.0 - feld; g.klar = mix(g.klar, 1.0, feld); g.glut *= 1.0 - feld; g.rel *= 1.0 - feld;
	}
	return g;
}

// benutzt aus dem Lack-Shader: farbe, dreck, matt, s (Dreck in Fugen), ao, da (Abziehbild)
#define DSG_FRAGMENT if (dsg_art > 0 || dsg_nummer.w > 0.5) { Dsg g = dsg_malen(UV, COLOR, farbe); float gd = mix(g.deck * (1.0 - da), 1.0, g.nr); float gs = gd * (1.0 - s); ALBEDO = mix(ALBEDO, mix(g.farbe, dreck, s) * mix(0.55, 1.0, smoothstep(0.0, 0.8, ao)), gd); METALLIC = mix(METALLIC, g.metall, gs); ROUGHNESS = mix(ROUGHNESS, mix(g.rauh, 0.62, matt), gs); CLEARCOAT = mix(CLEARCOAT, g.klar * (1.0 - matt * 0.93) * mix(0.35, 1.0, ao), gs); EMISSION = g.glut * gs; NORMAL_MAP = mix(NORMAL_MAP, vec3(clamp(0.5 + g.rel * 0.5, vec2(0.0), vec2(1.0)), 1.0), gs); }
