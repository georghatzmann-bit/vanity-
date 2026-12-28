shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Bordsteine (COLOR.r = 0, UV.x laufende Meter) und Betonwaende/Bruecke (COLOR.r = 1, triplanar)
#include "ground_common.gdshaderinc"
varying vec3 wp; varying vec3 wn;
void vertex() { if (COLOR.r < .5) VERTEX.y += .010;      // Bord 1 cm ueber dem Pflaster, vorher stachen Pflastersteine durch die Oberseite
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec3 n = normalize(wn), w = abs(n); w = pow(w, vec3(4.0)); w /= w.x + w.y + w.z; float len = length(VERTEX); float sc = layer_mean[15].a;
	vec4 a = texture(tex_a, vec3(wp.zy / sc, 15.0)) * w.x + texture(tex_a, vec3(wp.xz / sc, 15.0)) * w.y + texture(tex_a, vec3(wp.xy / sc, 15.0)) * w.z;
	vec4 m = texture(tex_n, vec3(wp.zy / sc, 15.0)) * w.x + texture(tex_n, vec3(wp.xz / sc, 15.0)) * w.y + texture(tex_n, vec3(wp.xy / sc, 15.0)) * w.z;
	vec3 ratio = a.rgb / max(layer_mean[15].rgb, vec3(.01)); vec4 c1 = texture(crack_tex, vec2(wp.x + wp.z, wp.y + wp.x - wp.z) / 12.0); vec3 alb; float ro = m.b, ao = 1.0, sp = .4; vec2 d = m.rg * 2.0 - 1.0; vec3 nn = normalize(n + vec3(d.x, 0.0, -d.y) * .5 * w.y + vec3(0.0, d.y, d.x) * .4 * w.x + vec3(d.x, d.y, 0.0) * .4 * w.z); float pool = 0.0;
	if (COLOR.r < .5) {
		float id = floor(UV.x), f = .5 - abs(fract(UV.x) - .5), pw = fwidth(UV.x); float j = (1.0 - smoothstep(.003, .005 + pw, f)) * min(1.0, .008 / max(pw, .0001)) * (1.0 - smoothstep(25.0, 60.0, len));      // Stossfuge 7 mm: in der Ferne wird sie blass statt breit
		 float h = hash12(vec2(id, floor(wp.x / 40.0)));
		alb = ratio * (COLOR.b > .5 ? mix(vec3(.140, .136, .131), vec3(.215, .206, .196), h) * (.78 + .44 * smoothstep(.3, .7, a.a)) : mix(vec3(.122, .118, .110), vec3(.168, .163, .152), h) * (COLOR.g > .4 && COLOR.g < .6 ? 1.35 : 1.0));   // Granit oder Beton. Beton nach Strassenfotos (Hornung, Edeka): nur rund 1,4-mal so hell wie der Asphalt daneben; Inselborde sind neuer und heller
		 alb *= .9 + .2 * c1.b; float low = 1.0 - smoothstep(.0, .11, UV.y - .008 + (c1.b - .5) * .06); alb = mix(alb, alb * vec3(.62, .58, .52), low * (1.0 - w.y) * .6); alb *= mix(1.2, 1.0, w.y); alb = mix(alb, alb * vec3(.34, .33, .30), j * .9); ao = 1.0 - .35 * j - .15 * low * (1.0 - w.y);      // Vorderseite: Spritzschmutz von unten, Oberseite abgelaufen
		float rub = smoothstep(.72, .85, c1.b) * w.y; alb *= 1.0 - .4 * rub; pool = c1.a * .4;
	} else {
		alb = ratio * vec3(.27, .262, .245); float run = texture(crack_tex, vec2((wp.x + wp.z) / 6.0, wp.y / 40.0)).b; alb *= mix(.72, 1.08, run); alb = mix(alb, vec3(.075, .078, .055), smoothstep(.62, .85, c1.b * .6 + run * .5) * .5 * (1.0 - w.y * .5));
		float pj = 1.0 - smoothstep(.006, .02, abs(fract(wp.y / 1.25) - .5) * 1.25 - .0); alb *= 1.0 - .22 * pj * (1.0 - w.y); if (n.y < -.5) alb *= .8; pool = c1.a * w.y * .5;
	}
	wet(alb, ro, nn, n, sp, .8, pool, wetness * (n.y < -.3 ? .1 : 1.0));
	ALBEDO = alb; NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz); ROUGHNESS = clamp(ro, .05, 1.0); AO = ao; SPECULAR = sp;
}
