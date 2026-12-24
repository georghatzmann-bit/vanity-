shader_type sky;
render_mode disable_fog, use_debanding;
// Himmel mit fertigem Wolkenbild, scharf abgetastet (mittel, hoch, ultra)
#include "sky_lib.gdshaderinc"
void sky() { COLOR = himmel(EYEDIR, AT_CUBEMAP_PASS ? 1.5708 / kante : length(fwidth(EYEDIR)), kam_hoehe, AT_CUBEMAP_PASS, true); }
