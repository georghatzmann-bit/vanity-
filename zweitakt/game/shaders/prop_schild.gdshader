shader_type spatial;
// Schilder: UV2.x 0 = Atlasfeld aus INSTANCE_CUSTOM (u,v,b,h), 1 = Alu-Rueckseite, 2 = feste Atlas-UV. Mit Rueckstrahl-Folie.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float nacht = 0.0;
uniform float naesse = 0.0;
uniform vec3 scheinwerfer_pos = vec3(0.0);
uniform vec3 scheinwerfer_dir = vec3(0.0, 0.0, -1.0);
uniform float scheinwerfer = 0.0;
instance uniform vec4 einzel : instance_index(0) = vec4(0.0);
instance uniform float weit : instance_index(1) = 0.0;          // ab hier ist das Teil weg (m), 0 = nie. Davor waechst es aus dem Boden, sonst ploppen ganze Zaunreihen auf
varying flat vec4 v_inst;
varying vec3 v_w;
float hash2(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float rausch(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y); }
void vertex() { v_inst = INSTANCE_CUSTOM + einzel; if (weit > 0.0) { float wf = 1.0 - smoothstep(weit - min(30.0, weit * 0.2), weit, distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz)); VERTEX *= wf * step(0.03, wf); } v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float art = floor(UV2.x + 0.5);
	vec2 q = vec2(v_w.x + v_w.z, v_w.y);
	float r = rausch(q * 9.0) * 0.6 + rausch(q * vec2(38.0, 7.0)) * 0.4;
	if (art > 0.5 && art < 1.5) {
		ALBEDO = vec3(0.50, 0.515, 0.525) * (0.82 + 0.3 * r); METALLIC = 0.85; ROUGHNESS = 0.42 + 0.2 * r; SPECULAR = 0.5;
	} else {
		vec2 uv = art < 0.5 ? v_inst.xy + clamp(UV, vec2(0.002), vec2(0.998)) * v_inst.zw : UV;
		vec3 a = texture(atlas, uv).rgb;
		float dreck = smoothstep(0.62, 0.95, r) * 0.22 + 0.05;
		a = mix(a, vec3(0.24, 0.22, 0.18), dreck);
		ALBEDO = a; ROUGHNESS = mix(0.32, 0.6, r * 0.7) * (1.0 - naesse * 0.6); METALLIC = 0.0; SPECULAR = 0.45;
		vec3 d = v_w - scheinwerfer_pos; float l = max(length(d), 0.1); d /= l;
		float kegel = smoothstep(0.80, 0.985, dot(d, scheinwerfer_dir)); vec3 zk = normalize(CAMERA_POSITION_WORLD - v_w);
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		EMISSION = a * scheinwerfer * kegel * pow(max(dot(zk, -d), 0.0), 24.0) * smoothstep(0.05, 0.45, dot(nw, -d)) * 4.5 / (1.0 + l * l * 0.0009);
	}
}
