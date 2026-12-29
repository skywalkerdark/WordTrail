shader_type spatial;
render_mode diffuse_burley, specular_disabled;
uniform sampler2D forest_floor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 ground = texture(forest_floor, world_position.xz / 3.8).rgb;
	float grain = dot(ground, vec3(0.299, 0.587, 0.114));
	vec3 path = vec3(0.23, 0.28, 0.39) * (0.78 + grain * 0.8);
	ALBEDO = mix(ground * vec3(0.55, 0.76, 1.0), path, COLOR.a) * COLOR.rgb;
	EMISSION = mix(vec3(0.004, 0.008, 0.016), vec3(0.016, 0.023, 0.042), COLOR.a);
	ROUGHNESS = 0.98;
}
