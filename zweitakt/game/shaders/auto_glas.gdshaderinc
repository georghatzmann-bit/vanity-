uniform float klar = 1.0;                     // 0 = dunkle Scheiben wie frueher (Stufe niedrig, dort sitzt nur die einfache Figur)
varying flat int mat_;
void vertex() { dat = DATEN; bits = int(dat.z + 0.5); ort = VERTEX; wn = NORMAL; mat_ = int(UV2.x + 0.5);
}
void fragment() {
	int m = mat_; float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float f = 0.04 + 0.96 * pow(1.0 - ndv, 5.0); ROUGHNESS = 0.03; SPECULAR = 0.5; METALLIC = 0.0;
	if (m == 43) {                                         // weicher Schatten unter dem Wagen
		vec2 q = abs(UV * 2.0 - 1.0); vec2 e = smoothstep(vec2(1.0), vec2(0.55, 0.80), q); ALBEDO = vec3(0.0); ROUGHNESS = 1.0; SPECULAR = 0.0; ALPHA = e.x * e.y * 0.82;
	} else if (m == 40) {
		// SCHEIBEN: Aus der Naehe sieht man hinein (Fahrer, Sitze), Windschutzscheibe am klarsten, hinten oft getoent. Ab 14 m wird es langsam dunkler, denn ab 34 m hat das Auto keinen Innenraum mehr.
		// Ausgabe vormultipliziert (blend_premul_alpha): die Spiegelung liegt mit voller Kraft auf dem Glas, egal wie durchsichtig es ist.
		bool dunkel = fract(dat.w * 7.3) > 0.55 && ort.z > 0.15; float vorn = smoothstep(0.55, 0.85, -wn.z); float weit = max(smoothstep(14.0, 32.0, length(VERTEX)), 1.0 - klar);
		float grund = mix(mix(dunkel ? 0.90 : 0.40, 0.24, vorn), mix(dunkel ? 0.93 : 0.80, 0.46, vorn), weit); grund = max(grund, 0.66 * (1.0 - klar)); float al = clamp(mix(grund, grund * 0.75, night) + f * 1.2, 0.0, 0.97); ALBEDO = vec3(0.010, 0.015, 0.015);
		// Himmel spiegelt oben hell, unter dem Horizont liegt dunkle Strasse im Glas (wie beim Lack, auto_haut)
		float ry = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).y; SPECULAR = mix(0.25, 0.74, smoothstep(-0.02, 0.14, ry)) * mix(1.0, 0.62, smoothstep(0.30, 0.60, ry));
		float d = smoothstep(0.35, 1.0, a_rausch(ort * 9.0 + dat.w * 20.0)) * 0.10 * dat.w; ALBEDO += d * vec3(0.30, 0.27, 0.22); al = min(1.0, al + d); ALBEDO *= al; ALPHA = al;
	} else if (m == 41) { float al = clamp(0.07 + f * 1.5, 0.0, 0.9); ALBEDO = vec3(0.05) * al; ALPHA = al; }
	else { bool l = (bits & 1) != 0; bool b = (bits & 2) != 0; float al = clamp(0.46 + f * 1.3, 0.0, 0.95); ALBEDO = vec3(0.34, 0.006, 0.005) * al; ALPHA = al; EMISSION = vec3(1.0, 0.02, 0.012) * al * (b ? 1.3 : (l ? 0.28 : 0.0)); }
}
