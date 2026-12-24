shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Flamme aus dem Rohr. Karte dreht um die Rohrachse zur Kamera (Ursprung = Rohrende, lokale -Y... UV.y 0 = Rohr, 1 = Spitze)
// art 0 Fehlzuendung (gelb-orange, blauer Rand), 1 Nitro (blau mit Knoten), 2 Rakete (weissgelb), 3 Strahltriebwerk (fast farblos, Schockknoten)
uniform sampler3D rauschen : filter_linear_mipmap, repeat_enable;
uniform float staerke = 0.0; uniform int art = 0; uniform float laenge = .5; uniform float dicke = .12; uniform float zufall = 0.0; uniform float hell = 1.0;
varying float ff;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz, y = normalize(MODEL_MATRIX[2].xyz); vec3 to = normalize(CAMERA_POSITION_WORLD - o); ff = abs(dot(y, to)); float l = sqrt(max(1.0 - ff * ff, 0.0)); float L = laenge * (.35 + .65 * staerke), D = dicke * (.6 + .4 * staerke) * (1.0 + .45 * ff * ff);
	// Von hinten schaut man genau in die Flamme (Verfolgerkamera): dann zuengelt sie im Bild nach oben auf, statt zum Strich zu werden
	vec3 sd = y - to * dot(y, to), hoch = vec3(0.0, 1.0, 0.0) - to * to.y; sd = normalize(sd + hoch * .45 * (1.0 - l) + vec3(1e-4)); vec3 x = normalize(cross(sd, to)); float v = UV.y * 1.1 - .08;
	VERTEX = o + (y + sd * max(0.0, .60 - l)) * v * L + to * .03 * ff + x * (UV.x - .5) * 2.0 * D; MODELVIEW_MATRIX = VIEW_MATRIX;
}
void fragment() {
	float t = TIME; vec2 u = vec2((UV.x - .5) * 2.0, UV.y * 1.1 - .08); float n = textureLod(rauschen, vec3(u.x * .22 + zufall, u.y * .42 - t * (art == 0 ? 2.3 : 3.6), t * .55 + zufall), 0.0).r; float n2 = textureLod(rauschen, vec3(u.x * .5 + .3, u.y * .9 - t * 5.0, t * .8), 0.0).g; float v = max(u.y, 0.0);
	float br = (art == 0 ? mix(.30, .74, sqrt(v)) * (1.0 - v * v * .85) : art == 1 ? mix(.28, .40, v) * (1.0 - v * v) : mix(.36, .30, v) * (1.0 - v * .7)); float q = abs(u.x + (n - .5) * (art == 0 ? .75 : .34) * v) / max(br, .01); float d = 1.0 - q; d = d + (n - .5) * (art == 0 ? 1.5 : .85) * (.25 + v) - v * v * (art == 0 ? .55 : .35); d *= smoothstep(-.08, .02, u.y) * smoothstep(1.02, .7, v); float k = smoothstep(0.0, .35, d), kern = smoothstep(.35, 1.0, d) * (1.0 - v * .8);
	vec3 c; if (art == 0) c = mix(vec3(.16, .28, 1.0) * .8, vec3(1.0, .34, .05) * 2.4, smoothstep(.04, .3, v + n * .2)) * k + vec3(1.0, .72, .32) * 7.0 * kern;
	else if (art == 1) { float dia = pow(.5 + .5 * cos(v * 30.0 / (1.0 + v)), 4.0) * (1.0 - v); c = vec3(.08, .26, 1.0) * 3.4 * k * (.6 + .8 * n2) + vec3(.55, .80, 1.0) * 8.0 * kern * (.45 + dia); }
	else if (art == 2) c = vec3(1.0, .38, .08) * 4.0 * k + vec3(1.0, .84, .58) * 16.0 * kern; else { float dia = pow(.5 + .5 * cos(v * 36.0), 6.0) * (1.0 - v); c = vec3(.22, .30, .85) * 1.1 * k * n2 + vec3(1.0, .74, .50) * 6.0 * kern * dia; }
	ALBEDO = c * staerke * hell;
}
