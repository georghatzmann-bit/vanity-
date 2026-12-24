shader_type particles;
render_mode keep_data, disable_force, disable_velocity;
// Gemeinsame Bewegung aller Effekt-Teilchen. Eingang ueber emit_particle: CUSTOM = (Lebenszeit s, Zufall, Wachstum, Bodenhoehe)
// Ausgang fuer die Zeichen-Shader: CUSTOM = (Alter 0..1, Zufall, Alter s, Groesse)
uniform float bremse = 1.2;        // Luftwiderstand 1/s
uniform float auftrieb = 0.0;      // m/s2 (negativ = Schwerkraft)
uniform float wind_an = 0.0;
uniform float wirbel = 0.0;        // m/s
uniform float prall = -1.0;        // Rueckprall am Boden, < 0 = keiner
uniform int form = 0;              // 0 Bildkarte, 1 Strich in Flugrichtung, 2 taumelndes Netz
uniform float strich = .02;        // Laenge je m/s
global uniform vec3 wind;
vec3 kr(vec3 p) { return vec3(sin(p.y * 1.7 + p.z * .9) + sin(p.z * 3.1 + 1.0) * .5, sin(p.z * 1.3 + p.x * 1.1) * .6, cos(p.x * 1.6 + p.y * .8) + sin(p.y * 2.9 + 2.0) * .5); }
float zf(uint n) { n = (n << 13u) ^ n; n = n * (n * n * 15731u + 789221u) + 1376312589u; return float(n & 0x7fffffffu) / 2147483647.0; }
void start() {
	USERDATA1 = vec4(CUSTOM.x, length(TRANSFORM[0].xyz), CUSTOM.z, CUSTOM.w); USERDATA2 = vec4(0.0, CUSTOM.y, 0.0, 0.0);
	uint s = NUMBER + RANDOM_SEED; USERDATA3 = vec4(zf(s) * 2.0 - 1.0, zf(s + 11u) * 2.0 - 1.0, zf(s + 23u) * 2.0 - 1.0, zf(s + 37u)); CUSTOM = vec4(0.0, CUSTOM.y, 0.0, USERDATA1.y);
}
void process() {
	float t = USERDATA2.x + DELTA; USERDATA2.x = t; float k = t / max(USERDATA1.x, .01); if (k >= 1.0) { ACTIVE = false; } else {
	vec3 p = TRANSFORM[3].xyz, v = VELOCITY; vec3 luft = wind * 3.5 * wind_an * smoothstep(0.0, .4, t); if (wirbel > 0.0) luft += kr(p * .9 + USERDATA3.xyz * 3.0 + t * .7) * wirbel * smoothstep(0.0, .5, t);
	v = mix(luft, v, exp(-bremse * DELTA)); v.y += auftrieb * DELTA; p += v * DELTA; float g = USERDATA1.w;
	if (prall >= 0.0 && p.y < g) { p.y = g; if (v.y < 0.0) { v.y *= -prall; v.xz *= .62; USERDATA2.z += 1.0; } }
	else if (prall < 0.0 && form == 0 && p.y < g + .05) { p.y = g + .05; v.y = max(v.y, 0.0); }
	VELOCITY = v; float s = USERDATA1.y;
	if (form == 0) { s *= 1.0 + USERDATA1.z * (1.0 - exp(-2.2 * k)) ; TRANSFORM[0].xyz = vec3(s, 0.0, 0.0); TRANSFORM[1].xyz = vec3(0.0, s, 0.0); TRANSFORM[2].xyz = vec3(0.0, 0.0, s); }
	else if (form == 1) { float l = length(v); vec3 y = l > .05 ? v / l : vec3(0.0, 1.0, 0.0); vec3 x = normalize(cross(y, abs(y.y) < .9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0))); TRANSFORM[0].xyz = x * s; TRANSFORM[1].xyz = y * max(l * strich, s); TRANSFORM[2].xyz = cross(x, y) * s; }
	else { float w = (3.0 + 14.0 * USERDATA3.w) * (USERDATA2.z > 2.5 ? 0.0 : 1.0); USERDATA2.w += w * DELTA; float a = USERDATA2.w; vec3 ax = normalize(USERDATA3.xyz + vec3(.001)); float c = cos(a), si = sin(a), oc = 1.0 - c; s *= 1.0 - smoothstep(.85, 1.0, k);
		TRANSFORM[0].xyz = vec3(oc * ax.x * ax.x + c, oc * ax.x * ax.y + ax.z * si, oc * ax.z * ax.x - ax.y * si) * s; TRANSFORM[1].xyz = vec3(oc * ax.x * ax.y - ax.z * si, oc * ax.y * ax.y + c, oc * ax.y * ax.z + ax.x * si) * s; TRANSFORM[2].xyz = vec3(oc * ax.z * ax.x + ax.y * si, oc * ax.y * ax.z - ax.x * si, oc * ax.z * ax.z + c) * s; }
	TRANSFORM[3].xyz = p; CUSTOM = vec4(k, USERDATA2.y, t, s); }
}
