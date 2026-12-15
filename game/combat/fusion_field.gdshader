shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 tint : source_color;
uniform float age;
uniform bool steam;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.08;
	float d = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float fade = (1.0 - smoothstep(0.55, 1.0, age)) * (1.0 - smoothstep(0.85, 1.0, d));
	float ridge = exp(-80.0 * abs(d - 0.96));
	if (steam) {
		float mist = sin(p.x * 9.0 + sin(p.y * 10.0 + age * 3.0) * 2.0);
		float curl = cos(p.y * 14.0 + age * 6.0 + mist * 2.0);
		float frost = pow(0.5 + 0.5 * curl, 3.0);
		ALBEDO = mix(tint, vec3(1.0, 0.88, 0.65), 0.45 + 0.4 * mist);
		ALPHA = (0.15 + frost * 0.33) * fade + 0.52 * ridge * (1.0 - age);
	} else {
		float spiral = a * 3.0 + 9.0 * d - age * 8.0;
		float tongues = 0.5 + 0.5 * cos(spiral + sin(a * 7.0 + age * 4.0) * 0.3);
		ALBEDO = mix(vec3(1.0, 0.12, 0.02), tint, tongues * (1.0 - d));
		ALPHA = (0.12 + pow(tongues, 5.0) * 0.88) * fade + ridge * 0.45 * (1.0 - age);
	}
}
