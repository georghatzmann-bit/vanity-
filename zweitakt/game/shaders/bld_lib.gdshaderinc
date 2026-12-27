// ZWEITAKT Gebaeude: gemeinsame Funktionen und Materialfelder (tools/bake_buildings_tex.py)
global uniform float night;
global uniform float wetness;
uniform sampler2DArray t_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray t_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray t_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dachatlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Luftbildfarbe der Ziegel ohne Farbstich: gruene Flecken (Baumkronen, Schatten) und Lila (blauer Himmel) gibt es auf Ziegeln nicht
vec3 ziegelton(vec3 c) { float g = mix(c.g, min(c.g, c.r * .97), smoothstep(.96, 1.16, c.r / max(c.g, 1e-4))); return mix(c, vec3(max(c.r, c.g * .98), g, min(c.b, g * 1.03)), .88); }
const vec2 KACHEL[16] = vec2[16](vec2(1.0), vec2(1.2), vec2(3.0), vec2(2.0), vec2(2.0), vec2(1.57), vec2(1.0), vec2(2.71), vec2(0.8), vec2(1.0), vec2(1.2), vec2(1.2, 1.36), vec2(1.08, 0.99), vec2(1.2, 1.36), vec2(1.6), vec2(2.0));
float h11(float p) { p = fract(p * .1031); p *= p + 33.33; p *= p + p; return fract(p); }
float h21(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return vn(p) * .5 + vn(p * 2.03 + 7.1) * .28 + vn(p * 4.1 + 3.3) * .15 + vn(p * 8.3) * .07; }
vec3 s2l(vec3 c) { return mix(pow((c + .055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(.04045))); }
vec3 warm(float s) { return mix(vec3(1.0, .62, .27), mix(vec3(1.0, .78, .48), vec3(.80, .90, 1.0), step(.86, s)), step(.35, s)); }
// Fensterzustand - Nah- und Fernstufe muessen dasselbe Ergebnis liefern, sonst springen Lichter und Vorhaenge beim Wechsel
float q8(float s) { return floor(s * 255. + .5) / 255.; }
float licht_an(float s, bool laden) { return step(h11(s * 13.7 + .37), (laden ? .8 : .46) * clamp(night * 1.25 - .1, 0., 1.)) * smoothstep(.02, .35, night); }
// Knall in der Naehe: nach und nach geht in ein paar Haeusern das Licht an und spaeter wieder aus. x, z, Umkreis, Sekunden seit dem Knall (scripts/fx/knall.gd)
uniform vec4 weckt = vec4(0.0);
float licht_weckt(float s, vec2 p) { if (weckt.z < 1. || night < .3) return 0.; float d = distance(p, weckt.xy); if (d > weckt.z) return 0.; float h = h11(s * 7.7 + 1.3); return step(h11(s * 3.9 + .7), .42 * (1. - .6 * d / weckt.z)) * step(.9 + d * .012 + h * 5., weckt.w) * step(weckt.w, 70. + h * 60.); }
float licht_kraft(float s) { return .7 + .8 * h11(s * 9.9); }
// Vorhangart: < .34 Schals seitlich, < .66 Gardine ganz, < .76 Scheibengardine, < .84 Plissee, sonst frei
float vorhang_art(float s) { return h11(s * 17.9 + 2.); }
