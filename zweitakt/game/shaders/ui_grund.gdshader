shader_type canvas_item;
// Ruhige Gelaendekarte aus den echten Hoehen: Schummerung und Hoehenlinien (5 m, alle 25 m kraeftig). Rechteck = ganze Welt 3072 x 4096 m.
uniform sampler2D hoehen : filter_linear, repeat_disable;
uniform vec4 tief : source_color = vec4(.200, .228, .188, 1.);
uniform vec4 hell : source_color = vec4(.300, .332, .278, 1.);
uniform float linien = 1.;
void fragment() {
	vec2 e = vec2(1.) / vec2(1537., 2049.); float m = max(length(vec2(dFdx(UV.x), dFdy(UV.x))) * 3072., .01); float s = max(1., m * .5);
	float y = texture(hoehen, UV).r, l = texture(hoehen, UV - vec2(e.x * s, 0)).r, r = texture(hoehen, UV + vec2(e.x * s, 0)).r, o = texture(hoehen, UV - vec2(0, e.y * s)).r, u = texture(hoehen, UV + vec2(0, e.y * s)).r;
	vec2 g = vec2(r - l, u - o) / (4. * s); vec3 no = normalize(vec3(-g.x * 2.6, 1., -g.y * 2.6)); float licht = dot(no, normalize(vec3(-.55, .75, -.5)));
	vec3 c = mix(tief.rgb, hell.rgb, clamp(licht * 1.25 - .42, 0., 1.)); c *= .86 + .28 * smoothstep(20., 140., y);
	float st = length(g) / 1.; float dp = max(st * m, 1e-4);
	float k5 = abs(fract(y / 5. - .5) - .5) * 5. / dp, k25 = abs(fract(y / 25. - .5) - .5) * 25. / dp; float fein = smoothstep(3.2, 1.2, m);
	c += vec3(.95, .93, .82) * (.030 * smoothstep(1.2, .2, k5) * fein + .060 * smoothstep(1.5, .3, k25)) * linien * smoothstep(.004, .02, st);
	COLOR = vec4(c, COLOR.a);
}
