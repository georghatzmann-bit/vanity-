shader_type canvas_item;
// Bild wird mit einer schraegen Kante (11 Grad) von links nach rechts weggezogen. a = 0 ganz da, 1 ganz weg. kante = Breite des hellen Streifens davor
uniform float a = 0.;
uniform vec2 gr = vec2(1920., 1080.);
uniform float kante = 34.;
uniform vec4 papier : source_color = vec4(.965, .953, .918, 1.);
varying vec2 p;
void vertex() { p = VERTEX; }
void fragment() {
	float s = gr.y * .194; float x = p.x - (gr.y - p.y) * .194 + s; float f = mix(-kante - 2., gr.x + s + 2., a);
	if (a > 0.) { COLOR.rgb = mix(papier.rgb, COLOR.rgb, smoothstep(f + kante - .8, f + kante + .8, x)); COLOR.a *= smoothstep(f - .8, f + .8, x); }
}
