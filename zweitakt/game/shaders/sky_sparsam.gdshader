shader_type sky;
render_mode disable_fog, use_debanding;
// Himmel mit fertigem Wolkenbild, einfach abgetastet (niedrig)
#include "sky_lib.gdshaderinc"
void sky() { COLOR = himmel(EYEDIR, AT_CUBEMAP_PASS ? 1.5708 / kante : length(fwidth(EYEDIR)), kam_hoehe, AT_CUBEMAP_PASS, false); }
