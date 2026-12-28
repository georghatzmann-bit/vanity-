shader_type spatial;
// Kleinkram-Hauptmaterial: ein Material fuer alle Modelle. COLOR = Farbe + AO, UV2.x = Lage, UV2.y = Kennzahl (siehe blender/kleinkram.py)
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray tex_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float nacht = 0.0;
uniform float naesse = 0.0;
uniform vec3 scheinwerfer_pos = vec3(0.0);
uniform vec3 scheinwerfer_dir = vec3(0.0, 0.0, -1.0);
uniform float scheinwerfer = 0.0;
instance uniform vec4 einzel : instance_index(0) = vec4(0.0);
instance uniform float weit : instance_index(1) = 0.0;          // ab hier ist das Teil weg (m), 0 = nie. Davor waechst es aus dem Boden, sonst ploppen ganze Zaunreihen auf
varying flat vec4 v_inst;
varying flat vec2 v_kenn;
varying float v_h;
varying vec3 v_w;

float hash3(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float rausch(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	v_inst = INSTANCE_CUSTOM + einzel;
	v_kenn = UV2;
	v_h = VERTEX.y;
	if (weit > 0.0) { float wf = 1.0 - smoothstep(weit - min(30.0, weit * 0.2), weit, distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz)); VERTEX *= wf * step(0.03, wf); }
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float oben = step(50.0, v_kenn.x);          // Teil haengt am Mast (kein Spritzwasser)
	float lage = floor(v_kenn.x - oben * 100.0 + 0.5);
	float k = v_kenn.y;
	vec3 uvl = vec3(UV, lage);
	vec3 farbe = COLOR.rgb;
	float hat = step(0.0005, v_inst.r + v_inst.g + v_inst.b);
	if (k < 1.5) farbe = mix(farbe, v_inst.rgb, clamp(k, 0.0, 1.0) * hat);
	vec3 a = texture(tex_alb, uvl).rgb * 2.0 * farbe;
	vec3 orm = texture(tex_orm, uvl).rgb;
	NORMAL_MAP = texture(tex_nor, uvl).rgb;
	float ao = COLOR.a;
	// Schmutz: Spritzwasser unten, Schlieren, in den Ecken
	float r1 = rausch(v_w * vec3(5.0, 3.0, 5.0)); float r2 = rausch(v_w * 1.3 + 7.0);
	float dreck = clamp((0.42 - v_h) * 1.6, 0.0, 0.75) * (1.0 - oben) * (0.35 + r1 * 0.8) + (1.0 - ao) * 0.35 + smoothstep(0.55, 0.9, r2) * 0.12;
	dreck *= step(k, 1.5);
	a = mix(a, vec3(0.115, 0.095, 0.070), clamp(dreck, 0.0, 0.62));
	a *= 0.90 + 0.2 * r2;
	ROUGHNESS = clamp(mix(orm.g, 0.92, dreck * 0.8), 0.05, 1.0);
	METALLIC = orm.b * (1.0 - dreck * 0.8);
	SPECULAR = 0.5;
	float nass = naesse * (0.5 + 0.5 * r2);
	a *= 1.0 - nass * 0.35 * (1.0 - METALLIC);
	ROUGHNESS = mix(ROUGHNESS, 0.12, nass * 0.8);
	if (k > 1.5) {
		if (k < 2.25) { // Leuchte
			a = mix(vec3(0.80, 0.80, 0.78), COLOR.rgb, 0.3) * 0.85;
			EMISSION = COLOR.rgb * nacht * (1.0 - v_inst.a) * mix(1.6, 5.0, pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5)); ROUGHNESS = 0.25;          // Milchglas: in der Mitte hell, zum Rand dunkler (vorher eine flache weisse Scheibe)
		} else if (k < 2.75) { // Blitzleuchte
			float t = fract(TIME * 1.1 + fract(v_w.x * 0.37 + v_w.z * 0.53)); a = COLOR.rgb * 0.5;
			EMISSION = COLOR.rgb * (0.1 + 7.0 * smoothstep(0.0, 0.03, t) * smoothstep(0.22, 0.10, t)); ROUGHNESS = 0.2;
		} else if (k < 3.5) { // Rueckstrahler
			vec3 d = v_w - scheinwerfer_pos; float l = max(length(d), 0.1); d /= l;
			float kegel = smoothstep(0.80, 0.985, dot(d, scheinwerfer_dir)); vec3 zk = normalize(CAMERA_POSITION_WORLD - v_w);
			EMISSION = COLOR.rgb * scheinwerfer * kegel * pow(max(dot(zk, -d), 0.0), 24.0) * 9.0 / (1.0 + l * l * 0.0012); ROUGHNESS = 0.22;
		} else { // Ampel
			float bit = k < 4.5 ? 1.0 : (k < 5.5 ? 2.0 : 4.0); float an = step(0.5, mod(floor(v_inst.r / bit + 0.01), 2.0));
			a = COLOR.rgb * 0.06 + 0.012; EMISSION = COLOR.rgb * an * mix(1.8, 1.5, nacht) + COLOR.rgb * 0.01; ROUGHNESS = 0.18;
		}
	}
	ALBEDO = a;
	AO = min(ao, orm.r); AO_LIGHT_AFFECT = 0.35;
}
