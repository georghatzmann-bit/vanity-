shader_type spatial;
render_mode cull_back;
// Wellpappe: glatte Decklage mit Fasern und leicht durchscheinender Welle, an den Schnittkanten (COLOR.r = 1) sieht man die Welle. UV = Meter, UV2.y = quer durch die Dicke 0..1, COLOR.g = abgegriffen
uniform vec3 farbe : source_color = vec3(.735, .585, .415);
float z(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(z(i), z(i + vec2(1, 0)), f.x), mix(z(i + vec2(0, 1)), z(i + vec2(1, 1)), f.x), f.y); }
// Rauschen, das in der Ferne zur Mitte wird statt zu flimmern oder Kloetzchen zu bilden
float m(vec2 u, vec2 f, vec2 px) { vec2 s = px * f; return mix(.5, n(u * f), smoothstep(.9, .35, max(s.x, s.y))); }
void fragment() {
	vec2 px = fwidth(UV);
	vec2 u = UV; float w = sin(u.x * 6.28318 / .0068);
	float weit = clamp(1.0 - fwidth(u.x) / .0025, 0.0, 1.0);
	float faser = m(u, vec2(1400.0, 210.0), px) * .5 + m(u, vec2(160.0, 520.0), px) * .3 + n(u * 9.0) * .2;
	vec3 c = farbe * (.88 + .20 * faser + .035 * w * weit) * mix(1.0, .72, COLOR.g * (.6 + .8 * m(u, vec2(60.0), px)));
	c = mix(c, farbe * 1.25, smoothstep(.80, .98, m(u, vec2(700.0, 900.0), px)) * .25);
	if (COLOR.r > .5) {
		float y = UV2.y; float welle = .5 + .33 * sin(u.x * 6.28318 / .0068); float linie = max(smoothstep(.17, .07, abs(y - welle)), max(smoothstep(.78, .88, y), smoothstep(.22, .12, y)));
		c = mix(farbe * .48, mix(farbe * .20, farbe * .98, linie), weit);
	}
	ALBEDO = c; ROUGHNESS = .92; SPECULAR = .22;
	if (COLOR.r <= .5) NORMAL_MAP = vec3(.5 + .055 * cos(u.x * 6.28318 / .0068) * weit, .5 + (m(u, vec2(90.0), px) - .5) * .06, 1.0);
}
