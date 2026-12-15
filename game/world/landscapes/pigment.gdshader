shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
uniform int motion = 0;
uniform float power = 1.0;
uniform int landscape = 0;
uniform vec4 lit_districts = vec4(0.);
uniform sampler2D heartwood : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool has_timber = false;
uniform float squall = 0.;
varying vec3 surface;
varying float response;
void vertex() {
	surface = VERTEX;
	response = 0.;
	// Scenery batches share the arena origin, including the two belfries.
	if (landscape == 1) {
		// West tree, north inn, then the southern cart and lanterns.
		response = VERTEX.z > .0 ? lit_districts.z :
			(VERTEX.x < -2. ? lit_districts.x : lit_districts.y);
	} else if (landscape == 2) {
		int sector = (VERTEX.x > 0. ? 1 : 0) + (VERTEX.z > 0. ? 2 : 0);
		response = lit_districts[sector];
	}
	if (motion == 1) {
		float gust = sin(TIME*1.8 + VERTEX.x*2.0 + VERTEX.z)*0.085;
		if (landscape==1) {
			gust += (.115+.19*squall)*sin(VERTEX.x*1.31+VERTEX.z*.81-TIME*2.54);
		}
		VERTEX.x += gust * max(VERTEX.y,0.);
	} else if (motion == 2) {
		VERTEX.z += 0.16*sin(VERTEX.x*4.0 - TIME*4.0);
		VERTEX.y += 0.068*sin(VERTEX.x*5.0 - TIME*3.1);
	} else if (motion == 3) {
		VERTEX.x += (.036+.048*squall)*max(VERTEX.y-1.6,0.)*sin(TIME*1.52+VERTEX.x);
	}
}
void fragment() {
	vec3 c = pow(max(COLOR.rgb,vec3(0.0)),vec3(.47));
	vec2 uv = surface.xy + surface.z*vec2(.4,.85);
	vec3 n = texture(noise_tex, uv*.62).rgb;
	if (has_timber) {
		// Route the grain around the trunk. Leave glass, metal and slate alone.
		vec2 st = vec2(surface.x+.43*surface.z,surface.y-.27*surface.z);
		st.x += .12*sin(st.y*2.3+surface.x)+.073*n.r;
		vec3 bark = texture(heartwood,st*vec2(.185,.231)).rgb;
		float brown = smoothstep(.025,.165,c.r-c.b)*(1.-smoothstep(.64,.88,c.r));
		c *= mix(vec3(1.),clamp(.54+vec3(3.,6.,8.)*bark,vec3(.62),vec3(1.48)),brown);
	}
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
	if (landscape == 1) {
		// Window glass and tree lanterns kindle while the timber stays dark.
		float ember = smoothstep(.81,.99,c.r)*smoothstep(.44,.68,c.g);
		ALBEDO *= 1. - .34*ember*(1.-response);
		EMISSION *= 1. - .73*ember*(1.-response);
		EMISSION += vec3(1.,.52,.13)*pulse*response*(.78*ember+.075);
	} else if (landscape == 2) {
		// Keep the silhouette of the silent quarter legible against the sky.
		ALBEDO *= mix(vec3(1.),vec3(.43,.55,.74),response);
		EMISSION *= 1. - .87*response;
	}
}
