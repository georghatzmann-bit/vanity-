// ZIFFERN UND ZEICHEN DER TACHOS. Erzeugt von blender/moped_tacho_tex.py, nicht von Hand aendern (Lage = x, y, Breite, Hoehe im Bild; bei Z_ gilt die Breite je Ziffer).
// So geht es: Jede Funktion schaut nur nach, ob p in ihrem Feld liegt, und merkt sich dann Bildstelle (z = x, y, Groesse) und Farbe f. Am Ende liest zeichen_lesen(z, g) EIN Mal das Bild.
// p = Ort auf dem Geraet (y nach oben, mm oder Halbmesser), g = vec4(dFdx(p), dFdy(p)). Vorher: vec3 z = vec3(0.0), f = vec3(0.0)
uniform sampler2D zeichen : filter_linear_mipmap, repeat_disable;
const vec2 Z_BILD = vec2(1024.0, 512.0); const float Z_WEIT = 16.0; const float W_H = 36.0; const float B_H = 56.0; const float KURSIV = 0.166;
const vec4 Z_KURSIV = vec4(0.0, 0.0, 99.0, 106.0); const float Z_KURSIV_H = 86.0;
const vec4 Z_BLATT = vec4(0.0, 106.0, 73.0, 80.0); const float Z_BLATT_H = 60.0;
const vec4 W_KM_H = vec4(0.0, 186.0, 138.0, 63.0);
const vec4 W_MPH = vec4(138.0, 186.0, 121.0, 73.0);
const vec4 W_KM = vec4(259.0, 186.0, 89.0, 52.0);
const vec4 W_MI = vec4(348.0, 186.0, 76.0, 54.0);
const vec4 W_TRIP_A = vec4(424.0, 186.0, 172.0, 52.0);
const vec4 W_TRIP_B = vec4(596.0, 186.0, 169.0, 52.0);
const vec4 W_ODO = vec4(765.0, 186.0, 125.0, 54.0);
const vec4 W_PROZENT = vec4(890.0, 186.0, 65.0, 54.0);
const vec4 W_ECO = vec4(0.0, 259.0, 122.0, 53.0);
const vec4 W_SPORT = vec4(122.0, 259.0, 186.0, 53.0);
const vec4 W_RACE = vec4(308.0, 259.0, 152.0, 53.0);
const vec4 W_LAEDT = vec4(460.0, 259.0, 150.0, 74.0);
const vec4 W_KMH_G = vec4(610.0, 259.0, 143.0, 63.0);
const vec4 W_MPH_G = vec4(753.0, 259.0, 125.0, 73.0);
const vec4 W_KM_G = vec4(878.0, 259.0, 92.0, 52.0);
const vec4 W_MI_G = vec4(0.0, 333.0, 76.0, 57.0);
const vec4 W_ODO_G = vec4(76.0, 333.0, 129.0, 53.0);
const vec4 W_TRIP_G = vec4(205.0, 333.0, 129.0, 52.0);
const vec4 W_UMIN = vec4(334.0, 333.0, 281.0, 63.0);
const vec4 W_N = vec4(615.0, 333.0, 54.0, 52.0);
const vec4 W_NAME = vec4(669.0, 333.0, 283.0, 52.0);
const vec4 B_LICHT = vec4(952.0, 333.0, 72.0, 72.0);
const vec4 B_OEL = vec4(0.0, 405.0, 72.0, 72.0);
const vec4 B_PFEIL = vec4(72.0, 405.0, 72.0, 72.0);
const vec4 B_BLITZ = vec4(144.0, 405.0, 72.0, 72.0);
const vec4 B_KREIS = vec4(216.0, 405.0, 72.0, 72.0);
float punkt_(vec4 g) { return max(sqrt(length(g.xy) * length(g.zw)), 1e-5); }            // mittlere Groesse eines Bildpunkts auf dem Geraet
float deck(float d, vec4 g) { return clamp(0.5 - d / punkt_(g), 0.0, 1.0); }             // Deckung aus dem Abstand zum Rand (innen negativ)
// (feste Stufe statt Ableitungen: an der Grenze zweier Ziffern springt die Bildstelle, dort raten manche Karten sonst eine viel zu grobe Stufe)
float zeichen_lesen(vec3 z, vec4 g) { if (z.z <= 0.0) { return 0.0; } float px = punkt_(g) / z.z; float r = textureLod(zeichen, z.xy / Z_BILD, clamp(log2(px) - 0.3, 0.0, 4.0)).r; return mix(clamp(0.5 - (0.5 - r) * Z_WEIT / px, 0.0, 1.0), r * 1.1, clamp(px / 9.0 - 0.6, 0.0, 1.0)); }
// Eine Ziffer, Mitte bei 0, Versalhoehe h
void ziffer(vec2 p, int n, vec4 satz, float sh, float h, vec3 farbe, inout vec3 z, inout vec3 f) { float k = h / sh; vec2 q = vec2(p.x, -p.y) / k; if (abs(q.x) < satz.z * 0.5 - 0.5 && abs(q.y) < satz.w * 0.5 - 0.5) { z = vec3(satz.xy + vec2((float(n) + 0.5) * satz.z, satz.w * 0.5) + q, k); f = farbe; } }
int stellen(int n) { return n > 99 ? 3 : (n > 9 ? 2 : 1); }
// Zahl rechtsbuendig an x = 0, Ziffernabstand ab, schraeg = KURSIV bei schraeger Schrift. Fuehrende Nullen bis mind Stellen. komma: letzte Stelle abgesetzt (Punkt zeichnet komma_punkt)
void zahl_(vec2 p, int n, int mind, bool komma, float ab, vec4 satz, float sh, float h, float schraeg, vec3 farbe, inout vec3 z, inout vec3 f) {
	float s = p.x - p.y * schraeg; float lu = komma && s < -ab ? h * 0.36 : 0.0; if (lu > 0.0 && s > -ab - lu) { return; } s += lu; if (s > 0.0 || s < -7.0 * ab || abs(p.y) > h * 0.62) { return; }
	int i = int(floor(-s / ab)); int t = n; for (int j = 0; j < i; j++) { t /= 10; } if (t == 0 && i >= mind) { return; }
	ziffer(vec2(p.x + lu + (float(i) + 0.5) * ab, p.y), t % 10, satz, sh, h, farbe, z, f);
}
float komma_punkt(vec2 p, float ab, float h) { return length(p - vec2(-ab - h * 0.25, -h * 0.40)) - h * 0.10; }
// Wort oder Zeichen: aus = 0 links, 0.5 Mitte, 1 rechts am Punkt 0
void wort(vec2 p, vec4 w, float h, float aus, vec3 farbe, inout vec3 z, inout vec3 f) { float k = h / W_H; vec2 q = vec2(p.x / k + aus * (w.z - Z_WEIT) + Z_WEIT * 0.5, -p.y / k + w.w * 0.5); if (all(greaterThan(q, vec2(0.5))) && all(lessThan(q, w.zw - 0.5))) { z = vec3(w.xy + q, k); f = farbe; } }
void symbol(vec2 p, vec4 w, float h, vec3 farbe, inout vec3 z, inout vec3 f) { float k = h / B_H; vec2 q = vec2(p.x, -p.y) / k + w.zw * 0.5; if (all(greaterThan(q, vec2(0.5))) && all(lessThan(q, w.zw - 0.5))) { z = vec3(w.xy + q, k); f = farbe; } }
float kasten(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
