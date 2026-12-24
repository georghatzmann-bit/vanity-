shader_type spatial;
// Leuchten: Kunststoffscheibe mit Prismen (Ruecklicht/Blinker) oder Spiegel mit Birne (Scheinwerfer)
render_mode cull_back, diffuse_burley, specular_schlick_ggx, specular_occlusion_disabled;
#include "res://shaders/moped_zustand.gdshaderinc"
uniform vec3 farbe : source_color = vec3(0.75, 0.02, 0.015);
uniform vec3 schein : source_color = vec3(1.0, 0.06, 0.03);
uniform float an = 0.0;                          // 0..1 (Bremslicht bis 2)
uniform float kraft = 6.0;
uniform float ringe = 0.0;                       // 1 = Blinkerglas: Ringprismen um die Mitte statt Karo (V laeuft entlang des Radius)
uniform float spiegel = 0.0;                     // 1 = Scheinwerfer-Reflektor (COLOR.b = Birne)

void vertex() { ZUSTAND_VERTEX }

void fragment() {
	float ao = COLOR.r;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0); vec3 dx = dFdx(zp); vec3 dy = dFdy(zp); float px = max(length(dx), length(dy));
	if (spiegel > 0.5) {
		// Spiegeltopf hinter der Streuscheibe: Rillen brechen das Bild in senkrechte Streifen, in der Tiefe dunkel (Strahl trifft den Topf mehrmals)
		float b = smoothstep(0.4, 0.8, COLOR.b); vec3 R = reflect(-VIEW, NORMAL); float raus = smoothstep(-0.15, 0.75, dot(R, cross(zh, zr)));
		float nah = 1.0 - smoothstep(1.0, 2.6, px); float str = sin(zp.x / 3.5 * TAU);
		NORMAL = normalize(NORMAL + zr * str * 0.30 * nah * (1.0 - b));
		float tief = mix(0.10, 0.80, raus) * mix(0.30, 1.0, ao) * (0.78 + 0.22 * str * nah);
		ALBEDO = mix(vec3(0.80, 0.82, 0.84) * tief, vec3(0.55, 0.58, 0.60), b);
		METALLIC = 1.0 - b; ROUGHNESS = mix(0.16, 0.06, b); SPECULAR = 0.6;
		EMISSION = schein * an * kraft * mix(0.55 + 0.9 * pow(ndv, 3.0), 5.0, b);
	} else {
		vec2 p = UV * mix(vec2(36.0), vec2(9.0, 30.0), ringe); vec2 c = fract(p) - 0.5; c.x *= 1.0 - ringe;
		float fern = 1.0 - smoothstep(0.25, 0.9, length(fwidth(p)));
		vec2 pr = sign(c) * (0.5 - abs(c)) * 2.0;
		float tief = 0.62 + 0.38 * (1.0 - max(abs(c.x), abs(c.y)) * 2.0) * fern;
		ALBEDO = farbe * mix(0.8, tief, 0.8) * mix(0.5, 1.0, ao);
		NORMAL_MAP = vec3(0.5 - pr * 0.16 * fern, 1.0);
		ROUGHNESS = 0.16; SPECULAR = 0.55; CLEARCOAT = 1.0; CLEARCOAT_ROUGHNESS = 0.03;
		BACKLIGHT = farbe * 0.35;
		EMISSION = farbe * 0.05 + schein * an * kraft * mix(0.35, 1.0, tief) * (0.35 + 0.65 * ndv);
	}
	AO = ao;
}
