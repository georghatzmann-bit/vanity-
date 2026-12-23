// Beleuchtungsfunktion fuer alle Pflanzen (Blatt, wenn BACKLIGHT > 0): umlaufendes Licht, Durchleuchtung, Wachsglanz
void light() {
	float nl = dot(NORMAL, LIGHT); float leaf = step(0.001, BACKLIGHT.g);
	float dif = mix(max(nl, 0.0), clamp((nl + 0.38) / 1.38, 0.0, 1.0) * (0.55 + 0.45 * clamp((nl + 0.38) / 1.38, 0.0, 1.0)) * 1.12, leaf);
	DIFFUSE_LIGHT += dif * ATTENUATION * LIGHT_COLOR / PI;
	// Gegenlicht: Sonne scheint durchs Blatt zum Auge
	float bl = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 3.0) * 1.35 + 0.22 * clamp(-nl * 0.8 + 0.3, 0.0, 1.0);
	DIFFUSE_LIGHT += leaf * bl * ATTENUATION * LIGHT_COLOR * BACKLIGHT / max(ALBEDO, vec3(0.004)) / PI;
	vec3 h = normalize(LIGHT + VIEW); float nh = max(dot(NORMAL, h), 0.0), r = max(ROUGHNESS, 0.05), e = 2.0 / (r * r * r * r) - 2.0; float f = 0.04 + 0.5 * pow(1.0 - max(dot(VIEW, h), 0.0), 5.0);
	SPECULAR_LIGHT += f * (e + 2.0) * 0.125 * pow(nh, e) * max(nl, 0.0) * ATTENUATION * LIGHT_COLOR / PI * SPECULAR_AMOUNT * 2.0;
}
