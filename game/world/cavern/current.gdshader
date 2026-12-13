shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool molten = false;
uniform bool waterfall = false;
varying vec3 world;

float hash(vec2 p) {
	vec3 a = fract(vec3(p.xyx)*vec3(0.11369,0.13787,0.11119));
	a += dot(a,a.yzx + 19.19);
	return fract((a.x+a.y)*a.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void vertex(){
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	vec2 p = waterfall ? vec2(world.x*2.4,-world.y*0.52) : world.xz;
	float t = TIME*(molten ? 0.16 : 0.56);
	vec2 flow = waterfall ? vec2(0.0,t*2.0) : vec2(t*0.43,t);
	vec2 q = p-flow;
	float ripple = noise(q*2.3)+0.3*noise(p*5.2+flow);
	float eddy = noise(q*vec2(3.0,5.0)+ripple*2.3);
	if (molten) {
		float hot = 1.0-abs(eddy-0.47)*2.0;
		float heat = smoothstep(0.34,0.87,ripple+0.21*hot);
		vec3 crust = mix(vec3(0.115,0.032,0.09),vec3(0.56,0.075,0.023),heat);
		vec3 lava = mix(crust,vec3(1.0,0.31,0.01),smoothstep(0.67,1.02,hot)*heat);
		ALBEDO = mix(lava,vec3(1.0,0.73,0.19),smoothstep(1.06,1.19,hot+0.21*ripple)*heat);
		if(!waterfall){ ALBEDO *= 0.44+0.56*smoothstep(0.8,2.4,abs(p.y)); }
	} else {
		float wave = noise(p*vec2(4.0,23.0)-flow*2.5+ripple*3.0);
		float foam = smoothstep(0.83,1.04,0.41*eddy+0.67*wave+0.07*ripple);
		vec3 pool = mix(vec3(0.015,0.074,0.118),vec3(0.028,0.45,0.49),smoothstep(0.2,1.22,ripple+wave*0.15));
		if(waterfall){
			pool += vec3(0.27,0.33,0.42)*noise(q*vec2(7.0,1.3));
		}
		ALBEDO = mix(pool,vec3(0.59,0.95,1.0),foam*0.91);
	}
}
