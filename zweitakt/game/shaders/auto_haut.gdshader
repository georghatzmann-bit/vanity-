shader_type spatial;
// Fahrzeug aussen und innen (deckend), Einzelwagen
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/auto_basis.gdshaderinc"
instance uniform vec4 daten = vec4(3.0, 0.0, 0.0, 0.3);
#define DATEN daten
#include "res://shaders/auto_haut.gdshaderinc"
