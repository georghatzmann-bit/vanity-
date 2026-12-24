shader_type spatial;
// Ueberzug fuer heisse Teile (Palettennummer 14 "heiss"): gluehen von Dunkelrot bis Orange
render_mode cull_back, unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float kraft = 0.0;
varying flat float heiss;
void vertex() { heiss = abs(COLOR.a * 255.0 - 14.0) < 0.5 ? 1.0 : 0.0; if (heiss < 0.5 || kraft < 0.01) { VERTEX = vec3(0.0); } }
void fragment() {
	if (heiss < 0.5) { discard; }
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float k = kraft * mix(0.45, 1.0, COLOR.r) * mix(1.0, 0.6, COLOR.b);
	ALBEDO = mix(vec3(0.55, 0.012, 0.0), vec3(1.0, 0.22, 0.02), smoothstep(0.35, 1.0, k)) * k * k * 3.0 * mix(0.6, 1.0, ndv); ALPHA = 1.0;
}
