shader_type spatial;
// Scheiben, Leuchtenglas, weicher Bodenschatten (MultiMesh)
render_mode blend_premul_alpha, depth_draw_never, cull_back, specular_schlick_ggx;
#include "res://shaders/auto_basis.gdshaderinc"

#define DATEN INSTANCE_CUSTOM
#include "res://shaders/auto_glas.gdshaderinc"
