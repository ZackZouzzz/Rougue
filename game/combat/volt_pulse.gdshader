shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 tint : source_color;
uniform float age = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.08;
	float d = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float ripple = 0.013 * sin(a * 27.0 + age * 8.0) + 0.007 * cos(a * 56.0);
	float gap = smoothstep(-0.42, 0.35, cos(a * 8.0 + age * 3.0));
	float rim = abs(d - 0.977 - ripple);
	float arc = (1.0 - smoothstep(0.002, 0.014, rim)) * gap;
	float wave = exp(-abs(d - mix(0.1, 0.98, smoothstep(0.0, 0.78, age))) * 33.0);
	ALBEDO = tint * (arc + 0.27 * wave + 0.2 * gap * exp(-rim * 26.0));
	ALPHA = 0.76 * (1.0 - smoothstep(0.14, 1.0, age));
}
