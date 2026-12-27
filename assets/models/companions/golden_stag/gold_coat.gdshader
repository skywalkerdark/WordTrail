shader_type spatial;
render_mode cull_disabled;

// RGBA stores face, antler, hoof and nose masks; the coat stays opaque.
uniform sampler2D base_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float shimmer_time = 0.0;
varying vec3 coat_position;

void vertex() {
    coat_position = VERTEX;
}

void fragment() {
    vec3 source = texture(base_texture, UV).rgb;
    float value = max(source.r, max(source.g, source.b));
    float tone = sqrt(clamp(dot(source, vec3(0.3, 0.59, 0.11)), 0.0, 1.0));
    vec3 gold = mix(vec3(0.25, 0.09, 0.008), vec3(1.0, 0.62, 0.12),
        smoothstep(0.08, 0.70, tone));
    gold = mix(gold, vec3(1.0, 0.86, 0.48), smoothstep(0.58, 0.88, tone) * 0.55);
    vec3 antler = mix(vec3(0.65, 0.30, 0.035), vec3(1.0, 0.86, 0.43),
        smoothstep(0.08, 0.75, tone));
    gold = mix(gold, antler, COLOR.g);
    gold = mix(gold, vec3(0.10, 0.045, 0.008), COLOR.b * 0.85);
    float ink = COLOR.r * (1.0 - smoothstep(0.018, 0.10, value));
    gold = mix(gold, source * 0.65, ink);
    gold = mix(gold, vec3(0.025, 0.012, 0.005), COLOR.a * 0.85);
    float rim = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 3.0);
    float gleam = 1.0 - smoothstep(0.015, 0.09,
        abs(fract((coat_position.y + coat_position.z * 0.22) * 0.45 - shimmer_time * 0.10) - 0.5));
    ALBEDO = gold;
    METALLIC = mix(0.25, 0.55, COLOR.g);
    ROUGHNESS = mix(0.40, 0.24, COLOR.g);
    SPECULAR = 0.65;
    EMISSION = gold * (0.055 + rim * 0.14 + gleam * 0.14) * (1.0 - ink * 0.9);
    // A luminous warm core remains readable even on the shaded side of the rack.
    EMISSION += vec3(1.0, 0.70, 0.24) * COLOR.g * (1.35 + gleam * 0.25);
}
