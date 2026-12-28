shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// LICHTSAEULE und DRUCKWELLE beim Live-Event: ein offener Zylinder. welle = 1: unten hell, nach oben weg
uniform vec3 a : source_color = vec3(1.0, .6, .2); uniform float stark = 1.0; uniform float jetzt = 0.0; uniform float zieh = 3.0; uniform float welle = 0.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p), q = fract(p); q = q * q * (3.0 - 2.0 * q); float x = mod(i.x + 1.0, 32.0); i.x = mod(i.x, 32.0); return mix(mix(h(i), h(vec2(x, i.y)), q.x), mix(h(i + vec2(0.0, 1.0)), h(vec2(x, i.y + 1.0)), q.x), q.y); }
void fragment() {
	float y = clamp(UV.y * 2.0, 0.0, 1.0); float voll = pow(abs(dot(normalize(NORMAL), VIEW)), 1.8); float s = n(vec2(UV.x * 32.0, y * 9.0 - jetzt * zieh)) * .6 + n(vec2(UV.x * 32.0, y * 31.0 - jetzt * zieh * 2.3)) * .4;
	float m = mix(voll * (.45 + 1.1 * s * s), pow(y, 3.0) * (.5 + s), welle); ALBEDO = mix(a, vec3(1.0), .55 * m * (1.0 - welle)) * m * stark * smoothstep(0.0, .06, y);
}
