// Gemeinsames Licht fuer Pflanzen: weiche Streuung, Gegenlicht durch Blaetter, leichter Wachsglanz.
// b.x = Blattanteil (0 Rinde .. 1 Blatt), b.y = Verschattung, b.z = Dichte fuers Durchleuchten
float veg_ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
float veg_hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float veg_noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(veg_hash(i), veg_hash(i + vec2(1.0, 0.0)), f.x), mix(veg_hash(i + vec2(0.0, 1.0)), veg_hash(i + vec2(1.0, 1.0)), f.x), f.y); }
// Boeenfeld, laeuft mit dem Wind uebers Land (0..1)
float veg_gust(vec2 xz, vec2 w, float t) { vec2 q = xz * 0.018 - w * t * 0.16; return clamp(veg_noise(q) * 0.75 + veg_noise(q * 3.1 + 7.0) * 0.35 - 0.05, 0.0, 1.0); }
