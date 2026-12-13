shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform float age = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float angle = atan(p.y, p.x + 0.0001);
	float sun = pow(0.5 + 0.5 * cos(angle * 12.0), 4.0);
	float r = 0.12 + 0.81 * (1.0 - pow(1.0 - age, 2.0));
	float front = abs(radius - r);
	float ray = abs(radius - r * (0.74 + 0.19 * sun));
	float fire = exp(-front * 66.0) + 0.56 * exp(-ray * 87.0);
	float haze = exp(-front * 10.0) * (0.56 + 0.3 * sun);
	ALBEDO = vec3(1.,0.79,0.38) * fire + vec3(1.,0.44,0.09) * haze;
	ALPHA = (1.0 - smoothstep(0.58, 1.0, age)) * (1.0 - smoothstep(0.94, 1.0, radius));
}
