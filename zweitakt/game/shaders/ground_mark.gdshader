shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx, shadows_disabled;
// Markierungen/Schachtdeckel als Abziehbild knapp ueber der Fahrbahn. UV2.x Art (0 Farbe, 1 Kanaldeckel, 2 Ablauf, 3 Schieber, 4 "30"), UV2.y Breite, COLOR.r Abnutzung
#include "ground_common.gdshaderinc"
uniform sampler2D atlas_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 wp; varying vec3 wn; varying vec3 wt;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0); v.xyz *= 1.0 - clamp(.012 / max(-v.z, .3), 0.0, .004) - .0009; POSITION = PROJECTION_MATRIX * v; }
void fragment() {
	int ty = int(UV2.x + .5); vec2 p = wp.xz; vec4 c1 = texture(crack_tex, p / 12.0), c2 = texture(crack_tex, p / 3.1 + .3); float len = length(VERTEX); vec3 n = normalize(wn); float al, ro = .55, sp = .45, me = 0.0; vec3 alb;
	Lay g = lay_st(p, 9, 1.0);
	if (ty == 0 || ty == 4) {
		// COLOR.r Abnutzung, dazu stellenweise ganz abgefahren
		float wear = COLOR.r + (COLOR.g - .5) * .3 + smoothstep(.42, .75, c1.b) * .34; float e = 1.0;
		if (ty == 0) { float fw = fwidth(UV.y) + .001; e = 1.0 - smoothstep(-fw, fw * .5, abs(UV.y) - UV2.y * .5 + .006 + (c2.b - .5) * .012); }
		else e = texture(atlas_a, UV * .5 + .5).a;
		float grain = smoothstep(wear * .95 - .22, wear * .95 + .12, g.h * .55 + c2.b * .45); grain = mix(grain, 1.0 - wear * .62, smoothstep(12.0, 50.0, len));
		float cr = max(c1.r, texture(crack_tex, vec2(p.y, -p.x) / 19.7 + .37).r); al = e * mix(.10, .93, grain) * (1.0 - cr * .8); alb = vec3(.56, .555, .525) * (.66 + .42 * c2.b) * (.82 + .36 * g.h) * (1.0 - .18 * smoothstep(.5, .8, c1.b)); n = world_n(n, g.n * .45); ro = .62;
	} else {
		vec2 o = ty == 1 ? vec2(0.0) : ty == 2 ? vec2(.5, 0.0) : vec2(0.0, .5); float ein = ty == 1 ? 1.21 : 1.0; vec2 mu = UV - .5; vec2 u = clamp(mu * ein + .5, .004, .996) * .5 + o; vec4 A = textureGrad(atlas_a, u, dFdx(UV) * .5 * ein, dFdy(UV) * .5 * ein), N = textureGrad(atlas_n, u, dFdx(UV) * .5 * ein, dFdy(UV) * .5 * ein);
		vec3 tx = dFdx(wp) * dFdy(UV.y) - dFdy(wp) * dFdx(UV.y); vec3 ty_ = dFdy(wp) * dFdx(UV.x) - dFdx(wp) * dFdy(UV.x); float inv = sign(dFdx(UV.x) * dFdy(UV.y) - dFdy(UV.x) * dFdx(UV.y)); tx = normalize(tx * inv + 1e-6); ty_ = normalize(ty_ * inv + 1e-6); vec2 d = N.rg * 2.0 - 1.0; n = normalize(n + tx * d.x - ty_ * d.y);
		alb = A.rgb * (.8 + .5 * c1.b); al = A.a; ro = N.b; me = N.a * .8;
		if (ty == 1) {      // Deckel sitzt im Asphalt: Rahmen im Schatten der Kante, Bitumenfuge, neu angegossener dunkler Asphalt als Kragen
			float r = length(mu) * UV2.y, ra = .470 / ein * UV2.y, pw = max(fwidth(r), .002), kr = smoothstep(ra - pw, ra + pw, r); vec3 kc = vec3(.046, .045, .045) * (.55 + .9 * g.h);
			alb *= mix(1.0, mix(.62, .40, smoothstep(.35, .65, c2.b)), smoothstep(.06, .20, alb.g)); alb *= mix(.40, 1.0, smoothstep(.0, .030, ra - r)); kc = mix(vec3(.018), kc, smoothstep(.010, .018 + pw, r - ra)); alb = mix(alb, kc, kr); me *= 1.0 - kr; ro = mix(ro, mix(.42, .88, smoothstep(.010, .018, r - ra)), kr); n = normalize(mix(n, world_n(normalize(wn), g.n * .8), kr));
			al = mix(al, .92 * (1.0 - smoothstep(.485, .5, length(mu) + (c2.b - .5) * .03)), kr); }
		else if (ty == 2) { float k = .5 - max(abs(mu.x), abs(mu.y)); alb *= mix(.35, 1.0, smoothstep(.0, .06, k)); }
	}
	float w = wetness; float pud = smoothstep(.60, .66, c1.a * .50 + texture(crack_tex, p / 31.0).a * .50 + w * .08) * smoothstep(.2, .6, w); alb *= mix(1.0, .7, w); ro = mix(ro, ro * .5, w); al *= 1.0 - pud * .45; ro = mix(ro, .05, pud); n = normalize(mix(n, normalize(wn), pud));
	al *= 1.0 - smoothstep(260.0, 330.0, len); ALBEDO = alb; ALPHA = clamp(al, 0.0, 1.0); NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = ro; METALLIC = me; SPECULAR = sp;
}
