shader_type fog;
// Volumennebel: dichter am Boden, zieht in Schwaden mit dem Wind (Gottesstrahlen durch Baumkronen und zwischen Haeusern)
uniform float dichte = .002; uniform float grund = 50.0; uniform float hoehe = 9.0; uniform float schwaden = .6; uniform float kopf = .35;
uniform sampler3D wolken : filter_linear_mipmap, repeat_enable;
global uniform vec4 himmel_zeit;
void fog() {
	vec3 p = WORLD_POSITION; float h = max(p.y - grund, 0.0); vec3 q = p * vec3(.011, .03, .011) + vec3(himmel_zeit.z * .013, himmel_zeit.z * .004, 0.0); float n = textureLod(wolken, q, 0.0).g * .65 + textureLod(wolken, q * 2.7 + .4, 0.0).g * .35;
	DENSITY = dichte * (kopf + (1.0 - kopf) * 2.4 * exp(-h / hoehe)) * mix(1.0, smoothstep(.22, .85, n) * 1.9, schwaden); ALBEDO = vec3(.94, .96, 1.0);
}
