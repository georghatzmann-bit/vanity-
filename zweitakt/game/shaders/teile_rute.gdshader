shader_type spatial;
// Antennenruten, Fahnenmast, Kette: Farbe steht in COLOR.b (0 Chrom, 0.25 Messing, 0.5 Weiss, 0.75 Schwarz, 1 Rot)
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/teile_rute.gdshaderinc"
uniform vec3 kette[6];
uniform float laenge = 0.0;
varying flat float m;
void vertex() {
	m = COLOR.b;
	if (laenge > 0.0) {
		float f = clamp(-VERTEX.y / laenge, 0.0, 1.0) * 5.0; int i = clamp(int(f), 0, 4); vec3 r = normalize(kette[i + 1] - kette[i] + vec3(0.0, -1e-5, 0.0));
		vec3 y = -r; vec3 x = normalize(cross(y, vec3(0.0, 0.01, 1.0))); vec3 z = cross(x, y); mat3 q = mat3(x, y, z); VERTEX = mix(kette[i], kette[i + 1], f - float(i)) + q * vec3(VERTEX.x, 0.0, VERTEX.z); NORMAL = q * NORMAL;
	} else { VERTEX = rute_biegen(VERTEX); }
	VERTEX += NORMAL * vec3(1.0, 0.0, 1.0) * rute_dicke(length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz), abs(PROJECTION_MATRIX[1][1]), VIEWPORT_SIZE);
}
void fragment() {
	vec3 c = vec3(0.79); float me = 0.85, r = 0.27;                 // geschliffener Edelstahl
	if (m > 0.9) { c = vec3(0.52, 0.012, 0.010); me = 0.0; r = 0.28; } else if (m > 0.6) { c = vec3(0.010); me = 0.0; r = 0.45; } else if (m > 0.4) { c = vec3(0.80, 0.79, 0.75); me = 0.0; r = 0.35; } else if (m > 0.1) { c = vec3(0.71, 0.45, 0.15); r = 0.26; }
	ALBEDO = c * mix(0.5, 1.0, COLOR.r); METALLIC = me; ROUGHNESS = r; SPECULAR = 0.5; AO = COLOR.r;
}
