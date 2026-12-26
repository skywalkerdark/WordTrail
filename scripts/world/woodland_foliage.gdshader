shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform float sway = 0.035;
void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float weight = smoothstep(0.02, 0.55, VERTEX.y);
	VERTEX.x += sin(TIME * 1.15 + at.x * 0.65 + at.z * 0.43) * sway * weight;
	VERTEX.z += cos(TIME * 0.9 + at.z * 0.7) * sway * 0.45 * weight;
}
void fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.95; }