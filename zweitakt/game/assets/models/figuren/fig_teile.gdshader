shader_type spatial;
// Kleinteile ohne Textur: COLOR.rgb = Farbe (linear), COLOR.a = Rauheit/2 (+ .5 wenn kein Metall)
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
void fragment() {
	float metall = step(COLOR.a, 0.4999);
	ALBEDO = COLOR.rgb;
	METALLIC = metall;
	ROUGHNESS = clamp((COLOR.a - 0.5 * (1.0 - metall)) * 2.0, 0.05, 1.0);
	SPECULAR = 0.45;
}
