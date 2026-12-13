shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// The bridge spans, banks and railway use vertex-painted meshes without UVs.
// Work in local space so growth rings stay attached as the drawbridge rotates.
uniform int kind = 0; // 0 planks, 1 banks, 2 tracks
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
uniform float ford;
uniform float socket_depth;
uniform bool refract_ready;
uniform vec2 pulse_center;
uniform float pulse;
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
	if (kind == 1 && abs(VERTEX.z-ford)<1.02 && abs(VERTEX.x)<1.52) {
		// The old ford was a perfect 5x3 grid. Break up just the stone contours.
		VERTEX.x += .074*sin(local_pos.z*6.4+local_pos.x*2.45);
		VERTEX.z += .092*cos(local_pos.x*4.7-local_pos.z*2.4);
	}
}

void fragment() {
	vec2 p = local_pos.xz;
	vec3 c = pow(max(COLOR.rgb,vec3(0.)),vec3(.47));
	vec3 grain = texture(noise_tex,p*vec2(2.83,.31)+local_pos.y*.75).rgb;
	vec3 light = vec3(0.);
	if (kind == 1) {
		vec3 basalt = texture(rock,(p+local_pos.y*vec2(.4,.78))*.56).rgb;
		float stone = 1.-smoothstep(.09,.18,abs(c.r-c.b));
		float damp = (1.-smoothstep(.0,.16,local_pos.y))*stone;
		c *= mix(vec3(1.),.37+basalt*3.1,stone);
		c *= mix(vec3(1.),vec3(.52,.75,.79),damp);
		if (abs(p.y-ford)<1.04 && abs(p.x)<1.53) {
			float rim = 1.-smoothstep(.007,.03,local_pos.y+.006*(grain.b-.5));
			c = mix(c, vec3(.76,.67,.51),smoothstep(.003,.03,local_pos.y)*.63);
			c += vec3(.04,.14,.10)*smoothstep(.58,.78,grain.g);
			light += vec3(.14,.37,.39)*rim*(.36+.6*grain.r);
		}
		light += c*smoothstep(.89,.99,c.r)*smoothstep(.49,.68,c.g)*.61;
	} else {
		float metal = smoothstep(.39,.53,c.g)*smoothstep(.50,.69,c.r);
		float fiber = smoothstep(.45,.53,grain.r+.08*grain.b);
		c *= mix(.69+.39*grain.g+.16*fiber,.83+.27*grain.r,metal);
		light += vec3(.24,.15,.05)*metal*smoothstep(.54,.86,grain.b);
		if (kind == 2) {
			// Branch discs indicate a refraction socket, never a charging station.
			vec2 q = vec2(p.x,abs(p.y)-socket_depth);
			float r = length(q);
			if (r < .48 && local_pos.y > .054) {
				float ray = abs(abs(q.x)-.72*max(0.,q.y));
				float glyph = (1.-smoothstep(.016,.038,ray))*(1.-smoothstep(.19,.22,abs(q.y)));
				float ring = 1.-smoothstep(.012,.033,abs(r-.373));
				light += vec3(.19,.89,.88)*(glyph+ring)*(refract_ready ? .8+.16*sin(4.*TIME) : .24);
			}
			float dist = length(p-pulse_center);
			light += vec3(.18,.77,.95)*pulse*(1.-smoothstep(.07,.27,abs(dist-1.7*(1.-pulse))));
		}
	}
	ALBEDO = c*.72;
	EMISSION = c*.25 + light;
}
