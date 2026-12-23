shader_type spatial;
// Sonnenschirme, Markisen: duennes Tuch, Licht scheint durch
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D rausch : filter_linear_mipmap, repeat_enable;
global uniform vec3 wind;
void vertex() { VERTEX.y += .006 * sin(TIME * 3.0 + VERTEX.x * 3.1 + VERTEX.z * 2.3) * length(wind); }
void fragment() { float r = texture(rausch, UV * .4).b; ALBEDO = COLOR.rgb * (.86 + .22 * r); ROUGHNESS = .95; BACKLIGHT = COLOR.rgb * .55; }
