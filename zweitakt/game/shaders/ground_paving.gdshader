shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Pflaster: Gehweg (Betonstein), Altstadt (Granit/Porphyr mit Parallaxe), Parkplaetze, Einfahrten. COLOR: r Art, b Verlegerichtung
#include "ground_common.gdshaderinc"
uniform bool parallax = true;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec2 p = wp.xz; float len = length(VERTEX); float far = smoothstep(detail_near * 2.0, detail_far * 1.45, len); vec3 bn = normalize(wn); vec3 tint = tint_at(p);
	int ty = int(COLOR.r * 4.0 + .5); float an = floor(COLOR.b * 16.0 + .5) / 16.0 * PI; float ca = cos(an), sa = sin(an); mat2 rot = mat2(vec2(ca, -sa), vec2(sa, ca));   // Welt -> Verlegung
	int L = ty == 1 ? 14 : ty == 0 ? 12 : ty == 2 ? 12 : ty == 3 ? 14 : 13; float sc = ty == 1 ? 1.0 : ty == 3 ? .62 : ty == 2 ? .62 : ty == 4 ? .7 : .62;
	float size = layer_mean[L].a * sc; vec2 uv = (rot * p) / size; vec2 dx = dFdx(uv), dy = dFdy(uv); float deep = ty == 1 || ty == 3 ? .055 : .014; float shade = 1.0;
	if (parallax && len < 22.0) {
		vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); vec2 vt = rot * vw.xz; float amt = (1.0 - smoothstep(12.0, 22.0, len)); vec2 st = -vt / max(vw.y, .22) * deep * amt / size; float n = ty == 1 || ty == 3 ? 14.0 : 7.0; float h = 1.0, stp = 1.0 / n; vec2 u = uv; float tx = textureGrad(tex_a, vec3(u, float(L)), dx, dy).a, ptx = tx, ph = h;
		for (int i = 0; i < 14; i++) { if (tx >= h || float(i) >= n) break; ph = h; ptx = tx; h -= stp; u = uv + st * (1.0 - h); tx = textureGrad(tex_a, vec3(u, float(L)), dx, dy).a; }
		float a0 = tx - h, b0 = ph - ptx; u = mix(u, uv + st * (1.0 - ph), clamp(a0 / max(a0 + b0, 1e-4), 0.0, 1.0)); uv = u;
	}
	vec4 A = textureGrad(tex_a, vec3(uv, float(L)), dx, dy), N = textureGrad(tex_n, vec3(uv, float(L)), dx, dy); vec4 c1 = texture(crack_tex, p / 12.0), lo = texture(crack_tex, p / 57.0);
	vec3 ratio = A.rgb / max(layer_mean[L].rgb, vec3(.01)); float joint = 1.0 - smoothstep(.18, .42, A.a);
	vec3 tg = ty == 0 ? vec3(.195, .190, .180) : ty == 1 ? vec3(.205, .170, .150) : ty == 2 ? vec3(.165, .160, .152) : ty == 3 ? vec3(.20, .195, .185) : mix(vec3(.20, .185, .165), vec3(.22, .13, .10), step(.62, hash12(floor(p / 23.0))));
	float lum = dot(tint, vec3(.3, .6, .1)); tg *= mix(1.0, clamp(lum / .17, .7, 1.35), .45);
	vec3 alb = ratio * tg; if (ty == 1) alb = mix(alb, ratio.ggg * tg, .35);
	vec2 cell = floor(uv * (ty == 0 ? 10.0 : 8.0)); alb *= .88 + .24 * lo.b; float ro = N.b, ao = N.a, sp = .38; vec2 dn = N.rg * 2.0 - 1.0; dn = transpose(rot) * vec2(dn.x, -dn.y); dn.y = -dn.y;
	// Fugen: Moos/Unkraut, Schmutz am Rand
	float moss = joint * smoothstep(.45, .7, lo.b * .7 + c1.b * .4) * (ty == 1 ? .5 : .75); alb = mix(alb, vec3(.045, .058, .020), moss * .75); alb *= 1.0 - joint * .35;
	float dirt = (1.0 - smoothstep(.02, .5, UV.y + (c1.b - .5) * .6)) * .55 + smoothstep(.6, .85, c1.b) * .25; alb = mix(alb, alb * vec3(.62, .57, .50), dirt); float st = smoothstep(.8, .92, c1.b); alb *= 1.0 - .35 * st;
	vec3 o = far > .001 ? grade(ortho_raw(p)) : alb; alb = mix(alb, mix(o, alb, .35), far);
	vec3 n = world_n(bn, dn * mix(1.25, .3, smoothstep(15.0, 90.0, len)));
	float pool = c1.a * .6 + (1.0 - A.a) * .22 + lo.a * .18; wet(alb, ro, n, bn, sp, .9, pool, wetness);
	ALBEDO = alb; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); ROUGHNESS = clamp(ro, .035, 1.0); AO = ao; AO_LIGHT_AFFECT = .45; SPECULAR = sp;
}
