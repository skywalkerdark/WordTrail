shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform float phase = 0.0;
uniform float lane = 0.0;
uniform vec3 near_color = vec3(0.30, 0.70, 1.0);
uniform vec3 far_color = vec3(0.12, 0.38, 0.80);
uniform bool body_haze = false;
uniform bool attached_head = false;

// Two octaves, no screen/depth sampling, particles or lights: also works in GL mobile.
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
    vec2 cell = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
        mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), f.x), f.y);
}
void fragment() {
    vec2 flow = vec2(UV.x * 4.8 - phase * 0.35 + lane * 2.7,
        UV.y * 3.0 + phase * 0.12);
    float cloud = noise(flow) * 0.70 + noise(flow * 2.1 + 7.3) * 0.30;
    float curl = sin(UV.x * 11.0 - phase * 1.7 + lane) * 1.4 + cloud * 8.0;
    float filament = pow(0.5 + 0.5 * sin(UV.y * 10.0 + curl * 0.70), 7.0);
    float threads = filament * smoothstep(0.38, 0.73, noise(flow * 1.4 + vec2(phase * 0.15, 3.0)));
    float edge = pow(max(0.0, sin(UV.y * 3.141593)), 2.4);
    float ends = smoothstep(0.0, 0.25, UV.x) * (attached_head ? 1.0 : (1.0 - smoothstep(0.90, 1.0, UV.x)));
    float density = edge * ends * (smoothstep(0.15, 0.75, cloud) * 0.36 + threads * 0.36);
    if (attached_head) {
        // Keep a soft, unbroken neck over the animated tail tip, even when a
        // passing noise trough would otherwise erase the attachment entirely.
        float neck = smoothstep(0.84, 1.0, UV.x) * exp(-pow((UV.y - 0.5) * 4.0, 2.0));
        density = max(density, neck * 0.22);
    }
    if (body_haze) {
        vec2 p = UV * 2.0 - 1.0;
        float oval = pow(max(0.0, 1.0 - dot(p, p)), 2.0);
        density = oval * (cloud * 0.32 + threads * 0.28);
    }
    ALBEDO = mix(far_color, near_color, clamp(cloud * 0.7 + threads, 0.0, 1.0));
    EMISSION = ALBEDO * (0.18 + threads * 0.30);
    ALPHA = density * COLOR.a;
}
