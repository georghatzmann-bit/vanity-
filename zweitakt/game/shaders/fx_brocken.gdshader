shader_type spatial;
render_mode diffuse_burley, cull_disabled;
// Erdklumpen, Steine, Grashalme, Scherben: kleine echte Netze
uniform int art = 0;               // 0 Klumpen, 1 Halm, 2 Scherbe
global uniform float wetness;
varying vec3 lp; varying float zf;
float h13(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
void vertex() { lp = VERTEX; zf = INSTANCE_CUSTOM.y; if (art == 0) VERTEX *= vec3(1.0, .55 + .5 * fract(zf * 7.7), .7 + .5 * fract(zf * 3.3)); if (art == 1) VERTEX.x += VERTEX.y * VERTEX.y * (fract(zf * 5.1) - .5) * 1.6; }
void fragment() {
	float n = h13(floor(lp * 9.0) + zf * 31.0); vec3 c = COLOR.rgb * (.7 + .6 * fract(zf * 11.3)); if (art == 0) { ALBEDO = c * (.75 + .5 * n); ROUGHNESS = mix(.95, .6, wetness); SPECULAR = .3; }
	else if (art == 1) { ALBEDO = c * mix(.7, 1.15, lp.y + .5); BACKLIGHT = c * .8; ROUGHNESS = .7; SPECULAR = .2; NORMAL = FRONT_FACING ? NORMAL : -NORMAL; } else { ALBEDO = c * .2; METALLIC = .1; SPECULAR = .9; ROUGHNESS = .04; }
}
