shader_type spatial;

// RGBA is eye/ear/pale-coat/nose coverage in rest space, never transparency.
uniform sampler2D base_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_texture : filter_linear_mipmap, repeat_enable;

void fragment() {
    vec3 source = texture(base_texture, UV).rgb;
    float tone = sqrt(clamp(dot(source, vec3(0.3, 0.59, 0.11)), 0.0, 1.0));
    // Keep the original fine fur detail, with rose shadows and candy-pink lights.
    vec3 coat = mix(vec3(0.30, 0.035, 0.12), vec3(0.94, 0.34, 0.58),
        smoothstep(0.08, 0.65, tone));
    coat = mix(coat, vec3(0.98, 0.67, 0.81), smoothstep(0.55, 0.85, tone) * 0.65);
    vec3 pale = mix(vec3(0.66, 0.30, 0.45), vec3(0.98, 0.73, 0.85),
        smoothstep(0.06, 0.70, tone));
    coat = mix(coat, pale, COLOR.b * 0.85);
    vec3 ear = mix(vec3(0.34, 0.025, 0.10), vec3(0.96, 0.28, 0.48),
        smoothstep(0.08, 0.70, tone));
    coat = mix(coat, ear, COLOR.g * 0.75);
    // Keep the original dark glassy eyes and their painted highlights.
    coat = mix(coat, source * 0.85, COLOR.r);
    ALBEDO = mix(coat, vec3(0.30, 0.018, 0.065), COLOR.a);
    NORMAL_MAP = texture(normal_texture, UV).rgb;
    NORMAL_MAP_DEPTH = 0.55;
    ROUGHNESS = clamp(texture(roughness_texture, UV).g, 0.75, 0.98);
    SPECULAR = 0.20;
    METALLIC = 0.0;
    EMISSION = ALBEDO * 0.04;
}
