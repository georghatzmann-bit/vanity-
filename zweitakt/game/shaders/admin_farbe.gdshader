shader_type canvas_item;
// Farbfilter aus dem Admin-Panel: 0 Schwarzweiss, 1 alter Film, 2 Nachtsicht, 3 knallbunt, 4 grosse Pixel
uniform sampler2D bild : hint_screen_texture, repeat_disable, filter_linear; uniform int art = 0; uniform float stark = 0.0; uniform float jetzt = 0.0;
float rausch(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 u = SCREEN_UV; vec3 roh = textureLod(bild, u, 0.0).rgb; vec2 g = 1.0 / SCREEN_PIXEL_SIZE; if (art == 4) { vec2 z = g / max(2.0, g.y / 200.0); u = (floor(u * z) + .5) / z; }
	vec3 c = textureLod(bild, u, 0.0).rgb; float l = dot(c, vec3(.299, .587, .114)); float rand = smoothstep(.95, .35, distance(SCREEN_UV, vec2(.5)));
	if (art == 0) c = vec3(smoothstep(.02, .92, l));
	else if (art == 1) c = vec3(l * 1.08, l * .90, l * .66) * (.72 + .28 * rand) + (rausch(floor(SCREEN_UV * g * .5) + floor(jetzt * 12.0)) - .5) * .07;
	else if (art == 2) c = vec3(.10, 1.0, .28) * (pow(l, .55) * 1.05 + (rausch(floor(SCREEN_UV * g * .5) + floor(jetzt * 15.0)) - .5) * .10) * (.35 + .65 * rand);
	else if (art == 3) c = clamp(mix(vec3(l), c, 2.3), 0.0, 1.0);
	else c = floor(c * 7.0 + .5) / 7.0;
	COLOR = vec4(mix(roh, c, stark), 1.0);
}
