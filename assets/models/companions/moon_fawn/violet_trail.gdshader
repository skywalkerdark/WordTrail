shader_type spatial;
// Alpha blending keeps the violet colour on bright grass as well as dark ground.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform float phase = 0.0;
uniform float lane = 0.0;
uniform vec3 near_color = vec3(0.82, 0.48, 1.0);
uniform vec3 far_color = vec3(0.48, 0.20, 0.88);

void fragment() {
	float edge = pow(max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0)), 2.0);
	float tail_fade = smoothstep(0.0, 0.10, UV.x);
	float flow = 0.68 + 0.32 * sin(UV.x * 34.0 - phase * 4.2 + UV.y * 9.0 + lane * 2.1);
	ALBEDO = mix(far_color, near_color, tail_fade);
	ALPHA = edge * tail_fade * (0.24 + flow * 0.38) * (1.0 - abs(lane) * 0.12);
}
