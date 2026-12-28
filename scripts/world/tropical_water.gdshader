shader_type spatial;
// One opaque surface: no refraction, screen texture, depth reads or extra lights.
render_mode unshaded, cull_disabled;
void fragment() {
    float ripple = sin(UV.y*2.3-TIME*0.8+sin(UV.x*13.0+UV.y*0.22)*0.65);
    float glints = smoothstep(0.96,1.0,ripple)*0.10 * smoothstep(0.15,0.75,sin(UV.x*35.0+UV.y*0.53)*0.5+0.5);
    float bank = smoothstep(0.7,1.0,abs(UV.x*2.0-1.0));
    vec3 water = mix(vec3(0.055,0.40,0.42),vec3(0.20,0.67,0.58),0.35+bank*0.5);
    ALBEDO = water + vec3(glints) + bank*0.06;
}
