shader_type spatial;
// Glasscheiben (Wartehaus, Wagenbox)
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;
varying vec3 v_w;
instance uniform float weit : instance_index(1) = 0.0;          // ab hier ist das Teil weg (m), 0 = nie. Davor waechst es aus dem Boden, sonst ploppen ganze Zaunreihen auf
void vertex() { if (weit > 0.0) { float wf = 1.0 - smoothstep(weit - min(30.0, weit * 0.2), weit, distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz)); VERTEX *= wf * step(0.03, wf); } v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float s = fract(sin(dot(floor(v_w.xz * 9.0 + v_w.y * 3.0), vec2(12.9898, 78.233))) * 43758.5);
	ALBEDO = COLOR.rgb * 0.55; ROUGHNESS = 0.06 + s * 0.05; METALLIC = 0.0; SPECULAR = 0.6;
	ALPHA = mix(0.16, 0.75, f);
}
