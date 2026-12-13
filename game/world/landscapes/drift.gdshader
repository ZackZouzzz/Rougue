shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, skip_vertex_transform, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color;
uniform vec3 flow;
uniform bool leaf;
varying float fade;
varying float seed;

void vertex() {
	seed = fract(float(INSTANCE_ID)*.618034);
	float phase = 6.28318 * seed;
	float age = fract(TIME*(.107+.078*seed)+phase*4.);
	float t = TIME*(1.6+seed) + phase;
	vec3 drift = flow*(age-.5) + vec3(.29*cos(t), .13*sin(t*1.7), .34*sin(t));
	vec3 pos = MODEL_MATRIX[3].xyz + drift;
	float w = length(MODEL_MATRIX[0].xyz);
	float a = t*.88 + .72*sin(t);
	vec2 uv = VERTEX.xy*vec2(1.,.23+.55*abs(cos(t*1.8)));
	uv = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*uv;
	VERTEX = (VIEW_MATRIX*vec4(pos,1.)).xyz + vec3(w*uv,0.);
	fade = smoothstep(0.,.16,age)*(1.-smoothstep(.76,1.,age));
}

void fragment() {
	vec2 p = UV*2.-1.;
	float ridge = abs(p.y+.13*sin(p.x*3.4));
	float d = leaf ? abs(p.x)*abs(p.x)+ridge : abs(p.x)+abs(p.y);
	float mask = 1.-smoothstep(.64,1.,d);
	ALBEDO = tint.rgb*(.62+.68*seed+(.32-.32*smoothstep(.0,.19,ridge)));
	ALPHA = tint.a*mask*fade;
}
