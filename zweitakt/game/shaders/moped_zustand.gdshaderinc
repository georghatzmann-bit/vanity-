// ZUSTAND der Mopeds: Lage im Moped, Feintexturen, Staub, Spritzer, Oel, Rost, Abrieb, Selbstverdeckung der Spiegelung.
// Benutzt von moped_lack, moped_teil, moped_licht, moped_glas, moped_bild, moped_carbon. Texturen: blender/moped_material.py (tex/material.png).
// Einbau: im vertex()   ZUSTAND_VERTEX     (setzt zp, zn, Achsen, Masken)
//         im fragment() Zu z = zustand(COLOR.r, 1.0 - COLOR.g, normalize(zn), dFdx(zp), dFdy(zp));
// Laengen in mm in der Ruhelage des Mopeds: zp = (rechts, hoch ab Boden, vorwaerts). Raeder drehen sich: dort zaehlt der Abstand zur Achse.
const float L_GUSS = 0.0; const float L_LEDER = 1.0; const float L_GUMMI = 2.0; const float L_KRATZER = 3.0; const float L_RIEFEN = 4.0; const float L_LACK = 5.0; const float L_SCHMUTZ = 6.0; const float L_ABNUTZUNG = 7.0;
uniform sampler2DArray fein : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float schmutz : hint_range(0, 1) = 0.35;         // Strassendreck: sinkt beim Waschen
uniform float alter : hint_range(0, 1) = 0.30;           // Abnutzung: Steinschlag, Kantenabrieb, Rost, Kratzer
uniform vec3 dreck : source_color = vec3(0.34, 0.30, 0.245);   // trockener Schlamm (Spritzer, Fugen)
uniform vec3 staubfarbe : source_color = vec3(0.560, 0.545, 0.515);
uniform vec4 achsen = vec4(605.0, 285.0, -605.0, 285.0); // Vorder- und Hinterachse: vorwaerts, hoch (mm)
global uniform float wetness;
instance uniform vec4 lage : instance_index(8) = vec4(0.0, 0.0, 1.0, 0.0);   // Ruhelage: hoch, Tiefe (m), cos, sin um X; cos = sin = 0: Rad (setzt bike_visual.gd)
varying vec3 zp;
varying vec3 zn;
varying vec2 zm;                                          // CUSTOM0: Abrieb, Oel (-1..1), alte Netze 0
varying flat vec3 zr;                                     // Achsen des Mopeds in der Ansicht: rechts, hoch
varying flat vec3 zh;
varying flat float rad;                                   // 1 = Rad
#define ZUSTAND_VERTEX rad = abs(lage.z) + abs(lage.w) < 0.5 ? 1.0 : 0.0; { float lc = mix(lage.z, 1.0, rad); float ls = lage.w * (1.0 - rad); float lh = 1.0 - rad; zp = vec3(VERTEX.x, lc * VERTEX.y - ls * VERTEX.z + lage.x * lh, -(ls * VERTEX.y + lc * VERTEX.z + lage.y * lh)) * 1000.0; zn = vec3(NORMAL.x, lc * NORMAL.y - ls * NORMAL.z, -(ls * NORMAL.y + lc * NORMAL.z)); mat3 mv = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX); zr = normalize(mv * vec3(1.0, 0.0, 0.0)); zh = normalize(mv * vec3(0.0, lc, -ls)); zm = CUSTOM0.xy; }

vec2 ebene(vec3 p, int a) { return a == 0 ? p.zy : (a == 1 ? p.xz : p.xy); }       // Seite: vorwaerts/hoch, oben: rechts/vorwaerts, Stirn: rechts/hoch
vec3 hebe(vec2 d, int a) { return a == 0 ? vec3(0.0, d.y, d.x) : (a == 1 ? vec3(d.x, 0.0, d.y) : vec3(d.x, d.y, 0.0)); }
vec2 neigung(vec2 rg) { return vec2(rg.x * 2.0 - 1.0, 1.0 - rg.y * 2.0); }
vec3 in_sicht(vec3 d) { return d.x * zr + d.y * zh + d.z * cross(zh, zr); }

struct Zwei { vec4 t; vec3 n; };                          // Wert und Neigung (Moped-Achsen) einer Lage, von zwei Seiten aufgetragen
Zwei zwei(float l, vec3 p, vec3 dx, vec3 dy, vec3 n, float m) {
	vec3 a = abs(n); int ma = a.x > a.y ? (a.x > a.z ? 0 : 2) : (a.y > a.z ? 1 : 2); int mi = a.x < a.y ? (a.x < a.z ? 0 : 2) : (a.y < a.z ? 1 : 2); if (mi == ma) { mi = (ma + 1) % 3; } int me = 3 - ma - mi;
	vec4 x = textureGrad(fein, vec3(ebene(p, ma) * m + 0.37 * float(ma), l), ebene(dx, ma) * m, ebene(dy, ma) * m);
	vec4 y = textureGrad(fein, vec3(ebene(p, me) * m + 0.37 * float(me), l), ebene(dx, me) * m, ebene(dy, me) * m);
	vec2 w = clamp((vec2(a[ma], a[me]) - 0.5773) / 0.4227, vec2(0.0), vec2(1.0)); w /= max(w.x + w.y, 1e-4); if (a[ma] < 0.578) { w = vec2(0.5); }   // breiter Uebergang: keine sichtbare Naht auf runden Flaechen
	Zwei z; z.t = x * w.x + y * w.y; z.n = hebe(neigung(x.rg), ma) * w.x + hebe(neigung(y.rg), me) * w.y; return z;
}

