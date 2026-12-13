shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 blade;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float t = min(1., VERTEX.y*2.75);
	float gust = sin(dot(root.xz,vec2(1.85,.76))-TIME*2.14);
	float ripple = sin(root.z*4.1+root.x*3.28-TIME*3.56);
	vec3 world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world.x += (.14+.17*gust+.042*ripple)*t*t*length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world,1.);
	blade = COLOR.rgb * (vec3(.21,.22,.29) + vec3(.76,.73,.69)*t*(.86+.22*gust));
}

void fragment() {
	ALBEDO = blade;
}
