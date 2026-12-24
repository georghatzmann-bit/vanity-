shader_type spatial;
// Schwebendes Symbol: normales Licht plus leichtes Eigenleuchten, heller Saum. Eckpunktfarbe = Farbe (sRGB), Alpha = Glanz.
render_mode shadows_disabled, fog_disabled, cull_back;
global uniform float night;
uniform float kraft = 1.0;
uniform float gut = 0.0;
void fragment() {
	vec3 c = pow(clamp(COLOR.rgb, vec3(0.0), vec3(1.0)), vec3(2.2)); c = max(mix(vec3(dot(c, vec3(.3, .59, .11))), c, 1.32), vec3(0.0)); c = mix(c, vec3(.05, .8, .12), gut * .7);
	float saum = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = c; ROUGHNESS = mix(.62, .22, clamp(COLOR.a, 0.0, 1.0)); METALLIC = 0.0; SPECULAR = .5;
	EMISSION = c * mix(.38, .42, night) + vec3(1.0) * saum * mix(.35, .16, night);
	if (kraft < .99) { float b = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(.06711056, .00583715)))); if (b > kraft) discard; }
}
