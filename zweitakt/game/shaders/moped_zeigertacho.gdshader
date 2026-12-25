shader_type spatial;
// Zifferblatt der Zeigertachos, gerechnet statt gemalt: jede Skala, km/h oder mph, laufendes Zaehlwerk, Fernlichtlampe, Birne von unten.
// Winkel wie der Zeiger in bike_visual.gd: 0 bei -130 Grad (unten links), Skalenende bei +130 Grad. Laengen in Halbmessern des Blatts.
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/tacho_zeichen.gdshaderinc"
uniform float skala = 100.0;                     // Ende der Skala
uniform float haupt = 10.0;                      // Abstand der Zahlen
uniform float fein = 2.0;                        // Abstand der kleinen Striche
uniform float ortsgrenze = 50.0;                 // roter Strich
uniform bool meilen = false;
uniform bool hellblatt = false;                  // Schwalbe: elfenbein mit schwarzer Teilung, ohne Schriftzug
uniform int zehntel = 71296;                     // Kilometer mal 10
uniform float rolle = 0.0;                       // 0..1: letzte Walze auf dem Weg zur naechsten Zahl
uniform float fern = 0.0;                        // Fernlicht: blaue Lampe
uniform float an = 0.0;
uniform vec3 schein : source_color = vec3(1.0, 0.80, 0.50);
uniform float alter = 0.30;
uniform float gilb = 0.55;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, -2.0); vec4 g = vec4(dFdx(p), dFdy(p)); float r = length(p); float w = atan(p.x, p.y);
	vec3 grund = hellblatt ? vec3(0.755, 0.705, 0.555) : vec3(0.0030, 0.0030, 0.0034); vec3 druck = hellblatt ? vec3(0.010, 0.009, 0.008) : vec3(0.80, 0.80, 0.735);
	vec3 a = grund; float f = 0.0;                                   // f = durchscheinender Druck
	// Teilung
	float wert = (w + 2.2689) / 4.5379 * skala; float n = clamp(round(wert / fein), 0.0, floor(skala / fein + 0.5)); float v = n * fein; float wi = v / skala * 4.5379 - 2.2689;
	vec2 dir = vec2(sin(wi), cos(wi)); float quer = abs(dot(p, vec2(dir.y, -dir.x))); float laengs = dot(p, dir); bool gross = abs(v / haupt - round(v / haupt)) < 0.01; bool mittel = abs(v / haupt * 2.0 - round(v / haupt * 2.0)) < 0.01;
	float innen = gross ? 0.80 : (mittel ? 0.85 : 0.885); float dick = gross ? 0.0120 : (mittel ? 0.0075 : 0.0048); f = deck(max(quer - dick, max(innen - laengs, laengs - 0.945)), g);
	// Zahlen und Schrift
	vec3 z = vec3(0.0), zf = vec3(1.0); float nz = clamp(round(wert / haupt), 0.0, floor(skala / haupt + 0.01)); int zahl = int(nz * haupt + 0.5); float wz = float(zahl) / skala * 4.5379 - 2.2689; const float ab = 0.0885; vec2 pz = p - vec2(sin(wz), cos(wz)) * 0.655;
	zahl_(pz - vec2(float(stellen(zahl)) * ab * 0.5, 0.0), zahl, 1, false, ab, Z_BLATT, Z_BLATT_H, 0.108, 0.0, vec3(1.0), z, zf); wort(p - vec2(0.0, 0.285), meilen ? W_MPH_G : W_KMH_G, 0.070, 0.5, vec3(1.0), z, zf);
	if (!hellblatt) { wort(p - vec2(0.0, -0.66), W_NAME, 0.060, 0.5, vec3(0.8), z, zf); }
	// Zaehlwerk: fuenf schwarze Walzen und die rote Zehntelwalze, hinter dem Blatt. Zahlen am Rand der Walze gestaucht
	vec2 q = p - vec2(0.0, -0.38); float fenster = deck(kasten(q, vec2(0.276, 0.080), 0.016), g); int wa = clamp(int(floor((0.27 - q.x) / 0.09)), 0, 5); vec2 cw = vec2(q.x - (0.27 - (float(wa) + 0.5) * 0.09), q.y);
	if (abs(q.x) < 0.27 && abs(q.y) < 0.082) {
		int t = zehntel; bool mit = true; for (int j = 0; j < wa; j++) { mit = mit && (t % 10 == 9); t /= 10; } float y = cw.y * (1.0 + cw.y * cw.y * 22.0) - (wa == 0 || mit ? rolle : 0.0) * 0.150; int zi = t % 10; if (y < -0.075) { y += 0.150; zi = (zi + 1) % 10; }
		ziffer(vec2(cw.x, y), zi, Z_BLATT, Z_BLATT_H, 0.082, vec3(1.0), z, zf);
	}
	float les = zeichen_lesen(z, g) * zf.x; f = max(f, les * (1.0 - fenster));
	a = mix(a, druck, f);
	// roter Strich bei 50 (Ortsgrenze)
	float wo = ortsgrenze / skala * 4.5379 - 2.2689; vec2 od = vec2(sin(wo), cos(wo)); float ro = deck(max(abs(dot(p, vec2(od.y, -od.x))) - 0.0125, max(0.80 - dot(p, od), dot(p, od) - 0.945)), g); a = mix(a, vec3(0.74, 0.045, 0.014), ro);
	a = mix(a, vec3(0.06), deck(abs(r - 0.985) - 0.004, g));
	if (fenster > 0.0) {
		float rund = 1.0 - pow(min(abs(cw.y) / 0.080, 1.0), 2.4) * 0.85; float spalt = 1.0 - 0.85 * deck(0.041 - abs(cw.x), g); vec3 fa = wa == 0 ? mix(vec3(0.70, 0.69, 0.63), vec3(0.48, 0.020, 0.012), les) : mix(vec3(0.0075), vec3(0.74, 0.74, 0.68), les);
		a = mix(a, fa * rund * spalt, fenster);
	}
	a = mix(a, vec3(0.16, 0.16, 0.15), deck(abs(kasten(q, vec2(0.280, 0.084), 0.018)) - 0.005, g));
	// Fernlicht: kleine blaue Linse mit Ring
	float lampe = deck(length(p - vec2(0.0, 0.47)) - 0.042, g); a = mix(a, vec3(0.010), deck(abs(length(p - vec2(0.0, 0.47)) - 0.050) - 0.008, g)); a = mix(a, vec3(0.006, 0.030, 0.20) + fern * vec3(0.0, 0.05, 0.3), lampe);
	// Alter: helle Farbe vergilbt (Rand staerker), Schwarz graut aus
	float al = gilb * clamp(0.35 + alter, 0.0, 1.0); vec3 b = a * mix(vec3(1.0), vec3(0.96, 0.86, 0.62), al * mix(0.45, 1.0, smoothstep(0.5, 1.0, r))); b += vec3(0.0055, 0.0052, 0.0045) * al * (1.0 - lampe);
	// Birne sitzt unten links hinter dem Blatt: dort am hellsten, oben rechts schwaecher
	float birne = mix(0.62, 1.30, exp(-dot(p - vec2(-0.42, -0.50), p - vec2(-0.42, -0.50)) * 0.9)) * smoothstep(1.02, 0.90, r);
	vec3 e = (hellblatt ? b * b * 0.62 : b * (f * 0.95 + ro * 0.7 + fenster * 0.45)) * schein * an * birne;
	ALBEDO = b * mix(0.6, 1.0, COLOR.r); ROUGHNESS = 0.52; SPECULAR = 0.16 * mix(0.3, 1.0, COLOR.r);
	EMISSION = e + vec3(0.02, 0.16, 1.0) * fern * lampe * 2.6; AO = COLOR.r;
}
