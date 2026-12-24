shader_type spatial;
// Kruemmer glueht bei Volllast: Dunkelrot bis Orange, am Auslass am staerksten. Ueberzug (material_overlay), nur eingehaengt, solange er heiss ist.
render_mode cull_back, unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float kraft = 0.0;
uniform vec3 mitte = vec3(0.0);                // Auslass in Knotenkoordinaten
uniform float reichweite = 0.30;
varying float naehe;
void vertex() { naehe = 1.0 - smoothstep(0.02, reichweite * mix(0.45, 1.0, kraft), distance(VERTEX, mitte)); if (abs(COLOR.a * 255.0 - 26.0) < 0.5) { naehe *= 0.35; } }
void fragment() {
	float k = kraft * naehe; if (k < 0.01) { discard; }
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(vec3(0.42, 0.010, 0.0), vec3(1.0, 0.15, 0.010), smoothstep(0.30, 0.95, k)) * k * k * 0.85 * mix(0.55, 1.0, ndv) * mix(0.5, 1.0, COLOR.r); ALPHA = 1.0;
}
