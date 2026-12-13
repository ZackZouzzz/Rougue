shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D moss : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 pos;
varying vec3 facing;

void vertex() {
	pos = VERTEX;
	facing = NORMAL;
}

void fragment() {
	vec2 uv = UV * vec2(1., .13);
	vec3 cloud = texture(grain, pos.xy * .45 + pos.z * .14).rgb;
	vec3 bands = texture(grain, uv * vec2(2., 2.8) + .054 * cloud.gb).rgb;
	float ridge = smoothstep(.16, .84, .64 * bands.r + .36 * bands.b);
	vec3 bark = mix(vec3(.13,.095,.086), vec3(.46,.295,.162), ridge);
	vec3 growth = texture(moss, pos.xy * .61 + pos.z * .46).rgb;
	float cover = smoothstep(.51, .85, cloud.g + .2 * facing.y - .16 * facing.x + .33 * (bands.g - .5));
	ALBEDO = mix(bark, growth * vec3(.92, .77, .66), cover);
	ALBEDO *= (.63 + .37 * smoothstep(-.05,.42,pos.y)) * (.67 + .34 * cloud.b);
	EMISSION = ALBEDO * .29;
	ROUGHNESS = .93;
}
