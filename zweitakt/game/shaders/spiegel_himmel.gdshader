shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Kleines Bild der oberen Himmelshalbkugel fuer Spiegelungen (scripts/fx/spiegel.gd): dieselben Werte wie der sichtbare Himmel, aber in voller Farbe und ohne den grauen Rand des Umgebungslichts
#include "sky_lib.gdshaderinc"
uniform float punkt = .008;
void fragment() { COLOR = vec4(himmel(normalize(karte_richtung(UV) + vec3(0., .0001, 0.)), punkt, kam_hoehe, true, false), 1.); }
