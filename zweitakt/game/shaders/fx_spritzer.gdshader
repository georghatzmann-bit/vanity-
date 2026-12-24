shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// Aufschlag der Tropfen: kleine Kronen (art 0) und Ringe auf nassem Boden (art 1), immer dort, wo wirklich Boden/Dach/Bruecke ist
uniform sampler2D dach : filter_nearest, repeat_enable;
uniform vec4 dach_lage;
uniform float zeit; uniform float menge = 1.0; uniform float weite = 15.0; uniform vec3 licht = vec3(.3); uniform vec3 glanz = vec3(.4);
uniform vec3 lampe_pos; uniform vec3 lampe_dir; uniform float lampe_an = 0.0;
varying float al; varying float t; varying float art; varying float r0; varying vec3 li;
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() {
	art = COLOR.r; float dauer = art > .5 ? .55 : .24; float k = zeit / dauer + COLOR.g * 7.0; float n = floor(k); t = fract(k); r0 = COLOR.b; vec3 cam = CAMERA_POSITION_WORLD; vec2 id = vec2(COLOR.g * 913.0 + n * .37, COLOR.b * 517.0 - n * .73);
	vec2 z = vec2(h12(id), h12(id + 17.3)) * 2.0 * weite; vec2 p = mod(z - cam.xz + weite, 2.0 * weite) - weite + cam.xz; vec2 u = floor(p / dach_lage.y); ivec2 iu = ivec2(mod(u, vec2(dach_lage.x))); float h = texelFetch(dach, iu, 0).r; vec2 f = p / dach_lage.y - u - .5; ivec2 ix = ivec2(mod(u + vec2(sign(f.x), 0.0), vec2(dach_lage.x))), iz = ivec2(mod(u + vec2(0.0, sign(f.y)), vec2(dach_lage.x)));
	float hx = texelFetch(dach, ix, 0).r, hz = texelFetch(dach, iz, 0).r; float y = h + (abs(hx - h) < .35 ? (hx - h) * abs(f.x) : 0.0) + (abs(hz - h) < .35 ? (hz - h) * abs(f.y) : 0.0);
	al = step(h12(id + 5.1), menge) * step(y, cam.y + .2) * step(cam.y - 14.0, y); vec3 w = vec3(p.x, y + .012, p.y); float d = distance(w, cam); al *= smoothstep(weite, weite * .55, d); li = licht;
	if (lampe_an > .01) { vec3 l = w - lampe_pos; float ld = length(l); li += vec3(1.0, .93, .80) * smoothstep(.75, .95, dot(l / ld, lampe_dir)) / (1.0 + ld * ld * .04) * lampe_an * 1.4; }
	vec3 q; if (art > .5) q = w + vec3(UV.x - .5, 0.0, UV.y - .5) * mix(.03, .22 + .16 * r0, sqrt(t)); else { float s = mix(.05, .11, r0); vec3 v = normalize(vec3(cam.z - w.z, 0.0, w.x - cam.x)); q = w + v * (UV.x - .5) * s * 1.6 + vec3(0.0, (1.0 - UV.y) * s, 0.0); }
	VERTEX = (VIEW_MATRIX * vec4(q, 1.0)).xyz; if (al < .01) VERTEX = vec3(0.0, 0.0, 10.0);
}
void fragment() {
	float a = 0.0; if (art > .5) { float r = length(UV - .5) * 2.0; a = smoothstep(.80, .92, r) * smoothstep(1.0, .94, r) * (1.0 - t) * .55 + smoothstep(.45, .55, r) * smoothstep(.68, .58, r) * (1.0 - t) * .22; ALBEDO = glanz; }
	else { vec2 u = vec2(UV.x - .5, 1.0 - UV.y); for (int i = 0; i < 6; i++) { float f = float(i); float w = (h12(vec2(f, r0 * 91.0)) - .5) * 1.5; float v = .9 + .9 * h12(vec2(f + 3.0, r0 * 57.0)); vec2 c = vec2(w * t * .62, v * t - 1.75 * t * t); a = max(a, smoothstep(.055, .02, length(u - c) * mix(1.0, 1.6, h12(vec2(f, 8.0))))); } a = max(a, smoothstep(.11, .0, abs(length(u * vec2(1.0, 2.2)) - .1 - t * .4)) * (1.0 - t) * step(0.0, u.y) * .55); a *= (1.0 - t * t) * .62; ALBEDO = li; }
	ALPHA = a * al; if (ALPHA < .004) discard;
}
