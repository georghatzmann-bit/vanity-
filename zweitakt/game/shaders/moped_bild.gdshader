shader_type spatial;
// Bedruckte Flaechen: Tacho-Zifferblatt, Kennzeichen
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 ausschnitt = vec4(1.0, 1.0, 0.0, 0.0);
uniform float an = 0.0;
uniform vec3 schein : source_color = vec3(1.0, 0.86, 0.58);
uniform float rauh = 0.45;

void fragment() {
	vec3 t = texture(bild, clamp(UV, vec2(0.004), vec2(0.996)) * ausschnitt.xy + ausschnitt.zw).rgb;
	ALBEDO = t * mix(0.6, 1.0, COLOR.r);
	ROUGHNESS = rauh;
	EMISSION = t * t * schein * an;
	AO = COLOR.r;
}
