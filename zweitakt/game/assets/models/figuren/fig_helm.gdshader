shader_type spatial;
// Helmschale: Klarlack ueber Farbe. Grundfarbe (neutrale, helle Flaechen) und Streifen (bunte Flaechen) lassen sich getrennt umfaerben.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 farbe : source_color = vec4(1.0, 1.0, 1.0, 0.0);   // a = 1: Grundfarbe ersetzen
uniform vec4 farbe2 : source_color = vec4(1.0, 1.0, 1.0, 0.0);  // a = 1: Streifen ersetzen
uniform float metallisch = 0.0;
uniform float matt = 0.0;
void fragment() {
	vec3 a = texture(tex_a, UV).rgb;
	float l = dot(a, vec3(0.2126, 0.7152, 0.0722));
	float bunt = smoothstep(0.30, 0.62, distance(a / (l + 0.004), vec3(1.063, 0.985, 0.835)));
	float hell = smoothstep(0.10, 0.30, l) * (1.0 - bunt); // Schrift und Kanten bleiben dunkel
	a = mix(a, farbe.rgb * clamp(l / 0.70, 0.0, 1.25), farbe.a * hell);
	a = mix(a, farbe2.rgb * clamp(l / 0.22, 0.55, 1.5), farbe2.a * bunt);
	ALBEDO = a;
	METALLIC = metallisch * (hell + bunt) * 0.55;
	ROUGHNESS = mix(0.34, 0.62, matt); SPECULAR = 0.5;
	CLEARCOAT = 1.0 - matt * 0.9; CLEARCOAT_ROUGHNESS = mix(0.035, 0.4, matt);
}
