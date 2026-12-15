shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform;
// 0 drifting lights, 1 moths, 2 rain, 3 distant birds, 4 chimney plume.
uniform int kind;
uniform vec2 traveler = vec2(0.);
uniform float storm;
uniform float dusk;
uniform float clock;
uniform float cleared;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
varying float fade;
varying float seed;
varying float flap;
void vertex() {
	seed = fract(float(INSTANCE_ID)*.618034);
	float cycle = seed * 6.283185;
	vec3 pos = MODEL_MATRIX[3].xyz;
	float scale = length(MODEL_MATRIX[0].xyz);
	float t = clock*(.84+.28*seed)+cycle;
	float tilt = 0.;
	vec2 shape = vec2(1.);
	fade = 1.;
	flap = sin(t*14.);
	if (kind < 2) {
		pos += vec3(.51*sin(1.35*t),.21*sin(1.61*t),.38*cos(1.17*t));
		vec2 from = pos.xz-traveler;
		float startle = 1.-smoothstep(.12,1.67,length(from));
		pos.xz += startle*normalize(from+vec2(.004,.002))*.79;
		pos.y += startle*.92;
		if (kind==0) {
			fade = (.54+.46*sin(2.53*t))*(.66+dusk*.22+cleared*.27)*(1.-storm*.41);
		} else {
			tilt=.52*sin(t*2.11);
			shape = vec2(.62+.38*flap, .93);
			fade = (1.-storm*.91)*(.76+.21*sin(t*2.));
		}
	} else if (kind==2) {
		float a = fract(clock*(2.11+.22*seed)+cycle);
		pos.y = (1.-a)*4.32;
		pos.x += (1.26+.58*storm)*a;
		shape = vec2(.049,1.);
		tilt = .42;
		fade = .36*storm*sin(a*3.14159);
	} else if (kind==3) {
		float a=fract((clock+4.7)/24.);
		pos.x += 40.*a-20.;
		pos.y += .24*sin(t*1.83);
		flap=sin(t*6.7);
		fade = .8*(1.-storm)*smoothstep(.12,.25,a)*(1.-smoothstep(.72,.88,a));
	} else {
		float a=fract(clock*.29+seed);
		pos += vec3(a*(1.47+storm*2.6)+.15*sin(3.63*a+clock)*a,2.78*a,.061*cos(2.*t));
		scale *= .29 + 1.67*a;
		fade = .33*sin(a*3.14159);
		tilt = t*.42;
	}
	vec2 v = VERTEX.xy*shape;
	v = mat2(vec2(cos(tilt),sin(tilt)),vec2(-sin(tilt),cos(tilt)))*v;
	VERTEX = (VIEW_MATRIX*vec4(pos,1.)).xyz+vec3(v*scale,0.);
}
void fragment() {
	vec2 p = UV*2.-1.;
	float d = dot(p,p);
	float opacity;
	vec3 color;
	if (kind==0) {
		float core = 1.-smoothstep(.002,.042,d);
		opacity = core+.50*pow(max(0.,1.-d),4.);
		color = mix(vec3(.98,.56,.06),vec3(.69,.91,.25),seed)+core*vec3(1.,.79,.43);
	} else if (kind==1) {
		vec2 q = vec2(abs(p.x),p.y);
		float wing = min(length((q-vec2(.49,-.23))*vec2(1.98,2.25)),length((q-vec2(.34,.34))*vec2(2.8,3.)));
		opacity = 1.-smoothstep(.71,1.,wing);
		color = mix(vec3(.72,.55,1.),vec3(1.,.72,.23),step(.52,seed))*(1.-.52*wing);
		color += vec3(.46,.46,.36)*(1.-smoothstep(.0,.13,abs(wing-.62)));
	} else if (kind==2) {
		opacity = max(.0,1.-d);
		color = vec3(.77,.81,.99);
	} else if (kind==3) {
		float q = abs(p.x);
		float arch = abs(p.y+.43*sin(q*2.67)-flap*q*.52);
		opacity = (1.-smoothstep(.018,.18,arch))*(1.-smoothstep(.73,.96,q));
		color = vec3(.083,.043,.14);
	} else {
		float n=texture(grain,UV*.78+vec2(seed,.038*clock)).r;
		opacity = (1.-smoothstep(.0,.95,d))*(.26+.64*n);
		color = mix(vec3(.72,.53,.43),vec3(.46,.43,.63),storm);
	}
	ALPHA=clamp(opacity*fade,0.,1.);
	ALBEDO=color;
}
