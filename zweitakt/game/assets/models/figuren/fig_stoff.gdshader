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
uniform float rueck = 0.0;       // so viel flattert auch die Flaeche im Windschatten (Ruecken, Wade), nicht nur der Saum
uniform float knitter = 3.0;     // wie deutlich das Licht die Wellen zeigt
uniform float naesse = 0.0;
varying float v_innen;

// Drei Wellen laufen mit festem Takt ueber den Stoff. Schneller fahren macht sie staerker und mischt die schnelle dazu; der Takt selbst bleibt,
// sonst springt das Muster bei jeder Tempoaenderung. Die Normale dreht mit: erst das Licht auf den Falten zeigt das Flattern.
void vertex() {
	if (wind.w > 0.004) {
		vec3 p = VERTEX; vec3 no = NORMAL; float s = wind.w;
		float lee = clamp(dot(no, wind.xyz) * 0.6 + 0.5, 0.0, 1.0);
		float k = (COLOR.r + rueck * lee * lee) * s;
		if (k > 0.0005) {
			const vec3 w1 = vec3(17.0, 31.0, 5.0); const vec3 w2 = vec3(-29.0, 13.0, 21.0); const vec3 w3 = vec3(46.0, -61.0, 33.0);
			float a1 = dot(p, w1) - TIME * 21.0; float a2 = dot(p, w2) - TIME * 29.0; float a3 = dot(p, w3) - TIME * 47.0;
			float am = k * (0.004 + 0.022 * lee * s);
			VERTEX = p + no * (am * (sin(a1) * 0.385 + sin(a2) * 0.315 + sin(a3) * 0.14 * s + 0.40 * lee)) + wind.xyz * (k * 0.018 * lee * s);
			vec3 g = (w1 * (cos(a1) * 0.385) + w2 * (cos(a2) * 0.315) + w3 * (cos(a3) * 0.14 * s)) * (am * knitter);
			vec3 vi = normalize((CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(p, 1.0)).xyz) * mat3(MODEL_MATRIX));          // am Umriss schwaecher: sonst kippt die Normale vom Auge weg und es blitzt weiss
			g *= smoothstep(0.10, 0.70, dot(no, vi)) / sqrt(1.0 + dot(g, g) * 3.0);
			NORMAL = normalize(no - g + no * dot(g, no));
			TANGENT = normalize(TANGENT - NORMAL * dot(TANGENT, NORMAL));
		}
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
	float zum = dot(NORMAL, VIEW); float falte = smoothstep(-0.02, 0.14, zum);          // in der gestauchten Falte (Achsel, Kniekehle) zeigt die Normale vom Auge weg: dort spiegelte sich der ganze Himmel. Eine Falte ist dunkel
	float rand = pow(1.0 - clamp(zum, 0.0, 1.0), 4.0) * falte; ao *= mix(0.35, 1.0, falte);
	ALBEDO = c * (1.0 + flaum * rand * 2.2);
	ROUGHNESS = r; METALLIC = met; SPECULAR = mix(glanz, 0.5, met) * falte;
	AO = ao; AO_LIGHT_AFFECT = 0.45;
	CLEARCOAT = lack * gew * falte; CLEARCOAT_ROUGHNESS = 0.42;
}
