shader_type spatial;
render_mode cull_back;
// Bilder, Schilder und Bildschirme (Atlas mcd_bilder.jpg); leuchtend, wenn der Stoff es sagt
#include "mcd_raum.gdshaderinc"
uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 par[64];
uniform float leuchten = 1.0;
varying flat vec4 st;
void vertex() { st = par[int(COLOR.a * 255.0 + .5)]; ort_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; n_w = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	vec3 f = texture(farbe, UV).rgb * COLOR.rgb; ALBEDO = f * (st.w > 0.0 ? .12 : 1.0); ROUGHNESS = st.w > 0.0 ? .18 : .55 * st.y; SPECULAR = .5; METALLIC = 0.0;
	IRRADIANCE = vec4(lichtkarte(UV2, n_w), 1.0); EMISSION = f * st.w * leuchten;
}
