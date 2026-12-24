shader_type spatial;
// Kleine gebaute Gegenstaende (Pakete, Kisten, Zeitungen, Schrott): Eckpunktfarbe (sRGB), Alpha = Glanz; leichte Fasern und Abnutzung im Objektraum.
global uniform float wetness;
uniform float rost = 0.0;
uniform vec3 grund : source_color = vec3(1.0);
uniform float fest = -1.0;                                           // >= 0: Eckpunktfarbe nicht benutzen (Moped-Modelle speichern dort Masken), Wert = Glanz
varying vec3 op;
varying vec3 on;
float h3(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) { vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y), mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z); }
void vertex() { op = VERTEX; on = NORMAL; }
void fragment() {
	vec4 ec = fest < 0.0 ? clamp(COLOR, 0.0, 1.0) : vec4(vec3(1.0), fest);
	vec3 c = pow(ec.rgb, vec3(2.2)) * grund; float gl = ec.a;
	float weit = clamp(1.0 - length(VERTEX) / 26.0, 0.0, 1.0);
	float faser = n3(op * vec3(420.0, 90.0, 420.0)) * .5 + n3(op * vec3(60.0)) * .5;
	float dreck = smoothstep(.45, .8, n3(op * 14.0) * .6 + n3(op * 47.0) * .4);
	c *= mix(1.0, .84 + faser * .3, weit * (1.0 - gl * .8)); c = mix(c, c * vec3(.72, .67, .60), dreck * .30 * (1.0 - gl * .5));
	float metall = step(.885, gl) * step(max(max(ec.r, ec.g), ec.b) - min(min(ec.r, ec.g), ec.b), .10);
	// Rost: dichte Flecken mit dunklem Rand, darunter bleibt mattes altes Metall; Flugrost faerbt den Rest nur leicht
	float rn = n3(op * 19.0) * .52 + n3(op * 64.0) * .30 + n3(op * 190.0) * .18; float r = clamp(rost * 1.35, 0.0, 1.0) * smoothstep(.62 - rost * .34, .80 - rost * .34, rn);
	vec3 rf = mix(vec3(.105, .036, .016), vec3(.33, .125, .032), smoothstep(.30, .72, n3(op * 44.0) * .6 + n3(op * 130.0) * .4)); c = mix(c * mix(vec3(1.0), vec3(.86, .66, .50), rost * .6), rf, r); metall *= 1.0 - max(r, rost * .55);
	ALBEDO = c; METALLIC = metall; ROUGHNESS = clamp(mix(mix(.88, .20, gl), .92, r) + (faser - .5) * .12 - wetness * .25, .06, 1.0); SPECULAR = .45;
}
