shader_type spatial;
// Moped: alle festen Teile (Chrom, Guss, Stahl, Gummi, Leder, Kunststoff, Reifen ...) in EINEM Material.
// COLOR.r = grosse Verschattung, .g = Fugen/Hohlkehlen, .b = Sondermaske (Anlassfarben, Schrift, Schraubenzustand ...), .a = Palettennummer
// CUSTOM0.x = Abrieb, .y = Oel/Falten (wahlfrei). Staub, Oel, Rost, Bremsstaub: moped_zustand.gdshaderinc
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/moped_zustand.gdshaderinc"
const float STEIL[5] = float[5](0.16, 0.31, 0.124, 0.107, 0.122);      // mittlere Neigung der Feinlagen 0-4 (Ausgabe von blender/moped_material.py)
const int N = 39;                              // = Laenge von PALETTE (bike_visual.gd) und PAL (blender/moped_kit.py)
uniform vec4 pal_a[N];                         // rgb (linear), Metall
uniform vec4 pal_b[N];                         // Rauheit, Detail-Lage, Detail-Staerke, Detail-Massstab
uniform vec4 pal_c[N];                         // Rauheits-Streuung, Kratzer, Schmutz, Glanz (SPECULAR)
uniform vec4 pal_d[N];                         // Rostneigung, blanke Kanten, truebe Flecken, Wellenlaenge des Korns (mm)
uniform float nachtlicht = 0.0;                // Tachozeiger leuchtet mit
uniform float susp = 0.0;                      // Einfederung vorn (Bremszug)
varying flat vec4 va;
varying flat vec4 vb;
varying flat vec4 vc;
varying flat vec4 vd;
varying flat int id;

void vertex() {
	id = clamp(int(COLOR.a * 255.0 + 0.5), 0, N - 1);
	va = pal_a[id]; vb = pal_b[id]; vc = pal_c[id]; vd = pal_d[id];
	if (id == 23) { VERTEX.y += COLOR.b * susp; }
	ZUSTAND_VERTEX
}

vec3 anlass(float t) {                          // Anlassfarben: Stroh - Braun - Violett - Blau - Graublau
	vec3 c = mix(vec3(1.0), vec3(0.93, 0.76, 0.48), smoothstep(0.10, 0.34, t));
	c = mix(c, vec3(0.62, 0.38, 0.30), smoothstep(0.36, 0.52, t));
	c = mix(c, vec3(0.40, 0.31, 0.55), smoothstep(0.52, 0.66, t));
	c = mix(c, vec3(0.33, 0.45, 0.70), smoothstep(0.66, 0.80, t));
	return mix(c, vec3(0.62, 0.63, 0.62), smoothstep(0.84, 1.0, t));
}

vec3 titan(float t) {                           // Oxidfarben auf Titan: Gold - Kupfer - Magenta - Violett - Koenigsblau - Tuerkis - helles Gold
	vec3 c = mix(vec3(1.0), vec3(1.10, 0.84, 0.42), smoothstep(0.08, 0.26, t));
	c = mix(c, vec3(0.98, 0.50, 0.36), smoothstep(0.28, 0.42, t));
	c = mix(c, vec3(0.78, 0.30, 0.66), smoothstep(0.42, 0.55, t));
	c = mix(c, vec3(0.34, 0.26, 0.92), smoothstep(0.55, 0.68, t));
	c = mix(c, vec3(0.12, 0.48, 1.05), smoothstep(0.68, 0.80, t));
	return mix(c, vec3(0.36, 0.95, 0.96), smoothstep(0.84, 1.0, t));
}

