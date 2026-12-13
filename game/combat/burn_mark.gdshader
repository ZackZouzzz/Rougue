shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mat4(vec4(scale,0.,0.,0.), vec4(0.,scale,0.,0.),
		vec4(0.,0.,scale,0.), MODELVIEW_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float tip = max(0.0, -p.y);
	p.x += tip * (0.26 + 0.15 * sin(p.y * 5.0));
	float body = length(vec2(p.x * (1.21 + tip * 1.8), (p.y - 0.09) * 1.13));
	float core = 1.0 - smoothstep(0.16, 0.56, length(vec2(p.x * 1.65, p.y - 0.34)));
	vec3 rim = mix(vec3(1.0,0.10,0.015), vec3(1.0,0.60,0.03), 1.0 - smoothstep(0.38,0.86,body));
	ALBEDO = mix(rim, vec3(1.0,0.98,0.62), core);
	ALPHA = 1.0 - smoothstep(0.79,0.98,body);
}
