shader_type spatial;
// Simple transparent surface for the shallow tropical river.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_always;

float hash(vec2 point) {
    return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise(vec2 point) {
    vec2 cell = floor(point);
    vec2 local = fract(point);
    local = local * local * (3.0 - 2.0 * local);
    float a = hash(cell);
    float b = hash(cell + vec2(1.0, 0.0));
    float c = hash(cell + vec2(0.0, 1.0));
    float d = hash(cell + vec2(1.0, 1.0));
    return mix(mix(a, b, local.x), mix(c, d, local.x), local.y);
}

float random_glint(vec2 point) {
    vec2 cell = floor(point);
    vec2 local = fract(point);
    float random = hash(cell);
    vec2 center = vec2(hash(cell + vec2(7.2, 3.1)), hash(cell + vec2(2.7, 8.4)));
    float distance_to_center = length(local - center);
    float spot = 1.0 - smoothstep(0.025, 0.09, distance_to_center);
    float pulse = smoothstep(0.82, 0.98, sin(random * 31.0 + TIME * (0.42 + random * 0.28)));
    return spot * pulse;
}

void fragment() {
    float across = abs(UV.x * 2.0 - 1.0);
    float shore = smoothstep(0.65, 1.0, across);
    vec3 water = mix(vec3(0.055, 0.42, 0.44), vec3(0.16, 0.68, 0.60), shore);

    vec2 noise_uv = vec2(UV.x * 9.0, UV.y * 0.20);
    float broad_noise = value_noise(noise_uv);
    float fine_noise = value_noise(noise_uv * 2.7 + vec2(TIME * 0.018, -TIME * 0.012));
    water *= 0.97 + broad_noise * 0.04 + fine_noise * 0.015;

    vec2 glint_uv = vec2(UV.x * 20.0, UV.y * 1.0);
    float glint = random_glint(glint_uv);
    glint += random_glint(glint_uv * 1.37 + vec2(14.2, 9.7)) * 0.45;
    glint *= smoothstep(0.12, 0.72, 1.0 - across);
    water += vec3(0.18, 0.22, 0.16) * glint * 0.72;

    ALBEDO = water;
    ALPHA = 0.58;
}
