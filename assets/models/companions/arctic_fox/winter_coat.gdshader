shader_type spatial;
render_mode cull_disabled;

// The original fox atlas supplies detail; mesh colors store semantic coat masks.
uniform sampler2D base_texture : source_color, filter_linear_mipmap, repeat_enable;

void fragment() {
    vec3 source = texture(base_texture, UV).rgb;
    float brightness = max(source.r, max(source.g, source.b));
    vec3 coat = mix(vec3(0.61, 0.68, 0.75), vec3(0.83, 0.835, 0.82),
        smoothstep(0.02, 0.86, brightness));
    // White paws and tail; retain dark nose, eye rims, brows and mouth only.
    float ink = COLOR.r * (1.0 - smoothstep(0.08, 0.30, brightness));
    vec3 face_ink = mix(source, vec3(dot(source, vec3(0.3, 0.59, 0.11))), 0.35) * 0.65;
    coat = mix(coat, face_ink, ink);
    // Pale parts of the original inner-ear paint become a soft smoky gray.
    float pale = min(source.r, min(source.g, source.b));
    float inner_ear = COLOR.g * smoothstep(0.30, 0.65, pale);
    ALBEDO = mix(coat, vec3(0.61, 0.68, 0.74), inner_ear * 0.75);
    // A little diffuse fill keeps white fur readable on the shaded side.
    EMISSION = ALBEDO * 0.10;
    SPECULAR = 0.15;
    ROUGHNESS = 0.92;
    METALLIC = 0.0;
}
