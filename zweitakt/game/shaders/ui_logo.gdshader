shader_type canvas_item;
// Schriftzug als Ladebalken: links von front voll da, rechts davon nur schwach. Die Kante steht so schraeg wie die Schrift (11 Grad).
uniform float front = 99999.;
uniform float unten = 100.;
varying vec2 p;
void vertex() { p = VERTEX; }
void fragment() { float x = p.x - (unten - p.y) * .194; COLOR.a *= mix(.30, 1., 1. - smoothstep(front - .8, front + .8, x)); }
