shader_type canvas_item;
// Strassen als weiche Kapseln: bleiben bei jedem Zoom glatt. VERTEX = Mitte des Stuecks, UV = Ecke (-1|1), CUSTOM0 = Richtung xy, halbe Laenge, halbe Breite (m).
uniform float px = 1.;          // Meter je Bildpunkt der Oberflaeche
uniform float kontur = 0.;      // Zusatzbreite in Punkten
uniform float mindest = .9;     // kleinste halbe Breite in Punkten
uniform vec4 farbe : source_color = vec4(1., 1., 1., 0.);
uniform float klein = 1.;       // 0 blendet Wege und Hofzufahrten aus (Farbe.a < .7)
varying vec2 q; varying flat vec2 d;
void vertex() {
	float neben = step(COLOR.a, .7); float b = max(CUSTOM0.w, mindest * px * mix(1., .55, neben)) + kontur * px; float r = 2. * px; vec2 n = vec2(-CUSTOM0.y, CUSTOM0.x);
	q = UV * (vec2(CUSTOM0.z, 0.) + b + r); VERTEX += CUSTOM0.xy * q.x + n * q.y; d = vec2(CUSTOM0.z, b); COLOR = vec4(mix(COLOR.rgb, farbe.rgb, farbe.a), mix(1., klein, neben));
}
void fragment() {
	float a = length(vec2(max(abs(q.x) - d.x, 0.), q.y)) - d.y; float m = max(length(vec2(dFdx(q.y), dFdy(q.y))), 1e-4);
	COLOR.a *= clamp(.5 - a / m, 0., 1.);
}
