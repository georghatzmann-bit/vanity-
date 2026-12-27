shader_type spatial;
// Blueten: echte kleine Netze (Stiel + Kopf). UV = Standplatz im Feld, UV2 = (Sorte, Zufall), COLOR = Bluetenfarbe, a = Kopf
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque;
#include "res://shaders/veg_flur.gdshaderinc"
uniform float feld = 8.0;
uniform vec2 weit = vec2(26.0, 34.0);
varying vec4 col;
void vertex() {
	vec3 o3 = MODEL_MATRIX[3].xyz; vec2 root = o3.xz + UV * feld; vec3 v = VERTEX - o3; float s0 = UV2.x; float h1 = veg_hash(root * 3.17 + s0); root += (vec2(h1, veg_hash(root * 9.1)) - 0.5) * 1.2; float d = distance(root, cam_pos.xz);
	vec4 k = stand(root); int art = int(k.g * 255.0 / 16.0 + 0.5); float rm = rand_m(root); float H = 0.0, gr = 1.0;
	// Sorten: 0 Loewenzahn 1 Gaensebluemchen 2 Rotklee 3 Hahnenfuss 4 Margerite 5 Wiesensalbei 6 Mohn 7 Kornblume
	float nest = veg_noise(root * 0.11 + s0 * 17.0) * 0.65 + veg_noise(root * 0.6 + s0 * 5.0) * 0.45; float da = smoothstep(0.55, 0.78, nest);
	if (art == 1) { if (s0 < 0.5) H = 0.07 + 0.05 * h1; else if (s0 < 1.5) H = 0.055 + 0.03 * h1; else if (s0 < 2.5) { H = 0.06; gr = 0.75; } else H = 0.0; }
	else if (art == 2 || art == 11) { float hh = art == 2 ? mix(0.13, 0.50, k.a * 0.65 + 0.17) : 0.55; H = s0 < 0.5 ? 0.12 + 0.12 * h1 : (s0 < 1.5 ? 0.0 : hh * (0.85 + 0.45 * h1)); if (s0 > 5.5) H = art == 11 ? 0.62 + 0.25 * h1 : 0.0; }
	else if (art == 4 || art == 5 || art == 10) { H = s0 > 5.5 && rm < 3.9 ? (0.88 + 0.12 * h1) : 0.0; da *= 0.8; }
	da *= k.b * halm_frei(root); if (rm < 0.06 || h1 > da || d > mix(weit.y, weit.x, 0.05) || H <= 0.0) { VERTEX = vec3(root.x, -900.0, root.y); }
	else {
		float sc = 1.0 - smoothstep(weit.x, weit.y, d); vec2 wv = wind.xz; float g = veg_gust(root); vec3 dk = druck(root); vec2 b = wv * (0.10 + 0.35 * g) * H + vec2(sin(TIME * 2.7 + h1 * 30.0), cos(TIME * 2.3 + h1 * 20.0)) * 0.025 * H + (vec2(veg_hash(root), h1) - 0.5) * 0.25 * H; b = mix(b, dk.xy * H * 0.9, dk.z);
		float kopf = COLOR.a, y = kopf > 0.5 ? 1.0 : v.y; vec3 p = vec3(root.x, boden(root) - 0.01, root.y) + vec3(b.x * y * y, H * y * sc * (1.0 - 0.7 * dk.z), b.y * y * y);
		if (kopf > 0.5) { float a = h1 * 6.283; vec2 e = vec2(cos(a), sin(a)); vec3 q = v; q.y -= 1.0; q.xz = vec2(q.x * e.x - q.z * e.y, q.x * e.y + q.z * e.x); float ti = (h1 - 0.5) * 0.9 + 0.25; q = vec3(q.x, q.y * cos(ti) - q.z * sin(ti), q.y * sin(ti) + q.z * cos(ti)); p += q * gr * sc * (0.85 + 0.35 * h1) * (1.0 + d * 0.02); } else p.xz += v.xz * (1.0 + d * 0.12);
		VERTEX = p; if (kopf > 0.5) NORMAL = veg_nz(NORMAL + vec3(0.0, 0.6, 0.0)); else NORMAL = vec3(0.0, 1.0, 0.0);
	}
	col = COLOR;
}
void fragment() { if (!(dot(abs(col), vec4(1.0)) + dot(abs(NORMAL), vec3(1.0)) < 100.0)) discard;      // Splitter ohne Flaeche geben sonst NaN aus, siehe veg_gras.gdshader
	if (!FRONT_FACING) NORMAL = -NORMAL; ALBEDO = col.rgb; ROUGHNESS = 0.6; SPECULAR = 0.15; BACKLIGHT = max(col.rgb * 0.7, vec3(0.002)); }
#include "res://shaders/veg_lichtfn.gdshaderinc"
