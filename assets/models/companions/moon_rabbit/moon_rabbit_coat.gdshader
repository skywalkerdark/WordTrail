shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never;

uniform sampler2D base_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_texture : filter_linear_mipmap, repeat_enable;
uniform float shimmer_time = 0.0;
uniform float ghost_alpha : hint_range(0.0, 1.0) = 0.56;

void fragment() {
    vec3 source = texture(base_texture, UV).rgb;
    float tone = sqrt(clamp(dot(source, vec3(0.30, 0.59, 0.11)), 0.0, 1.0));
    vec3 silver = mix(vec3(0.24, 0.34, 0.48), vec3(0.82, 0.91, 1.0),
        smoothstep(0.05, 0.82, tone));
    vec3 moon_blue = mix(vec3(0.18, 0.27, 0.46), vec3(0.72, 0.82, 1.0),
        smoothstep(0.12, 0.92, tone));
    vec3 coat = mix(silver, moon_blue, COLOR.g * 0.62);
    coat = mix(coat, vec3(0.92, 0.96, 1.0), COLOR.b * 0.72);
    coat = mix(coat, vec3(0.54, 0.68, 0.92), COLOR.a * 0.28);
    coat = mix(coat, source * 0.75, COLOR.r * 0.20);

    float pulse = 0.5 + 0.5 * sin(shimmer_time * 1.35 + (UV.x - UV.y) * 18.0);
    coat += vec3(0.24, 0.34, 0.55) * pulse * COLOR.g * 0.12;
    // A soft moving sheen joins the surrounding mist without hiding eyes/nose.
    float silk = pow(0.5 + 0.5 * sin(UV.y * 25.0 + sin(UV.x * 18.0 - shimmer_time) * 2.0), 4.0);
    coat = mix(coat, vec3(0.48, 0.72, 0.96), 0.22);
    ALBEDO = coat;
    EMISSION = coat * (0.24 + pulse * 0.20) + vec3(0.12, 0.18, 0.34) * COLOR.g * 0.16;
    NORMAL_MAP = texture(normal_texture, UV).rgb;
    NORMAL_MAP_DEPTH = 0.035;
    ROUGHNESS = 0.72;
    SPECULAR = 0.12;
    // A translucent centre with a brighter, denser rim keeps the silhouette readable.
    float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
    float face_detail = COLOR.r * (1.0 - smoothstep(0.04, 0.28, tone));
    EMISSION += vec3(0.18, 0.38, 0.64) * rim + vec3(0.06, 0.13, 0.20) * silk * rim;
    ALPHA = clamp(ghost_alpha + rim * 0.24 + face_detail * 0.26, 0.0, 0.92);
}
