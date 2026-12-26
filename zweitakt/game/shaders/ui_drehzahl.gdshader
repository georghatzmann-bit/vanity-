shader_type canvas_item;
// Drehzahl als 46 schraege Striche. Die Hoehe jedes Strichs kommt aus der Leistungskurve des eingebauten Motors (tacho.gd _kurve).
const int N = 46;
uniform float h[46];
uniform float dreh = 0.;                 // 0..1 gefuellt
uniform float rot_ab = .9;               // ab hier roter Bereich
uniform float voll = 0.;                 // 1 = Drehzahlbegrenzer: der rote Bereich steht ganz da
uniform vec4 papier : source_color = vec4(.965, .953, .918, 1.);
uniform vec4 rot : source_color = vec4(.898, .204, .114, 1.);
uniform vec2 gr = vec2(474., 72.);       // Groesse des Feldes in Bildpunkten der Anzeige: 452 breit, 62 hoch, Rest fuer Schraege und Schatten
uniform float schraege = .194;
float strich(vec2 p, out float i) {      // p.y = 0 unten; Deckung 0..1
	float x = p.x - p.y * schraege; float w = 452. / float(N); i = floor(x / w); float weich = fwidth(p.x) * .75;
	if (i < 0. || i >= float(N)) return 0.;
	float f = x - i * w; float ho = h[int(i)] * 62.;
	return smoothstep(-weich, weich, f) * (1. - smoothstep(6.6 - weich, 6.6 + weich, f)) * smoothstep(-weich, weich, p.y) * (1. - smoothstep(ho - weich, ho + weich, p.y));
}
void fragment() {
	vec2 p = vec2(UV.x * gr.x - 3., (1. - UV.y) * gr.y - 6.); float i; float a = strich(p, i); float wo = (i + 1.) / float(N); bool r = wo > rot_ab;
	float an = step(i / float(N), dreh - .008); if (r) an = max(an, voll);
	vec4 c = r ? rot : papier; c.a = a * mix(r ? .55 : .36, 1., an);
	float j; float s = max(strich(p + vec2(-1.5, 2.5), j), strich(p + vec2(1.5, 1.), j) * .8) * .42; float g = c.a + s * (1. - c.a);
	COLOR = vec4(mix(vec3(.047, .043, .031), c.rgb, c.a / max(g, .001)), g) * vec4(1., 1., 1., COLOR.a);
}
