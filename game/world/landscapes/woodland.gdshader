shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 colour;

void vertex() {
	vec3 p = VERTEX;
	// Muted distant ridges and moving ground fog below the firs.
	float far_bank = smoothstep(9.6, 14.6, abs(p.z));
	float drift = sin(p.x * .69 - .32 * TIME + p.z * .6);
	float mist = 1. - smoothstep(.15, 1.59, p.y + .23 * drift);
	vec3 pigment = pow(max(COLOR.rgb, vec3(0.)), vec3(.47));
	colour = mix(pigment * vec3(.84, .82, 1.05), vec3(.44, .32, .51), far_bank * .69);
	colour = mix(colour, vec3(.51, .33, .52), mist * (.52 + .14 * drift));
}

void fragment() {
	ALBEDO = colour;
}
