shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 pos;
varying vec3 axis;
void vertex() {
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	axis=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec3 w=pow(abs(axis),vec3(4.));
	w/=max(.001,w.x+w.y+w.z);
	vec3 p=pos*.53;
	vec3 surface=texture(rock,p.xy).rgb*w.z+texture(rock,p.zy).rgb*w.x+texture(rock,p.xz).rgb*w.y;
	vec3 spots=texture(grain,p.xy*.69+p.z*.3).rgb;
	vec3 c=COLOR.rgb*(.41+2.81*surface+.23*spots);
	float brass=smoothstep(.061,.19,COLOR.r-COLOR.b);
	float gleam=pow(1.-abs(NORMAL.z),3.);
	ALBEDO=c*(.97+brass*.36);
	EMISSION=c*(.19+.12*brass)+vec3(.2,.13,.063)*gleam*brass;
	ROUGHNESS=.75;
}
