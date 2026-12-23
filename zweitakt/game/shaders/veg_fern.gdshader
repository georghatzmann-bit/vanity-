shader_type spatial;
// Fernbaeume: 12 Azimut- x 2 Hoehenansichten je Art (Farbe, Normale, Verschattung), je Bildpunkt wird genau eine Ansicht gewaehlt -> keine Geisterbilder
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque;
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
varying flat vec3 bx; varying flat vec3 by; varying flat vec3 bz;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz; float sx = length(MODEL_MATRIX[0].xyz), sy = MODEL_MATRIX[1].y; inst = INSTANCE_CUSTOM;
	vec3 v = cam_pos - root; float d = length(v.xz); float fi = 1.0 - smoothstep(nah.x, nah.y, d), fo = 1.0 - smoothstep(weit.x, weit.y, d);
	vec2 q = UV; vec4 m = mass[int(inst.z + 0.5)];
	if (fi >= 0.999 || fo <= 0.001) { VERTEX = root; }
	else {
		vec3 h = vec3(v.x, 0.0, v.z) / max(d, 0.01); vec3 lx = MODEL_MATRIX[0].xyz / sx, lz = MODEL_MATRIX[2].xyz / sx;
		float az = atan(dot(h, lx), dot(h, lz)) / 6.2831853 * 12.0; float el = atan(v.y - m.y * sy * 0.5, d); float t = smoothstep(0.21, 0.56, el);
		sicht = vec4(az + 24.0, t, fi, fo); vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), h)); vec3 f = normalize(mix(h, normalize(v), t)); vec3 u = cross(f, r);
		float hh = m.x * sy; float c = mix(m.x * 0.48, m.y * 0.5, t) * sy;
		vec3 p = root + vec3(0.0, c, 0.0) + r * (UV.x - 0.5) * m.z * sx + u * (0.5 - UV.y) * hh;
		float s = length(wind.xz) * (0.3 + veg_gust(root.xz, wind.xz, TIME)); p.xz += normalize(wind.xz + 0.001) * pow(clamp((1.0 - UV.y) * hh / 22.0, 0.0, 2.0), 1.7) * 0.30 * s;
		VERTEX = p; bx = r; by = u; bz = f;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float dn = veg_ign(FRAGCOORD.xy); if (dn < sicht.z || dn >= sicht.w) discard;
	float d2 = fract(dn * 7.31 + 0.37); float a = mod(floor(sicht.x + d2), 12.0), e = step(fract(dn * 13.7 + 0.11), sicht.y);
	vec2 dx = dFdx(UV) * vec2(1.0 / 12.0, 0.5), dy = dFdy(UV) * vec2(1.0 / 12.0, 0.5); vec2 uv = (vec2(a, e) + clamp(UV, vec2(0.012), vec2(0.988))) * vec2(1.0 / 12.0, 0.5);
	float l = float(int(inst.z + 0.5)); vec4 c = textureGrad(fern_a, vec3(uv, l), dx * 0.8, dy * 0.8);
	float al = (c.a - 0.5) / max(fwidth(c.a), 0.0001) + 0.5; if (c.a < 0.42 || (c.a < 0.58 && al < dn)) discard;
	vec3 n = textureGrad(fern_n, vec3(uv, l), dx, dy).rgb; vec2 nxy = n.xy * 2.0 - 1.0; vec3 wn = bx * nxy.x + by * nxy.y + bz * sqrt(max(1.0 - dot(nxy, nxy), 0.02));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float ao = n.b * mix(1.0, inst.w, 0.6); float leaf = smoothstep(0.0, 0.02, c.g - c.r * 0.93);
	vec3 col = c.rgb * (0.72 + 0.56 * inst.y) * vec3(1.0 + (inst.x - 0.5) * 0.55, 1.0, 1.0 - (inst.x - 0.5) * 0.45);
	ALBEDO = col * mix(0.62, 1.0, ao); AO = ao; AO_LIGHT_AFFECT = 0.55; ROUGHNESS = mix(0.72, 0.4, wetness); SPECULAR = mix(0.10, 0.35, wetness); BACKLIGHT = leaf * col * vec3(1.35, 1.45, 0.55) * (0.35 + 0.65 * ao);
}
#include "res://shaders/veg_lichtfn.gdshaderinc"
