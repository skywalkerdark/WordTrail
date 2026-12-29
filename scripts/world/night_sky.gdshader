shader_type sky;
void sky() {
	float elevation = max(EYEDIR.y, 0.0);
	COLOR = mix(vec3(0.025, 0.040, 0.105), vec3(0.004, 0.009, 0.035), pow(elevation, 0.55));
	vec2 grid = SKY_COORDS * vec2(520.0, 260.0);
	vec2 cell = floor(grid);
	float random = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	float star = smoothstep(0.993, 1.0, random) * pow(max(0.0, 1.0 - length(fract(grid)-0.5)*2.0), 5.0);
	COLOR += vec3(0.68, 0.80, 1.0) * star * smoothstep(0.02, 0.20, elevation);
	float angle = dot(EYEDIR, normalize(vec3(0.32, 0.35, -0.88)));
	float halo = smoothstep(0.978, 1.0, angle);
	COLOR += vec3(0.06, 0.11, 0.24) * halo * halo;
	float moon = smoothstep(0.99920, 0.99928, angle);
	vec3 moon_dir = normalize(vec3(0.32,0.35,-0.88));
	vec3 moon_right = normalize(cross(vec3(0.0,1.0,0.0),moon_dir));
	vec2 moon_uv = vec2(dot(EYEDIR,moon_right),dot(EYEDIR,cross(moon_dir,moon_right))) / 0.04;
	float craters = 0.94;
	if (moon > 0.0) {
		craters -= 0.16*exp(-dot(moon_uv-vec2(-0.25,0.25),moon_uv-vec2(-0.25,0.25))*16.0);
		craters -= 0.09*exp(-dot(moon_uv-vec2(0.40,-0.20),moon_uv-vec2(0.40,-0.20))*24.0);
		craters -= 0.06*exp(-dot(moon_uv-vec2(-0.10,-0.45),moon_uv-vec2(-0.10,-0.45))*40.0);
	}
	COLOR = mix(COLOR, vec3(0.66, 0.78, 1.0) * craters, moon);
}
