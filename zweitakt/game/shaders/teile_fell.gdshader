shader_type spatial;
// Fell aus Huellen (COLOR.b = Hoehe) und Straehnenkarten (COLOR.b = 1). Der Schweif folgt einer Kette aus 6 Punkten (Regie in bike_anbau.gd)
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;
uniform sampler2D haar : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 kette[6];
uniform float laenge = 0.0;                       // m; 0 = steif (Plueschwuerfel)
uniform vec3 wurzel : source_color = vec3(0.40, 0.20, 0.09);
uniform vec3 mitte : source_color = vec3(0.60, 0.27, 0.09);
uniform vec3 spitze : source_color = vec3(0.90, 0.86, 0.79);
uniform vec2 dichte = vec2(1.0);
uniform float weiss_ab = 0.80;                    // ab hier (0..1 der Laenge) helle Spitze
varying float lg;
varying float zufall;

void vertex() {
	lg = laenge > 0.0 ? clamp(-VERTEX.y / laenge, 0.0, 1.0) : 0.0; zufall = fract(sin(dot(floor(UV * 4.0), vec2(12.9, 78.2)) + VERTEX.x * 91.0) * 437.5);
	if (laenge > 0.0) {
		float f = lg * 5.0; int i = clamp(int(f), 0, 4); float t = f - float(i);
		vec3 a = kette[max(i - 1, 0)], b = kette[i], c = kette[i + 1], d = kette[min(i + 2, 5)];
		if (i == 0) { a = b * 2.0 - c; } if (i == 4) { d = c * 2.0 - b; }
		vec3 m = 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t);
		vec3 r = normalize(0.5 * ((c - a) + 2.0 * (2.0 * a - 5.0 * b + 4.0 * c - d) * t + 3.0 * (3.0 * b - a - 3.0 * c + d) * t * t) + vec3(0.0, -1e-5, 0.0));
		vec3 y = -r; vec3 x = normalize(cross(y, vec3(0.0, 0.0, 1.0) + vec3(0.0, 0.01, 0.0))); vec3 z = cross(x, y); mat3 q = mat3(x, y, z);
		vec3 aussen = q * vec3(VERTEX.x, 0.0, VERTEX.z); VERTEX = m + aussen + r * max(0.0, -VERTEX.y - laenge);
		NORMAL = normalize(mix(q * NORMAL, normalize(aussen + vec3(0.0, 1e-5, 0.0)), 0.85));                    // Fell als ein Koerper schattieren, nicht jede Straehne fuer sich
	}
}

void fragment() {
	bool karte = COLOR.b > 0.95; float a; float ton; float h = karte ? UV.y : COLOR.b;
	if (karte) { vec4 t = texture(haar, vec2(UV.x, clamp(UV.y, 0.01, 0.985))); a = t.b * 1.25; ton = t.a; }
	else { vec4 t = texture(haar, UV * dichte); float s = COLOR.b * 1.08; a = COLOR.b < 0.02 ? 1.0 : clamp((t.r - s) / max(fwidth(t.r), 0.05) + 0.5, 0.0, 1.0); ton = t.g; }
	float w = smoothstep(weiss_ab - 0.10, weiss_ab + 0.06, lg + (ton - 0.5) * 0.14);
	vec3 c = mix(mix(wurzel, mitte, smoothstep(0.05, 0.65, h)), mitte * 1.25, smoothstep(0.75, 1.0, h) * 0.6);
	c = mix(c, spitze * mix(0.45, 1.0, h), w); c *= mix(0.74, 1.18, ton); c = mix(c, c * 0.40, smoothstep(0.86, 0.94, ton) * 0.8 * (1.0 - w) * step(0.4, h));    // dunkle Grannenhaare
	if (!FRONT_FACING && laenge <= 0.0) { NORMAL = -NORMAL; }
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = c * mix(0.62, 1.0, h); ROUGHNESS = 0.62; SPECULAR = 0.22; RIM = 0.55; RIM_TINT = 0.7; BACKLIGHT = c * 0.75 * h;
	AO = mix(0.50, 1.0, h); ALPHA = a; ALPHA_SCISSOR_THRESHOLD = 0.32; ALPHA_ANTIALIASING_EDGE = 0.3; ALPHA_TEXTURE_COORDINATE = UV * 512.0;
}

// Weiches Licht: laeuft um den Schweif herum, scheint durch die Spitzen; der eigene Schattenwurf einzelner Straehnen wird nur gedaempft gezeigt
void light() {
	float a = LIGHT_IS_DIRECTIONAL ? mix(ATTENUATION, 1.0, 0.28) : ATTENUATION; float nl = dot(NORMAL, LIGHT); float w = clamp((nl + 0.55) / 1.55, 0.0, 1.0);
	float gegen = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0); float h = pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 18.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * a * (w * w * 0.95 + gegen * 0.35); SPECULAR_LIGHT += LIGHT_COLOR / PI * a * h * w * 0.05;
}
