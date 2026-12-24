shader_type spatial;
// Leuchtende Flächen der Spätschicht (LED-Waben, Neonröhren, Glühlampen): Farbe steckt im Netz, Stärke stellt spaetschicht.gd je Gruppe.
render_mode cull_back, shadows_disabled, ambient_light_disabled;
uniform float staerke = 1.0;
uniform float kern = 0.0;                  // Neonröhre: heller Kern, farbiger Rand
void fragment() {
	float n = clamp(dot(NORMAL, VIEW), 0.0, 1.0); vec3 c = COLOR.rgb;
	vec3 k = mix(c, vec3(max(c.r, max(c.g, c.b))), kern * smoothstep(.45, 1.0, n) * .75);
	ALBEDO = c * .25 + .02; ROUGHNESS = .25; EMISSION = k * staerke;
}
