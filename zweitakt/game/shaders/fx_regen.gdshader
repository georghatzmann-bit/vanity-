shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
// Regenfaeden: ortlos gerechnet (kein Partikelspeicher). Jeder Tropfen faellt in einem Kasten, der endlos um die Kamera kachelt.
// Daecher/Bruecken halten Regen ab: "dach" = Hoehenkarte aus Strahlen rund um die Kamera.
uniform sampler2D dach : filter_nearest, repeat_enable;
uniform vec4 dach_lage;               // x Zellen, y Zellgroesse
uniform vec3 kasten = vec3(17.0, 11.0, 17.0);
uniform vec3 fall;                    // aufsummierter Weg / Kasten (Umlauf bei 4)
uniform vec3 tempo_v;                 // Fallgeschwindigkeit inkl. Wind m/s
uniform vec3 kam_v;                   // Kameratempo m/s
uniform vec3 licht = vec3(.3);
uniform vec3 lampe_pos; uniform vec3 lampe_dir; uniform float lampe_an = 0.0;
uniform float menge = 1.0; uniform float breite = .0036; uniform float blende = .027;
varying float al; varying vec3 li;
void vertex() {
	vec3 b = CUSTOM0.xyz * .5 + .5; float art = COLOR.r; float v = 1.0 + floor(COLOR.g * 3.0) * .25; vec3 cam = CAMERA_POSITION_WORLD;
	float fern = step(.70, COLOR.r); vec3 ka = kasten * (1.0 + 2.4 * fern);      // ein Teil bildet den Regenvorhang dahinter
	vec3 p = b * ka + fract(fall * v / (1.0 + 2.4 * fern)) * ka; p = mod(p - cam + ka * .5, ka) - ka * .5 + cam; al = step(COLOR.b, menge);
	vec2 u = floor(p.xz / dach_lage.y); float h = texelFetch(dach, ivec2(mod(u, vec2(dach_lage.x))), 0).r; if (p.y < h) al = 0.0;
	vec3 rel = tempo_v * v - kam_v; vec3 s = rel * blende * mix(.7, 1.3, COLOR.b) * (1.0 + 1.1 * fern); vec3 q = p + s * (UV.y - .5); vec3 to = q - cam; float d = length(to); vec3 seite = normalize(cross(normalize(s), to / d)); float w = breite * mix(.6, 1.3, art) * (1.0 + 2.6 * fern); float mind = d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y) * 3.8; float ww = max(w, mind);
	q += seite * ww * (UV.x - .5); al *= pow(w / ww, .72) * smoothstep(.8, 2.1, d) * smoothstep(.52, .40, length((p - cam) / ka)) * mix(1.0, .62 * smoothstep(5.0, 9.0, d), fern); li = licht;
	if (lampe_an > .01) { vec3 l = p - lampe_pos; float ld = length(l); float k = smoothstep(.80, .95, dot(l / ld, lampe_dir)) / (1.0 + ld * ld * .05) * smoothstep(.3, 1.0, ld); li += vec3(1.0, .93, .80) * k * lampe_an * 2.2; }
	VERTEX = (VIEW_MATRIX * vec4(q, 1.0)).xyz; if (al <= .001) VERTEX = vec3(0.0, 0.0, 10.0); NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() { float x = abs(UV.x - .5) * 2.0; float a = (1.0 - x * x) * smoothstep(0.0, .25, UV.y) * smoothstep(1.0, .6, UV.y); ALBEDO = li * mix(1.0, 1.7, smoothstep(.4, .0, abs(UV.x - .38))); ALPHA = a * al * .60; }
