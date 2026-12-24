shader_type canvas_item;
// Milchglas: verwischter Hintergrund, dunkle Toenung, runde Ecken, feine Lichtkante oben. Groesse kommt je Element als instance uniform.
uniform sampler2D bild : hint_screen_texture, filter_linear_mipmap, repeat_disable;
global uniform float night;
instance uniform vec2 groesse = vec2(400.0, 200.0);
instance uniform vec4 ton = vec4(0.055, 0.063, 0.078, 0.74);
instance uniform float ecke = 10.0;
instance uniform float unschaerfe = 4.0;
instance uniform float kante = 0.10;
float kasten(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r; }
float zufall(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
void fragment() {
	vec2 p = (UV - 0.5) * groesse; float d = kasten(p, groesse * 0.5, ecke); float w = max(fwidth(d), 0.0001);
	float a = 1.0 - smoothstep(-w, 0.0, d);
	vec3 h = ton.rgb;
	if (unschaerfe > 0.05) {
		vec2 s = SCREEN_PIXEL_SIZE * exp2(unschaerfe) * 0.62; float j = zufall(FRAGCOORD.xy) * 6.2831; mat2 m = mat2(vec2(cos(j), sin(j)), vec2(-sin(j), cos(j))); vec3 c = textureLod(bild, SCREEN_UV, unschaerfe).rgb * 2.0;
		for (int i = 0; i < 6; i++) { float t = float(i) * 1.0472; c += textureLod(bild, SCREEN_UV + m * vec2(cos(t), sin(t)) * s, unschaerfe).rgb; }
		c /= 8.0; float l = dot(c, vec3(0.2126, 0.7152, 0.0722)); c = mix(vec3(l), c, 1.25);
		c = c / (1.0 + max(0.0, l - 0.35) * 1.6);                       // helles Tageslicht zaehmen, damit Schrift lesbar bleibt
		h = mix(c, ton.rgb, ton.a);
	}
	float oben = clamp(1.0 - UV.y * groesse.y / 90.0, 0.0, 1.0);
	h += vec3(0.022) * oben;
	float rand = smoothstep(-1.6 - w, -1.0, d) * a; h += vec3(1.0) * rand * kante * mix(0.35, 1.0, clamp(1.0 - UV.y, 0.0, 1.0));
	COLOR = vec4(h, a * (unschaerfe > 0.05 ? 1.0 : mix(ton.a, 1.0, 0.55))) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
