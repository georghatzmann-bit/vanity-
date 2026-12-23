shader_type spatial;
// Glasscheiben (Wartehaus, Wagenbox)
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;
varying vec3 v_w;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float s = fract(sin(dot(floor(v_w.xz * 9.0 + v_w.y * 3.0), vec2(12.9898, 78.233))) * 43758.5);
	ALBEDO = COLOR.rgb * 0.55; ROUGHNESS = 0.06 + s * 0.05; METALLIC = 0.0; SPECULAR = 0.6;
	ALPHA = mix(0.16, 0.75, f);
}
