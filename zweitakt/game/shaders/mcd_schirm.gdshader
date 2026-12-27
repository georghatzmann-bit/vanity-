// Leuchtender Bildschirm (Saeulen im McDonald's): das Bild kommt so auf den Monitor, wie es gezeichnet ist.
// Die Tonkurve des Spiels (AgX, sky.gd: contrast 1.22, white 12) macht aus Weiss sonst ein Grau (#cacaca). Hier wird sie vorher herausgerechnet:
// Bild -> Umkehrung der Ausgangs-Matrix -> Naeherung der umgekehrten Kurve -> Umkehrung der Eingangs-Matrix. Mit hell 0.86 gemessen: Weiss #ececec statt #cacaca
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float hell = 0.75;          // hoeher leuchtet Weiss ueber den Rand des Geraets hinaus: der Schein der Welt (sky.gd, glow_hdr_threshold 2.1) beginnt bei 2.1, Weiss hat hier 2.2
const mat3 AUS = mat3(vec3(0.5709, 0.3776, 0.0516), vec3(0.1306, 0.8429, 0.0264), vec3(0.0891, 0.1874, 0.7235));
const mat3 EIN = mat3(vec3(2.1141, -1.0272, -0.0871), vec3(-0.3705, 1.5530, -0.1824), vec3(-0.1659, -0.2548, 1.4208));
void fragment() {
	vec3 f = texture(bild, UV).rgb; vec3 v = (f * hell) * AUS;
	v *= (1.0 + 4.5 * v * v * v) * (1.0 + 0.65 * exp(-v / 0.03));
	vec3 c = v * EIN;
	// Kraeftiges Gelb liegt ausserhalb dessen, was die Kurve zeigen kann, und wuerde pfirsichfarben: dort lieber etwas dunkler, dafuer der richtige Farbton
	float zu_satt = smoothstep(0.02, 0.15, -min(c.r, min(c.g, c.b)));
	ALBEDO = mix(max(c, vec3(0.0)), f * vec3(1.2, 1.05, 0.6), zu_satt);
}
