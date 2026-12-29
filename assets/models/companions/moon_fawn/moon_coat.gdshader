shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never;

// RGBA stores face, spotted back, silver bib and dark tips.
uniform sampler2D base_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_texture : filter_linear_mipmap, repeat_enable;
uniform float shimmer_time = 0.0;
uniform float ghost_alpha : hint_range(0.0, 1.0) = 0.57;
varying vec3 coat_position;
void vertex() {
    coat_position = VERTEX;
}
void fragment() {
    vec3 source = texture(base_texture, UV).rgb;
    float value = max(source.r, max(source.g, source.b));
    float tone = sqrt(clamp(dot(source, vec3(0.30, 0.59, 0.11)), 0.0, 1.0));
    vec3 lavender = mix(vec3(0.12, 0.065, 0.20), vec3(0.49, 0.35, 0.68),
        smoothstep(0.07, 0.65, tone));
    lavender = mix(lavender, vec3(0.76, 0.72, 0.89), smoothstep(0.63, 0.90, tone) * 0.5);
    vec3 silver = mix(vec3(0.30, 0.29, 0.44), vec3(0.87, 0.90, 1.0),
        smoothstep(0.08, 0.78, tone));
    vec3 coat = mix(lavender, silver, COLOR.b * 0.95);
    // Only the original pale spots on the back/flanks shimmer, never the face.
    float whiteness = min(source.g, source.b) / max(source.r, 0.001);
    float spots = COLOR.g * smoothstep(0.45, 0.78, whiteness) * smoothstep(0.43, 0.70, tone);
    coat = mix(coat, silver, spots);
    coat = mix(coat, vec3(0.065, 0.030, 0.10) * (0.65 + tone * 0.65), COLOR.a * 0.95);
    float ink = COLOR.r * (1.0 - smoothstep(0.018, 0.11, value));
    coat = mix(coat, source * 0.70, ink);
    float pulse = 0.5 + 0.5 * sin(shimmer_time * 1.6 + dot(coat_position, vec3(10.0, 5.0, 13.0)));
    ALBEDO = coat;
    NORMAL_MAP = texture(normal_texture, UV).rgb;
    NORMAL_MAP_DEPTH = 0.20;
    ROUGHNESS = clamp(texture(roughness_texture, UV).g, 0.76, 0.96);
    SPECULAR = 0.12;
    METALLIC = 0.0;
    float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
    EMISSION = vec3(0.74, 0.58, 1.0) * spots * (0.30 + pulse * 0.48);
    EMISSION += coat * 0.20 + vec3(0.36, 0.16, 0.62) * rim;
    ALPHA = clamp(ghost_alpha + rim * 0.24 + ink * 0.28, 0.0, 0.92);
}
