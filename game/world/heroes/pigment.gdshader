shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float hurt = 0.0;
uniform float radiance = 0.0;
uniform vec3 dye : source_color = vec3(1.0);
varying vec3 local;

void vertex() {
	local = VERTEX;
}

float fleck(vec3 point) {
	vec3 p = fract(floor(point) * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z) - 0.5;
}

void fragment() {
	// The GLBs store linear vertex pigments. Keep the dark folds readable in the cave.
	vec3 pigment = pow(max(COLOR.rgb, vec3(0.0)), vec3(0.49)) * dye;
	float grain = fleck(local * 161.0) * 0.09 + fleck(local * 54.0) * 0.045;
	pigment *= 1.0 + grain * (1.0 - smoothstep(0.004, 0.014, length(fwidth(local))));
	float edge = pow(1.0 - clamp(abs(NORMAL.z), 0.0, 1.0), 3.0);
	ALBEDO = pigment * 0.78;
	EMISSION = pigment * (0.32 + radiance)
		+ vec3(0.12, 0.17, 0.23) * edge
		+ vec3(0.91, 0.55, 0.36) * hurt;
}