void fragment() {
	float ao = COLOR.r; float fuge = 1.0 - COLOR.g; float m = COLOR.b;
	vec3 mn = normalize(zn); vec3 dx = dFdx(zp); vec3 dy = dFdy(zp);
	Zu z = zustand(ao, fuge, mn, dx, dy);
	vec4 d = texture(fein, vec3(UV * vb.w, vb.y));
	vec4 k = texture(fein, vec3(UV * 0.83 + vec2(0.37, 0.11), L_KRATZER));
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 a = va.rgb; float metall = va.a;
	float reib = clamp(zm.x, 0.0, 1.0); float schon = clamp(-zm.x, 0.0, 1.0); float kr = (1.0 - k.a) * vc.y * (0.4 + alter * 1.6);
	float rauh = vb.x + (d.b - 0.5) * vc.x + kr * 0.5 + (z.grob - 0.5) * vc.x * 0.5 + vd.z * smoothstep(0.35, 0.8, k.b) * (0.4 + alter);
	vec2 nm = (d.rg - 0.5) * vb.z + (k.rg - 0.5) * vc.y * 1.3;
	float spec = vc.w; float hoehe = 0.0; float rostig = vd.x; float schmier = vc.z; float leuchte = 0.0;
	// Poren und Furchen sind dunkler als die Kuppen
	a *= mix(1.0, 0.42 + 0.58 * d.a, clamp(vb.z * 1.4, 0.0, 1.0));
	if (id == 1 || id == 29 || id == 32 || id == 33) {      // Guss: wolkige Oxidhaut, dunkle Stockflecken, Schmutzhof in Ecken
		a *= mix(0.78, 1.12, smoothstep(0.1, 0.9, z.s.r * 0.6 + z.grob * 0.4)); float punkt = smoothstep(0.0, 0.05, z.w.g - (0.985 - 0.22 * alter - 0.12 * z.grob)); a *= 1.0 - 0.62 * punkt; rauh += (z.w.a - 0.5) * 0.14 + punkt * 0.15;
		a *= mix(1.0, 0.52, smoothstep(0.06, 0.42, fuge) * (0.45 + alter)); }
	switch (id) {
		case 0: case 14: {                      // Chrom, rohes Stahlblech: Anlauffarben nur, wo die Maske Hitze meldet
			float t = clamp(m * (id == 0 ? 0.80 : 1.0) + (k.b - 0.3) * 0.12 * step(0.02, m), 0.0, 1.0);
			vec3 an = anlass(t); an = mix(vec3(dot(an, vec3(0.33))), an, 1.25); a *= mix(vec3(1.0), an, id == 0 ? 0.46 : 0.92); rauh += smoothstep(0.1, 0.6, t) * 0.14; } break;
		case 24: { a *= mix(vec3(1.0), anlass(clamp(m + (k.b - 0.3) * 0.10 * step(0.02, m), 0.0, 1.0)), 0.80); rauh += smoothstep(0.1, 0.6, m) * 0.06; } break;
		case 25: { a *= titan(clamp(m + (k.b - 0.3) * 0.12, 0.0, 1.0)); } break;
		case 26: {                              // Hitzeband: Leinwandbindung, am Auslass verkohlt
			vec2 q = UV * vec2(62.0, 62.0); vec2 f = fract(q) - 0.5; float nah = 1.0 - smoothstep(0.25, 0.9, max(fwidth(q.x), fwidth(q.y)));
			bool auf = mod(floor(q.x) + floor(q.y), 2.0) < 1.0; nm += (auf ? vec2(f.x * 1.3, f.y * 0.4) : vec2(f.x * 0.4, f.y * 1.3)) * nah * 0.55;
			float faden = 1.0 - smoothstep(0.30, 0.5, auf ? abs(f.x) : abs(f.y)); a *= mix(0.8, mix(0.45, 1.12, faden), nah) * (0.85 + (z.w.a - 0.5) * 0.5); a = mix(a, vec3(0.020, 0.018, 0.017), m * 0.75); } break;
		case 7: {                               // Reifen: Flanke mit Zierringen und Rissen, Lauf abgefahren und grau vom Asphalt
			float r = length(zp.yz); float fl = smoothstep(0.50, 0.80, abs(mn.x)); float weiss = smoothstep(0.7, 1.0, m);
			vec3 aus = normalize(vec3(0.0, zp.yz)); float ringe = sin(r * 2.0944) * fl * (1.0 - smoothstep(0.86, 0.94, abs(mn.x))) * (1.0 - smoothstep(0.7, 1.6, z.px)) * step(m, 0.05);
			NORMAL = normalize(NORMAL + in_sicht(aus) * ringe * 0.16);
			float lauf = 1.0 - fl; a = mix(a, vec3(0.088, 0.087, 0.086), lauf * smoothstep(0.55, 1.0, ao) * (0.35 + 0.5 * z.w.a) * (0.5 + alter)); rauh += lauf * 0.05;
			a = mix(a, vec3(0.080, 0.080, 0.081), step(0.1, m) * step(m, 0.6) * 0.35); a = mix(a, vec3(0.62), weiss);
			float bord = smoothstep(0.93, 0.985, abs(mn.x)) * smoothstep(0.60, 0.86, z.w.a) * (1.0 - k.a * 0.55) * alter; a = mix(a, vec3(0.16, 0.155, 0.15), clamp(bord * 1.6, 0.0, 0.7));
			a = mix(a, vec3(0.074, 0.067, 0.060), fl * alter * z.grob * 0.45); } break;
		case 8: {                               // Kunstleder: Falten neben Riemen und Naht, Sitzflaeche blank gesessen
			Zwei f = zwei(L_LACK, zp + 31.0, dx, dy, mn, 1.0 / 118.0); float fa = clamp(0.16 + 0.95 * smoothstep(0.0, 0.30, fuge) + 1.6 * clamp(zm.y, 0.0, 1.0), 0.0, 1.6) * (0.55 + 0.9 * alter);
			hoehe += (f.t.b - 0.5) * 2.3 * fa + (z.grob - 0.5) * 1.2; float sitz = max(reib, smoothstep(0.75, 0.98, mn.y) * 0.45); rauh -= sitz * 0.09; nm *= 1.0 - sitz * 0.35; a *= mix(1.0, 1.35, smoothstep(0.55, 0.95, mn.y) * alter);
			rauh += 0.05 * (1.0 - smoothstep(0.0, 0.3, 1.0 - fuge)); schmier *= 0.6; } break;
		case 27: case 28: {                     // Schrauben: blank, matt grau oder rostig
			float grau = smoothstep(0.22, 0.38, m); float ro = smoothstep(0.62, 0.80, m + (z.s.a - 0.3) * 0.30) * clamp(alter * 2.4, 0.0, 1.0); a = mix(a, a * vec3(0.50, 0.50, 0.49), grau); rauh = mix(rauh, 0.52, grau); metall = mix(metall, 0.75, grau);
			a = mix(a, vec3(0.145, 0.062, 0.030) * (0.7 + 0.7 * z.s.r), ro); rauh = mix(rauh, 0.85, ro); metall *= 1.0 - ro * 0.85; } break;
		case 29: { float be = clamp(m + smoothstep(0.55, 0.9, z.w.a) * 0.45 + fuge * 0.35, 0.0, 1.0) * (0.3 + alter); a = mix(a, vec3(0.20, 0.135, 0.050), be * 0.65); rauh -= be * 0.12; } break;     // Benzinflecken
		case 32: { a = mix(a, vec3(0.075, 0.055, 0.038), clamp(m + (1.0 - ao) * 0.55 * (0.4 + alter), 0.0, 0.85)); } break;                                                              // verkohlter Oelstaub zwischen den Rippen
		case 33: { float ring = clamp(m, 0.0, 1.0) * (0.4 + alter); a = mix(a, vec3(0.16, 0.070, 0.030), ring * 0.8); rauh += ring * 0.2; } break;
		case 38: { rostig += m * 1.5; } break;
		case 21: { leuchte = nachtlicht * 0.9; } break;
		default: break;
	}
	// Kanten: Metall blank gerieben, Lack bis aufs Blech, Kunststoff heller
	float blank = clamp(z.kante * vd.y * (0.25 + alter * 1.1) * (1.0 - schon) * mix(0.4, 1.3, z.w.a) + reib * 0.8 * vd.y, 0.0, 1.0);
	if (id == 4 || id == 38 || id == 10) {      // Rahmenlack: Abplatzer mit scharfem Rand
		float t = clamp(blank * 1.15 + z.vornan * alter * 0.22, 0.0, 1.0); float ab = smoothstep(0.0, 0.05, max(z.w.r, z.w.g) - (1.02 - t * 0.75)) * step(0.01, t); a = mix(a, mix(vec3(0.25, 0.25, 0.245), vec3(0.115, 0.042, 0.017), smoothstep(0.35, 0.8, z.s.a + z.grob * 0.6)), ab); metall = mix(metall, 0.35, ab); rauh = mix(rauh, 0.62, ab); hoehe -= ab * 0.08;
	} else if (metall > 0.4) { a = mix(a, min(a * 1.32, vec3(0.92)), blank * 0.75); rauh = mix(rauh, rauh * 0.55, blank); nm *= 1.0 - blank * 0.6; }
	else { a = mix(a, a * 1.45 + 0.012, blank * 0.7); rauh = mix(rauh, id == 6 || id == 23 ? rauh * 0.72 : rauh * 0.85, max(blank, reib)); }
	// Rost: Punkte, dichter in Ecken und unten
	float rt = rostig * alter * (0.22 + fuge * 0.75 + z.unten * 0.50 + z.kante * 0.35) * mix(0.35, 1.5, z.grob); float rost = smoothstep(0.0, 0.07, z.s.a - (1.02 - clamp(rt, 0.0, 0.75))) * step(0.005, rt);
	a = mix(a, mix(vec3(0.090, 0.032, 0.014), vec3(0.265, 0.095, 0.030), z.s.r), rost * 0.92); metall *= 1.0 - rost * 0.9; rauh = mix(rauh, 0.88, rost); hoehe += rost * 0.05;
	// Oel, Bremsstaub, Staub, Schlamm
	float oel = z.oel * clamp(schmier * 1.1, 0.0, 1.0) * (id == 8 ? 0.0 : 1.0); if (id == 35) { oel = max(oel, 0.55 + 0.3 * z.w.a); }
	decken(a, metall, mix(vec3(0.030, 0.023, 0.018), vec3(0.070, 0.056, 0.042), z.s.r * z.staub), oel * 0.80); rauh = mix(rauh, 0.24 + 0.34 * z.s.r, oel * 0.85); nm *= 1.0 - oel * 0.45;
	float br = z.brems * clamp(schmier, 0.0, 1.0); decken(a, metall, vec3(0.105, 0.095, 0.082) * mix(0.8, 1.2, z.s.r), br * 0.62); rauh = mix(rauh, 0.82, br * 0.6);
	float film = z.staub * mix(0.55, 1.0, clamp(schmier, 0.0, 1.0)) * (1.0 - oel * 0.5) * mix(mix(0.58, 1.0, smoothstep(0.35, 0.85, schmutz)), 1.0, smoothstep(0.01, 0.12, dot(va.rgb, vec3(0.333))));      // auf Schwarz faellt Staub viel staerker auf: gepflegt bleibt es schwarz
	 float s = z.schlamm * schmier * (1.0 - oel * 0.6);
	decken(a, metall, staubfarbe * mix(1.0, 0.50, wetness), deckend(film) * mix(1.0, 0.5, wetness)); decken(a, metall, dreck * mix(0.72, 0.34, max(wetness, fuge)), s * 0.95);
	float fleck = z.w.b * schmutz * (1.0 - wetness) * smoothstep(0.0, 0.8, mn.y + 0.35) * step(rauh, 0.5); a = mix(a, staubfarbe, fleck * 0.12);
	float bel = max(s, deckend(film)); rauh = mix(rauh, 0.88, smoothstep(0.30, 0.95, bel)); rauh += fleck * 0.08 + film * 0.05;
	rauh = mix(rauh, max(rauh * 0.42, 0.07), wetness * (1.0 - fuge) * 0.75);
	// Fein genug fuer die Entfernung: kleine Neigungen werden Rauheit
	float korn = max(vd.w, 0.15); float weg = clamp(z.px / korn * 0.5, 0.0, 1.0); rauh = mehr_rauh(rauh, STEIL[int(vb.y + 0.5)] * vb.z * 0.7 + kr * 0.03, korn * 2.0, z.px); nm *= 1.0 - weg * weg * 0.6;
	vec3 n1 = dFdx(NORMAL); vec3 n2 = dFdy(NORMAL); rauh = pow(pow(max(rauh, 0.0), 4.0) + clamp(0.5 * (dot(n1, n1) + dot(n2, n2)) - 0.008, 0.0, 0.14), 0.25);      // duenne Rohre, Speichen, Rippen: Woelbung im Bildpunkt wird Rauheit, sonst blitzen einzelne Punkte
	if (hoehe != 0.0 && z.px < 6.0) { NORMAL = relief(NORMAL, VERTEX, hoehe * (1.0 - smoothstep(2.5, 6.0, z.px))); }
	NORMAL_MAP = vec3(clamp(vec2(0.5) + nm, vec2(0.0), vec2(1.0)), 1.0);
	float zu = verdeckt(reflect(-VIEW, NORMAL), ao) * glanz_ao(ao, ndv, rauh);
	ALBEDO = a * mix(mix(0.62, 1.0, smoothstep(0.0, 0.85, ao)), zu, metall);
	METALLIC = metall;
	ROUGHNESS = clamp(rauh, 0.035, 1.0);
	SPECULAR = spec * mix(0.15, 1.0, zu) * (1.0 - 0.60 * bel);
	AO = mix(ao, ao * ao, 0.55); AO_LIGHT_AFFECT = 0.5;
	EMISSION = va.rgb * leuchte;
}
