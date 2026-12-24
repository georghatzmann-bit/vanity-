shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Letzte Stufe vor der Oberflaeche: Linse. Alles sehr dezent - man soll es fuehlen, nicht sehen.
uniform sampler2D bild : hint_screen_texture, filter_linear, repeat_disable;
uniform float schaerfe = .2;
uniform float nitro = 0.0;
uniform float schock = 0.0;
uniform float tempo = 0.0;
uniform float regen = 0.0;
uniform float nacht = 0.0;
uniform bool fein = true;
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec3 h32(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yzz) * q.zyx); }
// Tropfen auf der Linse: xy Versatz, z Deckung. Gitter mit zufaelliger Lage, laufende Tropfen ziehen eine Spur
vec3 tropfen(vec2 uv, float t, float zell, float lauf) {
	vec2 q = uv * vec2(zell, zell * mix(1.0, .42, lauf)); float sp = floor(q.x); q.y -= lauf * (t * (.10 + .22 * h12(vec2(sp, 3.0))) + h12(vec2(sp, 9.0)) * 7.0); vec2 id = floor(q); vec2 f = fract(q) - .5; vec3 r = h32(id + zell);
	float leben = fract(r.z + t * mix(.055, .03, lauf)); float an = smoothstep(0.0, .06, leben) * smoothstep(1.0, .55, leben) * step(r.x + r.y, .30 + 1.0 * regen); vec2 c = (r.xy - .5) * .62; vec2 d = f - c; if (lauf > .5) { d.y *= .55; d.x += sin(q.y * 9.0 + r.x * 20.0) * .025; }
	float ra = mix(.07, .24, r.z * r.z) * (.55 + .45 * leben); d.x *= 1.0 + .25 * sin(atan(d.y, d.x) * 3.0 + r.x * 9.0); float l = length(d) / ra; float m = smoothstep(1.0, .82, l) * an; return vec3(-d / ra * m * smoothstep(0.0, 1.0, l) * ra * 1.5, m);
}
void fragment() {
	vec2 uv = SCREEN_UV, px = SCREEN_PIXEL_SIZE; vec2 m = uv - .5; float asp = px.y / px.x; vec2 mq = m * vec2(asp, 1.0); float r2 = dot(mq, mq); float glanz = 0.0, deck = 0.0;
	if (regen > .01) {
		vec2 a = vec2(uv.x * asp, uv.y); vec3 d = tropfen(a, TIME, 5.5, 0.0) + tropfen(a * 1.03 + .31, TIME, 11.0, 0.0) * .7 + tropfen(a + .17, TIME, 4.2, 1.0); deck = clamp(d.z, 0.0, 1.0); uv += d.xy * vec2(1.0 / asp, 1.0) * 1.1 * smoothstep(0.0, .3, regen); glanz = deck * (d.y * -3.0 + .02);
	}
	vec3 c = texture(bild, uv).rgb;
	float zug = nitro * .030 + schock * .022 + tempo * tempo * tempo * .0055;
	if (zug > .0004) {                       // radiale Unschaerfe + Farbsaum nur am Rand
		float k = smoothstep(.02, .55, r2); vec2 v = m * zug * k * 2.0; vec3 s = vec3(0.0), w = vec3(0.0); float j = h12(FRAGCOORD.xy + fract(TIME) * 61.0);
		for (int i = 0; i < 8; i++) { float f = (float(i) + j) / 8.0; vec3 g = vec3(f, 1.0 - abs(f * 2.0 - 1.0), 1.0 - f) * .8 + .35; s += texture(bild, uv - v * f).rgb * g; w += g; } c = mix(c, s / w, smoothstep(0.0, .06, k));
	}
	if (schaerfe > .01 && deck < .5) {
		vec3 a = texture(bild, uv + vec2(px.x, 0.0)).rgb, b = texture(bild, uv - vec2(px.x, 0.0)).rgb, e = texture(bild, uv + vec2(0.0, px.y)).rgb, f = texture(bild, uv - vec2(0.0, px.y)).rgb; vec3 mn = min(c, min(min(a, b), min(e, f))), mx = max(c, max(max(a, b), max(e, f)));
		vec3 am = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, vec3(1e-3)), 0.0, 1.0)); vec3 w = -am * schaerfe * .5; c = clamp((c + (a + b + e + f) * w) / (1.0 + 4.0 * w), mn * .92, mx * 1.05);
	}
	c += glanz * vec3(.55, .6, .65) * (1.0 - .6 * nacht); c *= 1.0 - deck * .10;
	c *= 1.0 - (.20 + .10 * tempo + .22 * schock) * smoothstep(.10, 1.05, r2 * 1.15);
	float l = dot(c, vec3(.3, .6, .1)); float n = h12(FRAGCOORD.xy + fract(TIME * 7.13) * vec2(313.0, 171.0)) + h12(FRAGCOORD.xy * 1.31 + fract(TIME * 3.7) * 97.0) - 1.0; c += n * mix(.016, .006, l) * (1.0 + .6 * nacht);
	COLOR = vec4(c, 1.0);
}
