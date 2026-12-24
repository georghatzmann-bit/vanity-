shader_type spatial;
// Wimpel: flattert mit dem Fahrtwind, UV.x = Abstand vom Mast
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/teile_rute.gdshaderinc"
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind = 0.0;                          // 0 = haengt schlaff, 1 = straff
uniform float zeit = 0.0;                          // laeuft mit der Fahrt
uniform vec2 richtung = vec2(0.0, 1.0);            // wohin er weht (x, z)
varying float falte;
void vertex() {
	float u = UV.x; float l = u * 0.42; vec3 mast = rute_biegen(vec3(0.0, VERTEX.y, 0.004)); float v = UV.y - 0.5;
	float schlaff = 1.0 - wind; float ph = u * 9.0 - zeit * 6.0 + v * 1.4;
	float amp = u * mix(0.030, 0.052, wind) * (1.0 + 0.35 * sin(zeit * 1.7)); float w = sin(ph) * amp + sin(ph * 1.9 + 1.3) * amp * 0.35;
	float haengt = schlaff * schlaff; vec2 r = normalize(richtung + vec2(1e-4)); vec2 q = vec2(-r.y, r.x);
	float raus = l * mix(1.0, 0.42, haengt); float runter = l * haengt * 0.86;
	vec3 p = mast + vec3(r.x * raus + q.x * (w + haengt * sin(u * 14.0 + v * 3.0) * 0.022 * u), -runter + sin(ph * 0.5) * amp * 0.4 * wind, r.y * raus + q.y * (w + haengt * sin(u * 14.0 + v * 3.0) * 0.022 * u));
	float dw = (cos(ph) * 9.0 * amp + cos(ph * 1.9 + 1.3) * 17.0 * amp * 0.35) / 0.42; falte = dw * 0.5;
	VERTEX = p; NORMAL = normalize(vec3(q.x, 0.0, q.y) - vec3(r.x, 0.0, r.y) * dw * 0.9);
}
void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Schrift (0.245..0.955) auf der Gegenseite umdrehen, damit der Wimpel von beiden Seiten lesbar ist
	vec2 tx = dFdx(UV), ty = dFdy(UV); vec2 uv = UV; if (tx.x * ty.y - tx.y * ty.x < 0.0 && uv.x > 0.24 && uv.x < 0.96) { uv.x = 1.2 - uv.x; }
	vec3 c = textureGrad(bild, uv, tx, ty).rgb; float saum = smoothstep(0.012, 0.0, abs(UV.x - 0.03)); vec2 g = UV * vec2(420.0, 260.0) * 1.6; float nah = 1.0 - smoothstep(0.3, 0.9, fwidth(g.x));
	ALBEDO = c * (0.94 + 0.06 * sin(g.x * 3.14) * sin(g.y * 3.14) * nah) * (1.0 - saum * 0.25) * (0.92 + 0.08 * falte); ROUGHNESS = 0.72; SPECULAR = 0.25; BACKLIGHT = c * 0.5;
}
