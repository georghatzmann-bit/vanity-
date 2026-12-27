shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Der Blitz selbst: weisser Kern, Strahlen, orange Rand. Steht immer zur Kamera
uniform float k = 0.0; uniform float saat = 0.0; uniform float hell = 60.0;
void vertex() { mat4 m = VIEW_MATRIX * MODEL_MATRIX; float s = length(MODEL_MATRIX[0].xyz); MODELVIEW_MATRIX = mat4(vec4(s, 0, 0, 0), vec4(0, s, 0, 0), vec4(0, 0, s, 0), m[3]); }
float h(float x) { return fract(sin(x * 127.1 + saat * 31.7) * 43758.5453); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0; float r = length(p); float a = atan(p.y, p.x) / TAU + 0.5; float z = a * 19.0; float i = floor(z); float f = fract(z);
	float za = mix(h(mod(i, 19.0)), h(mod(i + 1.0, 19.0)), f * f * (3.0 - 2.0 * f)); float rand = mix(0.30, 0.92, za * za);
	float kern = exp(-r * r * 26.0); float strahl = smoothstep(rand, 0.0, r); strahl *= strahl * strahl; float hof = exp(-r * r * 5.0) * smoothstep(1.0, 0.7, r) * 0.10;
	vec3 c = vec3(1.0, 0.97, 0.90) * kern * 1.6 + mix(vec3(1.0, 0.55, 0.20), vec3(1.0, 0.86, 0.62), 1.0 - r) * strahl * 0.8 + vec3(1.0, 0.62, 0.32) * hof;
	ALBEDO = c * hell * (1.0 - k) * (1.0 - k);
}
