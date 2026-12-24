shader_type canvas_item;
// Rundinstrument: dunkles Zifferblatt mit Glas, Tempo-Skala und Zeiger (Simson-Art), aussen das Drehzahlband. Quadrat, alles in Bruchteilen des Radius.
uniform float tempo = 0.;       // 0..1 der Skala
uniform float dreh = 0.;        // 0..1
uniform float rot = .82;        // Beginn roter Bereich
uniform float teile = 10.;      // grosse Teilstriche
uniform float unter = 2.;       // kleine je grossem
uniform float nitro = -1.;      // 0..1, -1 = keins
uniform float begrenzer = 0.;
uniform float nacht = 0.;
uniform vec4 akzent : source_color = vec4(1., .69, .125, 1.);
uniform vec4 schlecht : source_color = vec4(1., .35, .33, 1.);
uniform vec4 kalt : source_color = vec4(.36, .66, 1., 1.);
const float VON = 2.3562, WEIT = 4.7124; // Skala von links unten 270 Grad im Uhrzeigersinn
void mische(inout vec4 z, vec3 c, float a) { a = clamp(a, 0., 1.); z.rgb = mix(z.rgb, c, a / max(a + z.a * (1. - a), 1e-4)); z.a = a + z.a * (1. - a); }
void fragment() {
	vec2 p = (UV - .5) * 2.12; float r = length(p), e = fwidth(p.x) * .9; float w = mod(atan(p.y, p.x) - VON + 6.28318, 6.28318); float t = w / WEIT; vec4 z = vec4(0.);
	// Schatten und Scheibe
	mische(z, vec3(0.), smoothstep(1.06, .80, length(p - vec2(0., .03))) * .55);
	float s = smoothstep(e, -e, r - .985); vec3 blatt = mix(vec3(.046, .053, .066), vec3(.020, .024, .031), smoothstep(.0, .95, r)); blatt += .035 * smoothstep(.9, -.9, p.y) * smoothstep(.25, .9, r); mische(z, blatt, s * .93);
	// Drehzahlband
	float band = smoothstep(e, -e, abs(r - .895) - .040); float in_t = step(t, 1.); float seg = smoothstep(.0, .010, abs(fract(t * 40. + .5) - .5) / 40. * 5.6 - .0062 + .004);
	vec3 bf = mix(akzent.rgb, schlecht.rgb, step(rot, t)); float an = smoothstep(.0015, -.0015, t - dreh); float bl = 1. + begrenzer * .5 * sin(TIME * 60.);
	mische(z, mix(vec3(.17, .19, .23), schlecht.rgb * .42, step(rot, t)), band * in_t * seg * .8);
	float kopf = exp(-max(dreh - t, 0.) * 9.); mische(z, bf * bl * mix(.80, 1.18, kopf), band * in_t * an * seg);
	z.rgb += bf * exp(-abs(r - .895) * 17.) * in_t * an * (.12 + .20 * kopf) * bl;
	// Nitro innen unten
	if (nitro >= 0.) { float wn = (atan(p.x, p.y)) / .62; float tn = -wn * .5 + .5; tn = 1. - tn; float nb = smoothstep(e, -e, abs(r - .895) - .040) * step(abs(wn), 1.); mische(z, vec3(.17, .19, .23), nb * .8); mische(z, kalt.rgb * 1.1, nb * step(tn, nitro)); z.rgb += kalt.rgb * nb * step(tn, nitro) * .15; }
	// Skala
	float k = t * teile; float g = abs(fract(k + .5) - .5) / teile * WEIT * r; float kl = abs(fract(k * unter + .5) - .5) / (teile * unter) * WEIT * r; float ok = step(-.004, t) * step(t, 1.004);
	float tk = min(t, 1.5); ok = max(ok, step(6.2, w));
	mische(z, vec3(.90, .92, .95), smoothstep(e, -e, g - .0095) * smoothstep(e, -e, abs(r - .765) - .050) * ok);
	mische(z, vec3(.56, .60, .67), smoothstep(e, -e, kl - .0050) * smoothstep(e, -e, abs(r - .786) - .028) * ok);
	// Zeiger
	float a = VON + clamp(tempo, 0., 1.03) * WEIT; vec2 dir = vec2(cos(a), sin(a)), no = vec2(-dir.y, dir.x); float l = dot(p, dir), q = abs(dot(p, no)); float br = mix(.021, .0085, smoothstep(.40, .80, l));
	mische(z, vec3(0.), smoothstep(.03, -.01, abs(dot(p - vec2(.012, .02), no)) - br) * smoothstep(.40, .42, l) * smoothstep(.80, .78, l) * .5);
	float ze = smoothstep(e, -e, q - br) * smoothstep(.425 - e, .425 + e, l) * smoothstep(.795 + e, .795 - e, l); mische(z, akzent.rgb * mix(.78, 1.12, smoothstep(.42, .78, l)), ze);
	z.rgb += akzent.rgb * exp(-q * 30.) * smoothstep(.40, .75, l) * smoothstep(.86, .78, l) * (.10 + .16 * nacht);
	// Glasrand und Spiegelung
	mische(z, vec3(1.), smoothstep(e * 1.6, 0., abs(r - .972)) * (.10 + .16 * smoothstep(.4, -1., p.y)));
	float sp = smoothstep(.60, .59, length(p - vec2(-.18, -.62))) * smoothstep(.97, .95, r) * smoothstep(.1, -.9, p.y); z.rgb += .030 * sp;
	COLOR = vec4(z.rgb, z.a * COLOR.a);
}
