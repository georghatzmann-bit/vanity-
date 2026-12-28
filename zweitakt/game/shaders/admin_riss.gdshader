shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// RISS IM HIMMEL (fx/admin_enthuellung.gd): ein Loch mit gluehendem Rand, innen dreht es sich zum Licht, aussen ziehen Wolkenarme hinein
uniform vec3 a : source_color = vec3(1.0, .1, .12); uniform vec3 b : source_color = vec3(.14, .36, 1.0);
uniform float auf = 1.0; uniform float jetzt = 0.0; uniform float hell = 1.0; uniform float wolken = 1.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p), q = fract(p); q = q * q * (3.0 - 2.0 * q); return mix(mix(h(i), h(i + vec2(1.0, 0.0)), q.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), q.x), q.y); }
vec2 dreh(vec2 p, float w) { float c = cos(w), s = sin(w); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }
float fbm(vec2 p) { float v = 0.0, g = .5; for (int i = 0; i < 4; i++) { v += g * n(p); p = dreh(p, .6) * 2.03 + 7.1; g *= .5; } return v; }
void fragment() {
	vec2 p = (UV - .5) * 2.0; float r = length(p); float loch = max(.34 * auf, .002);
	float kante = loch * (1.0 + .45 * (fbm(p * 7.0 + jetzt * .25) - .47)); float innen = (1.0 - smoothstep(kante - .012, kante + .004, r)) * step(.01, auf);
	float rand = (exp(-abs(r - kante) * 60.0) + .28 * exp(-abs(r - kante) * 13.0)) * smoothstep(0.0, .15, auf) * (1.0 - smoothstep(.7, 1.0, r));
	vec2 q = dreh(p, 2.6 / (r + .3) - jetzt * .20); float w = fbm(q * 5.0); float nah = exp(-max(r - loch, 0.0) * 4.5);
	float arme = smoothstep(.36, .72, w) * (1.0 - smoothstep(.45, 1.0, r)) * smoothstep(0.0, .5, auf);
	float ri = r / loch; vec2 qi = dreh(p / loch, 2.4 / (ri + .15) + jetzt * .9); float wi = fbm(qi * 2.8); float tief = pow(clamp(1.0 - ri, 0.0, 1.0), 2.2);
	vec3 ci = mix(b, a, smoothstep(.35, .62, wi)) * pow(wi * 1.5, 3.0) * 1.5 + vec3(1.0, .95, .90) * tief * 2.4;
	vec3 cw = mix(vec3(.030, .034, .048), mix(a, b, smoothstep(.35, .65, n(q * 2.2))), .10 + .75 * nah) * (.35 + 1.5 * nah) * w * 1.6;
	float al = clamp(max(innen, arme * .92 * wolken), 0.0, 1.0);
	ALBEDO = (ci * innen + cw * arme * (1.0 - innen) + mix(mix(b, a, smoothstep(-.4, .4, p.x)), vec3(1.0), .45) * rand * 2.6) * hell; ALPHA = al * min(hell * 1.5, 1.0);
}
