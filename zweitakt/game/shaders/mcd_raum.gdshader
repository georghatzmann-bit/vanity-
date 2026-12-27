shader_type spatial;
render_mode cull_back;
// Alles aus Farbe und Lagen: Fliesen, Riemchen, Decke, Lack, Stahl, Leuchtflaechen. COLOR = Toenung, COLOR.a = Nummer im Stoff (par: Lage, Rauheit, Metall, Leuchten)
#include "mcd_raum.gdshaderinc"
uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 par[64];
uniform float leuchten = 1.0;
// Glasierte Fliesen (Lage 1, 15 cm, halber Verband) spiegeln die Deckenlampen: ein Blick in die gemalte Decke (R = Lampe). Jede Fliese sitzt etwas schief und ist
// leicht wellig, das wird hier gerechnet: aus einer Normalenkarte mit 8 Bit bekaeme die Spiegelung Treppen. Die Sonde im Raum ist fuer die Lampen zu grob
uniform sampler2D decke : filter_linear_mipmap, repeat_disable;
uniform vec4 decke_mass = vec4(19.0, 12.2, 3.2, 40.0);          // Breite, Tiefe, Hoehe (m), Bildpunkte je m
uniform vec3 decke_licht = vec3(0.0);
vec2 glasur(vec2 m, float pm) {          // m = Ort auf der Wand in Metern, pm = Groesse eines Bildpunkts dort; Neigung der Oberflaeche
	float r = floor(m.y / .15); vec2 id = vec2(floor((m.x + mod(r, 2.0) * .075) / .15), r);
	vec2 h = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 4375.85); vec2 w = m + h * 7.0;
	vec2 fein = vec2(sin(w.x * 150.0 + 2.0 * sin(w.y * 90.0)), sin(w.y * 170.0 + 2.0 * sin(w.x * 110.0))) * .0030 * (1.0 - smoothstep(.003, .010, pm));          // feine Koernung der Glasur, nur von nahem
	return (h - .5) * .030 + vec2(cos(w.x * 47.0 + 1.3 * sin(w.y * 31.0)), cos(w.y * 53.0 + 1.1 * sin(w.x * 37.0))) * .0040 + fein;
}
varying flat vec4 st;
void vertex() { st = par[int(COLOR.a * 255.0 + .5)]; ort_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; n_w = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	vec3 u = vec3(UV, st.x); vec3 f = texture(farbe, u).rgb * COLOR.rgb; vec3 n = texture(nr, u).rgb;
	ALBEDO = f; METALLIC = st.z; ROUGHNESS = clamp(n.b * st.y, .05, 1.0); SPECULAR = .5;
	NORMAL_MAP = vec3(n.rg, 1.0); NORMAL_MAP_DEPTH = 1.0;
	IRRADIANCE = vec4(lichtkarte(UV2, n_w), 1.0);
	EMISSION = f * st.w * leuchten;
	if (st.x == 1.0) {
		float bw = 2.0 / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]); float pm = -VERTEX.z * bw / max(dot(NORMAL, VIEW), .15);          // Winkel eines Bildpunkts, seine Groesse auf der Wand
		vec2 k = n.rg * 2.0 - 1.0 - vec2(.0039); float kante = smoothstep(.006, .02, length(k)); k = k * kante + glasur(UV * 1.2, pm) * step(n.b, .5);
		NORMAL_MAP = vec3(k * .5 + .5, 1.0); vec3 nn = normalize(TANGENT * k.x + BINORMAL * k.y + NORMAL * sqrt(max(0.0, 1.0 - dot(k, k))));
		vec3 r = mat3(zum_raum) * mat3(INV_VIEW_MATRIX) * reflect(-VIEW, nn); vec3 p = (zum_raum * vec4(ort_w, 1.0)).xyz;
		float s = (decke_mass.z - p.y) / max(r.y, .03); vec2 q = vec2(p.x + r.x * s, -p.z - r.z * s) * decke_mass.w;
		float w = textureLod(decke, q / (decke_mass.xy * decke_mass.w), log2(max(1.0, s * decke_mass.w * (.016 + bw + 2.5 * pm)))).r * step(n.b, .5) * (1.0 - .7 * kante) * smoothstep(.03, .08, r.y);          // die Fuge glaenzt nicht
		EMISSION += leuchten * min(decke_licht * w * (.04 + .96 * pow(1.0 - clamp(dot(nn, VIEW), 0.0, 1.0), 5.0)), vec3(3.0));
	}
}
