shader_type spatial;
// Anzeige des Rocks (UV = ganzes Glas, 152 x 76 mm). Lage der Felder: assets/models/autos/tex/rocks_anzeige.json, Ziffern: rocks_ziffern.png (beides aus blender/auto_rocks_tex.py). Werte setzt vierrad_optik.gd nur bei Aenderung.
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
global uniform float night;
uniform sampler2D ziffern : filter_linear_mipmap, repeat_disable;
uniform float an = 1.0;                            // Zuendung
uniform int zahl = 0;                              // Tempo
uniform int stufe = 1;                             // 0 = R, 1 = N, 2 = D
uniform float akku = 1.0;                          // 0..1
uniform int rest = 75;                             // Reichweite in km
uniform int km = 12;
uniform int minute = 860;
uniform float leistung = 0.0;                      // -1 (laedt beim Bremsen) .. 1 (volle Kraft)
uniform int blinker = 0;                           // Bit 0 links, Bit 1 rechts, leuchtet gerade
uniform bool bereit = true;                        // Punkt oben: fahrbereit
const vec2 MM = vec2(152.0, 76.0);
float deck(float d, float pxl) { return clamp(0.5 - d / pxl, 0.0, 1.0); }
float kasten(vec2 p, vec2 a, vec2 b, float r) { vec2 m = (a + b) * 0.5; vec2 q = abs(p - m) - (b - a) * 0.5 + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
// ein Zeichen: m = Mitte (mm), h = Versalhoehe (mm)
float zeichen(vec2 p, int n, vec2 m, float h, float pxl) { vec2 q = (p - m) / h * 80.0; if (abs(q.x) > 31.5 || abs(q.y) > 47.0) { return 0.0; } float st = clamp(log2(pxl / h * 80.0) - 0.4, 0.0, 4.0); return textureLod(ziffern, vec2((float(n) * 64.0 + 32.0 + q.x) / 1024.0, (q.y + 48.0) / 96.0), st).r; }
float zahl_mitte(vec2 p, int n, vec2 m, float h, float pxl) { int k = n > 99 ? 3 : (n > 9 ? 2 : 1); float ab = h * 0.62; float a = 0.0; int t = n; for (int i = 0; i < k; i++) { a = max(a, zeichen(p, t % 10, m + vec2((float(k - 1) * 0.5 - float(i)) * ab, 0.0), h, pxl)); t /= 10; } return a; }
float zahl_links(vec2 p, int n, vec2 m, float h, float pxl) { int k = 1; for (int t = n; t > 9; t /= 10) { k++; } float ab = h * 0.62; float a = 0.0; int t = n; for (int i = k - 1; i >= 0; i--) { a = max(a, zeichen(p, t % 10, m + vec2((float(i) + 0.5) * ab, 0.0), h, pxl)); t /= 10; } return a; }
float pfeil(vec2 p, vec2 m, float s, float r, float pxl) { vec2 q = (p - m) / s; q.x *= r; float d = max(abs(q.y) + q.x - 1.0, -q.x); d = min(d, max(abs(q.y) - 0.42, abs(q.x + 0.45) - 0.5)); return deck(d * s * 0.75, pxl); }
void fragment() {
	vec2 p = UV * MM; float pxl = max(max(length(dFdx(p)), length(dFdy(p))), 1e-4); vec3 c = vec3(0.0); float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float schirm = deck(kasten(p, vec2(0.235, 0.105) * MM, vec2(0.800, 0.885) * MM, 1.0), pxl); c += vec3(0.0030, 0.0042, 0.0058) * schirm;
	const vec3 W = vec3(0.84, 0.88, 0.92); const vec3 G = vec3(0.07, 0.66, 0.21); const vec3 B = vec3(0.19, 0.68, 1.0); const vec3 D = vec3(0.19, 0.21, 0.25);
	c = mix(c, W, zahl_mitte(p, clamp(zahl, 0, 199), vec2(0.5225, 0.455) * MM, 21.0, pxl));
	c = mix(c, B, zeichen(p, stufe == 0 ? 10 : (stufe == 1 ? 11 : 12), vec2(0.735, 0.36) * MM, 11.0, pxl));
	c = mix(c, W, zahl_mitte(p, clamp(rest, 0, 999), vec2(0.7275, 0.61) * MM, 5.6, pxl));
	c = mix(c, D, zahl_links(p, clamp(km, 0, 999999), vec2(0.257, 0.833) * MM, 3.4, pxl));
	{ ivec4 u = ivec4(minute / 600 % 10, minute / 60 % 10, minute % 60 / 10, minute % 10); vec2 o = vec2(0.775, 0.833) * MM; float ab = 3.4 * 0.62; float a = 0.0; for (int i = 0; i < 4; i++) { a = max(a, zeichen(p, u[3 - i], o - vec2((float(i) + (i > 1 ? 0.55 : 0.0)) * ab, 0.0), 3.4, pxl)); } a = max(a, zeichen(p, 13, o - vec2(1.77 * ab, 0.0), 3.4, pxl)); c = mix(c, D, a); }
	// Akku: acht Felder
	{ vec2 a = vec2(0.255, 0.245) * MM; vec2 b = vec2(0.325, 0.700) * MM; float h = (b.y - a.y) / 8.0; vec3 f = akku < 0.13 ? vec3(0.9, 0.06, 0.03) : (akku < 0.26 ? vec3(0.95, 0.42, 0.03) : G); for (int i = 0; i < 8; i++) { float y = b.y - float(i + 1) * h; c = mix(c, float(i) < akku * 8.0 - 0.25 ? f : vec3(0.016, 0.020, 0.026), deck(kasten(p, vec2(a.x, y + 0.45), vec2(b.x, y + h - 0.45), 0.6), pxl)); }
	  c = mix(c, D, deck(kasten(p, vec2(a.x + 2.6, a.y - 1.5), vec2(b.x - 2.6, a.y - 0.5), 0.3), pxl)); }
	// Leistung: rechts vom Strich Verbrauch, links Laden
	{ vec2 a = vec2(0.255, 0.735) * MM; vec2 b = vec2(0.785, 0.775) * MM; float m = mix(a.x, b.x, 0.25); c = mix(c, vec3(0.013, 0.017, 0.023), deck(kasten(p, a, b, 0.7), pxl)); float e = leistung >= 0.0 ? mix(m, b.x, leistung) : mix(m, a.x, -leistung); if (abs(leistung) > 0.01) { c = mix(c, leistung > 0.0 ? B : G, deck(kasten(p, vec2(min(m, e), a.y), vec2(max(m, e), b.y), 0.2), pxl)); } c = mix(c, D * 1.8, deck(kasten(p, vec2(m - 0.3, a.y - 0.7), vec2(m + 0.3, b.y + 0.7), 0.1), pxl)); }
	if ((blinker & 1) != 0) { c = mix(c, G, pfeil(p, vec2(0.372, 0.17) * MM, 3.2, -1.0, pxl)); } if ((blinker & 2) != 0) { c = mix(c, G, pfeil(p, vec2(0.668, 0.17) * MM, 3.2, 1.0, pxl)); }
	if (bereit) { c = mix(c, G, deck(length(p - vec2(0.5225, 0.165) * MM) - 1.5, pxl)); }
	ALBEDO = vec3(0.004); EMISSION = c * an * mix(1.25, 0.42, night) * smoothstep(0.05, 0.45, ndv); ROUGHNESS = 0.12; SPECULAR = 0.35; AO = COLOR.r;
}
