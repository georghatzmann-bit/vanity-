shader_type spatial;
// Baeume/Buesche nah und mittel: Rinde + Blattkarten in einem Material (Texturfelder), Stufenwechsel je Baum mit Dither
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque;
#include "res://shaders/veg_licht.gdshaderinc"
#define VEG_STREU 0.13
global uniform vec3 wind;
global uniform float wetness;
uniform sampler2DArray leaf_a : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray leaf_n : hint_default_transparent, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray bark_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bark_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 lod = vec4(-2.0, -1.0, 60.0, 70.0);   // Einblenden von..bis, Ausblenden von..bis (m)
uniform vec3 cam_pos;
uniform float far_mix = 0.0;       // hoehere Stufen: kraeftigeres AO, weniger Flattern
varying flat vec4 inst;            // Farbton, Helligkeit, Phase, Beschattung
varying flat vec2 fade;            // Einblendgewicht, Ausblendgewicht
varying vec4 vc;
varying flat vec2 lay;
varying vec3 wpos;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz; float d = distance(root.xz, cam_pos.xz); inst = INSTANCE_CUSTOM; vec4 frei = floor(inst); float heb = floor(frei.z / 64.0) * 0.1, licht = mod(frei.z, 64.0) * 0.1; if (heb > 0.05) inst.xy -= frei.xy; inst.z -= frei.z; vc = COLOR; lay = UV2;
	fade = vec2(1.0 - smoothstep(lod.x, lod.y, d), 1.0 - smoothstep(lod.z, lod.w, d));
	if (fade.x >= 0.999 || fade.y <= 0.001) { VERTEX = root; }
	else {
		float hs = length(MODEL_MATRIX[1].xyz), h = max(VERTEX.y - root.y, 0.0), t = TIME + inst.z * 17.0;
		// Strasse freihalten (tools/bake_nature.py kronen_frei): Die Krone behaelt ihre runde Form. Nur was ueber die Fahrbahn haengt, hebt sich um das fehlende Stueck (heb) auf die lichte Hoehe,
		// Aeste und Laub gemeinsam und weich ansteigend. In den ganzen Teilen stehen: x Abstand Stamm bis Fahrbahn in halben Metern (0 = rundum frei, Baum mitten im Platz), y Richtung dorthin in Sechzehnteln, z lichte Hoehe in dm + 64 * heb in dm
		if (heb > 0.05) {
			float b = licht - heb, z1 = b + heb * 3.0;
			if (h < z1) {
				vec2 rel = VERTEX.xz - root.xz; float l = length(rel), a = frei.y * 0.392699, q = smoothstep(0.35, 1.1, l);
				float g = frei.x > 0.5 ? smoothstep(-1.4, 0.2, dot(rel, vec2(cos(a), sin(a))) - frei.x * 0.5) * q : max(q, step(0.5, lay.y));
				float n = mix(h, h < b ? licht - (b - h) * 0.4 : licht + (h - b) * 0.6667, g); VERTEX.y += n - h; h = n;
			}
		}
		vec2 w = wind.xz; float g = veg_gust(root.xz), s = length(w) * (0.35 + 1.15 * g);
		vec2 dir = w / max(length(w), 0.001);
		// Stamm biegt sich, Aeste schwingen, Blaetter zittern
		float bend = pow(h / 22.0, 1.7) * 0.42 * s; vec2 o = dir * bend * (0.75 + 0.45 * sin(t * 1.15 + root.x)) + vec2(-dir.y, dir.x) * bend * 0.28 * sin(t * 1.7);
		float a = COLOR.a * hs * s; float p1 = t * 2.1 + dot(VERTEX, vec3(0.55, 0.8, 0.47)); float p3 = p1 * 2.63 + root.z; VERTEX.y += (sin(p1) + 0.35 * sin(p3)) * a * 0.115; o += (vec2(sin(p1 * 0.83 + 1.3), cos(p1 * 0.91)) + 0.30 * vec2(cos(p3), sin(p3 * 1.1))) * a * 0.085;
		float p2 = TIME * (5.5 + COLOR.g * 3.0) + COLOR.g * 40.0; vec3 f = vec3(sin(p2), cos(p2 * 1.13), sin(p2 * 0.87 + 2.0)) * COLOR.b * (0.018 + 0.042 * s) * (1.0 - far_mix);
		VERTEX += f; VERTEX.xz += o;
	}
	wpos = VERTEX;
}

