shader_type spatial;
// Dachhaut: Ziegelprofil (Meter-UV) x echte Farbe aus dem Luftbild (UV2 -> Dachatlas)
#include "res://shaders/bld_lib.gdshaderinc"
uniform bool fein = true;            // aus auf der Stufe niedrig
varying flat int lay;
varying flat vec4 cu;
varying flat vec3 tint;
varying flat float nord;             // 1 = Dachflaeche schaut nach Norden: dort bleibt es feucht, dort waechst das Moos
// Ziegelbreite und Reihenhoehe wie in tools/bake_buildings_tex.py
const vec2 ZIEGEL[3] = vec2[3](vec2(.30, .34), vec2(.18, .165), vec2(.30, .34));
void vertex() {
	nord = smoothstep(.25, -.45, NORMAL.z);
	lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; tint = s2l(COLOR.rgb);
	vec3 n = NORMAL; vec3 t = abs(n.y) > .985 ? vec3(1, 0, 0) : normalize(vec3(n.z, 0, -n.x)); TANGENT = t; BINORMAL = cross(n, t);
}
void fragment() {
	vec2 k = KACHEL[lay]; vec3 q = vec3(UV.x / k.x, -UV.y / k.y, float(lay));
	vec3 o = texture(t_orm, q).rgb; vec3 base = cu.b * 255. > .5 ? texture(dachatlas, UV2).rgb : tint;
	if (lay >= 11 && lay <= 13) base = ziegelton(base);
	vec3 det = texture(t_alb, q).rgb * 2.;
	float g = fbm(UV * .45 + cu.g * 50.);
	vec3 alb = base * det * (.90 + .2 * g);
	if (lay >= 14) {   // Flachdach: Pfuetzenraender, Staub, Moos in den Ecken der Bahnen, Bahnenstoss
		float p1 = fbm(UV * .55 + cu.g * 31.), p2 = fbm(UV * 2.3 + cu.g * 13.), ri = smoothstep(.035, .0, abs(p1 - .52)) * .5 + smoothstep(.02, .0, abs(p1 - .60)) * .35;
		alb *= (.80 + .42 * p2) * (1. - .22 * ri) * mix(.86, 1.08, smoothstep(.40, .62, p1)); alb = mix(alb, alb * vec3(.66, .74, .48), smoothstep(.60, .78, p2) * smoothstep(.45, .65, p1) * .6);
		if (lay == 15) { float fx = abs(fract(UV.x) - .5), fy = abs(fract(UV.y / 7.5 + .37 * floor(UV.x)) - .5) * 7.5, w = fwidth(UV.x); alb *= 1. - .30 * smoothstep(.012 + w, .0, .5 - fx) * min(1., .02 / w + .25) - .25 * smoothstep(.012 + w, .0, fy) * min(1., .02 / w + .2); }
	}
	float moos = 0.;
	if (lay >= 11 && lay <= 13) {      // jeder Ziegel hat seinen eigenen Ton, einzelne sind ausgetauscht (heller) oder dunkel gebrannt; Moos sitzt in den Reihenfugen, vor allem nach Norden und unten an der Traufe
		vec2 z = UV / ZIEGEL[lay - 11]; float re = floor(z.y); if (lay == 12) z.x += .5 * mod(re, 2.); vec2 id = vec2(floor(z.x), re) + cu.g * 311.; float r = h21(id), r2 = h21(id + 17.3), w = fwidth(z.y) + fwidth(z.x), nah = 1. - smoothstep(.35, 1.1, w);
		float al = .55 + .45 * h11(cu.g * 53.); alb *= 1. + ((r - .5) * .52 - .34 * step(r2, .05) + .26 * step(.98, r2)) * al * nah; alb *= 1. - .22 * al * nah * smoothstep(.30, .0, fract(z.y));      // unten an jeder Reihe sammelt sich Schmutz
		 alb = mix(alb, alb * vec3(1.05, .97, .90), (r2 - .5) * .5 * nah);
		float fl = fein ? fbm(UV * 1.1 + cu.g * 77.) : vn(UV * 1.1 + cu.g * 77.), fu = 1. - smoothstep(.0, .42, fract(z.y)), st = mix(.10, 1., nord) * al;
		moos = smoothstep(.57 - .24 * st, .76, fl + .22 * fu * nah + .10 * smoothstep(1.6, 0., UV.y) + .10 * (vn(UV * 19.) - .5)) * st;
		alb = mix(alb, mix(alb * vec3(.55, .62, .42), vec3(.055, .070, .028), .45 + .35 * fu * nah), moos * .80); alb = mix(alb, alb * vec3(.80, .82, .80), smoothstep(.40, .75, g) * nord * .45);
	}
	NORMAL_MAP = vec3(texture(t_nor, q).rg, 1.); NORMAL_MAP_DEPTH = 1.;
	float ro = clamp(o.g + (lay == 6 ? .02 : .0), .1, 1.), na = wetness * (.65 + .35 * g); alb *= 1. - .34 * na; ro = mix(ro, .26, na * .85);
	ro = mix(ro, .95, moos * .8); ALBEDO = alb; ROUGHNESS = ro; AO = o.r; AO_LIGHT_AFFECT = .35; SPECULAR = .42;
}
