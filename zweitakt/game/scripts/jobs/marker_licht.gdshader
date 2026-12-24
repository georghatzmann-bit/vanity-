shader_type spatial;
// Lichtsaeule der Weltmarken: weicher Verlauf, an Kanten und Boden weich, nachts gedaempft, von Weitem etwas kraeftiger.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;
global uniform float night;
uniform sampler2D tiefe : hint_depth_texture, filter_nearest;
uniform vec3 farbe : source_color = vec3(1.0, .7, .2);
uniform float kraft = 1.0;
uniform float hoehe = 12.0;
uniform float weit = 0.0;
varying float oben;
void vertex() { oben = UV.y; }
void fragment() {
	float h = clamp(1.0 - oben, 0.0, 1.0);                                            // 0 unten, 1 oben
	float rand = abs(dot(normalize(NORMAL), VIEW)); rand = smoothstep(.0, .95, rand); rand *= rand;   // in der Mitte dicht, am Umriss weg = wirkt wie Volumen
	float a = pow(1.0 - h, mix(2.3, 1.15, weit)) * .55 + pow(1.0 - h, 9.0) * .35;
	float s = .5 + .5 * sin(UV.x * 37.7 + sin(TIME * .31 + UV.x * 12.6) * 2.0); s = mix(1.0, .72 + .56 * s * s, .55);
	float welle = exp(-81.0 * (h - fract(TIME * .11)) * (h - fract(TIME * .11))) * .22 * (1.0 - h);
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(tiefe, SCREEN_UV).r, 1.0);
	float weich = smoothstep(0.0, .9 + weit * 4.0, -p.z / p.w + VERTEX.z);
	float nah = smoothstep(2.0, 9.0, -VERTEX.z);
	ALBEDO = mix(farbe, vec3(1.0), pow(1.0 - h, 14.0) * .45) * mix(1.25, .75, night);
	ALPHA = clamp((a * s + welle) * rand * weich * nah * kraft * mix(1.55, .55, night) * (1.0 + weit * 1.1), 0.0, .85);
}
