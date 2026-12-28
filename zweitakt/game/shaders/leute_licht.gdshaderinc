// Oberflaeche der Leute aus der Naehe (leute, leute_haar, gast, gast_haar): Farbblatt links Kleidung (UV.x < 0.5), rechts Kopf und Haut (0.5 bis 0.75), Haare, Schuhe, Augen (ab 0.75)
// relief (halbe Groesse): R G = Falten (gruen nach oben), B = Rauheit, A = Faerbezone (1 Oberteil, 0.5 Hose, 0 bleibt; bei Haaren 1). blender/passanten.py malt beides
// Kosten: ein Texturzugriff und etwa 45 Rechenschritte mehr als leute_fern; niedrig und die Fernstufe nehmen leute_fern
uniform sampler2D relief : filter_linear_mipmap_anisotropic;
instance uniform vec3 hose = vec3(1.0);
instance uniform vec3 haarf = vec3(1.0);

// Falten ohne Tangenten im Netz: Richtung von U und V aus den Nachbarpunkten auf dem Schirm (UV.y zeigt nach unten)
vec3 falten(vec3 n, vec3 p, vec2 uv, vec2 xy) {
	vec3 dx = dFdx(p), dy = dFdy(p); vec2 ux = dFdx(uv), uy = dFdy(uv);
	vec3 a = cross(dy, n), b = cross(n, dx); float s = sign(dot(dx, a));
	vec3 t = (a * ux.x + b * uy.x) * s, v = (a * ux.y + b * uy.y) * s;
	float k = inversesqrt(max(max(dot(t, t), dot(v, v)), 1e-16));
	return normalize(n + (t * xy.x - v * xy.y) * k);
}
vec3 faerben(vec3 c, float zone, vec3 oben_, vec3 hose_) { return c * mix(mix(vec3(1.0), hose_, smoothstep(0.15, 0.42, zone)), oben_, smoothstep(0.58, 0.88, zone)); }
