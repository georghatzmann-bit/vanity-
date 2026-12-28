// BODEN: gemeinsame Bausteine (Luftbild, Farbton, Detailschichten, Naesse)
// Luftbild-Array:  ebene = floor((z+2048)/512)*6 + floor((x+1536)/512),  uv = fract((vec2(x,z)+vec2(1536,2048))/512)
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // rgb Farbe, a Hoehe
uniform sampler2DArray tex_n : filter_linear_mipmap_anisotropic, repeat_enable;                 // r nx, g ny, b Rauheit, a AO
uniform sampler2DArray ortho : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tint_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ctrl_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D nrm_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D crack_tex : filter_linear_mipmap_anisotropic, repeat_enable;                  // r Riss, g Verguss, b Flecken, a Mulden
uniform vec4 layer_mean[16];                                                                     // rgb Mittel (linear), a Kantenlaenge m
uniform float detail_near = 55.0;
uniform float detail_far = 230.0;
global uniform float wetness;
// Senkrechte Stirnflaechen (Gelaende oder Belag neben einem Bordstein): Alles hier legt die Texturen von oben auf, dort wurden daraus senkrecht gezogene Streifen. Jetzt Beton laengs der Kante
void stirn(vec3 q, float wo, inout vec3 alb, inout vec2 dn, inout float ro) {
	vec3 dx = dFdx(q), dy = dFdy(q), g = cross(dx, dy); float l = length(g); if (l < 1e-9 || wo < .5) return; g /= l; float k = 1.0 - smoothstep(.35, .55, abs(g.y)); if (k <= 0.0) return;
	vec2 t = normalize(vec2(-g.z, g.x) + 1e-5); float sz = layer_mean[15].a; vec4 a = textureGrad(tex_a, vec3(vec2(dot(q.xz, t), q.y) / sz, 15.0), vec2(dot(dx.xz, t), dx.y) / sz, vec2(dot(dy.xz, t), dy.y) / sz);
	alb = mix(alb, a.rgb / max(layer_mean[15].rgb, vec3(.01)) * vec3(.118, .112, .102), k); dn *= 1.0 - k; ro = mix(ro, .92, k);
}

