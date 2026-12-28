shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lichtkegel und Lichtsaeule (Disco, Ueberraschungspaket): in der Mitte dicht, am Rand und zum Ende hin weich. UV.y 0 = Quelle, 1 = Ende
uniform vec3 farbe : source_color = vec3(1.0); uniform float hell = 1.0; uniform float jetzt = 0.0; uniform float boden = -100000.0; varying vec3 w;          // boden = Hoehe, an der der Strahl weich endet statt hart im Boden zu stecken
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { float r = abs(dot(normalize(NORMAL), normalize(VIEW))); float a = pow(r, 2.2) * pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.35) * smoothstep(0.0, .03, UV.y); a *= .86 + .14 * sin(UV.x * 37.7 + UV.y * 6.0 - jetzt * .9); a *= smoothstep(.05, 1.5, w.y - boden); ALBEDO = farbe * hell * a; }
