shader_type spatial;
// Fahrzeuglack in zwei Schichten: Farbe (breiter, weicher Glanz) unter Klarlack (scharfes Spiegelbild mit Orangenhaut und Blechwellen).
// Dazu Abziehbilder (UV2), Lackdesigns und Startnummer (moped_design.gdshaderinc), Steinschlag, Kantenabrieb, Wischkratzer, Staub, Spritzer, Regen.
// COLOR.r Verschattung, .g Fugen, .b zusaetzliche Abplatzer; CUSTOM0.x Abrieb, .y Oel (siehe moped_zustand.gdshaderinc)
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/moped_zustand.gdshaderinc"
uniform vec3 farbe : source_color = vec3(0.48, 0.12, 0.11);
uniform float glimmer : hint_range(0, 1) = 0.0;          // 0 = Uni, 1 = Metallic (Silber)
uniform float matt : hint_range(0, 1) = 0.0;
uniform float perl : hint_range(0, 1) = 0.0;             // Farbkipp am Rand
uniform vec3 perlfarbe : source_color = vec3(0.2, 0.3, 0.9);
uniform vec3 grundierung : source_color = vec3(0.50, 0.28, 0.21);
uniform float orangenhaut = 1.0;
uniform sampler2D dekor : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform float dekor_an = 1.0;
uniform float dekor_dunkel = 0.0;                         // 1 = dunkle Schrift auf hellem Lack
// Gestaltung (Slot "design"): gleiche Lage wie das Abziehbild (UV2). R = Flaeche in design_f1, G = Flaeche in design_f2, B = rau/rostig
uniform sampler2D design : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_black;
uniform float design_an = 0.0;
uniform vec3 design_f1 : source_color = vec3(0.92);
uniform vec3 design_f2 : source_color = vec3(0.05);
varying float seite;                                       // nur seitliche Flaechen tragen Bilder (sonst verschmieren sie)
#include "res://shaders/moped_design.gdshaderinc"

void vertex() { ZUSTAND_VERTEX seite = smoothstep(0.14, 0.34, abs(NORMAL.x)); }

