// ZWEITAKT Gebaeude: gemeinsame Funktionen und Materialfelder (tools/bake_buildings_tex.py)
global uniform float night;
global uniform float wetness;
uniform sampler2DArray t_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray t_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray t_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dachatlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Luftbildfarbe der Ziegel ohne Farbstich: gruene Flecken (Baumkronen, Schatten) und Lila (blauer Himmel) gibt es auf Ziegeln nicht
vec3 ziegelton(vec3 c) { float g = mix(c.g, min(c.g, c.r * .97), smoothstep(.96, 1.16, c.r / max(c.g, 1e-4))); return mix(c, vec3(max(c.r, c.g * .98), g, min(c.b, g * 1.03)), .88); }
const vec2 KACHEL[16] = vec2[16](vec2(1.0), vec2(1.2), vec2(3.0), vec2(2.0), vec2(2.0), vec2(1.57), vec2(1.0), vec2(2.71), vec2(0.8), vec2(1.0), vec2(1.2), vec2(1.2, 1.36), vec2(1.08, 0.99), vec2(1.2, 1.36), vec2(1.6), vec2(2.0));
float h11(float p) { p = fract(p * .1031); p *= p + 33.33; p *= p + p; return fract(p); }
float h21(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return vn(p) * .5 + vn(p * 2.03 + 7.1) * .28 + vn(p * 4.1 + 3.3) * .15 + vn(p * 8.3) * .07; }
vec3 s2l(vec3 c) { return mix(pow((c + .055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(.04045))); }
vec3 warm(float s) { return mix(vec3(1.0, .62, .27), mix(vec3(1.0, .78, .48), vec3(.80, .90, 1.0), step(.86, s)), step(.35, s)); }
// Fensterzustand - Nah- und Fernstufe muessen dasselbe Ergebnis liefern, sonst springen Lichter und Vorhaenge beim Wechsel
float q8(float s) { return floor(s * 255. + .5) / 255.; }
uniform float stunde = 21.0;   // Uhrzeit im Spiel (buildings.gd)
// Wer ist wach? Jedes Fenster hat seine eigene Zeit: abends an, zwischendurch mal aus, einer nach dem anderen ins Bett, morgens wieder an. Laeden: bis 20 Uhr hell, danach nur noch bei manchen die Auslage
float licht_an(float s, bool laden) {
	float d = smoothstep(.02, .35, night), h = stunde < 12. ? stunde + 24. : stunde, z = h11(s * 13.7 + .37); if (d <= 0.) return 0.;
	if (laden) return d * (h < 20.1 || h > 31.2 ? 1. : h < 23. ? .30 : .0);      // alle Scheiben eines Ladens gleich: bis 20 Uhr hell, bis 23 Uhr nur die Auslage
	float bett = 21.9 + 4.2 * z * z + .5 * h11(s * 4.1), auf = 29.3 + 2.2 * h11(s * 23.1 + 5.);
	float da = step(h11(s * 29.3 + 1.7), h < 26. ? .60 : .42), wach = max(step(h, bett), step(auf, h)); float pause = step(.30, h11(s * 6.1 + floor(h * 1.4 + s * 9.) * 3.7));      // Zimmer, in denen gerade keiner ist
	return d * max(da * wach * pause, step(h11(s * 41.9 + 7.), .04));      // vier von hundert lassen es die ganze Nacht an
}
// Laeden haben auch am Tag Licht an (Ladenzeit 7:30 bis 20 Uhr)
float laden_tag() { return step(7.5, stunde) * step(stunde, 20.) * (1. - smoothstep(.02, .35, night)); }
// Knall in der Naehe: nach und nach geht in ein paar Haeusern das Licht an und spaeter wieder aus. x, z, Umkreis, Sekunden seit dem Knall (scripts/fx/knall.gd)
uniform vec4 weckt = vec4(0.0);
float licht_weckt(float s, vec2 p) { if (weckt.z < 1. || night < .3) return 0.; float d = distance(p, weckt.xy); if (d > weckt.z) return 0.; float h = h11(s * 7.7 + 1.3); return step(h11(s * 3.9 + .7), .42 * (1. - .6 * d / weckt.z)) * step(.9 + d * .012 + h * 5., weckt.w) * step(weckt.w, 70. + h * 60.); }
float licht_kraft(float s) { return .7 + .8 * h11(s * 9.9); }
// Vorhang, Gardine, Rollo hinter der Scheibe. q = Stelle auf der Stoffebene in m (0 = Fenstermitte unten), sz = Fenstergroesse. rgb = Stoff mit Falten, a = Deckung
// Art je Fenster: 32 % Schals an den Seiten, 14 % durchsichtige Gardine, 9 % Scheibengardine unten, 13 % Rollo halb unten, 7 % zu, sonst freier Blick
vec4 stoff(vec2 q, vec2 sz, float s, float unscharf) {
	float a = h11(s * 17.9 + 2.), s2 = h11(s * 91.7 + 3.), s3 = h11(s * 33.1 + 5.), xr = abs(q.x / sz.x * 2.), yr = q.y / sz.y, fein = clamp(1.4 - unscharf * 26., 0., 1.);
	float ph = q.x * 58. + 2.6 * sin(q.x * 9. + s * 40.) + .8 * sin(q.y * 2.3 + q.x * 5. + s * 11.), fa = mix(.80, .52 + .48 * pow(.5 + .5 * sin(ph), .7), fein) * mix(.86, 1., smoothstep(1., .75, yr));
	vec3 hell = mix(vec3(.80, .78, .72), vec3(.74, .75, .74), s2), bunt = s3 < .30 ? vec3(.40, .33, .25) : s3 < .48 ? vec3(.34, .13, .10) : s3 < .62 ? vec3(.16, .21, .27) : s3 < .74 ? vec3(.26, .29, .20) : hell * .92;
	if (a < .32) { float b = .50 + .30 * s2 + .05 * sin(yr * 4. + s * 7.) + .10 * (yr - .5); return vec4(bunt * fa, smoothstep(b - .01 - unscharf, b + .01 + unscharf, xr)); }
	if (a < .46) return vec4(hell * mix(fa, 1., .25), mix(.50, .74, fa) * (.92 + .08 * step(.06, yr)));
	if (a < .55) { float o = .40 + .16 * s2; return vec4(hell * mix(fa, 1., .3) * mix(1., .72, smoothstep(o - .035, o - .02, yr)), .86 * (1. - smoothstep(o - unscharf, o + unscharf, yr))); }
	if (a < .68) { float u = .30 + .60 * s2; vec3 c = s3 < .5 ? hell * .95 : mix(vec3(.46, .44, .41), bunt, .35); float l = fract(q.y * 26.); return vec4(c * mix(.92, .84 + .16 * smoothstep(.0, .25, l), fein) * mix(.62, 1., smoothstep(.0, .022, q.y - u * sz.y)), smoothstep(u - unscharf, u + unscharf, yr)); }
	if (a < .75) return vec4(bunt * fa, 1.);
	return vec4(0.);
}
