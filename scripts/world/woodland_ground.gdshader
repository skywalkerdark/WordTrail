shader_type spatial;
render_mode diffuse_burley, specular_disabled;
uniform sampler2D forest_floor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 floor_color = texture(forest_floor, world_position.xz / 3.8).rgb;
	float grain = dot(floor_color, vec3(0.299, 0.587, 0.114));
	vec3 earth = vec3(0.235, 0.177, 0.115) * (0.65 + grain * 1.7);
	ALBEDO = mix(floor_color * 1.05, earth, COLOR.a) * COLOR.rgb;
	ROUGHNESS = 0.98;
}