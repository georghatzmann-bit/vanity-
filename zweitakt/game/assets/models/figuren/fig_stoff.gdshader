shader_type spatial;
// Kleidung: Schnittmuster-UV in Metern. Grosse Falten aus zwei Normalmaps (stehend/sitzend), Gewebe als Feinkachel, Flattern im Fahrtwind.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_ns : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_m : filter_linear_mipmap_anisotropic, repeat_disable; // R AO stehend, G AO sitzend, B Rauheit, A > .5 Gewebe / < .5 Metall
uniform sampler2D tex_f : filter_linear_mipmap_anisotropic, repeat_enable;  // RG Normale, B Helligkeit, A Rauheit
uniform vec2 kachel = vec2(5.0);
uniform float fein = 1.0;
uniform float fein_farbe = 1.0;
uniform float falten = 1.0;
uniform float sitz : hint_range(0, 1) = 0.0;
uniform float flaum = 0.0;      // Randlicht durch abstehende Fasern
uniform float glanz = 0.5;
uniform float lack = 0.0;       // Lederglanz
uniform vec3 tint : source_color = vec3(1.0);
uniform vec4 farbe : source_color = vec4(1.0, 1.0, 1.0, 0.0); // a = 1: Grundstoff umfaerben (Streifen, Naehte, Metall bleiben)
uniform vec3 grund = vec3(1.0);      // Farbton des Grundstoffs (Farbe / Helligkeit)
uniform float grund_hell = 0.05;     // mittlere Helligkeit des Grundstoffs
uniform float farbe_glatt = 0.0;  // beim Umfaerben: 0 = Flecken und Schmutz der Vorlage bleiben, 1 = ganz sauberer Stoff
uniform vec4 wind = vec4(0.0, 0.0, 0.0, 0.0); // xyz Richtung der Luft (Figurraum), w Staerke 0..1
uniform float naesse = 0.0;
varying float v_innen;

void vertex() {
	float k = COLOR.r * wind.w;
	if (k > 0.0005) {
		vec3 p = VERTEX;
		float t = TIME * (17.0 + 14.0 * wind.w);
		float a = sin(p.y * 31.0 + p.x * 17.0 - t) * 0.55 + sin(p.y * 13.0 - p.x * 29.0 + p.z * 21.0 - t * 1.37) * 0.45;
		float lee = clamp(dot(NORMAL, wind.xyz) * 0.6 + 0.5, 0.0, 1.0);
		VERTEX += NORMAL * (k * (0.004 + 0.022 * lee * wind.w) * (a * 0.7 + 0.55 * lee)) + wind.xyz * k * 0.018 * lee * wind.w;
	}
}

void fragment() {
	vec3 a = texture(tex_a, UV).rgb;
	if (farbe.a > 0.001) {
		float l = dot(a, vec3(0.2126, 0.7152, 0.0722));
		float w = farbe.a * (1.0 - smoothstep(0.35, 0.72, distance(a / (l + 0.004), grund)));
		a = mix(a, farbe.rgb * mix(clamp(l / grund_hell, 0.25, 2.2), 1.0, farbe_glatt), w);
	}
	vec4 m = texture(tex_m, UV);
	vec4 f = texture(tex_f, UV * kachel);
	float gew = clamp(m.a * 2.0 - 1.0, 0.0, 1.0);
	float met = clamp(1.0 - m.a * 2.0, 0.0, 1.0);
	vec2 n = mix(texture(tex_n, UV).rg, texture(tex_ns, UV).rg, sitz) * 2.0 - 1.0;
	vec2 d = (f.rg * 2.0 - 1.0) * fein * gew;
	n = n * falten + d;
	NORMAL_MAP = vec3(n * 0.5 + 0.5, 1.0);
	float ao = mix(m.r, m.g, sitz);
	float hell = mix(1.0, f.b * 2.0, fein_farbe * gew);
	vec3 c = a * hell * mix(tint, vec3(1.0), met);
	float r = clamp(m.b * mix(1.0, f.a * 2.0, gew), 0.05, 1.0);
	c *= mix(1.0, 0.55, naesse * gew); r = mix(r, r * 0.45, naesse * gew);
	if (!FRONT_FACING) { c *= 0.45; ao *= 0.6; }
	float rand = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = c * (1.0 + flaum * rand * 2.2);
	ROUGHNESS = r; METALLIC = met; SPECULAR = mix(glanz, 0.5, met);
	AO = ao; AO_LIGHT_AFFECT = 0.45;
	CLEARCOAT = lack * gew; CLEARCOAT_ROUGHNESS = 0.42;
}
