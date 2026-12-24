shader_type canvas_item;
// Milchglas-Tafel: unscharfes Bild dahinter, Toenung, heller Rand oben, runde Ecken. Bausteine.glas() setzt "groesse".
uniform sampler2D bild : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 ton : source_color = vec4(.052, .060, .074, .74);
uniform vec4 rand : source_color = vec4(1., 1., 1., .11);
uniform vec2 groesse = vec2(400., 300.);
uniform float radius = 10.;
uniform float weich = 3.4;
varying vec2 p;
float kasten(vec2 q, vec2 h, float r) { vec2 d = abs(q) - h + r; return length(max(d, 0.)) + min(max(d.x, d.y), 0.) - r; }
void vertex() { p = (UV - .5) * groesse; }
void fragment() {
	float d = kasten(p, groesse * .5, radius), px = max(fwidth(p.x), 1e-4);
	vec2 s = SCREEN_PIXEL_SIZE * exp2(weich) * .95; vec3 c = textureLod(bild, SCREEN_UV, weich).rgb * .2;
	for (int i = 0; i < 8; i++) { float w = float(i) * 2.399963, r = sqrt(float(i) + .6) * .62; c += textureLod(bild, SCREEN_UV + vec2(cos(w), sin(w)) * r * s, weich).rgb * .1; }
	c = mix(vec3(dot(c, vec3(.3, .59, .11))), c, 1.25); c = c / (1. + max(max(c.r, c.g), c.b) * .35);
	c = mix(c, ton.rgb, ton.a); float oben = 1. - (p.y / groesse.y + .5); c += .020 * oben * oben;
	c += (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - .5) / 200.;
	float k = smoothstep(px * 1.6, px * .4, abs(d + px * .8)); c = mix(c, rand.rgb, k * rand.a * (.55 + .9 * oben));
	COLOR = vec4(c, clamp(.5 - d / px, 0., 1.) * COLOR.a);
}
