shader_type spatial;
render_mode cull_disabled;
// Tuch ueber einem verhuellten Moped (fx/admin_enthuellung.gd). weg 0 = liegt, 1 = weggezogen: erst folgt die Ecke am Griff, der Rest flattert hinterher
uniform vec3 farbe : source_color = vec3(.5, .02, .03); uniform float matt = .42; uniform float weg = 0.0; uniform float jetzt = 0.0; uniform vec3 griff = vec3(0.0, 1.1, 1.0);
void vertex() {
	float k = clamp(weg * 2.1 - distance(VERTEX, griff) * .38, 0.0, 1.0); k = k * k * (3.0 - 2.0 * k);
	vec3 z = griff + vec3(weg * 1.5, weg * weg * 7.5, weg * 5.0) + (VERTEX - griff) * mix(1.0, .45, k);
	float w = sin(jetzt * 9.0 + VERTEX.z * 5.0 + VERTEX.x * 3.0) * .17 + sin(jetzt * 14.0 + VERTEX.z * 11.0) * .06;
	VERTEX = mix(VERTEX, z, k) + vec3(w, w * .6, w * .4) * k;
}
void fragment() { ALBEDO = farbe * (.75 + .25 * abs(dot(normalize(NORMAL), normalize(VIEW)))); ROUGHNESS = matt; SPECULAR = .6; }