struct Zu {
	float staub;      // Staubfilm 0..1
	float schlamm;    // Spritzer und Fugendreck 0..1
	float oel;        // Oelfilm 0..1
	float brems;      // Bremsstaub 0..1
	float kante;      // erhabene Kante unter 4 mm Radius, nur aus der Naehe
	float vornan;     // Steinschlagzone 0..1
	float unten;      // 1 am Boden, 0 ab 400 mm
	float px;         // mm je Bildpunkt
	vec4 s;           // Lage Schmutz fein
	vec4 w;           // Lage Abnutzung
	float grob;       // Rauschen 25-150 mm
	vec3 na;          // Neigung fuer spaetere Nutzung
};

Zu zustand(float ao, float fuge, vec3 n, vec3 dx, vec3 dy) {
	Zu z; z.px = max(length(dx), length(dy)); float r = length(zp.yz);
	float h = mix(zp.y, mix(250.0, 70.0, smoothstep(80.0, 260.0, r)), rad); float v = zp.z;
	z.unten = 1.0 - smoothstep(60.0, 400.0, h);
	z.s = vec4(0.5, 0.0, 0.5, 0.0); z.w = vec4(0.0, 0.0, 0.0, 0.5); z.grob = 0.5;
	float nah = 1.0 - smoothstep(3.0, 7.0, z.px);
	z.grob = zwei(L_ABNUTZUNG, zp + 113.0, dx, dy, n, 1.0 / 540.0).t.a;
	if (nah > 0.0) {
		z.s = mix(z.s, zwei(L_SCHMUTZ, zp, dx, dy, n, 1.0 / 117.0).t, vec4(nah));
		z.w = mix(z.w, zwei(L_ABNUTZUNG, zp + 41.0, dx, dy, n, 1.0 / 103.0).t, vec4(nah));
	}
	// Kanten: Kruemmung aus den Ableitungen der Netznormalen (1/mm)
	vec3 nx = dFdx(zn); vec3 ny = dFdy(zn); float k = (dot(nx, dx) + dot(ny, dy)) / (dot(dx, dx) + dot(dy, dy) + 1e-5);
	z.kante = smoothstep(0.10, 0.50, k) * (1.0 - smoothstep(0.55, 1.7, z.px));
	// Staubfilm: von unten, auf waagerechten Flaechen, hinter dem Vorderrad, in Ecken
	float fest = 1.0 - rad;
	float hinterrad = fest * smoothstep(-560.0, -330.0, v - achsen.x) * (1.0 - smoothstep(-300.0, -120.0, v - achsen.x)) * (1.0 - smoothstep(260.0, 520.0, h));
	float heck = fest * (1.0 - smoothstep(-60.0, 40.0, v - achsen.z)) * (1.0 - smoothstep(380.0, 700.0, h));
	float oben = max(n.y, 0.0); oben *= oben;
	float nest = clamp(fuge * 1.5 + (1.0 - ao) * 0.45 - 0.10, 0.0, 1.0) + clamp(-zm.y, 0.0, 1.0);
	float deck = z.unten * mix(1.05, 0.70, rad) + oben * fest * (0.22 + 0.55 * z.unten) + hinterrad * 0.32 + heck * 0.28 + nest * 0.55 * (0.30 + z.unten);
	float wolke = mix(0.25 + 0.35 * rad, 1.80 - 0.45 * rad, smoothstep(0.15, 0.85, z.s.r * 0.55 + z.grob * 0.45));
	float lauf = mix(1.0, smoothstep(0.10, 0.75, z.s.b) * 1.25, 0.65 * smoothstep(0.35, 0.0, abs(n.y)) * fest);
	z.staub = clamp(deck * schmutz * wolke * lauf, 0.0, 0.92);
	// Spritzer: Tropfen aus Schlamm, dicht hinter den Raedern
	float zone = clamp(z.unten * 0.55 + hinterrad * 0.75 + heck * 0.65 + rad * smoothstep(190.0, 260.0, r) * 0.3, 0.0, 1.3) * mix(0.5, 1.4, z.grob);
	float t = 1.02 - zone * schmutz * 1.05; z.schlamm = smoothstep(t, t + 0.05, z.s.g) * (0.55 + 0.45 * z.s.r);
	z.schlamm = max(z.schlamm, smoothstep(0.34, 0.95, fuge * (0.65 + 0.7 * z.s.r)) * clamp(schmutz * 1.9, 0.0, 1.0) * mix(0.55, 1.0, z.unten));
	// Oel: Motorraum und Kettenseite von selbst, sonst nach Maske
	vec2 q = vec2(v + 35.0, h - 255.0) / vec2(210.0, 120.0); float motor = fest * exp(-dot(q, q) * 1.1);
	z.oel = clamp(motor * (fuge * 1.5 + (1.0 - ao) * 0.55 - 0.12) * (0.35 + alter) + clamp(zm.y, 0.0, 1.0), 0.0, 1.0); z.oel = smoothstep(0.18, 0.62, z.oel * (0.55 + 0.9 * z.w.a) + z.oel * z.oel * 0.25);
	z.oel = max(z.oel, rad * (1.0 - smoothstep(13.0, 24.0, r)) * 0.55);
	// Bremsstaub: Naben und Ankerplatten
	float na = rad * (1.0 - smoothstep(88.0, 112.0, r)) + fest * (1.0 - smoothstep(86.0, 108.0, min(length(vec2(v, h) - achsen.xy), length(vec2(v, h) - achsen.zw))));
	z.brems = clamp(na * schmutz * 1.35 * mix(0.55, 1.35, z.s.r) * (0.75 + 0.6 * fuge), 0.0, 0.85);
	z.vornan = smoothstep(0.05, 0.75, n.z) * (1.0 - smoothstep(430.0, 760.0, h)) * fest;
	z.staub *= 1.0 - 0.25 * wetness; return z;
}

