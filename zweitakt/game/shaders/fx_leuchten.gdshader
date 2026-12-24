shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Blendung einer Lampe in der Linse: Kern, weicher Hof, feine Strahlen. Prueft die Tiefe an 9 Punkten -> verschwindet weich hinter Kanten
uniform sampler2D tiefe : hint_depth_texture, repeat_disable, filter_nearest; uniform vec3 farbe = vec3(1.0, .93, .8); uniform float staerke = 0.0; uniform float groesse = .55; uniform float gerichtet = 1.0; uniform float strahlen = 1.0;
varying float an;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz, to = CAMERA_POSITION_WORLD - o; float d = length(to); to /= d; float f = mix(1.0, pow(max(dot(-normalize(MODEL_MATRIX[2].xyz), to), 0.0), 5.0), gerichtet); vec4 c = PROJECTION_MATRIX * VIEW_MATRIX * vec4(o + to * .08, 1.0); float s = 0.0; vec2 uv = c.xy / c.w * .5 + .5;
	for (int i = 0; i < 9; i++) { vec2 k = uv + (vec2(float(i % 3), float(i / 3)) - 1.0) * vec2(.0035, .006); s += step(textureLod(tiefe, k, 0.0).r, c.z / c.w); } an = staerke * f * s / 9.0 * step(0.0, c.w) / (1.0 + d * d * .0016) * smoothstep(.2, 1.2, d);
	vec3 v = (VIEW_MATRIX * vec4(o, 1.0)).xyz; MODELVIEW_MATRIX = mat4(1.0); VERTEX = v + vec3(VERTEX.xy * groesse * (1.0 + d * .055), 0.0); if (an < .002) VERTEX = vec3(0.0, 0.0, 10.0);
}
void fragment() { vec2 u = (UV - .5) * 2.0; float r = length(u); float a = atan(u.y, u.x); float g = exp(-r * r * 90.0) * 2.4 + exp(-r * 7.0) * .30 + exp(-r * 3.0) * .035; g += strahlen * exp(-r * 4.5) * .10 * pow(.5 + .5 * sin(a * 7.0 + 1.0) * sin(a * 11.0 + .4), 3.0); ALBEDO = farbe * g * an * smoothstep(1.0, .75, r); }
