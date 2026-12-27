shader_type spatial;
// Haut und kurzes Fell von Fabians Hund (scripts/life/hund_leib.gd). Farbe a = Rauheit (Nase und Lefzen glaenzen). COLOR.rgb = Schatten in den Falten
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D huegel : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool glatt = false;                                  // mittlere und ferne Stufe: ohne Bumps
uniform float nass : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec4 t = texture(farbe, UV); vec3 k = COLOR.rgb;
	vec3 n = normalize(NORMAL); vec3 dp1 = dFdx(VERTEX), dp2 = dFdy(VERTEX); vec2 d1 = dFdx(UV), d2 = dFdy(UV);            // Tangenten aus dem Bild selbst
	vec3 a = cross(dp2, n), b = cross(n, dp1); vec3 tt = a * d1.x + b * d2.x, bb = a * d1.y + b * d2.y; float m = inversesqrt(max(max(dot(tt, tt), dot(bb, bb)), 1e-12));
	vec3 h = texture(huegel, UV).xyz * 2.0 - 1.0; h.z = sqrt(max(0.0, 1.0 - dot(h.xy, h.xy)));
	if (!glatt) NORMAL = normalize(tt * m * h.x * 0.55 - bb * m * h.y * 0.55 + n * h.z);
	float fell = smoothstep(0.6, 0.8, t.a);
	ALBEDO = t.rgb * k * mix(1.0, 0.6, nass * fell); ROUGHNESS = mix(t.a, 0.45, nass * fell); SPECULAR = mix(0.5, 0.25, fell); RIM = 0.35 * fell; RIM_TINT = 0.7; AO = k.g; AO_LIGHT_AFFECT = 0.25;
}
