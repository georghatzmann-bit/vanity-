shader_type spatial;
// Ueberzug fuer heisse Teile (Palettennummer 14 "heiss"): gluehen von Dunkelrot bis Orange
render_mode cull_back, unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float kraft = 0.0;
varying flat float heiss;
void vertex() { heiss = abs(COLOR.a * 255.0 - 14.0) < 0.5 ? 1.0 : 0.0; if (heiss < 0.5 || kraft < 0.01) { VERTEX = vec3(0.0); } }
void fragment() {
	if (heiss < 0.5) { discard; }
	// COLOR.b = Hitze (0 kuehl .. 1 direkt am Feuer): das Ende gluet zuerst und am hellsten. Deckend gemischt, damit Stahl im Sonnenlicht nicht rosa auslaeuft
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float k = kraft * mix(0.55, 1.0, COLOR.r) * mix(0.30, 1.0, COLOR.b);
	vec3 c = mix(vec3(0.30, 0.004, 0.0), vec3(0.90, 0.055, 0.002), smoothstep(0.30, 0.90, k)); c = mix(c, vec3(1.0, 0.24, 0.02), smoothstep(0.86, 1.0, k) * 0.7);
	ALBEDO = c * mix(0.22, 1.25, k * k) * mix(0.55, 1.0, ndv); ALPHA = smoothstep(0.02, 0.65, k) * 0.88;
}
