shader_type spatial;
// Moped: alle festen Teile (Chrom, Guss, Stahl, Gummi, Leder, Kunststoff, Reifen ...) in EINEM Material.
// COLOR.r = grosse Verschattung, .g = Fugen/Hohlkehlen, .b = Sondermaske (Anlassfarben, Schrift, Biegung), .a = Palettennummer
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
const int N = 27;                              // = Laenge von PALETTE (bike_visual.gd) und PAL (blender/moped_kit.py)
uniform vec4 pal_a[N];                         // rgb (linear), Metall
uniform vec4 pal_b[N];                         // Rauheit, Detail-Lage, Detail-Staerke, Detail-Massstab
uniform vec4 pal_c[N];                         // Rauheits-Streuung, Kratzer, Schmutz, Glanz (SPECULAR)
uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float schmutz : hint_range(0, 1) = 0.35;
uniform float nachtlicht = 0.0;                // Tachozeiger leuchtet mit
uniform float susp = 0.0;                      // Einfederung vorn (Bremszug)
uniform vec3 dreck : source_color = vec3(0.20, 0.165, 0.125);
global uniform float wetness;
varying flat vec4 va;
varying flat vec4 vb;
varying flat vec4 vc;
varying flat int id;

void vertex() {
	id = clamp(int(COLOR.a * 255.0 + 0.5), 0, N - 1);
	va = pal_a[id]; vb = pal_b[id]; vc = pal_c[id];
	if (id == 23) { VERTEX.y += COLOR.b * susp; }
}

vec3 anlass(float t) {                          // Anlassfarben: Stroh - Braun - Violett - Blau - Graublau
	vec3 c = mix(vec3(1.0), vec3(0.93, 0.76, 0.48), smoothstep(0.10, 0.34, t));
	c = mix(c, vec3(0.62, 0.38, 0.30), smoothstep(0.36, 0.52, t));
	c = mix(c, vec3(0.40, 0.31, 0.55), smoothstep(0.52, 0.66, t));
	c = mix(c, vec3(0.33, 0.45, 0.70), smoothstep(0.66, 0.80, t));
	return mix(c, vec3(0.62, 0.63, 0.62), smoothstep(0.84, 1.0, t));
}

vec3 titan(float t) {                           // Oxidfarben auf Titan: Gold - Kupfer - Magenta - Violett - Koenigsblau - Tuerkis - helles Gold
	vec3 c = mix(vec3(1.0), vec3(1.10, 0.84, 0.42), smoothstep(0.08, 0.26, t));
	c = mix(c, vec3(0.98, 0.50, 0.36), smoothstep(0.28, 0.42, t));
	c = mix(c, vec3(0.78, 0.30, 0.66), smoothstep(0.42, 0.55, t));
	c = mix(c, vec3(0.34, 0.26, 0.92), smoothstep(0.55, 0.68, t));
	c = mix(c, vec3(0.12, 0.48, 1.05), smoothstep(0.68, 0.80, t));
	return mix(c, vec3(0.36, 0.95, 0.96), smoothstep(0.84, 1.0, t));
}

void fragment() {
	vec2 uv = UV * vb.w;
	vec4 d = texture(detail, vec3(uv, vb.y));
	vec4 k = texture(detail, vec3(UV * 0.83 + vec2(0.37, 0.11), 3.0));
	float ao = COLOR.r;
	float fuge = 1.0 - COLOR.g;
	float m = COLOR.b;
	vec3 a = va.rgb;
	float metall = va.a;
	float rauh = vb.x + (d.b - 0.5) * vc.x + (k.b - 0.5) * vc.y;
	if (id == 0 || id == 14) {                  // Kruemmer: Hitze
		float t = clamp(m * (id == 0 ? 0.80 : 1.0) + (k.b - 0.5) * 0.14 * step(0.02, m), 0.0, 1.0);
		vec3 an = anlass(t); an = mix(vec3(dot(an, vec3(0.33))), an, 1.25); a *= mix(vec3(1.0), an, id == 0 ? 0.62 : 0.92); rauh += smoothstep(0.1, 0.6, t) * 0.14;
	}
	if (id == 24) { a *= mix(vec3(1.0), anlass(clamp(m + (k.b - 0.5) * 0.10 * step(0.02, m), 0.0, 1.0)), 0.80); rauh += smoothstep(0.1, 0.6, m) * 0.06; }
	if (id == 25) { a *= titan(clamp(m + (k.b - 0.5) * 0.12, 0.0, 1.0)); }
	vec2 gewebe = vec2(0.0);
	if (id == 26) {                             // Hitzeband: Leinwandbindung, am Auslass verkohlt
		vec2 q = UV * vec2(62.0, 62.0); vec2 f = fract(q) - 0.5; float nah = 1.0 - smoothstep(0.25, 0.9, max(fwidth(q.x), fwidth(q.y)));
		bool auf = mod(floor(q.x) + floor(q.y), 2.0) < 1.0; gewebe = (auf ? vec2(f.x * 1.3, f.y * 0.4) : vec2(f.x * 0.4, f.y * 1.3)) * nah;
		float faden = 1.0 - smoothstep(0.30, 0.5, auf ? abs(f.x) : abs(f.y)); a *= mix(0.8, mix(0.45, 1.12, faden), nah) * (0.85 + (k.b - 0.5) * 0.5); a = mix(a, vec3(0.020, 0.018, 0.017), m * 0.75);
	}
	if (id == 7) { a = mix(a, vec3(0.62), smoothstep(0.7, 1.0, m)); a *= 1.0 + 0.9 * step(0.2, m) * step(m, 0.6); }
	if (id == 8) { a *= mix(0.72, 1.06, d.a); }
	// Dreck setzt sich in Fugen, Wischspuren halten Kanten sauber
	float s = smoothstep(0.22, 0.85, fuge * (1.0 + (d.b - 0.5) * 0.9 + (k.b - 0.5) * 1.6)) * schmutz * vc.z;
	a = mix(a, dreck * mix(1.0, 0.35, metall), s);
	metall *= 1.0 - s * 0.85;
	rauh = mix(rauh, 0.88, s);
	rauh = mix(rauh, rauh * 0.45, wetness * (1.0 - fuge) * 0.8);
	ALBEDO = a * mix(mix(0.80, 0.42, metall), 1.0, smoothstep(0.0, 0.85, ao));
	METALLIC = metall;
	ROUGHNESS = clamp(rauh, 0.035, 1.0);
	SPECULAR = vc.w * mix(0.35, 1.0, ao);
	NORMAL_MAP = vec3(0.5 + (d.rg - 0.5) * vb.z + (k.rg - 0.5) * vc.y * 0.9 + gewebe * 0.55, 1.0);
	AO = ao;
	EMISSION = id == 21 ? va.rgb * nachtlicht * 0.9 : vec3(0.0);
	AO_LIGHT_AFFECT = 0.45;
}
