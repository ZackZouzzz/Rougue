shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 tint : source_color;
uniform float power = 1.0;
uniform float star = 0.0;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mat4(vec4(scale,0.,0.,0.), vec4(0.,scale,0.,0.),
		vec4(0.,0.,scale,0.), MODELVIEW_MATRIX[3]);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv);
	float glow = pow(max(0.0, 1.0 - d), 3.3);
	float rays = exp(-abs(uv.x * uv.y) * 96.0) * glow;
	ALBEDO = tint * (glow * 0.85 + rays * star) + vec3(smoothstep(0.86, 1.0, glow));
	ALPHA = power * (0.94 + 0.06 * sin(TIME * 11.0));
}
