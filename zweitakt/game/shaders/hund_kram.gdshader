shader_type spatial;
// Augen, Zaehne, Zunge, Halsband: Farbe je Punkt, UV = (Rauheit, Metall)
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
vec3 linear(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }
void fragment() { ALBEDO = linear(COLOR.rgb); ROUGHNESS = UV.x; METALLIC = UV.y; SPECULAR = 0.5;
	if (UV.x < 0.1) { ROUGHNESS = 0.14; SPECULAR = 0.3; AO = 0.55; AO_LIGHT_AFFECT = 0.0; EMISSION = ALBEDO * 0.30; } }          // Auge: feucht, aber kein Spiegel fuer den ganzen Himmel; die Iris leuchtet etwas von innen
