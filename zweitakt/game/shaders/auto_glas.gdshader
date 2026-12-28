shader_type spatial;
// Scheiben, Leuchtenglas, weicher Bodenschatten (Einzelwagen)
render_mode blend_premul_alpha, depth_draw_never, cull_back, specular_schlick_ggx;
#include "res://shaders/auto_basis.gdshaderinc"
instance uniform vec4 daten = vec4(3.0, 0.0, 0.0, 0.3);
#define DATEN daten
#include "res://shaders/auto_glas.gdshaderinc"
