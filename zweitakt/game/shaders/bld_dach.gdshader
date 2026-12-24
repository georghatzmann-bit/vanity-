shader_type spatial;
// Dachhaut: Ziegelprofil (Meter-UV) x echte Farbe aus dem Luftbild (UV2 -> Dachatlas)
#include "res://shaders/bld_lib.gdshaderinc"
varying flat int lay;
varying flat vec4 cu;
varying flat vec3 tint;
void vertex() {
	lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; tint = s2l(COLOR.rgb);
	vec3 n = NORMAL; vec3 t = abs(n.y) > .985 ? vec3(1, 0, 0) : normalize(vec3(n.z, 0, -n.x)); TANGENT = t; BINORMAL = cross(n, t);
}
void fragment() {
	vec2 k = KACHEL[lay]; vec3 q = vec3(UV.x / k.x, -UV.y / k.y, float(lay));
	vec3 o = texture(t_orm, q).rgb; vec3 base = cu.b * 255. > .5 ? texture(dachatlas, UV2).rgb : tint;
	if (lay >= 11 && lay <= 13) base = ziegelton(base);
	vec3 det = texture(t_alb, q).rgb * 2.;
	float g = fbm(UV * .45 + cu.g * 50.), m = smoothstep(.56, .86, fbm(UV * 1.7 + cu.g * 77.)) * smoothstep(9., 0., UV.y);
	vec3 alb = base * det * (.90 + .2 * g);
	if (lay >= 14) {   // Flachdach: Pfuetzenraender, Staub, Moos in den Ecken der Bahnen, Bahnenstoss
		float p1 = fbm(UV * .55 + cu.g * 31.), p2 = fbm(UV * 2.3 + cu.g * 13.), ri = smoothstep(.035, .0, abs(p1 - .52)) * .5 + smoothstep(.02, .0, abs(p1 - .60)) * .35;
		alb *= (.80 + .42 * p2) * (1. - .22 * ri) * mix(.86, 1.08, smoothstep(.40, .62, p1)); alb = mix(alb, alb * vec3(.66, .74, .48), smoothstep(.60, .78, p2) * smoothstep(.45, .65, p1) * .6);
		if (lay == 15) { float fx = abs(fract(UV.x) - .5), fy = abs(fract(UV.y / 7.5 + .37 * floor(UV.x)) - .5) * 7.5, w = fwidth(UV.x); alb *= 1. - .30 * smoothstep(.012 + w, .0, .5 - fx) * min(1., .02 / w + .25) - .25 * smoothstep(.012 + w, .0, fy) * min(1., .02 / w + .2); }
	}
	if (lay >= 11 && lay <= 13) alb = mix(alb, alb * vec3(.62, .68, .50) + vec3(.006, .010, .003), m * .45);
	NORMAL_MAP = vec3(texture(t_nor, q).rg, 1.); NORMAL_MAP_DEPTH = 1.;
	float ro = clamp(o.g + (lay == 6 ? .02 : .0), .1, 1.), na = wetness * (.65 + .35 * g); alb *= 1. - .34 * na; ro = mix(ro, .26, na * .85);
	ALBEDO = alb; ROUGHNESS = ro; AO = o.r; AO_LIGHT_AFFECT = .35; SPECULAR = .42;
}
