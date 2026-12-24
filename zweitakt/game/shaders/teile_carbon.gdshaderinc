// Sichtcarbon, Koeper 2/2: Straenge von 2,2 mm. uv in 100 mm. -> xy Normale (Tangentenraum, -1..1), z = Helligkeit
vec3 carbon_gewebe(vec2 uv) {
	vec2 q = uv * 45.0; float px = max(fwidth(q.x), fwidth(q.y));
	vec2 z = floor(q); vec2 f = fract(q);
	float d = mod(z.x + z.y, 4.0);
	bool kette = d < 2.0;                                                   // Strang laeuft senkrecht (liegt oben)
	float lang = kette ? (mod(z.y + z.x, 4.0) + f.y) * 0.5 : (mod(z.x + z.y, 4.0) - 2.0 + f.x) * 0.5;   // 0..1 ueber die Liegelaenge
	float quer = kette ? f.x : f.y;
	float faser = fract(sin(floor(quer * 7.0) * 12.99 + (kette ? z.x : z.y) * 78.23) * 43758.5);
	vec2 n = vec2((quer - 0.5) * 0.55, (lang - 0.5) * 1.1); if (kette) { n = vec2(n.x, n.y); } else { n = n.yx; }
	float rand = smoothstep(0.0, 0.14, quer) * smoothstep(1.0, 0.86, quer);
	float hell = mix(0.35, 1.0, rand) * mix(0.78, 1.12, faser) * (kette ? 1.0 : 0.72);
	float nah = 1.0 - smoothstep(0.35, 1.1, px);
	return vec3(n * nah, mix(0.72, hell, nah));
}
