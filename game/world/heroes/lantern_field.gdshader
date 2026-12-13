shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.08;
	float r = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	float band = abs(r - 1.0);
	float aa = max(fwidth(r), 0.003);
	float rim = 1.0 - smoothstep(0.003, 0.006 + aa, band);
	float shimmer = pow(0.5 + 0.5 * sin(angle * 9.0 - TIME * 1.7), 14.0);
	float sparks = exp(-band * 46.0) * shimmer;
	float inner = exp(-abs(r - 0.966) * 130.0) * shimmer;
	ALBEDO = mix(vec3(1.0,0.44,0.07), vec3(1.0,0.87,0.52), min(rim * 0.8 + sparks, 1.0));
	ALPHA = clamp(rim + sparks * 0.69 + inner * 0.7 + exp(-band * 40.0) * 0.39, 0.0, 1.0);
}
