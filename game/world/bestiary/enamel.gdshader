shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float hurt = 0.0;
uniform float frost = 0.0;
uniform float flare = 0.0;
uniform float rage = 0.0;
uniform float armor = 0.0;
uniform bool batched = false;
uniform sampler2D brush_map : filter_linear_mipmap, repeat_enable;
uniform vec2 expression = vec2(0.0,0.5);
uniform vec3 bend = vec3(0.0);
varying vec2 impact;
varying vec2 gaze;
varying vec3 local;
varying vec3 pigment;

void vertex() {
	impact = batched ? INSTANCE_CUSTOM.xy : vec2(hurt, frost);
	gaze = batched ? INSTANCE_CUSTOM.zw : expression;
	local = VERTEX;
	VERTEX += bend * (1.0-COLOR.a);
	pigment = sqrt(max(COLOR.rgb, vec3(0.0)));
}

// Glazed iris on the domed eye surface, with a moving pupil and two catchlights.
float disc(vec2 q, float radius, float aa) {
	return 1.0 - smoothstep(radius-aa,radius+aa,length(q));
}

vec3 lens(vec2 uv, float aa, vec3 base) {
	vec2 q = (uv-0.5)/0.47;
	vec2 pupil = q-vec2((gaze.y-0.5)*0.39,0.064);
	float purple = smoothstep(0.46,0.79,base.b);
	vec3 flame = mix(vec3(1.0,0.54,0.055),vec3(0.92,0.41,1.0),purple);
	vec3 iris = mix(base*0.68,flame,0.81-0.72*smoothstep(-0.39,0.32,q.y));
	float rays = cos(atan(pupil.y,pupil.x+0.0001)*19.0+length(pupil)*5.0);
	iris *= 1.05+0.13*rays*(1.0-smoothstep(0.03,0.17,aa));
	iris = mix(iris,vec3(0.056,0.017,0.065),disc(pupil*vec2(1.38,0.91),0.585,aa));
	iris += 0.22*vec3(0.73,0.74,1.0)*disc(q-vec2(-0.14,0.69),0.54,aa);
	iris += vec3(1.05,1.0,0.92)*disc(q-vec2(-.26,.37),.21,aa);
	iris += vec3(.79,.72,.66)*disc(q-vec2(.26,-.28),.093,aa);
	float lid = smoothstep(0.93-aa,1.03+aa,abs(q.y+0.13*q.x*q.x)+gaze.x*1.3);
	return mix(vec3(.072,.028,.073),iris,disc(q,.951,aa)*(1.0-lid));
}

// Each patch carries its surface class in U and baked occlusion in V.
// A single shader serves the animated parts and the chase crowd.
void fragment() {
	float brass = 1.0-step(0.09,abs(UV.x-0.2));
	float ivory = 1.0-step(0.09,abs(UV.x-0.4));
	float glow = step(0.51,UV.x)*(1.0-step(0.89,UV.x));
	float shell = step(0.91,UV.x)*(1.0-step(1.1,UV.x));
	float shade = clamp(UV.y,0.0,1.0);
	float visible = 1.0-shade*(0.65-0.52*glow);
	vec3 n = NORMAL;
	float edge = pow(1.0-clamp(abs(n.z),0.0,1.0),2.4);
	float sky = smoothstep(-0.6,0.95,n.y-n.x*0.45);
	float gloss = max(0.0,dot(n,vec3(-0.34,0.56,0.755)));
	float gleam = pow(gloss,15.0) + 0.28*pow(gloss,5.0);
	float band = 1.0-smoothstep(0.03,0.28,abs(n.y+n.x*0.24-0.31));
	vec2 grain_uv = local.xy+local.z*vec2(.52,-.91);
	vec3 stroke = texture(brush_map,grain_uv*1.75).rgb-0.5;
	float matte = 1.0-max(max(brass,glow),max(shell,ivory));
	float wear = stroke.r*.21 + stroke.g*.34*matte + stroke.b*.38*brass;
	vec3 paint = pigment * (1.0+wear*(1.0-glow));
	paint += vec3(0.023,0.031,0.057)*sky*(1.0-glow);
	paint *= mix(vec3(0.78,0.76,0.94),vec3(1.12,1.08,1.09),sky);
	paint *= 1.0+brass*(band*0.33-0.12);
	paint += shell*vec3(.18,.12,.28)*(.5+.5*sin(12.0*n.x+8.0*n.y+stroke.r*3.0));
	paint += vec3(.031,.014,.051)*matte*sky*(1.0-shade);
	vec3 bounce = vec3(.41,.061,.018)*UV2.x+vec3(.16,.041,.47)*UV2.y;
	paint = mix(paint,vec3(0.45,0.86,1.0),impact.y*0.72);
	paint = mix(paint,vec3(1.0,0.62,0.18),armor*0.36);
	vec3 rim = mix(vec3(0.12,0.19,0.32),vec3(0.97,0.21,0.07),rage);
	vec3 glints = vec3(1.0,0.8,0.41)*brass*(0.47*gleam+0.15*band)
		+ vec3(0.79,0.87,1.0)*(0.23*ivory+0.38*shell+0.045)*gleam
		+ vec3(0.12,0.27,0.27)*shell*edge;
	ALBEDO = paint * visible * 0.82;
	EMISSION = visible*(paint*(0.38+glow*(0.89+flare*1.35))
		+ glints + edge*rim*(0.4+sky)+bounce*(1.0+.47*flare))
		+ vec3(0.83,0.39,0.08)*armor*edge
		+ vec3(1.0,0.55,0.36)*impact.x + vec3(0.15,0.49,0.72)*impact.y*edge;
	float aa = clamp(length(fwidth(UV2))*.71,.015,.32);
	if(UV.x>1.1){
		ALBEDO = vec3(0.);
		EMISSION = mix(lens(UV2,aa,pigment),vec3(.58,.88,1.),impact.y*.76)
			+vec3(.8,.42,.27)*impact.x;
	}
}
