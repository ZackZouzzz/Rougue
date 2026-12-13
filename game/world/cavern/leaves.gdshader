shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
varying vec3 local;
void vertex() {
	local = VERTEX;
	float t = local.x;
	float gust = sin(TIME * 1.56 + MODEL_MATRIX[3].x * 1.7 + MODEL_MATRIX[3].z);
	// Round the shoulders, taper the tip and keep the petiole pinned.
	VERTEX.z *= 1.26 - .56 * t;
	VERTEX.y += t * t * (.064 * gust - .135 * t);
}
void fragment() {
	float t = local.x;
	float across = abs(local.z);
	// Fade the fine veins on distant foliage before they shimmer.
	float pixel = max(fwidth(local.z), .002);
	float vein = 1. - smoothstep(.0, .014 + pixel, across);
	float rib_phase = t - across * (.88 - .34 * t);
	float ribs = smoothstep(.32, .99, cos(rib_phase * 33.));
	ribs *= 1. - smoothstep(.035, .113, fwidth(rib_phase));
	vec3 green = COLOR.rgb * (.46 + .68 * t + .09 * ribs);
	green += vec3(.13, .15, .046) * vein * (.37 + t) * min(1., .025 / pixel);
	ALBEDO = green;
	EMISSION = green * .16;
}
