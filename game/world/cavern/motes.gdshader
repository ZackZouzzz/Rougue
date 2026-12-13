shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform;
uniform vec4 tint : source_color;
uniform float drift = 0.0;
uniform float rise = 0.0;
uniform float core = 0.0;
uniform float gather = 0.0;
varying float flicker;
varying float wing;
void vertex() {
	float phase = float(INSTANCE_ID)*57.83 + MODEL_MATRIX[3].x*3.3;
	float t = TIME+phase;
	wing = .49 + .26*sin(t*19.);
	vec3 offset = vec3(sin(t*1.27),0.55*cos(t*1.8),sin(t*0.89))*drift;
	if (gather > 0. && MODEL_MATRIX[3].x < -6. && mod(float(INSTANCE_ID),3.)<1.) {
		vec3 target = vec3(-8.5+cos(phase)*1.1, .82+.33*sin(phase*4.), -.85+sin(phase));
		float arc = sin(gather*3.14159);
		offset += (target - MODEL_MATRIX[3].xyz)*(.84*arc+.14*gather);
		offset.y += .65*arc;
	}
	float age = fract(t*0.37);
	offset.y += age*rise;
	flicker = (0.68 + 0.32*sin(t*2.56))*(rise>0.0 ? sin(3.14159*age) : 1.0);
	vec4 center = VIEW_MATRIX * (MODEL_MATRIX[3]+vec4(offset,0.0));
	VERTEX = center.xyz + VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),1.0);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	float halo = max(0.0,1.0-d);
	float glow = halo*halo*halo;
	float bulb = 1.0-smoothstep(0.004,0.032,d);
	ALBEDO = tint.rgb*glow + vec3(1.0,0.97,0.65)*bulb*core*1.5;
	if (core > .99) {
		// The pale beating wings remain legible on the largest fireflies.
		vec2 lobe = vec2(abs(p.x)-.32, p.y+.22+abs(p.x)*wing)*vec2(3.9,9.);
		float wings = 1.-smoothstep(.48,1.32,dot(lobe,lobe));
		ALBEDO = tint.rgb * glow * .55 + vec3(1.,.97,.46)*bulb*1.89
			+ vec3(.73,.87,.7)*wings*.65;
	}
	ALPHA = tint.a*flicker;
}
