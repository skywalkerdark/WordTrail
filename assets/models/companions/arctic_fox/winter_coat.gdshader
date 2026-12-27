shader_type spatial;
render_mode cull_disabled;

// Vertex RGBA carries face, ear, paws/tail/chest and nose masks in bind space.
// The alpha channel is a mask only: this material stays opaque.
uniform sampler2D base_texture : source_color, filter_linear_mipmap, repeat_enable;

void fragment() {
    vec3 source = texture(base_texture, UV).rgb;
    float brightness = max(source.r, max(source.g, source.b));
    vec3 coat = mix(vec3(0.61, 0.68, 0.75), vec3(0.83, 0.835, 0.82),
        smoothstep(0.02, 0.86, brightness));
    // Soft smoky stockings, a tail-tip marking and a lighter chest bib.
    vec3 accent = mix(vec3(0.105, 0.115, 0.13), vec3(0.18, 0.19, 0.21),
        smoothstep(0.02, 0.86, brightness));
    coat = mix(coat, accent, COLOR.b);
    // Darken the entire ear, with a deeper gray inside the original pale paint.
    float pale = min(source.r, min(source.g, source.b));
    vec3 ear = mix(vec3(0.24, 0.25, 0.27), vec3(0.11, 0.12, 0.14),
        smoothstep(0.30, 0.65, pale));
    coat = mix(coat, ear, COLOR.g * 0.9);
    // Keep the painted eyes/brows/mouth; use the muzzle mask for a charcoal nose.
    float ink = COLOR.r * (1.0 - smoothstep(0.08, 0.30, brightness));
    vec3 face_ink = mix(source, vec3(dot(source, vec3(0.3, 0.59, 0.11))), 0.35) * 0.45;
    coat = mix(coat, face_ink, ink);
    float nose = COLOR.a * (1.0 - smoothstep(0.10, 0.40, brightness));
    ALBEDO = mix(coat, vec3(0.012, 0.016, 0.021), nose);
    EMISSION = ALBEDO * 0.10;
    SPECULAR = 0.15;
    ROUGHNESS = 0.92;
    METALLIC = 0.0;
}
