shader_type spatial;
// Distant leaves use inexpensive directional vertex lighting, without per-pixel
// PBR/sky lookups. Close plants retain the normal scene-lighting material.
render_mode cull_disabled, unshaded;
uniform float sway = 0.035;
varying vec3 foliage_color;
void vertex() {
 vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
 float wind = sin(TIME * 1.15 + at.x * 0.65 + at.z * 0.43) * sway * UV.y;
 VERTEX.x += wind;
 VERTEX.z += wind * 0.35;
 vec3 normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
 float sunlight = 0.64 + 0.36 * abs(dot(normal_world, normalize(vec3(0.4, 0.78, 0.48))));
 foliage_color = COLOR.rgb * sunlight;
}
void fragment() { ALBEDO = foliage_color; }
