shader_type spatial;
// Digitaltacho: Drehzahlband, km/h, Gang, Tageskilometer. Alles gerechnet, gestochen scharf
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D glyphen : filter_linear_mipmap_anisotropic, repeat_disable;
uniform int kmh = 0;                               // Tempo in der eingestellten Einheit
uniform bool meilen = false;
uniform int gang = 0;                              // 0 = N
uniform float drehzahl = 0.0;                      // 0..1
uniform float warn = 0.0;                          // Schaltblitz
uniform float km = 0.0;
uniform float an = 1.0;
uniform vec3 hell : source_color = vec3(0.62, 0.90, 1.0);

float strich(vec2 p, vec2 a, vec2 b, float r) { vec2 q = p - a, d = b - a; float t = clamp(dot(q, d) / dot(d, d), 0.0, 1.0); vec2 e = abs(q - d * t); return max(e.x, e.y) * 0.5 + (e.x + e.y) * 0.5 - r; }
// 7 Segmente, Zelle 1 x 1.8, Mitte 0
float ziffer(vec2 p, int z) {
	const int TEILE[11] = int[](0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F, 0x00); int m = TEILE[clamp(z, 0, 10)]; float d = 9.0; const float r = 0.085; const float g = 0.075; p.x += p.y * 0.10;
	if ((m & 1) != 0) { d = min(d, strich(p, vec2(-0.40 + g, 0.8), vec2(0.40 - g, 0.8), r)); }
	if ((m & 2) != 0) { d = min(d, strich(p, vec2(0.40, 0.8 - g), vec2(0.40, g), r)); }
	if ((m & 4) != 0) { d = min(d, strich(p, vec2(0.40, -g), vec2(0.40, -0.8 + g), r)); }
	if ((m & 8) != 0) { d = min(d, strich(p, vec2(-0.40 + g, -0.8), vec2(0.40 - g, -0.8), r)); }
	if ((m & 16) != 0) { d = min(d, strich(p, vec2(-0.40, -g), vec2(-0.40, -0.8 + g), r)); }
	if ((m & 32) != 0) { d = min(d, strich(p, vec2(-0.40, 0.8 - g), vec2(-0.40, g), r)); }
	if ((m & 64) != 0) { d = min(d, strich(p, vec2(-0.40 + g, 0.0), vec2(0.40 - g, 0.0), r)); }
	return d;
}
float text_(vec2 p, int id, float h, vec2 gx, vec2 gy) { vec2 c = vec2(p.x, -p.y) / (h * 1.3913) + 0.5; if (any(lessThan(c, vec2(0.02))) || any(greaterThan(c, vec2(0.98)))) { return 0.0; } float k = h * 1.3913; float v = textureGrad(glyphen, (c + vec2(float(id % 8), float(id / 8))) / vec2(8.0, 5.0), gx / k / vec2(8.0, 5.0), gy / k / vec2(8.0, 5.0)).r; return smoothstep(0.42, 0.58, v); }

void fragment() {
	vec2 p = (UV - 0.5) * vec2(107.0, -63.0); vec2 gx = dFdx(p), gy = dFdy(p); float px = max(length(gx), length(gy)); vec3 c = vec3(0.0); vec3 matt_ = hell * 0.018;
	#define M(d, s) clamp(-(d) * (s) / px + 0.5, 0.0, 1.0)
	// km/h
	int z = clamp(kmh, 0, 399); int e = z % 10, t = (z / 10) % 10, h = z / 100; const float S = 14.6;
	c += matt_ * (M(ziffer((p - vec2(8.0, -5.0)) / S, 8), S) + M(ziffer((p - vec2(-9.5, -5.0)) / S, 8), S));
	c += hell * M(ziffer((p - vec2(8.0, -5.0)) / S, e), S) + hell * M(ziffer((p - vec2(-9.5, -5.0)) / S, z >= 10 ? t : 10), S) + hell * M(ziffer((p - vec2(-27.0, -5.0)) / S, h > 0 ? h : 10), S);
	c += hell * 0.55 * (text_(p - vec2(18.5, -16.2), meilen ? 22 : 20, 4.2, gx, gy) + text_(p - vec2(22.1, -16.2), meilen ? 25 : 22, 4.2, gx, gy) + text_(p - vec2(25.6, -16.2), 17, 4.2, gx, gy));
	// Gang im Kasten
	vec2 g = p - vec2(39.0, -3.5); vec2 q = abs(g) - vec2(8.4, 11.4); float ka = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 2.0; vec3 gf = gang == 0 ? vec3(0.10, 1.0, 0.25) : vec3(1.0, 0.55, 0.08);
	c += gf * 0.55 * M(abs(ka) - 0.35, 1.0);
	if (gang == 0) { c += gf * text_(g, 23, 15.0, gx, gy); } else { c += gf * M(ziffer(g / 10.0, gang), 10.0); }
	// Drehzahlband
	float b = (p.x + 47.0) / 94.0; float yo = 24.5 - 2.6 * (1.0 - smoothstep(0.0, 0.5, b)); float n = floor(b * 36.0); float f = fract(b * 36.0); float hoch = mix(3.0, 9.5, smoothstep(0.0, 0.65, b));
	if (b > 0.0 && b < 1.0) {
		float s = clamp((0.36 - abs(f - 0.5)) * 94.0 / 36.0 / px + 0.5, 0.0, 1.0) * clamp((yo - p.y) / px + 0.5, 0.0, 1.0) * clamp((p.y - yo + hoch) / px + 0.5, 0.0, 1.0); vec3 bf = b > 0.86 ? vec3(1.0, 0.06, 0.03) : (b > 0.72 ? vec3(1.0, 0.52, 0.05) : hell);
		c += bf * s * ((n + 0.5) / 36.0 < drehzahl ? 1.0 : 0.05);
	}
	// Tageskilometer
	int k = int(km * 10.0); for (int i = 0; i < 4; i++) { int zi = k % 10; k /= 10; float x = -20.5 - float(i) * 5.0 - (i > 0 ? 1.4 : 0.0); c += hell * 0.6 * M(ziffer((p - vec2(x, -24.6)) / 3.5, zi), 3.5); }
	c += hell * 0.6 * M(length(p - vec2(-23.2, -27.2)) - 0.5, 1.0);
	c += vec3(1.0, 0.05, 0.02) * warn * M(length(p - vec2(39.0, -22.6)) - 3.0, 1.0);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); ALBEDO = vec3(0.006, 0.007, 0.009); ROUGHNESS = 0.12; SPECULAR = 0.35; EMISSION = c * an * 2.6 * mix(0.35, 1.0, ndv); AO = COLOR.r;
}
