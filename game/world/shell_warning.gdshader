shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// PlaneMesh local +Z is the direction locked by the guard.
varying vec2 ground;
void vertex() {
	ground = VERTEX.xz;
}
void fragment() {
	float r = length(ground);
	float front = step(0.0, ground.y);
	float width = mix(0.025, 0.09, front);
	float arc = 1.0 - smoothstep(width, width + 0.025, abs(r - 0.85));
	float chevron = 1.0 - smoothstep(0.025, 0.055, abs(ground.y + 1.0 - abs(ground.x)));
	chevron *= 1.0 - smoothstep(0.14, 0.19, abs(ground.x));
	ALBEDO = mix(vec3(0.17, 1.0, 0.75), vec3(1.0, 0.58, 0.12), front);
	ALPHA = max(arc, chevron) * 0.95;
}
