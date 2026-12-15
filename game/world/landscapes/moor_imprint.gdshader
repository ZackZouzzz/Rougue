shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.;
varying float age;
varying float kind;
varying vec2 local;
varying vec2 world;

void vertex() {
	age = clamp((clock-INSTANCE_CUSTOM.r)/INSTANCE_CUSTOM.b,0.,1.);
	kind = INSTANCE_CUSTOM.g;
	local = VERTEX.xz*2.;
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	if (age >= 1.) {
		VERTEX.xz = vec2(0.);
	}
}

void fragment() {
	vec2 p = local;
	float r = length(p);
	float fade = 1.-smoothstep(.17,1.,age);
	vec3 pigment;
	float ink;
	if (kind < .5) {
		// A wide toe, a separate heel and the narrow raised rim of mud.
		float toe = length((p-vec2(0.,.26))*vec2(2.38,2.26));
		float heel = length((p+vec2(0.,.46))*vec2(3.1,3.68));
		float edge = min(toe,heel);
		pigment = mix(vec3(.075,.032,.043),vec3(.54,.38,.28),smoothstep(.8,1.17,edge));
		ink = .62*(1.-smoothstep(1.,1.32,edge));
	} else if (kind < 1.5 || kind > 5.5) {
		float crest = .1+.83*age*(1.62-.62*age);
		float outline = 1.-smoothstep(.012,.078,abs(r-crest));
		float wake = 1.-smoothstep(.014,.097,abs(r-.62*crest));
		pigment = vec3(.73,.81,.89);
		ink = (outline+.41*wake)*(kind>5.5 ? .38 : .74);
	} else {
		// Irregular, low-contrast stains avoid the bright circles used by enemy tells.
		vec3 fleck = texture(grain,world*2.78).rgb;
		float broken = 1.-smoothstep(.26,.89,r+.56*(fleck.g-.5));
		if (kind < 2.5) {
			pigment = mix(vec3(.079,.036,.048),vec3(.95,.32,.07),smoothstep(.56,.8,fleck.b)*(1.-age));
			ink = .67*broken;
		} else if (kind < 3.5) {
			pigment = mix(vec3(.26,.46,.59),vec3(.68,.91,.98),fleck.g);
			ink = .54*broken*smoothstep(.23,.57,fleck.b);
		} else if (kind < 4.5) {
			pigment = vec3(.56,.61,.98);
			ink = .74*broken*(1.-smoothstep(.012,.081,abs(fleck.b-.48)));
		} else {
			pigment = vec3(.74,.58,.39);
			ink = .44*broken*fleck.g;
		}
	}
	ALBEDO = pigment;
	ALPHA = ink*fade;
}
