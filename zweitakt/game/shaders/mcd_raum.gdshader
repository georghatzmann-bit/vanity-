shader_type spatial;
render_mode cull_back;
// Alles aus Farbe und Lagen: Fliesen, Riemchen, Decke, Lack, Stahl, Leuchtflaechen. COLOR = Toenung, COLOR.a = Nummer im Stoff (par: Lage, Rauheit, Metall, Leuchten)
#include "mcd_raum.gdshaderinc"
uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 par[64];
uniform float leuchten = 1.0;
varying flat vec4 st;
void vertex() { st = par[int(COLOR.a * 255.0 + .5)]; ort_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; n_w = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	vec3 u = vec3(UV, st.x); vec3 f = texture(farbe, u).rgb * COLOR.rgb; vec3 n = texture(nr, u).rgb;
	ALBEDO = f; METALLIC = st.z; ROUGHNESS = clamp(n.b * st.y, .05, 1.0); SPECULAR = .5;
	NORMAL_MAP = vec3(n.rg, 1.0); NORMAL_MAP_DEPTH = 1.0;
	IRRADIANCE = vec4(lichtkarte(UV2, n_w), 1.0);
	EMISSION = f * st.w * leuchten;
}
