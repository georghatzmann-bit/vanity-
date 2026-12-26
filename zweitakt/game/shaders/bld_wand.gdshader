shader_type spatial;
// Waende, Fachwerk, Rinnen, Bretter - ein Material fuer alles Feste ausser Dachhaut und Einbauteilen.
// UV = Meter in der Wand, UV2 = (Hoehe ueber Gelaende, Abstand unter Traufe), COLOR = Farbton + Schicht, CUSTOM0 = (AO, Hausseed, Drehung, Metall)
#include "res://shaders/bld_lib.gdshaderinc"
varying flat int lay;
varying flat vec4 cu;
varying vec3 wp;
varying flat vec3 tint;
void vertex() {
	lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; tint = s2l(COLOR.rgb);
	vec3 n = NORMAL; vec3 t = abs(n.y) > .97 ? vec3(1, 0, 0) : normalize(vec3(n.z, 0, -n.x)); vec3 b = cross(n, t);
	float a = CUSTOM0.b * 255. / 254. * PI; TANGENT = t * cos(a) + b * sin(a); BINORMAL = -t * sin(a) + b * cos(a);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1)).xyz;
}
void fragment() {
	vec3 alb = tint; float ao = cu.r, ro = .55, me = 0.; vec2 uv = UV;
	float big = fbm(vec2(UV.x * .35 + cu.g * 91., UV.y * .35));
	if (lay < 16) {
		vec2 k = KACHEL[lay]; vec3 q = vec3(uv.x / k.x + cu.g * 7.3, -uv.y / k.y, float(lay));
		vec3 o = texture(t_orm, q).rgb; vec2 nm = texture(t_nor, q).rg; alb *= texture(t_alb, q).rgb * 2.; ao *= o.r; ro = o.g;
		NORMAL_MAP = vec3(nm, 1.); NORMAL_MAP_DEPTH = 1.;
		if (lay == 6 || lay == 9) { me = 0.; ro = mix(ro, .5, .3); }
	} else { ro = .42 + .2 * big; me = cu.a * .55; alb *= .94 + .12 * vn(UV * 9.); }
	float h = UV2.x, e = UV2.y;
	alb *= .95 + .10 * big;
	if (lay <= 1 || lay == 7 || lay == 10) {
		// Spritzwasser am Sockel, Regenfahnen unter der Traufe, Vergrauung
		float sp = smoothstep(.75, .0, h - .35 * vn(vec2(UV.x * 3.1, UV.y * 2.) + cu.g * 40.));
		// Laufspuren: selten, breit und weich, nur dicht unter der Traufe - feine senkrechte Streifen sahen aus wie eine Tapete
		float st = vn(vec2(UV.x * .9 + cu.g * 60., UV.y * .16)) * .7 + vn(vec2(UV.x * 3.1, UV.y * .4 + cu.g * 9.)) * .3;
		float fa = smoothstep(.60, .92, st) * exp(-max(e, 0.) * .7) * step(e, 19.);
		float alg = smoothstep(.55, .9, fbm(UV * .8 + cu.g * 33.)) * smoothstep(3.5, .2, h);
		alb *= mix(vec3(1.), vec3(.60, .53, .43), sp * .55);
		alb *= mix(vec3(1.), vec3(.66, .64, .60), fa * .30);
		alb = mix(alb, alb * vec3(.80, .84, .70), alg * .22);
		ro = mix(ro, .97, .3 * sp);
	}
	// weicher Kontaktschatten unter dem Dachueberstand und am Boden
	ao *= mix(.55, 1., smoothstep(.0, .75, e)) * mix(.62, 1., smoothstep(-.02, .45, h));
	// Regen: Sockel und freie Wandstreifen saugen sich voll, unter dem Dachueberstand bleibt es trocken
	float na = wetness * mix(.12 + .5 * smoothstep(.35, .7, vn(vec2(UV.x * 1.3 + cu.g * 21., UV.y * .3))), 1., smoothstep(1.1, .1, h)) * smoothstep(.2, 1.6, e); alb *= 1. - .32 * na; ro = mix(ro, .45, na * .7);
	ALBEDO = alb; ROUGHNESS = clamp(ro, .05, 1.); METALLIC = me; AO = ao; AO_LIGHT_AFFECT = .25; SPECULAR = .4;
}
