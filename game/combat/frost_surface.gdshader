shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float fade = 1.0;
varying vec2 ground;
void vertex() {
	ground = VERTEX.xz;
}
void fragment() {
	vec2 p = ground * 8.0;
	float facet = fract(sin(dot(floor(p + p.yx * vec2(0.4,-0.3)),vec2(27.1,61.3))) * 231.12);
	float veins = smoothstep(0.87, 1.0, abs(sin(p.x + p.y * 1.7 + facet * 1.2)));
	float edge = smoothstep(0.76,0.97, UV.x);
	ALBEDO = mix(vec3(0.035,0.39,0.64), vec3(0.75,1.0,1.0), 0.27*facet + 0.19*veins + edge * 0.69);
	ALPHA = (0.73 + 0.24*edge) * fade;
}
