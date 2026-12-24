shader_type spatial;
// Fahrzeuglack: Grundfarbe + Metallplaettchen + Klarlack, dazu Abziehbilder (UV2) und Staub in den Fugen
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 farbe : source_color = vec3(0.48, 0.12, 0.11);
uniform float glimmer : hint_range(0, 1) = 0.0;        // 0 = Uni, 1 = Metallic
uniform float matt : hint_range(0, 1) = 0.0;
uniform float perl : hint_range(0, 1) = 0.0;           // Farbkipp am Rand
uniform vec3 perlfarbe : source_color = vec3(0.2, 0.3, 0.9);
uniform sampler2D dekor : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform float dekor_an = 1.0;
uniform float dekor_dunkel = 0.0;                       // 1 = dunkle Schrift auf hellem Lack
uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float schmutz : hint_range(0, 1) = 0.35;
uniform vec3 dreck : source_color = vec3(0.23, 0.19, 0.145);
global uniform float wetness;
// Gestaltung (Slot "design"): gleiche Lage wie das Abziehbild (UV2). R = Flaeche in design_f1, G = Flaeche in design_f2, B = rau/rostig
uniform sampler2D design : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_black;
uniform float design_an = 0.0;
uniform vec3 design_f1 : source_color = vec3(0.92);
uniform vec3 design_f2 : source_color = vec3(0.05);
varying float seite;                                     // nur seitliche Flaechen tragen Bilder (sonst verschmieren sie)

void vertex() { seite = smoothstep(0.14, 0.34, abs(NORMAL.x)); }

vec3 h32(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

void fragment() {
	vec4 k = texture(detail, vec3(UV * 0.71 + vec2(0.13, 0.41), 3.0));
	vec4 w = texture(detail, vec3(UV * 0.55, 2.0));
	float ao = COLOR.r;
	float fuge = 1.0 - COLOR.g;
	vec3 a = farbe;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// Metallplaettchen: zufaellige Kippung je Zelle, in der Ferne ausgeblendet
	vec2 fl = UV * 300.0;
	float px = length(fwidth(fl));
	float nah = 1.0 - smoothstep(0.35, 1.6, px);
	vec3 r = h32(floor(fl)) * 2.0 - 1.0;
	float funkel = glimmer * nah;
	a = mix(a, a * (0.72 + 0.55 * ndv), glimmer);                       // Flop: am Rand dunkler
	a = mix(a, mix(perlfarbe, a, smoothstep(0.15, 0.85, ndv)), perl);
	a *= 1.0 + funkel * r.z * 0.22;
	vec3 ds = texture(design, UV2).rgb * design_an;
	a = mix(mix(a, design_f1, ds.r), design_f2, ds.g);
	vec4 dk = texture(dekor, UV2);
	vec3 dc = mix(dk.rgb, vec3(0.93) - dk.rgb * 0.9, dekor_dunkel);
	float da = dk.a * dekor_an * seite;
	a = mix(a, dc, da);
	float met = glimmer * 0.62 * (1.0 - da) * (1.0 - max(ds.r, ds.g));
	float ro = mix(mix(0.42, 0.34, glimmer), 0.62, matt) + (w.b - 0.5) * 0.10;
	float s = smoothstep(0.30, 0.95, fuge * (1.0 + (k.b - 0.5) * 1.6)) * schmutz;
	a = mix(a, dreck, s);
	met *= 1.0 - s;
	ALBEDO = a * mix(0.55, 1.0, smoothstep(0.0, 0.8, ao));
	METALLIC = met;
	ROUGHNESS = mix(ro, 0.9, max(s, ds.b));
	SPECULAR = mix(0.5, 0.35, matt) * mix(0.4, 1.0, ao);
	NORMAL_MAP = vec3(0.5 + r.xy * 0.13 * funkel + (w.rg - 0.5) * 0.10, 1.0);
	CLEARCOAT = (1.0 - matt * 0.93) * (1.0 - s) * (1.0 - ds.b) * mix(0.35, 1.0, ao);
	CLEARCOAT_ROUGHNESS = clamp(0.035 + (k.b - 0.45) * 0.10 + s * 0.4 - wetness * 0.02, 0.02, 1.0);
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
}
