// DELLEN UND SCHRAMMEN am Opel Rocks. vierrad_optik.gd setzt das vor den Lack (moped_lack.gdshader), dellen_n = 0 kostet nichts.
// Ort und Richtung im Rahmen des Autos (m), w = Tiefe (m). rocks_ort = Ruhelage des Netzes (Tueren haben ihren Nullpunkt am Scharnier)
uniform int dellen_n = 0;
uniform vec4 dellen[8];
uniform vec4 dellen_r[8];                                 // Richtung nach innen, w = Kennzahl fuer das Knittern
instance uniform vec3 rocks_ort : instance_index(9) = vec3(0.0);
varying vec3 rocks_p;
varying flat vec3 rocks_x; varying flat vec3 rocks_y; varying flat vec3 rocks_z;

float rocks_tief(vec3 p, vec4 d, vec4 r) {
	vec3 a = p - d.xyz; a -= r.xyz * dot(a, r.xyz) * 0.55;          // in die Tiefe flacher: die Delle bleibt auf der Aussenhaut
	float q = dot(a, a) / pow(0.10 + d.w * 6.0, 2.0); if (q > 5.0) { return 0.0; }
	vec3 k = a * 21.0 + r.w; float knick = abs(sin(k.x + 1.7 * sin(k.y * 0.8))) + abs(sin(k.y * 1.2 + 1.3 * sin(k.z * 0.9 + 1.0))) + abs(sin(k.z * 1.1 + 1.5 * sin(k.x * 0.7)));
	return d.w * exp(-q) * (0.62 + 0.26 * knick);
}
vec3 rocks_verschiebe(vec3 v) {
	vec3 p = v + rocks_ort; for (int i = 0; i < dellen_n; i++) { v += dellen_r[i].xyz * rocks_tief(p, dellen[i], dellen_r[i]); }
	return v;
}
// Normale im Bild: die Netze sind an den Tueren zu grob, deshalb rechnet jeder Bildpunkt selbst
vec3 rocks_normale(vec3 n) {
	if (dellen_n == 0) { return n; }
	vec3 g = vec3(0.0); const float e = 0.004;
	for (int i = 0; i < dellen_n; i++) {
		float h = rocks_tief(rocks_p, dellen[i], dellen_r[i]); if (h <= 0.0) { continue; }
		vec3 t = vec3(rocks_tief(rocks_p + vec3(e, 0, 0), dellen[i], dellen_r[i]), rocks_tief(rocks_p + vec3(0, e, 0), dellen[i], dellen_r[i]), rocks_tief(rocks_p + vec3(0, 0, e), dellen[i], dellen_r[i])) - h;
		g += t / e;
	}
	g *= 1.7; vec3 w = rocks_x * g.x + rocks_y * g.y + rocks_z * g.z; w -= n * dot(n, w); return normalize(n + w);
}
float rocks_h(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float rocks_rausch(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(rocks_h(i), rocks_h(i + vec2(1, 0)), f.x), mix(rocks_h(i + vec2(0, 1)), rocks_h(i + vec2(1, 1)), f.x), f.y); }
// 0 heil .. 1 Schramme: lange feine Striche quer ueber die Stelle
float rocks_schramme() {
	float s = 0.0;
	for (int i = 0; i < dellen_n; i++) {
		vec3 a = rocks_p - dellen[i].xyz; float q = dot(a, a) / pow(0.09 + dellen[i].w * 7.0, 2.0); if (q > 4.0) { continue; }
		vec2 u = abs(dellen_r[i].x) > 0.5 ? a.zy : a.xy; u = vec2(u.x + u.y * 0.18, u.y - u.x * 0.12);
		float st = rocks_rausch(vec2(u.x * 5.0 + dellen_r[i].w, u.y * 190.0)) * 0.65 + rocks_rausch(vec2(u.x * 9.0, u.y * 420.0 + dellen_r[i].w)) * 0.35;
		s = max(s, smoothstep(0.60, 0.80, st) * exp(-q * 1.2) * clamp(dellen[i].w / 0.007, 0.25, 1.0));
	}
	return s;
}
#define ROCKS_VERTEX rocks_p = VERTEX + rocks_ort; VERTEX = rocks_verschiebe(VERTEX); rocks_x = normalize(MODELVIEW_NORMAL_MATRIX * vec3(1, 0, 0)); rocks_y = normalize(MODELVIEW_NORMAL_MATRIX * vec3(0, 1, 0)); rocks_z = normalize(MODELVIEW_NORMAL_MATRIX * vec3(0, 0, 1));
