shader_type spatial;
render_mode diffuse_burley, specular_disabled;
uniform sampler2D forest_floor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec3 texture_color = texture(forest_floor,world_position.xz / 3.8).rgb;
    float grain = dot(texture_color,vec3(0.299,0.587,0.114));
    vec3 jungle_floor = mix(vec3(0.16,0.25,0.13),vec3(0.34,0.42,0.22),grain*1.5);
    vec3 soil = vec3(0.36,0.25,0.13)*(0.65+grain*1.7);
    ALBEDO = mix(jungle_floor,soil,COLOR.a)*COLOR.rgb;
    ROUGHNESS = 0.98;
}
