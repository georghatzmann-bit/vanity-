shader_type spatial;
// Halme: jeder Halm wird im Vertexshader an seinem Weltstandort aufgebaut (Art, Hoehe, Farbe, Biegung, Wind). Netz: x/z = Platz im Feld, UV = (Seite, Laenge), UV2 = (Rang, Zufall)
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque;
#include "res://shaders/veg_flur.gdshaderinc"
uniform vec4 ring = vec4(-2.0, -1.0, 11.0, 15.0);
uniform float feld = 4.0;          // Kantenlaenge des Halmfeldes (m)
uniform float dichte = 1.0;
uniform float breit = 1.0;
uniform float abstand = 0.1;       // mittlerer Halmabstand (m)
varying vec3 farbe;
varying vec4 hv;                   // Laenge t, Seite, Art (0 Halm, 1 Aehre, 2 Grannen, 3 Raps, 4 Blatt breit), Durchlicht
varying flat float zuf;
varying vec3 seite;

void vertex() {
	vec3 o3 = MODEL_MATRIX[3].xyz; vec2 o = o3.xz; vec2 l = (VERTEX.xz - o) / feld - 0.5; float q = floor(veg_hash(floor(o / feld + 0.5) + 3.7) * 4.0);
	if (q > 2.5) l = vec2(-l.y, l.x); else if (q > 1.5) l = -l; else if (q > 0.5) l = vec2(l.y, -l.x);
	vec2 root = o + (l + 0.5) * feld; float t = UV.y, s = UV.x * 2.0 - 1.0, rang = UV2.x;
	float h1 = veg_hash(root * 7.13), h2 = veg_hash(root * 11.7 + 4.0), h3 = veg_hash(root * 5.31 + 9.0); root += (vec2(h1, h2) - 0.5) * abstand * 1.6;
	float d = distance(root, cam_pos.xz); float sicht = smoothstep(ring.x, ring.y, d) * (1.0 - smoothstep(ring.z, ring.w, d));
	vec4 k = stand(root); int art = int(k.g * 255.0 / 16.0 + 0.5); float rm = rand_m(root); bool frucht = art >= 4 && art <= 10;
	float D = k.b * dichte; float H = 0.0, w = 0.006, lean = 0.4, steif = 1.0; vec3 fu = vec3(0.05), sp = vec3(0.1); float typ = 0.0, y0 = 0.0, durch = 1.0; float dirz = h3 * 6.2831853; vec2 dir = vec2(cos(dirz), sin(dirz));
	if (art == 0 || rm < 0.02 || sicht < 0.004) { VERTEX = vec3(root.x, -900.0, root.y); farbe = vec3(0.0); hv = vec4(0.0); seite = vec3(1.0, 0.0, 0.0); }
	else {
		if (frucht) {     // Saatreihen in Bearbeitungsrichtung
			float a = k.a * 3.14159265; vec2 e = vec2(cos(a), sin(a)), n = vec2(-e.y, e.x); float r = art == 7 ? 0.75 : (art == 6 ? 0.30 : 0.15); vec2 g = vec2(dot(root, e), dot(root, n)); float ry = floor(g.y / r + 0.5) * r;
			if (art == 7) g.x = floor(g.x / 0.17 + 0.5) * 0.17;
			g.y = art == 7 ? ry : mix(g.y, ry, art == 8 ? 0.92 : 0.72); root = e * g.x + n * g.y;
			float fg = abs(mod(g.y, 18.0) - 9.0); if (art != 7 && (abs(fg - 0.9) < 0.17)) D *= 0.08;     // Fahrgassen
		}
		vec3 ton = wiesenton(root); float gr = veg_noise(root * 0.35) , fl = veg_noise(root * 2.3 + 31.0); float welk = step(0.90 - 0.10 * gr, h2);
		if (!frucht) { vec3 gn = vec3(0.058, 0.098, 0.026) * clamp(dot(ton, vec3(0.3, 0.6, 0.1)) / 0.079, 0.75, 1.45); ton = mix(ton, gn, smoothstep(0.74, 1.05, ton.r / max(ton.g, 0.001)) * (h1 + fl * 0.5 < 0.85 ? 0.82 : 0.22));
			float satt = (ton.g - min(ton.r, ton.b)) / max(ton.g, 0.001); ton = mix(ton, gn, (1.0 - smoothstep(0.42, 0.68, satt)) * 0.62); }      // auch trockene Raender behalten gruene Halme
		if (art == 1) { D = clamp(D * 1.9, 0.0, 1.0); H = mix(0.060, 0.125, h1) * (0.75 + 0.55 * k.a + 0.9 * smoothstep(0.66, 0.95, gr)); w = 0.0036 + 0.0026 * h2; lean = 0.18 + 0.62 * h2; sp = ton * mix(vec3(1.18, 1.22, 1.0), vec3(1.42, 1.34, 1.08), h1); fu = ton * 0.66; }      // Rasen: kurz, breitblaettrig, dicht
		else if (art == 2 || art == 11) {
			float hh = art == 2 ? mix(0.13, 0.50, k.a * 0.65 + 0.35 * fl) : mix(0.35, 0.78, k.a * 0.5 + 0.5 * fl); H = hh * (0.55 + 0.75 * h1); w = 0.0042 + 0.0030 * h2; lean = 0.45 + 1.15 * h2;
			sp = ton * mix(vec3(1.20, 1.32, 0.90), vec3(1.55, 1.38, 0.98), gr * 0.6 + 0.4 * h1); fu = ton * vec3(0.42, 0.46, 0.38);
			if (h3 < 0.48) { H *= 0.55; w *= 1.45; lean = 0.75 + 1.1 * h2; sp *= vec3(0.74, 0.80, 0.70); fu *= 0.8; }      // dichter Unterwuchs
			if (welk > 0.5) { sp = vec3(0.30, 0.235, 0.115); fu = vec3(0.10, 0.085, 0.04); }
			if (h3 > (art == 2 ? 0.968 : 0.955)) { H = hh * (1.25 + 0.65 * h1); w = 0.0085; lean = 0.18 + 0.25 * h2; typ = 1.0; sp = mix(vec3(0.26, 0.215, 0.105), vec3(0.20, 0.165, 0.09), h1); fu = ton * 0.8; }     // Bluetenhalme
		}
		else if (art == 3) { D *= 0.05 + 0.42 * smoothstep(0.42, 0.78, gr); H = mix(0.10, 0.34, h1); w = 0.0085; lean = 0.8 + 0.8 * h2; sp = mix(vec3(0.045, 0.082, 0.020), vec3(0.085, 0.105, 0.032), h2); fu = sp * 0.4; }
		else if (art == 4) { H = 0.90 * (0.92 + 0.14 * h1); w = 0.0088; lean = 0.10 + 0.14 * h2; typ = 1.0; steif = 0.75; sp = mix(vec3(0.46, 0.31, 0.115), vec3(0.52, 0.38, 0.17), h2); fu = vec3(0.22, 0.155, 0.065); }
		else if (art == 5) { H = 0.86 * (0.90 + 0.16 * h1); w = 0.0150; lean = 0.22 + 0.50 * h2; typ = 2.0; steif = 0.9; sp = mix(vec3(0.50, 0.35, 0.125), vec3(0.56, 0.42, 0.175), h2); fu = vec3(0.24, 0.17, 0.065); }
		else if (art == 10) { H = 0.72 * (0.90 + 0.16 * h1); w = 0.0088; lean = 0.10 + 0.22 * h2; typ = h3 > 0.45 ? 1.0 : 0.0; steif = 0.9; sp = mix(vec3(0.110, 0.165, 0.055), vec3(0.150, 0.195, 0.075), h2); fu = vec3(0.035, 0.066, 0.022); }
		else if (art == 6) { H = 1.22 * (0.80 + 0.28 * h1); w = 0.045; lean = 0.12 + 0.30 * h2; typ = 3.0; steif = 0.7; sp = mix(vec3(0.72, 0.56, 0.012), vec3(0.80, 0.68, 0.03), h2); fu = vec3(0.045, 0.082, 0.026); }
		else if (art == 7) { D *= 0.62; y0 = h1 * 0.13; H = 0.40 - 0.14 * h1; w = 0.024; lean = 0.95 + 0.8 * h2; typ = 4.0; steif = 0.55; dirz = floor(h3 * 2.0) * 3.14159 + k.a * 3.14159 + 1.57 + (h2 - 0.5) * 1.6; dir = vec2(cos(dirz), sin(dirz)); sp = mix(vec3(0.060, 0.128, 0.020), vec3(0.095, 0.165, 0.032), h2); fu = sp * 0.62; }      // Jungmais
		else if (art == 8) { H = 0.15 * (0.7 + 0.6 * h1); w = 0.0060; lean = 0.10 + 0.5 * h2 * h2; steif = 0.1; durch = 0.3; sp = mix(vec3(0.50, 0.395, 0.225), vec3(0.40, 0.30, 0.16), h2); fu = sp * 0.55; }
		else { D *= 0.05; H = 0.10; sp = ton; fu = ton * 0.5; }
		float an = clamp((D - rang) * 9.0 + 0.35, 0.0, 1.0) * step(rang, D) * sicht; if (!frucht) H *= mix(0.35, 1.0, smoothstep(0.02, 0.55, rm + (h2 - 0.5) * 0.25));
		H *= mix(0.25, 1.0, an); if (an < 0.004) H = 0.0;
		// Wuchsrichtung + Wind + Fahrspur -> ein gemeinsamer Biegevektor
		vec2 wv = wind.xz; float g = veg_gust(root); float fz = sin(TIME * (3.2 + 2.0 * h1) + h2 * 40.0 + dot(root, vec2(0.9, 0.7))) * (0.10 + 0.22 * g); vec2 b = dir * lean + steif * (wv * (0.18 + 0.75 * g) + vec2(-wv.y, wv.x) * fz) * min(H * 2.6 + 0.25, 1.2);
		vec3 dk = druck(root); b = mix(b, dk.xy * 1.75, dk.z); H *= 1.0 - 0.25 * dk.z;
		float th = clamp(length(b), 0.02, 2.4); vec2 bd = b / max(length(b), 0.001);
		float tl = t; if (typ > 0.5 && typ < 3.5) tl = typ < 1.5 ? (t < 0.3 ? t : mix(0.84, 1.0, smoothstep(0.3, 1.0, t))) : (typ < 2.5 ? (t < 0.3 ? t : mix(0.76, 1.0, smoothstep(0.3, 1.0, t))) : (t < 0.3 ? t : mix(0.66, 1.0, smoothstep(0.3, 1.0, t))));
		float a2 = th * tl; vec3 p = vec3(root.x, boden(root) - 0.02 + y0, root.y) + vec3(bd.x * (1.0 - cos(a2)), sin(a2), bd.y * (1.0 - cos(a2))) * H / th; vec3 tg = vec3(bd.x * sin(a2), cos(a2), bd.y * sin(a2));
		// Halme drehen sich teilweise zur Kamera, damit die Flaeche geschlossen wirkt; Mindestbreite gegen Flimmern
		vec3 cv = veg_nz(cam_pos - p); vec3 cr = veg_nz(cross(cv, tg) + 1e-4); vec3 zs = veg_nz(vec3(cos(h2 * 6.283), 0.0, sin(h2 * 6.283))); if (dot(zs, cr) < 0.0) zs = -zs; vec3 sv = veg_nz(mix(zs, cr, typ > 3.5 ? 0.25 : 0.62));
		float ww = (w * breit + d * 0.00075 + (art == 1 ? max(d - 4.0, 0.0) * 0.0014 : 0.0)) * 0.5;      // Rasen in der Ferne als breitere Buescheln, sonst scheint der Boden durch
		 float pr = typ < 0.5 ? (1.0 - pow(t, 1.8) * 0.9) * (0.75 + 0.5 * smoothstep(0.0, 0.35, t)) : (typ > 3.5 ? sin(min(t * 2.9 + 0.35, 3.1)) : (t < 0.45 ? 0.30 * min(1.0, 0.008 / w) + (d * 0.0001) / w : 1.0));
		p += sv * s * ww * pr; VERTEX = p; NORMAL = veg_nz(cross(sv, tg)); if (NORMAL.y < 0.0) NORMAL = -NORMAL; NORMAL = veg_nz(NORMAL + vec3(0.0, typ > 3.5 ? 0.5 : 0.9, 0.0)); seite = sv;
		float kopf = typ > 0.5 && typ < 3.5 ? smoothstep(0.30, 0.55, t) : t; float tief = frucht ? mix(0.22, 1.0, smoothstep(0.25, 0.95, tl + y0 * 0.5)) : mix(0.46, 1.0, pow(tl, 0.7)); if (art == 1) tief = mix(0.78, 1.0, t);
		farbe = mix(fu, sp, kopf) * (0.82 + 0.36 * h1) * tief * mix(1.0, 0.65, dk.z * 0.4); farbe *= 1.0 + 0.22 * (g - 0.4) * tl; hv = vec4(t, s, typ, durch * tief);
		// in der Ferne in den Bodenton uebergehen
		if (!frucht) farbe = mix(farbe, ton * (0.95 + 0.25 * t), smoothstep(30.0, 95.0, d) * 0.8);
		// Halm ohne Hoehe: ganz weg. Sonst bleibt ein Dreieck ohne Flaeche stehen, und beim Ueberblenden darueber wird die Farbe ungueltig (NaN). Ein einziger solcher Punkt
		// in der Aufnahme von moped_sonde.gd machte Lack, Helm und Jacke fuer Sekunden schwarz und gestreift (dev/test_nan.gd)
		if (H < 0.002) VERTEX = vec3(root.x, -900.0, root.y);
	}
	zuf = h1;
}

