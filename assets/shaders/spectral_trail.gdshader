shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform float phase = 0.0;
uniform float lane = 0.0;
// Linear values preserve the original rabbit palette; fawn supplies violet tones.
uniform vec3 near_color = vec3(0.42, 0.72, 1.0);
uniform vec3 far_color = vec3(0.58, 0.48, 0.92);

void fragment() {
	float edge = pow(max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0)), 2.0);
	float head_fade = smoothstep(0.0, 0.10, UV.x);
	float flow = 0.68 + 0.32 * sin(UV.x * 34.0 - phase * 4.2 + UV.y * 9.0 + lane * 2.1);
	ALBEDO = mix(far_color, near_color, head_fade);
	ALPHA = edge * head_fade * (0.16 + flow * 0.18) * (1.0 - abs(lane) * 0.12);
}
