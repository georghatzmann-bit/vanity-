// SPIEGELUNG VON HEIMSHEIM fuer Glas, Lack, Wasser: echter Himmel mit Wolken (scripts/fx/spiegel.gd rechnet ihn klein nach) und echte Umgebung
// (Umfeldkarte aus tools/bake_buildings_umfeld.py: Hoehe und Farbe der ganzen Stadt, 2 m je Punkt). Ein Strahl laeuft in wenigen Schritten ueber die Karte:
// darueber Himmel, sonst Dach, Hauswand mit Fenstern, Baum, Strasse. Benutzen:
//   #include "res://shaders/spiegel.gdshaderinc"
//   RADIANCE = vec4(spiegelung(ort_welt + normale_welt * 2.2, normalize(richtung_welt)), 1.0);      ersetzt das graue Himmelsbild der Engine, Fresnel macht die Engine
// und das Material einmal mit Spiegel.anmelden(material) eintragen (preload("res://scripts/fx/spiegel.gd")). Ohne Anmeldung kommt nur ein einfacher Himmelsverlauf.
uniform sampler2D sp_hoch : filter_linear, repeat_disable, hint_default_black;       // Spielhoehe in m
uniform sampler2D sp_farbe : source_color, filter_linear_mipmap, repeat_disable;     // Farbe, Alpha 1 Haus, .5 Baum, 0 Boden
uniform sampler2D sp_himmel : filter_linear, repeat_disable, hint_default_black;     // Himmel linear, Karte wie das Wolkenbild (sky_grund)
uniform int sp_schritte = 0;                                                         // 0 = nur Himmel und dunkler Horizont
uniform bool sp_bild = false;
uniform vec3 sp_zenit = vec3(.13, .22, .42);
uniform vec3 sp_rand = vec3(.42, .50, .58);
uniform vec3 sp_grund = vec3(.10, .10, .09);                                         // Licht auf Flaechen im Schatten (Umgebung)
uniform vec3 sp_sonne = vec3(.4, .7, .3);
uniform vec3 sp_licht = vec3(1.5);                                                   // Sonnenlicht auf eine Flaeche (linear)
vec2 sp_karte(vec3 d) {                                                              // = karte_uv in sky_grund.gdshaderinc
	float x = atan(max(d.y, 0.), length(d.xz)) / 1.5707963, r = 1. - x * (1.42 - .42 * x); vec2 s;
	if (abs(d.x) >= abs(d.z)) { s.x = d.x < 0. ? -r : r; s.y = s.x * 1.2732395 * atan(d.z / (abs(d.x) < 1e-6 ? 1e-6 : d.x)); }
	else { s.y = d.z < 0. ? -r : r; s.x = s.y * 1.2732395 * atan(d.x / d.z); }
	return s * .5 + .5;
}
vec3 spiegel_himmel(vec3 d) { return sp_bild ? textureLod(sp_himmel, clamp(sp_karte(d), .002, .998), 0.).rgb : mix(sp_rand, mix(vec3(dot(sp_zenit, vec3(.3, .5, .2))), sp_zenit, .6), sqrt(clamp(d.y, 0., 1.)) * .85); }
float sp_z(vec2 p) { p = fract(p * vec2(.1031, .1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
float sp_rausch(vec2 p) { vec2 i = floor(p), f = fract(p); f *= f * (3. - 2. * f); return mix(mix(sp_z(i), sp_z(i + vec2(1., 0.)), f.x), mix(sp_z(i + vec2(0., 1.)), sp_z(i + 1.), f.x), f.y); }
vec2 sp_uv(vec2 xz) { return (xz + vec2(1536., 2048.)) / vec2(3072., 4096.); }
// o = Ort in der Welt (bei Hauswaenden 2 m vor der Wand, sonst trifft der Strahl das eigene Haus), r = Richtung (Laenge 1)
vec3 spiegelung(vec3 o, vec3 r) {
	float l = max(length(r.xz), 1e-3); vec2 d = r.xz / l; float s = r.y / l; vec3 himmel = spiegel_himmel(vec3(r.x, max(r.y, .012), r.z));
	if (sp_schritte < 1) return mix(sp_grund * mix(.35, .75, smoothstep(-.05, .10, s)), himmel, smoothstep(.16, .52, s));      // ohne Karte: unten Strasse, darueber etwa eine Hausreihe, dann Himmel
	float t = 1., v = 0., k = pow(58., 1. / float(sp_schritte)), rand = 1e3; bool da = false;
	for (int i = 0; i < sp_schritte; i++) {
		float h = textureLod(sp_hoch, sp_uv(o.xz + d * t), 0.).r - (o.y + s * t); if (h > 0.) { da = true; break; }
		rand = min(rand, -h / t); v = t; t *= k;
	}
	if (!da) return himmel;
	for (int i = 0; i < 4; i++) { float m = (v + t) * .5; if (textureLod(sp_hoch, sp_uv(o.xz + d * m), 0.).r > o.y + s * m) t = m; else v = m; }
	vec2 p = o.xz + d * t; float y = o.y + s * t; vec2 q = sp_uv(p); vec4 f = textureLod(sp_farbe, sp_uv(p + d * .6), .5);
	float hier = textureLod(sp_hoch, sp_uv(p + d * 1.5), 0.).r, hx = textureLod(sp_hoch, q + vec2(1. / 1536., 0.), 0.).r - textureLod(sp_hoch, q - vec2(1. / 1536., 0.), 0.).r, hz = textureLod(sp_hoch, q + vec2(0., 1. / 2048.), 0.).r - textureLod(sp_hoch, q - vec2(0., 1. / 2048.), 0.).r;
	vec3 n = normalize(vec3(-hx, 4., -hz)); bool haus = f.a > .7, wand = haus && y < hier - .7 && n.y < .75; if (wand) n = normalize(vec3(n.x, 0., n.z));
	// Schatten: steht auf dem Weg zur Sonne etwas im Weg? Zwei Stichproben reichen fuer das kleine Bild im Glas
	vec3 a = vec3(p.x, y + .4, p.y) + n * 1.6; float sh = 1.; for (int i = 0; i < 2; i++) { float w = i == 0 ? 4. : 10.; vec3 b = a + sp_sonne * w; sh *= smoothstep(1.2, -.6, textureLod(sp_hoch, sp_uv(b.xz), 0.).r - b.y); }
	vec3 c = f.rgb;
	if (wand) {      // Fensterreihen auf der Wand gegenueber; Wandrichtung in groben Stufen, sonst zerlaufen sie auf der 2-m-Karte
		float wi = round(atan(n.z, n.x) / .2618) * .2618; c = max(c, vec3(.16)); vec2 e = vec2(dot(p, vec2(-sin(wi), cos(wi))) / 2.7, (y + 40.) / 2.75), z = fract(e), w = vec2(.035) + t * .004;
		vec2 g = smoothstep(vec2(.31) - w, vec2(.31) + w, z) * (1. - smoothstep(vec2(.69, .76) - w, vec2(.69, .76) + w, z)); c = mix(c, vec3(.07, .08, .09), g.x * g.y * step(.25, sp_z(floor(e))) * .7);
	} else if (f.a > .3 && !haus) {      // Baum: Laub hat Licht und Loecher und ist nicht giftgruen
		float b = sp_rausch(vec2(p.x + p.y, y * 1.2) * 1.7) * .6 + sp_rausch(vec2(p.x - p.y, y) * 4.3) * .4; c = mix(c, vec3(dot(c, vec3(.33))), .45) * vec3(.74, .84, .58) * (.45 + 1.1 * b);
	} else c = mix(c, vec3(dot(c, vec3(.33))), .25) * (.80 + .40 * sp_rausch(p * 1.9));
	vec3 li = sp_grund * mix(.55, 1., n.y) + sp_licht * max(dot(n, sp_sonne), 0.) * sh;
	return mix(c * li, himmel, smoothstep(20., 70., t) * .22);
}
