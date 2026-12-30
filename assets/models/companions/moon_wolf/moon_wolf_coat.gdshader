shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never;
uniform sampler2D base_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float shimmer_time = 0.0;
uniform float ghost_alpha : hint_range(0.0, 1.0) = 0.54;
void fragment() {
    vec3 source = texture(base_texture, UV).rgb;
    float tone = sqrt(clamp(dot(source, vec3(0.30, 0.59, 0.11)), 0.0, 1.0));
    vec3 ice = mix(vec3(0.14, 0.35, 0.52), vec3(0.80, 0.96, 1.0), smoothstep(0.08, 0.90, tone));
    ice = mix(ice, vec3(0.62, 0.84, 1.0), COLOR.g * 0.25);
    float dark_face = COLOR.r * (1.0 - smoothstep(0.12, 0.38, tone));
    ice = mix(ice, vec3(0.12, 0.28, 0.38), dark_face * 0.45);
    float eyes = max(COLOR.b, smoothstep(0.06, 0.23, source.g - max(source.r, source.b)) * COLOR.r);
    ice = mix(ice, vec3(0.70, 0.98, 1.0), eyes);
    float pulse = 0.5 + 0.5 * sin(shimmer_time * 1.25 + (UV.x - UV.y) * 16.0);
    float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
    ALBEDO = ice;
    EMISSION = ice * (0.38 + pulse * 0.16) + vec3(0.16, 0.40, 0.62) * rim + vec3(0.32, 0.78, 1.0) * eyes * 0.85;
    ROUGHNESS = 0.78;
    SPECULAR = 0.10;
    ALPHA = clamp(ghost_alpha + rim * 0.24 + dark_face * 0.18 + eyes * 0.20, 0.0, 0.94);
}
