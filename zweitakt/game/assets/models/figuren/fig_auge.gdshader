shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 blick = vec2(0.0);  // Blickrichtung (rad): x rechts, y hoch
uniform float pupille = 1.0;
varying vec2 v_uv;
void vertex() { v_uv = UV; }
void fragment() {
	vec2 q = v_uv - vec2(0.5) - vec2(blick.x, -blick.y) * 0.50;
	float r = length(q);
	// Brechung in der Hornhaut: Iris liegt etwas tiefer
	vec2 schraeg = vec2(dot(VIEW, TANGENT), -dot(VIEW, BINORMAL));
	q -= schraeg * 0.035 * smoothstep(0.21, 0.10, r); r = length(q);
	float iris = smoothstep(0.200, 0.165, r);
	float pr = mix(r, r / pupille, smoothstep(0.17, 0.05, r));
	vec2 uv = vec2(0.5) + (r > 0.0001 ? q / r * pr : q);
	vec3 c = texture(tex_a, uv).rgb;
	// Lidschatten: oben dunkler, Raender dunkler
	float oben = smoothstep(0.02, 0.30, 0.5 - v_uv.y);
	float rand = smoothstep(0.16, 0.42, length((v_uv - vec2(0.5, 0.53)) * vec2(0.80, 1.25)));
	float ao = (1.0 - 0.62 * oben) * (1.0 - 0.55 * rand);
	ALBEDO = c * ao;
	AO = ao; AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = mix(0.16, 0.035, iris); SPECULAR = 0.55;
	CLEARCOAT = 0.6; CLEARCOAT_ROUGHNESS = 0.03;
}
