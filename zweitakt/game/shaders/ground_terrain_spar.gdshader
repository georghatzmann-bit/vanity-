shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back;
// Gelaende nah fuer "niedrig" (0.2.4.1): wie ground_terrain, aber je Belag nur eine Farbprobe, ohne Koernung im Licht und ohne Glanz. Gleiche Parameter, ground.gd tauscht nur den Shader
#include "ground_common.gdshaderinc"
varying vec3 wp; varying vec2 road_uv; varying vec4 road_p; varying vec2 road_q;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; road_uv = UV; road_p = COLOR; road_q = UV2; }
void auf(inout vec3 A, inout float W, vec2 p, vec2 px, vec2 py, int i, float sc, vec3 ziel, float w) {
	float z = layer_mean[i].a * sc; vec4 a = textureGrad(tex_a, vec3(p / z, float(i)), px / z, py / z); float k = w * w * exp2(a.a * 5.0); A += a.rgb / max(layer_mean[i].rgb, vec3(.01)) * ziel * k; W += k;
}
void fragment() {
	vec2 p = wp.xz, px = dFdx(p), py = dFdy(p); float dist = length(VERTEX), far = smoothstep(detail_near, detail_far, dist);
	vec2 mn = texture(nrm_tex, p / WORLD + .5).rg * 2.0 - 1.0; vec3 n = normalize(vec3(mn.x, sqrt(max(.05, 1.0 - dot(mn, mn))), mn.y)); vec3 alb = vec3(0.0);
	if (far < .999) {
		vec4 lowf = texture(crack_tex, p / 73.0), mid = texture(crack_tex, p / 12.0); float mac = lowf.b * .6 + mid.b * .4;
		vec4 c = texture(ctrl_tex, p / WORLD + .5); c /= dot(c, vec4(1.0)) + .001; vec3 tint = tint_at(p); vec3 A = vec3(0.0); float W = 0.0;
		float at = abs(road_uv.y), hw = road_q.x, sumr = road_p.r + road_p.g + road_p.b, edge = (mid.b - .5) * .7 + (lowf.a - .5) * .5;
		float trk = sumr > .01 && at < 40.0 ? smoothstep(hw + .28, hw - .30, at + edge) * min(sumr, 1.0) : 0.0; c *= 1.0 - trk;
		if (c.r > .04) {
			float m = smoothstep(.52, .72, mac + (mid.b - .5) * .3) * .55; vec3 tg = mix(vec3(.046, .082, .020), tint, .52); float bunt = (tg.g - min(tg.r, tg.b)) / max(tg.g, .001); tg = mix(tg, vec3(.050, .082, .023) * clamp(dot(tg, vec3(.3, .6, .1)) / .067, .8, 1.35), (1.0 - smoothstep(.40, .66, bunt)) * .75);
			auf(A, W, p, px, py, 0, 1.9, mix(tg, mix(tg, vec3(.070, .068, .030), .45), m), c.r);
		}
		if (c.g > .04) auf(A, W, p, px, py, 5, 1.6, mix(vec3(.105, .070, .042), tint * .72, .7), c.g);
		if (c.b > .04) auf(A, W, p, px, py, 10, 1.4, mix(vec3(.125, .120, .110), tint * .8, .5) * (.85 + .3 * mid.b), c.b);
		if (c.a > .04) auf(A, W, p, px, py, 3, 1.0, mix(vec3(.082, .056, .034) * (.75 + .5 * mid.b), vec3(.062, .058, .026), smoothstep(.42, .62, mac)), c.a);
		if (trk > .04) {
			float rut = exp(-pow((at - .72) / .26, 2.0)), gr = clamp((road_p.r + road_p.b) / max(sumr, .01), 0.0, 1.0); float gm = smoothstep(.42, .16, at + edge * .5) * (1.0 - step(40.0, hw)) * (1.0 - road_p.b) * mix(.5, .95, 1.0 - gr) * smoothstep(.35, .55, mac + .15) * .6;
			vec3 t = gr > .5 ? mix(vec3(.27, .235, .185), tint, .35) * (1.0 - .18 * rut) : mix(vec3(.105, .078, .050), vec3(.16, .125, .085), mac) * (1.0 - .25 * rut); auf(A, W, p, px, py, gr > .5 ? 7 : 6, gr > .5 ? .9 : 1.5, mix(t, vec3(.060, .088, .026), gm), trk);
		}
		alb = A / max(W, 1e-4) * (.82 + .36 * mac); float kante = (1.0 - smoothstep(.02, .22, road_q.y + (mid.b - .5) * .22)) * (1.0 - c.b) * step(road_q.y, 6.0) * (1.0 - trk); alb = mix(alb, vec3(.060, .050, .032), kante * .6);
	}
	if (far > .001) alb = mix(alb, grade(ortho_raw(p)), far);
	ALBEDO = alb * mix(1.0, .60, wetness * .64); NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = 1.0;
}
