shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float age = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float wave = sin(15.0 * r - age * 9.0 + sin(p.x * 10.0 + age) + cos(p.y * 8.0));
	float heat = clamp(1.0 - r + wave * 0.21, 0.0, 1.0);
	float edge = smoothstep(0.92, 0.97, r) * (1.0 - smoothstep(0.97, 1.0, r));
	float sparks = smoothstep(0.965, 1.0, sin(p.x * 17.0 + p.y * 4.0 + age) * sin(p.y * 27.0 - age * 6.0));
	ALBEDO = mix(vec3(0.9, 0.19, 0.025), vec3(1.0, 0.80, 0.18), heat * 0.67 + edge * 0.35 + sparks);
	ALPHA = (0.24 + heat * 0.23 + edge * 0.44 + sparks * 0.33) * (1.0 - smoothstep(0.98, 1.0, r)) * smoothstep(0.0, 0.22, 2.0 - age);
}
