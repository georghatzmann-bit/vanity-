// Gaeste im Schnellrestaurant (blender/gaeste.py): wie leute.gdshaderinc, dazu Finger (30 Knochen) und Gesicht.
// gang = (Zeile A, Zeile B, Anteil B, Zufall) · gesicht = (Lid zu, Mund auf, Laecheln, Nicken rad + = hoch)
uniform sampler2D knochen : filter_nearest, repeat_disable;
uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic;
instance uniform vec4 gang = vec4(0.0, 0.0, 0.0, 0.5);
instance uniform vec3 stoff = vec3(1.0);
instance uniform vec4 gesicht = vec4(0.0);
instance uniform float schau = 0.0;      // Kopf drehen (Bogenmass, + = links), hals.w = 0 schaltet es aus (Tiere)
uniform vec4 hals = vec4(0.0);
global uniform float wetness;
varying float nass;

mat4 zeile(int k, float z) {
	int a = int(floor(z)); float f = fract(z); k *= 3;
	mat4 m = mat4(texelFetch(knochen, ivec2(k, a), 0), texelFetch(knochen, ivec2(k + 1, a), 0), texelFetch(knochen, ivec2(k + 2, a), 0), vec4(0.0));
	if (f > 0.02) { a += 1; mat4 n = mat4(texelFetch(knochen, ivec2(k, a), 0), texelFetch(knochen, ivec2(k + 1, a), 0), texelFetch(knochen, ivec2(k + 2, a), 0), vec4(0.0)); m = m * (1.0 - f) + n * f; }
	return m;
}
mat4 haltung(ivec4 b, vec4 w, float z) {
	mat4 m = zeile(b.x, z) * w.x;
	if (w.y > 0.0) m += zeile(b.y, z) * w.y;
	if (w.z > 0.0) m += zeile(b.z, z) * w.z;
	if (w.w > 0.0) m += zeile(b.w, z) * w.w;
	return m;
}
void vertex() {
	ivec4 b = ivec4(CUSTOM0 * 255.0 + 0.5); vec4 w = CUSTOM1; w /= max(dot(w, vec4(1.0)), 0.01);
	w *= vec4(1.0, step(0.012, w.y), step(0.012, w.z), step(0.012, w.w)); w /= max(dot(w, vec4(1.0)), 0.01);          // was unten uebersprungen wird, auf die anderen verteilen: sonst rutscht der Punkt zum Nullpunkt und die Kleidung reisst
	mat4 m = haltung(b, w, gang.x);
	if (gang.z > 0.01) m = m * (1.0 - gang.z) + haltung(b, w, gang.y) * gang.z;
	vec3 g0 = VERTEX + vec3(0.0, CUSTOM2.xy) * gesicht.x + vec3(CUSTOM3.w, CUSTOM2.zw) * gesicht.y + CUSTOM3.xyz * gesicht.z; vec4 p = vec4(g0, 1.0); VERTEX = vec3(dot(m[0], p), dot(m[1], p), dot(m[2], p));
	NORMAL = normalize(vec3(dot(m[0].xyz, NORMAL), dot(m[1].xyz, NORMAL), dot(m[2].xyz, NORMAL)));
	if (abs(schau) + abs(gesicht.w) > 0.004) {
		float a = 0.0; for (int i = 0; i < 4; i++) a += w[i] * (b[i] == 5 ? 1.0 : (b[i] == 4 ? 0.55 : (b[i] == 3 ? 0.12 : 0.0)));
		if (a > 0.01) {
			mat4 h = zeile(4, gang.x); vec4 r = vec4(hals.xyz, 1.0); vec3 o = vec3(dot(h[0], r), dot(h[1], r), dot(h[2], r));
			if (gang.z > 0.01) { h = zeile(4, gang.y); o = mix(o, vec3(dot(h[0], r), dot(h[1], r), dot(h[2], r)), gang.z); }
			float c = cos(a * schau), s = sin(a * schau), cn = cos(a * gesicht.w), sn = sin(a * gesicht.w);
			mat3 dr = mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c)) * mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cn, sn), vec3(0.0, -sn, cn));
			VERTEX = o + dr * (VERTEX - o); NORMAL = dr * NORMAL;
		}
	}
}
