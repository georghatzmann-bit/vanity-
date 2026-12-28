shader_type spatial;
// Baeume und Bueschel fuer "niedrig" (world/nature.gd): dieselben Netze, Bilder und Werte wie veg_baum.gdshader, aber ohne Rauschmuster, ohne Schatten auf dem Laub und ohne Glanz.
// Laub liegt oft fuenf- bis zehnmal uebereinander im Bild: Hier zaehlt jeder Rechenschritt zehnfach. Die Verformung (Strasse freihalten, Wind) muss gleich bleiben.
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque, shadows_disabled, specular_disabled;
#include "res://shaders/veg_licht.gdshaderinc"
global uniform vec3 wind;
global uniform float wetness;
uniform sampler2DArray leaf_a : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray bark_a : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 lod = vec4(-2.0, -1.0, 60.0, 70.0);
uniform vec3 cam_pos;
varying flat vec4 inst;
varying flat vec2 fade;
varying vec4 vc;
varying flat vec2 lay;
varying vec3 wpos;
varying float hell_;                // so viel Sonne kommt an: ersetzt den Schatten, den das Laub sonst auf sich selbst wirft

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz; float d = distance(root.xz, cam_pos.xz); inst = INSTANCE_CUSTOM; vec4 frei = floor(inst); float heb = floor(frei.z / 64.0) * 0.1, licht = mod(frei.z, 64.0) * 0.1; if (heb > 0.05) inst.xy -= frei.xy; inst.z -= frei.z; vc = COLOR; lay = UV2;
	fade = vec2(1.0 - smoothstep(lod.x, lod.y, d), 1.0 - smoothstep(lod.z, lod.w, d));
	if (fade.x >= 0.999 || fade.y <= 0.001) { VERTEX = root; }
	else {
		float h = max(VERTEX.y - root.y, 0.0), t = TIME + inst.z * 17.0;
		if (heb > 0.05) {      // Strasse freihalten: genau wie in veg_baum.gdshader
			float b = licht - heb, z1 = b + heb * 3.0;
			if (h < z1) {
				vec2 rel = VERTEX.xz - root.xz; float l = length(rel), a = frei.y * 0.392699, q = smoothstep(0.35, 1.1, l);
				float g = frei.x > 0.5 ? smoothstep(-1.4, 0.2, dot(rel, vec2(cos(a), sin(a))) - frei.x * 0.5) * q : max(q, step(0.5, lay.y));
				float n = mix(h, h < b ? licht - (b - h) * 0.4 : licht + (h - b) * 0.6667, g); VERTEX.y += n - h; h = n;
			}
		}
		float s = length(wind.xz) * 0.9; vec2 dir = wind.xz / max(length(wind.xz), 0.001); float bend = pow(h / 22.0, 1.7) * 0.42 * s;
		VERTEX.xz += dir * bend * (0.75 + 0.45 * sin(t * 1.15 + root.x)) + vec2(-dir.y, dir.x) * bend * 0.28 * sin(t * 1.7);
	}
	wpos = VERTEX;
}

void fragment() {
	float dn = veg_ign(FRAGCOORD.xy); if (dn < fade.x || dn >= fade.y) discard;
	if (IN_SHADOW_PASS) { if (lay.y > 0.5 && lay.y < 1.5 && textureLod(leaf_a, vec3(UV, lay.x), 2.0).a < 0.42) discard; }      // Schatten: nur der Umriss
	else {
	vec3 N = veg_nz(NORMAL); if (!FRONT_FACING) N = -N; NORMAL = N;
	if (lay.y > 0.5) {
		bool kern = lay.y > 1.5; vec2 w = kern ? vec2(wpos.x + wpos.z, wpos.y + wpos.x * 0.35) * 1.8 : UV; float gr = max(length(dFdx(w)), length(dFdy(w)));
		vec4 c = kern ? textureLod(leaf_a, vec3(fract(w), lay.x), log2(max(gr * float(textureSize(leaf_a, 0).x), 1.0))) : texture(leaf_a, vec3(w, lay.x), -0.5); float al = c.a, fk = 1.0;
		if (kern) { if (al < 0.22) c.rgb = vec3(0.030, 0.048, 0.014); fk = 0.62 + 0.5 * al; }      // Kern der Hecke: geschlossen, in den Luecken dunkles Laub
		else {
			// Blaetter kleiner als ein Bildpunkt: Zweigbueschel von rund 15 cm, sonst werden ferne Kronen zu glatten Karten
			float fm = smoothstep(0.0038, 0.0100, gr); if (fm > 0.01) { float gb = veg_hash(floor(UV * 17.0 + vc.g * 91.0)); al *= mix(1.0, 0.16 + 1.72 * gb, fm); fk = mix(1.0, 0.62 + 0.76 * gb, fm); }
			if (al < 0.5) discard; }
		float ao = vc.r * mix(1.0, inst.w, 0.35) * 0.74; hell_ = mix(0.20, 0.72, smoothstep(0.25, 0.95, vc.r)) * mix(0.55, 1.0, inst.w) * (kern ? 0.7 : 1.0); c.rgb *= (0.86 + 0.28 * vc.g) * fk * (0.72 + 0.56 * inst.y) * vec3(1.0 + (inst.x - 0.5) * 0.55, 1.0, 1.0 - (inst.x - 0.5) * 0.45);
		ALBEDO = c.rgb * mix(0.62, 1.0, ao); AO = 0.24 + 0.76 * ao; AO_LIGHT_AFFECT = 0.75; BACKLIGHT = c.rgb * vec3(1.35, 1.45, 0.55) * (0.35 + 0.65 * ao);
	} else {
		vec3 c = texture(bark_a, vec3(UV, lay.x)).rgb; float hell = max(step(abs(lay.x - 2.0), 0.4), step(abs(lay.x - 5.0), 0.4)); c *= mix(0.80, 0.92, hell) * (0.80 + 0.4 * inst.y);
		ALBEDO = c * mix(1.0, 0.55, wetness); AO = vc.r * inst.w; AO_LIGHT_AFFECT = 0.8; hell_ = 0.8; BACKLIGHT = vec3(0.0);
	}
	ROUGHNESS = 1.0; SPECULAR = 0.1; }
}
// Schlichtes Licht: umlaufend, dazu Gegenlicht durchs Blatt. Die Sonne wirft auf das Laub keinen Schatten, darum etwas gedaempft
void light() {
	float nl = dot(NORMAL, LIGHT), leaf = step(0.001, BACKLIGHT.g), u = clamp((nl + 0.38) / 1.38, 0.0, 1.0); float v = clamp(dot(VIEW, -LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += (mix(max(nl, 0.0), u * (0.55 + 0.45 * u) * 0.98, leaf) + leaf * (v * v * v + 0.22 * clamp(0.3 - nl * 0.8, 0.0, 1.0)) * BACKLIGHT / max(ALBEDO, vec3(0.004))) * hell_ * ATTENUATION * LIGHT_COLOR / PI;
}
