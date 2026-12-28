shader_type spatial;
// Scheiben des Rocks: duennes Glas, durch das man wirklich in den Innenraum sieht. Die Spiegelung liegt voll obendrauf (blend_premul_alpha), egal wie durchsichtig die Scheibe ist.
// Von innen spiegelt sie kaum (sonst laege der Himmel quer ueber der Strasse). Innen und aussen sind im Modell zwei Flaechen, unterschieden ueber "mitte".
render_mode blend_premul_alpha, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;
global uniform float wetness;
global uniform float night;
uniform vec3 ton : source_color = vec3(0.055, 0.066, 0.064);   // Farbe des Glases in der Durchsicht
uniform float dicht = 0.20;                                      // so viel schluckt die Scheibe gerade von vorn
uniform float staub : hint_range(0, 1) = 0.12;
uniform float spiegel = 1.0;                                     // kleine Lampenglaeser spiegeln weniger als die grossen Scheiben
instance uniform vec4 mitte : instance_index(8) = vec4(0.0, 1.05, 0.06, 1.0);   // Mitte der Kabine, vom Knoten der Scheibe aus gesehen (setzt vierrad_optik.gd)
varying float innen;
varying vec3 ort;
varying vec3 nn;
void vertex() { ort = VERTEX; nn = NORMAL; innen = step(dot(NORMAL, VERTEX - mitte.xyz), 0.0); }
float z21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float rausch(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(z21(i), z21(i + vec2(1, 0)), f.x), mix(z21(i + vec2(0, 1)), z21(i + vec2(1, 1)), f.x), f.y); }
// Tropfen: je Zelle hoechstens einer. xy = Neigung, z = Deckung
vec3 tropfen(vec2 p, float menge) { vec2 i = floor(p), f = fract(p) - 0.5; float h = z21(i + 7.0); vec2 m = (vec2(z21(i), z21(i + 3.0)) - 0.5) * 0.55; float r = mix(0.10, 0.30, h * h); vec2 d = f - m; float a = step(1.0 - menge, z21(i + 19.0)) * smoothstep(r, r * 0.75, length(d)); return vec3(d / r * a, a); }
void fragment() {
	bool drin = innen > 0.5; float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float f = pow(1.0 - ndv, 5.0);
	float ry = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).y;
	// Himmel spiegelt sich hell, unter dem Horizont liegt die dunkle Strasse im Glas
	float sp = mix(0.30, 0.72, smoothstep(-0.03, 0.16, ry)); float d = dicht + 0.35 * f;
	float sch = staub * (0.05 + 0.10 * rausch(ort.zy * 34.0 + ort.x * 21.0) + 0.09 * rausch(ort.zy * 9.0 + 3.0)) * (1.0 - wetness);
	vec3 a = ton * d + vec3(0.42, 0.40, 0.36) * sch; float al = clamp(d + sch, 0.0, 0.97); ROUGHNESS = 0.03 + sch * 0.5;
	if (wetness > 0.05 && !drin) {                              // Regen steht in Tropfen auf der Scheibe
		vec2 q = abs(nn.x) > 0.7 ? ort.zy : ort.xy; float nah = 1.0 - smoothstep(0.004, 0.014, length(fwidth(q))); vec3 t = tropfen(q * 95.0, wetness * 0.55) + tropfen(q * 41.0 + 5.0, wetness * 0.30);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(abs(nn.x) > 0.7 ? vec3(0.0, t.y, t.x) : vec3(t.x, t.y, 0.0), 0.0)).xyz * 0.55 * nah); al = clamp(al + t.z * 0.10 * nah, 0.0, 0.97);
	}
	ALBEDO = a; ALPHA = al; SPECULAR = drin ? 0.16 : sp * spiegel; METALLIC = 0.0;
}
