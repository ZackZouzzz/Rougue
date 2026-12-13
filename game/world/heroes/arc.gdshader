shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 tint : source_color;
uniform float power = 1.0;
uniform float sections = 8.0;

float offset(float x, float frame) {
	return fract(sin(dot(vec2(x, frame), vec2(13.12, 73.74))) * 4135.71) - 0.5;
}

float bolt(float x, float frame) {
	return mix(offset(floor(x), frame), offset(floor(x) + 1.0, frame), fract(x));
}

void fragment() {
	float frame = floor(TIME * 17.0);
	float wave = sin(UV.y * PI);
	float x = UV.y * sections;
	float path = (bolt(x, frame) * 0.6 + bolt(x * 2.1, frame + 0.5) * 0.24) * wave;
	float d = abs(UV.x - 0.5 - path);
	float branch = abs(UV.x - 0.5 - path * 0.55 - 0.12 * wave);
	float core = 1.0 - smoothstep(0.014, 0.046, d);
	float flare = exp(-d * 10.0) + 0.4 * exp(-branch * 42.0);
	ALBEDO = vec3(core * 0.97) + tint * flare * 1.45;
	ALPHA = power;
}
