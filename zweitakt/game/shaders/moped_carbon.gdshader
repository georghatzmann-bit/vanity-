shader_type spatial;
// Sichtcarbon am Moped (Endtopf): dunkles Koepergewebe unter dickem Klarlack, mit Staub, Spritzern und Kratzern
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/moped_zustand.gdshaderinc"
#include "res://shaders/teile_carbon.gdshaderinc"

void vertex() { ZUSTAND_VERTEX }

void fragment() {
	vec3 mn = normalize(zn); vec3 dx = dFdx(zp); vec3 dy = dFdy(zp); Zu z = zustand(COLOR.r, 1.0 - COLOR.g, mn, dx, dy); float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	Zwei h = zwei(L_LACK, zp, dx, dy, mn, 1.0 / 104.0); vec3 c = carbon_gewebe(UV); float s = max(z.schlamm, deckend(z.staub)); float vd = verdeckt(reflect(-VIEW, NORMAL), COLOR.r);
	vec3 a = vec3(0.016, 0.017, 0.019) * c.z; a = mix(a, staubfarbe, deckend(z.staub) * mix(1.0, 0.5, wetness)); a = mix(a, dreck * mix(0.8, 0.4, wetness), z.schlamm);
	ALBEDO = a * mix(0.6, 1.0, COLOR.r); METALLIC = 0.0; ROUGHNESS = mix(0.42, 0.88, s); SPECULAR = 0.45 * mix(0.2, 1.0, COLOR.r) * vd;
	NORMAL = normalize(NORMAL + in_sicht(h.n * 0.014)); NORMAL_MAP = vec3(clamp(0.5 + c.xy * 0.24, vec2(0.0), vec2(1.0)), 1.0);
	CLEARCOAT = 0.9 * (1.0 - s) * glanz_ao(COLOR.r, ndv, 0.05) * vd; CLEARCOAT_ROUGHNESS = clamp(0.20 + (1.0 - h.t.a) * alter * 0.5, 0.04, 1.0); AO = COLOR.r; AO_LIGHT_AFFECT = 0.4;
}
