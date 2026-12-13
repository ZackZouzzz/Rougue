shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float bank;
uniform float east;
uniform float active_side;
uniform int phase;
uniform float seconds;
uniform float remaining;
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

float seam(float x, float w) {
	return 1.0 - smoothstep(w, w + 0.018, abs(x));
}

void fragment() {
	vec2 p = ground;
	float shore = min(abs(p.y) - bank, east - p.x);
	float d = abs(p.y) - bank;
	vec2 cell = p / vec2(1.25, 0.84);
	cell.x += 0.5 * mod(floor(cell.y), 2.0);
	vec2 edge = abs(fract(cell) - 0.5);
	float joint = smoothstep(0.475, 0.498, max(edge.x, edge.y));
	float grain = fract(sin(dot(floor(cell), vec2(73.6, 17.3))) * 1337.0);
	vec3 color;
	if (shore <= 0.0) {
		// Raised dry causeway, with pale green inlays and a brass compass on the east platform.
		color = mix(vec3(0.13, 0.24, 0.24), vec3(0.18, 0.31, 0.30), grain);
		color *= 1.0 - 0.23 * joint;
		color = mix(color, vec3(0.58, 0.82, 0.66), seam(shore + 0.08, 0.035));
		color = mix(color, vec3(0.06, 0.15, 0.16), seam(shore + 0.19, 0.045));
		if (p.x > east) {
			vec2 center = p - vec2(8.3, 0.0);
			float r = length(center);
			float tick = step(0.88, cos(24.0 * atan(center.y, center.x + 0.00001)));
			float ring = max(seam(r - 2.15, 0.018), seam(r - 1.96, 0.01 + 0.07 * tick));
			color = mix(color, vec3(0.66, 0.44, 0.20), ring * 0.77);
		}
	} else {
		vec2 tile = abs(fract((p + vec2(0.2, 0.0)) / vec2(3.0, 2.2)) - 0.5);
		float rim = smoothstep(0.477, 0.498, max(tile.x, tile.y));
		float ripple = sin(p.x * 3.0 + cos(p.y * 5.0)) * 0.042 + 0.026 * sin(p.x * 9.0);
		color = mix(vec3(0.115, 0.235, 0.30), vec3(0.235, 0.385, 0.42), 0.56 + ripple * 3.0);
		color = mix(color, vec3(0.36, 0.50, 0.48), rim * 0.52);
		color = mix(color, vec3(0.73, 0.75, 0.64), seam(shore, 0.045));
		if (active_side * p.y > 0.0 && phase >= 2) {
			float wave = fract(d * 1.45 + ripple + seconds * 1.45);
			float stripe = step(0.72, fract((p.x + d) * 1.6 + seconds * 0.6));
			if (phase == 2) {
				color = mix(color, vec3(0.76, 0.31, 0.045), 0.50 + 0.24 * stripe);
				float front = 5.75 * remaining / 3.0;
				color = mix(color, vec3(1.0, 0.97, 0.78), seam(d - front + ripple, 0.055));
			} else {
				color = mix(vec3(0.018, 0.13, 0.28), vec3(0.035, 0.45, 0.59), wave);
				color = mix(color, vec3(0.69, 0.97, 1.0), smoothstep(0.91, 0.99, wave));
			}
			// Chevrons point toward the safe causeway; motion uses the battle clock.
			float lane = abs(mod(p.x + 1.0, 2.0) - 1.0);
			float arrow = abs(mod(d + seconds * 1.05 - lane * 0.72, 1.55) - 0.77);
			color = mix(color, vec3(1.0, 0.96, 0.80), seam(arrow, 0.045) * (1.0 - smoothstep(0.26, 0.28, lane)));
		}
	}
	ALBEDO = color;
}
