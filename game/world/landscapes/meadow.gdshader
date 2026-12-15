shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 blade;
uniform vec2 traveler = vec2(-100.);
uniform float squall = 0.;
uniform float dusk = 0.;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float t = min(1., VERTEX.y*2.75);
	float gust = sin(dot(root.xz,vec2(1.31,.81))-TIME*2.54);
	float ripple = sin(root.z*4.1+root.x*3.28-TIME*3.56);
	vec3 world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world.x += (.14+(.17+.16*squall)*gust+.042*ripple)*t*t*length(MODEL_MATRIX[0].xyz);
	vec2 away = root.xz-traveler;
	float bend = (1.-smoothstep(.12,.9,length(away)))*t;
	world.xz += (away+vec2(.07,.04))*.62*bend;
	world.y -= VERTEX.y*.52*bend;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world,1.);
	blade = COLOR.rgb * (vec3(.21,.22,.29) + vec3(.76,.73,.69)*t*(.86+.22*gust));
	blade *= mix(vec3(1.),vec3(.67,.71,.93),dusk);
}

void fragment() {
	ALBEDO = blade;
}
