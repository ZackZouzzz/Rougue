shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable,filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform bool shaft;
void fragment(){
	vec2 p=UV;
	vec3 cloud=texture(noise_tex,p*vec2(.76,.34)-vec2(.028*TIME,.007*TIME)).rgb;
	float m=smoothstep(0.,.34,p.y)*(1.-smoothstep(.48,1.,p.y));
	if (shaft){
		float u=(p.x-.5)/(.18+.77*p.y);
		float streak=texture(noise_tex,vec2(u*.58-.01*TIME, .27)).r;
		m*=1.-smoothstep(.21,.48,abs(u));
		m*=.17+streak*streak;
	} else{
		m*=smoothstep(0.,.31,p.x)*(1.-smoothstep(.65,1.,p.x));
		m*=cloud.r*cloud.g+cloud.b*.37;
	}
	ALBEDO=tint.rgb;
	ALPHA=tint.a*m;
}
