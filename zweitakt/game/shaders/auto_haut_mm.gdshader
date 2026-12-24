shader_type spatial;
// Fahrzeug aussen und innen (deckend), viele auf einmal (MultiMesh)
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/auto_basis.gdshaderinc"

#define DATEN INSTANCE_CUSTOM
#include "res://shaders/auto_haut.gdshaderinc"
