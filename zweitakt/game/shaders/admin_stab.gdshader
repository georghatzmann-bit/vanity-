shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// Leuchtstaebe hinter der Buehne: eine Welle laeuft langsam durch, nichts blitzt
uniform vec3 a : source_color = vec3(1.0); uniform vec3 b : source_color = vec3(1.0); uniform float hell = 1.0; uniform float jetzt = 0.0; varying float n;
void vertex() { n = float(INSTANCE_ID); }
void fragment() { float p = .5 + .5 * sin(jetzt * 1.9 - abs(n - 14.0) * .62); ALBEDO = mix(a, b, .5 + .5 * sin(n * .9 + jetzt * .4)) * hell * (.10 + .90 * p * p); }
