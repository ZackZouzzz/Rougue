shader_type spatial;
render_mode diffuse_burley;

uniform vec4 slate : source_color = vec4(0.20, 0.27, 0.30, 1.0);
uniform vec4 joints : source_color = vec4(0.12, 0.17, 0.20, 1.0);
uniform vec4 brass : source_color = vec4(0.61, 0.49, 0.31, 1.0);

varying vec2 floor_position;

void vertex() {
	floor_position = VERTEX.xz;
}

void fragment() {
	vec2 tile = (floor_position + vec2(0.24)) / 0.48;
	vec2 tile_index = floor(tile);
	vec2 edge = min(fract(tile), 1.0 - fract(tile));
	float joint_mask = 1.0 - smoothstep(0.01, 0.035, min(edge.x, edge.y));
	float shade = 0.92 + fract(sin(dot(tile_index, vec2(127.1, 311.7))) * 43758.54) * 0.16;
	vec3 stone = mix(slate.rgb * shade, joints.rgb, joint_mask);

	float distance_to_spawn = length(floor_position);
	float spawn_ring = 1.0 - smoothstep(0.009, 0.021, abs(distance_to_spawn - 0.59));
	ALBEDO = mix(stone, brass.rgb, spawn_ring);
	ROUGHNESS = 0.9;
}
