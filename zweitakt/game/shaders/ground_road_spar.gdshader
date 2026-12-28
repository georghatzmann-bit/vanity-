shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;
// Asphalt fuer "niedrig" (0.2.4.1): wie ground_road, aber nur eine Belagschicht; Flicken, Netzrisse, Bitumennaehte und Leitungsgraeben fehlen. Koernung vor dem Vorderrad, Fahrspuren, Risse, Granitrinne und Naesse bleiben.
// Gleiche Parameter und Eckdaten wie ground_road, ground.gd tauscht nur den Shader
#include "ground_common.gdshaderinc"
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec2 p = wp.xz, px = dFdx(p), py = dFdy(p); float fw = max(length(px), length(py)) * .7, len = length(VERTEX), far = smoothstep(detail_near * 2.2, detail_far * 1.45, len), nearf = 1.0 - smoothstep(35.0, 95.0, len);
	float s = UV.x, t = UV.y, de = UV2.x, hw = UV2.y, age = COLOR.r, jf = COLOR.g, typ = COLOR.b, town = COLOR.a; vec3 bn = normalize(wn), tint = tint_at(p);
	float hwy = step(.2, typ) * step(typ, .5), car = step(typ, .5), geh = step(.85, typ) * step(typ, .95), rot = smoothstep(.10, .14, typ) * step(typ, .2), gran = smoothstep(.03, .06, typ) * step(typ, .2), lane = (1.0 - jf) * step(typ, .75), ruhig = 1.0 - rot * .85;
	vec4 c1 = texture(crack_tex, p / 12.0), lo = texture(crack_tex, p / 67.0); float sp = .42;
	float old = clamp(.24 + age * .60 + (lo.b - .5) * .7 - smoothstep(2.6, 3.8, hw) * .14 * car, 0.0, 1.0); old = mix(old, .35, hwy);
	float lum = clamp(dot(tint, vec3(.3, .6, .1)) * .60, .055, .15); vec3 tgt = mix(vec3(.072, .070, .069), vec3(.121, .117, .112), old); tgt = mix(tgt, mix(vec3(.176, .168, .156), vec3(.140, .133, .124), age), geh); tgt = mix(tgt, vec3(.096, .075, .069), rot) * mix(1.0, lum / .095, .40);
	vec3 alb = tgt; vec2 dn = vec2(0.0); float ro = .92, hh = .5;
	if (far < .98) { int i = old < .5 ? 9 : 10; Lay a = lay_g(p, i, (old < .5 ? .70 : .78) * mix(1.0, .62, geh), px, py); alb = max(mix(tgt, recolor(a, i, tgt), 1.0 + .20 * nearf), tgt * .25); dn = a.n; ro = a.r; hh = a.h; }
	alb *= mix(1.0, .84 + .32 * (lo.b * .5 + c1.b * .5), ruhig);
	float lc = hwy > .5 ? abs(fract((hw - 1.0 - t) / 3.6) - .5) * 3.6 : abs(abs(t) - hw * .5); if (hw < 2.45) lc = abs(t);
	float wh = exp(-pow((lc - .74) / .30, 2.0)) * lane, oil = exp(-pow(lc / .34, 2.0)) * lane; alb *= 1.0 - .13 * wh * (.6 + .8 * c1.b) - .10 * oil; ro = mix(ro, ro * .80, wh * .8); dn *= 1.0 - .38 * wh;
	float cr = smoothstep(.55, .72, lo.a * .7 + lo.b * .3 + (old - .6) * .30) * ruhig * c1.r * smoothstep(.25, .8, old + .15) * (1.0 - hwy * .9); alb = mix(alb, alb * .46, cr); hh -= cr * .5;
	float st = smoothstep(.78, .92, c1.b) * step(typ, .85) * ruhig; alb = mix(alb, alb * .62, st * .8); ro = mix(ro, ro * .75, st);
	float gb = mix(.42, .62, rot), gut = gran * (1.0 - smoothstep(.02, .3, jf)) * (1.0 - smoothstep(gb, gb + .012 + fw, de));
	if (gut > .01) { float z = layer_mean[14].a * .46; vec4 k = textureGrad(tex_a, vec3(p / z, 14.0), px / z, py / z); vec3 gc = k.ggg / max(layer_mean[14].g, .01) * .212 * (1.0 - .45 * (1.0 - smoothstep(.16, .40, k.a))); alb = mix(alb, gc, gut); }
	float bk = geh * (1.0 - smoothstep(.075, .08 + fw, town * 2.0)); alb = mix(alb, vec3(.215, .208, .195) * (.75 + .5 * c1.b), bk);
	float rand_ = geh > .5 ? min(town * 2.0, de + .12) : de, dirt = (1.0 - smoothstep(.0, mix(.34, .13, geh), rand_ + (c1.b - .5) * mix(.5, .16, geh))) * (1.0 - hwy * .5) * step(typ, .95); alb = mix(alb, vec3(.078, .069, .055) * (.7 + .6 * hh), dirt * mix(.5, .20, geh));
	float ob = (1.0 - town) * step(typ, .82) * (1.0 - smoothstep(.01, .13, de + (c1.b - .42) * .40)); ob = max(ob, step(.96, typ) * (1.0 - smoothstep(.02, .16, de + (c1.b - .42) * .3))); alb = mix(alb, mix(vec3(.070, .062, .040), tint * .5, .35), smoothstep(.3, .7, ob));
	if (far > .001) alb = mix(alb, mix(grade(ortho_raw(p)), alb, .45), far);
	vec3 n = world_n(bn, dn * mix(1.0, .25, smoothstep(20.0, 120.0, len)) * .95);
	if (wetness > .01) { float pool = c1.a * .50 + lo.a * .50 + (1.0 - smoothstep(.1, 1.3, de)) * .20 * step(typ, .5) + wh * .07 + cr * .1 - hh * .10; wet(alb, ro, n, bn, sp, 1.0, pool, wetness); }
	ALBEDO = alb; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = clamp(ro, .035, 1.0); SPECULAR = sp;
}