void fragment() {
	if (!(dot(abs(farbe), vec3(1.0)) + dot(abs(hv), vec4(1.0)) + dot(abs(seite), vec3(1.0)) + dot(abs(NORMAL), vec3(1.0)) < 100.0)) discard;      // Splitter von der Kante gesehen: ungueltige Werte nie ausgeben
	float s = hv.y, t = hv.x; vec3 c = max(farbe, vec3(0.0));
	if (hv.z > 2.5 && hv.z < 3.5 && t > 0.42) {      // Rapsblueten: lockere Traube
		vec2 g = vec2(s * 2.2, t * 7.0); vec2 f = fract(g + zuf * 9.0) - 0.5; if (dot(f, f) > 0.20) discard; c *= 0.8 + 0.5 * (0.25 - dot(f, f)) * 4.0; }
	else if (hv.z > 1.5 && hv.z < 2.5 && t > 0.45) {  // Gerste: Grannen
		float a = abs(s) * 6.0; if (abs(s) > 0.34 && (fract(a - t * 1.5) > 0.42)) discard; c *= 0.85 + 0.3 * step(abs(s), 0.34) * fract(t * 14.0); }
	else if (hv.z > 0.5 && hv.z < 1.5 && t > 0.45) c *= 0.72 + 0.45 * smoothstep(0.2, 0.8, abs(fract(t * 9.0 + abs(s) * 0.7) - 0.5) * 2.0);
	else c *= 0.90 + 0.20 * smoothstep(0.0, 0.25, abs(s)) ;                   // Mittelrippe
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;      // Godot dreht Rueckseiten um; Halme sollen beidseitig Himmelslicht bekommen
	vec3 sv = veg_nz((VIEW_MATRIX * vec4(seite, 0.0)).xyz); NORMAL = veg_nz(n + sv * s * 0.45);
	ALBEDO = c * mix(1.0, 0.72, wetness); ROUGHNESS = mix(0.62, 0.30, wetness); SPECULAR = mix(0.16, 0.24, wetness); AO = mix(0.62, 1.0, clamp(hv.w, 0.0, 1.0)); AO_LIGHT_AFFECT = 0.3; BACKLIGHT = max(c * vec3(1.15, 1.25, 0.50) * hv.w, vec3(0.002));
}
#include "res://shaders/veg_lichtfn.gdshaderinc"
