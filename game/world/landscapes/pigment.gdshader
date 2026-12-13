shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
uniform int motion = 0;
uniform float power = 1.0;
varying vec3 surface;
void vertex() {
	surface = VERTEX;
	if (motion == 1) {
		float gust = sin(TIME*1.8 + VERTEX.x*2.0 + VERTEX.z)*0.085;
		VERTEX.x += gust * max(VERTEX.y,0.);
	} else if (motion == 2) {
		VERTEX.z += 0.16*sin(VERTEX.x*4.0 - TIME*4.0);
		VERTEX.y += 0.068*sin(VERTEX.x*5.0 - TIME*3.1);
	} else if (motion == 3) {
		VERTEX.x += 0.036*max(VERTEX.y-1.6,0.)*sin(TIME*1.52+VERTEX.x);
	}
}
void fragment() {
	vec3 c = pow(max(COLOR.rgb,vec3(0.0)),vec3(.47));
	vec2 uv = surface.xy + surface.z*vec2(.4,.85);
	vec3 n = texture(noise_tex, uv*.62).rgb;
	float grain = dot(n-.5,vec3(.32,.21,.17));
	// Cool dark cliff faces and painted roof tiles take stronger rock grain.
	vec3 grain_tex = texture(rock,(surface.xz+surface.y*vec2(.39,.68))*.38).rgb;
	float weight = 1.-smoothstep(.32,.65,max(c.r,max(c.g,c.b)));
	c *= mix(vec3(1.),.31+grain_tex*3.21,weight);
	float light = smoothstep(.90,.985,c.r)*smoothstep(.52,.66,c.g);
	float crystal = smoothstep(.79,.96,c.b)*smoothstep(.36,.62,c.g);
	light *= 1.-smoothstep(.39,.67,c.b);
	float pulse = .93+.07*sin(TIME*4.6+surface.x*1.7+surface.z);
	float glint = pow(max(0.,sin(surface.y*4.2-TIME*1.7+n.y*.7)),12.);
	float edge = pow(1.-abs(NORMAL.z),3.);
	ALBEDO = c*(.72+grain);
	EMISSION = c*(.25+grain*.31+light*pulse*power*.68+crystal*(.24+.29*glint)*power)
		+ vec3(.075,.088,.152)*edge;
}
