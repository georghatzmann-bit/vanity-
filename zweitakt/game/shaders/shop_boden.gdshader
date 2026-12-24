shader_type spatial;
// Polierter Hallenboden (Moped-Shop): Beton mit Korn, Schnittfugen, leichten Wolken und Klarschicht. UV in Metern.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rausch : filter_linear_mipmap, repeat_enable;
uniform float lage = 11.0;                 // Kachel "beton"
uniform vec3 ton : source_color = vec3(.60, .595, .58);
uniform float fuge = 3.0;                  // Abstand der Schnittfugen in m
void fragment() {
	vec3 t = texture(farbe, vec3(UV / 2.71, lage)).rgb; vec3 r = texture(rausch, UV * .043).rgb; float f2 = texture(rausch, UV * .31 + .37).g; float k = texture(rausch, UV * 1.7).r;
	float grau = dot(t, vec3(.33)); vec3 a = ton * mix(.80, 1.18, clamp((grau - .16) * 2.6 + .1, 0.0, 1.0)) * (1.0 + ((r.r + r.b) - 1.0) * .30 + (f2 - .5) * .12);
	vec2 g = abs(fract(UV / fuge + .5) - .5) * fuge; float w = length(fwidth(UV)) * .7; float j = 1.0 - smoothstep(.004, .006 + w, min(g.x, g.y)); j *= clamp(.010 / max(w, .004), .0, 1.0);
	ALBEDO = mix(a, a * .28, j); ROUGHNESS = clamp(.13 + (r.g - .5) * .16 + (k - .5) * .08 + j * .5, .05, 1.0); SPECULAR = .62; METALLIC = 0.0; AO_LIGHT_AFFECT = .3;
}
