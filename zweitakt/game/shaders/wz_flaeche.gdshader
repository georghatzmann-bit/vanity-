shader_type spatial;
// Gemeinsames Material aller Wahrzeichen: Lage (Material) steht in COLOR.a, Farbton in COLOR.rgb, UV in Kacheln.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
global uniform float wetness;
global uniform float night;
uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rausch : filter_linear_mipmap, repeat_enable;
uniform vec4 pa[56];   // Kachel, Rauheit, Metall, Normalstaerke
uniform vec4 pb[56];   // Verstaerkung, Grossrauschen, Schmutz, frei
uniform vec4 pc[56];   // Leuchten Tag, Leuchten Nacht
uniform float innen = 0.0;
varying flat int lage;
varying vec3 mp;
varying vec3 mn;
void vertex() { lage = int(COLOR.a * 255.0 + .5); mp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; mn = NORMAL; COLOR.a = VERTEX.y; }
void fragment() {
	vec4 a = pa[lage]; vec4 b = pb[lage]; vec4 e = pc[lage];
	vec3 t = texture(farbe, vec3(UV, a.x)).rgb; vec4 n = texture(nra, vec3(UV, a.x));
	float oben = clamp(mn.y, 0.0, 1.0); float senk = 1.0 - smoothstep(.2, .6, abs(mn.y));
	vec2 q = mix(mp.xz, vec2(mp.x + mp.z, mp.y), senk);
	vec3 r = texture(rausch, q * .055).rgb; float r2 = texture(rausch, q * .31 + .37).g;
	vec3 alb = t * COLOR.rgb * b.x * (1.0 + b.y * ((r.b + r.g) - 1.0) * 1.6 + b.y * (r2 - .5) * .5);
	float rau = clamp(n.r * a.y, .04, 1.0);
	// Schmutzfahne ueber dem Boden und Laeufer
	float s = b.z * senk * (1.0 - innen) * smoothstep(1.5, 0.0, COLOR.a - r.g * 1.1 + .25) * step(-.6, COLOR.a);
	alb = mix(alb, alb * vec3(.50, .46, .40), clamp(s, 0.0, 1.0)); rau = mix(rau, .92, s * .6);
	// Regenfahnen an der Wand und Algenschleier an der Nordseite, beide nur, wo die Flaeche ueberhaupt Schmutz bekommt (pb.z)
	float lf = texture(rausch, vec2(q.x * .42, q.y * .03)).r; float alt = clamp(b.z, 0.0, 1.0) * senk * (1.0 - innen);
	alb *= 1.0 - .20 * alt * smoothstep(.50, .78, lf); alb = mix(alb, alb * vec3(.78, .84, .72), .45 * alt * smoothstep(.55, .95, -mn.z) * smoothstep(.40, .70, r.b));
	// Naesse
	float w = wetness * (1.0 - innen); float pf = smoothstep(.52, .72, r.r * .4 + r.b * .75) * oben * smoothstep(.985, .999, mn.y);
	float nass = w * mix(.45, 1.0, oben); alb *= mix(1.0, .58, nass * smoothstep(.25, .7, rau) * (1.0 - a.z)); rau = mix(rau, mix(.32, .05, pf), nass * .9);
	vec2 nn = (n.ag * 2.0 - 1.0) * a.w * (1.0 - .85 * w * pf); NORMAL_MAP = vec3(nn * .5 + .5, sqrt(max(0.0, 1.0 - dot(nn, nn))) * .5 + .5);
	ALBEDO = alb; ROUGHNESS = rau; METALLIC = a.z; SPECULAR = .5; AO = n.b; AO_LIGHT_AFFECT = .25;
	EMISSION = COLOR.rgb * t * mix(e.x, e.y * mix(1.0, mix(.22, .62, pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5)), step(5.0, e.y)), night);          // Milchglas der Platzleuchten (leucht_nacht): Mitte hell, Rand dunkler statt einer flachen weissen Scheibe
}
