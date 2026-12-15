shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float shadow = 1.0 - smoothstep(0.04, 0.99, dot(q,q));
	ALBEDO = vec3(0.029,0.015,0.053);
	ALPHA = shadow * shadow * 0.47;
}
