// Biegung einer senkrechten Rute (Fuss bei y0, Laenge len): Auslenkung der Spitze (Grundform) + Peitschenform
uniform vec3 biegung = vec3(0.0);                 // m, Auslenkung der Spitze im Knotenraum
uniform vec3 peitsche = vec3(0.0);
uniform float fuss = 0.076;
uniform float rlaenge = 0.9;
// Zuschlag zum Halbmesser (m), damit duenne Staebe in der Ferne nicht zu Punkten zerfallen: mindestens gut ein halber Bildpunkt
float rute_dicke(float abstand, float bild_y, vec2 fenster) { return clamp(0.62 * abstand * 2.0 / (bild_y * fenster.y) - 0.0013, 0.0, 0.012); }
vec3 rute_biegen(vec3 v) {
	float t = clamp((v.y - fuss) / rlaenge, 0.0, 1.25); vec3 o = biegung * (t * t * (3.0 - t) * 0.5) + peitsche * (t * t * (1.0 - t) * 4.0);
	o.y -= dot(biegung.xz, biegung.xz) * 0.6 / rlaenge * t * t * t; return v + o;
}
