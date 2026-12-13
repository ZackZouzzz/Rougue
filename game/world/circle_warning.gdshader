shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float fuse_progress = -1.0;

void fragment() {
	vec2 offset = UV * 2.0 - 1.0;
	float radius = length(offset);
	float outline = smoothstep(0.89, 0.94, radius);
	float spokes = step(0.66, fract(atan(offset.y, offset.x) * 3.82 + radius * 2.0));
	ALBEDO = mix(vec3(0.79, 0.08, 0.15), vec3(1.0, 0.57, 0.35), max(outline, spokes * 0.55));
	ALPHA = (0.34 + 0.57 * max(outline, spokes * 0.48)) * (1.0 - smoothstep(0.98, 1.0, radius));
	if (fuse_progress >= 0.0) {
		// The fixed perimeter is the hit radius. The bright ring reaches it on detonation.
		float front = 1.0 - smoothstep(0.018, 0.055, abs(radius - fuse_progress * 0.94));
		ALBEDO = mix(ALBEDO, vec3(1.0, 0.94, 0.47), front);
		ALPHA = max(ALPHA, front);
	}
}
