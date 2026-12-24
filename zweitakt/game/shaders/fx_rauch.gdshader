shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled, ambient_light_disabled;
// Rauch/Staub/Feuer: Bildfolge aus echter Stroemungsrechnung mit 6 Lichtrichtungen -> Sonne, Scheinwerfer, Bremslicht und Flammen beleuchten den Qualm richtig
uniform sampler2D bild_a : filter_linear_mipmap, repeat_disable; uniform sampler2D bild_b : filter_linear_mipmap, repeat_disable;
uniform sampler2D tiefe : hint_depth_texture, repeat_disable, filter_nearest;
uniform float weich = .35; uniform float feuer = 0.0; uniform float durchlicht = 1.4; uniform vec3 himmel = vec3(.25); uniform vec3 erde = vec3(.1); uniform float nah = .9; uniform float anfang = 2.0; uniform float ende = 60.0;
varying vec4 ic; varying vec2 cs; varying vec4 l1; varying vec4 l2;
void vertex() {
	ic = INSTANCE_CUSTOM; float a = ic.y * 6.2832 + (fract(ic.y * 13.7) - .5) * 1.2 * ic.z; if (feuer > .5) a = (fract(ic.y * 13.7) - .5) * .9; cs = vec2(cos(a), sin(a)); float s = length(MODEL_MATRIX[0].xyz); vec2 q = VERTEX.xy * s; if (fract(ic.y * 7.3) > .5 && feuer < .5) q.x = -q.x;
	q = vec2(cs.x * q.x - cs.y * q.y, cs.y * q.x + cs.x * q.y); vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz; MODELVIEW_MATRIX = mat4(1.0); VERTEX = c + vec3(q, 0.0); NORMAL = vec3(0.0, 0.0, 1.0);
}
vec4 lese(sampler2D t, vec2 uv, float f) { float i = floor(f), k = f - i; vec2 a = vec2(mod(i, 8.0), floor(i / 8.0)), b = vec2(mod(i + 1.0, 8.0), floor((i + 1.0) / 8.0)); uv = clamp(uv, .006, .994); return mix(texture(t, (a + uv) / 8.0), texture(t, (b + uv) / 8.0), k); }
void fragment() {
	float f = clamp(mix(anfang, ende, feuer > .5 ? ic.x : pow(ic.x, .75)), 0.0, 62.0); vec4 a = lese(bild_a, UV, f), b = lese(bild_b, UV, f); l1 = vec4(a.rgb, b.r); l2 = vec4(b.g, b.b, b.a, 0.0); bool sp = fract(ic.y * 7.3) > .5 && feuer < .5; if (sp) l1.xy = l1.yx;
	float z = texture(tiefe, SCREEN_UV).r; vec4 w = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0); float dz = VERTEX.z - w.z / w.w; float al = a.a * COLOR.a * smoothstep(0.0, weich * clamp(ic.w * 1.2, .08, 1.0), dz) * smoothstep(nah * .25, nah, -VERTEX.z);
	al *= feuer > .5 ? 1.0 - smoothstep(.72, 1.0, ic.x) : smoothstep(0.0, .025, ic.x) * pow(1.0 - ic.x, 1.25); vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz; vec2 us = vec2(cs.x * up.x + cs.y * up.y, -cs.y * up.x + cs.x * up.y);
	float ob = mix(l1.w, l1.z, us.y * .5 + .5) * .7 + .3 * l2.y; float un = mix(l1.z, l1.w, us.y * .5 + .5); ALBEDO = COLOR.rgb; EMISSION = COLOR.rgb * (himmel * (.25 + .95 * ob) + erde * un * .6);
	if (feuer > .5) { float h = l2.z * (1.0 - smoothstep(.1, .85, ic.x) * .75) * 1.15; ALBEDO = vec3(.10, .09, .085); EMISSION = ALBEDO * himmel + (vec3(1.0, .30, .055) * smoothstep(.22, .62, h) * 2.2 + vec3(1.0, .62, .22) * smoothstep(.52, .95, h) * 6.5) * COLOR.rgb; }
	ALPHA = al; if (al < .003) discard;
}
void light() {
	vec3 l = LIGHT; l.xy = vec2(cs.x * l.x + cs.y * l.y, -cs.y * l.x + cs.x * l.y); vec3 p = max(l, vec3(0.0)), n = max(-l, vec3(0.0)); p *= p; n *= n; float k = l1.x * p.x + l1.y * n.x + l1.z * p.y + l1.w * n.y + l2.y * p.z + l2.x * n.z;
	float c = dot(-VIEW, LIGHT); float ph = .75 + durchlicht * pow(max(c, 0.0), 5.0) + .25 * c * c; DIFFUSE_LIGHT += k * ph * ATTENUATION * LIGHT_COLOR / PI * .95;
}
