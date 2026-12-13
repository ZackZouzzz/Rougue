shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D noise_tex : repeat_enable,filter_linear_mipmap;
uniform vec4 shade : source_color;
void fragment(){
	vec2 p=UV*vec2(9.,6.);
	vec3 ridges=texture(noise_tex,p*vec2(.38,1.2)).rgb;
	float mist=texture(noise_tex,p*.35-vec2(TIME*.016,0.)).g;
	ALBEDO=shade.rgb*(.41+ridges.r*.75+mist*.63);
}
