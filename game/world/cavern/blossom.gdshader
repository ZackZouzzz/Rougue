shader_type spatial;
render_mode cull_disabled, unshaded;
varying vec3 petal;
void vertex() {
	petal = VERTEX;
}
void fragment() {
	float lobe = .5 - .5 * cos(6. * atan(petal.z, petal.x + .00001));
	float skirt = 1. - smoothstep(-.47, .08, petal.y);
	vec3 shell = mix(vec3(.63, .48, .60), vec3(1., .85, .58), skirt);
	shell *= .84 + .20 * lobe;
	// Olive cap and warm light transmitted through the scalloped rim.
	shell = mix(shell, vec3(.38, .51, .17), smoothstep(.19, .39, petal.y));
	ALBEDO = shell + vec3(.19, .18, .075) * skirt;
}
