shader_type spatial;
// Fell von Fabians Hund: Huellen und Straehnen in einem Netz. COLOR: r Schatten, g Haarlaenge, b Hoehe der Huelle (1 = Straehnenkarte), a Lage auf der Karte (Spitze = 1)
// Auf der Karte steht die Spalte im Bild in g. haar: r Haarhoehe, g Ton, b Straehnen, a Ton der Straehnen
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;
uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D haar : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float dichte = 19.0;
uniform float nass : hint_range(0.0, 1.0) = 0.0;
uniform float wind = 0.0;
void vertex() {
	if (COLOR.b > 0.95) { VERTEX += NORMAL * sin(TIME * 3.1 + VERTEX.z * 31.0 + VERTEX.y * 23.0) * 0.0016 * wind * COLOR.a; }
}
void fragment() {
	bool karte = COLOR.b > 0.95; float a, ton, h = karte ? COLOR.a : COLOR.b / 0.9;
	if (karte) { vec2 u = vec2(COLOR.g, clamp(COLOR.a * 0.98 + 0.005, 0.0, 0.99)); vec4 t = texture(haar, u); a = t.b * 1.15 * smoothstep(-0.02, 0.10, COLOR.a + 0.05); ton = t.a;
		if (COLOR.r < 0.97) a *= smoothstep(0.42, 0.74, 1.0 - abs(dot(normalize(NORMAL), VIEW))); }       // Straehnen am Koerper nur am Umriss (von oben gesehen wirken sie wie Schuppen), an den Ohren immer (COLOR.r = 1)
	else { vec4 t = texture(haar, UV * dichte); float s = COLOR.b * 0.86; a = clamp((t.r - s) / max(fwidth(t.r) * 0.9, 0.05) + 0.5, 0.0, 1.0); ton = t.g; }
	vec3 c = texture(farbe, UV).rgb; float hell = smoothstep(0.10, 0.60, dot(c, vec3(0.3, 0.6, 0.1)));
	c *= (karte ? mix(0.80, 0.96, h) * mix(0.92, 1.06, ton) : mix(mix(0.62, 0.86, hell), 1.06, h) * mix(0.86, 1.12, ton)) * COLOR.r;             // helles Fell hat hellere Tiefen; Straehnen stechen nicht heraus c *= mix(1.0, 0.6, nass);
	if (!FRONT_FACING && !karte) { NORMAL = -NORMAL; }
	ALBEDO = c; ROUGHNESS = mix(0.72, 0.4, nass); SPECULAR = karte ? 0.10 : 0.20; RIM = karte ? 0.12 : 0.35; RIM_TINT = 0.75; BACKLIGHT = c * 0.35 * h; AO = mix(0.55, 1.0, h);
	ALPHA = a; ALPHA_SCISSOR_THRESHOLD = 0.38; ALPHA_ANTIALIASING_EDGE = 0.3; ALPHA_TEXTURE_COORDINATE = UV * 1024.0;
}
