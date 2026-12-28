shader_type spatial;
// Leuchten des Rocks: jedes kleine Spiegelfeld glaenzt fuer sich. Ausgeschaltet spiegeln die Felder in ihrer Farbe, eingeschaltet strahlen die Felder am hellsten, die gerade zum Betrachter zeigen.
render_mode specular_schlick_ggx;
global uniform float night;
uniform vec4 farbe : source_color = vec4(0.8, 0.8, 0.82, 1.0);
uniform vec4 schein : source_color = vec4(1.0);
uniform float metall : hint_range(0, 1) = 0.8;
uniform float rauh : hint_range(0, 1) = 0.12;
uniform float hell = 0.0;
uniform float feld : hint_range(0, 1) = 0.75;                     // wie stark sich die Felder in der Helligkeit unterscheiden
void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0); float f = mix(1.0, 0.22 + 1.9 * pow(ndv, 9.0), feld);
	ALBEDO = farbe.rgb * mix(1.0, 0.55 + 0.6 * pow(ndv, 4.0), feld) * (1.0 - 0.75 * clamp(hell, 0.0, 1.0) * (1.0 - min(schein.g, schein.b)));   // farbiges Licht bleibt auch in der Sonne farbig
	 METALLIC = metall; ROUGHNESS = rauh; float bunt = 1.0 - min(schein.g, schein.b); EMISSION = schein.rgb * hell * f * mix(1.0, 0.60, night * bunt);   // nachts reicht weniger, sonst bleicht Rot aus
}
