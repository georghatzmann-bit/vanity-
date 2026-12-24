// Haarkarten: zwei Glanzlichter entlang der Straehne (nach Kajiya/Marschner), Wind biegt die Spitzen
uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_disable;  // R Helligkeit, G Versatz, A Deckung
uniform vec3 wurzel : source_color = vec3(0.165, 0.100, 0.066);
uniform vec3 spitze : source_color = vec3(0.340, 0.215, 0.138);
uniform vec4 wind = vec4(0.0); // xyz Richtung der Luft, w Staerke 0..1
uniform float kurz = 0.0;
uniform float schwelle = 0.36;
varying float v_l;
varying float v_ph;
varying float v_tief;
varying vec3 v_T;
varying float v_h;
varying float v_m;
void vertex() {
	float ph = COLOR.r; float l = UV.y; v_l = l; v_ph = ph; v_tief = COLOR.b; v_m = COLOR.g;
	float k = l * l * (1.0 - kurz * 0.85);
	float t = TIME * (5.0 + 16.0 * wind.w);
	vec3 w = wind.xyz; float s = wind.w;
	vec3 quer = normalize(cross(w + vec3(0.0, 0.001, 0.0), vec3(0.0, 1.0, 0.0)) + vec3(0.0001));
	float a = sin(t + ph * 41.0 - l * 5.0), b = sin(t * 1.63 + ph * 73.0 - l * 7.0), c = sin(t * 0.61 + ph * 19.0);
	float len = COLOR.g * k * 0.9;
	vec3 d = w * (s * (0.75 + 0.35 * c * s)) + vec3(0.0, 1.0, 0.0) * s * (0.42 + 0.34 * a * s + 0.18 * (ph - 0.5)) + quer * s * (0.30 * b + 0.42 * (ph - 0.5));
	vec3 ruhe = vec3(sin(TIME * 0.9 + ph * 9.0), 0.0, cos(TIME * 0.7 + ph * 7.0)) * 0.006 * k * (1.0 - s);
	VERTEX += d * len + ruhe;
}
void fragment() {
	vec4 t = texture(tex, UV);
	float h = t.r * 1.9;
	vec3 c = mix(wurzel, spitze, smoothstep(0.05, 0.9, v_l) * (1.0 - kurz * 0.5) + 0.16 * (v_ph - 0.5));
	c *= (0.55 + 0.62 * h) * (0.84 + 0.30 * fract(v_ph * 7.31));
	ALBEDO = c * mix(0.62, 1.0, clamp(v_tief + v_l * 0.4, 0.0, 1.0));
	ROUGHNESS = 0.42;
	NORMAL = normalize((FRONT_FACING ? NORMAL : -NORMAL) + TANGENT * (t.g - 0.5) * 0.75); // jede Straehne faengt das Licht anders
	AO = mix(0.55, 1.0, clamp(v_tief + v_l * 0.5, 0.0, 1.0)); AO_LIGHT_AFFECT = 0.4;
	float ansatz = smoothstep(0.0, 0.0045, v_l * v_m + 0.002 * t.r); // Wurzel laeuft auf 4 mm weich in die Kopfhaut
	float deck = t.a * (1.0 + 0.35 * max(0.0, textureQueryLod(tex, UV).x)); // in der Ferne nicht duenner werden
	v_h = h; v_T = normalize(BINORMAL + NORMAL * (0.10 * (h - 0.5) + 0.12 * (t.g - 0.5)));
	if (IN_SHADOW_PASS && v_m < mix(0.018, 0.030, kurz)) ansatz = 0.0; // Flaum wirft keinen Schatten (sonst Netzmuster auf der Stirn)
#ifdef HAAR_SCHNITT
	ALPHA = deck * ansatz; ALPHA_SCISSOR_THRESHOLD = schwelle;
#else
	ALPHA = smoothstep(0.02, 0.85, deck) * ansatz;
#endif
}
void light() {
	vec3 T = v_T;
	vec3 H = normalize(LIGHT + VIEW);
	float tl = dot(T, LIGHT); float th = dot(T, H);
	float nl = dot(NORMAL, LIGHT);
	float dif = clamp(nl * 0.62 + 0.30, 0.0, 1.0) * mix(1.0, sqrt(max(0.0, 1.0 - tl * tl)), 0.55);
	DIFFUSE_LIGHT += dif * ATTENUATION * LIGHT_COLOR / PI;
	float th2 = dot(normalize(T + NORMAL * 0.16), H); float th1 = dot(normalize(T - NORMAL * 0.07), H);
	float s1 = pow(sqrt(max(0.0, 1.0 - th1 * th1)), 90.0) * 0.045 * clamp(v_h, 0.3, 1.4);
	float s2 = pow(sqrt(max(0.0, 1.0 - th2 * th2)), 22.0) * 0.15;
	float gegen = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 5.0) * 0.16;
	float sicht = smoothstep(-0.25, 0.45, nl);
	SPECULAR_LIGHT += (vec3(1.0, 0.86, 0.72) * s1 * sicht + ALBEDO * (s2 * 2.4 * sicht + gegen)) * ATTENUATION * LIGHT_COLOR;
}
