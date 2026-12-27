shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
// Druckwelle eines Knalls: eine Kugelschale, die das Bild dahinter kurz verzieht (scripts/fx/knall.gd). Farbe hat sie keine
uniform sampler2D bild : hint_screen_texture, filter_linear, repeat_disable;
uniform float k = 0.0;         // 0 .. 1 Alter
varying vec3 vn; varying vec3 vp;
void vertex() { vn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz); vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float r = 1.0 - abs(dot(normalize(vn), normalize(vp)));
	float ring = smoothstep(0.45, 0.86, r) * smoothstep(1.0, 0.92, r); float st = ring * (1.0 - k) * (1.0 - k);
	vec2 d = normalize(vn.xy + 1e-4) * vec2(1.0, -1.0) * st * 0.045;
	ALBEDO = textureLod(bild, SCREEN_UV - d, 0.0).rgb * (1.0 + 0.10 * st); ALPHA = smoothstep(0.0, 0.05, st);
}
