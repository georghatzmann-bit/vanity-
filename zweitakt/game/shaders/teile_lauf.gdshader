shader_type spatial;
// Lauflicht-Blinker: 8 Segmente (COLOR.b = (i + 0.5) / 8), fuellt sich von innen nach aussen
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 farbe : source_color = vec3(0.90, 0.40, 0.06);
uniform vec3 schein : source_color = vec3(1.0, 0.46, 0.05);
uniform float fuellung = 0.0;                     // 0..1 = Segmente an
uniform float an = 0.0;
uniform float tag = 0.0;                          // schwaches Dauerlicht
void fragment() {
	float l = smoothstep(COLOR.b - 0.02, COLOR.b + 0.02, fuellung) * an; float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = farbe * mix(0.55, 1.0, COLOR.r) * 0.8; ROUGHNESS = 0.14; SPECULAR = 0.55; CLEARCOAT = 1.0; CLEARCOAT_ROUGHNESS = 0.03;
	EMISSION = farbe * 0.05 + schein * (l * 7.0 + tag * 0.55) * (0.35 + 0.65 * ndv * ndv); AO = COLOR.r;
}
