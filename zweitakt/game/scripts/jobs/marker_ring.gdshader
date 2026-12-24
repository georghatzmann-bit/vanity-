shader_type spatial;
// Bodenring: scharfe duenne Linie, laufende Striche, weicher Schein nach innen, Fortschritt als gefuellter Bogen. UV = (Winkel 0..1, Radius 0..1)
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;
global uniform float night;
uniform vec3 farbe : source_color = vec3(1.0, .7, .2);
uniform float kraft = 1.0;
uniform float radius = 5.5;
uniform float fuell = 0.0;
uniform float gut = 0.0;
uniform float vor = .035;                                        // so weit rueckt der Ring zum Auge hin (Bodennetz im Feld ist groeber als die Hoehenkarte)
float band(float d, float b) { float w = fwidth(d); return 1.0 - smoothstep(b - w, b + w, abs(d)); }
void vertex() { VERTEX = (inverse(MODEL_MATRIX) * vec4((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz) * vor, 1.0)).xyz; }
void fragment() {
	float r = UV.y * radius; float w = UV.x;
	float R = radius * .965;
	float linie = band(r - R, .045);
	float n = floor(radius * 4.0) * 2.0; float strich = smoothstep(.0, .06, abs(fract(w * n * .5 + TIME * .06) - .5) - .17);
	float innen = band(r - (R - .30), .055) * strich * .65;
	float schein = pow(clamp(r / R, 0.0, 1.0), 5.0) * .20 * step(r, R) + .035 * step(r, R);
	float bogen = step(w, fuell) * (band(r - (R - .30), .11) + step(r, R) * .16);
	float puls = exp(-pow((r / R - fract(TIME * .35)) * 7.0, 2.0)) * .13 * step(r, R);
	vec3 f = mix(farbe, vec3(.25, 1.0, .35), gut);
	float a = max(max(linie * .92, innen), max(bogen, schein + puls)) + gut * .35 * step(r, R);
	ALBEDO = mix(f, vec3(1.0), linie * .25 + bogen * .2) * mix(1.25, .72, night);
	ALPHA = clamp(a * kraft * mix(1.3, .6, night), 0.0, .95) * (1.0 - smoothstep(110.0, 160.0, -VERTEX.z));
}
