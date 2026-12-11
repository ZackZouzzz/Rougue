shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

void fragment() {
	float hatch = step(0.58, fract(UV.x * 3.0 + UV.y * 8.0));
	float border = 1.0 - step(0.06, min(UV.x, 1.0 - UV.x));
	float arrow = step(0.83, UV.y) * step(abs(UV.x - 0.5), (1.0 - UV.y) * 2.5);
	ALBEDO = mix(vec3(0.72, 0.07, 0.10), vec3(1.0, 0.43, 0.35), max(border, arrow));
	ALPHA = max(0.35 + hatch * 0.28, max(border, arrow) * 0.9);
}
