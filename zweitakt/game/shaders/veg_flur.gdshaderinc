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
const vec2 WELT = vec2(3072.0, 4096.0);
float boden(vec2 p) { return textureLod(hoehe, p / WELT + 0.5, 0.0).r * 200.0 - 20.0; }
vec4 stand(vec2 p) { return texelFetch(karte, ivec2(clamp(p + WELT * 0.5, vec2(0.0), WELT - 1.0)), 0); }
float rand_m(vec2 p) { return (textureLod(karte, p / WELT + 0.5, 0.0).r * 255.0 - 128.0) / 32.0; }
// gleiche Aufbereitung wie im Gelaende-Shader, damit Halme und Boden farblich verschmelzen
vec3 aufbereiten(vec3 c) {
	float l = dot(c, vec3(.2, .7, .1)); float mx = max(c.r, max(c.g, c.b)); float s = (mx - min(c.r, min(c.g, c.b))) / (mx + .01);
	c = mix(vec3(l), c, 1.22); c *= mix(.86, .47, 1.0 - smoothstep(.12, .34, s)); float e = dot(c, vec3(.21, .72, .07)); c *= (min(e, .15) + max(e - .15, 0.0) * .48) / max(e, 1e-3); return max(c, vec3(.004));
}
vec3 wiesenton(vec2 p) { return mix(vec3(.052, .088, .022), aufbereiten(textureLod(tint_tex, p / WELT + .5, 0.0).rgb), .72); }
// Fahrspur: Richtung weg vom Rad, w = Staerke 0..1
vec3 druck(vec2 p) {
	vec3 o = vec3(0.0); if (spieler.w < 0.5 || distance(p, spieler.xy) > spieler.z) return o;
	for (int i = 0; i < 12; i++) { vec2 v = p - spur[i].xy; float d = length(v); float f = (1.0 - smoothstep(spur[i].z * 0.25, spur[i].z, d)) * spur[i].w; if (f > o.z) o = vec3(v / max(d, 0.02), f); }
	return o;
}
