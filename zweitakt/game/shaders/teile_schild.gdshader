shader_type spatial;
// Kennzeichen mit frei waehlbarem Text: Schrift aus einem Abstandsfeld, gepraegt. Regie: scripts/bike/bike_anbau.gd schild()
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
const int N = 10;
uniform sampler2D glyphen : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D druck : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 zeichen[N];                         // Mitte x, y (mm von links oben), Breitenfaktor, Glyphen-Nummer (< 0 = leer)
uniform vec2 mass = vec2(101.0, 130.0);
uniform float hoehe = 44.0;                      // Versalhoehe mm
uniform bool gross = false;
uniform vec3 farbe : source_color = vec3(0.02, 0.06, 0.32);
uniform vec3 grund : source_color = vec3(0.90, 0.905, 0.90);
uniform float schmutz = 0.35;
global uniform float wetness;

float glyphe(vec2 c, float id, vec2 gx, vec2 gy) { return textureGrad(glyphen, (clamp(c, 0.01, 0.99) + vec2(mod(id, 8.0), floor(id / 8.0))) / vec2(8.0, 5.0), gx, gy).r; }

void fragment() {
	vec2 p = UV * mass; vec2 dx = dFdx(p), dy = dFdy(p); float px = max(length(dx) + length(dy), 0.02) * 0.7;
	float zelle = hoehe * 1.3913; float skala = hoehe / 92.0 * 20.0;
	float best = -9.0; float bi = -1.0; vec2 bc = vec2(0.0); float bz = 1.0;
	for (int i = 0; i < N; i++) {
		vec4 z = zeichen[i]; if (z.w < 0.0) { continue; }
		vec2 c = (p - z.xy) / vec2(zelle * z.z, zelle) + 0.5;
		if (any(lessThan(c, vec2(0.0))) || any(greaterThan(c, vec2(1.0)))) { continue; }
		vec2 k = vec2(zelle * z.z * 8.0, zelle * 5.0); float v = glyphe(c, z.w, dx / k, dy / k);
		if (v > best) { best = v; bi = z.w; bc = c; bz = z.z; }
	}
	float schrift = 0.0; vec2 rel = vec2(0.0);
	if (bi >= 0.0) {
		schrift = clamp((best - 0.5) * skala / px + 0.5, 0.0, 1.0);
		vec2 k = vec2(zelle * bz * 8.0, zelle * 5.0); vec2 e = vec2(0.45) / vec2(zelle * bz, zelle);
		float gl = glyphe(bc + vec2(e.x, 0.0), bi, dx / k, dy / k) - glyphe(bc - vec2(e.x, 0.0), bi, dx / k, dy / k);
		float gh = glyphe(bc + vec2(0.0, e.y), bi, dx / k, dy / k) - glyphe(bc - vec2(0.0, e.y), bi, dx / k, dy / k);
		float d = (best - 0.42) * skala; float flanke = smoothstep(-1.5, -0.5, d) * smoothstep(1.3, 0.3, d);      // Praegekante 1,8 mm breit
		rel = -vec2(gl, gh) * skala / 0.9 * flanke * 0.62;
	}
	vec2 q = abs(p - mass * 0.5) - mass * 0.5 + (gross ? 9.0 : 7.0); float rd = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - (gross ? 5.0 : 3.6);
	float rahmen = clamp(((gross ? 1.5 : 0.75) - abs(rd)) / px + 0.5, 0.0, 1.0); float rf = smoothstep(2.0, 0.8, abs(rd + 0.0)) * smoothstep(0.2, 0.9, abs(rd));
	vec2 rn = q.x > q.y ? vec2(sign(p.x - mass.x * 0.5), 0.0) : vec2(0.0, sign(p.y - mass.y * 0.5)); rel += rn * sign(rd) * rf * 0.35;
	vec3 a = grund; vec4 o = texture(druck, UV);
	if (gross) { a = mix(a, o.rgb, o.a); } else { a = mix(a, farbe, o.r); }
	a = mix(a, farbe, max(schrift, rahmen));
	vec4 k1 = texture(detail, vec3(p * 0.0083, 3.0)); vec4 w = texture(detail, vec3(p * 0.0061 + 0.3, 2.0));
	float s = smoothstep(0.42, 1.0, (1.0 - COLOR.g) * 0.8 + (w.b - 0.5) * 0.9 + UV.y * 0.24 + length(rel) * 0.45 + 0.08) * schmutz;
	a = mix(a, vec3(0.16, 0.13, 0.095), s * 0.9);
	ALBEDO = a * mix(0.65, 1.0, COLOR.r); METALLIC = 0.0; ROUGHNESS = mix(mix(0.30 + (k1.b - 0.5) * 0.2, 0.85, s), 0.10, wetness * 0.6); SPECULAR = 0.5;
	NORMAL_MAP = vec3(clamp(0.5 + rel * 0.5 + (w.rg - 0.5) * 0.03, 0.0, 1.0), 1.0); AO = COLOR.r;
}
