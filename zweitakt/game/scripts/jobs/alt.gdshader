shader_type spatial;
// Alterung fuer Wracks und Scheunenfunde: zweite Lage ueber dem ganzen Moped. Rostnester auf Metall und Lack, Staub auf allem, was nach oben zeigt.
render_mode blend_mix, cull_back, depth_draw_never, diffuse_burley;
uniform float rost = .7;
uniform float staub = .7;
uniform int art = 0;                            // 0 = Teile-Material (Palettennummer in COLOR.a), 1 = Lack, 2 = Glas und Licht (nur Staub)
varying vec3 op;
varying float hoch;
varying flat float metall;

float h3(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) { vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y), mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1)), f.x), f.y), f.z); }

void vertex() {
	op = VERTEX; hoch = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y; VERTEX += NORMAL * .0004;
	int id = int(COLOR.a * 255.0 + .5); bool weich = (id >= 5 && id <= 8) || id == 12 || id == 15 || (id >= 16 && id <= 17) || (id >= 19 && id <= 23) || id == 26;      // Gummi, Kunststoff, Leder, Glas rosten nicht
	metall = art == 2 ? 0.0 : art == 1 ? .82 : weich ? 0.0 : (id == 0 || id == 3 || id == 9 || id == 14) ? 1.0 : (id == 1 || id == 2) ? .5 : .85;
}
void fragment() {
	float grob = n3(op * 17.0 + 3.1), mittel = n3(op * 58.0), fein = n3(op * 190.0);
	float rn = grob * .52 + mittel * .30 + fein * .18; float k = rost * metall;
	float r = smoothstep(.66 - k * .30, .80 - k * .26, rn) * step(.01, metall);
	float hof = smoothstep(.54 - k * .30, .78 - k * .26, rn) * .42 * metall;                             // Flugrost rund um die Nester
	vec3 rf = mix(vec3(.085, .030, .014), vec3(.30, .115, .032), smoothstep(.28, .74, mittel * .55 + fein * .45));
	float s = staub * (.20 + .72 * smoothstep(-.1, .85, hoch)) * (.62 + .55 * grob) * (.80 + .35 * fein);
	float a = clamp(max(max(r * .96, hof), s), 0.0, .97);
	ALBEDO = mix(mix(vec3(.265, .225, .170), rf, clamp(hof * 1.5, 0.0, 1.0)), rf, r); METALLIC = 0.0; ROUGHNESS = .94; SPECULAR = .22; ALPHA = a;
}
