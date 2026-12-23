shader_type spatial;
// Bestandsoberflaeche der Felder (Getreide, Raps, Mais): geschlossene Haube in Wuchshoehe, sinkt nahe der Kamera ab und macht den echten Halmen Platz
render_mode cull_disabled, world_vertex_coords;
#include "res://shaders/veg_flur.gdshaderinc"
uniform vec2 nah = vec2(26.0, 60.0);
varying vec3 wp; varying vec4 vf; varying flat vec2 art; varying vec2 fuv; varying float dist;
void vertex() {
	float d = distance(VERTEX.xz, cam_pos.xz); float f = mix(0.60, 0.97, smoothstep(nah.x, nah.y, d)); vec3 dk = druck(VERTEX.xz); if (UV2.x > 6.5 && UV2.x < 7.5) f *= 0.92;
	VERTEX.y += UV2.y * f * (1.0 - 0.8 * dk.z) + (COLOR.r > 0.5 ? 0.0 : -0.1); wp = VERTEX; vf = COLOR; art = vec2(UV2.x, COLOR.g); fuv = UV; dist = d;
}
void fragment() {
	int k = int(art.x + 0.5); vec3 c; vec3 dunkel; float reihe = k == 7 ? 0.75 : (k == 6 ? 0.30 : 0.15);
	if (k == 4) { c = vec3(0.40, 0.275, 0.105); dunkel = vec3(0.16, 0.11, 0.045); } else if (k == 5) { c = vec3(0.47, 0.335, 0.125); dunkel = vec3(0.20, 0.14, 0.052); } else if (k == 6) { c = vec3(0.60, 0.485, 0.014); dunkel = vec3(0.075, 0.105, 0.022); } else if (k == 7) { c = vec3(0.056, 0.115, 0.022); dunkel = vec3(0.022, 0.040, 0.010); } else { c = vec3(0.105, 0.155, 0.052); dunkel = vec3(0.034, 0.058, 0.020); }
	float px = max(fwidth(fuv.x), fwidth(fuv.y)); float n1 = veg_noise(wp.xz * 0.045 + art.y * 50.0), n2 = veg_noise(wp.xz * 0.6), n3 = veg_noise(wp.xz * vec2(5.0, 5.0)), n4 = veg_noise(wp.xz * 17.0);
	float fein = mix(0.55, n3 * 0.5 + n4 * 0.5, clamp(1.0 - px * 6.0, 0.0, 1.0));
	c *= (0.78 + 0.34 * n1) * (0.88 + 0.24 * n2) * (0.9 + 0.2 * art.y);
	float rl = mix(0.5, abs(fract(fuv.x / reihe) - 0.5) * 2.0, clamp(1.0 - px / reihe * 1.6, 0.0, 1.0)); float tiefe = clamp(fein * 1.2 - 0.15 + (rl - 0.5) * (k == 7 ? 1.0 : 0.35), 0.0, 1.0);
	c = mix(dunkel, c, mix(0.72, clamp(tiefe * 1.5, 0.0, 1.0), clamp(1.0 - px * 3.0, 0.0, 1.0)));
	if (k != 7) { float fg = abs(abs(mod(fuv.x, 18.0) - 9.0) - 0.9); c = mix(c, dunkel * 0.8, (1.0 - smoothstep(0.14, 0.14 + 0.12 + px, fg)) * clamp(0.5 / (px * 2.0 + 0.5), 0.0, 1.0) * 0.85); }
	vec2 wv = wind.xz; float g = veg_gust(wp.xz, wv, TIME); c *= 1.0 + 0.30 * (g - 0.42);           // Wogen
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz); if (n.y < 0.0) n = -n; float ao = 1.0;
	bool wand = vf.b > 0.5;
	if (wand) {      // Bestandsrand: Halme unten dunkler, Aehren/Blueten oben, ausgefranste Oberkante
		float h = vf.r, q = fuv.x + fuv.y; float st = veg_noise(vec2(q * 70.0, h * 2.0)), s2 = veg_noise(vec2(q * 21.0 + 9.0, h * 5.0)), oben = k == 6 ? 0.62 : (k == 7 ? 0.2 : 0.80); float m = smoothstep(oben - 0.16, oben + 0.10, h + (s2 - 0.5) * 0.34 + (st - 0.5) * 0.25);
		vec3 stiel = k == 6 ? vec3(0.055, 0.092, 0.028) : (k == 7 ? c * 0.8 : c * 0.55); c = mix(stiel * (0.45 + 0.9 * st) * mix(0.45, 1.0, h), c * (0.7 + 0.55 * s2), m); if (h > 0.86 + 0.14 * st) discard; ao = mix(0.45, 1.0, h); }
	else { float e = 0.35; n.xz += (vec2(veg_noise(wp.xz * 5.0 + vec2(e, 0.0)), veg_noise(wp.xz * 5.0 + vec2(0.0, e))) - n3) * 1.5 * clamp(1.0 - px * 5.0, 0.0, 1.0) + wv * (g - 0.4) * 0.25; }
	c *= mix(wand ? 0.7 : 0.42, 1.0, smoothstep(nah.x * 0.6, nah.y, dist)); NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	ALBEDO = c * mix(1.0, 0.75, wetness); ROUGHNESS = 0.8; SPECULAR = 0.12; AO = ao; BACKLIGHT = c * 0.35;
}
#include "res://shaders/veg_lichtfn.gdshaderinc"
