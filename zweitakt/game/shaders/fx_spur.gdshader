shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;
// Reifenspur als Band auf der Fahrbahn. UV.x quer, UV.y Laenge in m, UV2 = (Geburtszeit s, Staerke), COLOR rgb Farbe, a = Erde (1) / Gummi (0)
uniform float jetzt = 0.0; uniform float dauer = 120.0; global uniform float wetness;
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h12(i), h12(i + vec2(1.0, 0.0)), f.x), mix(h12(i + vec2(0.0, 1.0)), h12(i + vec2(1.0, 1.0)), f.x), f.y); }
void vertex() { vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; float d = length(v); v -= v / d * min(.012 + d * .0022, d * .05); MODELVIEW_MATRIX = mat4(1.0); NORMAL = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz; VERTEX = v; }
void fragment() {
	float q = abs(UV.x - .5) * 2.0; float n = vn(vec2(UV.x * 9.0, UV.y * 7.0)), g = vn(vec2(UV.x * 38.0, UV.y * 60.0)); float alt = 1.0 - smoothstep(dauer * .5, dauer, jetzt - UV2.x); float rand = smoothstep(1.0, .72, q + (n - .5) * .3); float a;
	if (COLOR.a < .5) { float rille = 1.0 - .5 * smoothstep(.05, .02, abs(abs(UV.x - .5) - .16)); a = rand * rille * (.55 + .45 * n) * smoothstep(.12, .55, g + UV2.y * .7) * .80; ROUGHNESS = mix(.62, .3, wetness); SPECULAR = .45; }
	else { float st = smoothstep(.35, .5, abs(fract(UV.y * 9.0 + step(.5, UV.x) * .5) - .5) + (q - .5) * .15); a = rand * mix(.45, .95, st) * (.6 + .4 * g); ROUGHNESS = .95; SPECULAR = .2; vec3 t = normalize(vec3((UV.x - .5) * -1.4 * rand, (st - .5) * .5, 1.0)); NORMAL = normalize(mix(NORMAL, NORMAL + TANGENT * t.x, .0)); }
	ALBEDO = COLOR.rgb * (.8 + .4 * n); ALPHA = clamp(a * UV2.y, 0.0, 1.0) * alt * (1.0 - .55 * wetness * step(COLOR.a, .5));
}
