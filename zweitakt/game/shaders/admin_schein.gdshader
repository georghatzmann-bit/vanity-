shader_type spatial;
render_mode diffuse_burley, cull_disabled, shadows_disabled;
// GELDSCHEINE im Geldregen (fx/admin_geldregen.gd). Die ganze Bewegung rechnet die Grafikkarte: Der Knoten steht dort, wo der Schein landet, der Flug liegt darueber.
// INSTANCE_CUSTOM = (Startzeit s, Fallzeit s, Zufall 0..1, Zeit des Einsammelns oder 0)   COLOR = (Bild in der Vorlage 0..4 / 8, Fallhoehe / 40, Art: 0 schaukelt, 1 ueberschlaegt sich, weg ab / 512)
uniform sampler2D bild : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float jetzt = 0.0;
uniform vec3 ziel = vec3(0.0);      // dahin fliegt ein eingesammelter Schein
uniform float leucht = .03;         // nachts etwas heller, sonst sieht man sie nicht
uniform vec3 luft = vec3(0.0);
varying flat float nr;
varying float bieg;
void vertex() {
	float t = jetzt - INSTANCE_CUSTOM.x, T = INSTANCE_CUSTOM.y, z = INSTANCE_CUSTOM.z, h = COLOR.g * 40.0, weg = COLOR.a * 512.0; nr = floor(COLOR.r * 8.0 + .5);
	float da = step(0.0, t), u = clamp(t / T, 0.0, 1.0), w = z * 6.2832, rest = max(T - t, 0.0), auf = 1.0 - smoothstep(0.0, .55, T - t);          // auf = 1: liegt
	float om = mix(3.1, 5.2, fract(z * 7.31)); float roll, x_, y_, nick;
	if (COLOR.b < .5) {                      // schaukelt hin und her wie ein Blatt: flach langsam, auf der Kante schnell
		float A = mix(.75, 1.15, fract(z * 3.7)); float s = sin(om * rest); roll = A * cos(om * rest) * (1.0 - auf); x_ = .42 * A * s; y_ = .10 * (1.0 - cos(2.0 * om * rest)); nick = .35 * sin(om * .53 * rest + w) * (1.0 - auf);
	} else {                                 // ueberschlaegt sich um die lange Achse und segelt dabei zur Seite weg; landet immer flach
		float n = max(1.0, floor(T * om * 1.7 / 3.14159)); roll = 3.14159 * n * (1.0 - u) * 1.0; x_ = .55 * rest + .10 * sin(2.0 * roll); y_ = .07 * sin(2.0 * roll); nick = .25 * sin(om * .4 * rest + w) * (1.0 - auf);
	}
	float gier = rest * mix(-1.3, 1.3, fract(z * 11.9)); float klein = 1.0 - smoothstep(weg - .5, weg, t); if (weg <= 0.0) klein = 1.0;
	float bw = .5 + .5 * sin(jetzt * 5.0 + w * 3.0); bieg = mix(sin(om * 1.3 * rest + w) * .05, .012 + .018 * bw * fract(z * 5.3), auf);
	vec3 p = VERTEX; float q = p.x / .20; p.y += bieg * q * q * mix(1.0, step(.4, fract(z * 9.1)) + .3, auf) + bieg * .5 * q;          // Papier ist nie ganz eben
	float c = cos(roll), s2 = sin(roll); p = vec3(p.x, p.y * c - p.z * s2, p.y * s2 + p.z * c); vec3 nn = vec3(0.0, c, s2);
	c = cos(nick); s2 = sin(nick); p = vec3(p.x * c - p.y * s2, p.x * s2 + p.y * c, p.z); nn = vec3(-nn.y * s2, nn.y * c, nn.z);
	c = cos(gier); s2 = sin(gier); p = vec3(p.x * c + p.z * s2, p.y, -p.x * s2 + p.z * c); nn = vec3(nn.x * c + nn.z * s2, nn.y, -nn.x * s2 + nn.z * c);
	vec3 seit = vec3(cos(w), 0.0, sin(w)); vec3 o = vec3(0.0, h * (1.0 - u) + y_ * (1.0 - auf), 0.0) + seit * x_ * (1.0 - auf * auf);
	vec3 wo = (MODEL_MATRIX * vec4(p * klein, 1.0)).xyz + o - luft * rest;
	if (INSTANCE_CUSTOM.w > 0.0) { float e = clamp((jetzt - INSTANCE_CUSTOM.w) / .26, 0.0, 1.0); vec3 m = MODEL_MATRIX[3].xyz + o - luft * rest; wo = mix(m, ziel, e * e) + (wo - m) * (1.0 - e * e); if (e >= 1.0) da = 0.0; }
	if (da < .5 || klein <= 0.0) wo = MODEL_MATRIX[3].xyz;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wo, 1.0)).xyz; NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * mat3(MODEL_MATRIX) * nn);
}
void fragment() {
	vec3 f = texture(bild, vec2(UV.x, (nr + UV.y) / 5.0)).rgb; ALBEDO = f * .92; ROUGHNESS = .82; SPECULAR = .25; BACKLIGHT = f * .35; EMISSION = f * leucht; if (!FRONT_FACING) NORMAL = -NORMAL;
}
