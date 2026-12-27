shader_type spatial;
render_mode cull_back;
// Eiche und Fischgraet-Boden: je eine eigene Textur in voller Schaerfe
#include "mcd_raum.gdshaderinc"
uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 par[64];
uniform float rauh = 1.0;
varying flat float st;
void vertex() { st = par[int(COLOR.a * 255.0 + .5)].y; ort_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; n_w = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	vec3 n = texture(nr, UV).rgb; float s = schatten();
	ALBEDO = texture(farbe, UV).rgb * COLOR.rgb; ROUGHNESS = clamp(n.b * st * rauh, .05, 1.0); SPECULAR = .5; METALLIC = 0.0;
	NORMAL_MAP = vec3(n.rg, 1.0); NORMAL_MAP_DEPTH = 1.0;
	IRRADIANCE = vec4(lichtkarte(UV2, n_w) * s, 1.0); AO = s; AO_LIGHT_AFFECT = .3;
}
