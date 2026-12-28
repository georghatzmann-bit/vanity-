shader_type spatial;
// Rueckleuchten und Blinker: gefaerbte Prismenscheibe, dahinter raeumlich gerechnet Spiegel und Birne (oder einzelne Dioden).
// Ersetzt moped_licht auf den Materialien licht_hinten und blinker (gleiche Namen der Werte). Regie: scripts/bike/bike_anbau.gd
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 farbe : source_color = vec3(0.75, 0.02, 0.015);
uniform vec3 schein : source_color = vec3(1.0, 0.06, 0.03);
uniform float an = 0.0;                                  // 0..1, Bremslicht bis 2
uniform float an_l = 0.0;                                // nur Blinker: links / rechts getrennt
uniform float an_r = 0.0;
uniform float nur_lr = 0.0;                              // 1 = Blinker: an gilt nicht, bike_anbau.gd schaltet an_l / an_r
uniform float kraft = 6.0;
uniform float tag = 0.0;
instance uniform vec4 birne = vec4(0.0, 0.0, 0.0, -2.0);  // Ort der Birne im Teil (m), Spiegelradius; -1 = Dioden, 0 = nur Rueckstrahler, -2 = ohne Angabe
instance uniform float rauch = 0.0;                      // 1 = Rauchglas: dunkel, solange das Licht aus ist
instance uniform float seite = 0.0;                      // -1 links, 1 rechts, 0 = nach Lage im Teil
varying vec3 ort;
varying float links;

void vertex() { ort = VERTEX; links = seite != 0.0 ? step(seite, 0.0) : step(VERTEX.x, 0.0); }

void fragment() {
	float ao = COLOR.r; float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	mat3 zu = transpose(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX)); vec3 strahl = normalize(zu * -VIEW); vec3 n = normalize(zu * NORMAL);
	float strom = min(an, 2.0) * (1.0 - nur_lr) + mix(an_r, an_l, links); strom = strom * 1.45 / (1.0 + 0.45 * strom);      // Bremslicht saettigt statt auszufressen
	// Prismen: Wabenfeld aus kleinen Pyramiden, in der Ferne ausgeblendet
	vec2 p = UV * 34.0; vec2 c = fract(p) - 0.5; float fern = 1.0 - smoothstep(0.25, 0.9, length(fwidth(p)));
	vec2 pr = sign(c) * (0.5 - abs(c)) * 2.0; float pyr = 1.0 - max(abs(c.x), abs(c.y)) * 2.0;
	vec3 glut = vec3(0.0); float tief = 0.0;
	if (birne.w > 0.001) {
		// gebrochener Strahl trifft den Hohlspiegel hinter der Scheibe
		vec3 s = normalize(strahl - n * 0.35 + (zu * (TANGENT * pr.x + BINORMAL * pr.y)) * 0.20 * fern); float R = birne.w;
		vec3 zb = birne.xyz - ort; float d = length(cross(s, zb)) / R;
		float kern = exp(-d * d * 26.0); float hof = exp(-d * d * 2.6); float ringe = 0.5 + 0.5 * cos(d * 21.0);
		tief = hof;
		glut = schein * (hof * 0.62 + 0.16 + 0.10 * ringe * hof) * mix(0.72, 1.18, pyr) + mix(schein, vec3(1.0, 0.55, 0.28), 0.45) * kern * 1.5;
	} else if (birne.w < -1.5) {
		glut = schein * (0.30 + 0.45 * ndv) * mix(0.7, 1.15, pyr);
	} else if (birne.w < -0.5) {
		glut = schein * (0.25 + 2.4 * pow(ndv, 5.0)) + vec3(1.0, 0.55, 0.35) * pow(ndv, 28.0) * 0.8;
	}
	float innen = mix(0.62, 1.0, mix(ndv, tief, 0.5));                                      // Streulicht im Topf hellt die Scheibe auf
	ALBEDO = farbe * innen * mix(0.72, 1.05, pyr * fern) * mix(0.45, 1.0, ao);
	// Rueckstrahler: leuchtet satt, wenn man von vorn draufschaut
	ALBEDO = mix(ALBEDO, vec3(0.016, 0.015, 0.017) + ALBEDO * 0.025, rauch);
	NORMAL_MAP = vec3(0.5 - pr * 0.20 * fern, 1.0);
	ROUGHNESS = 0.20; SPECULAR = 0.45; CLEARCOAT = 1.0; CLEARCOAT_ROUGHNESS = 0.035;
	EMISSION = farbe * (0.025 + tag * 0.12) * (1.0 - 0.97 * rauch) + glut * strom * kraft * mix(0.6, 1.0, ao) * (1.0 - 0.35 * rauch);
	BACKLIGHT = farbe * 0.45 * (1.0 - 0.97 * rauch); AO = ao;
}
