shader_type spatial;
// Draht, Gitter, Netze: Deckung in R, Normale in G/B. Ueberblendet statt ausgestanzt -> flimmert nicht in der Ferne.
// UV2.x = Lage, UV2.y = 1: Holzzaun aus der Ferne (nimmt den Farbton des Zauns an, wie prop_pbr)
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray tex_netz : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float naesse = 0.0;
instance uniform vec4 einzel : instance_index(0) = vec4(0.0);
instance uniform float weit : instance_index(1) = 0.0;          // ab hier ist das Teil weg (m), 0 = nie. Davor waechst es aus dem Boden, sonst ploppen ganze Zaunreihen auf
varying flat vec4 v_inst;
varying float v_h;
// Maschen je Kachel (quer, hoch) der sechs Lagen. Werden die Maschen kleiner als rund zehn Bildpunkte, reiben sie sich am Bildraster und der Zaun zeigt grosse
// gebogene Streifen, die beim Fahren wandern. Dann wird ueber ganze Maschen gemittelt: aus dem Gitter wird ein gleichmaessiger Schleier, wie in echt.
const vec2 MASCHEN[6] = { vec2(10.0, 10.0), vec2(20.0, 5.0), vec2(8.0, 0.0), vec2(9.0, 9.0), vec2(8.0, 0.0), vec2(7.0, 0.0) };
void vertex() { v_inst = INSTANCE_CUSTOM + einzel; v_h = VERTEX.y; if (weit > 0.0) { float wf = 1.0 - smoothstep(weit - min(30.0, weit * 0.2), weit, distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz)); VERTEX *= wf * step(0.03, wf); } }
void fragment() {
	float lage = floor(UV2.x + 0.5); vec2 m = MASCHEN[clamp(int(lage), 0, 5)]; vec2 gx = dFdx(UV), gy = dFdy(UV);
	vec2 je = vec2(length(vec2(gx.x, gy.x)), length(vec2(gx.y, gy.y))); vec2 grob = smoothstep(vec2(0.07), vec2(0.16), je * m);      // Maschen je Bildpunkt, quer und hoch
	vec3 t = texture(tex_netz, vec3(UV, lage)).rgb;
	if (max(grob.x, grob.y) > 0.0) {
		vec2 s = vec2(grob.x > 0.0 ? 1.0 / m.x : je.x, grob.y > 0.0 ? 1.0 / m.y : je.y); vec3 g = vec3(0.0);
		for (int i = 0; i < 4; i++) { vec2 o = vec2(float(i & 1), float(i >> 1)) * 0.5 - 0.25; g += textureGrad(tex_netz, vec3(UV + o * s, lage), vec2(s.x * 0.5, 0.0), vec2(0.0, s.y * 0.5)).rgb; }
		t = mix(t, g * 0.25, max(grob.x, grob.y));
	}
	NORMAL = normalize(NORMAL);
	float holz = clamp(UV2.y, 0.0, 1.0);
	vec3 a = mix(COLOR.rgb, v_inst.rgb, holz * step(0.0005, v_inst.r + v_inst.g + v_inst.b));
	a = mix(a, vec3(0.115, 0.095, 0.070), clamp((0.42 - v_h) * 1.2, 0.0, 0.56) * holz) * (1.0 - naesse * 0.26 * holz) * (1.0 - 0.12 * holz);   // Eigenschatten der Latten
	ALBEDO = a; METALLIC = 0.35 * (1.0 - holz); ROUGHNESS = mix(0.5, mix(0.89, 0.35, naesse), holz);
	NORMAL_MAP = vec3(t.g, t.b, 1.0);
	ALPHA = clamp(t.r * mix(1.25, 1.0, holz), 0.0, 1.0);
}
