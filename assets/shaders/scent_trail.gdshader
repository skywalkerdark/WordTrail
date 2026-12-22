shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float phase = 0.0;
uniform float opacity = 1.0;
uniform float reveal = 0.0;
void fragment() {
	float edge = pow(max(0.0, 1.0 - abs(UV.y * 2.0 - 1.0)), 1.8);
	float flow = 0.55 + 0.45 * sin(UV.x * 45.0 - phase * 5.0);
	float ends = smoothstep(0.0, 0.05, UV.x) * (1.0 - smoothstep(0.85, 1.0, UV.x));
	ALBEDO = mix(vec3(0.22, 0.36, 0.95), vec3(0.85, 0.65, 1.0), flow);
	ALPHA = edge * ends * (0.6 + flow * 0.25) * opacity * (1.0 - smoothstep(reveal - 0.07, reveal, UV.x));
}