void fragment() {
	float dn = veg_ign(FRAGCOORD.xy);
	if (dn < fade.x || dn >= fade.y) discard;
	vec3 N = veg_nz(NORMAL); vec3 gn = veg_nz(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (lay.y > 0.5) {
		// Kern der Hecke (lay.y = 2): kein schwarzer Kasten, sondern Laub im Schatten. Dieselbe Blattkarte (Kachel 55 cm) mit Bueschelmuster, an den Kanten ausgefranst.
		// Er braucht die Buescheltrennung der Karten nicht und kostet darum nicht mehr als frueher.
		float kern = step(1.5, lay.y), kl = 0.5, al = 1.0, fk = 0.5, fm = 0.0; vec2 fn = vec2(0.0); vec4 c; vec3 n;
		if (kern > 0.5) {
			vec2 w = vec2(wpos.x + wpos.z, wpos.y + wpos.x * 0.35) * 1.8; vec2 gx = dFdx(w), gy = dFdy(w); vec3 luv = vec3(fract(w), lay.x); c = textureGrad(leaf_a, luv, gx * 0.7, gy * 0.7);
			float kn = veg_noise(w * 4.7); kl = kn * 0.58 + c.a * 0.36 + 0.03;
			if (kl < max(0.25, 0.66 * smoothstep(0.55, 0.10, abs(dot(gn, VIEW))))) discard;      // kleine Luecken: dahinter leuchtet das besonnte Laub der anderen Seite
			c.rgb = mix(vec3(0.044, 0.070, 0.020), c.rgb, smoothstep(0.2, 0.6, c.a)); fk = 0.10 + 0.80 * smoothstep(0.22, 0.80, kl); fn = (vec2(kl, kn) * 2.0 - 1.0) * 0.8; n = textureGrad(leaf_n, luv, gx, gy).rgb;
		} else {
		c = texture(leaf_a, vec3(UV, lay.x), -0.6); al = c.a;
		float lk = veg_noise(UV * 6.5 + vc.g * 57.0);      // Luecken in jeder Karte, jede anders: Himmel zwischen den Zweigen statt geschlossener Klumpen
		// Sobald einzelne Blaetter kleiner als ein Pixel werden, uebernehmen Bueschel von rund 3 Pixeln Groesse (sonst: glatte Kleckse)
		float upx = max(length(dFdx(UV)), length(dFdy(UV))); fm = smoothstep(0.0038, 0.0100, upx);
		if (fm > 0.01) {
			float z = clamp(log2(0.34 / max(upx, 1e-5)), 1.6, 6.0), z0 = floor(z); vec2 q0 = UV * exp2(z0) + vc.g * 57.0, q1 = UV * exp2(z0 + 1.0) + vc.g * 57.0; float zf = z - z0;
			float a1 = mix(veg_noise(q0), veg_noise(q1), zf), a2 = veg_noise(q0 + 23.0);
			float gb = veg_noise(UV * 15.0 + vc.g * 91.0); al *= mix(1.0, 0.08 + 1.85 * gb, fm * 0.9);      // Karte in Zweigbueschel von rund 15 cm aufloesen, damit keine Riesenblaetter stehen bleiben
			fk = smoothstep(0.12, 0.88, a1 * 0.55 + gb * 0.45); fn = (vec2(a2, gb) * 2.0 - 1.0) * fm; al *= mix(1.0, 0.36 + 1.30 * fk, fm); fk = mix(0.5, fk, fm); }
			al *= 1.0 - 0.85 * (1.0 - fm) * smoothstep(0.42, 0.26, lk); al = (al - 0.5) / max(fwidth(al), 0.0001) + 0.5;
			float gz = abs(dot(gn, VIEW)); if (al < 0.5 || dn * 0.24 > gz) discard;   // Karten von der Kante ausblenden
			n = texture(leaf_n, vec3(UV, lay.x)).rgb;
		}
		vec2 nxy = n.xy * 2.0 - 1.0;
		vec3 T = veg_nz(TANGENT), B = veg_nz(BINORMAL); if (!FRONT_FACING) N = -N;   // Godot dreht die Normale auf Rueckseiten um; Blaetter behalten die Kronennormale (wie im Fernbild)
		NORMAL = veg_nz(N * (1.0 - 0.45 * dot(nxy, nxy)) + (T * nxy.x + B * nxy.y) * (0.80 - 0.35 * far_mix) + (T * fn.x + B * fn.y) * 0.85);
		float zw = mix(0.34, 1.12, smoothstep(0.10, 0.92, n.b)); zw = mix(zw, 0.86, fm);      // Tiefe im Zweig selbst: Blaetter hinten/unten im Zweig liegen dunkler (sonst wirken grosse Karten flach)
		float ao = min(vc.r * zw, 1.0) * mix(1.0, inst.w, 0.35) ; ao = mix(ao, min((0.50 + 0.76 * vc.r) * (0.46 + 1.1 * kl), 1.0), kern); float v = (0.86 + 0.28 * vc.g) * (0.44 + 1.12 * fk);
		vec3 al3 = c.rgb * v * (0.72 + 0.56 * inst.y); al3 *= mix(vec3(1.0), vec3(1.0 + (inst.x - 0.5) * 0.55, 1.0, 1.0 - (inst.x - 0.5) * 0.45), 1.0); al3 *= mix(vec3(0.84, 0.93, 1.02), vec3(1.20, 1.09, 0.84), fract(vc.g * 7.31));      // jeder Zweig ein eigener Ton
		// Unter der Krone ist es dunkel, aber nie schwarz: Blaetter lassen Licht durch
		ALBEDO = al3 * mix(0.62, 1.0, ao); AO = 0.24 + 0.76 * ao; AO_LIGHT_AFFECT = 0.55; ROUGHNESS = mix(0.68, 0.34, wetness); SPECULAR = mix(0.12, 0.20, wetness); METALLIC = 0.0;
		BACKLIGHT = al3 * vec3(1.35, 1.45, 0.55) * (0.35 + 0.65 * ao);
	} else {
		vec3 c = texture(bark_a, vec3(UV, lay.x)).rgb; vec3 n = texture(bark_n, vec3(UV, lay.x)).rgb; vec2 nxy = (n.xy * 2.0 - 1.0) * 1.25;
		if (!FRONT_FACING) N = -N;
		// Grosse Struktur, die auch aus 10 bis 60 m zu sehen ist (die Rindentextur ist dort laengst glattgemittelt): Laengsrisse, Flecken, Flechten. Sonst sehen Staemme aus wie Betonpfosten
		float buche = step(abs(lay.x - 2.0), 0.4), hell = max(buche, step(abs(lay.x - 5.0), 0.4)); vec2 u1 = vec2(UV.x * 11.0, UV.y * 1.6);
		float ri = veg_noise(u1) * 0.62 + veg_noise(u1 * 2.3 + 17.0) * 0.38, fl = veg_noise(vec2(UV.x * 3.0 + 5.0, UV.y * 1.9 + inst.z * 9.0)), fl2 = veg_noise(vec2(UV.x * 6.0, UV.y * 4.3) + 31.0);
		c *= mix(mix(0.46, 1.12, smoothstep(0.25, 0.70, ri)), 0.90, hell); nxy.x += (veg_noise(u1 + vec2(0.35, 0.0)) - veg_noise(u1 - vec2(0.35, 0.0))) * 0.9 * (1.0 - hell);
		c = mix(c, vec3(0.085, 0.088, 0.072), buche * 0.55); c *= mix(1.0, 0.55 + 0.75 * smoothstep(0.22, 0.75, fl * 0.65 + fl2 * 0.35), mix(0.55, 1.0, buche)); c = mix(c, c * vec3(1.35, 1.40, 1.22), smoothstep(0.66, 0.80, fl2) * 0.5 * (1.0 - step(abs(lay.x - 8.0), 0.4)));
		vec3 T = veg_nz(TANGENT), B = veg_nz(BINORMAL); NORMAL = veg_nz(N * sqrt(max(1.0 - dot(nxy, nxy), 0.12)) + T * nxy.x + B * nxy.y);
		// Moos am Stammfuss und auf der Wetterseite, dunkler Erdansatz
		vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz; float m = smoothstep(0.55, 0.9, veg_noise(wpos.xz * 3.0 + wpos.y * 1.7) * 0.6 + 0.35 * wn.y + 0.25 * -wn.x + 0.35 * (1.0 - vc.r) + 0.10 * buche) * 0.62;
		c = mix(c, vec3(0.055, 0.075, 0.022) * (0.6 + n.b), m); c *= 0.80 + 0.4 * inst.y;
		ALBEDO = c * mix(1.0, 0.55, wetness); AO = n.b * vc.r * inst.w; AO_LIGHT_AFFECT = 0.5; ROUGHNESS = mix(0.93, 0.5, wetness); SPECULAR = 0.3; BACKLIGHT = vec3(0.0);
	}
}

#include "res://shaders/veg_lichtfn.gdshaderinc"
