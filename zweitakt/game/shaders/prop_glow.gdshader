shader_type spatial;
// Lichtpunkt an der Leuchte (Ueberstrahlung), auch aus grosser Entfernung sichtbar.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float nacht = 0.0;
uniform float staerke = 1.0;
varying flat vec4 v_inst;
varying flat float v_an;
void vertex() {
	v_inst = INSTANCE_CUSTOM;
	vec3 p = MODEL_MATRIX[3].xyz; float d = distance(p, CAMERA_POSITION_WORLD);
	float g = 0.42 + d * 0.0052;
	v_an = nacht * step(0.0, v_inst.a) * smoothstep(3.0, 14.0, d) * (1.0 - smoothstep(1500.0, 2400.0, d));
	vec3 zk = normalize(CAMERA_POSITION_WORLD - p);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), zk)) * g, 0.0), vec4(normalize(cross(zk, cross(vec3(0.0, 1.0, 0.0), zk))) * g, 0.0), vec4(zk * g, 0.0), vec4(p + zk * 0.25, 1.0));
	if (v_an < 0.004) VERTEX = vec3(0.0);
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a = pow(clamp(1.0 - r, 0.0, 1.0), 3.0) * 0.9 + exp(-r * r * 60.0) * 4.0;
	ALBEDO = v_inst.rgb * a * v_an * staerke;
}