vec3 h32(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

void fragment() {
	float ao = COLOR.r; float fuge = 1.0 - COLOR.g;
	vec3 mn = normalize(zn); vec3 dx = dFdx(zp); vec3 dy = dFdy(zp);
	Zu z = zustand(ao, fuge, mn, dx, dy);
	vec3 ng = NORMAL; float ndv = clamp(dot(ng, VIEW), 0.0, 1.0);
	// --- Farbschicht
	vec2 fl = UV * 300.0; float funkel = glimmer * (1.0 - smoothstep(0.35, 1.6, length(fwidth(fl)))); vec3 r = h32(floor(fl)) * 2.0 - 1.0;
	vec3 a = max(farbe * 0.55, mix(vec3(dot(farbe, vec3(0.2126, 0.7152, 0.0722))), farbe, 1.20));      // satter: die Filmkurve (AgX) nimmt kraeftigen Farben Saettigung
	a = mix(a, a * (0.80 + 0.34 * ndv), glimmer);                                 // Flop: am Rand dunkler
	a = mix(a, mix(perlfarbe, a, smoothstep(0.15, 0.85, ndv)), perl);
	a *= 1.0 + funkel * r.z * 0.16;
	vec3 ds = texture(design, UV2).rgb * design_an;
	a = mix(mix(a, design_f1, ds.r), design_f2, ds.g);
	vec4 dk = texture(dekor, UV2); float da = dk.a * dekor_an * seite;
	a = mix(a, mix(dk.rgb, vec3(0.93) - dk.rgb * 0.9, dekor_dunkel), da);
	float met = glimmer * 0.34 * (1.0 - da) * (1.0 - max(ds.r, ds.g)); float klar = 1.0; float ro = mix(0.36, 0.42, glimmer); vec3 glut = vec3(0.0); vec2 rel = r.xy * 0.13 * funkel;
	float hoehe = da * 0.05;
	if (dsg_art > 0 || dsg_nummer.w > 0.5) {
		Dsg g = dsg_malen(UV, COLOR, farbe); float gd = mix(g.deck * (1.0 - da), 1.0, g.nr);
		a = mix(a, g.farbe, gd); met = mix(met, g.metall, gd); ro = mix(ro, g.rauh, gd); klar = mix(klar, g.klar, gd); glut = g.glut * gd; rel = mix(rel, g.rel * 0.5, gd); hoehe += gd * 0.04 * step(float(dsg_art), 3.5);
	}
	klar *= 1.0 - ds.b; ro = mix(ro, 0.85, ds.b);
	// --- Abnutzung: Steinschlag vorn unten, Abplatzer an Kanten, gescheuerte Stellen
	float schon = clamp(-zm.x, 0.0, 1.0); float reib = clamp(zm.x, 0.0, 1.0) * (0.35 + alter);
	float zs = alter * (0.05 + 0.95 * z.vornan) * mix(0.45, 1.35, z.grob) * (1.0 - schon);
	float stein = smoothstep(0.0, 0.03, z.w.g - (1.005 - zs * 0.75));
	float zk = clamp(alter * z.kante * (0.30 + 1.0 * z.unten) + alter * COLOR.b * 1.2 + reib * z.kante, 0.0, 1.0) * mix(0.55, 1.35, z.grob) * (1.0 - schon);
	float ab = smoothstep(0.0, 0.05, z.w.r - (1.0 - zk * 1.05)) * step(0.02, zk); float kern = smoothstep(0.0, 0.05, z.w.r - (1.10 - zk * 1.05)); kern = max(kern, smoothstep(0.62, 0.95, reib * z.kante * (0.6 + 0.8 * z.w.a)));
	float nackt = max(stein, ab);
	vec3 blech = mix(mix(vec3(0.36, 0.36, 0.35), vec3(0.105, 0.036, 0.014), smoothstep(0.25, 0.75, z.s.a * 1.5 + z.grob * 0.5 + z.unten * 0.35)), vec3(0.50, 0.49, 0.47), stein * step(0.5, fract(z.w.a * 7.0)));
	a = mix(a, mix(grundierung, blech, max(kern, stein * 0.65)), nackt); met *= 1.0 - nackt; klar *= 1.0 - nackt; ro = mix(ro, 0.70, nackt); hoehe -= nackt * 0.10;
	// --- Klarlack: Orangenhaut 2-4 mm, Blechwellen 25-50 mm, Wischkratzer nur im Gegenlicht
	Zwei h1 = zwei(L_LACK, zp, dx, dy, mn, 1.0 / 104.0); Zwei h2 = zwei(L_LACK, zp + 57.0, dx, dy, mn, 1.0 / 1290.0);
	vec3 kr = (h1.n * 0.030 * (1.0 - 0.5 * da) * (1.0 - 0.45 * matt) + h2.n * 0.019) * orangenhaut * (1.0 - nackt);
	float kratz = (1.0 - h1.t.a) * (0.35 + alter + reib); float scheuer = reib * (0.4 + 0.6 * z.w.a);
	// --- Schmutz
	float film = z.staub; float s = max(z.schlamm, 0.0); float flecken = z.w.b * schmutz * 0.45 * (1.0 - wetness) * smoothstep(-0.2, 0.7, mn.y + 0.4);
	a = mix(a, a * vec3(0.30, 0.25, 0.20), z.oel * 0.75);
	a = mix(a, staubfarbe * mix(1.0, 0.55, wetness), deckend(film) * mix(1.0, 0.5, wetness)); a = mix(a, dreck * mix(0.8, 0.38, max(wetness, fuge * 0.8)), s); a = mix(a, staubfarbe, flecken * 0.22);
	met *= 1.0 - max(s, film * 0.7);
	float truebe = max(s, deckend(film));
	klar *= (1.0 - matt * 0.95) * (1.0 - truebe * mix(1.0, 0.35, wetness)) * (1.0 - z.oel * 0.35);
	// Regen perlt auf dem Klarlack: Tropfen 0,5-4 mm, stehen auf waagerechten Flaechen dichter
	float perle = smoothstep(0.0, 0.16, z.s.g - mix(0.80, 0.30, smoothstep(0.15, 0.85, wetness) * (0.55 + 0.45 * abs(mn.y)))) * step(0.05, wetness) * klar; hoehe += perle * 0.55; a *= 1.0 - perle * 0.12;
	vec3 n = normalize(ng + in_sicht(kr) * (1.0 - perle));
	if (z.px < 1.2) { n = relief(n, VERTEX, hoehe * (1.0 - smoothstep(0.5, 1.2, z.px))); }
	float ndk = clamp(dot(n, VIEW), 0.0, 1.0); vec3 R = reflect(-VIEW, n); float vd = verdeckt(R, ao); float ecke = length(fwidth(ng)); float eng = smoothstep(0.25, 0.9, ecke);
	NORMAL = n;
	NORMAL_MAP = vec3(clamp(vec2(0.5) + rel, vec2(0.0), vec2(1.0)), 1.0);
	float dicht = mix(0.42, 1.0, smoothstep(0.0, 0.85, ao));
	ALBEDO = a * mix(dicht, 1.0, 0.25);
	METALLIC = met;
	ROUGHNESS = clamp(mix(mix(ro, 0.62, matt), 0.9, truebe) - wetness * 0.12 + eng * 0.12 + kratz * 0.05, 0.12, 1.0);
	SPECULAR = mix(mix(mix(0.42, 0.60, glimmer), 0.42, matt), 0.25, max(max(s, film), nackt)) * mix(0.25, 1.0, ao) * mix(1.0, vd, 0.7) * (1.0 + kratz * 0.35);
	CLEARCOAT = klar * glanz_ao(ao, ndk, 0.05) * vd * (1.0 - eng * 0.55);
	CLEARCOAT_ROUGHNESS = clamp(0.24 + (h2.t.b - 0.5) * 0.10 + scheuer * 0.9 + film * 0.12 + smoothstep(0.35, 0.95, truebe) * 0.9 + flecken * 0.5 + eng * 0.6 - wetness * 0.15, 0.04, 1.0);
	EMISSION = glut * (1.0 - max(s, nackt));
	AO = ao * ao * 0.35 + ao * 0.65; AO_LIGHT_AFFECT = 0.45;
}
