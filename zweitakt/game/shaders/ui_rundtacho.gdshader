shader_type canvas_item;
// Runder Drehzahlmesser (ui/tacho.gd): Striche, roter Bereich, Zeiger, Tank- oder Akkubogen, Druckbogen (Nitro). Alles gerechnet, dadurch in jeder Groesse scharf. Kein Rand, kein Glanz.
uniform float seite = 420.;              // Kantenlaenge des Feldes in Bildpunkten der Anzeige, Mitte = Drehpunkt
uniform float R = 156.;                  // Aussenkante der Striche
uniform float a0 = -2.443;               // Winkel bei 0 und am Ende (0 = oben, im Uhrzeigersinn)
uniform float a1 = 1.745;
uniform float teile = 8.;                // grosse Striche (Tausender)
uniform float unter = 5.;                // Schritte dazwischen
uniform float rot_ab = .9;               // ab hier roter Bereich, ueber 1 = keiner
uniform float nadel = 0.;                // 0..1 Stellung des Zeigers (darf leicht ueberschwingen)
uniform float voll = 0.;                 // 1 = am Begrenzer: der rote Bereich leuchtet
uniform float tank = -1.;                // 0..1, -1 = keiner
uniform float knapp = 0.;                // 1 = Reserve oder Akku fast leer: Bogen rot
uniform float druck = -1.;               // 0..1 Nitro, Rakete, Duese, -1 = nicht eingebaut
uniform float grund = .46;               // wie dunkel es hinter dem Tacho wird
uniform float ecke = 1.;                 // 1 = unten rechts steht der Gang: auch dort dunkel
uniform vec4 papier : source_color = vec4(.965, .953, .918, 1.);
uniform vec4 rot : source_color = vec4(.898, .204, .114, 1.);
float innen(float d, float w) { return clamp(.5 - d / w, 0., 1.); }          // d < 0 = drin, w = ein Bildpunkt
float bogen(float r, float a, float r0, float r1, float von, float bis, float w) { return innen(max(r0 - r, r - r1), w) * innen(max(von - a, a - bis) * r, w); }
void fragment() {
	vec2 p = (UV - .5) * seite; float w = fwidth(p.x); float r = max(length(p), 1.); float a = atan(p.x, -p.y); vec3 russ = vec3(.047, .043, .031);
	float s = grund * (1. - smoothstep(R - 8., R + 38., r)); float bei = max(smoothstep(a0 - .22, a0 - .04, a) * (1. - smoothstep(a1 + .02, a1 + .24, a)), step(0., tank) * smoothstep(2.44, 2.62, abs(a))); s = max(s, grund * 1.22 * exp(-pow((r - R + 6.) / 24., 2.)) * bei);
	s = max(s, ecke * grund * 1.15 * exp(-pow(length(p - vec2(117., 113.)) / 58., 4.)));
	// Striche: der naechste zaehlt
	float n = teile * unter; float x = (a - a0) / (a1 - a0); float i = clamp(round(x * n), 0., n); float da = a - mix(a0, a1, i / n); bool gross = mod(i + .5, unter) < 1.;
	float q = abs(r * sin(da)) + step(1.6, abs(da)) * 99.; float st = innen(q - (gross ? 2.5 : 1.35), w) * innen(max(r - R, (gross ? R - 22. : R - 11.) - r), w);
	bool r_ = i / n >= rot_ab - .001; float an = step(i / n, nadel + .004); float hell = r_ ? mix(.92, 1., max(voll, an)) : mix(gross ? .74 : .46, 1., an); vec3 f = r_ ? rot.rgb : papier.rgb; float d = st * hell;
	float rb = bogen(r, a, R + 4., R + 9., mix(a0, a1, rot_ab), a1 + .016, w) * step(rot_ab, 1.); rb = max(rb, bogen(r, a, R - 22., R + 9., mix(a0, a1, rot_ab), a1 + .016, w) * voll * .55 * step(rot_ab, 1.)); f = mix(f, rot.rgb, step(d, rb)); d = max(d, rb);
	// Tank: unten im selben Kreis, von links nach rechts
	if (tank >= 0.) { float u = 3.14159 - abs(a); float l = a < 0. ? -u : u; float h = .50; float bo = innen(max(R - 8. - r, r - R), w) * innen((abs(l) - h) * r, w); float g = step(l, mix(-h, h, tank)); vec3 tf = mix(papier.rgb, rot.rgb, knapp * g); d = max(d, bo * mix(.36, 1., g)); f = mix(f, tf, step(.001, bo)); }
	if (druck >= 0.) { float bo = bogen(r, a, R + 14., R + 20., -2.443, -.35, w); float g = step(a, mix(-2.443, -.35, druck)); d = max(d, bo * mix(.36, 1., g)); f = mix(f, papier.rgb, step(.001, bo)); s = max(s, .5 * exp(-pow((r - R - 17.) / 9., 2.)) * step(-2.5, a) * step(a, -.29)); }
	// Zeiger: beginnt neben der Zahl, laeuft schmal zu, feine dunkle Kante
	float z = mix(a0, a1, nadel); vec2 ri = vec2(sin(z), -cos(z)); float la = dot(p, ri); float qu = abs(dot(p, vec2(-ri.y, ri.x))); float br = mix(5.6, 1.9, clamp((la - 86.) / (R + 2. - 86.), 0., 1.));
	float ze = innen(qu - br, w) * innen(max(86. - la, la - R - 3.), w); float ka = innen(qu - br - 2.2, w * 2.4) * innen(max(84. - la, la - R - 5.), w * 2.4) * .72;
	s = max(s, ka); d *= 1. - ka; f = mix(f, papier.rgb, step(.001, ze)); d = max(d, ze);
	float g = d + s * (1. - d); COLOR = vec4(mix(russ, f, d / max(g, .001)), g) * vec4(1., 1., 1., COLOR.a);
}
