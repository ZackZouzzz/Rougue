shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

void vertex() {
	MODELVIEW_MATRIX = mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.),MODELVIEW_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float a = atan(p.y,p.x+0.00001);
	float spiral = sin(a * 2.0 + d * 10.0 - TIME * 12.0);
	float edge = 0.41 + 0.052 * spiral;
	float rim = exp(-abs(d-edge)*27.0);
	float core = 1.0 - smoothstep(0.08,0.35,d);
	ALBEDO = mix(vec3(0.37,0.035,0.62),vec3(1.0,0.14,0.32),smoothstep(0.2,0.43,d))
		+ vec3(1.0,0.76,0.87)*core + vec3(1.,0.45,0.72)*rim;
	ALPHA = 1.0 - smoothstep(edge,0.98,d);
}
