shader_type sky;
render_mode use_quarter_res_pass, disable_fog, use_debanding;
// Himmel, Wolken in viertel Aufloesung (niedrig, mittel)
#include "sky_lib.gdshaderinc"
void sky() {
	float ch = kam_hoehe;
	if (AT_QUARTER_RES_PASS) { vec4 w = wolken_gang(EYEDIR, FRAGCOORD.xy, ch, AT_CUBEMAP_PASS); COLOR = w.rgb; ALPHA = w.a; }
	else COLOR = himmel(EYEDIR, QUARTER_RES_COLOR, AT_CUBEMAP_PASS ? .02 : length(fwidth(EYEDIR)), ch, AT_CUBEMAP_PASS);
}
