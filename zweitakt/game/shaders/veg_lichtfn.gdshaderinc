// Licht, das im Schatten der eigenen Krone von Blatt zu Blatt weitergereicht wird (gelbgruen). Ohne das ist die Schattenseite fast schwarz. Der Shader kann VEG_STREU vorher selbst setzen
#ifndef VEG_STREU
#define VEG_STREU 0.05
#endif
// Beleuchtungsfunktion fuer alle Pflanzen (Blatt, wenn BACKLIGHT > 0): umlaufendes Licht, Durchleuchtung, Wachsglanz
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), -1.0, 1.0); float leaf = step(0.001, BACKLIGHT.g);
	float dif = mix(max(nl, 0.0), clamp((nl + 0.38) / 1.38, 0.0, 1.0) * (0.55 + 0.45 * clamp((nl + 0.38) / 1.38, 0.0, 1.0)) * 1.12, leaf);
	DIFFUSE_LIGHT += dif * ATTENUATION * LIGHT_COLOR / PI;
	// Gegenlicht: Sonne scheint durchs Blatt zum Auge
	float bl = pow(clamp(dot(VIEW, -veg_nz(LIGHT + NORMAL * 0.35)), 0.0001, 1.0), 3.0) * 1.35 + 0.22 * clamp(-nl * 0.8 + 0.3, 0.0, 1.0);
	DIFFUSE_LIGHT += leaf * bl * ATTENUATION * LIGHT_COLOR * BACKLIGHT / max(ALBEDO, vec3(0.004)) / PI;
	if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += leaf * VEG_STREU * (1.0 - ATTENUATION) * (0.75 + 0.25 * nl) * LIGHT_COLOR * BACKLIGHT / max(ALBEDO, vec3(0.004)) / PI;
	// Alle Grundzahlen > 0 und Hochzahlen > 0 halten: pow(0, 0) bzw. pow(negativ, 5) ergeben NaN, und das Leuchten (Glow) macht daraus einen grossen weissen Fleck
	vec3 h = veg_nz(LIGHT + VIEW); float nh = clamp(dot(NORMAL, h), 0.0001, 1.0), r = clamp(ROUGHNESS, 0.12, 0.98), e = max(2.0 / (r * r * r * r) - 2.0, 0.05); float f = 0.04 + 0.5 * pow(clamp(1.0 - dot(VIEW, h), 0.0001, 1.0), 5.0);
	SPECULAR_LIGHT += min(f * (e + 2.0) * 0.125 * pow(nh, e), 8.0) * max(nl, 0.0) * ATTENUATION * LIGHT_COLOR / PI * SPECULAR_AMOUNT * 2.0;
}
