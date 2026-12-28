shader_type spatial;
// Fernbaeume fuer "niedrig": wie veg_fern.gdshader, aber ohne Schatten, Glanz und Ueberblenden zwischen zwei Ansichten. Fernbaeume: 12 Azimut- x 2 Hoehenansichten je Art (Farbe, Normale, Verschattung), je Bildpunkt wird genau eine Ansicht gewaehlt -> keine Geisterbilder
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque, shadows_disabled, specular_disabled;
#include "res://shaders/veg_licht.gdshaderinc"
global uniform vec3 wind;
global uniform float wetness;
uniform sampler2DArray fern_a : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray fern_n : filter_linear_mipmap, repeat_disable;
uniform vec4 mass[40];             // x Bildhoehe, y Kronenspitze, z Bildbreite (m) je Art
uniform vec2 nah = vec2(170.0, 200.0);
uniform vec2 weit = vec2(90000.0, 90001.0);
uniform vec3 cam_pos;
varying flat vec4 inst;
varying flat vec4 sicht;           // Azimut-Index, Anteil Aufsicht, Einblendung, Ausblendung
varying flat vec4 frei;            // Strasse freihalten wie veg_baum.gdshader: Abstand zur Fahrbahn (m, 0 = rundum), Richtung quer im Bild, Anteil zum Auge, Anheben (m)
varying flat vec4 krone;           // Kronenbeginn (m), Bildhoehe (m), Bildbreite (m), Hoehe der Bildmitte (m)
varying flat vec3 bx; varying flat vec3 by; varying flat vec3 bz;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz; float sx = length(MODEL_MATRIX[0].xyz), sy = MODEL_MATRIX[1].y; inst = INSTANCE_CUSTOM;
	// gepackt: z = Art + 64 * (Anheben in dm + 64 * lichte Hoehe in dm), dann in x Abstand zur Fahrbahn (halbe Meter) und in y Richtung (Sechzehntel) als ganze Teile
	float gp = floor((inst.z + 0.5) / 64.0), heb = mod(gp, 64.0) * 0.1, licht = floor(gp / 64.0) * 0.1; inst.z -= gp * 64.0; frei = vec4(0.0); krone = vec4(0.0); float ra = 0.0;
	if (heb > 0.05) { frei.x = floor(inst.x) * 0.5; ra = floor(inst.y) * 0.392699; frei.w = heb; }
	inst.xy = fract(inst.xy);      // immer: ganze Teile sind nie Farbe
	vec3 v = cam_pos - root; float d = length(v.xz); float fi = 1.0 - smoothstep(nah.x, nah.y, d), fo = 1.0 - smoothstep(weit.x, weit.y, d);
	vec2 q = UV; vec4 m = mass[int(inst.z + 0.5)];
	if (fi >= 0.999 || fo <= 0.001) { VERTEX = root; }
	else {
		vec3 h = vec3(v.x, 0.0, v.z) / max(d, 0.01); vec3 lx = MODEL_MATRIX[0].xyz / sx, lz = MODEL_MATRIX[2].xyz / sx;
		float az = atan(dot(h, lx), dot(h, lz)) / 6.2831853 * 12.0; float el = atan(v.y - m.y * sy * 0.5, d); float t = smoothstep(0.21, 0.56, el);
		sicht = vec4(az + 24.0, t, fi, fo); vec3 r = veg_nz(cross(vec3(0.0, 1.0, 0.0), h)); vec3 f = veg_nz(mix(h, veg_nz(v), t)); vec3 u = cross(f, r);
		float hh = m.x * sy; float c = mix(m.x * 0.48, m.y * 0.5, t) * sy;
		vec3 p = root + vec3(0.0, c, 0.0) + r * (UV.x - 0.5) * m.z * sx + u * (0.5 - UV.y) * hh;
		float s = length(wind.xz) * (0.3 + veg_gust(root.xz)); p.xz += normalize(wind.xz + 0.001) * pow(clamp((1.0 - UV.y) * hh / 22.0, 0.0, 2.0), 1.7) * 0.30 * s;
		if (heb > 0.05) { vec2 rd = vec2(cos(ra), sin(ra)); frei.yz = vec2(dot(rd, r.xz), max(dot(rd, h.xz), 0.0)); krone = vec4(licht - heb, hh, m.z * sx, c); }
		VERTEX = p; bx = r; by = u; bz = f;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float dn = veg_ign(FRAGCOORD.xy); if (dn < sicht.z || dn >= sicht.w) discard;
	float d2 = fract(dn * 7.31 + 0.37); float a = mod(floor(sicht.x + d2), 12.0), e = step(fract(dn * 13.7 + 0.11), sicht.y);
	vec2 dx = dFdx(UV) * vec2(1.0 / 12.0, 0.5), dy = dFdy(UV) * vec2(1.0 / 12.0, 0.5); vec2 q = UV;
	if (frei.w > 0.05) {      // dieselbe Verformung wie im Nahbereich, rueckwaerts gelesen: sonst springt die Krone beim Wechsel ins Fernbild
		float y = krone.w + (0.5 - q.y) * krone.y, x = (q.x - 0.5) * krone.z, w = krone.z * 0.38, b = krone.x;
		float g = frei.x > 0.1 ? smoothstep(-1.4, 0.2, x * frei.y - sqrt(max(w * w - x * x, 0.0)) * frei.z * 0.4 - frei.x) : 1.0, y0 = b + g * frei.w;
		// Den Umriss bestimmt die hintere Haelfte der Krone, die nicht angehoben ist. Frueher zaehlte die Vorderseite (+0.8): von der Strasse her fehlten im Fernbild 30 bis 55 % der unteren Krone, jetzt 4 bis 7 %
		// unter der Krone: der Stamm in der Mitte bleibt bis zum Boden stehen, das Laub daneben rueckt nach oben
		float u = y < y0 ? mix(y * b / y0, b - (y0 - y) / mix(1.0, 0.4, g), smoothstep(0.25, 0.6, abs(x))) : b + (y - y0) / mix(1.0, 0.6667, g);
		if (y < b + frei.w * 3.0) q.y += (y - u) / krone.y;
	}
	vec2 uv = (vec2(a, e) + clamp(q, vec2(0.012), vec2(0.988))) * vec2(1.0 / 12.0, 0.5);
	float l = float(int(inst.z + 0.5)); vec4 c = textureGrad(fern_a, vec3(uv, l), dx * 0.8, dy * 0.8);
	float al = (c.a - 0.5) / max(fwidth(c.a), 0.0001) + 0.5; if (c.a < 0.42 || (c.a < 0.58 && al < dn)) discard;
	vec3 n = textureGrad(fern_n, vec3(uv, l), dx, dy).rgb; vec2 nxy = n.xy * 2.0 - 1.0; vec3 wn = bx * nxy.x + by * nxy.y + bz * sqrt(max(1.0 - dot(nxy, nxy), 0.02));
	NORMAL = veg_nz((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float ao = n.b * mix(1.0, inst.w, 0.45); float leaf = smoothstep(0.0, 0.02, c.g - c.r * 0.93);
	vec3 col = c.rgb * (0.72 + 0.56 * inst.y) * vec3(1.0 + (inst.x - 0.5) * 0.55, 1.0, 1.0 - (inst.x - 0.5) * 0.45);
	ALBEDO = col * mix(0.66, 1.0, ao); AO = 0.24 + 0.76 * ao; AO_LIGHT_AFFECT = 0.80; ROUGHNESS = 1.0; SPECULAR = 0.1; BACKLIGHT = leaf * col * vec3(1.35, 1.45, 0.55) * (0.35 + 0.65 * ao);
}
void light() {
	float nl = dot(NORMAL, LIGHT), leaf = step(0.001, BACKLIGHT.g), u = clamp((nl + 0.38) / 1.38, 0.0, 1.0); float v = clamp(dot(VIEW, -LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += (mix(max(nl, 0.0), u * (0.55 + 0.45 * u) * 1.05, leaf) + leaf * (v * v * v + 0.22 * clamp(0.3 - nl * 0.8, 0.0, 1.0)) * BACKLIGHT / max(ALBEDO, vec3(0.004))) * 0.80 * ATTENUATION * LIGHT_COLOR / PI;
}
