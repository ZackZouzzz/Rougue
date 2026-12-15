shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float phase = -1.0;
uniform bool echo = false;
uniform bool preview = false;
uniform bool double_pass = false;

void fragment() {
	// The caster drives phase so pausing and LAN snapshots freeze the flame front.
	float side = abs(UV.y * 2.0 - 1.0);
	float x = phase > 1.0 ? 1.0 - UV.x : UV.x;
	float front = phase > 1.0 ? phase - 1.0 : phase;
	float edge = smoothstep(0.89, 0.96, side);
	float wick = 1.0 - smoothstep(0.045, 0.12, side);
	float chevron = 1.0 - smoothstep(0.03, 0.12, abs(fract(x * 5.0 + side * 0.42) - 0.5));
	float blaze = 1.0 - smoothstep(0.0, 0.24, abs(x - front));
	float charge = clamp(phase + 1.0, 0.0, 1.0);
	vec3 ember = echo ? vec3(0.84,0.38,1.0) : vec3(1.0,0.30,0.075);
	vec3 light = double_pass ? vec3(1.0,0.88,0.26) : vec3(1.0,0.66,0.29);
	float lines = max(wick * (0.4 + 0.6 * charge), max(chevron * 0.7, edge * 0.55));
	vec3 obsidian = vec3(0.055,0.012,0.12);
	vec3 seam = mix(ember, light, max(edge, wick));
	ALBEDO = mix(mix(obsidian, seam, lines), mix(ember, vec3(1.0,0.31,0.54), side), blaze);
	ALPHA = clamp(0.38 + lines * 0.69 + blaze * 0.42, 0.0, 1.0);
	if (preview) {
		ALBEDO = mix(vec3(0.61, 0.18, 1.0), vec3(1.0, 0.80, 1.0), chevron);
		ALPHA = max(0.6 * edge, chevron * (1.0 - smoothstep(0.5, 0.7, side)));
	}
}
