shader_type spatial;
// Lichtkegel ferner Laternen: hellt die schon gezeichnete Szene im Kegel auf (Farbe des Bodens bleibt erhalten). Ein Zeichenaufruf fuer alle.
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
uniform sampler2D szene : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D tiefe : hint_depth_texture, filter_nearest, repeat_disable;
uniform float nacht = 0.0;
uniform float fern = 420.0;
uniform float staerke = 1.0;
varying flat vec4 v_inst;
varying flat vec3 v_pos;
varying flat float v_an;
void vertex() {
	v_inst = INSTANCE_CUSTOM;   // rgb Farbe, a Reichweite (negativ = aus)
	v_pos = MODEL_MATRIX[3].xyz + vec3(0.0, length(MODEL_MATRIX[1].xyz) * 0.5 - 0.5, 0.0);   // Kasten haengt unter der Leuchte
	float d = distance(v_pos, CAMERA_POSITION_WORLD);
	v_an = nacht * step(0.0, v_inst.a) * (1.0 - smoothstep(fern * 0.6, fern, d)) * mix(0.35, 1.0, smoothstep(14.0, 48.0, d));   // nah an der Kamera leuchten die echten Lichter
	if (v_an < 0.004 || v_inst.r < 0.01) VERTEX = vec3(0.0);
}
void fragment() {
	float z = textureLod(tiefe, SCREEN_UV, 0.0).r;
	ALBEDO = vec3(0.0);
	if (z > 1e-6) {   // Himmel auslassen (sonst Division durch 0)
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	vec3 l = w - v_pos - vec3(0.0, 1.4, 0.0); float d = length(l); float r = abs(v_inst.a);
	float c = -l.y / max(d, 0.001);
	float a = smoothstep(0.15, 0.40, c) * pow(clamp(1.0 - pow(d / r, 4.0), 0.0, 1.0), 2.0) * c * pow(max(d, 0.6), -0.25);
	vec3 s = clamp(textureLod(szene, SCREEN_UV, 0.0).rgb, vec3(0.0), vec3(1.0));
	// Bodenfarbe grob aus dem schon beleuchteten Bild schaetzen
	ALBEDO = (vec3(0.09) + min(s * 7.0, vec3(0.20))) * v_inst.rgb * a * v_an * min(staerke * 0.35 * abs(v_inst.a), 40.0);
	}
}
