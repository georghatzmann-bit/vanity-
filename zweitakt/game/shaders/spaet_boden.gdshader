shader_type spatial;
// Öliger Betonboden der Spätschicht: glatt gelaufener Estrich, Ölflecken, feuchte Stellen, Reifenspuren, Kratzer. UV in Metern (x nach rechts, y vom Aufzug weg).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rausch : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lage = 11.0;
uniform vec3 ton : source_color = vec3(.47, .465, .455);
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 p = lp.xz; vec3 t = texture(farbe, vec3(p / 2.71, lage)).rgb; vec3 r = texture(rausch, p * .061).rgb; vec3 m = texture(rausch, p * .27 + .31).rgb; vec3 f = texture(rausch, p * 1.9).rgb;
	float grau = dot(t, vec3(.33)); vec3 a = ton * mix(.72, 1.20, clamp((grau - .16) * 2.6 + .1, 0.0, 1.0)) * (1.0 + ((r.r + r.b) - 1.0) * .45 + (m.g - .5) * .22);
	float rau = .30 + (r.g - .5) * .22 + (f.r - .5) * .16;
	// Fugen alle 3,5 m
	vec2 g = abs(fract(p / 3.5 + .5) - .5) * 3.5; float w = length(fwidth(p)) * .7; float j = (1.0 - smoothstep(.004, .007 + w, min(g.x, g.y))) * clamp(.010 / max(w, .004), 0.0, 1.0);
	// Öl: viele kleine Flecken, um die Bühne herum mehr; Ränder weich, innen fast spiegelnd
	float um = exp(-pow((length(p - vec2(0.0, -6.3)) - 1.9) / 1.1, 2.0)); float oel = smoothstep(.62 - .10 * um, .78 - .08 * um, m.r * .62 + f.g * .30 + r.b * .16); float alt = smoothstep(.50, .74, m.b * .7 + r.g * .4) * .5;
	a *= mix(vec3(1.0), vec3(.62, .57, .50), alt); a = mix(a, a * vec3(.20, .17, .14), oel); rau = mix(rau, .09 + .05 * f.b, oel);
	// feucht gewischter Glanz in grossen Wolken
	float nass = smoothstep(.50, .66, r.r * .6 + m.g * .45); rau = mix(rau, .16, nass * .75 * (1.0 - oel)); a *= mix(1.0, .80, nass * .6);
	// Reifenspur vom Aufzug zur Bühne, Schmutz am Rand
	float sp = exp(-pow((p.x + .05 * sin(p.y * 1.7)) / .055, 2.0)) * smoothstep(-5.2, -4.0, p.y) * (.35 + .65 * smoothstep(.35, .6, f.r)); a = mix(a, a * .42, sp * .8);
	float rand_ = smoothstep(.9, .0, min(7.0 - abs(p.x), min(-p.y - 1.55, p.y + 12.05))); a *= mix(1.0, .55, clamp(rand_, 0.0, 1.0) * (.5 + .5 * m.r)); rau = mix(rau, .75, clamp(rand_, 0.0, 1.0) * .7);
	ALBEDO = mix(a, a * .25, j); ROUGHNESS = clamp(rau + j * .5, .05, 1.0); SPECULAR = .6; METALLIC = 0.0; AO_LIGHT_AFFECT = .3;
}
