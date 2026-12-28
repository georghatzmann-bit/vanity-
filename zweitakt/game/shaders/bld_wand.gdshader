shader_type spatial;
// Waende, Fachwerk, Rinnen, Bretter - ein Material fuer alles Feste ausser Dachhaut und Einbauteilen.
// UV = Meter in der Wand, UV2 = (Hoehe ueber Gelaende, Abstand unter Traufe), COLOR = Farbton + Schicht, CUSTOM0 = (AO, Hausseed, Drehung, Metall)
// Schicht < 16: CUSTOM0.a = Alterung des Hauses 0..127 (Neubau 0 bis 12, Ortskern bis 127); Bit 7 = Wandstueck unter einer Fensterbank, dann ist r = Stelle quer unter der Bank, b = Tiefe darunter (0..1 auf 1,3 m)
// Aendert sich hier die Bedeutung von COLOR oder CUSTOM0, muss bld_wand_spar (Stufe niedrig) mit
#include "res://shaders/bld_lib.gdshaderinc"
uniform bool fein = true;            // aus auf der Stufe niedrig: ohne Risse, Flicken und das feine Rauschen
varying flat int lay;
varying flat vec4 cu;
varying vec3 wp;
varying flat vec3 tint;
varying flat vec2 alt;              // x = Alterung 0..1, y = 1 unter einer Fensterbank
varying flat float nord;
varying vec2 bank;
void vertex() {
	lay = int(COLOR.a * 255. + .5); cu = CUSTOM0; alt = vec2(0.); bank = CUSTOM0.rb; nord = smoothstep(.1, -.8, NORMAL.z);
	if (lay < 16) { int c = int(CUSTOM0.a * 255. + .5); alt = vec2(float(c & 127) / 127., float(c >> 7)); if (c > 127) { cu.r = 1.; cu.b = 0.; } cu.a = 0.; } tint = s2l(COLOR.rgb);
	vec3 n = NORMAL; vec3 t = abs(n.y) > .97 ? vec3(1, 0, 0) : normalize(vec3(n.z, 0, -n.x)); vec3 b = cross(n, t);
	float a = cu.b * 255. / 254. * PI; TANGENT = t * cos(a) + b * sin(a); BINORMAL = -t * sin(a) + b * cos(a);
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
	if (lay <= 3 || lay == 7 || lay == 10) {
		// Alterung, je Haus verschieden stark: fleckiger Putz, Spritzwasser am Sockel, Fahnen unter Traufe und Fensterbank, Algen nach Norden, Risse und Flickstellen
		float A = alt.x, k = cu.g * 97., fern = smoothstep(18., 45., -VERTEX.z), n1 = vn(vec2(UV.x * 3.1, UV.y * 2.) + k), n2 = fein ? fbm(UV * .8 + k) : vn(UV * .8 + k);
		float sp = smoothstep(.35 + .55 * A, .0, h - .40 * n1);
		float st = vn(vec2(UV.x * .9 + k, UV.y * .16)) * .6 + vn(vec2(UV.x * 4.7, UV.y * .35 + k)) * .4;      // breit und weich, sonst sieht es aus wie eine Tapete
		float fa = smoothstep(.52, .90, st) * exp(-max(e, 0.) * .55) * step(e, 19.);
		float alg = smoothstep(.45, .85, n2) * smoothstep(1. + 3.5 * nord, .1, h) * mix(.25, 1., nord);
		alb *= mix(vec3(1.), mix(vec3(.80, .78, .75), vec3(1.07, 1.05, 1.02), smoothstep(.25, .75, n2 * .6 + big * .4)), A * .75);
		alb *= mix(vec3(1.), vec3(.56, .49, .39), sp * mix(.16, .72, A));
		alb *= mix(vec3(1.), vec3(.52, .50, .46), fa * mix(.04, .75, A));
		alb = mix(alb, alb * vec3(.66, .74, .54), alg * A * .75);
		ro = mix(ro, .97, .3 * sp);
		if (alt.y > .5) {      // das Wasser laeuft an den Enden der Bank ab, dazwischen nur duenne Spuren
			float y = bank.y * 1.3, l = abs(bank.x * 2. - 1.), en = exp(-pow((l - .88) / .055, 2.)), d = vn(vec2(UV.x * 11. + k, UV.y * .6)) * .6 + vn(vec2(UV.x * 31., UV.y * 1.5 + k)) * .4;
			float f = max(en * (.65 + .5 * d), smoothstep(.45, .85, d) * step(l, .9) * .75) * smoothstep(1., .55, bank.y) * exp(-y * mix(3.2, 1.0, h11(floor(k) + cu.g)));
			alb *= mix(vec3(1.), vec3(.46, .43, .39), clamp(f, 0., 1.) * mix(.06, .85, A)); ao *= mix(.45, 1., smoothstep(-.01, .11, y));
		}
		if (fein && fern < 1. && A > .3 && lay <= 1) {      // feine Risse und ausgebesserte Stellen, nur nah zu sehen
			float w = fwidth(UV.x) + .0004; vec2 u = UV + (vec2(vn(UV * 13. + k), vn(UV * 13. - k)) - .5) * .10; float rz = abs(fbm(u * vec2(.9, .5) + k * 1.7) - .5) * .9, ri = (1. - smoothstep(.0007, .0010 + w, rz)) * min(1., .0022 / w) * smoothstep(.62, .80, vn(UV * .45 + k * 2.3));
			vec2 z = UV / vec2(2.7, 2.3) + k, c = fract(z) - .5; float r = h21(floor(z)), g = max(abs(c.x + (r - .5) * .4) - .05 - .16 * fract(r * 7.), abs(c.y + (fract(r * 13.) - .5) * .4) - .04 - .13 * fract(r * 3.)) + .02 * (n1 - .5);
			alb *= 1. - .6 * ri * smoothstep(.35, .9, A) * (1. - fern); alb *= 1. + smoothstep(.006, -.006, g) * step(r, .13 * A) * (r * 60. > 3. ? .10 : -.09) * (1. - fern);
		}
	}
	// weicher Kontaktschatten unter dem Dachueberstand und am Boden
	ao *= mix(.55, 1., smoothstep(.0, .75, e)) * mix(.62, 1., smoothstep(-.02, .45, h));
	// Regen: Sockel und freie Wandstreifen saugen sich voll, unter dem Dachueberstand bleibt es trocken
	float na = wetness * mix(.14 + .36 * smoothstep(.25, .85, vn(vec2(UV.x * 1.1 + cu.g * 21., UV.y * .6)) * .75 + big * .25), 1., smoothstep(1.1, .1, h)) * smoothstep(.2, 1.6, e); alb *= 1. - .32 * na; ro = mix(ro, .45, na * .7);
	ALBEDO = alb; ROUGHNESS = clamp(ro, .05, 1.); METALLIC = me; AO = ao; AO_LIGHT_AFFECT = .25; SPECULAR = .4;
}
