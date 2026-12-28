uniform sampler2D kennz : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D folie : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
void vertex() { dat = DATEN; bits = int(dat.z + 0.5); ort = VERTEX; wn = NORMAL; }
void fragment() {
	int m = clamp(int(UV2.x + 0.5), 0, 35); int k = int(UV2.y + 0.5);
	vec4 s = STOFF[m]; vec2 mc = METALL[m]; vec3 a = s.rgb; float r = s.a, me = mc.x, cc = mc.y; float ao = COLOR.r; float sp = 0.5; vec3 em = vec3(0.0);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float zuf = dat.w; bool lack = false; float l_met = 0.0, l_hell = 0.0;
	if (m == 0) {
		vec4 l = LACK[clamp(int(dat.x + 0.5), 0, 23)]; a = l.rgb; lack = true; l_met = l.w; l_hell = smoothstep(0.28, 0.52, max(l.r, max(l.g, l.b))) * smoothstep(0.7, 0.2, l.w);          // 1 = weiss, creme, gelb ohne Metallic
		// Metallplaettchen: nur aus der Naehe einzeln sichtbar, sonst Farbkipp zum Rand
		vec3 q = ort * 420.0; vec2 u = abs(wn.y) > 0.6 ? q.xz : (abs(wn.x) > 0.5 ? q.zy : q.xy); float px = length(fwidth(u)); float nah = 1.0 - smoothstep(0.3, 1.5, px); vec3 h = a_h3(floor(u));
		a *= mix(1.0, 0.66 + 0.58 * ndv, l.w); a *= 1.0 + l.w * nah * (h.z - 0.5) * 0.55; me = l.w * 0.45; r = mix(0.045, 0.12, l.w) + 0.045 * l_hell;
	} else if (m == 20) {                                  // Fuge: 5 mm schmal. Wird sie duenner als ein Bildpunkt, nimmt sie nur ihren Anteil ein, statt als gestrichelte Linie zu flimmern
		float px = max(length(dFdx(ort)), length(dFdy(ort))); float deck = clamp(0.0045 / max(px, 0.0001), 0.12, 1.0);
		if (UV2.y < 0.5) { vec4 l = LACK[clamp(int(dat.x + 0.5), 0, 23)]; a = mix(l.rgb * 0.55, a, deck); r = mix(0.45, r, deck); }
	} else if (m == 5 || m == 6) { a *= mix(1.05, 0.80, zuf) * mix(0.22, 1.0, ao * ao);      // Felgen: silbern, zur Nabe und zwischen den Speichen dunkel; Bremsstaub nur als Hauch
	} else if (m == 3) { sp = 0.16; a *= mix(0.55, 1.0, ao);      // Reifen: matter schwarzer Gummi
	} else if (m == 18) {
		float i = floor(dat.y + 0.5); vec2 c = vec2(mod(i, 6.0), floor(i / 6.0)); a = texture(kennz, (c + clamp(UV, 0.004, 0.996)) / vec2(6.0, 15.0)).rgb * 0.86;
		if (an(1) && ort.z > 0.0) em = a * 0.35;
	} else if (m == 19) { a = texture(folie, UV).rgb * 0.92; }
	else if (m == 23) { vec2 u = UV; if (mod(floor(dat.x + 0.5), 2.0) > 0.5) u += UV.y < 0.75 ? vec2(0.0, 408.0 / 2048.0) : vec2(208.0 / 2048.0, 0.0); a = texture(folie, u).rgb * 0.80; }
	else if (m == 32) {
		vec2 u = UV; if (k == 7 && zuf > 0.5) u.y += 100.0 / 2048.0; vec3 t = texture(folie, u).rgb; bool aktiv = k == 7 ? an(256) : (an(64)); a = vec3(0.01); r = 0.2;
		em = aktiv ? t * t * 5.0 * (k == 7 ? 1.0 : step(0.35, fract(TIME * 1.1))) : vec3(0.0);
	} else if (m == 34) {
		float f = a_rausch(ort * vec3(60.0, 90.0, 22.0)) * 0.6 + a_rausch(ort * vec3(160.0, 30.0, 170.0)) * 0.4; a *= 0.45 + 0.95 * f; float sch = smoothstep(0.012, 0.004, abs(abs(fract(UV.x * 1.2) - 0.5) - 0.24)); a = mix(a, vec3(0.05, 0.16, 0.30), sch * 0.7);
	} else if (m == 25) { a = mix(a, a_h3(vec2(floor(zuf * 997.0), 3.0)) * 0.35 + 0.02, 0.75); }
	else if (m == 35) { a = mix(a, vec3(0.32, 0.22, 0.10), step(0.6, fract(zuf * 17.0))); }
	else if (m == 28 && false) { a = s.rgb; }
	em += leuchten(m, k, a, TIME + zuf * 0.7);
	if (m >= 12 && m <= 17) a *= 0.8;
	// Reifenprofil: Laengsrillen und Querlamellen (UV.x 0..2 quer, UV.y laengs)
	if (m == 3 && k == 3) { float x = (UV.x - 1.0) * 2.6; float ri = smoothstep(0.86, 0.96, abs(fract(x + 0.5) - 0.5) * 2.0); float ql = smoothstep(0.80, 0.95, abs(fract(UV.y * 2.4 + x * 0.35) - 0.5) * 2.0) * step(0.18, abs(fract(x) - 0.5)); float fern = 1.0 - smoothstep(0.2, 1.0, fwidth(UV.y) * 2.4); a *= 1.0 - 0.75 * max(ri, ql * 0.8 * fern); }
	// Staub: Die meisten Autos sind sauber (Waschanlage), nur am Schweller liegt ein Hauch. Etwa jeder achte Wagen ist richtig schmutzig, aber auch der nur unterhalb der Tuergriffe.
	float hoch = ort.y; if (hoch < 0.62 && (lack || m == 1 || m == 2 || m == 3 || m == 5 || m == 6 || m == 19 || m == 27 || m == 29 || m == 23 || m == 26)) {
		float dreck = smoothstep(0.84, 0.95, zuf); float n = a_rausch(ort * 6.0 + zuf * 40.0); float d = smoothstep(mix(0.34, 0.60, dreck), 0.12, hoch + (n - 0.5) * 0.16) * mix(0.10 + 0.08 * zuf, 0.55, dreck) * (0.7 + 0.6 * n);
		if (m == 3 || m == 5 || m == 6) d = 0.05 + 0.40 * dreck * n;
		a = mix(a, m == 3 ? vec3(0.045, 0.042, 0.038) : vec3(0.150, 0.138, 0.120), d); r = mix(r, 0.88, d); me *= 1.0 - d; cc *= 1.0 - d;
	}
	// Jeder Wagen anders gepflegt: etwa jeder vierte hat Staub auf Dach, Hauben und Heck, etwa jeder dritte matteren, etwas ausgeblichenen Lack. Regen waescht den Staub weg.
	if (lack) {
		float alt_ = smoothstep(0.62, 0.95, fract(zuf * 13.7)); r += 0.16 * alt_; a = mix(a, vec3(dot(a, vec3(0.30, 0.59, 0.11))) * 1.06, 0.22 * alt_); cc *= 1.0 - 0.30 * alt_;
		float st = smoothstep(0.70, 0.95, fract(zuf * 5.3)) * (1.0 - wetness);
		if (st > 0.01) { float lieg = max(smoothstep(0.35, 0.95, wn.y), 0.75 * smoothstep(0.55, 0.95, wn.z) * smoothstep(1.25, 0.70, ort.y)); float d = st * lieg * (0.16 + 0.26 * a_rausch(ort * vec3(3.5, 9.0, 2.2) + zuf * 31.0)); a = mix(a, vec3(0.200, 0.180, 0.150), d); r = mix(r, 0.80, d * 1.6); cc *= 1.0 - d; }
	}
	if (m != 8 && m != 9 && m != 20) { r = mix(r, min(r, 0.22), wetness * 0.6); if (m == 2 || m == 3 || m == 10 || m == 34) a *= 1.0 - 0.35 * wetness; }
	// Tuer- und Haubenfugen: Abstand zur Fugenmitte steht in COLOR.g (blender/autos.py). Dunkler 5-mm-Spalt mit runden Blechkanten. Wird er duenner als ein Bildpunkt, bleibt die Linie
	// einen Bildpunkt breit und wird blasser, statt gestrichelt zu flimmern. Ab 22 m blendet sie aus (die Stufe ab 34 m hat keine).
	float fd = COLOR.g * 0.050; vec2 fg = vec2(dFdx(fd), dFdy(fd)); vec3 ox = dFdx(ort), oy = dFdy(ort), vx = dFdx(VERTEX), vy = dFdy(VERTEX);
	if (COLOR.g < 0.995 && (lack || m == 1 || m == 2 || m == 19 || m == 23 || m == 29)) {
		float lx = length(ox), ly = length(oy); float px = clamp(length(fg), min(lx, ly) * 0.8, max(lx, ly) * 1.2); float hb = 0.0026; float w = max(hb, px * 0.65); float fern = 1.0 - smoothstep(22.0, 33.0, length(VERTEX));
		float spalt = (1.0 - smoothstep(w - px * 0.55, w + px * 0.55, fd)) * hb / w * fern; float rand = (1.0 - smoothstep(hb, hb + 0.0055, fd)) * (1.0 - smoothstep(0.0015, 0.0055, px));
		vec3 r1 = cross(vy, NORMAL), r2 = cross(NORMAL, vx); float det = dot(vx, r1); vec3 zu = (r1 * fg.x + r2 * fg.y) * sign(det) / max(abs(det), 1e-12); NORMAL = normalize(NORMAL - zu / max(length(zu), 0.3) * rand * 0.75);
		a = mix(a, vec3(0.004), spalt); me *= 1.0 - spalt; cc *= 1.0 - spalt; r = mix(r, 0.9, spalt); sp *= 1.0 - spalt; ao *= 1.0 - 0.5 * spalt;
	}
	// SPIEGELUNG IM KLARLACK. Das Spiegelbild des Himmels (sky.gd) ist unter dem Horizont nur halb so dunkel wie die Strasse neben dem Wagen, und das Umgebungslicht (rund 0,5) nimmt die Haelfte weg:
	// darum sah der Lack aus wie Knete. Hier zaehlt, wohin der gespiegelte Blick geht: oben heller Himmel mit Wolken, dicht ueber dem Horizont Haeuser und Baeume als welliger Rand, darunter dunkle Strasse.
	// Bewusst ohne CLEARCOAT: Die Engine deckelt ihn bei 4 % (darueber wird Metallic-Lack schwarz) und rechnet ihn als zweite Schicht extra. SPECULAR 1,0 = 16 % von vorn, zum Rand hin von selbst mehr.
	// HELLER LACK (l_hell): Weiss leuchtet selbst so hell, dass man darin in echt nur einen weichen Verlauf sieht, keine harte Kante und keine einzelnen Wolken. Hart gespiegelt sah jede kleine Woelbung aus wie eine Delle.
	if (cc > 0.01) {
		vec3 rw = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz; float rand_ = 0.01 + (0.12 - 0.09 * l_hell) * a_rausch(vec3(normalize(rw.xz + vec2(0.0001)) * 5.0, 3.0)); float hell = smoothstep(rand_ - 0.04 - 0.09 * l_hell, rand_ + 0.05 + 0.09 * l_hell, rw.y);
		sp = mix(sp, mix(0.30, mix(1.18 - 0.16 * l_hell, 0.46, smoothstep(0.30 - 0.12 * l_hell, 0.60 + 0.06 * l_hell, rw.y)), hell), cc);          // steil nach oben (dort steht mittags die Sonne) weniger, sonst ueberstrahlt der Sonnenfleck das halbe Auto
		if (lack) {
			float nv = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0); float f0 = 0.16 * sp * sp; float fr = f0 + (1.0 - f0) * nv * nv * nv * nv * nv;          // was der Klarlack spiegelt, kommt nicht mehr bei der Farbe an
			a *= (1.0 - 0.9 * fr) * mix(0.68 + 0.10 * l_hell, 1.0, hell) * mix(0.82, 1.0, smoothstep(0.15, 0.75, ort.y)) * mix(1.0, mix(0.60, 1.10, smoothstep(-0.35, 0.40, rw.y)), 0.25 + 0.75 * l_met);
		}
	}
	ALBEDO = a * mix(0.55, 1.0, ao); METALLIC = me; ROUGHNESS = r; SPECULAR = sp * smoothstep(0.0, 0.45, ao); AO = ao; AO_LIGHT_AFFECT = 0.25; EMISSION = em;
}
