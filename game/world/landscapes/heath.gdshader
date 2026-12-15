shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec2 traveler = vec2(-100.);
uniform float squall = 0.;
uniform float dusk = 0.;
varying vec3 hue;

void vertex(){
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	float gust = sin(dot(root.xz,vec2(1.31,.81))-TIME*2.54);
	float v = VERTEX.y*VERTEX.y;
	p.x += v*((.11+.22*squall)+(.18+.18*squall)*gust+.029*sin(root.x*4.-TIME*6.));
	vec2 d = root.xz - traveler;
	float push = (1.-smoothstep(.08,1.04,length(d)))*v;
	p.xz += (d+vec2(.031,.07))*push*1.17;
	p.y = mix(p.y,root.y+.08,push);
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
	float shade = smoothstep(0.,.75,VERTEX.y);
	hue = COLOR.rgb*(.25+shade*(.67+.22*gust))*mix(vec3(1.),vec3(.67,.64,.88),dusk);
	hue += vec3(1.,.69,.39)*.15*pow(max(0.,gust),5.)*shade;
}
void fragment(){
	ALBEDO = hue;
}
