shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Funken: glueht weiss -> gelb -> orange -> dunkelrot, als Leuchtspur in Flugrichtung
uniform float hell = 14.0;
varying vec4 ic;
void vertex() { ic = INSTANCE_CUSTOM; vec3 y = MODEL_MATRIX[1].xyz, o = MODEL_MATRIX[3].xyz; float s = length(MODEL_MATRIX[0].xyz); vec3 to = CAMERA_POSITION_WORLD - o; float d = length(to); float w = max(s, d * .0011); vec3 x = normalize(cross(y, to)) * w; vec3 p = o + x * VERTEX.x * 2.0 + y * VERTEX.y; MODELVIEW_MATRIX = VIEW_MATRIX; VERTEX = p; COLOR.a *= s / w; }
void fragment() { float k = ic.x; float t = 1.0 - k; vec3 c = mix(vec3(1.0, .18, .02), vec3(1.0, .52, .14), smoothstep(.1, .55, t)); c = mix(c, vec3(1.0, .86, .60), smoothstep(.55, 1.0, t)); float x = abs(UV.x - .5) * 2.0; float a = (1.0 - x * x) * smoothstep(1.0, .35, UV.y) * smoothstep(0.0, .10, UV.y); a *= .6 + .4 * sin(ic.z * 90.0 + ic.y * 40.0); ALBEDO = c * COLOR.rgb * hell * (t * t + .06) * a * COLOR.a; }
