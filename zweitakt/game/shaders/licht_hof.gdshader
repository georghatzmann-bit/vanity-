shader_type spatial;
// Weicher Lichthof um Scheinwerfer und Ruecklichter bei Nacht (scripts/fx/lichthof.gd): ein kleiner heller Kern, darum ein breiter, sehr zarter Schein. Alle Fahrzeuge zusammen ein Zeichenaufruf.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float wetness;
varying flat vec4 v_f;
void vertex() {
	v_f = INSTANCE_CUSTOM; vec3 p = MODEL_MATRIX[3].xyz; vec3 zk = CAMERA_POSITION_WORLD - p; float d = length(zk); zk /= max(d, .01); float g = v_f.a * (.60 + d * .015);          // in der Ferne kaum kleiner: so sieht man Gegenverkehr frueh
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), zk)); MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(r * g, 0.0), vec4(cross(zk, r) * g, 0.0), vec4(zk * g, 0.0), vec4(p + zk * .22, 1.0));
}
void fragment() {
	float r = length(UV * 2.0 - 1.0), k = max(1.0 - r, 0.0); ALBEDO = v_f.rgb * (exp(-r * r * 42.0) * 2.6 + k * k * k * (.26 + .14 * wetness));
}
