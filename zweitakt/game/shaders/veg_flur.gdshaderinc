// Gemeinsam fuer Gras, Blumen und Felder: Standortabfrage (Bewuchskarte, Hoehe, Farbton), Umknicken durch Fahrzeuge
#include "res://shaders/veg_licht.gdshaderinc"
global uniform vec3 wind;
global uniform float wetness;
uniform sampler2D karte : filter_linear, repeat_disable;         // R Abstand zu Befestigung/Haus, G Klasse*16, B Dichte, A Hoehe bzw. Reihenrichtung
uniform sampler2D hoehe : filter_linear, repeat_disable;         // 0..1 -> -20..180 m
uniform sampler2D tint_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 cam_pos;
uniform vec4 spur[12];                                           // letzte Fahrspurpunkte: x, z, Radius, Staerke
uniform vec4 spieler;                                            // x, z, Suchradius, 1 = aktiv
uniform vec4 welle = vec4(0.0);                                  // Druckwelle eines Knalls (scripts/fx/knall.gd): x, z, Radius der Front, Staerke
uniform vec4 kahl = vec4(0.0);                                   // plattgetretener Platz (scripts/shop/schwarzmarkt.gd): Mitte x, z, halbe Breite, halbe Laenge (0 = keiner)
uniform vec2 kahl_r = vec2(1.0, 0.0);                            // Laengsrichtung des Platzes
const vec2 WELT = vec2(3072.0, 4096.0);
float boden(vec2 p) { return textureLod(hoehe, p / WELT + 0.5, 0.0).r * 200.0 - 20.0; }
vec4 stand(vec2 p) { return texelFetch(karte, ivec2(clamp(p + WELT * 0.5, vec2(0.0), WELT - 1.0) * vec2(textureSize(karte, 0)) / WELT), 0); }
float rand_m(vec2 p) { return (textureLod(karte, p / WELT + 0.5, 0.0).r * 255.0 - 128.0) / 32.0; }
// Richtung vom Belag weg (Laenge rund 1 am Rand, 0 mitten auf schmalen Streifen)
vec2 rand_weg(vec2 p) { vec2 e = vec2(0.6, 0.0); return vec2(rand_m(p + e.xy) - rand_m(p - e.xy), rand_m(p + e.yx) - rand_m(p - e.yx)) / 1.2; }
// gleiche Aufbereitung wie im Gelaende-Shader, damit Halme und Boden farblich verschmelzen
vec3 aufbereiten(vec3 c) {
	float l = dot(c, vec3(.2, .7, .1)); float mx = max(c.r, max(c.g, c.b)); float s = (mx - min(c.r, min(c.g, c.b))) / (mx + .01);
	c = mix(vec3(l), c, 1.22); c *= mix(.86, .47, 1.0 - smoothstep(.12, .34, s)); float e = dot(c, vec3(.21, .72, .07)); c *= (min(e, .15) + max(e - .15, 0.0) * .48) / max(e, 1e-3); return max(c, vec3(.004));
}
vec3 wiesenton(vec2 p) { return mix(vec3(.052, .088, .022), aufbereiten(textureLod(tint_tex, p / WELT + .5, 0.0).rgb), .72); }
// Fahrspur: Richtung weg vom Rad, w = Staerke 0..1
vec3 druck(vec2 p) {
	vec3 o = vec3(0.0); if (welle.w > 0.01) { vec2 v = p - welle.xy; float d = length(v); o = vec3(v / max(d, 0.02), welle.w * smoothstep(welle.z, welle.z - 0.8, d) * smoothstep(welle.z - 7.0, welle.z - 1.5, d)); }
	if (spieler.w < 0.5 || distance(p, spieler.xy) > spieler.z) return o;
	for (int i = 0; i < 12; i++) { vec2 v = p - spur[i].xy; float d = length(v); float f = (1.0 - smoothstep(spur[i].z * 0.25, spur[i].z, d)) * spur[i].w; if (f > o.z) o = vec3(v / max(d, 0.02), f); }
	return o;
}
float halm_frei(vec2 p) { if (kahl.w < 0.01) return 1.0; vec2 v = p - kahl.xy; vec2 q = abs(vec2(dot(v, kahl_r), dot(v, vec2(-kahl_r.y, kahl_r.x)))) - vec2(kahl.w, kahl.z); return smoothstep(-0.15, 0.55, max(q.x, q.y) + sin(p.x * 3.1) * 0.12 + sin(p.y * 2.3) * 0.12); }
