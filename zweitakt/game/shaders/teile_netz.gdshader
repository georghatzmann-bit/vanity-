shader_type spatial;
// Lochgitter vor dunklem Hohlraum
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
void fragment() {
	vec2 u = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * UV * 22.0; vec2 f = abs(fract(u) - 0.5); float px = max(fwidth(u.x), fwidth(u.y)); float nah = 1.0 - smoothstep(0.35, 1.0, px);
	float d = 0.5 - max(f.x, f.y); float st = 1.0 - smoothstep(0.11 - px * 0.5, 0.11 + px * 0.5 + 0.01, d); st = mix(0.40, st, nah);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = mix(vec3(0.0015), vec3(0.055), st) * mix(0.4, 1.0, COLOR.r); METALLIC = 0.0; ROUGHNESS = mix(1.0, 0.42, st); SPECULAR = 0.5 * st; AO = COLOR.r;
}
