shader_type spatial;
// Bestandsoberflaeche der Felder (Getreide, Raps, Mais): geschlossene Haube in Wuchshoehe, sinkt nahe der Kamera ab und macht den echten Halmen Platz
render_mode cull_disabled, world_vertex_coords;
#include "res://shaders/veg_flur.gdshaderinc"
uniform vec2 nah = vec2(26.0, 60.0);
varying vec3 wp; varying vec4 vf; varying flat vec2 art; varying vec2 fuv; varying float dist;
void vertex() {
	float d = distance(VERTEX.xz, cam_pos.xz); float f = mix(0.60, 0.97, smoothstep(nah.x, nah.y, d)) * mix(0.30, 1.0, smoothstep(5.0, nah.x * 0.95, d)); vec3 dk = druck(VERTEX.xz); if (UV2.x > 6.5 && UV2.x < 7.5) f *= 0.92;
	VERTEX.y += UV2.y * f * (1.0 - 0.8 * dk.z) + (COLOR.r > 0.5 ? 0.0 : -0.1); wp = VERTEX; vf = COLOR; art = vec2(UV2.x, COLOR.g); fuv = UV; dist = d;
}
// Bluetentrauben/Aehren als einzelne Tupfen: x = Deckung, y = Helligkeit
vec2 tupfen(vec2 p, float dicht) {
	vec2 i = floor(p), f = fract(p); vec2 r = vec2(0.0, 0.5);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = vec2(float(x), float(y)); float h = veg_hash(i + g + 0.5), h2 = veg_hash(i * 1.7 + g * 1.7 + 8.1); if (h2 > dicht) continue; vec2 d = g + vec2(h, fract(h * 7.31)) - f; float q = 1.0 - smoothstep(0.18, 0.52, length(d * vec2(1.0, 0.72))); if (q > r.x) r = vec2(q, 0.55 + 0.45 * fract(h * 13.7) - d.y * 0.35); }
	return r;
}
void fragment() {
	int k = int(art.x + 0.5); vec3 c; vec3 dunkel; float reihe = k == 7 ? 0.75 : (k == 6 ? 0.30 : 0.15);
	if (k == 4) { c = vec3(0.40, 0.275, 0.105); dunkel = vec3(0.16, 0.11, 0.045); } else if (k == 5) { c = vec3(0.47, 0.335, 0.125); dunkel = vec3(0.20, 0.14, 0.052); } else if (k == 6) { c = vec3(0.60, 0.485, 0.014); dunkel = vec3(0.075, 0.105, 0.022); } else if (k == 7) { c = vec3(0.056, 0.115, 0.022); dunkel = vec3(0.022, 0.040, 0.010); } else { c = vec3(0.105, 0.155, 0.052); dunkel = vec3(0.034, 0.058, 0.020); }
	float px = max(fwidth(fuv.x), fwidth(fuv.y)); float n1 = veg_noise(wp.xz * 0.045 + art.y * 50.0), n2 = veg_noise(wp.xz * 0.6), n3 = veg_noise(wp.xz * vec2(5.0, 5.0)), n4 = veg_noise(wp.xz * 17.0);
	float fein = mix(0.55, n3 * 0.5 + n4 * 0.5, clamp(1.0 - px * 6.0, 0.0, 1.0));
	c *= (0.78 + 0.34 * n1) * (0.88 + 0.24 * n2) * (0.9 + 0.2 * art.y);
	float rl = mix(0.5, abs(fract(fuv.x / reihe) - 0.5) * 2.0, clamp(1.0 - px / reihe * 1.6, 0.0, 1.0)); float tiefe = clamp(fein * 1.2 - 0.15 + (rl - 0.5) * (k == 7 ? 1.0 : 0.35), 0.0, 1.0);
	c = mix(dunkel, c, mix(0.72, clamp(tiefe * 1.5, 0.0, 1.0), clamp(1.0 - px * 3.0, 0.0, 1.0)));
	if (k == 6 && vf.b < 0.5) { float nf = clamp(1.0 - px * 7.0, 0.0, 1.0); if (nf > 0.01) { vec2 tt = tupfen(wp.xz * 9.0, 0.86), t3 = tupfen(wp.xz * 17.0 + 3.0, 0.7); float dd = max(tt.x, t3.x * 0.8); c = mix(c, mix(dunkel, vec3(0.70, 0.56, 0.016) * (0.7 + 0.5 * (tt.x > t3.x ? tt.y : t3.y)), smoothstep(0.08, 0.5, dd)), nf * 0.85); } }
	if (k != 7) { float fg = abs(abs(mod(fuv.x, 18.0) - 9.0) - 0.9); c = mix(c, dunkel * 0.8, (1.0 - smoothstep(0.14, 0.14 + 0.12 + px, fg)) * clamp(0.5 / (px * 2.0 + 0.5), 0.0, 1.0) * 0.85); }
	vec2 wv = wind.xz; float g = veg_gust(wp.xz); c *= 1.0 + 0.30 * (g - 0.42);           // Wogen
	vec3 n = veg_nz((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz); if (n.y < 0.0) n = -n; float ao = 1.0;
	bool wand = vf.b > 0.5;
	if (wand) {      // Bestandsrand: Halme unten dunkler, Aehren/Blueten oben, ausgefranste Oberkante
		float h = vf.r, q = fuv.x + fuv.y, ho = k == 7 ? 1.9 : (k == 6 ? 1.2 : 0.85), hm = h * ho; float nahf = clamp(1.0 - px * 9.0, 0.0, 1.0);
		float st = veg_noise(vec2(q * 95.0, hm * 3.0)), s2 = veg_noise(vec2(q * 34.0 + 9.0, hm * 6.0)), s3 = veg_noise(vec2(q * 3.1, 2.0)); float hh = h + (s3 - 0.5) * 0.16;
		if (h > 0.90 + 0.10 * mix(0.5, st, nahf) - (0.5 - s3) * 0.12) discard;
		vec3 stiel = k == 6 ? mix(vec3(0.020, 0.036, 0.010), vec3(0.075, 0.118, 0.036), st * s2 * 1.8) : (k == 7 ? mix(dunkel * 0.7, c * 1.25, smoothstep(0.35, 0.8, s2)) : mix(dunkel * 0.8, c * 0.92, smoothstep(0.30, 0.75, st)));
		stiel *= mix(0.30, 1.0, smoothstep(0.0, 0.75, h)); float kopf = k == 6 ? smoothstep(0.40, 0.86, hh) : (k == 7 ? 0.0 : smoothstep(0.62, 0.92, hh));
		vec2 t1 = tupfen(vec2(q * (k == 6 ? 17.0 : 38.0), hm * (k == 6 ? 15.0 : 13.0)), kopf), t2 = tupfen(vec2(q * (k == 6 ? 29.0 : 55.0) + 5.3, hm * (k == 6 ? 26.0 : 18.0)), kopf * 0.8); float dk2 = max(t1.x, t2.x * 0.8);
		dk2 = mix(kopf * 0.72, smoothstep(0.10, 0.55, dk2), nahf); vec3 bl = c * (0.62 + 0.62 * mix(0.6, t1.x > t2.x ? t1.y : t2.y, nahf)); c = mix(stiel, bl, dk2); ao = mix(0.35, 1.0, h); n.y += 0.35; n.xz += vec2(st - 0.5, s2 - 0.5) * 0.9 * nahf; }
	else { float e = 0.35; n.xz += (vec2(veg_noise(wp.xz * 5.0 + vec2(e, 0.0)), veg_noise(wp.xz * 5.0 + vec2(0.0, e))) - n3) * 1.5 * clamp(1.0 - px * 5.0, 0.0, 1.0) + wv * (g - 0.4) * 0.25; }
	c *= mix(wand ? 0.7 : 0.42, 1.0, smoothstep(nah.x * 0.6, nah.y, dist)); if (!wand) c *= mix(0.45, 1.0, smoothstep(5.0, nah.x, dist));      // dicht vor der Kamera nur dunkler Bestandsgrund zwischen den Halmen
	 NORMAL = veg_nz((VIEW_MATRIX * vec4(veg_nz(n), 0.0)).xyz);
	ALBEDO = c * mix(1.0, 0.75, wetness); ROUGHNESS = 0.8; SPECULAR = 0.12; AO = ao; BACKLIGHT = c * 0.35;
}
#include "res://shaders/veg_lichtfn.gdshaderinc"
