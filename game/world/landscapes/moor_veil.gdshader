shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float storm;
uniform float clock;
uniform float dusk;
uniform bool ray;
uniform float cleared;
void fragment() {
	vec2 p = UV;
	float u = p.x-.5;
	float border = smoothstep(0.,.28,p.y)*(1.-smoothstep(.52,1.,p.y));
	float amount;
	vec3 tint;
	if(ray){
		float axis = u/(.19+p.y*.78);
		float bands = texture(grain,vec2(axis*.77+clock*.019,.14)).r;
		amount = (1.-smoothstep(.14,.48,abs(axis)))*bands*bands*border;
		tint = vec3(1.,.74,.34);
		amount *= (.51-.34*storm+.22*cleared);
	} else {
		vec3 curl = texture(grain,p*vec2(1.47,.55)-vec2(clock*.019,0.)).rgb;
		float density = texture(grain,p*vec2(2.7,1.17)+curl.bg*.096-vec2(.052,.005)*clock).g;
		tint = mix(vec3(.58,.39,.61),vec3(.34,.36,.57),dusk);
		amount = (.27+.18*storm)*smoothstep(.19,.83,density)*border*(1.-smoothstep(.29,.5,abs(u)));
	}
	ALBEDO = tint;
	ALPHA = amount;
}
