varying flat int mat_;
void vertex() { dat = DATEN; bits = int(dat.z + 0.5); ort = VERTEX; wn = NORMAL; mat_ = int(UV2.x + 0.5);
}
void fragment() {
	int m = mat_; float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float f = 0.04 + 0.96 * pow(1.0 - ndv, 5.0); ROUGHNESS = 0.03; SPECULAR = 0.5; METALLIC = 0.0;
	if (m == 43) {                                         // weicher Schatten unter dem Wagen
		vec2 q = abs(UV * 2.0 - 1.0); vec2 e = smoothstep(vec2(1.0), vec2(0.55, 0.80), q); ALBEDO = vec3(0.0); ROUGHNESS = 1.0; SPECULAR = 0.0; ALPHA = e.x * e.y * 0.82;
	} else if (m == 40) {
		// Von aussen sind Autoscheiben am Tag dunkel und spiegeln den Himmel; hinten sind viele getoent. Nachts sieht man mehr hinein.
		bool dunkel = fract(dat.w * 7.3) > 0.55 && ort.z > 0.15; float vorn = smoothstep(0.55, 0.85, -wn.z); float grund = mix(dunkel ? 0.93 : 0.80, 0.46, vorn); ALBEDO = vec3(0.010, 0.015, 0.015); ALPHA = clamp(mix(grund, grund * 0.75, night) + f * 1.7, 0.0, 0.97);
		// Himmel spiegelt oben hell, unter dem Horizont liegt dunkle Strasse im Glas (wie beim Lack, auto_haut)
		float ry = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).y; SPECULAR = mix(0.25, 0.78, smoothstep(-0.02, 0.14, ry)) * mix(1.0, 0.62, smoothstep(0.30, 0.60, ry));
		float d = smoothstep(0.35, 1.0, a_rausch(ort * 9.0 + dat.w * 20.0)) * 0.10 * dat.w; ALBEDO += d * vec3(0.30, 0.27, 0.22); ALPHA = min(1.0, ALPHA + d);
	} else if (m == 41) { ALBEDO = vec3(0.05); ALPHA = clamp(0.07 + f * 1.5, 0.0, 0.9); }
	else { bool l = (bits & 1) != 0; bool b = (bits & 2) != 0; ALBEDO = vec3(0.34, 0.006, 0.005); ALPHA = clamp(0.46 + f * 1.3, 0.0, 0.95); EMISSION = vec3(1.0, 0.02, 0.012) * (b ? 1.3 : (l ? 0.28 : 0.0)); }
}
