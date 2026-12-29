shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform float sway = 0.035;
void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.15 + at.x * 0.65 + at.z * 0.43) * sway * UV.y;
	VERTEX.z += cos(TIME * 0.9 + at.z * 0.7) * sway * 0.45 * UV.y;
}
void fragment() {
	ALBEDO = COLOR.rgb * vec3(0.72, 0.90, 1.0);
	EMISSION = COLOR.rgb * (vec3(0.012, 0.023, 0.045) + UV.x * 0.65);
	ROUGHNESS = 0.95;
}