const vec2 WORLD = vec2(3072.0, 4096.0);
float hash12(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2 hash22(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }

vec3 ortho_raw(vec2 p) {
	vec2 g = (p + WORLD * .5) / 512.0; vec2 c = clamp(floor(g), vec2(0.0), vec2(5.0, 7.0)); vec2 u = g - c;
	return textureGrad(ortho, vec3(clamp(u, vec2(.0002), vec2(.9998)), c.y * 6.0 + c.x), dFdx(g), dFdy(g)).rgb;
}
// Dunst aus dem Luftbild nehmen: graue Flaechen dunkler, Gruen satter -> passt zu den PBR-Albedowerten im Nahbereich
vec3 grade(vec3 c) {
	float l = dot(c, vec3(.2, .7, .1)); float mx = max(c.r, max(c.g, c.b)); float s = (mx - min(c.r, min(c.g, c.b))) / (mx + .01);
	float grey = 1.0 - smoothstep(.12, .34, s); c = mix(vec3(l), c, 1.22); c *= mix(.86, .47, grey); float e = dot(c, vec3(.21, .72, .07)); c *= (min(e, .15) + max(e - .15, 0.0) * .48) / max(e, 1e-3); return max(c, vec3(.004));   // helle Flaechen (trockener Acker, Beton) weich begrenzen
}
vec3 tint_at(vec2 p) { return grade(texture(tint_tex, p / WORLD + .5).rgb); }
struct Lay { vec3 a; float h; vec2 n; float r; float o; };
// Kacheln ohne sichtbare Wiederholung: zwei versetzte Proben, Uebergang folgt niederfrequentem Rauschen
// px, py = Ableitungen von p, VOR jeder Verzweigung gebildet (innerhalb von if sind sie an den Raendern der Verzweigung ungueltig: flimmernde Punkte)
Lay lay_g(vec2 p, int i, float sc, vec2 px, vec2 py) {
	float z = layer_mean[i].a * sc; vec2 uv = p / z; vec2 dx = px / z, dy = py / z;
	float k = textureLod(crack_tex, p / 41.0, 1.0).a * 9.0; float f = fract(k), ia = floor(k), ib = ia + 1.0; vec4 a, na;
	vec2 oa = sin(vec2(3.0, 7.0) * ia * 1.7) * .5, ob = sin(vec2(3.0, 7.0) * ib * 1.7) * .5;
	if (f < .39) { a = textureGrad(tex_a, vec3(uv + oa, float(i)), dx, dy); na = textureGrad(tex_n, vec3(uv + oa, float(i)), dx, dy); }
	else if (f > .61) { a = textureGrad(tex_a, vec3(uv + ob, float(i)), dx, dy); na = textureGrad(tex_n, vec3(uv + ob, float(i)), dx, dy); }
	else {
		a = textureGrad(tex_a, vec3(uv + oa, float(i)), dx, dy); vec4 b = textureGrad(tex_a, vec3(uv + ob, float(i)), dx, dy); float w = smoothstep(.44, .56, f + clamp((b.a - a.a) * .3, -.05, .05));
		na = textureGrad(tex_n, vec3(uv + oa, float(i)), dx, dy); vec4 nb = textureGrad(tex_n, vec3(uv + ob, float(i)), dx, dy); a = mix(a, b, w); na = mix(na, nb, w);
	}
	return Lay(a.rgb, a.a, na.rg * 2.0 - 1.0, na.b, na.a);
}
Lay lay_st(vec2 p, int i, float sc) { return lay_g(p, i, sc, dFdx(p), dFdy(p)); }
// Rasen/Feld: mit der Entfernung auf grosse Kachel ueberblenden, damit kein Raster sichtbar wird
Lay lay_d(vec2 p, int i, float sc, float dist, vec2 px, vec2 py) {
	float k = smoothstep(14.0, 55.0, dist) * .75; Lay a = lay_g(p, i, sc, px, py); if (k < .02) return a;
	mat2 m = mat2(vec2(.8, .6), vec2(-.6, .8)); float z = layer_mean[i].a * sc * 5.7; vec4 b = textureGrad(tex_a, vec3(m * p / z, float(i)), m * px / z, m * py / z); a.a = mix(a.a, b.rgb, k); a.h = mix(a.h, b.a, k); a.n *= 1.0 - k * .5; return a;
}
Lay lay_1(vec2 p, int i, float sc, vec2 px, vec2 py) {
	float z = layer_mean[i].a * sc; vec4 a = textureGrad(tex_a, vec3(p / z, float(i)), px / z, py / z), n = textureGrad(tex_n, vec3(p / z, float(i)), px / z, py / z);
	return Lay(a.rgb, a.a, n.rg * 2.0 - 1.0, n.b, n.a);
}
vec3 recolor(Lay l, int i, vec3 target) { return l.a / max(layer_mean[i].rgb, vec3(.01)) * target; }
vec3 world_n(vec3 base, vec2 d) { return normalize(vec3(base.x + d.x, base.y, base.z - d.y)); }   // d: Normalenkarte (GL, v = +z nach unten)
// Naesse: Pfuetzen in Mulden, sonst dunkler und glatter
// pool < 0: Boden ohne Pfuetzen (Gras, Wald) -> nur dunkler, bleibt stumpf
void wet(inout vec3 alb, inout float rough, inout vec3 n, vec3 flat_n, inout float spec, float porous, float pool, float w) {
	if (pool < 0.0) { alb *= mix(1.0, .60, w * porous); rough = mix(rough, .72, w); return; }
	float pud = smoothstep(.60, .66, pool + w * .08) * smoothstep(.2, .6, w);
	float damp = w * (1.0 - .35 * pool);
	alb *= mix(1.0, .42, clamp(damp, 0.0, 1.0) * porous); rough = mix(rough, rough * .30, clamp(damp, 0.0, 1.0) * porous);
	alb = mix(alb, alb * .55, pud); rough = mix(rough, .035, pud); n = normalize(mix(n, flat_n, pud * .97)); spec = mix(spec, .5, max(pud, damp * .6));
}
