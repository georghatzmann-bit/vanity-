// McDonald's innen: gemeinsamer Teil. Licht kommt aus der gebackenen Karte (UV2): RGB Kunstlicht, A Himmel durch die Fenster, Wert = (Licht / 4) hoch 1/2.
// Der Shader gibt es als IRRADIANCE weiter: So wirken Schattenecken (SSAO) und Spiegelungssonde normal, Sonne durch die Scheiben kommt echt dazu.
uniform sampler2D licht : filter_linear, repeat_disable;
uniform vec3 kunst = vec3(1.0);          // Helligkeit und Ton des Kunstlichts
uniform vec3 himmel = vec3(0.0);         // Himmelslicht (tags)
uniform vec4 fuesse[24];                 // Leute im Raum: xyz = Fuss (Welt), w = Staerke; weicher Schatten am Boden
uniform int fuesse_n = 0;
uniform bool frei = false;               // bewegliche Teile: Licht aus dem waagrechten Netz der Karte, nach dem Ort in der Welt
uniform vec4 netz = vec4(0.0);           // Netz: Massstab xy, Versatz zw (lokal -> UV2)
uniform mat4 zum_raum = mat4(1.0);       // Welt -> Raum lokal
varying vec3 ort_w;
varying vec3 n_w;
vec3 lichtkarte(vec2 uv2, vec3 n) {
	vec2 u = uv2; float k = 1.0;
	if (frei) {
		vec3 p = (zum_raum * vec4(ort_w, 1.0)).xyz; u = vec2(p.x, -p.z) * netz.xy + netz.zw;
		k = (.46 + .54 * smoothstep(-.6, 1.0, n.y)) * mix(.72, 1.0, smoothstep(.0, .55, p.y));
	}
	vec4 t = texture(licht, u); t *= t * 4.0;
	return (t.rgb * kunst + t.a * himmel) * k;
}
float schatten() {
	float s = 1.0;
	for (int i = 0; i < fuesse_n; i++) {
		vec3 d = ort_w - fuesse[i].xyz; float h = clamp(1.0 - abs(d.y) / .5, 0.0, 1.0); float q = dot(d.xz, d.xz);
		s *= 1.0 - fuesse[i].w * h * (.50 * exp(-q * 16.0) + .22 * exp(-q * 3.2));
	}
	return s;
}