// Wie viel Prozent ein Staubfilm wirklich zudeckt: duenn kaum, dick fast alles
float deckend(float film) { return film * (0.16 + 0.84 * film); }
// Belag deckt einen Anteil c der Flaeche: darunter bleibt der Glanz, wie er ist, und verliert nur diesen Anteil (Chrom unter Staub spiegelt weiter)
void decken(inout vec3 a, inout float metall, vec3 belag, float c) {
	vec3 d = mix(a * (1.0 - metall), belag, c); vec3 f = a * metall * (1.0 - c); a = d + f; metall = clamp((f.r + f.g + f.b) / max(a.r + a.g + a.b, 1e-4), 0.0, 1.0);
}

// Rohre und Flaechen, die zur Mopedmitte spiegeln, sehen Motor und Rahmen statt Himmel (die Sonde kennt das Moped nicht)
float verdeckt(vec3 r, float ao) {
	float seite = sign(zp.x); float ri = -dot(r, zr) * seite; float ho = dot(r, zh); float aussen = smoothstep(55.0, 120.0, abs(zp.x)) * (1.0 - rad * 0.4);
	float h = 1.0 - smoothstep(560.0, 760.0, zp.y * (1.0 - rad) + rad * 280.0 + ho * 260.0);
	float o = 1.0 - 0.80 * smoothstep(0.08, 0.55, ri) * aussen * h * (0.65 + 0.35 * (1.0 - ao));
	if (ho < -0.02) {                                       // nach unten: der Boden unter dem Moped liegt im eigenen Schatten
		float t = mix(max(zp.y, 0.0), 200.0, rad) / -ho; float quer = abs(zp.x + dot(r, zr) * t); float lang = abs(mix(zp.z, 0.0, rad) + dot(r, cross(zh, zr)) * t);
		o *= 1.0 - 0.74 * (1.0 - smoothstep(110.0, 560.0, quer)) * (1.0 - smoothstep(650.0, 1050.0, lang)) * smoothstep(-0.02, -0.25, ho);
	}
	return o;
}
// Verschattung fuer Spiegelungen (Lagarde): glatte Flaechen verlieren weniger, streifender Blick mehr
float glanz_ao(float ao, float ndv, float rauh) { return clamp(pow(ndv + ao, exp2(-16.0 * rauh - 1.0)) - 1.0 + ao, 0.0, 1.0); }
// Feine Neigungen, die kleiner als ein Bildpunkt werden, gehen in die Rauheit (kein Flimmern)
float mehr_rauh(float rauh, float neig, float welle, float px) { float f = clamp(px / welle, 0.0, 1.0); float a = rauh * rauh; return pow(a * a + 2.0 * neig * neig * f * f, 0.25); }
// Relief aus einer Hoehe in mm (Klebekante, Lackabplatzer)
vec3 relief(vec3 n, vec3 p, float hoehe) {
	vec3 px = dFdx(p); vec3 py = dFdy(p); vec3 r1 = cross(py, n); vec3 r2 = cross(n, px); float det = dot(px, r1); float h = hoehe * 0.001;
	return normalize(abs(det) * n - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2));
}
