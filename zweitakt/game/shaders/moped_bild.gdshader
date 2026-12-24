shader_type spatial;
// Bedruckte Flaechen: Tacho-Zifferblatt, Kennzeichen
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 ausschnitt = vec4(1.0, 1.0, 0.0, 0.0);
uniform float an = 0.0;
uniform vec3 schein : source_color = vec3(1.0, 0.86, 0.58);
uniform float rauh = 0.45;
uniform float alter = 0.30;
uniform float gilb = 0.0;                        // Zifferblatt: helle Farbe vergilbt mit dem Alter, am Rand staerker, Schwarz graut aus

void fragment() {
	vec2 u = clamp(UV, vec2(0.004), vec2(0.996)); vec3 t = texture(bild, u * ausschnitt.xy + ausschnitt.zw).rgb;
	float g = gilb * clamp(0.35 + alter, 0.0, 1.0); float rand = smoothstep(0.25, 0.5, length(u - 0.5));
	vec3 a = t * mix(vec3(1.0), vec3(0.96, 0.86, 0.62), g * mix(0.45, 1.0, rand)); a = mix(a, a + vec3(0.016, 0.015, 0.013), g);
	ALBEDO = a * mix(0.6, 1.0, COLOR.r);
	ROUGHNESS = rauh; SPECULAR = 0.5 * mix(0.3, 1.0, COLOR.r);
	EMISSION = t * t * schein * an;
	AO = COLOR.r;
}
