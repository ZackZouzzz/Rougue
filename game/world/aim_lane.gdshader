shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

void fragment() {
	float x = abs(UV.x - 0.5);
	float dash = fract(UV.y * 14.0 + x * 0.6);
	float arrow = step(0.76, dash);
	float line = (1.0 - step(0.10, x)) * step(0.31, dash);
	ALBEDO = mix(vec3(1.0, 0.15, 0.05), vec3(1.0, 0.74, 0.25), arrow);
	ALPHA = max(arrow, line) * 0.95;
}
