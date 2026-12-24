// HIMMEL, gemeinsame Grundlage: Werte aus scripts/world/sky.gd, Streuung aus Tabellen (tools/bake_sky.py), Karte des Wolkenbildes, Form der Wolken.
// Laenge in km.
uniform sampler3D streuung : filter_linear, repeat_disable;
uniform sampler3D mie : filter_linear, repeat_disable;
uniform sampler2D wetter : filter_linear_mipmap, repeat_enable;     // r Bedeckung, g Hoehe, b Schleierwolken, a Zufall
uniform vec3 sonne = vec3(0.4, 0.7, 0.3);
uniform vec3 mond = vec3(-0.4, 0.5, 0.3);
uniform vec3 kraft = vec3(8.0);            // Himmel je Sonnenbestrahlung (inkl. Belichtung und Weissabgleich)
uniform vec3 sonne_wolke = vec3(6.0);      // Sonnenlicht in Wolkenhoehe
uniform vec3 mondlicht = vec3(0.0);        // Mond als Lichtquelle (gleiche Einheit wie sonne_wolke)
uniform vec3 himmel_mittel = vec3(0.1);
uniform vec3 boden = vec3(0.1);            // Rueckstrahlung der Landschaft
uniform float bedeckung = 0.4;
uniform float dichte = 1.0;
uniform float basis = 1.4;                 // Wolkenuntergrenze ueber Grund
uniform float dicke = 1.3;
uniform float wolken_dunkel = 0.0;
uniform float kam_hoehe = .45;             // km ueber Meer (nicht POSITION: das wuerde die Umgebungsspiegelung jedes Bild neu rechnen)

const float R_ERDE = 6371.0;
const float KS = 0.394405;                 // sqrt(14/90)
const float RAND_FEIN = .42;               // Karte des Wolkenbildes: am Horizont (1 + x)-mal, im Zenit (1 - x)-mal so fein wie im Mittel
float sat(float x) { return clamp(x, 0.0, 1.0); }
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }
// Schnitt mit Kugelschale; Kamera innerhalb
float schale(float r0, float mu, float r) { return -r0 * mu + sqrt(max(r0 * r0 * (mu * mu - 1.0) + r * r, 0.0)); }

// Blaues Streulicht + Dunsthof um die Quelle (Sonne oder Mond)
vec3 luft(vec3 d, vec3 s) {
	float e = asin(clamp(d.y, 0.0, 1.0)), se = asin(clamp(s.y, -1.0, 1.0)) / 1.570796; vec2 a = d.xz / max(length(d.xz), 1e-4), b = s.xz / max(length(s.xz), 1e-4);
	float ph = acos(clamp(dot(a, b), -1.0, 1.0)) / PI; vec3 q = vec3(pow(ph, 1.0 / 1.6), sqrt(e / 1.570796), (sign(se) * sqrt(abs(se)) + KS) / (1.0 + KS));
	q = (clamp(q, 0.0, 1.0) * (vec3(32.0, 80.0, 56.0) - 1.0) + .5) / vec3(32.0, 80.0, 56.0); float c = dot(d, s);
	return textureLod(streuung, q, 0.0).rgb + textureLod(mie, q, 0.0).rgb * (hg(c, .76) * .92 + hg(c, .93) * .08);
}

// Obere Halbkugel <-> Quadrat: Horizont = Rand (rundum gleich fein), Zenit = Mitte. Nichts verschenkt, keine Pole am Horizont.
vec3 karte_richtung(vec2 uv) {
	vec2 s = uv * 2.0 - 1.0; float r = min(max(abs(s.x), abs(s.y)), 1.0); vec2 h;
	if (abs(s.x) >= abs(s.y)) { float a = .7853982 * s.y / (abs(s.x) < 1e-5 ? 1e-5 : s.x); h = vec2(cos(a), sin(a)) * (s.x < 0.0 ? -1.0 : 1.0); }
	else { float a = .7853982 * s.x / s.y; h = vec2(sin(a), cos(a)) * (s.y < 0.0 ? -1.0 : 1.0); }
	float k = 1.0 + RAND_FEIN; float e = (k - sqrt(max(k * k - 4.0 * RAND_FEIN * (1.0 - r), 0.0))) / (2.0 * RAND_FEIN) * 1.5707963; return vec3(h.x * cos(e), sin(e), h.y * cos(e));
}
vec2 karte_uv(vec3 d) {
	float x = atan(max(d.y, 0.0), length(d.xz)) / 1.5707963; float r = 1.0 - x * (1.0 + RAND_FEIN - RAND_FEIN * x); vec2 s;
	if (abs(d.x) >= abs(d.z)) { s.x = d.x < 0.0 ? -r : r; s.y = s.x * 1.2732395 * atan(d.z / (abs(d.x) < 1e-6 ? 1e-6 : d.x)); }
	else { s.y = d.z < 0.0 ? -r : r; s.x = s.y * 1.2732395 * atan(d.x / d.z); }
	return s * .5 + .5;
}
