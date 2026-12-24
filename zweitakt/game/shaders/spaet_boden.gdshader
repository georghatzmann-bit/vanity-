shader_type spatial;
// Öliger Betonboden der Spätschicht: glatt gelaufener Estrich, Ölflecken, feuchte Stellen, Reifenspuren, Kratzer. UV in Metern (x nach rechts, y vom Aufzug weg).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rausch : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lage = 11.0;
uniform vec3 ton : source_color = vec3(.47, .465, .455);
uniform sampler2D ao : hint_default_white, filter_linear, repeat_disable;            // Kontaktschatten aus blender/wz_spaetschicht.py, x -7..7, z -1.5..-12
uniform vec4 pfuetze[14];                                                                // x, z, Radius, Saat
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 p = lp.xz; vec3 t = texture(farbe, vec3(p / 2.71, lage)).rgb; vec3 r = texture(rausch, p * .061).rgb; vec3 m = texture(rausch, p * .27 + .31).rgb; vec3 f = texture(rausch, p * 1.9).rgb;
	float grau = dot(t, vec3(.33)); vec3 a = ton * mix(.72, 1.20, clamp((grau - .16) * 2.6 + .1, 0.0, 1.0)) * (1.0 + ((r.r + r.b) - 1.0) * .45 + (m.g - .5) * .22);
	float rau = .30 + (r.g - .5) * .22 + (f.r - .5) * .16;
	// Fugen alle 3,5 m
	vec2 g = abs(fract(p / 3.5 + .5) - .5) * 3.5; float w = length(fwidth(p)) * .7; float j = (1.0 - smoothstep(.004, .007 + w, min(g.x, g.y))) * clamp(.010 / max(w, .004), 0.0, 1.0);
	// Öl: gesetzte kleine Pfützen mit Tropfen daneben; frisch = fast schwarz und spiegelnd, Rand eingezogen und matt
	float oel = 0.0; float hof = 0.0;
	for (int i = 0; i < 14; i++) {
		vec4 q = pfuetze[i]; vec2 d = p - q.xy; float l = length(d); if (q.z <= 0.0 || l > q.z * 3.2) { continue; }
		float n = (texture(rausch, d * .11 / q.z + q.w).r - .5) * 1.5 + (texture(rausch, d * .34 / q.z + q.w * 1.7).g - .5) * .75; vec2 e = vec2(d.x * (1.0 + .35 * sin(q.w * 7.0)), d.y * (1.0 - .25 * sin(q.w * 7.0))); float k = length(e) / q.z + n;
		oel = max(oel, 1.0 - smoothstep(.72, .80, k)); hof = max(hof, 1.0 - smoothstep(.75, 1.5, k));
		for (int t = 0; t < 4; t++) { float w = q.w * 9.1 + float(t) * 2.17; vec2 z = vec2(cos(w), sin(w)) * q.z * (1.25 + .42 * fract(w * 3.3)); float rr = q.z * (.07 + .10 * fract(w * 5.7)); oel = max(oel, 1.0 - smoothstep(rr * .8, rr, length(d - z))); }
	}
	float alt = smoothstep(.52, .80, m.b * .7 + r.g * .4) * .30;
	a *= mix(vec3(1.0), vec3(.70, .65, .58), max(alt, hof * .8)); a = mix(a, vec3(.018, .014, .010), oel * .93); rau = mix(rau, .20 + .08 * f.b, oel);
	// feucht gewischter Glanz in grossen Wolken
	float nass = smoothstep(.50, .66, r.r * .6 + m.g * .45); rau = mix(rau, .16, nass * .75 * (1.0 - oel)); a *= mix(1.0, .80, nass * .6);
	// Reifenspur vom Aufzug zur Bühne, Schmutz am Rand
	float sp = exp(-pow((p.x + .05 * sin(p.y * 1.7)) / .055, 2.0)) * smoothstep(-5.2, -4.0, p.y) * (.35 + .65 * smoothstep(.35, .6, f.r)); a = mix(a, a * .42, sp * .8);
	float rand_ = smoothstep(.9, .0, min(7.0 - abs(p.x), min(-p.y - 1.55, p.y + 12.05))); a *= mix(1.0, .55, clamp(rand_, 0.0, 1.0) * (.5 + .5 * m.r)); rau = mix(rau, .75, clamp(rand_, 0.0, 1.0) * .7);
	float sch = texture(ao, vec2((p.x + 7.0) / 14.0, (p.y + 12.0) / 10.5)).r; a *= mix(1.0, sch, .75);
	AO = sch; ALBEDO = mix(a, a * .25, j); ROUGHNESS = clamp(rau + j * .5, .05, 1.0); SPECULAR = mix(.6, .30, oel); METALLIC = 0.0; AO_LIGHT_AFFECT = .55;
}
