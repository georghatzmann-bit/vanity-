shader_type spatial;
// Schachtwand hinter dem Sehschlitz des Aufzugs: läuft mit "weg" (m) vorbei. Beton, Träger, Kabel, alle 2,4 m eine Lampe.
render_mode cull_disabled, shadows_disabled, ambient_light_disabled;
uniform sampler2D rausch : filter_linear_mipmap, repeat_enable;
uniform float weg = 0.0;
uniform float an = 1.0;
varying vec2 p;
void vertex() { p = vec2(UV.x * .5, VERTEX.y); }
void fragment() {
	float z = p.y + weg; float q = mod(z, 2.4); vec3 r = texture(rausch, vec2(p.x * 1.3, z * .21)).rgb;
	vec3 a = vec3(.085, .080, .074) * (.55 + r.r * .9); float t = mod(z + 1.2, 2.4); a = mix(a, vec3(.055, .030, .022), step(t, .16)); a *= mix(.4, 1.0, smoothstep(.0, .05, abs(t - .16)));
	a = mix(a, vec3(.012), smoothstep(.012, .009, abs(p.x - .13)) + smoothstep(.012, .009, abs(p.x - .16)));
	float l = exp(-pow((q - .3) / .055, 2.0)) * smoothstep(.17, .10, abs(p.x - .25)); float h = exp(-abs(q - .3) * 2.6);
	ALBEDO = a; ROUGHNESS = .9; EMISSION = (a * h * vec3(1.0, .80, .52) * 9.0 + vec3(1.0, .82, .55) * l * 7.0) * an;
}
