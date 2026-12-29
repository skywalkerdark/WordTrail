shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, world_vertex_coords;
uniform float phase = 0.0;
uniform bool drifting = false;
uniform float diameter = 0.24;
varying vec4 glow_color;
varying float visibility;
void vertex() {
	vec3 center = VERTEX;
	float seed = fract(sin(dot(center.xz,vec2(12.9898,78.233)))*43758.5453) * 6.283185;
	if (drifting) {
		center += vec3(sin(phase*0.62+seed)*0.48, sin(phase*0.91+seed)*0.23, cos(phase*0.55+seed)*0.40);
	}
	float distance_to_camera = distance(center, INV_VIEW_MATRIX[3].xyz);
	visibility = 1.0 - smoothstep(20.0, 34.0, distance_to_camera);
	glow_color = drifting ? vec4(1.0,0.72,0.12,0.95) : COLOR;
	if (drifting) glow_color.a *= 0.42 + 0.58 * pow(0.5 + 0.5*sin(phase*1.8+seed), 2.0);
	// Standard world vertices; no custom instance attributes or clip-space override.
	vec2 corner = vec2(UV.x-0.5,0.5-UV.y)*diameter;
	VERTEX = center + INV_VIEW_MATRIX[0].xyz*corner.x + INV_VIEW_MATRIX[1].xyz*corner.y;
}
void fragment() {
	float radius = length(UV*2.0-1.0);
	float glow = pow(max(0.0, 1.0-radius), drifting ? 2.0 : 2.8);
	ALBEDO = glow_color.rgb;
	ALPHA = glow * glow_color.a * visibility;
}
