shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Wasserspritzer: helle Kante, dunkler Kern, vom Himmel beleuchtet
uniform vec3 himmel = vec3(.3);
varying vec4 ic;
void vertex() { ic = INSTANCE_CUSTOM; vec3 y = MODEL_MATRIX[1].xyz, o = MODEL_MATRIX[3].xyz; float s = length(MODEL_MATRIX[0].xyz); vec3 to = CAMERA_POSITION_WORLD - o; float d = length(to); float w = max(s, d * .0009); vec3 x = normalize(cross(y, to)) * w; MODELVIEW_MATRIX = VIEW_MATRIX; VERTEX = o + x * VERTEX.x + y * VERTEX.y; COLOR.a *= s / w; }
void fragment() { vec2 u = (UV - .5) * 2.0; float r = dot(u, u); float a = smoothstep(1.0, .6, r); ALBEDO = himmel * COLOR.rgb * mix(.7, 2.3, smoothstep(.15, .9, r) * (1.0 - UV.y) + .25 * step(r, .12)); ALPHA = a * COLOR.a * .62 * smoothstep(1.0, .7, ic.x); }
