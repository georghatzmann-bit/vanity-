shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Lichttor: UV2.x = Bauteil (0 Pfosten, 1 Bogen, 2 Bodenlinie, 3 Winkel in der Mitte), UV.x quer, UV.y laengs/hoch
uniform vec3 farbe : source_color = vec3(1.0, 0.69, 0.13);
uniform float kraft : hint_range(0.0, 2.0) = 1.0;
uniform float durch : hint_range(0.0, 1.0) = 0.0;      // Blitz beim Durchfahren
uniform float ziel = 0.0;                              // 1 = Zieltor mit Karomuster
global uniform float night;
varying float art;
void vertex() { art = UV2.x; VERTEX += NORMAL * durch * 0.25; }
void fragment() {
	float a = 0.0; vec3 c = farbe; float t = TIME;
	float rand = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);          // nie negativ: pow() gaebe sonst NaN und einen Lichtfleck
	if (art < 0.5) {                                   // Pfosten: heller Kern, weicher Rand, nach oben auslaufend, langsam steigende Wellen
		float kern = smoothstep(0.45, 0.8, rand); float hof = pow(rand, 1.6) * 0.38;
		float welle = 0.80 + 0.20 * sin(UV.y * 17.0 - t * 5.0);
		a = (kern + hof) * mix(1.0, 0.72, clamp(UV.y, 0.0, 1.0)) * welle; c = mix(farbe, vec3(1.0), kern * mix(0.12, 0.5, night));
	} else if (art < 1.5) {                            // Bogen: duenne Linie, Lichtpunkt laeuft von beiden Seiten zur Mitte
		float kern = smoothstep(0.1, 0.6, rand); float m = abs(UV.y * 2.0 - 1.0); float lauf = fract(t * 0.55);
		float pu = (1.0 - m - lauf * 1.15) * 9.0; float punkt = exp(-pu * pu);
		a = kern * (0.78 + punkt * 0.4); c = mix(farbe, vec3(1.0), punkt * 0.6);
		if (ziel > 0.5) { vec2 k = floor(vec2(UV.y * 26.0, UV.x * 3.0)); float s = mod(k.x + k.y, 2.0); a = mix(0.10, 0.95, s) * smoothstep(0.0, 0.03, rand); c = mix(farbe * 0.5, vec3(1.0), s); }
	} else if (art < 2.5) {                            // Linie auf der Strasse
		float s = smoothstep(0.0, 0.25, rand); float lang = smoothstep(0.0, 0.06, UV.y) * smoothstep(0.0, 0.06, 1.0 - UV.y);
		float str = ziel > 0.5 ? mix(0.12, 0.9, mod(floor(UV.y * 22.0) + floor(UV.x * 2.0), 2.0)) : 0.55 + 0.25 * sin(UV.y * 60.0 - t * 4.0);
		a = s * lang * str * 0.85;
	} else {                                           // Winkel: drei Pfeile laufen in Fahrtrichtung
		float w = fract(UV.y * 3.0 - t * 1.2); a = smoothstep(0.0, 0.2, rand) * (0.12 + 0.55 * smoothstep(0.35, 1.0, w)) * 1.25;
	}
	float d = length(VERTEX); float nah = smoothstep(1.2, 6.0, d);
	c = mix(c, vec3(0.45, 1.0, 0.62), durch);
	ALBEDO = c * mix(1.45, 0.95, night) * (1.0 + durch * 2.0);      // am Tag kraeftig gegen den hellen Himmel, nachts gedaempft
	ALPHA = clamp(a * kraft * nah * (1.0 + durch) * mix(1.0, 0.0, smoothstep(0.55, 1.0, durch)), 0.0, 0.94);
}
