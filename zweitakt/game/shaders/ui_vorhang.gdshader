shader_type canvas_item;
// Ganzer Bildschirm hinter Menues: a = 0..1 blendet Unschaerfe und Dunkelheit ein. seite = Verlauf von links (Hauptmenue), voll = gleichmaessig (Pause, Einstellungen).
uniform sampler2D bild : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float a = 0.;
uniform float voll = 0.;
uniform vec4 ton : source_color = vec4(.030, .035, .046, 1.);
void fragment() {
	float seite = 1. - smoothstep(.10, .62, UV.x); float w = mix(seite * .0, 1., voll) * a; float l = w * 3.8;
	vec2 s = SCREEN_PIXEL_SIZE * exp2(l) * .95; vec3 c = textureLod(bild, SCREEN_UV, l).rgb;
	if (l > .05) { c *= .2; for (int i = 0; i < 8; i++) { float v = float(i) * 2.399963, r = sqrt(float(i) + .6) * .62; c += textureLod(bild, SCREEN_UV + vec2(cos(v), sin(v)) * r * s, l).rgb * .1; } }
	float oben = smoothstep(.35, 0., UV.y) * .35, unten = smoothstep(.72, 1., UV.y) * .55;
	float d = mix(clamp(seite * .90 + max(oben, unten), 0., .93), .80 + .10 * abs(UV.x - .5), voll);
	c = mix(c, ton.rgb, d * a); c += (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - .5) / 220.;
	COLOR = vec4(c, 1.);
}
