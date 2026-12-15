shader_type canvas_item;
render_mode unshaded;

// Keep the lantern, tower and moon in frame. On wide phones extend the
// unlit left edge under the menu rather than cropping both sky and feet.
uniform float aspect = 1.7777778;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float ratio = aspect * TEXTURE_PIXEL_SIZE.x / TEXTURE_PIXEL_SIZE.y;
	float x = 1.0 - (1.0 - UV.x) * ratio;
	if (ratio < 1.0) {
		x = UV.x * ratio + 0.63 * (1.0 - ratio);
	}
	vec4 art = texture(TEXTURE, vec2(max(x, 0.0), UV.y));
	float edge = smoothstep(1.0, 1.14, ratio) * (1.0 - smoothstep(-0.03, 0.22, x));
	// Narrow displays place the controls over the valley. Darken only that area.
	float shade = (1.0 - smoothstep(0.78, 1.0, ratio)) * (1.0 - smoothstep(0.36, 0.61, UV.x));
	COLOR = vec4(mix(art.rgb, vec3(0.013, 0.078, 0.11), max(edge, 0.78 * shade)), art.a) * tint;
}
